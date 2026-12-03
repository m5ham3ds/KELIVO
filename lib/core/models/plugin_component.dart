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
  });
    this.hookMetadata,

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

  /// Sanitized Hook inventory summary. Executable payloads are never stored.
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
      final raw = Map<String, Object?>.from(rawHookMetadata);
      final schemaVersion = raw['schemaVersion'];
      final parseStatus = raw['parseStatus'];
      final eventCount = raw['eventCount'];
      final matcherGroupCount = raw['matcherGroupCount'];
      final handlerCount = raw['handlerCount'];
      final unsupportedHandlerCount = raw['unsupportedHandlerCount'];
      final rawEvents = raw['events'];
      final rawHandlerTypes = raw['handlerTypes'];
      final rawUnsupportedTypes = raw['unsupportedHandlerTypes'];
      final rawWarnings = raw['warningCodes'];
      if (schemaVersion != 1 ||
          !const <String>{'valid', 'invalid'}.contains(parseStatus) ||
          eventCount is! int || eventCount < 0 ||
          matcherGroupCount is! int || matcherGroupCount < 0 ||
          handlerCount is! int || handlerCount < 0 ||
          unsupportedHandlerCount is! int || unsupportedHandlerCount < 0 ||
          rawEvents is! List || rawEvents.length > 64 ||
          eventCount != rawEvents.length ||
          rawHandlerTypes is! List || rawHandlerTypes.length > 64 ||
          rawUnsupportedTypes is! List || rawUnsupportedTypes.length > 64 ||
          rawWarnings is! List || rawWarnings.length > 128) {
        throw const FormatException('plugin_component_hook_metadata');
      }
      final safeEvents = <Map<String, Object?>>[];
      for (final item in rawEvents) {
        if (item is! Map ||
            item['eventName'] is! String ||
            !RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}$').hasMatch(item['eventName'] as String) ||
            item['matcherGroupCount'] is! int ||
            (item['matcherGroupCount'] as int) < 0 ||
            item['handlerCount'] is! int ||
            (item['handlerCount'] as int) < 0) {
          throw const FormatException('plugin_component_hook_metadata');
        }
        safeEvents.add(Map<String, Object?>.unmodifiable({
          'eventName': item['eventName'],
          'matcherGroupCount': item['matcherGroupCount'],
          'handlerCount': item['handlerCount'],
        }));
      }
      List<String> readTokens(Object? value) {
        if (value is! List ||
            value.any((item) => item is! String ||
                !RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,31}$').hasMatch(item))) {
          throw const FormatException('plugin_component_hook_metadata');
        }
        return List<String>.unmodifiable(value.cast<String>());
      }
      final safeWarnings = <String>[];
      for (final item in rawWarnings) {
        if (item is! String ||
            item.length > 96 ||
            !RegExp(r'^[a-z0-9_:-]+$').hasMatch(item)) {
          throw const FormatException('plugin_component_hook_metadata');
        }
        safeWarnings.add(item);
      }
      hookMetadata = Map<String, Object?>.unmodifiable({
        'schemaVersion': 1,
        'parseStatus': parseStatus,
        'eventCount': eventCount,
        'matcherGroupCount': matcherGroupCount,
        'handlerCount': handlerCount,
        'unsupportedHandlerCount': unsupportedHandlerCount,
        'events': List<Map<String, Object?>>.unmodifiable(safeEvents),
        'handlerTypes': readTokens(rawHandlerTypes),
        'unsupportedHandlerTypes': readTokens(rawUnsupportedTypes),
        'warningCodes': List<String>.unmodifiable(safeWarnings),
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
