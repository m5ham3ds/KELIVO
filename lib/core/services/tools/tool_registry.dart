import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import '../../utils/token_estimator.dart';

enum ToolExposure { direct, deferred, hidden }

enum ToolPermissionPolicy { inheritConversation, requireApproval, alwaysRequireApproval, denied }
enum ToolExecutionStatus { succeeded, failed, cancelled }

class ToolRegistryException implements Exception {
  const ToolRegistryException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => '$code: $message';
}

class ToolCancellationException implements Exception {
  const ToolCancellationException([this.reason = 'cancelled']);
  final String reason;
}

class ToolsetDescriptor {
  const ToolsetDescriptor({required this.id, required this.title, this.description = '', this.enabledByDefault = false});
  final String id;
  final String title;
  final String description;
  final bool enabledByDefault;
}

class ToolExecutionInvocation {
  ToolExecutionInvocation({required this.toolCallId, required this.toolName, required Map<String, dynamic> arguments, this.checkCancelled})
    : arguments = _freezeJsonMap(arguments);
  final String toolCallId;
  final String toolName;
  final Map<String, dynamic> arguments;
  final void Function()? checkCancelled;
}

typedef ToolExecutor = FutureOr<ToolExecutionResult> Function(ToolExecutionInvocation invocation);

class ToolExecutionResult {
  const ToolExecutionResult({required this.status, this.code, this.structuredContent, this.safeText = '', this.outputReferences = const <Map<String, Object?>>[], this.duration = Duration.zero, this.retryable = false, this.errorClass});
  final ToolExecutionStatus status;
  final String? code;
  final Object? structuredContent;
  final String safeText;
  final List<Map<String, Object?>> outputReferences;
  final Duration duration;
  final bool retryable;
  final String? errorClass;

  Map<String, Object?> toJson() => <String, Object?>{
    'status': status.name,
    if (code != null) 'code': code,
    if (structuredContent != null) 'structuredContent': structuredContent,
    'safeText': safeText,
    'outputReferences': outputReferences,
    'durationMs': duration.inMilliseconds < 0 ? 0 : duration.inMilliseconds,
    'retryable': retryable,
    if (errorClass != null) 'errorClass': errorClass,
  };
}

class ToolRegistryEntry {
  ToolRegistryEntry({
    required this.namespace,
    required this.name,
    String? exposedName,
    required Map<String, dynamic> definition,
    this.exposure = ToolExposure.direct,
    Set<String> toolsetIds = const <String>{},
    this.permissionPolicy = ToolPermissionPolicy.inheritConversation,
    this.supportsCancellation = true,
    this.maxOutputBytes = 256 * 1024,
    this.executor,
  }) : exposedName = exposedName ?? name,
       definition = _freezeJsonMap(definition),
       toolsetIds = Set<String>.unmodifiable(toolsetIds);

  final String namespace;
  final String name;
  final String exposedName;
  final Map<String, dynamic> definition;
  final ToolExposure exposure;
  final Set<String> toolsetIds;
  final ToolPermissionPolicy permissionPolicy;
  final bool supportsCancellation;
  final int maxOutputBytes;
  final ToolExecutor? executor;
  String get qualifiedId => '$namespace:$name';
  String get description {
    final function = definition['function'];
    if (function is! Map) return '';
    final value = function['description'];
    return value is String ? value : '';
  }
  Map<String, Object?> deferredMetadata() => <String, Object?>{
    'namespace': namespace,
    'name': name,
    'exposedName': exposedName,
    'exposure': exposure.name,
    'description': description,
    'toolsetIds': toolsetIds.toList()..sort(),
    'permissionPolicy': permissionPolicy.name,
    'supportsCancellation': supportsCancellation,
  };
}

class ToolRegistryBuilder {
  final Map<String, ToolsetDescriptor> _toolsets = <String, ToolsetDescriptor>{};
  final Map<String, ToolRegistryEntry> _entries = <String, ToolRegistryEntry>{};
  final Map<String, String> _exposedNames = <String, String>{};

  void registerToolset(ToolsetDescriptor toolset) {
    if (!_isValidToolsetId(toolset.id) || toolset.title.trim().isEmpty) {
      throw const ToolRegistryException('invalid_toolset', 'Toolset id and title must be valid and non-empty.');
    }
    if (_toolsets.containsKey(toolset.id)) {
      throw ToolRegistryException('duplicate_toolset', 'Toolset already registered: ${toolset.id}');
    }
    _toolsets[toolset.id] = toolset;
  }

