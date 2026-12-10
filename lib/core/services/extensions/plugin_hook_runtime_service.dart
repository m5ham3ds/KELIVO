import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../models/extension_record.dart';
import '../../models/plugin_component.dart';
import '../../models/plugin_hook_manifest.dart';
import 'extension_registry_repository.dart';
import 'plugin_hook_approval_repository.dart';
import 'plugin_hook_manifest_adapter.dart';
import 'plugin_hook_registry.dart';
import 'plugin_manifest_service.dart';

final class PluginHookRuntimeException implements Exception {
  const PluginHookRuntimeException(this.code);
  final String code;

  @override
  String toString() => code;
}

/// Cancellation is propagated to a pending approval card before a Hook
/// callback's bounded timeout expires.
final class PluginHookRuntimeCancellation {
  bool _cancelled = false;
  final Set<void Function()> _listeners = <void Function()>{};

  bool get isCancelled => _cancelled;

  void throwIfCancelled() {
    if (_cancelled) {
      throw const PluginHookRuntimeException('plugin_hook_runtime_cancelled');
    }
  }

  void Function() onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final listeners = _listeners.toList(growable: false);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } on Object {
        // Cancellation notification must never revive a Hook callback.
      }
    }
  }
}

/// Bounded call shape for the supported Hook handler type. This object cannot
/// represent a shell command, URL, prompt, or nested Agent.
final class PluginHookMcpToolInvocation {
  PluginHookMcpToolInvocation({
    required this.pluginId,
    required this.hookId,
    required this.eventName,
    required this.serverName,
    required this.toolName,
    required Map<String, dynamic> arguments,
    required this.cancellation,
    required this.verifyCurrent,
  }) : arguments = _freezeJsonMap(arguments);

  final String pluginId;
  final String hookId;
  final String eventName;
  final String serverName;
  final String toolName;
  final Map<String, dynamic> arguments;
  final PluginHookRuntimeCancellation cancellation;
  final Future<void> Function() verifyCurrent;
}

typedef PluginHookMcpToolExecutor =
    Future<void> Function(PluginHookMcpToolInvocation invocation);

final class _McpHookHandler {
  const _McpHookHandler({
    required this.serverName,
    required this.toolName,
    required this.arguments,
    required this.matcher,
    required this.timeoutSeconds,
    required this.once,
  });

  final String serverName;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String? matcher;
  final int timeoutSeconds;
  final bool once;
}

/// Generation-scoped runtime for the safe MCP tool Hook handler subset.
///
/// Plugin source and Hook component digests are checked before registration
/// and again before every MCP side effect. Every MCP call is delegated to the
/// caller's captured route/permission gateway. Other handler kinds remain
/// inert; this service starts no process and performs no network request.
final class PluginHookRuntimeService {
  PluginHookRuntimeService({
    required ExtensionRegistryRepository registry,
    required PluginHookApprovalRepository approvals,
    required PluginHookRegistry hookRegistry,
    required Directory pluginsRoot,
    required PluginHookMcpToolExecutor executeMcpTool,
  }) : _registry = registry,
       _approvals = approvals,
       _hookRegistry = hookRegistry,
       _pluginsRoot = pluginsRoot,
       _executeMcpTool = executeMcpTool,
       _manifestService = PluginManifestService(
         registry: registry,
         pluginsRoot: pluginsRoot,
       );

  static const int maxToolArgumentsBytes = 16 * 1024;
  static const int maxHandlerCallsPerHook = 32;
  static const int maxTimeoutSeconds =
      PluginHookManifest.maxRuntimeTimeoutSeconds;

  final ExtensionRegistryRepository _registry;
  final PluginHookApprovalRepository _approvals;
  final PluginHookRegistry _hookRegistry;
  final Directory _pluginsRoot;
  final PluginHookMcpToolExecutor _executeMcpTool;
  final PluginManifestService _manifestService;
  bool _synchronized = false;

  bool get isSynchronized => _synchronized;

