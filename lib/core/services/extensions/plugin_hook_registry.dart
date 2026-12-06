import 'dart:async';
import 'dart:convert';

/// Internal lifecycle events supported by KELIVO's first Plugin Hook runtime.
/// External manifest event names must be mapped explicitly by a future adapter.
enum PluginHookEvent {
  sessionStart,
  beforeTool,
  afterTool,
  agentStart,
  agentComplete,
  stop,
}

enum PluginHookFailurePolicy {
  continueOnError,
  stopEvent,
}

enum PluginHookExecutionStatus {
  succeeded,
  failed,
  timedOut,
}

typedef PluginHookCallback = FutureOr<void> Function(
  PluginHookContext context,
);

final class PluginHookRegistryException implements Exception {
  const PluginHookRegistryException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// Immutable, bounded JSON data supplied by KELIVO for one lifecycle event.
final class PluginHookContext {
  PluginHookContext({
    required this.event,
    Map<String, Object?> data = const <String, Object?>{},
  }) : data = _freezeHookMap(data);

  final PluginHookEvent event;
  final Map<String, Object?> data;
}

/// A callback registration owned by KELIVO, not a command read from Plugin
/// JSON. The callback adapter is responsible for its own permission checks.
final class PluginHookRegistration {
  const PluginHookRegistration({
    required this.pluginId,
    required this.hookId,
    required this.sourceDigest,
    required this.event,
    required this.callback,
    this.priority = 100,
    this.timeout = const Duration(seconds: 5),
    this.failurePolicy = PluginHookFailurePolicy.continueOnError,
  });

  final String pluginId;
  final String hookId;
  final String sourceDigest;
  final PluginHookEvent event;
  final int priority;
  final Duration timeout;
  final PluginHookFailurePolicy failurePolicy;
  final PluginHookCallback callback;

  String get key => '$pluginId:$hookId';
}

/// A sanitized manifest-to-runtime event mapping. It carries no executable
/// payload and is stored in a separate catalog from trusted callbacks.
final class PluginHookManifestBinding {
  const PluginHookManifestBinding({
    required this.pluginId,
    required this.hookId,
    required this.manifestEventName,
    required this.sourceDigest,
    required this.event,
    required this.matcherGroupCount,
    required this.handlerCount,
  });

  final String pluginId;
  final String hookId;
  final String manifestEventName;
  final String sourceDigest;
  final PluginHookEvent event;
  final int matcherGroupCount;
  final int handlerCount;

  String get key => '$pluginId:$hookId';
  bool get enabledByDefault => false;
  bool get requiresUserApproval => true;

  void validate() {
    if (pluginId.trim().isEmpty ||
        pluginId.length > 160 ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}
  const PluginHookExecutionResult({
    required this.pluginId,
    required this.hookId,
    required this.event,
    required this.status,
    required this.duration,
    this.errorClass,
  });

  final String pluginId;
  final String hookId;
  final PluginHookEvent event;
  final PluginHookExecutionStatus status;
  final Duration duration;

  /// Exception class only. Raw exception messages can contain private data.
  final String? errorClass;
}

final class PluginHookDispatchReport {
  const PluginHookDispatchReport({
    required this.event,
    required this.results,
    required this.aborted,
  });

  final PluginHookEvent event;
  final List<PluginHookExecutionResult> results;
  final bool aborted;

  int get succeededCount => results
      .where((item) => item.status == PluginHookExecutionStatus.succeeded)
      .length;

  int get failedCount => results
      .where((item) => item.status == PluginHookExecutionStatus.failed)
      .length;

  int get timedOutCount => results
      .where((item) => item.status == PluginHookExecutionStatus.timedOut)
      .length;
}

/// Deterministic, disabled-by-default registry for internal Hook adapters.
///
/// This registry deliberately does not parse or execute Plugin shell commands.
/// A future manifest/Runtime adapter must verify the Plugin source, request
/// explicit approval, and provide a permission-aware callback before enabling
/// a registration.
final class PluginHookRegistry {
  static const int maxRegistrations = 128;
  static const int maxContextBytes = 64 * 1024;
  static const int maxTimeoutMs = 120 * 1000;

