import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_approval_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';

import '../../../support/business_test_harness.dart';

const String _pluginDigest =
    'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _componentDigest =
    'sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

PluginHookManifestBinding _binding({
  String pluginId = 'demo-plugin',
  String pluginDigest = _pluginDigest,
  String componentDigest = _componentDigest,
}) =>
    PluginHookManifestBinding(
      pluginId: pluginId,
      hookId: 'manifest-sessionstart-0123456789abcdef01234567',
      manifestEventName: 'SessionStart',
      pluginSourceDigest: pluginDigest,
      componentDigest: componentDigest,
      event: PluginHookEvent.sessionStart,
      matcherGroupCount: 1,
      handlerCount: 1,
    );

void main() {
  late BusinessTestHarness harness;
  late PluginHookApprovalRepository approvals;

  setUp(() async {
    harness = await createBusinessTestHarness();
    approvals = PluginHookApprovalRepository(
      ExtensionEntityStore(harness.database),
    );
  });

  test('stores durable consent bound to exact Plugin and Hook digests', () async {
    final binding = _binding();
    expect(await approvals.isApproved(binding), isFalse);

    await approvals.approve(binding);

    expect(await approvals.isApproved(binding), isTrue);
    expect(await approvals.isApproved(
      _binding(pluginDigest: _componentDigest),
    ), isFalse);
    expect(await approvals.isApproved(
      _binding(componentDigest: _pluginDigest),
    ), isFalse);

    final saved = await approvals.listForPlugin('demo-plugin');
    expect(saved, hasLength(1));
    expect(saved.single.matches(binding), isTrue);
    expect(saved.single.approvedAtUtc.isUtc, isTrue);
  });

  test('revokes one Hook approval without affecting other Plugin identities', () async {
    final first = _binding();
    final second = _binding(pluginId: 'other-plugin');
    await approvals.approve(first);
    await approvals.approve(second);

    await approvals.revoke(
      pluginId: first.pluginId,
      hookId: first.hookId,
    );

    expect(await approvals.isApproved(first), isFalse);
    expect(await approvals.isApproved(second), isTrue);
  });

  test('removes every saved approval owned by an uninstalled Plugin', () async {
    final first = _binding();
    final second = _binding(
      pluginId: 'other-plugin',
      pluginDigest: _componentDigest,
    );
    await approvals.approve(first);
    await approvals.approve(second);

    await approvals.removeForPlugin('demo-plugin');

    expect(await approvals.listForPlugin('demo-plugin'), isEmpty);
    expect(await approvals.isApproved(second), isTrue);
  });
}
