/// A Plugin child is stored as metadata only. The descriptor never grants
/// permission to execute the referenced file.
final class PluginComponentDescriptor {
  const PluginComponentDescriptor({
    required this.kind,
    required this.name,
    required this.relativePath,
    required this.status,
    required this.digest,
    required this.sizeBytes,
    this.promptMetadata,
    this.hookMetadata,
  });

  static const allowedStatuses = <String>{
    'inspect_only',
    'disabled_by_default',
    'unsupported',
  };

  final String kind;
  final String name;
  final String relativePath;
  final String status;
  final String digest;
  final int sizeBytes;

  /// Parsed Agent/Command YAML metadata. The prompt body is never included.
  final Map<String, Object?>? promptMetadata;

  /// Sanitized Hook declaration summary. Executable payloads are never stored.
  final Map<String, Object?>? hookMetadata;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'name': name,
    'relativePath': relativePath,
    'status': status,
    'digest': digest,
    'sizeBytes': sizeBytes,
    if (promptMetadata != null) 'promptMetadata': promptMetadata,
    if (hookMetadata != null) 'hookMetadata': hookMetadata,
  };

  factory PluginComponentDescriptor.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('plugin_component_descriptor');
    }
    final map = Map<String, Object?>.from(value);
    final kind = map['kind'];
    final name = map['name'];
    final relativePath = map['relativePath'];
    final status = map['status'];
    final digest = map['digest'];
    final sizeBytes = map['sizeBytes'];
    final rawPromptMetadata = map['promptMetadata'];
    final rawHookMetadata = map['hookMetadata'];
    if (kind is! String ||
        !RegExp(r'^[a-z][a-z0-9_-]{0,31}$').hasMatch(kind) ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 160 ||
        relativePath is! String ||
        relativePath.length > 2048 ||
        !_isSafePluginRelativePath(relativePath) ||
        status is! String ||
        !allowedStatuses.contains(status) ||
        digest is! String ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest) ||
        sizeBytes is! int ||
        sizeBytes < 0 ||
        (rawPromptMetadata != null && rawPromptMetadata is! Map) ||
        (rawHookMetadata != null && rawHookMetadata is! Map)) {
      throw const FormatException('plugin_component_descriptor_invalid');
    }
    Map<String, Object?>? promptMetadata;
    if (rawPromptMetadata is Map) {
      if (rawPromptMetadata.keys.any((key) => key is! String)) {
        throw const FormatException('plugin_component_prompt_metadata');
      }
      promptMetadata = Map<String, Object?>.from(rawPromptMetadata);
      final schemaVersion = promptMetadata['schemaVersion'];
      final parseStatus = promptMetadata['parseStatus'];
      if (schemaVersion != 1 ||
          !const <String>{'valid', 'no_frontmatter', 'invalid'}
              .contains(parseStatus)) {
        throw const FormatException('plugin_component_prompt_metadata');
      }
    }
    Map<String, Object?>? hookMetadata;
    if (rawHookMetadata is Map) {
      if (rawHookMetadata.keys.any((key) => key is! String)) {
        throw const FormatException('plugin_component_hook_metadata');
      }
      hookMetadata = Map<String, Object?>.from(rawHookMetadata);
      final schemaVersion = hookMetadata['schemaVersion'];
      final parseStatus = hookMetadata['parseStatus'];
      final events = hookMetadata['events'];
      final handlerTypes = hookMetadata['handlerTypes'];
      final unsupportedTypes = hookMetadata['unsupportedHandlerTypes'];
      final warningCodes = hookMetadata['warningCodes'];
      bool isCount(String key) =>
          hookMetadata![key] is int && (hookMetadata![key] as int) >= 0;
      if (schemaVersion != 1 ||
          !const <String>{'valid', 'invalid'}.contains(parseStatus) ||
          !isCount('eventCount') ||
          !isCount('matcherGroupCount') ||
          !isCount('handlerCount') ||
          !isCount('unsupportedHandlerCount') ||
          events is! List ||
          events.length > 64 ||
          handlerTypes is! List ||
          handlerTypes.length > 64 ||
          unsupportedTypes is! List ||
          unsupportedTypes.length > 64 ||
          warningCodes is! List ||
          warningCodes.length > 128) {
        throw const FormatException('plugin_component_hook_metadata');
      }
      for (final event in events) {
        if (event is! Map ||
            event['eventName'] is! String ||
            !RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}
      name: name,
      relativePath: relativePath,
      status: status,
      digest: digest,
      sizeBytes: sizeBytes,
      promptMetadata: promptMetadata == null
          ? null
          : Map<String, Object?>.unmodifiable(promptMetadata),
      hookMetadata: hookMetadata,
    );
  }
}