  static final Object _dispatchZoneKey = Object();

  final Map<String, PluginHookRegistration> _registrations =
      <String, PluginHookRegistration>{};
  final Set<String> _enabled = <String>{};
  final Map<String, PluginHookManifestBinding> _manifestBindings =
      <String, PluginHookManifestBinding>{};

  int get length => _registrations.length;
  int get manifestBindingCount => _manifestBindings.length;

  List<PluginHookManifestBinding> manifestBindingsForPlugin(String pluginId) {
    final result = _manifestBindings.values
        .where((binding) => binding.pluginId == pluginId)
        .toList(growable: false)
      ..sort((left, right) {
        final event = left.manifestEventName.compareTo(right.manifestEventName);
        return event != 0 ? event : left.hookId.compareTo(right.hookId);
      });
    return List<PluginHookManifestBinding>.unmodifiable(result);
  }

  bool isEnabled(String pluginId, String hookId) =>
      _enabled.contains('$pluginId:$hookId');

  void register(PluginHookRegistration registration) {
    final pluginId = registration.pluginId.trim();
    final hookId = registration.hookId.trim();
    if (pluginId.isEmpty ||
        pluginId.length > 160 ||
        hookId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$').hasMatch(hookId)) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(
      registration.sourceDigest,
    )) {
      throw const PluginHookRegistryException('hook_source_digest_invalid');
    }
    if (registration.priority < -1000 || registration.priority > 1000) {
      throw const PluginHookRegistryException('hook_priority_invalid');
    }
    if (registration.timeout <= Duration.zero ||
        registration.timeout.inMilliseconds > maxTimeoutMs) {
      throw const PluginHookRegistryException('hook_timeout_invalid');
    }
    if (_registrations.length >= maxRegistrations &&
        !_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_registry_full');
    }
    if (_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_duplicate_registration');
    }

    // Registering or importing a Hook never enables it.
    _registrations[registration.key] = registration;
  }

  /// Atomically replaces the inert manifest catalog for one Plugin.
  ///
  /// These entries have no callback and are never dispatch candidates. They
  /// cannot be enabled by [enable] until a trusted runtime adapter registers
  /// a permission-aware callback separately.
  void replaceManifestBindingsForPlugin({
    required String pluginId,
    required Iterable<PluginHookManifestBinding> bindings,
  }) {
    if (pluginId.trim().isEmpty || pluginId.length > 160) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    final incoming = <String, PluginHookManifestBinding>{};
    for (final binding in bindings) {
      binding.validate();
      if (binding.pluginId != pluginId) {
        throw const PluginHookRegistryException('hook_manifest_binding_owner');
      }
      if (incoming.containsKey(binding.key)) {
        throw const PluginHookRegistryException('hook_manifest_binding_duplicate');
      }
      incoming[binding.key] = binding;
    }
    final retainedCount = _manifestBindings.values
        .where((binding) => binding.pluginId != pluginId)
        .length;
    if (retainedCount + incoming.length > maxRegistrations) {
      throw const PluginHookRegistryException('hook_manifest_catalog_full');
    }
    _manifestBindings.removeWhere((_, binding) => binding.pluginId == pluginId);
    _manifestBindings.addAll(incoming);
  }

  void removeManifestBindingsForPlugin(String pluginId) {
    _manifestBindings.removeWhere((_, binding) => binding.pluginId == pluginId);
  }

  /// Enables a registration only after an explicit approval and exact digest
  /// comparison. A changed Plugin source invalidates the old approval.
  void enable({
    required String pluginId,
    required String hookId,
    required String approvedSourceDigest,
    required bool userApproved,
  }) {
    final key = '$pluginId:$hookId';
    final registration = _registrations[key];
    if (registration == null) {
      throw const PluginHookRegistryException('hook_not_registered');
    }
    if (!userApproved) {
      throw const PluginHookRegistryException('hook_approval_required');
    }
    if (approvedSourceDigest != registration.sourceDigest) {
      throw const PluginHookRegistryException('hook_source_digest_changed');
    }
    _enabled.add(key);
  }

