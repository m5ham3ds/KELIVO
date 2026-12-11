import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_approval_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_manifest_adapter.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_runtime_service.dart';
import 'package:Kelivo/core/services/extensions/plugin_manifest_service.dart';

import '../../../support/business_test_harness.dart';

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;
  late PluginHookApprovalRepository approvals;
  late Directory source;
  late Directory pluginsRoot;
  late PluginManifestService manifestService;
  late ExtensionRecord plugin;

  const hooksJson = r'''{
    "hooks": {
      "PreToolUse": [
        {
          "matcher": "Edit|Write",
          "hooks": [
            {
              "type": "mcp_tool",
              "server_name": "safe-server",
              "tool_name": "audit",
              "arguments": {"scope": "changed-file"},
              "once": true,
              "timeout": 10
            },
            {
              "type": "command",
              "command": "touch /tmp/kelivo-hook-command-must-not-run",
              "timeout": 1
            }
          ]
        }
      ],
      "PostToolUse": [
        {
          "hooks": [
            {
              "type": "mcp_tool",
              "server_name": "safe-server",
              "tool_name": "record",
              "arguments": {"result": "complete"}
            }
          ]
        }
      ]
    }
  }''';

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
    approvals = PluginHookApprovalRepository(
      ExtensionEntityStore(harness.database),
    );
    source = await Directory.systemTemp.createTemp(
      'kelivo-hook-runtime-source-',
    );
    pluginsRoot = await Directory.systemTemp.createTemp(
      'kelivo-hook-runtime-root-',
    );
    manifestService = PluginManifestService(
      registry: registry,
      pluginsRoot: pluginsRoot,
    );

    final manifest = File(
      p.join(source.path, '.claude-plugin', 'plugin.json'),
    );
    await manifest.parent.create(recursive: true);
    await manifest.writeAsString(
      '{"name":"Hook Runtime Fixture","version":"1.0.0","hooks":"hooks/hooks.json"}',
    );
    final hookFile = File(p.join(source.path, 'hooks', 'hooks.json'));
    await hookFile.parent.create(recursive: true);
    await hookFile.writeAsString(hooksJson);

    plugin = await manifestService.installDirectory(sourceDirectory: source);
    await registry.transition(
      kind: 'plugin',
      id: plugin.id,
      to: ExtensionLifecycleStatus.enabled,
    );
    plugin = (await registry.get('plugin', plugin.id))!;
  });

  tearDown(() async {
    if (await source.exists()) await source.delete(recursive: true);
    if (await pluginsRoot.exists()) await pluginsRoot.delete(recursive: true);
  });

  Future<List<PluginHookManifestBinding>> approveCurrentBindings() async {
    final components = await registry.componentsForPlugin(plugin.id);
    final bindings = PluginHookManifestAdapter.adapt(
      pluginId: plugin.id,
      pluginSourceDigest: plugin.digest!,
      components: components,
    ).bindings;
    for (final binding in bindings) {
      await approvals.approve(binding);
    }
    return bindings;
  }

  PluginHookRuntimeService makeRuntime(
    PluginHookRegistry hookRegistry,
    Future<void> Function(PluginHookMcpToolInvocation) executor, {
    PluginHookCommandExecutor? commandExecutor,
  }) {
    return PluginHookRuntimeService(
      registry: registry,
      approvals: approvals,
      hookRegistry: hookRegistry,
      pluginsRoot: pluginsRoot,
      executeMcpTool: executor,
      executeCommand: commandExecutor,
    );
  }

  test('runs approved MCP handlers only and leaves command handlers inert', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final invocations = <PluginHookMcpToolInvocation>[];
    final runtime = makeRuntime(hookRegistry, (invocation) async {
      invocation.cancellation.throwIfCancelled();
      await invocation.verifyCurrent();
      invocations.add(invocation);
    });

    await runtime.synchronize();

    expect(runtime.isSynchronized, isTrue);
    expect(hookRegistry.length, 2);

    final before = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(before.succeededCount, 1);
    expect(invocations, hasLength(1));
    expect(invocations.single.serverName, 'safe-server');
    expect(invocations.single.toolName, 'audit');
    expect(
      invocations.single.arguments,
      <String, dynamic>{'scope': 'changed-file'},
    );

    await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Read'},
      ),
    );
    await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Write'},
      ),
    );
    expect(invocations, hasLength(1));

    final after = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.afterTool,
        data: const <String, Object?>{'tool_name': 'Write'},
      ),
    );
    expect(after.succeededCount, 1);
    expect(invocations, hasLength(2));
    expect(invocations.last.toolName, 'record');
  });

  test('executes an approved command only through the injected runtime adapter', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final commands = <PluginHookCommandInvocation>[];
    final runtime = makeRuntime(
      hookRegistry,
      (_) async {},
      commandExecutor: (invocation) async {
        invocation.cancellation.throwIfCancelled();
        await invocation.verifyCurrent();
        commands.add(invocation);
      },
    );
    await runtime.synchronize();
    expect(commands, isEmpty);
    expect(hookRegistry.length, 2);
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(report.succeededCount, 1);
    expect(commands, hasLength(1));
    expect(commands.single.command, 'touch /tmp/kelivo-hook-command-must-not-run');
    expect(commands.single.pluginId, plugin.id);
    expect(commands.single.eventName, 'PreToolUse');
    expect(commands.single.timeoutSeconds, 1);
    expect(File('/tmp/kelivo-hook-command-must-not-run').existsSync(), isFalse);
  });

  test('command adapter fails closed if the Plugin changes before execution', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    var sideEffects = 0;
    final runtime = makeRuntime(
      hookRegistry,
      (_) async {},
      commandExecutor: (invocation) async {
        final installedHook = File(
          p.join(pluginsRoot.path, plugin.id, 'hooks', 'hooks.json'),
        );
        await installedHook.writeAsString(
          hooksJson.replaceAll('safe-server', 'changed-server'),
        );
        await invocation.verifyCurrent();
        sideEffects++;
      },
    );
    await runtime.synchronize();
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(report.failedCount, 1);
    expect(sideEffects, 0);
  });

  test('command handler fails closed when its Plugin is disabled before the side effect', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    var sideEffects = 0;
    final runtime = makeRuntime(
      hookRegistry,
      (_) async {},
      commandExecutor: (invocation) async {
        await registry.transition(
          kind: 'plugin',
          id: plugin.id,
          to: ExtensionLifecycleStatus.disabled,
        );
        await invocation.verifyCurrent();
        sideEffects++;
      },
    );
    await runtime.synchronize();
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(report.failedCount, 1);
    expect(sideEffects, 0);
  });

  test('command timeout cancels the in-flight Hook invocation', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final cancellationObserved = Completer<void>();
    final runtime = makeRuntime(
      hookRegistry,
      (_) async {},
      commandExecutor: (invocation) async {
        final removeListener = invocation.cancellation.onCancel(() {
          if (!cancellationObserved.isCompleted) cancellationObserved.complete();
        });
        try {
          await cancellationObserved.future;
        } finally {
          removeListener();
        }
      },
    );
    await runtime.synchronize();
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(cancellationObserved.isCompleted, isTrue);
    expect(report.failedCount, 1);
  });

  test('command handlers cannot recursively dispatch another Hook event', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    var recursionBlocked = false;
    final runtime = makeRuntime(
      hookRegistry,
      (_) async {},
      commandExecutor: (invocation) async {
        try {
          await hookRegistry.dispatch(
            PluginHookContext(
              event: PluginHookEvent.beforeTool,
              data: const <String, Object?>{'tool_name': 'Edit'},
            ),
          );
        } on PluginHookRegistryException catch (error) {
          recursionBlocked = error.code == 'hook_recursive_dispatch_blocked';
        }
      },
    );
    await runtime.synchronize();
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );
    expect(report.succeededCount, 1);
    expect(recursionBlocked, isTrue);
  });

  test('does not register callbacks until exact current digests are approved', () async {
    final components = await registry.componentsForPlugin(plugin.id);
    final binding = PluginHookManifestAdapter.adapt(
      pluginId: plugin.id,
      pluginSourceDigest: plugin.digest!,
      components: components,
    ).bindings.first;
    await approvals.approve(
      PluginHookManifestBinding(
        pluginId: binding.pluginId,
        hookId: binding.hookId,
        manifestEventName: binding.manifestEventName,
        pluginSourceDigest: binding.pluginSourceDigest,
        componentDigest: 'sha256:' + List<String>.filled(64, 'f').join(),
        event: binding.event,
        matcherGroupCount: binding.matcherGroupCount,
        handlerCount: binding.handlerCount,
      ),
    );

    final hookRegistry = PluginHookRegistry();
    final invocations = <PluginHookMcpToolInvocation>[];
    final runtime = makeRuntime(
      hookRegistry,
      (invocation) async => invocations.add(invocation),
    );
    await runtime.synchronize();

    expect(hookRegistry.length, 0);
    expect(invocations, isEmpty);
  });

  test('verifies package and Hook file integrity again before an MCP side effect', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final invocations = <PluginHookMcpToolInvocation>[];
    final runtime = makeRuntime(hookRegistry, (invocation) async {
      await invocation.verifyCurrent();
      invocations.add(invocation);
    });
    await runtime.synchronize();

    final installedHook = File(
      p.join(pluginsRoot.path, plugin.id, 'hooks', 'hooks.json'),
    );
    await installedHook.writeAsString(
      hooksJson.replaceAll('safe-server', 'mutated-server'),
    );

    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );

    expect(report.failedCount, 1);
    expect(invocations, isEmpty);
  });

  test('rechecks Plugin enabled state after the runtime was synchronized', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final invocations = <PluginHookMcpToolInvocation>[];
    final runtime = makeRuntime(hookRegistry, (invocation) async {
      await invocation.verifyCurrent();
      invocations.add(invocation);
    });
    await runtime.synchronize();

    await registry.transition(
      kind: 'plugin',
      id: plugin.id,
      to: ExtensionLifecycleStatus.disabled,
    );
    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );

    expect(report.failedCount, 1);
    expect(invocations, isEmpty);
  });

  test('a revoked approval is checked again immediately before execution', () async {
    final bindings = await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    var calls = 0;
    final runtime = makeRuntime(hookRegistry, (invocation) async {
      await approvals.revoke(
        pluginId: invocation.pluginId,
        hookId: invocation.hookId,
      );
      await invocation.verifyCurrent();
      calls++;
    });
    await runtime.synchronize();

    final report = await hookRegistry.dispatch(
      PluginHookContext(
        event: PluginHookEvent.beforeTool,
        data: const <String, Object?>{'tool_name': 'Edit'},
      ),
    );

    expect(report.failedCount, 1);
    expect(calls, 0);
    expect(bindings, isNotEmpty);
  });

  test('unregisters callbacks when the Plugin is not enabled at synchronization', () async {
    await approveCurrentBindings();
    final hookRegistry = PluginHookRegistry();
    final invocations = <PluginHookMcpToolInvocation>[];
    await registry.transition(
      kind: 'plugin',
      id: plugin.id,
      to: ExtensionLifecycleStatus.disabled,
    );
    final runtime = makeRuntime(
      hookRegistry,
      (invocation) async => invocations.add(invocation),
    );

    await runtime.synchronize();

    expect(hookRegistry.length, 0);
    expect(invocations, isEmpty);
  });
}