  void register(ToolRegistryEntry entry) {
    if (!_isValidNamespace(entry.namespace) || !_isValidToolName(entry.name) || !_isValidToolName(entry.exposedName)) {
      throw ToolRegistryException('invalid_tool_identity', 'Invalid tool namespace, name, or exposed name: ${entry.qualifiedId}');
    }
    if (entry.maxOutputBytes < 1 || entry.maxOutputBytes > 1024 * 1024) {
      throw const ToolRegistryException('invalid_tool_output_limit', 'Tool output cap must be between 1 byte and 1 MiB.');
    }
    for (final toolsetId in entry.toolsetIds) {
      if (!_toolsets.containsKey(toolsetId)) {
        throw ToolRegistryException('unknown_toolset', 'Tool ${entry.exposedName} references unknown toolset $toolsetId.');
      }
    }
    _validateDefinition(entry);
    if (_entries.containsKey(entry.qualifiedId)) {
      throw ToolRegistryException('duplicate_tool_identity', 'Tool identity is already registered: ${entry.qualifiedId}');
    }
    if (entry.exposedName == ToolRegistrySession.loadDeferredToolName) {
      throw const ToolRegistryException('reserved_tool_name', 'The deferred loader name is reserved by the registry.');
    }
    final existing = _exposedNames[entry.exposedName];
    if (existing != null) {
      throw ToolRegistryException('tool_name_collision', 'Exposed name ${entry.exposedName} is already owned by $existing.');
    }
    _entries[entry.qualifiedId] = entry;
    _exposedNames[entry.exposedName] = entry.qualifiedId;
  }

  ToolRegistrySnapshot build({Object? adapterSnapshot}) => ToolRegistrySnapshot._(
    entries: _entries.values.toList(growable: false),
    toolsets: _toolsets.values.toList(growable: false),
    adapterSnapshot: adapterSnapshot,
  );

  void _validateDefinition(ToolRegistryEntry entry) {
    final definition = entry.definition;
    if (definition['type'] != 'function') {
      throw const ToolRegistryException('invalid_tool_definition', 'Only provider-neutral function tool definitions are accepted.');
    }
    final function = definition['function'];
    if (function is! Map || function['name'] != entry.exposedName) {
      throw const ToolRegistryException('invalid_tool_definition_name', 'Function name must match the registered exposed name.');
    }
    final parameters = function['parameters'];
    if (parameters is! Map) {
      throw const ToolRegistryException('invalid_tool_schema', 'Function parameters must be a JSON object schema.');
    }
    if (utf8.encode(jsonEncode(parameters)).length > 64 * 1024) {
      throw const ToolRegistryException('tool_schema_too_large', 'Tool schema exceeds the 64 KiB registry limit.');
    }
  }
}

/// Resolves an assistant's allow-list against the source Toolsets available
/// in this turn. Unknown/stale IDs are ignored and the internal core set is
/// always retained so control-plane tools remain reachable.
abstract final class ToolsetSelectionPolicy {
  static Set<String> resolve({
    required Iterable<String> availableToolsetIds,
    List<String>? configuredToolsetIds,
    List<String>? conversationToolsetIds,
  }) {
    final available = availableToolsetIds.toSet()..remove('core');
    final assistantAllowed = configuredToolsetIds == null
        ? available
        : available.intersection(configuredToolsetIds.toSet());
    // Conversation/task scope may narrow an assistant, never widen it.
    final conversationAllowed = conversationToolsetIds == null
        ? assistantAllowed
        : assistantAllowed.intersection(conversationToolsetIds.toSet());
    return Set<String>.unmodifiable(<String>{'core', ...conversationAllowed});
  }
}

class ToolRegistrySnapshot {
  ToolRegistrySnapshot._({
    required List<ToolRegistryEntry> entries,
    required List<ToolsetDescriptor> toolsets,
    this.adapterSnapshot,
  }) : entries = List<ToolRegistryEntry>.unmodifiable(entries),
      toolsets = List<ToolsetDescriptor>.unmodifiable(toolsets),
      _byExposedName = Map<String, ToolRegistryEntry>.unmodifiable({for (final entry in entries) entry.exposedName: entry}),
      _toolsetsById = Map<String, ToolsetDescriptor>.unmodifiable({for (final toolset in toolsets) toolset.id: toolset});