  void disable({required String pluginId, required String hookId}) {
    _enabled.remove('$pluginId:$hookId');
  }

  void unregister({required String pluginId, required String hookId}) {
    final key = '$pluginId:$hookId';
    _enabled.remove(key);
    _registrations.remove(key);
    _manifestBindings.remove(key);
  }

  Future<PluginHookDispatchReport> dispatch(
    PluginHookContext context,
  ) async {
    if (Zone.current[_dispatchZoneKey] == this) {
      throw const PluginHookRegistryException('hook_recursive_dispatch_blocked');
    }

    final candidates = _registrations.values
        .where(
          (registration) =>
              registration.event == context.event &&
              _enabled.contains(registration.key),
        )
        .toList(growable: false)
      ..sort((left, right) {
        final priority = left.priority.compareTo(right.priority);
        if (priority != 0) return priority;
        final plugin = left.pluginId.compareTo(right.pluginId);
        if (plugin != 0) return plugin;
        return left.hookId.compareTo(right.hookId);
      });

    final results = <PluginHookExecutionResult>[];
    var aborted = false;
    await runZoned(
      () async {
        for (final registration in candidates) {
          final stopwatch = Stopwatch()..start();
          try {
            await Future<void>.sync(
              () => registration.callback(context),
            ).timeout(registration.timeout);
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.succeeded,
                duration: stopwatch.elapsed,
              ),
            );
          } on TimeoutException {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.timedOut,
                duration: stopwatch.elapsed,
                errorClass: 'TimeoutException',
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } on Object catch (error) {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.failed,
                duration: stopwatch.elapsed,
                errorClass: error.runtimeType.toString(),
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } finally {
            stopwatch.stop();
          }
        }
      },
      zoneValues: <Object, Object>{_dispatchZoneKey: this},
    );

    return PluginHookDispatchReport(
      event: context.event,
      results: List<PluginHookExecutionResult>.unmodifiable(results),
      aborted: aborted,
    );
  }
}

Map<String, Object?> _freezeHookMap(Map<String, Object?> value) {
  late final String encoded;
  try {
    encoded = jsonEncode(value);
  } on Object {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  if (utf8.encode(encoded).length > PluginHookRegistry.maxContextBytes) {
    throw const PluginHookRegistryException('hook_context_too_large');
  }
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  return Map<String, Object?>.unmodifiable({
    for (final entry in decoded.entries)
      if (entry.key is String)
        entry.key as String: _freezeHookValue(entry.value),
  });
}

Object? _freezeHookValue(Object? value) {
  if (value == null || value is String || value is bool) return value;
  if (value is num) {
    if (!value.isFinite) {
      throw const PluginHookRegistryException('hook_context_invalid_number');
    }
    return value;
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeHookValue));
  }
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        if (entry.key is String)
          entry.key as String: _freezeHookValue(entry.value),
    });
  }
  throw const PluginHookRegistryException('hook_context_invalid');
}
).hasMatch(hookId) ||
        !RegExp(r'^[A-Za-z][A-Za-z0-9]{0,63}
  const PluginHookExecutionResult({
    required this.pluginId,
    required this.hookId,
    required this.event,
    required this.status,
    required this.duration,
    this.errorClass,
  });

  final String pluginId;
  final String hookId;
  final PluginHookEvent event;
  final PluginHookExecutionStatus status;
  final Duration duration;

  /// Exception class only. Raw exception messages can contain private data.
  final String? errorClass;
}

final class PluginHookDispatchReport {
  const PluginHookDispatchReport({
    required this.event,
    required this.results,
    required this.aborted,
  });

  final PluginHookEvent event;
  final List<PluginHookExecutionResult> results;
  final bool aborted;

