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

  Future<void> clearConnector({
    required String workspaceId,
    required String connectorId,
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

  String _indexKey(String workspaceId, String connectorId) {
    _validateScope(workspaceId, connectorId, null);
    final digest = sha256.convert(
      utf8.encode(jsonEncode([workspaceId, connectorId])),
    ).toString();
    return 'kelivo.api_connector.index.v1.' + digest;
  }

  Future<Set<String>> _readScopes(
    String workspaceId,
    String connectorId,
  ) async {
    final raw = await _storage.read(key: _indexKey(workspaceId, connectorId));
    if (raw == null || raw.isEmpty) return <String>{};
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.any((item) => item is! String)) {
      throw const FormatException('api_connector_credential_index_invalid');
    }
    final scopes = decoded.cast<String>().toSet();
    if (scopes.length != decoded.length || scopes.length > 256 || scopes.any(
      (scope) => scope.isNotEmpty &&
          !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}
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
    await _rememberScope(workspaceId, connectorId, skillId);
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
  }) async {
    await _storage.delete(key: _key(workspaceId, connectorId, skillId));
    await _forgetScope(workspaceId, connectorId, skillId);
  }

  @override
  Future<void> clearConnector({
    required String workspaceId,
    required String connectorId,
  }) async {
    final scopes = await _readScopes(workspaceId, connectorId);
    for (final scope in scopes) {
      await _storage.delete(
        key: _key(workspaceId, connectorId, scope.isEmpty ? null : scope),
      );
    }
    await _storage.delete(key: _indexKey(workspaceId, connectorId));
  }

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
  final Map<String, Set<String>> _scopeIndex = <String, Set<String>>{};

  String _connectorIndexKey(String workspaceId, String connectorId) {
    _validateScope(workspaceId, connectorId, null);
    return jsonEncode([workspaceId, connectorId]);
  }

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
    final indexKey = _connectorIndexKey(workspaceId, connectorId);
    (_scopeIndex.putIfAbsent(indexKey, () => <String>{})).add(skillId ?? '');
  }

  @override
  Future<void> clear({
    required String workspaceId,
    required String connectorId,
    String? skillId,
  }) async {
    _values.remove(_key(workspaceId, connectorId, skillId));
    final indexKey = _connectorIndexKey(workspaceId, connectorId);
    final scopes = _scopeIndex[indexKey];
    scopes?.remove(skillId ?? '');
    if (scopes?.isEmpty == true) _scopeIndex.remove(indexKey);
  }

  @override
  Future<void> clearConnector({
    required String workspaceId,
    required String connectorId,
  }) async {
    final indexKey = _connectorIndexKey(workspaceId, connectorId);
    final scopes = _scopeIndex.remove(indexKey) ?? <String>{};
    for (final scope in scopes) {
      _values.remove(_key(
        workspaceId,
        connectorId,
        scope.isEmpty ? null : scope,
      ));
    }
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
).hasMatch(scope),
    )) {
      throw const FormatException('api_connector_credential_index_invalid');
    }
    return scopes;
  }

  Future<void> _rememberScope(
    String workspaceId,
    String connectorId,
    String? skillId,
  ) async {
    final scopes = await _readScopes(workspaceId, connectorId);
    scopes.add(skillId ?? '');
    if (scopes.length > 256) {
      throw const FormatException('api_connector_credential_scope_limit');
    }
    final sorted = scopes.toList()..sort();
    await _storage.write(
      key: _indexKey(workspaceId, connectorId),
      value: jsonEncode(sorted),
    );
  }

  Future<void> _forgetScope(
    String workspaceId,
    String connectorId,
    String? skillId,
  ) async {
    final scopes = await _readScopes(workspaceId, connectorId);
    if (!scopes.remove(skillId ?? '')) return;
    final key = _indexKey(workspaceId, connectorId);
    if (scopes.isEmpty) {
      await _storage.delete(key: key);
    } else {
      final sorted = scopes.toList()..sort();
      await _storage.write(key: key, value: jsonEncode(sorted));
    }
  }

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