bool _isSafePluginRelativePath(String value) {
  if (value.isEmpty ||
      value.startsWith('/') ||
      value.contains(String.fromCharCode(92)) ||
      value.contains(':') ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    return false;
  }
  final parts = value.split('/');
  return parts.every(
    (part) => part.isNotEmpty && part != '.' && part != '..',
  );
}
)
                .hasMatch(event['eventName'] as String) ||
            event['matcherGroupCount'] is! int ||
            event['handlerCount'] is! int) {
          throw const FormatException('plugin_component_hook_metadata');
        }
      }
      for (final item in <Object?>[
        ...handlerTypes,
        ...unsupportedTypes,
      ]) {
        if (item is! String ||
            !RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,31}
      name: name,
      relativePath: relativePath,
      status: status,
      digest: digest,
      sizeBytes: sizeBytes,
      promptMetadata: promptMetadata == null
          ? null
          : Map<String, Object?>.unmodifiable(promptMetadata),
    );
  }
}

bool _isSafePluginRelativePath(String value) {
  if (value.isEmpty ||
      value.startsWith('/') ||
      value.contains(String.fromCharCode(92)) ||
      value.contains(':') ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    return false;
  }
  final parts = value.split('/');
  return parts.every(
    (part) => part.isNotEmpty && part != '.' && part != '..',
  );
}
).hasMatch(item)) {
          throw const FormatException('plugin_component_hook_metadata');
        }
      }
      for (final item in warningCodes) {
        if (item is! String ||
            item.length > 96 ||
            !RegExp(r'^[a-z0-9_:-]+
      name: name,
      relativePath: relativePath,
      status: status,
      digest: digest,
      sizeBytes: sizeBytes,
      promptMetadata: promptMetadata == null
          ? null
          : Map<String, Object?>.unmodifiable(promptMetadata),
    );
  }
}

bool _isSafePluginRelativePath(String value) {
  if (value.isEmpty ||
      value.startsWith('/') ||
      value.contains(String.fromCharCode(92)) ||
      value.contains(':') ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    return false;
  }
  final parts = value.split('/');
  return parts.every(
    (part) => part.isNotEmpty && part != '.' && part != '..',
  );
}
).hasMatch(item)) {
          throw const FormatException('plugin_component_hook_metadata');
        }
      }
      hookMetadata = Map<String, Object?>.unmodifiable({
        ...hookMetadata,
        'events': List<Object?>.unmodifiable(
          events.map((event) => Map<String, Object?>.unmodifiable(
            Map<String, Object?>.from(event as Map),
          )),
        ),
        'handlerTypes': List<String>.unmodifiable(handlerTypes.cast<String>()),
        'unsupportedHandlerTypes':
            List<String>.unmodifiable(unsupportedTypes.cast<String>()),
        'warningCodes': List<String>.unmodifiable(warningCodes.cast<String>()),
      });
    }
    return PluginComponentDescriptor(
      kind: kind,
      name: name,
      relativePath: relativePath,
      status: status,
      digest: digest,
      sizeBytes: sizeBytes,
      promptMetadata: promptMetadata == null
          ? null
          : Map<String, Object?>.unmodifiable(promptMetadata),
    );
  }
}

bool _isSafePluginRelativePath(String value) {
  if (value.isEmpty ||
      value.startsWith('/') ||
      value.contains(String.fromCharCode(92)) ||
      value.contains(':') ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    return false;
  }
  final parts = value.split('/');
  return parts.every(
    (part) => part.isNotEmpty && part != '.' && part != '..',
  );
}