  int get succeededCount => results
      .where((item) => item.status == PluginHookExecutionStatus.succeeded)
      .length;

  int get failedCount => results
      .where((item) => item.status == PluginHookExecutionStatus.failed)
      .length;

  int get timedOutCount => results
      .where((item) => item.status == PluginHookExecutionStatus.timedOut)
      .length;
}

/// Deterministic, disabled-by-default registry for internal Hook adapters.
///
/// This registry deliberately does not parse or execute Plugin shell commands.
/// A future manifest/Runtime adapter must verify the Plugin source, request
/// explicit approval, and provide a permission-aware callback before enabling
/// a registration.
final class PluginHookRegistry {
  static const int maxRegistrations = 128;
  static const int maxContextBytes = 64 * 1024;
  static const int maxTimeoutMs = 120 * 1000;

  static final Object _dispatchZoneKey = Object();

  final Map<String, PluginHookRegistration> _registrations =
      <String, PluginHookRegistration>{};
  final Set<String> _enabled = <String>{};

  int get length => _registrations.length;

  bool isEnabled(String pluginId, String hookId) =>
      _enabled.contains('$pluginId:$hookId');

  void register(PluginHookRegistration registration) {
    final pluginId = registration.pluginId.trim();
    final hookId = registration.hookId.trim();
    if (pluginId.isEmpty ||
        pluginId.length > 160 ||
        hookId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$').hasMatch(hookId)) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(
      registration.sourceDigest,
    )) {
      throw const PluginHookRegistryException('hook_source_digest_invalid');
    }
    if (registration.priority < -1000 || registration.priority > 1000) {
      throw const PluginHookRegistryException('hook_priority_invalid');
    }
    if (registration.timeout <= Duration.zero ||
        registration.timeout.inMilliseconds > maxTimeoutMs) {
      throw const PluginHookRegistryException('hook_timeout_invalid');
    }
    if (_registrations.length >= maxRegistrations &&
        !_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_registry_full');
    }
    if (_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_duplicate_registration');
    }

    // Registering or importing a Hook never enables it.
    _registrations[registration.key] = registration;
  }

  /// Enables a registration only after an explicit approval and exact digest
  /// comparison. A changed Plugin source invalidates the old approval.
  void enable({
    required String pluginId,
    required String hookId,
    required String approvedSourceDigest,
    required bool userApproved,
  }) {
    final key = '$pluginId:$hookId';
    final registration = _registrations[key];
    if (registration == null) {
      throw const PluginHookRegistryException('hook_not_registered');
    }
    if (!userApproved) {
      throw const PluginHookRegistryException('hook_approval_required');
    }
    if (approvedSourceDigest != registration.sourceDigest) {
      throw const PluginHookRegistryException('hook_source_digest_changed');
    }
    _enabled.add(key);
  }

  void disable({required String pluginId, required String hookId}) {
    _enabled.remove('$pluginId:$hookId');
  }

  void unregister({required String pluginId, required String hookId}) {
    final key = '$pluginId:$hookId';
    _enabled.remove(key);
    _registrations.remove(key);
  }

  Future<PluginHookDispatchReport> dispatch(
    PluginHookContext context,
  ) async {
    if (Zone.current[_dispatchZoneKey] == this) {
      throw const PluginHookRegistryException('hook_recursive_dispatch_blocked');
    }

    final candidates = _registrations.values
        .where(
          (registration) =>
              registration.event == context.event &&
              _enabled.contains(registration.key),
        )
        .toList(growable: false)
      ..sort((left, right) {
        final priority = left.priority.compareTo(right.priority);
        if (priority != 0) return priority;
        final plugin = left.pluginId.compareTo(right.pluginId);
        if (plugin != 0) return plugin;
        return left.hookId.compareTo(right.hookId);
      });

    final results = <PluginHookExecutionResult>[];
    var aborted = false;
    await runZoned(
      () async {
        for (final registration in candidates) {
          final stopwatch = Stopwatch()..start();
          try {
            await Future<void>.sync(
              () => registration.callback(context),
            ).timeout(registration.timeout);
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.succeeded,
                duration: stopwatch.elapsed,
              ),
            );
          } on TimeoutException {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.timedOut,
                duration: stopwatch.elapsed,
                errorClass: 'TimeoutException',
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } on Object catch (error) {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.failed,
                duration: stopwatch.elapsed,
                errorClass: error.runtimeType.toString(),
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } finally {
            stopwatch.stop();
          }
        }
      },
      zoneValues: <Object, Object>{_dispatchZoneKey: this},
    );

    return PluginHookDispatchReport(
      event: context.event,
      results: List<PluginHookExecutionResult>.unmodifiable(results),
      aborted: aborted,
    );
  }
}

