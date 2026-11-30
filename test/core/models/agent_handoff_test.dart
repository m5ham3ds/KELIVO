import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/models/agent_handoff.dart';

const _sourceDigest =
    'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

AgentHandoffEnvelope _envelope({
  AgentHandoffStatus status = AgentHandoffStatus.succeeded,
  String resultText = 'bounded result',
  List<AgentHandoffArtifactReference> artifacts =
      const <AgentHandoffArtifactReference>[],
  String? errorCode,
  String? errorMessage,
}) {
  final started = DateTime.utc(2026, 11, 30, 10);
  return AgentHandoffEnvelope(
    handoffId: 'handoff-123',
    status: status,
    pluginId: 'sample-plugin',
    pluginName: 'Sample Plugin',
    agentName: 'Reviewer',
    sourceSha256: _sourceDigest,
    taskSha256: AgentHandoffEnvelope.digestText('private delegated task'),
    taskCharacters: 'private delegated task'.length,
    resultText: resultText,
    startedAtUtc: started,
    finishedAtUtc: started.add(const Duration(seconds: 2)),
    turns: 2,
    toolCalls: 1,
    durationMs: 2000,
    artifacts: artifacts,
    errorCode: errorCode,
    errorMessage: errorMessage,
  );
}

void main() {
  group('AgentHandoffEnvelope', () {
    test('round-trips the versioned envelope and artifact references', () {
      final artifact = AgentHandoffArtifactReference(
        id: 'artifact-1',
        name: 'summary.txt',
        sizeBytes: 128,
        sha256: _sourceDigest,
        mimeType: 'text/plain',
      );
      final original = _envelope(artifacts: <AgentHandoffArtifactReference>[
        artifact,
      ]);

      final restored = AgentHandoffEnvelope.decode(original.encode());

      expect(restored.handoffId, original.handoffId);
      expect(restored.status, AgentHandoffStatus.succeeded);
      expect(restored.pluginId, original.pluginId);
      expect(restored.agentName, original.agentName);
      expect(restored.sourceSha256, original.sourceSha256);
      expect(restored.taskSha256, original.taskSha256);
      expect(restored.taskCharacters, original.taskCharacters);
      expect(restored.resultText, original.resultText);
      expect(restored.turns, original.turns);
      expect(restored.toolCalls, original.toolCalls);
      expect(restored.durationMs, original.durationMs);
      expect(restored.artifacts.single.toJson(), artifact.toJson());
    });

    test('supports every terminal outcome without accepting success errors', () {
      final outcomes = <AgentHandoffStatus, String?>{
        AgentHandoffStatus.succeeded: null,
        AgentHandoffStatus.failed: 'agent_failed',
        AgentHandoffStatus.denied: 'agent_execution_denied',
        AgentHandoffStatus.cancelled: 'cancelled',
        AgentHandoffStatus.timedOut: 'agent_timeout',
      };

      for (final entry in outcomes.entries) {
        final envelope = _envelope(
          status: entry.key,
          errorCode: entry.value,
          errorMessage: entry.value == null ? null : 'Safe failure summary',
        );
        final restored = AgentHandoffEnvelope.fromJson(
          jsonDecode(envelope.encode()),
        );
        expect(restored.status, entry.key);
        expect(restored.errorCode, entry.value);
      }
    });

    test('does not persist the delegated task or prompt text', () {
      const privateTask = 'private delegated task';
      final encoded = _envelope().encode();

      expect(encoded, isNot(contains(privateTask)));
      expect(encoded, contains(AgentHandoffEnvelope.digestText(privateTask)));
      expect(encoded, isNot(contains('Agent instructions')));
    });

    test('rejects an unsupported schema version', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      json['schema_version'] = 2;

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'agent_handoff_schema_version_unsupported',
          ),
        ),
      );
    });

    test('rejects unknown terminal outcomes', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      json['status'] = 'running';

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsFormatException,
      );
    });

    test('rejects a result whose stored digest does not match its text', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      (json['result'] as Map<String, dynamic>)['sha256'] = _sourceDigest;

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'agent_handoff_result_digest_mismatch',
          ),
        ),
      );
    });

    test('rejects oversized result payloads', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      final result = json['result'] as Map<String, dynamic>;
      final oversized = List<String>.filled(
        AgentHandoffEnvelope.maxResultBytes + 1,
        'x',
      ).join();
      result['text'] = oversized;
      result['sha256'] = AgentHandoffEnvelope.digestText(oversized);

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsFormatException,
      );
    });

    test('rejects envelopes exceeding the encoded byte budget', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      json['ignored_padding'] = List<String>.filled(600000, 'x').join();

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'agent_handoff_envelope_too_large',
          ),
        ),
      );
    });

    test('rejects invalid artifact references and artifact count overflow', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      final result = json['result'] as Map<String, dynamic>;
      result['artifacts'] = <Map<String, Object?>>[
        <String, Object?>{
          'id': 'artifact-invalid',
          'name': '../escape',
          'size_bytes': 1,
          'sha256': _sourceDigest,
        },
      ];

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsFormatException,
      );

      final tooMany = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      (tooMany['result'] as Map<String, dynamic>)['artifacts'] =
          List<Map<String, Object?>>.generate(
            AgentHandoffEnvelope.maxArtifacts + 1,
            (index) => <String, Object?>{
              'id': 'artifact-$index',
              'name': 'file-$index.txt',
              'size_bytes': 1,
              'sha256': _sourceDigest,
            },
          );
      expect(
        () => AgentHandoffEnvelope.fromJson(tooMany),
        throwsFormatException,
      );
    });

    test('rejects failed outcomes without a safe error code', () {
      final json = jsonDecode(
        _envelope(
          status: AgentHandoffStatus.failed,
          errorCode: 'agent_failed',
        ).encode(),
      ) as Map<String, dynamic>;
      json.remove('error');

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsFormatException,
      );
    });

    test('rejects success outcomes carrying a failure code', () {
      final json = jsonDecode(_envelope().encode()) as Map<String, dynamic>;
      json['error'] = <String, Object?>{
        'code': 'unexpected_error',
        'message': 'Unexpected',
      };

      expect(
        () => AgentHandoffEnvelope.fromJson(json),
        throwsFormatException,
      );
    });

    test('rejects malformed JSON before model construction', () {
      expect(
        () => AgentHandoffEnvelope.decode('{"schema_version":'),
        throwsFormatException,
      );
    });
  });
}