  /// Rebuilds callbacks from verified installed bytes and current user consent.
  /// This instance is intended to be scoped to one chat generation/handler.
  Future<void> synchronize() async {
    if (_synchronized) return;
    final plugins = await _registry.list(kind: 'plugin');
    final pluginIds = plugins.map((plugin) => plugin.id).toSet();

    for (final plugin in plugins) {
      if (plugin.status != ExtensionLifecycleStatus.enabled) {
        _hookRegistry.unregisterPlugin(plugin.id);
        continue;
      }

      try {
        final root = await _resolvePluginRoot(plugin.id);
        final inspection = await _manifestService.inspectDirectory(root);
        final packageDigest = plugin.digest;
        if (packageDigest == null ||
            'sha256:' + inspection.sourceDigest != packageDigest) {
          throw const PluginHookRuntimeException(
            'plugin_hook_package_digest_mismatch',
          );
        }

        final components = inspection.components;
        final adapted = PluginHookManifestAdapter.adapt(
          pluginId: plugin.id,
          pluginSourceDigest: packageDigest,
          components: components,
        );
        final approvals = await _approvals.listForPlugin(plugin.id);
        final approvalsByKey = <String, PluginHookApproval>{
          for (final approval in approvals) approval.bindingKey: approval,
        };
        final approvedBindings = <PluginHookManifestBinding>[
          for (final binding in adapted.bindings)
            if (approvalsByKey[binding.key]?.matches(binding) == true)
              binding,
        ];

        _hookRegistry.reconcileRegistrationsForPlugin(
          pluginId: plugin.id,
          approvedBindings: approvedBindings,
        );
        _hookRegistry.replaceManifestBindingsForPlugin(
          pluginId: plugin.id,
          bindings: approvedBindings,
        );

        for (final binding in approvedBindings) {
          final component = _componentForBinding(
            pluginId: plugin.id,
            packageDigest: packageDigest,
            components: components,
            binding: binding,
          );
          if (component == null) {
            throw const PluginHookRuntimeException(
              'plugin_hook_component_missing',
            );
          }
          // Stop remains inert until the chat generation exposes a terminal
          // event callback. SessionStart and Pre/PostToolUse are wired below.
          if (binding.event == PluginHookEvent.stop) continue;
          final handlers = await _readMcpHandlers(
            root,
            component,
            binding,
          );
          if (handlers.isEmpty) continue;

          final onceInvoked = <int>{};
          _hookRegistry.register(
            PluginHookRegistration(
              pluginId: plugin.id,
              hookId: binding.hookId,
              sourceDigest: binding.pluginSourceDigest,
              componentDigest: binding.componentDigest,
              event: binding.event,
              priority: 100,
              timeout: const Duration(seconds: maxTimeoutSeconds),
              failurePolicy: PluginHookFailurePolicy.continueOnError,
              callback: (context) => _dispatchHandlers(
                plugin: plugin,
                root: root,
                component: component,
                binding: binding,
                handlers: handlers,
                onceInvoked: onceInvoked,
                context: context,
              ),
            ),
          );
          _hookRegistry.enable(
            pluginId: plugin.id,
            hookId: binding.hookId,
            approvedSourceDigest: binding.pluginSourceDigest,
            userApproved: true,
          );
        }
      } on Object {
        // An unverifiable/invalid Plugin must not retain callbacks in this
        // generation. A later generation can retry after an explicit repair.
        _hookRegistry.unregisterPlugin(plugin.id);
      }
    }

    // Remove registrations left behind by Plugins deleted between snapshots.
    final registeredPluginIds = _hookRegistry.allManifestPluginIds;
    for (final staleId in registeredPluginIds.difference(pluginIds)) {
      _hookRegistry.unregisterPlugin(staleId);
    }
    _synchronized = true;
  }