Map<String, Object?> _freezeHookMap(Map<String, Object?> value) {
  late final String encoded;
  try {
    encoded = jsonEncode(value);
  } on Object {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  if (utf8.encode(encoded).length > PluginHookRegistry.maxContextBytes) {
    throw const PluginHookRegistryException('hook_context_too_large');
  }
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  return Map<String, Object?>.unmodifiable({
    for (final entry in decoded.entries)
      if (entry.key is String)
        entry.key as String: _freezeHookValue(entry.value),
  });
}

Object? _freezeHookValue(Object? value) {
  if (value == null || value is String || value is bool) return value;
  if (value is num) {
    if (!value.isFinite) {
      throw const PluginHookRegistryException('hook_context_invalid_number');
    }
    return value;
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeHookValue));
  }
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        if (entry.key is String)
          entry.key as String: _freezeHookValue(entry.value),
    });
  }
  throw const PluginHookRegistryException('hook_context_invalid');
}
).hasMatch(manifestEventName)) {
      throw const PluginHookRegistryException('hook_manifest_binding_identity');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}
  const PluginHookExecutionResult({
    required this.pluginId,
    required this.hookId,
    required this.event,
    required this.status,
    required this.duration,
    this.errorClass,
  });

  final String pluginId;
  final String hookId;
  final PluginHookEvent event;
  final PluginHookExecutionStatus status;
  final Duration duration;

  /// Exception class only. Raw exception messages can contain private data.
  final String? errorClass;
}

final class PluginHookDispatchReport {
  const PluginHookDispatchReport({
    required this.event,
    required this.results,
    required this.aborted,
  });

  final PluginHookEvent event;
  final List<PluginHookExecutionResult> results;
  final bool aborted;

  int get succeededCount => results
      .where((item) => item.status == PluginHookExecutionStatus.succeeded)
      .length;

  int get failedCount => results
      .where((item) => item.status == PluginHookExecutionStatus.failed)
      .length;

  int get timedOutCount => results
      .where((item) => item.status == PluginHookExecutionStatus.timedOut)
      .length;
}

/// Deterministic, disabled-by-default registry for internal Hook adapters.
///
/// This registry deliberately does not parse or execute Plugin shell commands.
/// A future manifest/Runtime adapter must verify the Plugin source, request
/// explicit approval, and provide a permission-aware callback before enabling
/// a registration.
final class PluginHookRegistry {
  static const int maxRegistrations = 128;
  static const int maxContextBytes = 64 * 1024;
  static const int maxTimeoutMs = 120 * 1000;

  static final Object _dispatchZoneKey = Object();

  final Map<String, PluginHookRegistration> _registrations =
      <String, PluginHookRegistration>{};
  final Set<String> _enabled = <String>{};

  int get length => _registrations.length;

  bool isEnabled(String pluginId, String hookId) =>
      _enabled.contains('$pluginId:$hookId');

