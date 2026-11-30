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

  factory AgentHandoffArtifactReference.fromJson(Object? value) {
    final map = _readJsonObject(
      value,
      'agent_handoff_artifact_invalid',
    );
    final sizeBytes = map['size_bytes'];
    if (sizeBytes is! int) {
      throw const FormatException('agent_handoff_artifact_invalid');
    }
    final mimeType = map['mime_type'];
    if (mimeType != null && mimeType is! String) {
      throw const FormatException('agent_handoff_artifact_invalid');
    }
    final reference = AgentHandoffArtifactReference(
      id: _requiredJsonString(map, 'id', 'agent_handoff_artifact_invalid'),
      name: _requiredJsonString(
        map,
        'name',
        'agent_handoff_artifact_invalid',
      ),
      sizeBytes: sizeBytes,
      sha256: _requiredJsonString(
        map,
        'sha256',
        'agent_handoff_artifact_invalid',
      ),
      mimeType: mimeType as String?,
    );
    reference.validate();
    return reference;
  }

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

  /// Parses a persisted envelope while enforcing its byte budget and schema.
  static AgentHandoffEnvelope decode(String encoded) {
    if (utf8.encode(encoded).length > maxEnvelopeBytes) {
      throw const FormatException('agent_handoff_envelope_too_large');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(encoded);
    } on FormatException {
      throw const FormatException('agent_handoff_json_invalid');
    }
    return AgentHandoffEnvelope.fromJson(decoded);
  }

  /// Rehydrates only the versioned, bounded handoff contract.
  factory AgentHandoffEnvelope.fromJson(Object? value) {
    final encodedSize = _encodedJsonSize(value);
    if (encodedSize > maxEnvelopeBytes) {
      throw const FormatException('agent_handoff_envelope_too_large');
    }
    final map = _readJsonObject(
      value,
      'agent_handoff_envelope_invalid',
    );
    if (map['schema_version'] != schemaVersion) {
      throw const FormatException('agent_handoff_schema_version_unsupported');
    }

    final plugin = _readJsonObject(
      map['plugin'],
      'agent_handoff_plugin_invalid',
    );
    final agent = _readJsonObject(
      map['agent'],
      'agent_handoff_agent_invalid',
    );
    final task = _readJsonObject(
      map['task'],
      'agent_handoff_task_invalid',
    );
    final result = _readJsonObject(
      map['result'],
      'agent_handoff_result_invalid',
    );
    final usage = _readJsonObject(
      map['usage'],
      'agent_handoff_usage_invalid',
    );

    final rawStatus = _requiredJsonString(
      map,
      'status',
      'agent_handoff_status_invalid',
    );
    final status = switch (rawStatus) {
      'succeeded' => AgentHandoffStatus.succeeded,
      'failed' => AgentHandoffStatus.failed,
      'denied' => AgentHandoffStatus.denied,
      'cancelled' => AgentHandoffStatus.cancelled,
      'timed_out' => AgentHandoffStatus.timedOut,
      _ => throw const FormatException('agent_handoff_status_invalid'),
    };

    final rawArtifacts = result['artifacts'];
    if (rawArtifacts is! List || rawArtifacts.length > maxArtifacts) {
      throw const FormatException('agent_handoff_artifacts_invalid');
    }
    final artifacts = <AgentHandoffArtifactReference>[
      for (final item in rawArtifacts)
        AgentHandoffArtifactReference.fromJson(item),
    ];

    String? errorCode;
    String? errorMessage;
    final rawError = map['error'];
    if (rawError != null) {
      final error = _readJsonObject(
        rawError,
        'agent_handoff_error_invalid',
      );
      errorCode = _requiredJsonString(
        error,
        'code',
        'agent_handoff_error_invalid',
      );
      final message = error['message'];
      if (message != null && message is! String) {
        throw const FormatException('agent_handoff_error_invalid');
      }
      errorMessage = message as String?;
    }

    final taskCharacters = task['characters'];
    final turns = usage['turns'];
    final toolCalls = usage['tool_calls'];
    final durationMs = usage['duration_ms'];
    if (taskCharacters is! int ||
        turns is! int ||
        toolCalls is! int ||
        durationMs is! int) {
      throw const FormatException('agent_handoff_usage_invalid');
    }

    final envelope = AgentHandoffEnvelope(
      handoffId: _requiredJsonString(
        map,
        'handoff_id',
        'agent_handoff_envelope_invalid',
      ),
      status: status,
      pluginId: _requiredJsonString(
        plugin,
        'id',
        'agent_handoff_plugin_invalid',
      ),
      pluginName: _requiredJsonString(
        plugin,
        'name',
        'agent_handoff_plugin_invalid',
      ),
      agentName: _requiredJsonString(
        agent,
        'name',
        'agent_handoff_agent_invalid',
      ),
      sourceSha256: _requiredJsonString(
        agent,
        'source_sha256',
        'agent_handoff_agent_invalid',
      ),
      taskSha256: _requiredJsonString(
        task,
        'sha256',
        'agent_handoff_task_invalid',
      ),
      taskCharacters: taskCharacters,
      resultText: _requiredJsonString(
        result,
        'text',
        'agent_handoff_result_invalid',
      ),
      startedAtUtc: _parseUtcDate(
        map['started_at_utc'],
        'agent_handoff_started_at_invalid',
      ),
      finishedAtUtc: _parseUtcDate(
        map['finished_at_utc'],
        'agent_handoff_finished_at_invalid',
      ),
      turns: turns,
      toolCalls: toolCalls,
      durationMs: durationMs,
      artifacts: List<AgentHandoffArtifactReference>.unmodifiable(artifacts),
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
    envelope.validate();
    final resultDigest = _requiredJsonString(
      result,
      'sha256',
      'agent_handoff_result_digest_invalid',
    );
    if (resultDigest != digestText(envelope.resultText)) {
      throw const FormatException('agent_handoff_result_digest_mismatch');
    }
    return envelope;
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

Map<String, Object?> _readJsonObject(Object? value, String code) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException(code);
  }
  return Map<String, Object?>.from(value);
}

String _requiredJsonString(
  Map<String, Object?> map,
  String key,
  String code,
) {
  final value = map[key];
  if (value is! String) throw FormatException(code);
  return value;
}

DateTime _parseUtcDate(Object? value, String code) {
  if (value is! String) throw FormatException(code);
  try {
    final parsed = DateTime.parse(value);
    if (!parsed.isUtc) throw FormatException(code);
    return parsed;
  } on FormatException {
    throw FormatException(code);
  }
}

int _encodedJsonSize(Object? value) {
  try {
    return utf8.encode(jsonEncode(value)).length;
  } on Object {
    throw const FormatException('agent_handoff_json_invalid');
  }
}

bool _isSha256(String value) {
  if (value.length != 71 || !value.startsWith('sha256:')) return false;
  for (final code in value.codeUnits.skip(7)) {
    final isDigit = code >= 48 && code <= 57;
    final isLowerHex = code >= 97 && code <= 102;
    if (!isDigit && !isLowerHex) return false;
  }
  return true;
}