  Future<Directory> _resolvePluginRoot(String pluginId) async {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$').hasMatch(pluginId)) {
      throw const PluginHookRuntimeException('plugin_hook_plugin_id_invalid');
    }
    final canonicalRoot = p.normalize(
      await _pluginsRoot.resolveSymbolicLinks(),
    );
    final pluginPath = p.join(canonicalRoot, pluginId);
    if (await FileSystemEntity.type(
          pluginPath,
          followLinks: false,
        ) !=
        FileSystemEntityType.directory) {
      throw const PluginHookRuntimeException('plugin_hook_plugin_root_missing');
    }
    final canonicalPluginPath = p.normalize(
      await Directory(pluginPath).resolveSymbolicLinks(),
    );
    if (!p.isWithin(canonicalRoot, canonicalPluginPath)) {
      throw const PluginHookRuntimeException('plugin_hook_plugin_root_escape');
    }
    return Directory(canonicalPluginPath);
  }

  static PluginComponentDescriptor? _componentForBinding({
    required String pluginId,
    required String packageDigest,
    required List<PluginComponentDescriptor> components,
    required PluginHookManifestBinding binding,
  }) {
    for (final component in components.where((item) => item.kind == 'hook')) {
      final adapted = PluginHookManifestAdapter.adapt(
        pluginId: pluginId,
        pluginSourceDigest: packageDigest,
        components: <PluginComponentDescriptor>[component],
      );
      if (adapted.bindings.any((candidate) => candidate.key == binding.key)) {
        return component;
      }
    }
    return null;
  }

  Future<List<_McpHookHandler>> _readMcpHandlers(
    Directory pluginRoot,
    PluginComponentDescriptor component,
    PluginHookManifestBinding binding,
  ) async {
    final bytes = await _readVerifiedComponent(pluginRoot, component);
    final source = utf8.decode(bytes, allowMalformed: false);
    PluginHookManifest.parse(source);
    final decoded = jsonDecode(source);
    if (decoded is! Map || decoded['hooks'] is! Map) {
      throw const PluginHookRuntimeException('plugin_hook_manifest_invalid');
    }
    final rawEvents = decoded['hooks'] as Map;
    final rawGroups = rawEvents[binding.manifestEventName];
    if (rawGroups is! List ||
        rawGroups.length > PluginHookManifest.maxMatcherGroups) {
      throw const PluginHookRuntimeException('plugin_hook_event_groups_invalid');
    }

    final result = <_McpHookHandler>[];
    for (final rawGroup in rawGroups) {
      if (rawGroup is! Map || rawGroup['hooks'] is! List) {
        throw const PluginHookRuntimeException('plugin_hook_matcher_group_invalid');
      }
      final matcher = rawGroup['matcher'];
      if (matcher != null && (matcher is! String || matcher.length > 512)) {
        throw const PluginHookRuntimeException('plugin_hook_matcher_invalid');
      }
      final rawHandlers = rawGroup['hooks'] as List;
      if (rawHandlers.length > PluginHookManifest.maxHandlersPerGroup) {
        throw const PluginHookRuntimeException('plugin_hook_handler_limit');
      }
      for (final rawHandler in rawHandlers) {
        if (rawHandler is! Map || rawHandler['type'] != 'mcp_tool') {
          // The other declared Hook handler kinds remain inert.
          continue;
        }
        final serverName = rawHandler['server_name'];
        final toolName = rawHandler['tool_name'];
        if (serverName is! String ||
            serverName.trim().isEmpty ||
            serverName.length > 128 ||
            toolName is! String ||
            toolName.trim().isEmpty ||
            toolName.length > 128) {
          throw const PluginHookRuntimeException('plugin_hook_mcp_tool_identity');
        }
        final arguments = _readArguments(rawHandler['arguments']);
        final rawTimeout = rawHandler['timeout'];
        final timeoutSeconds = rawTimeout is num
            ? rawTimeout.toInt().clamp(1, maxTimeoutSeconds).toInt()
            : 30;
        result.add(
          _McpHookHandler(
            serverName: serverName.trim(),
            toolName: toolName.trim(),
            arguments: arguments,
            matcher: matcher as String?,
            timeoutSeconds: timeoutSeconds,
            once: rawHandler['once'] == true,
          ),
        );
        if (result.length > maxHandlerCallsPerHook) {
          throw const PluginHookRuntimeException('plugin_hook_handler_limit');
        }
      }
    }
    return List<_McpHookHandler>.unmodifiable(result);
  }

  static Map<String, dynamic> _readArguments(Object? value) {
    if (value == null) return const <String, dynamic>{};
    if (value is! Map || value.keys.any((key) => key is! String)) {
      throw const PluginHookRuntimeException('plugin_hook_mcp_tool_arguments');
    }
    late final String encoded;
    try {
      encoded = jsonEncode(value);
    } on Object {
      throw const PluginHookRuntimeException('plugin_hook_mcp_tool_arguments');
    }
    if (utf8.encode(encoded).length > maxToolArgumentsBytes) {
      throw const PluginHookRuntimeException('plugin_hook_mcp_tool_arguments_too_large');
    }
    final decoded = jsonDecode(encoded);
    if (decoded is! Map) {
      throw const PluginHookRuntimeException('plugin_hook_mcp_tool_arguments');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _dispatchHandlers({
    required ExtensionRecord plugin,
    required Directory root,
    required PluginComponentDescriptor component,
    required PluginHookManifestBinding binding,
    required List<_McpHookHandler> handlers,
    required Set<int> onceInvoked,
    required PluginHookContext context,
  }) async {
    for (var index = 0; index < handlers.length; index++) {
      final handler = handlers[index];
      if (handler.once && onceInvoked.contains(index)) continue;
      if (!_matches(handler.matcher, context)) continue;
      if (handler.once) onceInvoked.add(index);

      final cancellation = PluginHookRuntimeCancellation();
      final timeout = Timer(
        Duration(milliseconds: handler.timeoutSeconds * 1000 - 100),
        cancellation.cancel,
      );
      try {
        cancellation.throwIfCancelled();
        await _executeMcpTool(
          PluginHookMcpToolInvocation(
            pluginId: plugin.id,
            hookId: binding.hookId,
            eventName: binding.manifestEventName,
            serverName: handler.serverName,
            toolName: handler.toolName,
            arguments: handler.arguments,
            cancellation: cancellation,
            verifyCurrent: () => _verifyCurrent(
              root: root,
              pluginId: plugin.id,
              packageDigest: binding.pluginSourceDigest,
              component: component,
              binding: binding,
            ),
          ),
        ).timeout(
          Duration(seconds: handler.timeoutSeconds),
        );
        cancellation.throwIfCancelled();
      } on TimeoutException {
        cancellation.cancel();
        rethrow;
      } finally {
        timeout.cancel();
        cancellation.cancel();
      }
    }
  }

  static bool _matches(String? matcher, PluginHookContext context) {
    final raw = matcher?.trim() ?? '';
    if (raw.isEmpty || raw == '*') return true;
    if (context.event != PluginHookEvent.beforeTool &&
        context.event != PluginHookEvent.afterTool) {
      return false;
    }
    final toolName = context.data['tool_name'];
    if (toolName is! String || toolName.isEmpty) return false;
    final allowed = raw.split('|').map((item) => item.trim()).toSet();
    if (allowed.contains('*')) return true;
    // Only exact tool names are accepted. Regexes and globs are not executed.
    return allowed.contains(toolName);
  }

  Future<void> _verifyCurrent({
    required Directory root,
    required String pluginId,
    required String packageDigest,
    required PluginComponentDescriptor component,
    required PluginHookManifestBinding binding,
  }) async {
    final current = await _registry.get('plugin', pluginId);
    if (current == null ||
        current.status != ExtensionLifecycleStatus.enabled ||
        current.digest != packageDigest) {
      throw const PluginHookRuntimeException('plugin_hook_source_changed');
    }
    if (!await _approvals.isApproved(binding)) {
      throw const PluginHookRuntimeException('plugin_hook_approval_revoked');
    }
    // Re-resolve the Plugin directory to detect replacement by a symlink
    // or a path outside the application-managed Plugins root.
    final currentRoot = await _resolvePluginRoot(pluginId);
    if (p.normalize(currentRoot.path) != p.normalize(root.path)) {
      throw const PluginHookRuntimeException('plugin_hook_root_changed');
    }
    // Re-inspect the installed package to catch mutations outside the Hook
    // file too, then verify that the exact Hook component still exists.
    final inspection = await _manifestService.inspectDirectory(currentRoot);
    if ('sha256:' + inspection.sourceDigest != packageDigest ||
        !inspection.components.any(
          (candidate) =>
              candidate.kind == 'hook' &&
              candidate.relativePath == component.relativePath &&
              candidate.digest == component.digest &&
              candidate.sizeBytes == component.sizeBytes,
        )) {
      throw const PluginHookRuntimeException('plugin_hook_component_changed');
    }
    await _readVerifiedComponent(currentRoot, component);
  }

  static Future<List<int>> _readVerifiedComponent(
    Directory pluginRoot,
    PluginComponentDescriptor component,
  ) async {
    final relative = component.relativePath;
    if (relative.isEmpty ||
        relative.startsWith('/') ||
        relative.contains(r'\') ||
        relative.contains(':') ||
        relative.split('/').any(
          (part) => part.isEmpty || part == '.' || part == '..',
        )) {
      throw const PluginHookRuntimeException('plugin_hook_component_path_invalid');
    }
    final root = p.normalize(await pluginRoot.resolveSymbolicLinks());
    var current = root;
    final segments = relative.split('/');
    for (var index = 0; index < segments.length; index++) {
      current = p.join(current, segments[index]);
      final type = await FileSystemEntity.type(
        current,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw const PluginHookRuntimeException('plugin_hook_symlink_rejected');
      }
      final last = index == segments.length - 1;
      if (last && type != FileSystemEntityType.file) {
        throw const PluginHookRuntimeException('plugin_hook_component_missing');
      }
      if (!last && type != FileSystemEntityType.directory) {
        throw const PluginHookRuntimeException('plugin_hook_component_path_invalid');
      }
    }
    final file = File(current);
    final size = await file.length();
    if (size != component.sizeBytes ||
        size < 1 ||
        size > PluginHookManifest.maxManifestBytes) {
      throw const PluginHookRuntimeException('plugin_hook_component_size_changed');
    }
    final bytes = await file.readAsBytes();
    if ('sha256:' + sha256.convert(bytes).toString() != component.digest) {
      throw const PluginHookRuntimeException('plugin_hook_component_digest_changed');
    }
    return bytes;
  }
}

Map<String, dynamic> _freezeJsonMap(Map<String, dynamic> source) {
  final decoded = jsonDecode(jsonEncode(source));
  if (decoded is! Map) {
    throw const PluginHookRuntimeException('plugin_hook_arguments_invalid');
  }
  Object? freeze(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.unmodifiable({
        for (final entry in value.entries)
          if (entry.key is String) entry.key as String: freeze(entry.value),
      });
    }
    if (value is List) {
      return List<Object?>.unmodifiable(value.map(freeze));
    }
    return value;
  }
  return Map<String, dynamic>.unmodifiable(
    Map<String, dynamic>.from(freeze(decoded) as Map),
  );
}