  void register(PluginHookRegistration registration) {
    final pluginId = registration.pluginId.trim();
    final hookId = registration.hookId.trim();
    if (pluginId.isEmpty ||
        pluginId.length > 160 ||
        hookId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$').hasMatch(hookId)) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(
      registration.sourceDigest,
    )) {
      throw const PluginHookRegistryException('hook_source_digest_invalid');
    }
    if (registration.priority < -1000 || registration.priority > 1000) {
      throw const PluginHookRegistryException('hook_priority_invalid');
    }
    if (registration.timeout <= Duration.zero ||
        registration.timeout.inMilliseconds > maxTimeoutMs) {
      throw const PluginHookRegistryException('hook_timeout_invalid');
    }
    if (_registrations.length >= maxRegistrations &&
        !_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_registry_full');
    }
    if (_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_duplicate_registration');
    }

    // Registering or importing a Hook never enables it.
    _registrations[registration.key] = registration;
  }

  /// Enables a registration only after an explicit approval and exact digest
  /// comparison. A changed Plugin source invalidates the old approval.
  void enable({
    required String pluginId,
    required String hookId,
    required String approvedSourceDigest,
    required bool userApproved,
  }) {
    final key = '$pluginId:$hookId';
    final registration = _registrations[key];
    if (registration == null) {
      throw const PluginHookRegistryException('hook_not_registered');
    }
    if (!userApproved) {
      throw const PluginHookRegistryException('hook_approval_required');
    }
    if (approvedSourceDigest != registration.sourceDigest) {
      throw const PluginHookRegistryException('hook_source_digest_changed');
    }
    _enabled.add(key);
  }

  void disable({required String pluginId, required String hookId}) {
    _enabled.remove('$pluginId:$hookId');
  }

  void unregister({required String pluginId, required String hookId}) {
    final key = '$pluginId:$hookId';
    _enabled.remove(key);
    _registrations.remove(key);
  }

  Future<PluginHookDispatchReport> dispatch(
    PluginHookContext context,
  ) async {
    if (Zone.current[_dispatchZoneKey] == this) {
      throw const PluginHookRegistryException('hook_recursive_dispatch_blocked');
    }

    final candidates = _registrations.values
        .where(
          (registration) =>
              registration.event == context.event &&
              _enabled.contains(registration.key),
        )
        .toList(growable: false)
      ..sort((left, right) {
        final priority = left.priority.compareTo(right.priority);
        if (priority != 0) return priority;
        final plugin = left.pluginId.compareTo(right.pluginId);
        if (plugin != 0) return plugin;
        return left.hookId.compareTo(right.hookId);
      });

    final results = <PluginHookExecutionResult>[];
    var aborted = false;
    await runZoned(
      () async {
        for (final registration in candidates) {
          final stopwatch = Stopwatch()..start();
          try {
            await Future<void>.sync(
              () => registration.callback(context),
            ).timeout(registration.timeout);
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.succeeded,
                duration: stopwatch.elapsed,
              ),
            );
          } on TimeoutException {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.timedOut,
                duration: stopwatch.elapsed,
                errorClass: 'TimeoutException',
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } on Object catch (error) {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.failed,
                duration: stopwatch.elapsed,
                errorClass: error.runtimeType.toString(),
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } finally {
            stopwatch.stop();
          }
        }
      },
      zoneValues: <Object, Object>{_dispatchZoneKey: this},
    );

    return PluginHookDispatchReport(
      event: context.event,
      results: List<PluginHookExecutionResult>.unmodifiable(results),
      aborted: aborted,
    );
  }
}