  final List<ToolRegistryEntry> entries;
  final Object? adapterSnapshot;
  final List<ToolsetDescriptor> toolsets;
  final Map<String, ToolRegistryEntry> _byExposedName;
  final Map<String, ToolsetDescriptor> _toolsetsById;

  factory ToolRegistrySnapshot.fromProviderDefinitions(
    List<Map<String, dynamic>> definitions, {
    Object? adapterSnapshot,
    Iterable<ToolsetDescriptor> additionalToolsets = const <ToolsetDescriptor>[],
    Map<String, String> namespaceByToolName = const <String, String>{},
    Map<String, String> toolsetByToolName = const <String, String>{},
    Map<String, ToolExposure> exposureByToolName = const <String, ToolExposure>{},
  }) {
    final builder = ToolRegistryBuilder()
      ..registerToolset(
        const ToolsetDescriptor(
          id: 'core',
          title: 'Core tools',
          description: 'Existing KELIVO tools exposed through the legacy handler.',
          enabledByDefault: true,
        ),
      );
    for (final toolset in additionalToolsets) {
      builder.registerToolset(toolset);
    }
    for (final definition in definitions) {
      final function = definition['function'];
      if (function is! Map || function['name'] is! String) {
        throw const ToolRegistryException('invalid_tool_definition_name', 'A provider tool definition has no function name.');
      }
      final name = function['name'] as String;
      builder.register(
        ToolRegistryEntry(
          namespace: namespaceByToolName[name] ?? 'kelivo',
          name: name,
          exposedName: name,
          definition: definition,
          toolsetIds: <String>{toolsetByToolName[name] ?? 'core'},
          exposure: exposureByToolName[name] ?? ToolExposure.direct,
        ),
      );
    }
    return builder.build(adapterSnapshot: adapterSnapshot);
  }

  ToolRegistryEntry? entryFor(String exposedName) => _byExposedName[exposedName];

  ToolRegistrySession createSession({Set<String>? selectedToolsets, int maxDirectTools = 512, int maxDirectSchemaBytes = 2 * 1024 * 1024, int maxDeferredMetadataBytes = 64 * 1024, int maxDirectTokens = 32 * 1024}) {
    if (maxDirectTools < 0 || maxDirectSchemaBytes < 0 || maxDeferredMetadataBytes < 0 || maxDirectTokens < 0) {
      throw const ToolRegistryException('invalid_tool_budget', 'Tool budgets cannot be negative.');
    }
    final enabled = selectedToolsets == null
        ? _toolsetsById.values.where((toolset) => toolset.enabledByDefault).map((toolset) => toolset.id).toSet()
        : Set<String>.unmodifiable(selectedToolsets);
    for (final id in enabled) {
      if (!_toolsetsById.containsKey(id)) {
        throw ToolRegistryException('unknown_toolset', 'Selected toolset is not registered: $id');
      }
    }
    final direct = <ToolRegistryEntry>[];
    final deferred = <ToolRegistryEntry>[];
    var directBytes = 0;
    var deferredBytes = 0;
    for (final entry in entries) {
      if (!_isSelected(entry, enabled)) continue;
      switch (entry.exposure) {
        case ToolExposure.direct:
          direct.add(entry);
          directBytes += utf8.encode(jsonEncode(entry.definition)).length;
          break;
        case ToolExposure.deferred:
          deferred.add(entry);
          deferredBytes += utf8.encode(jsonEncode(entry.deferredMetadata())).length;
          break;
        case ToolExposure.hidden:
          break;
      }
    }
    final loaderBytes = deferred.isEmpty
        ? 0
        : utf8.encode(jsonEncode(_deferredLoaderDefinition(deferred))).length;
    if (direct.length + (deferred.isEmpty ? 0 : 1) > maxDirectTools) {
      throw ToolRegistryException(
        'direct_tool_count_budget_exceeded',
        'Direct tool count including the deferred loader exceeds limit $maxDirectTools.',
      );
    }
    if (directBytes + loaderBytes > maxDirectSchemaBytes) {
      throw const ToolRegistryException(
        'direct_tool_schema_budget_exceeded',
        'Direct tool definitions and deferred loader exceed the configured byte budget.',
      );
    }
    if (deferredBytes > maxDeferredMetadataBytes) {
      throw const ToolRegistryException(
        'deferred_metadata_budget_exceeded',
        'Deferred tool metadata exceeds the configured byte budget.',
      );
    }
    final initialDefinitions = <Map<String, dynamic>>[
      for (final entry in direct) entry.definition,
      if (deferred.isNotEmpty) _deferredLoaderDefinition(deferred),
    ];
    if (estimateToolsTokens(initialDefinitions) > maxDirectTokens) {
      throw const ToolRegistryException(
        'direct_tool_token_budget_exceeded',
        'Direct tool definitions and deferred loader exceed the estimated token budget.',
      );
    }
    return ToolRegistrySession._(
      snapshot: this,
      selectedToolsets: enabled,
      directEntries: direct,
      deferredEntries: deferred,
      directSchemaBytes: directBytes,
      maxDirectTools: maxDirectTools,
      maxDirectSchemaBytes: maxDirectSchemaBytes,
      maxDirectTokens: maxDirectTokens,
    );
  }

