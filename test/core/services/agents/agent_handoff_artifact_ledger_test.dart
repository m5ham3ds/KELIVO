import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/services/agents/agent_handoff_artifact_ledger.dart';
import 'package:Kelivo/core/services/workspace/workspace_paths.dart';

import '../../../support/business_test_harness.dart';

void main() {
  late BusinessTestHarness harness;
  late Directory root;
  late Directory workspace;
  late Directory session;
  late Directory skills;
  late Directory artifactRoot;
  late AgentHandoffArtifactLedger ledger;

  setUp(() async {
    harness = await createBusinessTestHarness();
    root = await Directory.systemTemp.createTemp(
      'kelivo-agent-artifact-ledger-test-',
    );
    workspace = Directory(p.join(root.path, 'workspace'));
    session = Directory(p.join(root.path, 'conversation'));
    skills = Directory(p.join(root.path, 'skills'));
    artifactRoot = Directory(p.join(root.path, 'private-artifacts'));
    await workspace.create(recursive: true);
    await session.create(recursive: true);
    await skills.create(recursive: true);
    await artifactRoot.create(recursive: true);
    ledger = AgentHandoffArtifactLedger(
      store: ExtensionEntityStore(harness.database),
      paths: WorkspacePaths.sandboxed(
        workspaceHostRoot: workspace.path,
        sessionHostDir: session.path,
        skillsHostDir: skills.path,
      ),
      artifactRoot: artifactRoot,
      conversationId: 'conversation-1',
    );
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('registers immutable conversation snapshots and verifies every read', () async {
    final source = File(p.join(workspace.path, 'reports', 'summary.md'));
    await source.parent.create(recursive: true);
    await source.writeAsString('Original Agent report.');

    final reference = await ledger.register(
      handoffId: 'handoff-1',
      path: '/workspace/reports/summary.md',
      name: 'summary.md',
    );
    expect(reference.id, isNotEmpty);
    expect(reference.name, 'summary.md');
    expect(reference.sizeBytes, greaterThan(0));
    expect(reference.sha256, startsWith('sha256:'));
    expect(reference.mimeType, 'text/markdown');

    final snapshot = await ledger.resolve(
      handoffId: 'handoff-1',
      reference: reference,
    );
    expect(await snapshot.readAsString(), 'Original Agent report.');
    expect(p.isWithin(workspace.path, snapshot.path), isFalse);
    expect(p.isWithin(session.path, snapshot.path), isFalse);

    await source.writeAsString('Changed after publishing.');
    expect(await snapshot.readAsString(), 'Original Agent report.');

    final listed = await ledger.listForHandoff(handoffId: 'handoff-1');
    expect(listed, hasLength(1));
    expect(listed.single.toJson(), reference.toJson());
  });

  test('rejects non-workspace paths, traversal, and symbolic links', () async {
    final outsideChat = File(p.join(session.path, 'private.txt'));
    await outsideChat.writeAsString('not publishable');

    await expectLater(
      ledger.register(
        handoffId: 'handoff-2',
        path: '/chat/private.txt',
        name: 'private.txt',
      ),
      throwsA(isA<FormatException>()),
    );

    await expectLater(
      ledger.register(
        handoffId: 'handoff-2',
        path: '../private.txt',
        name: 'private.txt',
      ),
      throwsA(isA<Exception>()),
    );

    final target = File(p.join(workspace.path, 'original.md'));
    await target.writeAsString('regular workspace file');
    final link = Link(p.join(workspace.path, 'linked.md'));
    await link.create(target.path);

    await expectLater(
      ledger.register(
        handoffId: 'handoff-2',
        path: '/workspace/linked.md',
        name: 'linked.md',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(await target.exists(), isTrue);
  });

  test('detects a modified or replaced artifact snapshot by digest', () async {
    final source = File(p.join(workspace.path, 'report.txt'));
    await source.writeAsString('Verified contents.');

    final reference = await ledger.register(
      handoffId: 'handoff-3',
      path: '/workspace/report.txt',
      name: 'report.txt',
    );
    final snapshot = await ledger.resolve(
      handoffId: 'handoff-3',
      reference: reference,
    );
    await snapshot.writeAsString('Tampered contents.');

    await expectLater(
      ledger.resolve(handoffId: 'handoff-3', reference: reference),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'agent_artifact_integrity_mismatch',
        ),
      ),
    );
  });

  test('discard removes only private snapshots and metadata, never workspace files', () async {
    final source = File(p.join(workspace.path, 'deliverable.txt'));
    await source.writeAsString('Keep the original workspace file.');

    final reference = await ledger.register(
      handoffId: 'handoff-4',
      path: '/workspace/deliverable.txt',
      name: 'deliverable.txt',
    );
    final snapshot = await ledger.resolve(
      handoffId: 'handoff-4',
      reference: reference,
    );

    await ledger.discardHandoff(handoffId: 'handoff-4');

    expect(await source.exists(), isTrue);
    expect(await source.readAsString(), 'Keep the original workspace file.');
    expect(await snapshot.exists(), isFalse);
    expect(await ledger.listForHandoff(handoffId: 'handoff-4'), isEmpty);
  });
}
