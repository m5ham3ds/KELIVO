import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'plugin_hook_registry.dart';

/// Durable user consent bound to the Plugin package and exact Hook component.
/// A consent record never registers or enables an executable callback.
final class PluginHookApproval {
  const PluginHookApproval({
    required this.pluginId,
    required this.hookId,
    required this.manifestEventName,
    required this.pluginSourceDigest,
    required this.componentDigest,
    required this.approvedAtUtc,
  });

  static const int schemaVersion = 1;

  final String pluginId;
  final String hookId;
  final String manifestEventName;
  final String pluginSourceDigest;
  final String componentDigest;
  final DateTime approvedAtUtc;

  String get storageId => _approvalStorageId(pluginId, hookId);
  String get legacyStorageId => _legacyApprovalStorageId(pluginId, hookId);
  String get bindingKey => '$pluginId:$hookId';

  bool matches(PluginHookManifestBinding binding) =>
      pluginId == binding.pluginId &&
      hookId == binding.hookId &&
      manifestEventName == binding.manifestEventName &&
      pluginSourceDigest == binding.pluginSourceDigest &&
      componentDigest == binding.componentDigest;

  bool isStoredAt(String id) => id == storageId || id == legacyStorageId;

  void validate() {
    _validateApprovalIdentity(pluginId, hookId);
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}$').hasMatch(manifestEventName) ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(pluginSourceDigest) ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(componentDigest)) {
      throw const FormatException('plugin_hook_approval_invalid');
    }
  }

  Map<String, Object?> toJson() {
    validate();
    return <String, Object?>{
      'schema_version': schemaVersion,
      'plugin_id': pluginId,
      'hook_id': hookId,
      'manifest_event_name': manifestEventName,
      'plugin_source_digest': pluginSourceDigest,
      'component_digest': componentDigest,
      'approved_at_utc': approvedAtUtc.toUtc().toIso8601String(),
    };
  }

  factory PluginHookApproval.fromJson(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    final pluginId = json['plugin_id'];
    final hookId = json['hook_id'];
    final eventName = json['manifest_event_name'];
    final pluginDigest = json['plugin_source_digest'];
    final componentDigest = json['component_digest'];
    final approvedAt = json['approved_at_utc'];
    if (schema != schemaVersion ||
        pluginId is! String ||
        hookId is! String ||
        eventName is! String ||
        pluginDigest is! String ||
        componentDigest is! String ||
        approvedAt is! String) {
      throw const FormatException('plugin_hook_approval_invalid');
    }
    final result = PluginHookApproval(
      pluginId: pluginId,
      hookId: hookId,
      manifestEventName: eventName,
      pluginSourceDigest: pluginDigest,
      componentDigest: componentDigest,
      approvedAtUtc: DateTime.parse(approvedAt).toUtc(),
    );
    result.validate();
    return result;
  }
}

/// Stores per-event consent in extension_entity_rows. No schema migration is
/// needed. Hashed keys prevent delimiter collisions; legacy IDs remain
/// readable while upgrading from the first consent release.
final class PluginHookApprovalRepository {
  PluginHookApprovalRepository(this._store);

  static const String storageKind = ExtensionEntityStore.kindPluginHookApproval;

  final ExtensionEntityStore _store;

  Future<PluginHookApproval?> getForBinding(
    PluginHookManifestBinding binding,
  ) async {
    binding.validate();
    var row = await _store.get(
      storageKind,
      _storageId(binding.pluginId, binding.hookId),
    );
    row ??= await _store.get(
      storageKind,
      _legacyApprovalStorageId(binding.pluginId, binding.hookId),
    );
    if (row == null) return null;
    final approval = PluginHookApproval.fromJson(row.payload);
    if (!approval.isStoredAt(row.id)) {
      throw const FormatException('plugin_hook_approval_identity');
    }
    return approval;
  }

  Future<bool> isApproved(PluginHookManifestBinding binding) async {
    final approval = await getForBinding(binding);
    return approval?.matches(binding) ?? false;
  }

  Future<void> approve(PluginHookManifestBinding binding) async {
    binding.validate();
    final approval = PluginHookApproval(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      manifestEventName: binding.manifestEventName,
      pluginSourceDigest: binding.pluginSourceDigest,
      componentDigest: binding.componentDigest,
      approvedAtUtc: DateTime.now().toUtc(),
    );
    await _store.upsert(
      storageKind,
      approval.storageId,
      Map<String, dynamic>.from(approval.toJson()),
      ownerId: binding.pluginId,
    );
    await _store.delete(storageKind, approval.legacyStorageId);
  }

  Future<void> revoke({
    required String pluginId,
    required String hookId,
  }) async {
    await _store.delete(storageKind, _storageId(pluginId, hookId));
    await _store.delete(storageKind, _legacyApprovalStorageId(pluginId, hookId));
  }

  Future<List<PluginHookApproval>> listForPlugin(String pluginId) async {
    if (!_validPluginId(pluginId)) {
      throw const FormatException('plugin_hook_approval_identity');
    }
    final rows = await _store.listByKind(storageKind);
    final result = <PluginHookApproval>[];
    for (final row in rows) {
      final approval = PluginHookApproval.fromJson(row.payload);
      if (!approval.isStoredAt(row.id)) {
        throw const FormatException('plugin_hook_approval_identity');
      }
      if (approval.pluginId == pluginId) result.add(approval);
    }
    result.sort((left, right) => left.hookId.compareTo(right.hookId));
    return List<PluginHookApproval>.unmodifiable(result);
  }

  Future<void> removeForPlugin(String pluginId) async {
    if (!_validPluginId(pluginId)) {
      throw const FormatException('plugin_hook_approval_identity');
    }
    final rows = await _store.listByKind(storageKind);
    for (final row in rows) {
      if (row.ownerId == pluginId || row.payload['plugin_id'] == pluginId) {
        await _store.delete(storageKind, row.id);
      }
    }
  }

  Stream<List<PluginHookApproval>> watch() {
    return _store.watchKind(storageKind).map((rows) {
      final approvals = <PluginHookApproval>[];
      for (final row in rows) {
        final approval = PluginHookApproval.fromJson(row.payload);
        if (!approval.isStoredAt(row.id)) {
          throw const FormatException('plugin_hook_approval_identity');
        }
        approvals.add(approval);
      }
      approvals.sort((left, right) {
        final plugin = left.pluginId.compareTo(right.pluginId);
        return plugin != 0 ? plugin : left.hookId.compareTo(right.hookId);
      });
      return List<PluginHookApproval>.unmodifiable(approvals);
    });
  }

  static bool _validPluginId(String value) =>
      RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$').hasMatch(value);

  static String _storageId(String pluginId, String hookId) =>
      _approvalStorageId(pluginId, hookId);
}

void _validateApprovalIdentity(String pluginId, String hookId) {
  if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$').hasMatch(pluginId) ||
      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$').hasMatch(hookId)) {
    throw const FormatException('plugin_hook_approval_identity');
  }
}

String _approvalStorageId(String pluginId, String hookId) {
  _validateApprovalIdentity(pluginId, hookId);
  final digest = sha256.convert(utf8.encode('$pluginId\u0000$hookId'));
  return 'hook-approval-$digest';
}

String _legacyApprovalStorageId(String pluginId, String hookId) {
  _validateApprovalIdentity(pluginId, hookId);
  return '$pluginId--$hookId';
}