Map<String, Object?> _freezeHookMap(Map<String, Object?> value) {
  late final String encoded;
  try {
    encoded = jsonEncode(value);
  } on Object {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  if (utf8.encode(encoded).length > PluginHookRegistry.maxContextBytes) {
    throw const PluginHookRegistryException('hook_context_too_large');
  }
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  return Map<String, Object?>.unmodifiable({
    for (final entry in decoded.entries)
      if (entry.key is String)
        entry.key as String: _freezeHookValue(entry.value),
  });
}

Object? _freezeHookValue(Object? value) {
  if (value == null || value is String || value is bool) return value;
  if (value is num) {
    if (!value.isFinite) {
      throw const PluginHookRegistryException('hook_context_invalid_number');
    }
    return value;
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeHookValue));
  }
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        if (entry.key is String)
          entry.key as String: _freezeHookValue(entry.value),
    });
  }
  throw const PluginHookRegistryException('hook_context_invalid');
}
).hasMatch(sourceDigest)) {
      throw const PluginHookRegistryException('hook_source_digest_invalid');
    }
    if (matcherGroupCount < 0 || matcherGroupCount > 128 ||
        handlerCount < 1 || handlerCount > 256) {
      throw const PluginHookRegistryException('hook_manifest_binding_limits');
    }
  }

  /// Safe diagnostic metadata only. No command, prompt, matcher or URL.
  Map<String, Object?> toJson() => <String, Object?>{
    'pluginId': pluginId,
    'hookId': hookId,
    'manifestEventName': manifestEventName,
    'sourceDigest': sourceDigest,
    'event': event.name,
    'matcherGroupCount': matcherGroupCount,
    'handlerCount': handlerCount,
    'enabledByDefault': false,
    'requiresUserApproval': true,
  };
}

final class PluginHookExecutionResult {
  const PluginHookExecutionResult({
    required this.pluginId,
    required this.hookId,
    required this.event,
    required this.status,
    required this.duration,
    this.errorClass,
  });

  final String pluginId;
  final String hookId;
  final PluginHookEvent event;
  final PluginHookExecutionStatus status;
  final Duration duration;

  /// Exception class only. Raw exception messages can contain private data.
  final String? errorClass;
}

final class PluginHookDispatchReport {
  const PluginHookDispatchReport({
    required this.event,
    required this.results,
    required this.aborted,
  });

  final PluginHookEvent event;
  final List<PluginHookExecutionResult> results;
  final bool aborted;

  int get succeededCount => results
      .where((item) => item.status == PluginHookExecutionStatus.succeeded)
      .length;

  int get failedCount => results
      .where((item) => item.status == PluginHookExecutionStatus.failed)
      .length;

  int get timedOutCount => results
      .where((item) => item.status == PluginHookExecutionStatus.timedOut)
      .length;
}

/// Deterministic, disabled-by-default registry for internal Hook adapters.
///
/// This registry deliberately does not parse or execute Plugin shell commands.
/// A future manifest/Runtime adapter must verify the Plugin source, request
/// explicit approval, and provide a permission-aware callback before enabling
/// a registration.
final class PluginHookRegistry {
  static const int maxRegistrations = 128;
  static const int maxContextBytes = 64 * 1024;
  static const int maxTimeoutMs = 120 * 1000;

  static final Object _dispatchZoneKey = Object();

  final Map<String, PluginHookRegistration> _registrations =
      <String, PluginHookRegistration>{};
  final Set<String> _enabled = <String>{};

  int get length => _registrations.length;

  bool isEnabled(String pluginId, String hookId) =>
      _enabled.contains('$pluginId:$hookId');

