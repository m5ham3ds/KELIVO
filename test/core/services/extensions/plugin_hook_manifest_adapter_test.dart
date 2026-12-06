import 'package:Kelivo/core/models/plugin_component.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_manifest_adapter.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';
import 'package:flutter_test/flutter_test.dart';

const String _digestA =
    'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _digestB =
    'sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

PluginComponentDescriptor _hookComponent({
  String relativePath = 'hooks/hooks.json',
  String digest = _digestA,
  String status = 'disabled_by_default',
  String parseStatus = 'valid',
  List<Map<String, Object?>>? events,
}) => PluginComponentDescriptor(
  kind: 'hook',
  name: 'hooks',
  relativePath: relativePath,
  status: status,
  digest: digest,
  sizeBytes: 128,
  hookMetadata: <String, Object?>{
    'schemaVersion': 1,
    'parseStatus': parseStatus,
    'eventCount': events?.length ?? 0,
    'matcherGroupCount': 4,
    'handlerCount': 4,
    'unsupportedHandlerCount': 0,
    'events': events ??
        <Map<String, Object?>>[
          <String, Object?>{
            'eventName': 'SessionStart',
            'matcherGroupCount': 1,
            'handlerCount': 1,
          },
          <String, Object?>{
            'eventName': 'PreToolUse',
            'matcherGroupCount': 2,
            'handlerCount': 2,
          },
          <String, Object?>{
            'eventName': 'FutureEvent',
            'matcherGroupCount': 1,
            'handlerCount': 1,
          },
        ],
    'handlerTypes': <String>['command'],
    'unsupportedHandlerTypes': <String>[],
    'warningCodes': <String>[],
  },
);

void main() {
  test('maps only exact whitelisted manifest events into inert bindings', () {
    final result = PluginHookManifestAdapter.adapt(
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestB,
      components: <PluginComponentDescriptor>[_hookComponent()],
    );

    expect(result.bindings, hasLength(2));
    expect(
      result.bindings.map((item) => item.manifestEventName).toList(),
      <String>['PreToolUse', 'SessionStart'],
    );
    expect(
      result.bindings.map((item) => item.event).toSet(),
      <PluginHookEvent>{
        PluginHookEvent.beforeTool,
        PluginHookEvent.sessionStart,
      },
    );
    expect(result.unmappedEventNames, <String>['FutureEvent']);
    expect(result.bindings.every((item) => !item.enabledByDefault), isTrue);
    expect(result.bindings.every((item) => item.requiresUserApproval), isTrue);
    expect(result.bindings.every((item) => item.pluginSourceDigest == _digestB), isTrue);
    expect(result.bindings.every((item) => item.componentDigest == _digestA), isTrue);
    expect(result.bindings.first.toJson().keys, containsAll([
      'pluginId',
      'hookId',
      'manifestEventName',
      'pluginSourceDigest',
      'componentDigest',
      'event',
      'matcherGroupCount',
      'handlerCount',
      'enabledByDefault',
      'requiresUserApproval',
    ]));
  });

  test('does not bind invalid or non-disabled Hook components', () {
    final result = PluginHookManifestAdapter.adapt(
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestB,
      components: <PluginComponentDescriptor>[
        _hookComponent(parseStatus: 'invalid'),
        _hookComponent(relativePath: 'hooks/active.json', status: 'inspect_only'),
      ],
    );

    expect(result.bindings, isEmpty);
    expect(result.ignoredComponents, 2);
  });

  test('malformed summaries fail closed instead of guessing event mappings', () {
    expect(
      () => PluginHookManifestAdapter.adapt(
        pluginId: 'demo-plugin',
        pluginSourceDigest: _digestB,
        components: <PluginComponentDescriptor>[
          _hookComponent(
            events: <Map<String, Object?>>[
              <String, Object?>{
                'eventName': 'PreToolUse',
                'matcherGroupCount': -1,
                'handlerCount': 1,
              },
            ],
          ),
        ],
      ),
      throwsFormatException,
    );
  });

  test('reconciliation replaces stale digests and disabled Plugins lose catalog entries', () {
    final registry = PluginHookRegistry();
    final first = PluginHookManifestAdapter.reconcile(
      registry: registry,
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestA,
      components: <PluginComponentDescriptor>[_hookComponent()],
      pluginEnabled: true,
    );

    expect(first.bindings, hasLength(2));
    expect(registry.manifestBindingCount, 2);
    expect(
      registry.manifestBindingsForPlugin('demo-plugin').first.pluginSourceDigest,
      _digestA,
    );

    final second = PluginHookManifestAdapter.reconcile(
      registry: registry,
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestA,
      components: <PluginComponentDescriptor>[
        _hookComponent(digest: _digestB),
      ],
      pluginEnabled: true,
    );
    expect(second.bindings, hasLength(2));
    expect(
      registry.manifestBindingsForPlugin('demo-plugin')
          .every((item) => item.pluginSourceDigest == _digestA &&
              item.componentDigest == _digestB),
      isTrue,
    );

    PluginHookManifestAdapter.reconcile(
      registry: registry,
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestA,
      components: <PluginComponentDescriptor>[
        _hookComponent(digest: _digestB),
      ],
      pluginEnabled: false,
    );
    expect(registry.manifestBindingCount, 0);
  });

  test('manifest catalog never becomes executable or dispatchable by itself', () async {
    final registry = PluginHookRegistry();
    PluginHookManifestAdapter.reconcile(
      registry: registry,
      pluginId: 'demo-plugin',
      pluginSourceDigest: _digestB,
      components: <PluginComponentDescriptor>[_hookComponent()],
      pluginEnabled: true,
    );

    expect(
      () => registry.enable(
        pluginId: 'demo-plugin',
        hookId: registry.manifestBindingsForPlugin('demo-plugin').first.hookId,
        approvedSourceDigest: _digestA,
        userApproved: true,
      ),
      throwsA(
        isA<PluginHookRegistryException>().having(
          (error) => error.code,
          'code',
          'hook_not_registered',
        ),
      ),
    );
    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.sessionStart),
    );
    expect(report.results, isEmpty);
    expect(registry.manifestBindingCount, 2);
  });

  test('adapter validates Plugin identity and both source digests', () {
    expect(
      () => PluginHookManifestAdapter.adapt(
        pluginId: '../unsafe',
        pluginSourceDigest: _digestB,
        components: <PluginComponentDescriptor>[_hookComponent()],
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    expect(
      () => PluginHookManifestAdapter.adapt(
        pluginId: 'demo-plugin',
        pluginSourceDigest: 'invalid',
        components: <PluginComponentDescriptor>[_hookComponent()],
      ),
      throwsFormatException,
    );
    expect(
      () => PluginHookManifestAdapter.adapt(
        pluginId: 'demo-plugin',
        pluginSourceDigest: _digestB,
        components: <PluginComponentDescriptor>[
          _hookComponent(digest: 'invalid'),
        ],
      ),
      throwsFormatException,
    );
  });
}
