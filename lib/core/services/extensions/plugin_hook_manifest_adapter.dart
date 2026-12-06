import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../models/plugin_component.dart';
import 'plugin_hook_registry.dart';

/// Maps only the explicit subset of external Plugin events currently supported
/// by KELIVO. Unknown event names are never guessed or executed.
final class PluginHookManifestAdapter {
  PluginHookManifestAdapter._();

  static const Map<String, PluginHookEvent> eventWhitelist =
      <String, PluginHookEvent>{
        'SessionStart': PluginHookEvent.sessionStart,
        'PreToolUse': PluginHookEvent.beforeTool,
        'PostToolUse': PluginHookEvent.afterTool,
        'Stop': PluginHookEvent.stop,
      };

  static PluginHookManifestAdapterResult adapt({
    required String pluginId,
    required String pluginSourceDigest,
    required List<PluginComponentDescriptor> components,
  }) {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$').hasMatch(pluginId)) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(pluginSourceDigest)) {
      throw const FormatException('plugin_hook_package_digest_invalid');
    }

    final bindings = <PluginHookManifestBinding>[];
    final unmappedEvents = <String>{};
    var ignoredComponents = 0;

    for (final component in components) {
      if (component.kind != 'hook') continue;
      final metadata = component.hookMetadata;
      if (component.status != 'disabled_by_default' ||
          metadata == null ||
          metadata['parseStatus'] != 'valid') {
        ignoredComponents++;
        continue;
      }
      if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(component.digest)) {
        throw const FormatException('plugin_hook_component_digest_invalid');
      }
      final rawEvents = metadata['events'];
      if (rawEvents is! List || rawEvents.length > 64) {
        throw const FormatException('plugin_hook_component_events_invalid');
      }

      for (final rawEvent in rawEvents) {
        if (rawEvent is! Map ||
            rawEvent['eventName'] is! String ||
            rawEvent['matcherGroupCount'] is! int ||
            rawEvent['handlerCount'] is! int) {
          throw const FormatException('plugin_hook_component_event_invalid');
        }
        final eventName = rawEvent['eventName'] as String;
        final matcherGroupCount = rawEvent['matcherGroupCount'] as int;
        final handlerCount = rawEvent['handlerCount'] as int;
        if (!RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}$').hasMatch(eventName) ||
            matcherGroupCount < 0 ||
            matcherGroupCount > 128 ||
            handlerCount < 0 ||
            handlerCount > 256) {
          throw const FormatException('plugin_hook_component_event_invalid');
        }

        final event = eventWhitelist[eventName];
        if (event == null) {
          unmappedEvents.add(eventName);
          continue;
        }
        if (matcherGroupCount == 0 || handlerCount == 0) continue;

        final identity = sha256
            .convert(utf8.encode('${component.relativePath}\u0000$eventName'))
            .toString()
            .substring(0, 24);
        bindings.add(
          PluginHookManifestBinding(
            pluginId: pluginId,
            hookId: 'manifest-${eventName.toLowerCase()}-$identity',
            manifestEventName: eventName,
            pluginSourceDigest: pluginSourceDigest,
            componentDigest: component.digest,
            event: event,
            matcherGroupCount: matcherGroupCount,
            handlerCount: handlerCount,
          ),
        );
      }
    }

    bindings.sort((left, right) {
      final event = left.manifestEventName.compareTo(right.manifestEventName);
      return event != 0 ? event : left.hookId.compareTo(right.hookId);
    });
    return PluginHookManifestAdapterResult(
      bindings: List<PluginHookManifestBinding>.unmodifiable(bindings),
      unmappedEventNames: List<String>.unmodifiable(
        unmappedEvents.toList()..sort(),
      ),
      ignoredComponents: ignoredComponents,
    );
  }

  /// Reconciles only inert descriptors. A disabled Plugin loses its catalog
  /// immediately; no manifest payload is promoted into an executable callback.
  static PluginHookManifestAdapterResult reconcile({
    required PluginHookRegistry registry,
    required String pluginId,
    required String pluginSourceDigest,
    required List<PluginComponentDescriptor> components,
    required bool pluginEnabled,
  }) {
    final result = pluginEnabled
        ? adapt(
            pluginId: pluginId,
            pluginSourceDigest: pluginSourceDigest,
            components: components,
          )
        : const PluginHookManifestAdapterResult.empty();
    registry.replaceManifestBindingsForPlugin(
      pluginId: pluginId,
      bindings: result.bindings,
    );
    return result;
  }
}

final class PluginHookManifestAdapterResult {
  const PluginHookManifestAdapterResult({
    required this.bindings,
    required this.unmappedEventNames,
    required this.ignoredComponents,
  });

  const PluginHookManifestAdapterResult.empty()
      : bindings = const <PluginHookManifestBinding>[],
        unmappedEventNames = const <String>[],
        ignoredComponents = 0;

  final List<PluginHookManifestBinding> bindings;
  final List<String> unmappedEventNames;
  final int ignoredComponents;
}
