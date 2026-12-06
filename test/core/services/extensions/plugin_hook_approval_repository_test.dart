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
  String hookId = 'manifest-sessionstart-0123456789abcdef01234567',
}) =>
    PluginHookManifestBinding(
      pluginId: pluginId,
      hookId: hookId,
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


  test('hashed storage identities cannot collide on delimiter boundaries', () async {
    final first = _binding(pluginId: 'repo--one', hookId: 'two');
    final second = _binding(pluginId: 'repo', hookId: 'one--two');

    await approvals.approve(first);
    await approvals.approve(second);

    expect(
      first.pluginId + '--' + first.hookId,
      second.pluginId + '--' + second.hookId,
    );
    expect(first.key, isNot(second.key));
    expect(await approvals.isApproved(first), isTrue);
    expect(await approvals.isApproved(second), isTrue);
    expect(await approvals.listForPlugin('repo--one'), hasLength(1));
    expect(await approvals.listForPlugin('repo'), hasLength(1));
  });

  test('reads and migrates the legacy delimiter-based approval key', () async {
    final binding = _binding();
    final approval = PluginHookApproval(
      pluginId: binding.pluginId,
      hookId: binding.hookId,
      manifestEventName: binding.manifestEventName,
      pluginSourceDigest: binding.pluginSourceDigest,
      componentDigest: binding.componentDigest,
      approvedAtUtc: DateTime.utc(2026, 12, 6),
    );
    final store = ExtensionEntityStore(harness.database);
    await store.upsert(
      PluginHookApprovalRepository.storageKind,
      approval.legacyStorageId,
      Map<String, dynamic>.from(approval.toJson()),
      ownerId: binding.pluginId,
    );

    expect(await approvals.isApproved(binding), isTrue);
    await approvals.approve(binding);
    expect(
      await store.get(
        PluginHookApprovalRepository.storageKind,
        approval.legacyStorageId,
      ),
      isNull,
    );
    expect(
      await store.get(
        PluginHookApprovalRepository.storageKind,
        approval.storageId,
      ),
      isNotNull,
    );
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
