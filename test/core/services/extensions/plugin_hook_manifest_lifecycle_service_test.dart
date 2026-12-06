import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/models/plugin_component.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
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

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
  });

  test('rehydrates enabled Plugin Hook catalog from persisted records', () async {
    await registry.upsert(_plugin());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
    );

    await lifecycle.start();

    expect(hooks.manifestBindingCount, 1);
    final binding = hooks.manifestBindingsForPlugin('demo-plugin').single;
    expect(binding.pluginSourceDigest, _digestB);
    expect(binding.componentDigest, _digestA);
    expect(binding.enabledByDefault, isFalse);

    await lifecycle.dispose();
  });

  test('enable, disable, and uninstall transitions reconcile the catalog', () async {
    await registry.upsert(
      _plugin(status: ExtensionLifecycleStatus.installed),
    );

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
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

    await registry.transition(
      kind: 'plugin',
      id: 'demo-plugin',
      to: ExtensionLifecycleStatus.enabled,
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 1);

    await registry.remove('plugin', 'demo-plugin');
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;
    expect(hooks.manifestBindingCount, 0);

    await lifecycle.dispose();
  });

  test('source updates replace both package and component digests', () async {
    await registry.upsert(_plugin());

    final hooks = PluginHookRegistry();
    final lifecycle = PluginHookManifestLifecycleService(
      registry: registry,
      hookRegistry: hooks,
    );
    await lifecycle.start();

    await registry.upsert(
      _plugin(
        packageDigest: _digestA,
        componentDigest: _digestB,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await lifecycle.waitForIdle;

    final binding = hooks.manifestBindingsForPlugin('demo-plugin').single;
    expect(binding.pluginSourceDigest, _digestA);
    expect(binding.componentDigest, _digestB);

    await lifecycle.dispose();
  });
}
