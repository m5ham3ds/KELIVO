import 'dart:async';

import '../../models/extension_record.dart';
import '../../models/plugin_component.dart';
import 'extension_registry_repository.dart';
import 'plugin_hook_manifest_adapter.dart';
import 'plugin_hook_registry.dart';

/// Keeps the in-memory Hook manifest catalog aligned with persisted Plugin
/// lifecycle state. Catalog entries stay inert; this service never registers
/// callbacks, asks for approvals, or executes manifest handlers.
final class PluginHookManifestLifecycleService {
  PluginHookManifestLifecycleService({
    required ExtensionRegistryRepository registry,
    required PluginHookRegistry hookRegistry,
  }) : _registry = registry,
       _hookRegistry = hookRegistry;

  final ExtensionRegistryRepository _registry;
  final PluginHookRegistry _hookRegistry;
  final Set<String> _knownPluginIds = <String>{};
  final Completer<void> _ready = Completer<void>();

  StreamSubscription<List<ExtensionRecord>>? _subscription;
  Future<void> _pending = Future<void>.value();
  bool _disposed = false;

  /// Completes after the first persisted Plugin snapshot has been reconciled.
  Future<void> start() {
    if (_subscription != null) return _ready.future;
    _subscription = _registry.watch(kind: 'plugin').listen(
      _acceptSnapshot,
      onError: (Object error) {
        _clearKnownBindings();
        if (!_ready.isCompleted) _ready.complete();
      },
    );
    return _ready.future;
  }

  /// Exposes the queued reconciliation boundary for deterministic tests.
  Future<void> get waitForIdle => _pending;

  void _acceptSnapshot(List<ExtensionRecord> plugins) {
    if (_disposed) return;
    _pending = _pending
        .then((_) => _synchronize(plugins))
        .catchError((Object error) {
          _clearKnownBindings();
          if (!_ready.isCompleted) _ready.complete();
        });
  }

  Future<void> _synchronize(List<ExtensionRecord> plugins) async {
    if (_disposed) return;

    final byId = <String, ExtensionRecord>{
      for (final plugin in plugins) plugin.id: plugin,
    };
    final currentIds = byId.keys.toSet();
    final affectedIds = <String>{..._knownPluginIds, ...currentIds};

    for (final pluginId in affectedIds) {
      final plugin = byId[pluginId];
      if (plugin == null ||
          plugin.status != ExtensionLifecycleStatus.enabled) {
        _hookRegistry.removeManifestBindingsForPlugin(pluginId);
        continue;
      }

      try {
        final components = _readComponents(plugin);
        PluginHookManifestAdapter.reconcile(
          registry: _hookRegistry,
          pluginId: plugin.id,
          pluginSourceDigest: plugin.digest ?? '',
          components: components,
          pluginEnabled: true,
        );
      } on Object {
        // Invalid or stale metadata must fail closed for this Plugin only.
        _hookRegistry.removeManifestBindingsForPlugin(pluginId);
      }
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
      _hookRegistry.removeManifestBindingsForPlugin(pluginId);
    }
    _knownPluginIds.clear();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _subscription?.cancel();
    _clearKnownBindings();
  }
}
