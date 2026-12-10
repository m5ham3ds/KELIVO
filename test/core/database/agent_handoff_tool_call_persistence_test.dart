import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/agent_handoff.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';

void main() {
  late Directory root;
  late ChatDatabaseRepository repository;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('agent_handoff_roundtrip_');
    repository = ChatDatabaseRepository.open(
      file: File('${root.path}/handoff.sqlite'),
    );
    await repository.ensureReady();
  });

  tearDown(() async {
    await repository.close();
    await root.delete(recursive: true);
  });

  test(
    'Agent Handoff result survives ToolCall persistence and database reload',
    () async {
      const delegatedTask = 'summarize the approved project files';
      final startedAt = DateTime.utc(2026, 12, 6, 3);
      final finishedAt = DateTime.utc(2026, 12, 6, 3, 0, 2);
      final sourceDigest =
          AgentHandoffEnvelope.digestText('plugin-package');
      final artifact = AgentHandoffArtifactReference(
        id: 'artifact-persisted-1',
        name: 'project-summary.md',
        sizeBytes: 128,
        sha256: sourceDigest,
        mimeType: 'text/markdown',
      );
      final envelope = AgentHandoffEnvelope(
        handoffId: 'handoff-call-1',
        status: AgentHandoffStatus.succeeded,
        pluginId: 'demo-plugin',
        pluginName: 'Demo Plugin',
        agentName: 'Researcher',
        sourceSha256: sourceDigest,
        taskSha256: AgentHandoffEnvelope.digestText(delegatedTask),
        taskCharacters: delegatedTask.length,
        resultText: 'The project contains three relevant files.',
        startedAtUtc: startedAt,
        finishedAtUtc: finishedAt,
        turns: 2,
        toolCalls: 1,
        durationMs: 2000,
        artifacts: <AgentHandoffArtifactReference>[artifact],
      ).encode();
      final conversation = Conversation(
        id: 'agent-handoff-chat',
        title: 'Agent Handoff',
      );
      final message = ChatMessage(
        id: 'agent-handoff-reply',
        role: 'assistant',
        conversationId: conversation.id,
        parts: [
          ToolCallPart(
            jsonEncode({
              'id': 'handoff-call-1',
              'name': 'plugin_agent_execute',
              'arguments': {
                'plugin_id': 'demo-plugin',
                'agent_name': 'Researcher',
                'task': delegatedTask,
              },
              'content': envelope,
            }),
          ),
        ],
      );

      await repository.putConversation(conversation);
      await repository.putMessage(message);
      await repository.close();
      repository = ChatDatabaseRepository.open(
        file: File('${root.path}/handoff.sqlite'),
      );
      await repository.ensureReady();

      final restored = await repository.getMessage(message.id);
      expect(restored, isNotNull);
      expect(restored!.parts, hasLength(1));
      final payload = jsonDecode(
        (restored.parts.single as ToolCallPart).payloadJson,
      ) as Map<String, dynamic>;
      expect(payload['name'], 'plugin_agent_execute');
      expect(payload['id'], 'handoff-call-1');
      expect(payload['arguments']['task'], delegatedTask);

      final restoredContent = payload['content'] as String;
      expect(restoredContent, isNot(contains(delegatedTask)));
      final decoded = AgentHandoffEnvelope.decode(restoredContent);
      expect(decoded.handoffId, 'handoff-call-1');
      expect(decoded.status, AgentHandoffStatus.succeeded);
      expect(decoded.pluginId, 'demo-plugin');
      expect(decoded.agentName, 'Researcher');
      expect(decoded.sourceSha256, sourceDigest);
      expect(
        decoded.taskSha256,
        AgentHandoffEnvelope.digestText(delegatedTask),
      );
      expect(decoded.taskCharacters, delegatedTask.length);
      expect(decoded.resultText, 'The project contains three relevant files.');
      expect(decoded.turns, 2);
      expect(decoded.toolCalls, 1);
      expect(decoded.artifacts, hasLength(1));
      expect(decoded.artifacts.single.toJson(), artifact.toJson());
    },
  );
}
