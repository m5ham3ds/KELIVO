import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/extension_record.dart';
import '../extensions/extension_registry_repository.dart';
import '../workspace/workspace_tool_context.dart';
import 'api_connector_credential_store.dart';
import 'api_connector_manifest.dart';
import 'api_connector_registry_service.dart';
import 'api_connector_runtime.dart';

typedef ApiConnectorToolAuthorize =
    Future<void> Function(Map<String, Object?> safePreview);

final class ApiConnectorToolHandler {
  ApiConnectorToolHandler({
    required this.registry,
    required this.workspaceContext,
    required this.authorize,
    ApiConnectorCredentialStore? credentials,
    ApiConnectorCancellation? cancellation,
    http.Client Function()? clientFactory,
  }) : credentials = credentials ?? SecureApiConnectorCredentialStore() {
    final store = this.credentials;
    _registryService = ApiConnectorRegistryService(
      registry: registry,
      credentials: store,
      runtime: ApiConnectorRuntime(
        credentials: store,
        authorize: (request) => authorize(request.toSafeJson()),
        clientFactory: clientFactory,
      ),
    );
    _cancellation = cancellation;
  }

  final ExtensionRegistryRepository registry;
  final WorkspaceToolContext workspaceContext;
  final ApiConnectorCredentialStore credentials;
  final ApiConnectorToolAuthorize authorize;
  late final ApiConnectorRegistryService _registryService;
  late final ApiConnectorCancellation? _cancellation;

  Future<Map<String, Object?>> handle(Map<String, dynamic> arguments) async {
    if (workspaceContext.skillsOnly) {
      throw const ApiConnectorRegistryException(
        'api_connector_workspace_unavailable',
      );
    }
    final action = _requiredString(arguments, 'action', maxLength: 32);
    try {
      switch (action) {
        case 'list':
          return await _list();
        case 'inspect':
          return await _inspect(
            _requiredString(arguments, 'connector_id', maxLength: 64),
          );
        case 'credential_status':
          return await _credentialStatus(
            _requiredString(arguments, 'connector_id', maxLength: 64),
          );
        case 'install':
        case 'update':
          return await _installOrUpdate(arguments, update: action == 'update');
        case 'enable':
          return await _enable(
            _requiredString(arguments, 'connector_id', maxLength: 64),
          );
        case 'disable':
          return await _disable(
            _requiredString(arguments, 'connector_id', maxLength: 64),
          );
        case 'remove':
          return await _remove(
            _requiredString(arguments, 'connector_id', maxLength: 64),
          );
        case 'execute':
          return await _execute(arguments);
        default:
          return <String, Object?>{
            'ok': false,
            'error': 'api_connector_action_unsupported',
          };
      }
    } on ApiConnectorRegistryException catch (error) {
      return <String, Object?>{'ok': false, 'error': error.code};
    } on ApiConnectorRuntimeException catch (error) {
      return <String, Object?>{'ok': false, 'error': error.code};
    } on ApiConnectorManifestException catch (error) {
      return <String, Object?>{'ok': false, 'error': error.code};
    }
  }

  Future<Map<String, Object?>> _list() async {
    final records = await _registryService.list(
      workspaceId: workspaceContext.workspace.id,
    );
    final items = <Map<String, Object?>>[];
    for (final record in records.take(128)) {
      final connectorId = record.metadata['connectorId'];
      if (connectorId is! String) continue;
      items.add(<String, Object?>{
        'id': connectorId,
        'name': record.name,
        if (record.version != null) 'version': record.version,
        'status': record.status.wireValue,
        'credentialConfigured': await credentials.has(
          workspaceId: workspaceContext.workspace.id,
          connectorId: connectorId,
        ),
      });
    }
    return <String, Object?>{
      'ok': true,
      'action': 'list',
      'connectors': items,
      'count': items.length,
    };
  }

  Future<Map<String, Object?>> _inspect(String connectorId) async {
    final manifest = await _registryService.inspect(
      workspaceId: workspaceContext.workspace.id,
      workspaceRoot: _workspaceRoot,
      connectorId: connectorId,
    );
    final records = await _registryService.list(
      workspaceId: workspaceContext.workspace.id,
    );
    ExtensionRecord? record;
    for (final candidate in records) {
      if (candidate.metadata['connectorId'] == connectorId) {
        record = candidate;
        break;
      }
    }
    if (record == null) {
      throw const ApiConnectorRegistryException('api_connector_not_installed');
    }
    return <String, Object?>{
      'ok': true,
      'action': 'inspect',
      'connector': manifest.toSummaryJson(),
      'status': record.status.wireValue,
      'credentialConfigured': await credentials.has(
        workspaceId: workspaceContext.workspace.id,
        connectorId: connectorId,
      ),
    };
  }