  Future<ToolExecutionResult> execute(ToolRegistrySession session, ToolExecutionInvocation invocation) async {
    final entry = _byExposedName[invocation.toolName];
    if (entry == null || !session.canExecute(invocation.toolName)) {
      throw const ToolRegistryException('tool_not_exposed', 'The tool is not directly exposed or loaded in this turn.');
    }
    final executor = entry.executor;
    if (executor == null) {
      throw const ToolRegistryException('tool_executor_unavailable', 'The registered adapter has no execution handler.');
    }
    try {
      invocation.checkCancelled?.call();
      final result = await executor(invocation);
      invocation.checkCancelled?.call();
      if (utf8.encode(jsonEncode(result.toJson())).length > entry.maxOutputBytes) {
        return ToolExecutionResult(status: ToolExecutionStatus.failed, code: 'output_limit_exceeded', safeText: 'Tool output exceeded its configured size limit.', duration: result.duration, errorClass: 'output_limit');
      }
      return result;
    } on ToolCancellationException catch (error) {
      return ToolExecutionResult(status: ToolExecutionStatus.cancelled, code: error.reason, safeText: 'Tool execution was cancelled.', errorClass: 'cancelled');
    }
  }

  static bool _isSelected(ToolRegistryEntry entry, Set<String> selectedToolsets) =>
      entry.toolsetIds.isEmpty || entry.toolsetIds.any(selectedToolsets.contains);
}

class ToolRegistrySession {
  static const String loadDeferredToolName = 'kelivo_load_deferred_tool';

  ToolRegistrySession._({
    required ToolRegistrySnapshot snapshot,
    required Set<String> selectedToolsets,
    required List<ToolRegistryEntry> directEntries,
    required List<ToolRegistryEntry> deferredEntries,
    required this.maxDirectTools,
    required this.maxDirectSchemaBytes,
    required this.maxDirectTokens,
    required int directSchemaBytes,
  }) : _snapshot = snapshot,
       selectedToolsets = Set<String>.unmodifiable(selectedToolsets),
       _directEntries = List<ToolRegistryEntry>.unmodifiable(directEntries),
       _deferredEntries = Map<String, ToolRegistryEntry>.unmodifiable({
         for (final entry in deferredEntries) entry.exposedName: entry,
       }),
       _directSchemaBytes = directSchemaBytes;

  final ToolRegistrySnapshot _snapshot;
  Object? get adapterSnapshot => _snapshot.adapterSnapshot;
  final Set<String> selectedToolsets;
  final List<ToolRegistryEntry> _directEntries;
  final Map<String, ToolRegistryEntry> _deferredEntries;
  final Set<String> _loadedDeferredNames = <String>{};
  final int _directSchemaBytes;
  final int maxDirectTools;
  final int maxDirectSchemaBytes;
  final int maxDirectTokens;
  int _loadedDeferredBytes = 0;
  List<Map<String, dynamic>>? _directDefinitionsCache;

  /// A live, read-only List view. Provider adapters re-read it for each HTTP
  /// round, so a deferred schema loaded between rounds appears on the next
  /// request without rebuilding the turn or mutating provider-owned payloads.
  List<Map<String, dynamic>> get providerDefinitions =>
      ToolRegistryDefinitionsView._(this);

