import 'dart:convert';

import 'package:crypto/crypto.dart';

enum AgentHandoffStatus {
  succeeded,
  failed,
  denied,
  cancelled,
  timedOut;

  String get wireValue => switch (this) {
    AgentHandoffStatus.timedOut => 'timed_out',
    _ => name,
  };
}

/// A reference to an already-created, independently verified artifact.
/// The envelope carries references and hashes, never artifact bytes.
final class AgentHandoffArtifactReference {
  const AgentHandoffArtifactReference({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.sha256,
    this.mimeType,
  });

  final String id;
  final String name;
  final int sizeBytes;
  final String sha256;
  final String? mimeType;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'size_bytes': sizeBytes,
    'sha256': sha256,
    if (mimeType != null) 'mime_type': mimeType,
  };

  void validate() {
    if (id.isEmpty ||
        id.length > 160 ||
        id.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
        name.isEmpty ||
        name.length > 256 ||
        name.contains('/') ||
        name.contains('\\') ||
        name == '.' ||
        name == '..' ||
        sizeBytes < 0 ||
        !_isSha256(sha256) ||
        (mimeType != null &&
            (mimeType!.isEmpty || mimeType!.length > 160))) {
      throw const FormatException('agent_handoff_artifact_invalid');
    }
  }
}

/// Versioned durable result stored in the parent tool-call transcript.
/// It deliberately stores digests and artifact references rather than copying
/// parent prompts, credentials, Plugin files, or raw artifact bytes.
final class AgentHandoffEnvelope {
  const AgentHandoffEnvelope({
    required this.handoffId,
    required this.status,
    required this.pluginId,
    required this.pluginName,
    required this.agentName,
    required this.sourceSha256,
    required this.taskSha256,
    required this.taskCharacters,
    required this.resultText,
    required this.startedAtUtc,
    required this.finishedAtUtc,
    required this.turns,
    required this.toolCalls,
    required this.durationMs,
    this.artifacts = const <AgentHandoffArtifactReference>[],
    this.errorCode,
    this.errorMessage,
  });

  static const int schemaVersion = 1;
  static const int maxResultBytes = 64 * 1024;
  static const int maxEnvelopeBytes = 512 * 1024;
  static const int maxArtifacts = 32;

  final String handoffId;
  final AgentHandoffStatus status;
  final String pluginId;
  final String pluginName;
  final String agentName;
  final String sourceSha256;
  final String taskSha256;
  final int taskCharacters;
  final String resultText;
  final DateTime startedAtUtc;
  final DateTime finishedAtUtc;
  final int turns;
  final int toolCalls;
  final int durationMs;
  final List<AgentHandoffArtifactReference> artifacts;
  final String? errorCode;
  final String? errorMessage;

  static String digestText(String value) =>
      'sha256:${sha256.convert(utf8.encode(value))}';

  Map<String, Object?> toJson() {
    validate();
    return <String, Object?>{
      'schema_version': schemaVersion,
      'handoff_id': handoffId,
      'status': status.wireValue,
      'plugin': <String, Object?>{
        'id': pluginId,
        'name': pluginName,
      },
      'agent': <String, Object?>{
        'name': agentName,
        'source_sha256': sourceSha256,
      },
      'task': <String, Object?>{
        'sha256': taskSha256,
        'characters': taskCharacters,
      },
      'result': <String, Object?>{
        'text': resultText,
        'sha256': digestText(resultText),
        'artifacts': <Map<String, Object?>>[
          for (final artifact in artifacts) artifact.toJson(),
        ],
      },
      'usage': <String, Object?>{
        'turns': turns,
        'tool_calls': toolCalls,
        'duration_ms': durationMs,
      },
      'started_at_utc': startedAtUtc.toUtc().toIso8601String(),
      'finished_at_utc': finishedAtUtc.toUtc().toIso8601String(),
      if (errorCode != null)
        'error': <String, Object?>{
          'code': errorCode,
          'message': errorMessage ?? 'Agent execution did not complete.',
        },
    };
  }

  String encode() {
    final encoded = jsonEncode(toJson());
    if (utf8.encode(encoded).length > maxEnvelopeBytes) {
      throw const FormatException('agent_handoff_envelope_too_large');
    }
    return encoded;
  }

  void validate() {
    if (handoffId.trim().isEmpty ||
        handoffId.length > 160 ||
        handoffId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
        !RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$').hasMatch(pluginId) ||
        pluginName.trim().isEmpty ||
        pluginName.length > 160 ||
        agentName.trim().isEmpty ||
        agentName.length > 160 ||
        !_isSha256(sourceSha256) ||
        !_isSha256(taskSha256) ||
        taskCharacters < 1 ||
        taskCharacters > 8192 ||
        utf8.encode(resultText).length > maxResultBytes ||
        !startedAtUtc.isUtc ||
        !finishedAtUtc.isUtc ||
        finishedAtUtc.isBefore(startedAtUtc) ||
        turns < 0 ||
        turns > 25 ||
        toolCalls < 0 ||
        toolCalls > 64 ||
        durationMs < 0 ||
        artifacts.length > maxArtifacts ||
        (errorCode != null &&
            !RegExp(r'^[a-z0-9][a-z0-9_.-]{0,79}$').hasMatch(errorCode!)) ||
        (errorMessage != null && errorMessage!.length > 512)) {
      throw const FormatException('agent_handoff_envelope_invalid');
    }
    if (status == AgentHandoffStatus.succeeded && errorCode != null) {
      throw const FormatException('agent_handoff_success_has_error');
    }
    if (status != AgentHandoffStatus.succeeded &&
        (errorCode == null || errorCode!.isEmpty)) {
      throw const FormatException('agent_handoff_failure_missing_error');
    }
    for (final artifact in artifacts) {
      artifact.validate();
    }
  }
}

bool _isSha256(String value) =>
    RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(value);
