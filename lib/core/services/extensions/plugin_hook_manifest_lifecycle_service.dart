import 'dart:async';

import '../../models/extension_record.dart';
import '../../models/plugin_component.dart';
import 'extension_registry_repository.dart';
import 'plugin_hook_approval_repository.dart';
import 'plugin_hook_manifest_adapter.dart';
import 'plugin_hook_registry.dart';

/// Rehydrates the inert Hook catalog from enabled Plugins and digest-bound
/// approvals. Consent records never create callbacks or execute handlers.
final class PluginHookManifestLifecycleService {
  PluginHookManifestLifecycleService({
    required ExtensionRegistryRepository registry,
    required PluginHookRegistry hookRegistry,
    required PluginHookApprovalRepository approvals,
  }) : _registry = registry,
       _hookRegistry = hookRegistry,
       _approvals = approvals;

  final ExtensionRegistryRepository _registry;
  final PluginHookRegistry _hookRegistry;
  final PluginHookApprovalRepository _approvals;
  final Set<String> _knownPluginIds = <String>{};
  final Completer<void> _ready = Completer<void>();

  StreamSubscription<List<ExtensionRecord>>? _pluginSubscription;
  StreamSubscription<List<PluginHookApproval>>? _approvalSubscription;
  List<ExtensionRecord>? _pluginSnapshot;
  List<PluginHookApproval>? _approvalSnapshot;
  Future<void> _pending = Future<void>.value();
  bool _disposed = false;

  /// Completes after both persisted snapshots have been reconciled.
  Future<void> start() {
    if (_pluginSubscription != null) return _ready.future;
    _pluginSubscription = _registry.watch(kind: 'plugin').listen(
      _acceptPlugins,
      onError: (Object _) => _handleStreamError(),
    );
    _approvalSubscription = _approvals.watch().listen(
      _acceptApprovals,
      onError: (Object _) => _handleStreamError(),
    );
    return _ready.future;
  }

  Future<void> get waitForIdle => _pending;

  void _acceptPlugins(List<ExtensionRecord> plugins) {
    if (_disposed) return;
    _pluginSnapshot = plugins;
    _queueReconciliation();
  }

  void _acceptApprovals(List<PluginHookApproval> approvals) {
    if (_disposed) return;
    _approvalSnapshot = approvals;
    _queueReconciliation();
  }

  void _handleStreamError() {
    // Do not combine a later fresh emission with a stale snapshot from a
    // stream that failed. Both persisted views must be fresh before rehydration.
    _pluginSnapshot = null;
    _approvalSnapshot = null;
    _clearKnownBindings();
    if (!_ready.isCompleted) _ready.complete();
  }

  void _queueReconciliation() {
    final plugins = _pluginSnapshot;
    final approvals = _approvalSnapshot;
    if (plugins == null || approvals == null || _disposed) return;
    _pending = _pending
        .then((_) => _synchronize(plugins, approvals))
        .catchError((Object _) {
          _clearKnownBindings();
          if (!_ready.isCompleted) _ready.complete();
        });
  }

  Future<void> _synchronize(
    List<ExtensionRecord> plugins,
    List<PluginHookApproval> approvals,
  ) async {
    if (_disposed) return;

    final byId = <String, ExtensionRecord>{
      for (final plugin in plugins) plugin.id: plugin,
    };
    final currentIds = byId.keys.toSet();
    final approvalPluginIds = approvals
        .map((approval) => approval.pluginId)
        .toSet();
    final affectedIds = <String>{
      ..._knownPluginIds,
      ...currentIds,
      ...approvalPluginIds,
    };
    final approvalsByKey = <String, PluginHookApproval>{
      for (final approval in approvals) approval.bindingKey: approval,
    };
    final staleApprovals = <PluginHookApproval>[];

    for (final pluginId in affectedIds) {
      final plugin = byId[pluginId];
      if (plugin == null) {
        _hookRegistry.unregisterPlugin(pluginId);
        staleApprovals.addAll(
          approvals.where((approval) => approval.pluginId == pluginId),
        );
        continue;
      }
      if (plugin.status != ExtensionLifecycleStatus.enabled) {
        _hookRegistry.unregisterPlugin(pluginId);
        continue;
      }

      try {
        final adapted = PluginHookManifestAdapter.adapt(
          pluginId: plugin.id,
          pluginSourceDigest: plugin.digest ?? '',
          components: _readComponents(plugin),
        );
        final currentBindings = <String, PluginHookManifestBinding>{
          for (final binding in adapted.bindings) binding.key: binding,
        };
        final approvedBindings = <PluginHookManifestBinding>[];
        for (final binding in adapted.bindings) {
          final approval = approvalsByKey[binding.key];
          if (approval != null && approval.matches(binding)) {
            approvedBindings.add(binding);
          }
        }
        for (final approval in approvals.where(
          (item) => item.pluginId == pluginId,
        )) {
          final current = currentBindings[approval.bindingKey];
          if (current == null || !approval.matches(current)) {
            staleApprovals.add(approval);
          }
        }
        _hookRegistry.reconcileRegistrationsForPlugin(
          pluginId: pluginId,
          approvedBindings: approvedBindings,
        );
        _hookRegistry.replaceManifestBindingsForPlugin(
          pluginId: pluginId,
          bindings: approvedBindings,
        );
      } on Object {
        _hookRegistry.unregisterPlugin(pluginId);
      }
    }

    if (staleApprovals.isNotEmpty) {
      final staleIds = <String>{};
      for (final approval in staleApprovals) {
        if (!staleIds.add(approval.storageId)) continue;
        await _approvals.revoke(
          pluginId: approval.pluginId,
          hookId: approval.hookId,
        );
      }
      _approvalSnapshot = approvals
          .where((approval) => !staleIds.contains(approval.storageId))
          .toList(growable: false);
    }

    _knownPluginIds
      ..clear()
      ..addAll(currentIds);
    if (!_ready.isCompleted) _ready.complete();
  }

  List<PluginComponentDescriptor> _readComponents(ExtensionRecord plugin) {
    final raw = plugin.metadata['components'];
    if (raw == null) return const <PluginComponentDescriptor>[];
    if (raw is! List || raw.length > 128) {
      throw const FormatException('plugin_components_invalid');
    }
    return List<PluginComponentDescriptor>.unmodifiable([
      for (final item in raw) PluginComponentDescriptor.fromJson(item),
    ]);
  }

  void _clearKnownBindings() {
    for (final pluginId in _knownPluginIds) {
      _hookRegistry.unregisterPlugin(pluginId);
    }
    _knownPluginIds.clear();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _pluginSubscription?.cancel();
    await _approvalSubscription?.cancel();
    await _pending;
    _clearKnownBindings();
  }
}