  List<Map<String, dynamic>> get directDefinitions {
    final cached = _directDefinitionsCache;
    if (cached != null) return cached;
    final definitions = <Map<String, dynamic>>[
      for (final entry in _directEntries) entry.definition,
      for (final name in _loadedDeferredNames)
        _deferredEntries[name]!.definition,
    ];
    final pending = _pendingDeferredEntries;
    if (pending.isNotEmpty) {
      definitions.add(_deferredLoaderDefinition(pending));
    }
    return _directDefinitionsCache =
        List<Map<String, dynamic>>.unmodifiable(definitions);
  }

  int get directDefinitionTokens => estimateToolsTokens(directDefinitions);

  int get directDefinitionBytes {
    final pending = _pendingDeferredEntries;
    final loaderBytes = pending.isEmpty
        ? 0
        : utf8.encode(jsonEncode(_deferredLoaderDefinition(pending))).length;
    return _directSchemaBytes + _loadedDeferredBytes + loaderBytes;
  }

  int get directDefinitionCount =>
      _directEntries.length +
      _loadedDeferredNames.length +
      (_pendingDeferredEntries.isEmpty ? 0 : 1);

  List<ToolRegistryEntry> get _pendingDeferredEntries =>
      _deferredEntries.values
          .where((entry) => !_loadedDeferredNames.contains(entry.exposedName))
          .toList(growable: false);

  List<Map<String, Object?>> get deferredToolIndex =>
      List<Map<String, Object?>>.unmodifiable(
        _pendingDeferredEntries.map(
          (entry) => Map<String, Object?>.unmodifiable(
            entry.deferredMetadata(),
          ),
        ),
      );

  bool canExecute(String exposedName) =>
      _directEntries.any((entry) => entry.exposedName == exposedName) ||
      _loadedDeferredNames.contains(exposedName);

  /// Names currently executable in this parent turn. Deferred tools are only
  /// included after this session has loaded them explicitly.
  Set<String> get executableToolNames => Set<String>.unmodifiable({
    for (final entry in _directEntries) entry.exposedName,
    ..._loadedDeferredNames,
  });

  /// Creates a child session whose exposed tools are a strict subset of this
  /// session's currently executable tools. It cannot load additional deferred
  /// tools or widen the selected Toolsets.
  ToolRegistrySession createRestrictedSession({
    required Iterable<String> allowedToolNames,
  }) {
    final requested = <String>{};
    var count = 0;
    for (final rawName in allowedToolNames) {
      count++;
      if (count > 512) {
        throw const ToolRegistryException(
          'agent_tool_allowlist_too_large',
          'A delegated Agent tool allow-list cannot exceed 512 names.',
        );
      }
      final name = rawName.trim();
      if (_isValidToolName(name)) requested.add(name);
    }

    final activeEntries = <ToolRegistryEntry>[
      ..._directEntries,
      for (final name in _loadedDeferredNames) _deferredEntries[name]!,
    ];
    final allowedEntries = activeEntries
        .where((entry) => requested.contains(entry.exposedName))
        .toList(growable: false);

    final builder = ToolRegistryBuilder();
    for (final toolset in _snapshot.toolsets) {
      builder.registerToolset(toolset);
    }
    for (final entry in allowedEntries) {
      // Loaded deferred tools become direct only inside this child session.
      // The parent session and its deferred-loading state remain unchanged.
      builder.register(
        ToolRegistryEntry(
          namespace: entry.namespace,
          name: entry.name,
          exposedName: entry.exposedName,
          definition: entry.definition,
          exposure: ToolExposure.direct,
          toolsetIds: entry.toolsetIds,
          // The child delegates through the original parent gateway, which
          // enforces the source entry's permission policy exactly once.
          permissionPolicy: ToolPermissionPolicy.inheritConversation,
          supportsCancellation: entry.supportsCancellation,
          maxOutputBytes: entry.maxOutputBytes,
          executor: entry.executor,
        ),
      );
    }

    return builder.build(adapterSnapshot: adapterSnapshot).createSession(
      selectedToolsets: selectedToolsets,
      maxDirectTools: maxDirectTools,
      maxDirectSchemaBytes: maxDirectSchemaBytes,
      maxDeferredMetadataBytes: 0,
      maxDirectTokens: maxDirectTokens,
    );
  }

