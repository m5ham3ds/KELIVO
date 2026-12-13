import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class ApiConnectorCredentialStore {
  Future<String?> read({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  });

  Future<void> write({
    required String workspaceId,
    required String connectorId,
    String? skillId,
    required String credential,
  });

  Future<void> clear({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  });

  Future<bool> has({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  });
}

/// Keystore-backed storage. Only an opaque scope digest is persisted;
/// credentials never enter manifests, extension metadata or approval previews.
final class SecureApiConnectorCredentialStore
    implements ApiConnectorCredentialStore {
  SecureApiConnectorCredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String workspaceId, String connectorId, String? skillId) {
    _validateScope(workspaceId, connectorId, skillId);
    final digest = sha256.convert(
      utf8.encode(jsonEncode([workspaceId, connectorId, skillId])),
    ).toString();
    return 'kelivo.api_connector.v1.' + digest;
  }

  @override
  Future<String?> read({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) => _storage.read(key: _key(workspaceId, connectorId, skillId));

  @override
  Future<void> write({
    required String workspaceId,
    required String connectorId,
    String? skillId,
    required String credential,
  }) async {
    final value = credential.trim();
    if (value.isEmpty ||
        value.length > 4096 ||
        value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      throw const FormatException('api_connector_credential_invalid');
    }
    await _storage.write(
      key: _key(workspaceId, connectorId, skillId),
      value: value,
    );
  }

  @override
  Future<void> clear({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) => _storage.delete(key: _key(workspaceId, connectorId, skillId));

  @override
  Future<bool> has({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) async =>
      (await read(
        workspaceId: workspaceId,
        connectorId: connectorId,
        skillId: skillId,
      ))?.isNotEmpty ==
      true;
}

/// In-memory implementation used by unit tests; never selected at runtime.
final class MemoryApiConnectorCredentialStore
    implements ApiConnectorCredentialStore {
  final Map<String, String> _values = <String, String>{};

  String _key(String workspaceId, String connectorId, String? skillId) {
    _validateScope(workspaceId, connectorId, skillId);
    return jsonEncode([workspaceId, connectorId, skillId]);
  }

  @override
  Future<String?> read({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) async =>
      _values[_key(workspaceId, connectorId, skillId)];

  @override
  Future<void> write({
    required String workspaceId,
    required String connectorId,
    String? skillId,
    required String credential,
  }) async {
    final value = credential.trim();
    if (value.isEmpty ||
        value.length > 4096 ||
        value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      throw const FormatException('api_connector_credential_invalid');
    }
    _values[_key(workspaceId, connectorId, skillId)] = value;
  }

  @override
  Future<void> clear({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) async {
    _values.remove(_key(workspaceId, connectorId, skillId));
  }

  @override
  Future<bool> has({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) async =>
      _values.containsKey(_key(workspaceId, connectorId, skillId));
}

void _validateScope(
  String workspaceId,
  String connectorId,
  String? skillId,
) {
  if (workspaceId.isEmpty ||
      workspaceId.length > 128 ||
      workspaceId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
      !RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$').hasMatch(connectorId) ||
      (skillId != null &&
          (skillId.isEmpty ||
              skillId.length > 128 ||
              !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$')
                  .hasMatch(skillId)))) {
    throw const FormatException('api_connector_credential_scope_invalid');
  }
}
