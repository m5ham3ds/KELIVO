import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../models/extension_record.dart';
import '../extensions/extension_registry_repository.dart';
import 'api_connector_credential_store.dart';
import 'api_connector_manifest.dart';
import 'api_connector_runtime.dart';

final class ApiConnectorRegistryException implements Exception {
  const ApiConnectorRegistryException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// Binds declarative connector manifests to the unified Extension Registry.
///
/// Files are private to a Workspace and remain outside PRoot. The source
/// digest is calculated from the actual on-disk bytes, not caller metadata.
final class ApiConnectorRegistryService {
  ApiConnectorRegistryService({
    required this.registry,
    required this.credentials,
    required this.runtime,
  });

  static const String extensionKind = 'api_connector';
  static const String _relativeRoot = '.kelivo/api-connectors';

  final ExtensionRegistryRepository registry;
  final ApiConnectorCredentialStore credentials;
  final ApiConnectorRuntime runtime;

  Future<List<ExtensionRecord>> list({
    required String workspaceId,
  }) async {
    _validateWorkspaceId(workspaceId);
    final records = await registry.list(kind: extensionKind);
    return List<ExtensionRecord>.unmodifiable(
      records.where((record) => record.metadata['workspaceId'] == workspaceId),
    );
  }

  Future<ExtensionRecord> install({
    required String workspaceId,
    required Directory workspaceRoot,
    required String manifestSource,
    ExtensionSource? source,
  }) => _writeManifest(
    workspaceId: workspaceId,
    workspaceRoot: workspaceRoot,
    manifestSource: manifestSource,
    source: source,
    update: false,
  );

  Future<ExtensionRecord> update({
    required String workspaceId,
    required Directory workspaceRoot,
    required String manifestSource,
    ExtensionSource? source,
  }) => _writeManifest(
    workspaceId: workspaceId,
    workspaceRoot: workspaceRoot,
    manifestSource: manifestSource,
    source: source,
    update: true,
  );

  Future<ExtensionRecord> enable({
    required String workspaceId,
    required String connectorId,
  }) async {
    final current = await _record(workspaceId, connectorId);
    if (current.status == ExtensionLifecycleStatus.enabled) return current;
    if (current.status != ExtensionLifecycleStatus.installed &&
        current.status != ExtensionLifecycleStatus.disabled) {
      throw const ApiConnectorRegistryException(
        'api_connector_lifecycle_transition_invalid',
      );
    }
    return registry.transition(
      kind: extensionKind,
      id: current.id,
      to: ExtensionLifecycleStatus.enabled,
    );
  }

  Future<ExtensionRecord> disable({
    required String workspaceId,
    required String connectorId,
  }) async {
    final current = await _record(workspaceId, connectorId);
    if (current.status == ExtensionLifecycleStatus.disabled) return current;
    if (current.status != ExtensionLifecycleStatus.enabled) {
      throw const ApiConnectorRegistryException(
        'api_connector_lifecycle_transition_invalid',
      );
    }
    return registry.transition(
      kind: extensionKind,
      id: current.id,
      to: ExtensionLifecycleStatus.disabled,
    );
  }

  Future<ApiConnectorManifest> inspect({
    required String workspaceId,
    required Directory workspaceRoot,
    required String connectorId,
  }) async {
    final record = await _record(workspaceId, connectorId);
    return (await _loadCurrent(record, workspaceRoot)).manifest;
  }

  Future<Map<String, Object?>> execute({
    required String workspaceId,
    required Directory workspaceRoot,
    String? skillId,
    required String connectorId,
    required String operationId,
    required Map<String, Object?> input,
    ApiConnectorCancellation? cancellation,
  }) async {
    final record = await _record(workspaceId, connectorId);
    if (record.status != ExtensionLifecycleStatus.enabled) {
      throw const ApiConnectorRegistryException('api_connector_disabled');
    }
    final loaded = await _loadCurrent(record, workspaceRoot);
    final digest = _digest(loaded.bytes);

    return runtime.execute(
      manifest: loaded.manifest,
      connectorEnabled: true,
      currentManifestDigest: 'sha256:' + digest,
      expectedManifestDigest: record.digest!,
      workspaceId: workspaceId,
      skillId: skillId,
      operationId: operationId,
      input: input,
      cancellation: cancellation,
      revalidateBeforeNetwork: () => _revalidateBeforeNetwork(
        workspaceId: workspaceId,
        workspaceRoot: workspaceRoot,
        connectorId: connectorId,
        expectedDigest: digest,
      ),
    );
  }