  Future<Map<String, Object?>> _credentialStatus(String connectorId) async {
    final records = await _registryService.list(
      workspaceId: workspaceContext.workspace.id,
    );
    if (!records.any((item) => item.metadata['connectorId'] == connectorId)) {
      throw const ApiConnectorRegistryException('api_connector_not_installed');
    }
    return <String, Object?>{
      'ok': true,
      'action': 'credential_status',
      'connectorId': connectorId,
      'configured': await credentials.has(
        workspaceId: workspaceContext.workspace.id,
        connectorId: connectorId,
      ),
      'secretReturned': false,
    };
  }

  Future<Map<String, Object?>> _installOrUpdate(
    Map<String, dynamic> arguments, {
    required bool update,
  }) async {
    final source = _requiredString(
      arguments,
      'manifest_yaml',
      maxLength: 64 * 1024,
    );
    final manifest = ApiConnectorManifest.parse(source);
    await _authorize(<String, Object?>{
      'action': update ? 'update' : 'install',
      'connectorId': manifest.id,
      'name': manifest.name,
      'version': manifest.version,
      'baseHost': manifest.baseUri.host,
      'authType': manifest.authType.name,
      'operationCount': manifest.operations.length,
      'manifestValidated': true,
    });
    final record = update
        ? await _registryService.update(
            workspaceId: workspaceContext.workspace.id,
            workspaceRoot: _workspaceRoot,
            manifestSource: source,
          )
        : await _registryService.install(
            workspaceId: workspaceContext.workspace.id,
            workspaceRoot: _workspaceRoot,
            manifestSource: source,
            source: const ExtensionSource(type: 'local'),
          );
    return <String, Object?>{
      'ok': true,
      'action': update ? 'update' : 'install',
      'connectorId': manifest.id,
      'name': record.name,
      'version': record.version,
      'status': record.status.wireValue,
      'enabled': false,
      'manifestDigest': record.digest,
      'executionPolicy':
          'Enable explicitly; every HTTP operation requires manual approval.',
    };
  }

  Future<Map<String, Object?>> _enable(String connectorId) async {
    await _authorize(<String, Object?>{
      'action': 'enable',
      'connectorId': connectorId,
    });
    final record = await _registryService.enable(
      workspaceId: workspaceContext.workspace.id,
      connectorId: connectorId,
    );
    return <String, Object?>{
      'ok': true,
      'action': 'enable',
      'connectorId': connectorId,
      'status': record.status.wireValue,
    };
  }

  Future<Map<String, Object?>> _disable(String connectorId) async {
    await _authorize(<String, Object?>{
      'action': 'disable',
      'connectorId': connectorId,
    });
    final record = await _registryService.disable(
      workspaceId: workspaceContext.workspace.id,
      connectorId: connectorId,
    );
    return <String, Object?>{
      'ok': true,
      'action': 'disable',
      'connectorId': connectorId,
      'status': record.status.wireValue,
    };
  }

  Future<Map<String, Object?>> _remove(String connectorId) async {
    await _authorize(<String, Object?>{
      'action': 'remove',
      'connectorId': connectorId,
    });
    await _registryService.remove(
      workspaceId: workspaceContext.workspace.id,
      workspaceRoot: _workspaceRoot,
      connectorId: connectorId,
    );
    return <String, Object?>{
      'ok': true,
      'action': 'remove',
      'connectorId': connectorId,
      'credentialsCleared': true,
    };
  }

  Future<Map<String, Object?>> _execute(
    Map<String, dynamic> arguments,
  ) async {
    final connectorId = _requiredString(
      arguments,
      'connector_id',
      maxLength: 64,
    );
    final operationId = _requiredString(
      arguments,
      'operation_id',
      maxLength: 64,
    );
    final rawInput = arguments['input'];
    if (rawInput != null && rawInput is! Map) {
      throw const ApiConnectorRegistryException(
        'api_connector_input_object_required',
      );
    }
    final input = rawInput == null
        ? const <String, Object?>{}
        : <String, Object?>{
            for (final entry in (rawInput as Map).entries)
              if (entry.key is String) entry.key as String: entry.value,
          };
    if (rawInput is Map && input.length != rawInput.length) {
      throw const ApiConnectorRegistryException(
        'api_connector_input_object_required',
      );
    }
    return _registryService.execute(
      workspaceId: workspaceContext.workspace.id,
      workspaceRoot: _workspaceRoot,
      connectorId: connectorId,
      operationId: operationId,
      input: input,
      cancellation: _cancellation,
    );
  }

  Future<void> _authorize(Map<String, Object?> preview) async {
    // The ToolCallPermission supplied by the conversation handler always
    // requests manual approval, even when the conversation uses Full Access.
    await authorize(Map<String, Object?>.unmodifiable(preview));
  }

  Directory get _workspaceRoot =>
      Directory(workspaceContext.paths.workspaceHostRoot);

  static String _requiredString(
    Map<String, dynamic> arguments,
    String key, {
    required int maxLength,
  }) {
    final value = arguments[key];
    if (value is! String ||
        value.trim().isEmpty ||
        value.length > maxLength ||
        value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      throw const ApiConnectorRegistryException(
        'api_connector_arguments_invalid',
      );
    }
    return value.trim();
  }
}