  Map<String, dynamic> loadDeferredTool(String exposedName) {
    final entry = _deferredEntries[exposedName];
    if (entry == null) {
      throw const ToolRegistryException(
        'deferred_tool_not_found',
        'The tool is not available in the selected toolsets.',
      );
    }
    if (_loadedDeferredNames.contains(exposedName)) {
      return entry.definition;
    }

    final nextLoadedBytes =
        _loadedDeferredBytes +
        utf8.encode(jsonEncode(entry.definition)).length;
    final remaining = _pendingDeferredEntries
        .where((candidate) => candidate.exposedName != exposedName)
        .toList(growable: false);
    final nextLoaderBytes = remaining.isEmpty
        ? 0
        : utf8.encode(jsonEncode(_deferredLoaderDefinition(remaining))).length;
    final nextDirectBytes =
        _directSchemaBytes + nextLoadedBytes + nextLoaderBytes;
    final nextDirectCount =
        _directEntries.length +
        _loadedDeferredNames.length +
        1 +
        (remaining.isEmpty ? 0 : 1);

    if (nextDirectCount > maxDirectTools) {
      throw const ToolRegistryException(
        'direct_tool_count_budget_exceeded',
        'Loading this deferred tool would exceed the direct tool count budget.',
      );
    }
    if (nextDirectBytes > maxDirectSchemaBytes) {
      throw const ToolRegistryException(
        'direct_tool_schema_budget_exceeded',
        'Loading this deferred tool would exceed the direct schema byte budget.',
      );
    }
    final nextDefinitions = <Map<String, dynamic>>[
      for (final directEntry in _directEntries) directEntry.definition,
      for (final loadedName in _loadedDeferredNames)
        _deferredEntries[loadedName]!.definition,
      entry.definition,
      if (remaining.isNotEmpty) _deferredLoaderDefinition(remaining),
    ];
    if (estimateToolsTokens(nextDefinitions) > maxDirectTokens) {
      throw const ToolRegistryException(
        'direct_tool_token_budget_exceeded',
        'Loading this deferred tool would exceed the estimated token budget.',
      );
    }

    _loadedDeferredBytes = nextLoadedBytes;
    _loadedDeferredNames.add(exposedName);
    _directDefinitionsCache = null;
    return entry.definition;
  }

  bool isToolsetEnabled(String id) => selectedToolsets.contains(id);
  ToolRegistryEntry? entryFor(String exposedName) =>
      _snapshot.entryFor(exposedName);
}

class ToolRegistryDefinitionsView extends ListBase<Map<String, dynamic>> {
  ToolRegistryDefinitionsView._(this._session);

  final ToolRegistrySession? _session;

  @override
  int get length => _session?.directDefinitionCount ?? 0;

  @override
  set length(int value) {
    throw UnsupportedError('Tool registry provider definitions are read-only.');
  }

  @override
  Map<String, dynamic> operator [](int index) {
    final session = _session;
    if (session == null) {
      throw StateError('Tool registry definitions view is not attached.');
    }
    return session.directDefinitions[index];
  }

  @override
  void operator []=(int index, Map<String, dynamic> value) {
    throw UnsupportedError('Tool registry provider definitions are read-only.');
  }
}

Map<String, dynamic> _deferredLoaderDefinition(
  List<ToolRegistryEntry> deferredEntries,
) {
  final names = deferredEntries.map((entry) => entry.exposedName).toList();
  final catalog = deferredEntries
      .map((entry) => '- ${entry.exposedName}: ${entry.description}')
      .join('\n');
  return <String, dynamic>{
    'type': 'function',
    'function': <String, dynamic>{
      'name': ToolRegistrySession.loadDeferredToolName,
      'description': [
        'Load a deferred KELIVO tool schema for this conversation turn. ',
        'The load operation only reveals the schema; it does not execute the tool. ',
        'After loading, the tool becomes available on the next model request. ',
        'Available deferred tools:\n',
        catalog,
      ].join(),
      'parameters': <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'tool_name': <String, dynamic>{
            'type': 'string',
            'enum': names,
            'description': 'Exact exposed name of the deferred tool to load.',
          },
        },
        'required': <String>['tool_name'],
        'additionalProperties': false,
      },
    },
  };
}

typedef ToolRegistryCallDelegate = Future<Object?> Function(
  String name,
  Map<String, dynamic> arguments, {
  String? toolCallId,
});

typedef ToolRegistryPolicyGate = Future<void> Function(
  ToolRegistryEntry entry, {
  String? toolCallId,
});

