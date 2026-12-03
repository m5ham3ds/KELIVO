import 'dart:async';

import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';
import 'package:flutter_test/flutter_test.dart';

const String _digest =
    'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

PluginHookRegistration _registration({
  String pluginId = 'plugin-a',
  String hookId = 'hook-a',
  PluginHookEvent event = PluginHookEvent.beforeTool,
  int priority = 100,
  Duration timeout = const Duration(seconds: 1),
  PluginHookFailurePolicy failurePolicy =
      PluginHookFailurePolicy.continueOnError,
  required PluginHookCallback callback,
}) => PluginHookRegistration(
  pluginId: pluginId,
  hookId: hookId,
  sourceDigest: _digest,
  event: event,
  priority: priority,
  timeout: timeout,
  failurePolicy: failurePolicy,
  callback: callback,
);

void main() {
  test('registrations remain disabled until explicitly approved', () async {
    final registry = PluginHookRegistry();
    var calls = 0;
    registry.register(
      _registration(callback: (_) async { calls++; }),
    );

    expect(registry.isEnabled('plugin-a', 'hook-a'), isFalse);
    final skipped = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(skipped.results, isEmpty);
    expect(calls, 0);

    expect(
      () => registry.enable(
        pluginId: 'plugin-a',
        hookId: 'hook-a',
        approvedSourceDigest: _digest,
        userApproved: false,
      ),
      throwsA(
        isA<PluginHookRegistryException>().having(
          (error) => error.code,
          'code',
          'hook_approval_required',
        ),
      ),
    );
    expect(calls, 0);
  });

  test('enable requires an exact source digest match', () {
    final registry = PluginHookRegistry()
      ..register(_registration(callback: (_) async {}));

    expect(
      () => registry.enable(
        pluginId: 'plugin-a',
        hookId: 'hook-a',
        approvedSourceDigest:
            'sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        userApproved: true,
      ),
      throwsA(
        isA<PluginHookRegistryException>().having(
          (error) => error.code,
          'code',
          'hook_source_digest_changed',
        ),
      ),
    );
  });

  test('dispatch order is priority then Plugin and Hook identity', () async {
    final registry = PluginHookRegistry();
    final order = <String>[];
    registry
      ..register(
        _registration(
          pluginId: 'z-plugin',
          hookId: 'same',
          priority: 20,
          callback: (_) async { order.add('late'); },
        ),
      )
      ..register(
        _registration(
          pluginId: 'b-plugin',
          hookId: 'b',
          priority: 10,
          callback: (_) async { order.add('b'); },
        ),
      )
      ..register(
        _registration(
          pluginId: 'a-plugin',
          hookId: 'z',
          priority: 10,
          callback: (_) async { order.add('a-z'); },
        ),
      )
      ..register(
        _registration(
          pluginId: 'a-plugin',
          hookId: 'a',
          priority: 10,
          callback: (_) async { order.add('a-a'); },
        ),
      );
    for (final item in [
      ['z-plugin', 'same'],
      ['b-plugin', 'b'],
      ['a-plugin', 'z'],
      ['a-plugin', 'a'],
    ]) {
      registry.enable(
        pluginId: item[0],
        hookId: item[1],
        approvedSourceDigest: _digest,
        userApproved: true,
      );
    }

    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(order, ['a-a', 'a-z', 'b', 'late']);
    expect(report.succeededCount, 4);
    expect(report.aborted, isFalse);
  });

  test('handler failure is isolated and later Hooks still run', () async {
    final registry = PluginHookRegistry();
    var laterRan = false;
    registry
      ..register(
        _registration(
          hookId: 'first',
          priority: 1,
          callback: (_) async => throw StateError('sensitive raw detail'),
        ),
      )
      ..register(
        _registration(
          hookId: 'second',
          priority: 2,
          callback: (_) async { laterRan = true; },
        ),
      );
    for (final id in ['first', 'second']) {
      registry.enable(
        pluginId: 'plugin-a',
        hookId: id,
        approvedSourceDigest: _digest,
        userApproved: true,
      );
    }

    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(report.failedCount, 1);
    expect(report.succeededCount, 1);
    expect(report.results.first.errorClass, 'StateError');
    expect(report.results.first.errorClass, isNot(contains('sensitive raw detail')));
    expect(laterRan, isTrue);
    expect(report.aborted, isFalse);
  });

  test('timeout is isolated and later Hooks still run', () async {
    final registry = PluginHookRegistry();
    var laterRan = false;
    registry
      ..register(
        _registration(
          hookId: 'slow',
          priority: 1,
          timeout: const Duration(milliseconds: 10),
          callback: (_) async =>
              Future<void>.delayed(const Duration(milliseconds: 100)),
        ),
      )
      ..register(
        _registration(
          hookId: 'fast',
          priority: 2,
          callback: (_) async { laterRan = true; },
        ),
      );
    for (final id in ['slow', 'fast']) {
      registry.enable(
        pluginId: 'plugin-a',
        hookId: id,
        approvedSourceDigest: _digest,
        userApproved: true,
      );
    }

    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(report.timedOutCount, 1);
    expect(report.succeededCount, 1);
    expect(laterRan, isTrue);
  });

  test('stop-on-failure prevents later Hooks from running', () async {
    final registry = PluginHookRegistry();
    var laterRan = false;
    registry
      ..register(
        _registration(
          hookId: 'stopper',
          priority: 1,
          failurePolicy: PluginHookFailurePolicy.stopEvent,
          callback: (_) async => throw StateError('stop'),
        ),
      )
      ..register(
        _registration(
          hookId: 'later',
          priority: 2,
          callback: (_) async { laterRan = true; },
        ),
      );
    for (final id in ['stopper', 'later']) {
      registry.enable(
        pluginId: 'plugin-a',
        hookId: id,
        approvedSourceDigest: _digest,
        userApproved: true,
      );
    }

    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(report.aborted, isTrue);
    expect(laterRan, isFalse);
    expect(report.results, hasLength(1));
  });

  test('recursive dispatch from a Hook is rejected', () async {
    final registry = PluginHookRegistry();
    registry.register(
      _registration(
        callback: (_) async {
          await registry.dispatch(
            PluginHookContext(event: PluginHookEvent.beforeTool),
          );
        },
      ),
    );
    registry.enable(
      pluginId: 'plugin-a',
      hookId: 'hook-a',
      approvedSourceDigest: _digest,
      userApproved: true,
    );

    final report = await registry.dispatch(
      PluginHookContext(event: PluginHookEvent.beforeTool),
    );
    expect(report.failedCount, 1);
    expect(
      report.results.single.errorClass,
      'PluginHookRegistryException',
    );
  });

  test('validates identity, digest, timeout, priority and duplicate IDs', () {
    final registry = PluginHookRegistry();
    expect(
      () => registry.register(
        _registration(
          hookId: '../unsafe',
          callback: (_) async {},
        ),
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    expect(
      () => registry.register(
        PluginHookRegistration(
          pluginId: 'plugin-a',
          hookId: 'bad-digest',
          sourceDigest: 'not-a-digest',
          event: PluginHookEvent.stop,
          callback: (_) async {},
        ),
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    expect(
      () => registry.register(
        _registration(
          hookId: 'bad-timeout',
          timeout: Duration.zero,
          callback: (_) async {},
        ),
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    expect(
      () => registry.register(
        _registration(
          hookId: 'bad-priority',
          priority: 1001,
          callback: (_) async {},
        ),
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    registry.register(_registration(callback: (_) async {}));
    expect(
      () => registry.register(_registration(callback: (_) async {})),
      throwsA(isA<PluginHookRegistryException>()),
    );
  });

  test('context is JSON-only, bounded and immutable', () {
    final context = PluginHookContext(
      event: PluginHookEvent.sessionStart,
      data: <String, Object?>{
        'nested': <String, Object?>{'value': 'safe'},
      },
    );
    final nested = context.data['nested'] as Map<String, Object?>;
    expect(
      () => nested['value'] = 'changed',
      throwsUnsupportedError,
    );
    expect(
      () => PluginHookContext(
        event: PluginHookEvent.stop,
        data: <String, Object?>{'not_json': Object()},
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
    expect(
      () => PluginHookContext(
        event: PluginHookEvent.stop,
        data: <String, Object?>{
          'large': List<String>.filled(PluginHookRegistry.maxContextBytes, 'x'),
        },
      ),
      throwsA(isA<PluginHookRegistryException>()),
    );
  });
}
