import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_connector_credential_store.dart';
import 'api_connector_manifest.dart';
import 'secure_api_http_transport.dart';

final class ApiConnectorRuntimeException implements Exception {
  const ApiConnectorRuntimeException(this.code);
  final String code;
  @override
  String toString() => code;
}

/// Safe consent preview: no input values, response, secrets or headers.
final class ApiConnectorApprovalRequest {
  const ApiConnectorApprovalRequest({
    required this.connectorId,
    required this.connectorName,
    required this.operationId,
    required this.operationName,
    required this.method,
    required this.host,
  });

  final String connectorId;
  final String connectorName;
  final String operationId;
  final String operationName;
  final String method;
  final String host;

  Map<String, Object?> toSafeJson() => {
    'connectorId': connectorId,
    'connectorName': connectorName,
    'operationId': operationId,
    'operationName': operationName,
    'method': method,
    'host': host,
    'requiresManualApproval': true,
  };
}

typedef ApiConnectorAuthorize =
    Future<void> Function(ApiConnectorApprovalRequest request);
typedef ApiConnectorClientFactory = http.Client Function();

/// Shared cancellation signal for an in-flight connector operation.
final class ApiConnectorCancellation {
  const ApiConnectorCancellation({
    required this.isCancelled,
    required this.cancelled,
  });

  final bool Function() isCancelled;
  final Future<void> cancelled;

  void throwIfCancelled() {
    if (isCancelled()) {
      throw const ApiConnectorRuntimeException('api_connector_cancelled');
    }
  }
}

/// Executes declarative operations only. Every call needs host approval;
/// only GET may be retried. The default transport pins checked DNS addresses.
final class ApiConnectorRuntime {
  ApiConnectorRuntime({
    required this.credentials,
    required this.authorize,
    SecureApiHttpTransport? transport,
    ApiConnectorClientFactory? clientFactory,
    this.retryDelay = const Duration(milliseconds: 150),
  }) : _clientFactory =
           clientFactory ?? (transport ?? SecureApiHttpTransport()).createClient;

  final ApiConnectorCredentialStore credentials;
  final ApiConnectorAuthorize authorize;
  final ApiConnectorClientFactory _clientFactory;
  final Duration retryDelay;

