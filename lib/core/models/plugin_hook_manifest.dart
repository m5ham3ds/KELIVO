import 'dart:convert';

/// A bounded, metadata-only view of a Claude-compatible Plugin hooks file.
///
/// The parser intentionally discards executable payloads (commands, URLs,
/// prompts, and MCP tool arguments). Parsing a Hook manifest never registers,
/// approves, or executes a Hook.
final class PluginHookManifest {
  const PluginHookManifest._({
    required this.eventSummaries,
    required this.eventCount,
    required this.matcherGroupCount,
    required this.handlerCount,
    required this.unsupportedHandlerCount,
    required this.handlerTypes,
    required this.unsupportedHandlerTypes,
    required this.warningCodes,
  });

  static const int maxManifestBytes = 64 * 1024;
  static const int maxEvents = 64;
  static const int maxMatcherGroups = 128;
  static const int maxHandlers = 256;
  static const int maxHandlersPerGroup = 32;
  static const int maxTimeoutSeconds = 600;
  static const int maxRuntimeTimeoutSeconds = 120;

  static const Set<String> _supportedHandlerTypes = <String>{
    'command',
    'http',
    'mcp_tool',
    'prompt',
    'agent',
  };

  final List<Map<String, Object?>> eventSummaries;
  final int eventCount;
  final int matcherGroupCount;
  final int handlerCount;
  final int unsupportedHandlerCount;
  final List<String> handlerTypes;
  final List<String> unsupportedHandlerTypes;
  final List<String> warningCodes;

  factory PluginHookManifest.parse(String source) {
    if (utf8.encode(source).length > maxManifestBytes) {
      throw const FormatException('plugin_hook_manifest_too_large');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('plugin_hook_manifest_invalid_json');
    }
    return PluginHookManifest.fromJson(decoded);
  }

  factory PluginHookManifest.fromJson(Object? value) {
    if (value is! Map || value.keys.any((key) => key is! String)) {
      throw const FormatException('plugin_hook_manifest_object_required');
    }
    final root = Map<String, Object?>.from(value);
    final rawHooks = root['hooks'];
    if (rawHooks is! Map || rawHooks.keys.any((key) => key is! String)) {
      throw const FormatException('plugin_hook_manifest_hooks_object_required');
    }
    if (rawHooks.length > maxEvents) {
      throw const FormatException('plugin_hook_manifest_event_limit');
    }

    final eventSummaries = <Map<String, Object?>>[];
    final eventNames = <String>[];
    final handlerTypes = <String>{};
    final unsupportedTypes = <String>{};
    final warningCodes = <String>{};
    var matcherGroupCount = 0;
    var handlerCount = 0;
    var unsupportedHandlerCount = 0;

    for (final entry in rawHooks.entries) {
      final eventName = entry.key as String;
      if (!RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}$').hasMatch(eventName)) {
        throw const FormatException('plugin_hook_manifest_event_invalid');
      }
      final rawGroups = entry.value;
      if (rawGroups is! List ||
          rawGroups.length > maxMatcherGroups ||
          matcherGroupCount + rawGroups.length > maxMatcherGroups) {
        throw const FormatException('plugin_hook_manifest_matcher_group_limit');
      }

      var eventHandlerCount = 0;
      for (final rawGroup in rawGroups) {
        if (rawGroup is! Map ||
            rawGroup.keys.any((key) => key is! String)) {
          throw const FormatException('plugin_hook_manifest_matcher_invalid');
        }
        final group = Map<String, Object?>.from(rawGroup);
        final matcher = group['matcher'];
        if (matcher != null &&
            (matcher is! String || matcher.length > 512)) {
          throw const FormatException('plugin_hook_manifest_matcher_invalid');
        }

        final rawHandlers = group['hooks'];
        if (rawHandlers is! List ||
            rawHandlers.isEmpty ||
            rawHandlers.length > maxHandlersPerGroup ||
            handlerCount + rawHandlers.length > maxHandlers) {
          throw const FormatException('plugin_hook_manifest_handler_limit');
        }

        for (final rawHandler in rawHandlers) {
          if (rawHandler is! Map ||
              rawHandler.keys.any((key) => key is! String)) {
            throw const FormatException('plugin_hook_manifest_handler_invalid');
          }
          final handler = Map<String, Object?>.from(rawHandler);
          final type = handler['type'];
          if (type is! String ||
              !RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,31}$').hasMatch(type)) {
            throw const FormatException('plugin_hook_manifest_handler_type');
          }

          switch (type) {
            case 'command':
              _requiredText(handler, 'command', 4096);
              break;
            case 'http':
              final rawUrl = _requiredText(handler, 'url', 2048);
              final uri = Uri.tryParse(rawUrl);
              if (uri == null ||
                  (uri.scheme != 'http' && uri.scheme != 'https') ||
                  uri.host.isEmpty ||
                  uri.userInfo.isNotEmpty) {
                throw const FormatException('plugin_hook_manifest_http_url');
              }
              break;
            case 'mcp_tool':
              _requiredText(handler, 'server_name', 128);
              _requiredText(handler, 'tool_name', 128);
              break;
            case 'prompt':
            case 'agent':
              _requiredText(handler, 'prompt', 8192);
              break;
            default:
              unsupportedTypes.add(type);
              warningCodes.add('unsupported_handler_type:${type.toLowerCase()}');
              break;
          }

          final timeout = handler['timeout'];
          if (timeout != null) {
            if (timeout is! num ||
                !timeout.isFinite ||
                timeout < 1 ||
                timeout > maxTimeoutSeconds ||
                timeout != timeout.roundToDouble()) {
              throw const FormatException('plugin_hook_manifest_timeout');
            }
            if (timeout > maxRuntimeTimeoutSeconds) {
              warningCodes.add('timeout_exceeds_runtime_limit');
            }
          }
          for (final flag in const <String>['async', 'once']) {
            final value = handler[flag];
            if (value != null && value is! bool) {
              throw const FormatException('plugin_hook_manifest_handler_flag');
            }
          }
          final statusMessage = handler['statusMessage'];
          if (statusMessage != null &&
              (statusMessage is! String || statusMessage.length > 256)) {
            throw const FormatException('plugin_hook_manifest_status_message');
          }

          handlerTypes.add(type);
          handlerCount++;
          eventHandlerCount++;
          if (!_supportedHandlerTypes.contains(type)) {
            unsupportedHandlerCount++;
          }
        }
        matcherGroupCount++;
      }

