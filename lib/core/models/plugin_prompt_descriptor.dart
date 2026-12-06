import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

/// Read-only metadata extracted from a Plugin Agent or Command Markdown file.
/// The Markdown prompt body is never returned or persisted by this parser.
final class PluginPromptDescriptor {
  const PluginPromptDescriptor({
    required this.kind,
    required this.name,
    required this.hasFrontmatter,
    required this.parseStatus,
    required this.frontmatter,
    required this.unknownFields,
    required this.ignoredPluginFields,
    required this.warnings,
    this.description,
  });

  static const int schemaVersion = 1;
  static const int maxFrontmatterBytes = 64 * 1024;

  static const Set<String> _agentFields = <String>{
    'name', 'description', 'model', 'effort', 'maxTurns',
    'autoCompactWindow', 'tools', 'disallowedTools', 'skills',
    'memory', 'background', 'omitClaudeMd', 'isolation', 'color',
    'experimental',
  };
  static const Set<String> _ignoredAgentFields = <String>{
    'permissionMode', 'hooks', 'mcpServers', 'initialPrompt',
  };
  static const Set<String> _ignoredCommandFields = <String>{'hooks', 'shell'};
  static const Set<String> _commandFields = <String>{
    'description', 'when_to_use', 'argument-hint', 'arguments',
    'disable-model-invocation', 'user-invocable', 'allowed-tools',
    'disallowed-tools', 'model', 'effort', 'context', 'agent',
    'background', 'metadata', 'license', 'compatibility',
  };

  final String kind;
  final String name;
  final String? description;
  final bool hasFrontmatter;
  final String parseStatus;
  final Map<String, Object?> frontmatter;
  final List<String> unknownFields;
  final List<String> ignoredPluginFields;
  final List<String> warnings;

  /// Reads at most 64 KiB at the start of the file, never the instruction body.
  static Future<PluginPromptDescriptor> readFile({
    required File file,
    required String kind,
    required String fallbackName,
  }) async {
    if (kind != 'agent' && kind != 'command') {
      throw ArgumentError.value(kind, 'kind', 'must be agent or command');
    }
    final handle = await file.open(mode: FileMode.read);
    late final List<int> bytes;
    try {
      bytes = await handle.read(maxFrontmatterBytes);
    } finally {
      await handle.close();
    }
    late final String header;
    try {
      header = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return _invalid(
        kind: kind,
        fallbackName: fallbackName,
        warning: 'invalid_utf8_in_frontmatter_header',
      );
    }
    return PluginPromptDescriptor.parseHeader(
      kind: kind,
      fallbackName: fallbackName,
      header: header,
      truncated: await file.length() > bytes.length,
    );
  }

  factory PluginPromptDescriptor.parseHeader({
    required String kind,
    required String fallbackName,
    required String header,
    bool truncated = false,
  }) {
    if (kind != 'agent' && kind != 'command') {
      throw ArgumentError.value(kind, 'kind', 'must be agent or command');
    }
    var normalized = header.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (normalized.startsWith('\uFEFF')) {
      normalized = normalized.substring(1);
    }
    final lines = normalized.split('\n');
    if (lines.isEmpty || !_isFence(lines.first)) {
      return PluginPromptDescriptor(
        kind: kind,
        name: fallbackName,
        hasFrontmatter: false,
        parseStatus: 'no_frontmatter',
        frontmatter: const <String, Object?>{},
        unknownFields: const <String>[],
        ignoredPluginFields: const <String>[],
        warnings: const <String>[],
      );
    }

    var closing = -1;
    for (var i = 1; i < lines.length; i++) {
      if (_isFence(lines[i])) {
        closing = i;
        break;
      }
    }
    if (closing < 0) {
      return _invalid(
        kind: kind,
        fallbackName: fallbackName,
        warning: truncated
            ? 'frontmatter_exceeds_64_kib_limit'
            : 'unterminated_yaml_frontmatter',
      );
    }

    try {
      final decoded = loadYaml(lines.sublist(1, closing).join('\n'));
      if (decoded is! Map) {
        return _invalid(
          kind: kind,
          fallbackName: fallbackName,
          warning: 'frontmatter_must_be_a_yaml_mapping',
        );
      }
      final values = <String, Object?>{};
      for (final entry in decoded.entries) {
        if (entry.key is! String) {
          return _invalid(
            kind: kind,
            fallbackName: fallbackName,
            warning: 'frontmatter_keys_must_be_strings',
          );
        }
        values[entry.key as String] = _toDart(entry.value);
      }

      final supported = kind == 'agent' ? _agentFields : _commandFields;
      final ignored = kind == 'agent'
          ? _ignoredAgentFields
          : _ignoredCommandFields;
      final unknown = values.keys
          .where((key) => !supported.contains(key) && !ignored.contains(key))
          .toList()
        ..sort();
      final ignoredPresent = values.keys.where(ignored.contains).toList()
        ..sort();
      final warnings = <String>[];
      if (unknown.isNotEmpty) {
        warnings.add('unknown_frontmatter_fields:${unknown.join(',')}');
      }
      if (ignoredPresent.isNotEmpty) {
        warnings.add(
          'plugin_ignored_fields_omitted:${ignoredPresent.join(',')}',
        );
      }
      warnings.addAll(_validateFieldTypes(kind, values));

      final persistedFrontmatter = Map<String, Object?>.from(values)
        ..removeWhere((key, _) => ignored.contains(key));

      var name = fallbackName;
      if (kind == 'agent' && values.containsKey('name')) {
        final candidate = values['name'];
        if (candidate is String &&
            candidate.trim().isNotEmpty &&
            candidate.length <= 256 &&
            !candidate.startsWith('-') &&
            !candidate.contains(':')) {
          name = candidate.trim();
        } else {
          warnings.add('invalid_agent_name_uses_file_name');
        }
      }
      final rawDescription = values['description'];
      final description = rawDescription is String &&
              rawDescription.trim().isNotEmpty
          ? rawDescription.trim()
          : null;
      if (kind == 'agent' && description == null) {
        warnings.add('agent_description_missing');
      }

      return PluginPromptDescriptor(
        kind: kind,
        name: name,
        description: description,
        hasFrontmatter: true,
        parseStatus: 'valid',
        frontmatter: Map<String, Object?>.unmodifiable(persistedFrontmatter),
        unknownFields: List<String>.unmodifiable(unknown),
        ignoredPluginFields: List<String>.unmodifiable(ignoredPresent),
        warnings: List<String>.unmodifiable(warnings.toSet().toList()..sort()),
      );
    } catch (_) {
      return _invalid(
        kind: kind,
        fallbackName: fallbackName,
        warning: 'invalid_yaml_frontmatter',
      );
    }
  }