  Future<void> remove({
    required String workspaceId,
    required Directory workspaceRoot,
    required String connectorId,
  }) async {
    final current = await _record(workspaceId, connectorId);
    if (current.status == ExtensionLifecycleStatus.enabled) {
      throw const ApiConnectorRegistryException(
        'api_connector_disable_before_remove',
      );
    }

    final connectorDirectory = _connectorDirectory(workspaceRoot, connectorId);
    await _assertSafeManagedPath(workspaceRoot, connectorDirectory.path);
    final type = await FileSystemEntity.type(
      connectorDirectory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.directory)) {
      throw const ApiConnectorRegistryException(
        'api_connector_storage_path_unsafe',
      );
    }

    final root = Directory(p.join(workspaceRoot.path, _relativeRoot));
    await _assertSafeManagedPath(workspaceRoot, root.path);
    final backup = Directory(
      p.join(
        root.path,
        '.remove-' + current.id + '-' +
            DateTime.now().microsecondsSinceEpoch.toString(),
      ),
    );
    var moved = false;
    if (type == FileSystemEntityType.directory) {
      await connectorDirectory.rename(backup.path);
      moved = true;
    }

    try {
      await credentials.clearConnector(
        workspaceId: workspaceId,
        connectorId: connectorId,
      );
      await registry.remove(extensionKind, current.id);
    } catch (_) {
      if (moved) {
        try {
          await backup.rename(connectorDirectory.path);
        } catch (_) {
          throw const ApiConnectorRegistryException(
            'api_connector_remove_rollback_incomplete',
          );
        }
      }
      rethrow;
    }

    if (moved) {
      try {
        await backup.delete(recursive: true);
      } catch (_) {
        // The remaining backup contains a public manifest, not credentials.
      }
    }
  }

