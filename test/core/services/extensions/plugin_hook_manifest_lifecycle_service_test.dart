import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/models/plugin_component.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_approval_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_manifest_adapter.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_manifest_lifecycle_service.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';

import '../../../support/business_test_harness.dart';

const String _digestA =
    'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _digestB =
    'sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

PluginComponentDescriptor _hookComponent({String digest = _digestA}) =>
    PluginComponentDescriptor(
      kind: 'hook',
      name: 'hooks',
      relativePath: 'hooks/hooks.json',
      status: 'disabled_by_default',
      digest: digest,
      sizeBytes: 128,
      hookMetadata: <String, Object?>{
        'schemaVersion': 1,
        'parseStatus': 'valid',
        'eventCount': 1,
        'matcherGroupCount': 1,
        'handlerCount': 1,
        'unsupportedHandlerCount': 0,
        'events': <Map<String, Object?>>[
          <String, Object?>{
            'eventName': 'SessionStart',
            'matcherGroupCount': 1,
            'handlerCount': 1,
          },
        ],
        'handlerTypes': <String>['command'],
        'unsupportedHandlerTypes': <String>[],
        'warningCodes': <String>[],
      },
    );

ExtensionRecord _plugin({
  String id = 'demo-plugin',
  ExtensionLifecycleStatus status = ExtensionLifecycleStatus.enabled,
  String packageDigest = _digestB,
  String componentDigest = _digestA,
}) => ExtensionRecord(
  id: id,
  kind: 'plugin',
  name: 'Demo Plugin',
  source: const ExtensionSource(type: 'local'),
  status: status,
  updatedAt: DateTime.utc(2026, 12, 6),
  digest: packageDigest,
  metadata: <String, Object?>{
    'components': <Map<String, Object?>>[
      _hookComponent(digest: componentDigest).toJson(),
    ],
  },
);

PluginHookManifestBinding _bindingFor({
  String packageDigest = _digestB,
  String componentDigest = _digestA,
}) =>
    PluginHookManifestAdapter.adapt(
      pluginId: 'demo-plugin',
      pluginSourceDigest: packageDigest,
      components: <PluginComponentDescriptor>[
        _hookComponent(digest: componentDigest),
      ],
    ).bindings.single;