  Future<Map<String, Object?>> execute({
    required ApiConnectorManifest manifest,
    required bool connectorEnabled,
    required String currentManifestDigest,
    required String expectedManifestDigest,
    required String workspaceId,
    String? skillId,
    required String operationId,
    required Map<String, Object?> input,
    ApiConnectorCancellation? cancellation,
    Future<bool> Function()? revalidateBeforeNetwork,
  }) async {
    _checkScope(workspaceId, manifest.id);
    _checkManifestIdentity(
      connectorEnabled: connectorEnabled,
      currentDigest: currentManifestDigest,
      expectedDigest: expectedManifestDigest,
    );
    cancellation?.throwIfCancelled();
    final operation = manifest.operation(operationId);
    if (operation == null) {
      throw const ApiConnectorRuntimeException('api_connector_operation_not_found');
    }
    if (!operation.inputSchema.accepts(input)) {
      throw const ApiConnectorRuntimeException('api_connector_input_schema_invalid');
    }

    final body = operation.method.usesQueryParameters
        ? null
        : utf8.encode(jsonEncode(input));
    final query = operation.method.usesQueryParameters
        ? _queryParameters(input)
        : null;
    final uri = manifest.baseUri.replace(
      path: operation.path,
      queryParameters: query,
    );
    if (utf8.encode(uri.toString()).length > 8192 ||
        (body != null && body.length > manifest.maxRequestBytes)) {
      throw const ApiConnectorRuntimeException('api_connector_request_size_exceeded');
    }

    final credential = manifest.authType == ApiConnectorAuthType.none
        ? null
        : await _cancellable(
            credentials.read(
              workspaceId: workspaceId,
              connectorId: manifest.id,
              skillId: skillId,
            ),
            cancellation,
          );
    if (manifest.authType != ApiConnectorAuthType.none &&
        (credential == null || credential.isEmpty)) {
      throw const ApiConnectorRuntimeException('api_connector_credential_missing');
    }

    await _cancellable(
      authorize(ApiConnectorApprovalRequest(
        connectorId: manifest.id,
        connectorName: manifest.name,
        operationId: operation.id,
        operationName: operation.name,
        method: operation.method.wireValue,
        host: manifest.baseUri.host,
      )),
      cancellation,
    );
    cancellation?.throwIfCancelled();
    if (revalidateBeforeNetwork != null) {
      final stillValid = await _cancellable(
        revalidateBeforeNetwork(),
        cancellation,
      );
      if (!stillValid) {
        throw const ApiConnectorRuntimeException(
          'api_connector_manifest_changed',
        );
      }
    }
    cancellation?.throwIfCancelled();

    final client = _clientFactory();
    try {
      final response = await _sendWithRetry(
        client: client,
        manifest: manifest,
        operation: operation,
        uri: uri,
        body: body,
        credential: credential,
        cancellation: cancellation,
      );
      final bytes = await _readBounded(
        response.stream.timeout(Duration(seconds: manifest.timeoutSeconds)),
        manifest.maxResponseBytes,
        cancellation: cancellation,
        client: client,
      );
      final contentType = (response.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim()
          .toLowerCase();
      if (contentType != 'application/json' && !contentType.endsWith('+json')) {
        throw const ApiConnectorRuntimeException(
          'api_connector_response_content_type_invalid',
        );
      }

      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(bytes));
      } on Object {
        throw const ApiConnectorRuntimeException('api_connector_response_json_invalid');
      }
      if (!operation.outputSchema.accepts(decoded)) {
        throw const ApiConnectorRuntimeException('api_connector_output_schema_invalid');
      }
      return {
        'ok': true,
        'connectorId': manifest.id,
        'operationId': operation.id,
        'httpStatus': response.statusCode,
        'data': decoded,
        'credentialReturned': false,
        'authorizationHeaderReturned': false,
      };
    } on ApiConnectorRuntimeException {
      rethrow;
    } on Object {
      throw const ApiConnectorRuntimeException('api_connector_network_error');
    } finally {
      client.close();
    }
  }

  Future<http.StreamedResponse> _sendWithRetry({
    required http.Client client,
    required ApiConnectorManifest manifest,
    required ApiConnectorOperation operation,
    required Uri uri,
    required List<int>? body,
    required String? credential,
    required ApiConnectorCancellation? cancellation,
  }) async {
    final attempts = operation.method == ApiConnectorHttpMethod.get
        ? manifest.maxRetries + 1
        : 1;

    for (var attempt = 1; attempt <= attempts; attempt++) {
      cancellation?.throwIfCancelled();
      final request = http.Request(operation.method.wireValue, uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers['Accept'] = 'application/json';

      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.bodyBytes = body;
      }
      if (credential != null) {
        final header = manifest.authHeader;
        if (header == null) {
          throw const ApiConnectorRuntimeException('api_connector_auth_configuration_invalid');
        }
        request.headers[header] = manifest.authPrefix.isEmpty
            ? credential
            : '${manifest.authPrefix} $credential';
      }

      final http.StreamedResponse response;
      try {
        cancellation?.throwIfCancelled();
        response = await _cancellable(
          client.send(request).timeout(Duration(seconds: manifest.timeoutSeconds)),
          cancellation,
          onCancel: client.close,
        );
      } on ApiConnectorRuntimeException {
        rethrow;
      } on Object {
        if (attempt < attempts) {
          await _cancellable(
            Future<void>.delayed(retryDelay * attempt),
            cancellation,
            onCancel: client.close,
          );
          continue;
        }
        throw const ApiConnectorRuntimeException('api_connector_network_error');
      }

      if (response.statusCode >= 300 && response.statusCode < 400) {
        await response.stream.listen((_) {}).cancel();
        throw const ApiConnectorRuntimeException('api_connector_redirect_blocked');
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final declared = int.tryParse(response.headers['content-length'] ?? '');
        if (declared != null &&
            (declared < 0 || declared > manifest.maxResponseBytes)) {
          await response.stream.listen((_) {}).cancel();
          throw const ApiConnectorRuntimeException('api_connector_response_size_exceeded');
        }
        return response;
      }

      await response.stream.listen((_) {}).cancel();
      if (const {429, 502, 503, 504}.contains(response.statusCode) &&
          attempt < attempts) {
        await _cancellable(
          Future<void>.delayed(retryDelay * attempt),
          cancellation,
          onCancel: client.close,
        );
        continue;
      }
      throw ApiConnectorRuntimeException('api_connector_http_${response.statusCode}');
    }
    throw const ApiConnectorRuntimeException('api_connector_retry_exhausted');
  }

  Future<List<int>> _readBounded(
    Stream<List<int>> stream,
    int maxBytes, {
    required ApiConnectorCancellation? cancellation,
    required http.Client client,
  }) async {
    final reading = () async {
      final builder = BytesBuilder(copy: false);
      var total = 0;
      try {
        await for (final chunk in stream) {
          total += chunk.length;
          if (total > maxBytes) {
            throw const ApiConnectorRuntimeException(
              'api_connector_response_size_exceeded',
            );
          }
          builder.add(chunk);
        }
      } on ApiConnectorRuntimeException {
        rethrow;
      } on Object {
        throw const ApiConnectorRuntimeException(
          'api_connector_response_read_failed',
        );
      }
      return builder.takeBytes();
    }();
    return _cancellable(reading, cancellation, onCancel: client.close);
  }

  Map<String, String> _queryParameters(Map<String, Object?> input) {
    final result = <String, String>{};
    for (final entry in input.entries) {
      final value = entry.value;
      if (value is String || value is num || value is bool) {
        result[entry.key] = value.toString();
      } else {
        throw const ApiConnectorRuntimeException('api_connector_query_value_invalid');
      }
    }
    return result;
  }

  Future<T> _cancellable<T>(
    Future<T> operation,
    ApiConnectorCancellation? cancellation, {
    void Function()? onCancel,
  }) async {
    cancellation?.throwIfCancelled();
    final signal = cancellation?.cancelled;
    if (signal == null) return operation;
    return Future.any<T>([
      operation,
      signal.then<T>((_) {
        onCancel?.call();
        throw const ApiConnectorRuntimeException('api_connector_cancelled');
      }),
    ]);
  }

  static void _checkManifestIdentity({
    required bool connectorEnabled,
    required String currentDigest,
    required String expectedDigest,
  }) {
    if (!connectorEnabled) {
      throw const ApiConnectorRuntimeException('api_connector_disabled');
    }
    String normalize(String value) {
      final digest = value.startsWith('sha256:')
          ? value.substring(7)
          : value;
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(digest)) {
        throw const ApiConnectorRuntimeException(
          'api_connector_manifest_digest_invalid',
        );
      }
      return digest.toLowerCase();
    }

    if (normalize(currentDigest) != normalize(expectedDigest)) {
      throw const ApiConnectorRuntimeException(
        'api_connector_manifest_changed',
      );
    }
  }

  static void _checkScope(String workspaceId, String connectorId) {
    if (workspaceId.isEmpty ||
        workspaceId.length > 128 ||
        workspaceId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
        !RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$').hasMatch(connectorId)) {
      throw const ApiConnectorRuntimeException(
        'api_connector_scope_invalid',
      );
    }
  }
}