      eventNames.add(eventName);
      eventSummaries.add(<String, Object?>{
        'eventName': eventName,
        'matcherGroupCount': rawGroups.length,
        'handlerCount': eventHandlerCount,
      });
    }

    eventSummaries.sort(
      (left, right) =>
          (left['eventName'] as String).compareTo(right['eventName'] as String),
    );

    return PluginHookManifest._(
      eventSummaries: List<Map<String, Object?>>.unmodifiable(
        eventSummaries.map(
          (event) => Map<String, Object?>.unmodifiable(event),
        ),
      ),
      eventCount: eventNames.length,
      matcherGroupCount: matcherGroupCount,
      handlerCount: handlerCount,
      unsupportedHandlerCount: unsupportedHandlerCount,
      handlerTypes: List<String>.unmodifiable(handlerTypes.toList()..sort()),
      unsupportedHandlerTypes: List<String>.unmodifiable(
        unsupportedTypes.toList()..sort(),
      ),
      warningCodes: List<String>.unmodifiable(warningCodes.toList()..sort()),
    );
  }

  /// Safe summary only. No command, URL, prompt, matcher or arbitrary
  /// extension-supplied object is copied into the persistent component record.
  Map<String, Object?> toMetadata() => <String, Object?>{
    'schemaVersion': 1,
    'parseStatus': 'valid',
    'eventCount': eventCount,
    'matcherGroupCount': matcherGroupCount,
    'handlerCount': handlerCount,
    'unsupportedHandlerCount': unsupportedHandlerCount,
    'events': eventSummaries,
    'handlerTypes': handlerTypes,
    'unsupportedHandlerTypes': unsupportedHandlerTypes,
    'warningCodes': warningCodes,
  };

  static Map<String, Object?> invalidMetadata(String warningCode) =>
      <String, Object?>{
        'schemaVersion': 1,
        'parseStatus': 'invalid',
        'eventCount': 0,
        'matcherGroupCount': 0,
        'handlerCount': 0,
        'unsupportedHandlerCount': 0,
        'events': const <Object?>[],
        'handlerTypes': const <String>[],
        'unsupportedHandlerTypes': const <String>[],
        'warningCodes': <String>[warningCode],
      };

  static String _requiredText(
    Map<String, Object?> handler,
    String key,
    int maxLength,
  ) {
    final value = handler[key];
    if (value is! String ||
        value.trim().isEmpty ||
        value.length > maxLength) {
      throw FormatException('plugin_hook_manifest_$key');
    }
    return value;
  }
}