  void register(PluginHookRegistration registration) {
    final pluginId = registration.pluginId.trim();
    final hookId = registration.hookId.trim();
    if (pluginId.isEmpty ||
        pluginId.length > 160 ||
        hookId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}$').hasMatch(hookId)) {
      throw const PluginHookRegistryException('hook_identity_invalid');
    }
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(
      registration.sourceDigest,
    )) {
      throw const PluginHookRegistryException('hook_source_digest_invalid');
    }
    if (registration.priority < -1000 || registration.priority > 1000) {
      throw const PluginHookRegistryException('hook_priority_invalid');
    }
    if (registration.timeout <= Duration.zero ||
        registration.timeout.inMilliseconds > maxTimeoutMs) {
      throw const PluginHookRegistryException('hook_timeout_invalid');
    }
    if (_registrations.length >= maxRegistrations &&
        !_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_registry_full');
    }
    if (_registrations.containsKey(registration.key)) {
      throw const PluginHookRegistryException('hook_duplicate_registration');
    }

    // Registering or importing a Hook never enables it.
    _registrations[registration.key] = registration;
  }

  /// Enables a registration only after an explicit approval and exact digest
  /// comparison. A changed Plugin source invalidates the old approval.
  void enable({
    required String pluginId,
    required String hookId,
    required String approvedSourceDigest,
    required bool userApproved,
  }) {
    final key = '$pluginId:$hookId';
    final registration = _registrations[key];
    if (registration == null) {
      throw const PluginHookRegistryException('hook_not_registered');
    }
    if (!userApproved) {
      throw const PluginHookRegistryException('hook_approval_required');
    }
    if (approvedSourceDigest != registration.sourceDigest) {
      throw const PluginHookRegistryException('hook_source_digest_changed');
    }
    _enabled.add(key);
  }

  void disable({required String pluginId, required String hookId}) {
    _enabled.remove('$pluginId:$hookId');
  }

  void unregister({required String pluginId, required String hookId}) {
    final key = '$pluginId:$hookId';
    _enabled.remove(key);
    _registrations.remove(key);
  }

  Future<PluginHookDispatchReport> dispatch(
    PluginHookContext context,
  ) async {
    if (Zone.current[_dispatchZoneKey] == this) {
      throw const PluginHookRegistryException('hook_recursive_dispatch_blocked');
    }

    final candidates = _registrations.values
        .where(
          (registration) =>
              registration.event == context.event &&
              _enabled.contains(registration.key),
        )
        .toList(growable: false)
      ..sort((left, right) {
        final priority = left.priority.compareTo(right.priority);
        if (priority != 0) return priority;
        final plugin = left.pluginId.compareTo(right.pluginId);
        if (plugin != 0) return plugin;
        return left.hookId.compareTo(right.hookId);
      });

    final results = <PluginHookExecutionResult>[];
    var aborted = false;
    await runZoned(
      () async {
        for (final registration in candidates) {
          final stopwatch = Stopwatch()..start();
          try {
            await Future<void>.sync(
              () => registration.callback(context),
            ).timeout(registration.timeout);
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.succeeded,
                duration: stopwatch.elapsed,
              ),
            );
          } on TimeoutException {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.timedOut,
                duration: stopwatch.elapsed,
                errorClass: 'TimeoutException',
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } on Object catch (error) {
            results.add(
              PluginHookExecutionResult(
                pluginId: registration.pluginId,
                hookId: registration.hookId,
                event: registration.event,
                status: PluginHookExecutionStatus.failed,
                duration: stopwatch.elapsed,
                errorClass: error.runtimeType.toString(),
              ),
            );
            if (registration.failurePolicy ==
                PluginHookFailurePolicy.stopEvent) {
              aborted = true;
              break;
            }
          } finally {
            stopwatch.stop();
          }
        }
      },
      zoneValues: <Object, Object>{_dispatchZoneKey: this},
    );

    return PluginHookDispatchReport(
      event: context.event,
      results: List<PluginHookExecutionResult>.unmodifiable(results),
      aborted: aborted,
    );
  }
}

Map<String, Object?> _freezeHookMap(Map<String, Object?> value) {
  late final String encoded;
  try {
    encoded = jsonEncode(value);
  } on Object {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  if (utf8.encode(encoded).length > PluginHookRegistry.maxContextBytes) {
    throw const PluginHookRegistryException('hook_context_too_large');
  }
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) {
    throw const PluginHookRegistryException('hook_context_invalid');
  }
  return Map<String, Object?>.unmodifiable({
    for (final entry in decoded.entries)
      if (entry.key is String)
        entry.key as String: _freezeHookValue(entry.value),
  });
}

Object? _freezeHookValue(Object? value) {
  if (value == null || value is String || value is bool) return value;
  if (value is num) {
    if (!value.isFinite) {
      throw const PluginHookRegistryException('hook_context_invalid_number');
    }
    return value;
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeHookValue));
  }
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        if (entry.key is String)
          entry.key as String: _freezeHookValue(entry.value),
    });
  }
  throw const PluginHookRegistryException('hook_context_invalid');
}