  Future<ExtensionRecord> _writeManifest({
    required String workspaceId,
    required Directory workspaceRoot,
    required String manifestSource,
    required bool update,
    ExtensionSource? source,
  }) async {
    _validateWorkspaceId(workspaceId);
    final manifest = ApiConnectorManifest.parse(manifestSource);
    final connectorId = manifest.id;
    if (!_safeConnectorId.hasMatch(connectorId)) {
      throw const ApiConnectorRegistryException('api_connector_id_invalid');
    }

    final recordId = _recordId(workspaceId, connectorId);
    final previous = await registry.get(extensionKind, recordId);
    if (update && previous == null) {
      throw const ApiConnectorRegistryException('api_connector_not_installed');
    }
    if (!update && previous != null) {
      throw const ApiConnectorRegistryException('api_connector_already_installed');
    }
    if (previous != null) {
      if (previous.metadata['workspaceId'] != workspaceId ||
          previous.metadata['connectorId'] != connectorId) {
        throw const ApiConnectorRegistryException(
          'api_connector_registry_identity_mismatch',
        );
      }
      if (previous.status == ExtensionLifecycleStatus.enabled) {
        throw const ApiConnectorRegistryException(
          'api_connector_disable_before_update',
        );
      }
      if (previous.status != ExtensionLifecycleStatus.installed &&
          previous.status != ExtensionLifecycleStatus.disabled) {
        throw const ApiConnectorRegistryException(
          'api_connector_lifecycle_transition_invalid',
        );
      }
    }

    if (await FileSystemEntity.type(
          workspaceRoot.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.directory) {
      throw const ApiConnectorRegistryException(
        'api_connector_workspace_root_invalid',
      );
    }

    final connectorDirectory = _connectorDirectory(
      workspaceRoot,
      connectorId,
    );
    await _assertSafeManagedPath(workspaceRoot, connectorDirectory.path);
    final directoryType = await FileSystemEntity.type(
      connectorDirectory.path,
      followLinks: false,
    );
    if (directoryType == FileSystemEntityType.link ||
        (directoryType != FileSystemEntityType.notFound &&
            directoryType != FileSystemEntityType.directory)) {
      throw const ApiConnectorRegistryException(
        'api_connector_storage_path_unsafe',
      );
    }
    if (previous == null && directoryType != FileSystemEntityType.notFound) {
      throw const ApiConnectorRegistryException(
        'api_connector_unregistered_storage_exists',
      );
    }
    if (previous != null && directoryType != FileSystemEntityType.directory) {
      throw const ApiConnectorRegistryException(
        'api_connector_directory_missing',
      );
    }
    await connectorDirectory.create(recursive: true);
    await _assertSafeManagedPath(workspaceRoot, connectorDirectory.path);

    final manifestFile = File(
      p.join(connectorDirectory.path, kApiConnectorManifestFile),
    );
    await _assertSafeManagedPath(workspaceRoot, manifestFile.path);
    final fileType = await FileSystemEntity.type(
      manifestFile.path,
      followLinks: false,
    );
    if (fileType == FileSystemEntityType.link ||
        (fileType != FileSystemEntityType.notFound &&
            fileType != FileSystemEntityType.file)) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_path_unsafe',
      );
    }
    if (previous == null && fileType != FileSystemEntityType.notFound) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_unregistered',
      );
    }
    if (previous != null && fileType != FileSystemEntityType.file) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_missing',
      );
    }

    final bytes = utf8.encode(manifestSource);
    if (bytes.isEmpty || bytes.length > 64 * 1024) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_size_invalid',
      );
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final temporary = File(manifestFile.path + '.tmp-' + stamp.toString());
    final backup = File(manifestFile.path + '.backup-' + stamp.toString());
    var backupMoved = false;
    var newManifestInstalled = false;
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await _assertSafeManagedPath(workspaceRoot, temporary.path);
      if (fileType == FileSystemEntityType.file) {
        await manifestFile.rename(backup.path);
        backupMoved = true;
      }
      await temporary.rename(manifestFile.path);
      newManifestInstalled = true;

      final now = DateTime.now().toUtc();
      final record = ExtensionRecord(
        id: recordId,
        kind: extensionKind,
        name: manifest.name,
        source: source ?? previous?.source ??
            const ExtensionSource(type: 'local'),
        status: ExtensionLifecycleStatus.installed,
        version: manifest.version,
        digest: 'sha256:' + _digest(bytes),
        compatibility: const {
          'host': 'kelivo',
          'protocol': 'declarative-rest-v1',
        },
        permissions: const ['network.api'],
        entryPoint: kApiConnectorManifestFile,
        installedAt: previous?.installedAt ?? now,
        updatedAt: now,
        metadata: {
          'workspaceId': workspaceId,
          'connectorId': connectorId,
          'manifestPath': p.relative(
            manifestFile.path,
            from: workspaceRoot.path,
          ),
        },
      );
      await registry.upsert(record);
      if (backupMoved) {
        try {
          await backup.delete();
        } catch (_) {
          // A stale backup is harmless; the registry points to the new file.
        }
      }
      return record;
    } catch (_) {
      try {
        if (newManifestInstalled &&
            await FileSystemEntity.type(
                  manifestFile.path,
                  followLinks: false,
                ) ==
                FileSystemEntityType.file) {
          await manifestFile.delete();
        }
        if (backupMoved) await backup.rename(manifestFile.path);
        if (previous == null) {
          await registry.remove(extensionKind, recordId);
        } else {
          await registry.upsert(previous);
        }
      } catch (_) {
        throw const ApiConnectorRegistryException(
          'api_connector_install_rollback_incomplete',
        );
      }
      rethrow;
    } finally {
      if (await temporary.exists()) {
        try {
          await temporary.delete();
        } catch (_) {}
      }
    }
  }

  Future<ExtensionRecord> _record(
    String workspaceId,
    String connectorId,
  ) async {
    _validateWorkspaceId(workspaceId);
    if (!_safeConnectorId.hasMatch(connectorId)) {
      throw const ApiConnectorRegistryException('api_connector_id_invalid');
    }
    final record = await registry.get(
      extensionKind,
      _recordId(workspaceId, connectorId),
    );
    if (record == null ||
        record.metadata['workspaceId'] != workspaceId ||
        record.metadata['connectorId'] != connectorId) {
      throw const ApiConnectorRegistryException('api_connector_not_installed');
    }
    return record;
  }

  Future<({ApiConnectorManifest manifest, List<int> bytes})> _loadCurrent(
    ExtensionRecord record,
    Directory workspaceRoot,
  ) async {
    final connectorId = record.metadata['connectorId'];
    if (connectorId is! String || !_safeConnectorId.hasMatch(connectorId)) {
      throw const ApiConnectorRegistryException(
        'api_connector_registry_identity_mismatch',
      );
    }
    final file = File(
      p.join(
        _connectorDirectory(workspaceRoot, connectorId).path,
        kApiConnectorManifestFile,
      ),
    );
    await _assertSafeManagedPath(workspaceRoot, file.path);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_missing',
      );
    }
    final length = await file.length();
    if (length == 0 || length > 64 * 1024) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_size_invalid',
      );
    }
    final bytes = await file.readAsBytes();
    if (!_digestMatches(record.digest, _digest(bytes))) {
      throw const ApiConnectorRegistryException(
        'api_connector_manifest_changed',
      );
    }
    final manifest = ApiConnectorManifest.parse(utf8.decode(bytes));
    if (manifest.id != connectorId) {
      throw const ApiConnectorRegistryException(
        'api_connector_registry_identity_mismatch',
      );
    }
    return (manifest: manifest, bytes: bytes);
  }

  Future<bool> _revalidateBeforeNetwork({
    required String workspaceId,
    required Directory workspaceRoot,
    required String connectorId,
    required String expectedDigest,
  }) async {
    try {
      final latest = await _record(workspaceId, connectorId);
      if (latest.status != ExtensionLifecycleStatus.enabled ||
          !_digestMatches(latest.digest, expectedDigest)) {
        return false;
      }
      final current = await _loadCurrent(latest, workspaceRoot);
      return _digest(current.bytes) == expectedDigest;
    } on Object {
      return false;
    }
  }

  Directory _connectorDirectory(Directory workspaceRoot, String connectorId) {
    if (!_safeConnectorId.hasMatch(connectorId)) {
      throw const ApiConnectorRegistryException('api_connector_id_invalid');
    }
    return Directory(
      p.join(workspaceRoot.path, _relativeRoot, connectorId),
    );
  }

  static Future<void> _assertSafeManagedPath(
    Directory workspaceRoot,
    String targetPath,
  ) async {
    final rootPath = p.normalize(p.absolute(workspaceRoot.path));
    if (await FileSystemEntity.type(
          rootPath,
          followLinks: false,
        ) !=
        FileSystemEntityType.directory) {
      throw const ApiConnectorRegistryException(
        'api_connector_workspace_root_invalid',
      );
    }
    final target = p.normalize(p.absolute(targetPath));
    if (target == rootPath || !p.isWithin(rootPath, target)) {
      throw const ApiConnectorRegistryException(
        'api_connector_storage_path_unsafe',
      );
    }
    final relative = p.relative(target, from: rootPath);
    var current = rootPath;
    for (final segment in relative.split(p.separator)) {
      if (segment.isEmpty || segment == '.') continue;
      current = p.join(current, segment);
      if (await FileSystemEntity.type(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw const ApiConnectorRegistryException(
          'api_connector_storage_symlink_blocked',
        );
      }
    }
  }

  static String _recordId(String workspaceId, String connectorId) =>
      sha256.convert(
        utf8.encode(jsonEncode([workspaceId, connectorId])),
      ).toString();

  static String _digest(List<int> bytes) =>
      sha256.convert(bytes).toString();

  static bool _digestMatches(String? stored, String actual) {
    if (stored == null) return false;
    final normalized = stored.startsWith('sha256:')
        ? stored.substring('sha256:'.length)
        : stored;
    return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(normalized) &&
        normalized.toLowerCase() == actual.toLowerCase();
  }

  static void _validateWorkspaceId(String workspaceId) {
    if (workspaceId.trim().isEmpty ||
        workspaceId.length > 128 ||
        workspaceId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      throw const ApiConnectorRegistryException(
        'api_connector_workspace_id_invalid',
      );
    }
  }

  static final RegExp _safeConnectorId = RegExp(
    r'^[a-z0-9][a-z0-9._-]{0,63}$',
  );
}