/// Turn-scoped exposure gateway. It validates registry membership and the
/// exact adapter snapshot before handing execution to KELIVO's existing
/// permission-aware ToolCallHandler.
class ToolRegistryCallGateway {
  ToolRegistryCallGateway({
    required this.session,
    required this.delegate,
    required Object? expectedAdapterSnapshot,
    this.policyGate,
  }) {
    if (!identical(session.adapterSnapshot, expectedAdapterSnapshot)) {
      throw StateError('tool_registry_adapter_snapshot_mismatch');
    }
  }

  final ToolRegistrySession session;
  final ToolRegistryCallDelegate delegate;
  final ToolRegistryPolicyGate? policyGate;

  // Carry the narrowest active tool scope through nested asynchronous delegates.
  static const Symbol _allowedToolNamesZoneKey =
      #kelivoToolRegistryAllowedToolNames;

  static Set<String>? get currentAllowedToolNames {
    final value = Zone.current[_allowedToolNamesZoneKey];
    return value is Set<String> ? value : null;
  }

  Future<Object?> call(
    String name,
    Map<String, dynamic> arguments, {
    String? toolCallId,
  }) async {
    if (name == ToolRegistrySession.loadDeferredToolName) {
      if (arguments.length != 1 || arguments['tool_name'] is! String) {
        throw const ToolRegistryException(
          'invalid_deferred_tool_request',
          'Deferred loading requires exactly one string tool_name argument.',
        );
      }
      final requestedName = arguments['tool_name'] as String;
      session.loadDeferredTool(requestedName);
      return jsonEncode(<String, Object?>{
        'status': 'loaded',
        'tool_name': requestedName,
        'instruction':
            'The tool schema is now available. Use it in the next model request.',
      });
    }

    final entry = session.entryFor(name);
    if (entry == null || !session.canExecute(name)) {
      throw const ToolRegistryException(
        'tool_not_exposed',
        'The tool is not directly exposed or loaded in this turn.',
      );
    }

    final inheritedAllowed = currentAllowedToolNames;
    final sessionAllowed = session.executableToolNames;
    final effectiveAllowed = inheritedAllowed == null
        ? sessionAllowed
        : inheritedAllowed.intersection(sessionAllowed);
    final scopedAllowed = Set<String>.unmodifiable(effectiveAllowed);

    return runZoned<Future<Object?>>(
      () async {
        switch (entry.permissionPolicy) {
          case ToolPermissionPolicy.inheritConversation:
            // The existing ToolCallHandler remains the permission authority.
            break;
          case ToolPermissionPolicy.denied:
            throw const ToolRegistryException(
              'tool_permission_denied',
              'This registered tool is denied by registry policy.',
            );
          case ToolPermissionPolicy.requireApproval:
          case ToolPermissionPolicy.alwaysRequireApproval:
            final gate = policyGate;
            if (gate == null) {
              throw const ToolRegistryException(
                'tool_permission_policy_unavailable',
                'The registry requires an approval gate but none was supplied.',
              );
            }
            await gate(entry, toolCallId: toolCallId);
        }

        return delegate(name, arguments, toolCallId: toolCallId);
      },
      zoneValues: {_allowedToolNamesZoneKey: scopedAllowed},
    );
  }

  ToolRegistryCallDelegate bind() => call;
}

bool _isValidNamespace(String value) => RegExp(r'^[A-Za-z][A-Za-z0-9._-]{0,63}$').hasMatch(value);
bool _isValidToolName(String value) => RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]{0,63}$').hasMatch(value);
bool _isValidToolsetId(String value) => RegExp(r'^[a-z][a-z0-9._-]{0,63}$').hasMatch(value);

Map<String, dynamic> _freezeJsonMap(Map<String, dynamic> value) {
  final decoded = jsonDecode(jsonEncode(value));
  if (decoded is! Map) {
    throw const ToolRegistryException('invalid_json_value', 'Tool definitions must be JSON objects.');
  }
  return _freezeMap(decoded);
}

Map<String, dynamic> _freezeMap(Map value) => Map<String, dynamic>.unmodifiable({
  for (final entry in value.entries) entry.key.toString(): _freezeValue(entry.value),
});

Object? _freezeValue(Object? value) {
  if (value is Map) return _freezeMap(value);
  if (value is List) return List<Object?>.unmodifiable(value.map(_freezeValue));
  return value;
}