PluginHookRegistration _runtimeRegistration(
  PluginHookManifestBinding binding, {
  required PluginHookCallback callback,
}) =>
    PluginHookRegistration(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      sourceDigest: binding.pluginSourceDigest,
      componentDigest: binding.componentDigest,
      event: binding.event,
      callback: callback,
    );

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;
  late PluginHookApprovalRepository approvals;

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
    approvals = PluginHookApprovalRepository(
      ExtensionEntityStore(harness.database),
    );
  });

  test('rehydrates only explicitly approved bindings from persisted records', () async {
    await registry.upsert(_plugin());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );

    await lifecycle.start();
    expect(hooks.manifestBindingCount, 0);

    final binding = _bindingFor();
    await approvals.approve(binding);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;

    expect(hooks.manifestBindingCount, 1);
    final restored = hooks.manifestBindingsForPlugin('demo-plugin').single;
    expect(restored.pluginSourceDigest, _digestB);
    expect(restored.componentDigest, _digestA);
    expect(restored.enabledByDefault, isFalse);

    final dispatch = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(dispatch.results, isEmpty);

    await lifecycle.dispose();
  });

  test('enable, disable, and uninstall reconcile bindings and consent', () async {
    await registry.upsert(
      _plugin(status: ExtensionLifecycleStatus.installed),
    );
    await approvals.approve(_bindingFor());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );

    await lifecycle.start();
    expect(hooks.manifestBindingCount, 0);

    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.enabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 1);

    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.disabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 0);
    expect(await approvals.listForPlugin('demo-plugin'), hasLength(1));

    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.enabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 1);

    await registry.remove('plugin', 'demo-plugin');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 0);
    expect(await approvals.listForPlugin('demo-plugin'), isEmpty);

    await lifecycle.dispose();
  });


  test('removes orphaned approvals on startup after interrupted uninstall', () async {
    await approvals.approve(_bindingFor());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );

    await lifecycle.start();
    await lifecycle.waitForIdle;

    expect(hooks.manifestBindingCount, 0);
    expect(await approvals.listForPlugin('demo-plugin'), isEmpty);

    await lifecycle.dispose();
  });

  test('disabling a Plugin unregisters its executable Hook callbacks', () async {
    await registry.upsert(_plugin());
    final binding = _bindingFor();
    await approvals.approve(binding);

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );
    await lifecycle.start();
    await lifecycle.waitForIdle;

    var calls = 0;
    hooks.register(
      _runtimeRegistration(
        binding,
        callback: (_) async {
          calls++;
        },
      ),
    );
    hooks.enable(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      approvedSourceDigest: binding.pluginSourceDigest,
      userApproved: true,
    );
    final beforeDisable = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(beforeDisable.succeededCount, 1);
    expect(calls, 1);

    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.disabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;

    expect(hooks.length, 0);
    expect(hooks.isEnabled(binding.pluginId, binding.hookId), isFalse);
    expect(hooks.manifestBindingCount, 0);
    expect(await approvals.listForPlugin('demo-plugin'), hasLength(1));
    final afterDisable = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(afterDisable.results, isEmpty);
    expect(calls, 1);

    // Re-enabling restores only the inert approved descriptor, never the
    // removed executable callback.
    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.enabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 1);
    expect(hooks.length, 0);
    final afterReenable = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(afterReenable.results, isEmpty);
    expect(calls, 1);

    await lifecycle.dispose();
  });

  test('component digest changes unregister callbacks even when package digest is unchanged', () async {
    await registry.upsert(_plugin());
    final binding = _bindingFor();
    await approvals.approve(binding);

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );
    await lifecycle.start();
    await lifecycle.waitForIdle;

    var calls = 0;
    hooks.register(
      _runtimeRegistration(
        binding,
        callback: (_) async {
          calls++;
        },
      ),
    );
    hooks.enable(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      approvedSourceDigest: binding.pluginSourceDigest,
      userApproved: true,
    );

    // Only the individual hooks file changed; the package digest is stable.
    await registry.upsert(
      _plugin(
        packageDigest: _digestB,
        componentDigest: _digestB,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;

    expect(hooks.length, 0);
    expect(hooks.isEnabled(binding.pluginId, binding.hookId), isFalse);
    expect(hooks.manifestBindingCount, 0);
    final dispatch = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(dispatch.results, isEmpty);
    expect(calls, 0);

    await lifecycle.dispose();
  });

  test('revoking Hook consent unregisters the matching runtime callback', () async {
    await registry.upsert(_plugin());
    final binding = _bindingFor();
    await approvals.approve(binding);

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );
    await lifecycle.start();
    await lifecycle.waitForIdle;

    var calls = 0;
    hooks.register(
      _runtimeRegistration(
        binding,
        callback: (_) async {
          calls++;
        },
      ),
    );
    hooks.enable(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      approvedSourceDigest: binding.pluginSourceDigest,
      userApproved: true,
    );

    await approvals.revoke(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;

    expect(hooks.length, 0);
    expect(hooks.isEnabled(binding.pluginId, binding.hookId), isFalse);
    expect(hooks.manifestBindingCount, 0);
    final dispatch = await hooks.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(dispatch.results, isEmpty);
    expect(calls, 0);

    await lifecycle.dispose();
  });

  test('source updates invalidate old consent until the changed digests are approved', () async {
    await registry.upsert(_plugin());
    await approvals.approve(_bindingFor());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
      approvals: approvals,
    );
    await lifecycle.start();
    expect(hooks.manifestBindingCount, 1);

    await registry.upsert(
      _plugin(
        packageDigest: _digestA,
        componentDigest: _digestB,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;

    expect(hooks.manifestBindingCount, 0);
    expect(await approvals.listForPlugin('demo-plugin'), isEmpty);

    final updatedBinding = _bindingFor(
      packageDigest: _digestA,
      componentDigest: _digestB,
    );
    await approvals.approve(updatedBinding);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await lifecycle.waitForIdle;

    final restored = hooks.manifestBindingsForPlugin('demo-plugin').single;
    expect(restored.pluginSourceDigest, _digestA);
    expect(restored.componentDigest, _digestB);

    await lifecycle.dispose();
  });
}