  /// Only descriptive values are serialized. No body and no execution grant.
  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': schemaVersion,
    'kind': kind,
    'name': name,
    if (description != null) 'description': description,
    'hasFrontmatter': hasFrontmatter,
    'parseStatus': parseStatus,
    'frontmatter': frontmatter,
    'unknownFields': unknownFields,
    'ignoredPluginFields': ignoredPluginFields,
    'warnings': warnings,
    'executionStatus': 'not_executable',
    'grantedTools': const <String>[],
  };

  static PluginPromptDescriptor _invalid({
    required String kind,
    required String fallbackName,
    required String warning,
  }) =>
      PluginPromptDescriptor(
        kind: kind,
        name: fallbackName,
        hasFrontmatter: true,
        parseStatus: 'invalid',
        frontmatter: const <String, Object?>{},
        unknownFields: const <String>[],
        ignoredPluginFields: const <String>[],
        warnings: <String>[warning],
      );

  static List<String> _validateFieldTypes(
    String kind,
    Map<String, Object?> values,
  ) {
    final invalid = <String>[];
    void requireString(Set<String> fields) {
      for (final key in fields) {
        if (values.containsKey(key) && values[key] is! String) {
          invalid.add(key);
        }
      }
    }
    void requireStringOrList(Set<String> fields) {
      for (final key in fields) {
        final value = values[key];
        if (value == null || value is String) continue;
        if (value is List && value.every((item) => item is String)) continue;
        invalid.add(key);
      }
    }
    void requireBoolean(Set<String> fields) {
      for (final key in fields) {
        if (values.containsKey(key) && values[key] is! bool) {
          invalid.add(key);
        }
      }
    }

    if (kind == 'agent') {
      requireString(<String>{
        'name', 'description', 'model', 'effort', 'memory',
        'isolation', 'color',
      });
      requireStringOrList(<String>{'tools', 'disallowedTools', 'skills'});
      requireBoolean(<String>{'background', 'omitClaudeMd'});
      for (final key in <String>{'maxTurns', 'autoCompactWindow'}) {
        final value = values[key];
        if (value != null && (value is! int || value <= 0)) {
          invalid.add(key);
        }
      }
      if (values['experimental'] != null && values['experimental'] is! Map) {
        invalid.add('experimental');
      }
      if (values['isolation'] != null && values['isolation'] != 'worktree') {
        invalid.add('isolation');
      }
    } else {
      requireString(<String>{
        'description', 'when_to_use', 'argument-hint', 'model', 'effort',
        'context', 'agent', 'license', 'compatibility',
      });
      requireStringOrList(<String>{
        'arguments', 'allowed-tools', 'disallowed-tools',
      });
      requireBoolean(<String>{
        'disable-model-invocation', 'user-invocable', 'background',
      });
      if (values['metadata'] != null && values['metadata'] is! Map) {
        invalid.add('metadata');
      }
    }
    invalid.sort();
    return invalid.isEmpty
        ? const <String>[]
        : <String>['frontmatter_field_type_mismatch:${invalid.join(',')}'];
  }

  static bool _isFence(String line) => RegExp(r'^---\s*$').hasMatch(line);

  static Object? _toDart(Object? value) {
    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw const FormatException('yaml_mapping_key_must_be_string');
        }
        result[entry.key as String] = _toDart(entry.value);
      }
      return result;
    }
    if (value is List) {
      return value.map(_toDart).toList(growable: false);
    }
    return value;
  }
}
