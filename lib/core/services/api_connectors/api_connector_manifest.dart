import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

const String kApiConnectorManifestFile = 'kelivo.api-connector.yaml';

final class ApiConnectorManifestException implements Exception {
  const ApiConnectorManifestException(this.code);

  final String code;

  @override
  String toString() => code;
}

enum ApiConnectorAuthType { none, bearer, apiKey }

enum ApiConnectorHttpMethod { get, post, put, patch, delete }

extension ApiConnectorHttpMethodValue on ApiConnectorHttpMethod {
  String get wireValue => switch (this) {
    ApiConnectorHttpMethod.get => 'GET',
    ApiConnectorHttpMethod.post => 'POST',
    ApiConnectorHttpMethod.put => 'PUT',
    ApiConnectorHttpMethod.patch => 'PATCH',
    ApiConnectorHttpMethod.delete => 'DELETE',
  };

  bool get usesQueryParameters =>
      this == ApiConnectorHttpMethod.get ||
      this == ApiConnectorHttpMethod.delete;
}

final class ApiConnectorManifest {
  const ApiConnectorManifest({
    required this.schemaVersion,
    required this.id,
    required this.name,
    required this.version,
    required this.description,
    required this.baseUri,
    required this.authType,
    required this.authHeader,
    required this.authPrefix,
    required this.timeoutSeconds,
    required this.maxRequestBytes,
    required this.maxResponseBytes,
    required this.maxRetries,
    required this.operations,
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String version;
  final String description;
  final Uri baseUri;
  final ApiConnectorAuthType authType;
  final String? authHeader;
  final String authPrefix;
  final int timeoutSeconds;
  final int maxRequestBytes;
  final int maxResponseBytes;
  final int maxRetries;
  final List<ApiConnectorOperation> operations;

  ApiConnectorOperation? operation(String id) {
    for (final operation in operations) {
      if (operation.id == id) return operation;
    }
    return null;
  }

  factory ApiConnectorManifest.parse(String source) {
    if (source.isEmpty || utf8.encode(source).length > 64 * 1024) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_size_invalid',
      );
    }

    final Object? decoded;
    try {
      decoded = _toPlain(loadYaml(source));
    } on ApiConnectorManifestException {
      rethrow;
    } on Object {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_yaml_invalid',
      );
    }

    final root = _map(decoded, 'root');
    _onlyKeys(root, const {
      'schemaVersion',
      'id',
      'name',
      'version',
      'description',
      'baseUrl',
      'auth',
      'limits',
      'operations',
    }, 'root');

    if (root['schemaVersion'] != 1) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_schema_unsupported',
      );
    }

    final id = _requiredString(root, 'id', 64);
    if (!_safeId.hasMatch(id)) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_id_invalid',
      );
    }

    final baseUri = _publicHttpsBaseUri(
      _requiredString(root, 'baseUrl', 2048),
    );
    final auth = _parseAuth(root['auth']);
    final limits = _map(
      root['limits'] ?? const <String, Object?>{},
      'limits',
    );
    _onlyKeys(limits, const {
      'timeoutSeconds',
      'maxRequestBytes',
      'maxResponseBytes',
      'maxRetries',
    }, 'limits');

    final timeoutSeconds = _boundedInt(
      limits['timeoutSeconds'],
      fallback: 20,
      min: 1,
      max: 45,
      field: 'limits.timeoutSeconds',
    );
    final maxRequestBytes = _boundedInt(
      limits['maxRequestBytes'],
      fallback: 64 * 1024,
      min: 1,
      max: 256 * 1024,
      field: 'limits.maxRequestBytes',
    );
    final maxResponseBytes = _boundedInt(
      limits['maxResponseBytes'],
      fallback: 1024 * 1024,
      min: 1,
      max: 2 * 1024 * 1024,
      field: 'limits.maxResponseBytes',
    );
    final maxRetries = _boundedInt(
      limits['maxRetries'],
      fallback: 0,
      min: 0,
      max: 2,
      field: 'limits.maxRetries',
    );

    final rawOperations = root['operations'];
    if (rawOperations is! List ||
        rawOperations.isEmpty ||
        rawOperations.length > 32) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_operations_invalid',
      );
    }

    final operations = <ApiConnectorOperation>[];
    final operationIds = <String>{};
    for (final raw in rawOperations) {
      final operation = ApiConnectorOperation.parse(raw);
      if (!operationIds.add(operation.id)) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_operation_duplicate',
        );
      }
      operations.add(operation);
    }

    if (maxRetries > 0 &&
        operations.any((operation) =>
            operation.method != ApiConnectorHttpMethod.get)) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_retry_requires_get_only',
      );
    }

    return ApiConnectorManifest(
      schemaVersion: 1,
      id: id,
      name: _requiredString(root, 'name', 120),
      version: _requiredString(root, 'version', 64),
      description: _requiredString(root, 'description', 1000),
      baseUri: baseUri,
      authType: auth.type,
      authHeader: auth.header,
      authPrefix: auth.prefix,
      timeoutSeconds: timeoutSeconds,
      maxRequestBytes: maxRequestBytes,
      maxResponseBytes: maxResponseBytes,
      maxRetries: maxRetries,
      operations: List.unmodifiable(operations),
    );
  }

  Map<String, Object?> toSummaryJson() => {
    'id': id,
    'name': name,
    'version': version,
    'description': description,
    'baseHost': baseUri.host,
    'authType': authType.name,
    'credentialRequired': authType != ApiConnectorAuthType.none,
    'timeoutSeconds': timeoutSeconds,
    'maxRequestBytes': maxRequestBytes,
    'maxResponseBytes': maxResponseBytes,
    'maxRetries': maxRetries,
    'operations': [
      for (final operation in operations)
        {
          'id': operation.id,
          'name': operation.name,
          'description': operation.description,
          'method': operation.method.wireValue,
          'path': operation.path,
          'requiresManualApproval': operation.requiresManualApproval,
        },
    ],
  };
}

final class ApiConnectorOperation {
  const ApiConnectorOperation({
    required this.id,
    required this.name,
    required this.description,
    required this.method,
    required this.path,
    required this.inputSchema,
    required this.outputSchema,
  });

  final String id;
  final String name;
  final String description;
  final ApiConnectorHttpMethod method;
  final String path;
  final ApiConnectorJsonSchema inputSchema;
  final ApiConnectorJsonSchema outputSchema;

  bool get requiresManualApproval => true;

  factory ApiConnectorOperation.parse(Object? raw) {
    final map = _map(raw, 'operation');
    _onlyKeys(map, const {
      'id',
      'name',
      'description',
      'method',
      'path',
      'input',
      'output',
    }, 'operation');

    final id = _requiredString(map, 'id', 64);
    if (!_safeId.hasMatch(id)) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_operation_id_invalid',
      );
    }
    final methodRaw = _requiredString(map, 'method', 8).toUpperCase();
    final method = switch (methodRaw) {
      'GET' => ApiConnectorHttpMethod.get,
      'POST' => ApiConnectorHttpMethod.post,
      'PUT' => ApiConnectorHttpMethod.put,
      'PATCH' => ApiConnectorHttpMethod.patch,
      'DELETE' => ApiConnectorHttpMethod.delete,
      _ => throw const ApiConnectorManifestException(
          'api_connector_manifest_method_unsupported',
        ),
    };
    final path = _safeOperationPath(
      _requiredString(map, 'path', 512),
    );
    final inputSchema = ApiConnectorJsonSchema.parse(map['input']);
    final outputSchema = ApiConnectorJsonSchema.parse(map['output']);

    if (inputSchema.type != 'object') {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_input_object_required',
      );
    }
    if (method.usesQueryParameters &&
        inputSchema.properties.values.any((schema) =>
            !const {'string', 'integer', 'number', 'boolean'}
                .contains(schema.type))) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_query_schema_unsupported',
      );
    }

    return ApiConnectorOperation(
      id: id,
      name: _requiredString(map, 'name', 120),
      description: _requiredString(map, 'description', 1000),
      method: method,
      path: path,
      inputSchema: inputSchema,
      outputSchema: outputSchema,
    );
  }
}

/// A deliberately small JSON Schema subset. Unsupported keywords are rejected
/// rather than silently ignored, so the manifest cannot claim validation that
/// the runtime does not perform.
final class ApiConnectorJsonSchema {
  const ApiConnectorJsonSchema({
    required this.type,
    this.properties = const <String, ApiConnectorJsonSchema>{},
    this.requiredProperties = const <String>{},
    this.items,
    this.minLength,
    this.maxLength,
    this.minItems,
    this.maxItems,
    this.minimum,
    this.maximum,
  });

  final String type;
  final Map<String, ApiConnectorJsonSchema> properties;
  final Set<String> requiredProperties;
  final ApiConnectorJsonSchema? items;
  final int? minLength;
  final int? maxLength;
  final int? minItems;
  final int? maxItems;
  final num? minimum;
  final num? maximum;

  factory ApiConnectorJsonSchema.parse(Object? raw, {int depth = 0}) {
    if (depth > 8) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_schema_depth_exceeded',
      );
    }
    final map = _map(raw, 'json_schema');
    _onlyKeys(map, const {
      'type',
      'properties',
      'required',
      'additionalProperties',
      'items',
      'minLength',
      'maxLength',
      'minItems',
      'maxItems',
      'minimum',
      'maximum',
    }, 'json_schema');

    final type = _requiredString(map, 'type', 16);
    if (!const {
      'object',
      'array',
      'string',
      'integer',
      'number',
      'boolean',
    }.contains(type)) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_schema_type_unsupported',
      );
    }

    if (type == 'object') {
      if (map.keys.any((key) =>
          !const {'type', 'properties', 'required', 'additionalProperties'}
              .contains(key))) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_keyword_unsupported',
        );
      }
      final rawProperties = _map(
        map['properties'] ?? const <String, Object?>{},
        'json_schema.properties',
      );
      if (rawProperties.length > 64) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_property_limit',
        );
      }
      final properties = <String, ApiConnectorJsonSchema>{};
      for (final entry in rawProperties.entries) {
        if (!_safePropertyName.hasMatch(entry.key)) {
          throw const ApiConnectorManifestException(
            'api_connector_manifest_schema_property_name_invalid',
          );
        }
        properties[entry.key] = ApiConnectorJsonSchema.parse(
          entry.value,
          depth: depth + 1,
        );
      }
      final rawRequired = map['required'] ?? const <Object?>[];
      if (rawRequired is! List ||
          rawRequired.length > 64 ||
          rawRequired.any((value) => value is! String)) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_required_invalid',
        );
      }
      final requiredKeys = rawRequired.cast<String>().toSet();
      if (requiredKeys.length != rawRequired.length ||
          requiredKeys.any((name) => !properties.containsKey(name))) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_required_invalid',
        );
      }
      final additional = map['additionalProperties'] ?? false;
      if (additional != false) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_additional_properties_unsupported',
        );
      }
      return ApiConnectorJsonSchema(
        type: type,
        properties: Map.unmodifiable(properties),
        requiredProperties: Set.unmodifiable(requiredKeys),
      );
    }

    if (type == 'array') {
      if (map.keys.any((key) =>
          !const {'type', 'items', 'minItems', 'maxItems'}.contains(key))) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_keyword_unsupported',
        );
      }
      final items = ApiConnectorJsonSchema.parse(
        map['items'],
        depth: depth + 1,
      );
      final minItems = _optionalBoundInt(
        map['minItems'],
        min: 0,
        max: 4096,
        field: 'minItems',
      );
      final maxItems = _optionalBoundInt(
        map['maxItems'],
        min: 0,
        max: 4096,
        field: 'maxItems',
      );
      if (minItems != null && maxItems != null && minItems > maxItems) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_bounds_invalid',
        );
      }
      return ApiConnectorJsonSchema(
        type: type,
        items: items,
        minItems: minItems,
        maxItems: maxItems,
      );
    }

    if (type == 'string') {
      if (map.keys.any((key) =>
          !const {'type', 'minLength', 'maxLength'}.contains(key))) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_keyword_unsupported',
        );
      }
      final minLength = _optionalBoundInt(
        map['minLength'],
        min: 0,
        max: 65536,
        field: 'minLength',
      );
      final maxLength = _optionalBoundInt(
        map['maxLength'],
        min: 0,
        max: 65536,
        field: 'maxLength',
      );
      if (minLength != null && maxLength != null && minLength > maxLength) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_schema_bounds_invalid',
        );
      }
      return ApiConnectorJsonSchema(
        type: type,
        minLength: minLength,
        maxLength: maxLength,
      );
    }

    if (map.keys.any((key) =>
        !const {'type', 'minimum', 'maximum'}.contains(key))) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_schema_keyword_unsupported',
      );
    }
    final minimum = _optionalFiniteNumber(map['minimum'], 'minimum');
    final maximum = _optionalFiniteNumber(map['maximum'], 'maximum');
    if (minimum != null && maximum != null && minimum > maximum) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_schema_bounds_invalid',
      );
    }
    return ApiConnectorJsonSchema(
      type: type,
      minimum: minimum,
      maximum: maximum,
    );
  }

  bool accepts(Object? value) {
    switch (type) {
      case 'object':
        if (value is! Map || value.keys.any((key) => key is! String)) {
          return false;
        }
        final map = value.cast<String, Object?>();
        if (requiredProperties.any((key) => !map.containsKey(key)) ||
            map.keys.any((key) => !properties.containsKey(key))) {
          return false;
        }
        for (final entry in map.entries) {
          final schema = properties[entry.key];
          if (schema == null || !schema.accepts(entry.value)) return false;
        }
        return true;
      case 'array':
        if (value is! List ||
            (minItems != null && value.length < minItems!) ||
            (maxItems != null && value.length > maxItems!)) {
          return false;
        }
        final itemSchema = items;
        return itemSchema != null && value.every(itemSchema.accepts);
      case 'string':
        if (value is! String) return false;
        final length = value.runes.length;
        return (minLength == null || length >= minLength!) &&
            (maxLength == null || length <= maxLength!);
      case 'integer':
        if (value is! int) return false;
        return _numberInBounds(value);
      case 'number':
        if (value is! num || !value.toDouble().isFinite) return false;
        return _numberInBounds(value);
      case 'boolean':
        return value is bool;
      default:
        return false;
    }
  }

  bool _numberInBounds(num value) =>
      (minimum == null || value >= minimum!) &&
      (maximum == null || value <= maximum!);
}

final class _ApiConnectorAuth {
  const _ApiConnectorAuth(this.type, this.header, this.prefix);

  final ApiConnectorAuthType type;
  final String? header;
  final String prefix;
}

_ApiConnectorAuth _parseAuth(Object? raw) {
  final map = _map(
    raw ?? const <String, Object?>{'type': 'none'},
    'auth',
  );
  _onlyKeys(map, const {'type', 'header', 'prefix'}, 'auth');
  final type = switch (_requiredString(map, 'type', 16).toLowerCase()) {
    'none' => ApiConnectorAuthType.none,
    'bearer' => ApiConnectorAuthType.bearer,
    'api_key' => ApiConnectorAuthType.apiKey,
    _ => throw const ApiConnectorManifestException(
        'api_connector_manifest_auth_unsupported',
      ),
  };
  if (type == ApiConnectorAuthType.none) {
    if (map.containsKey('header') || map.containsKey('prefix')) {
      throw const ApiConnectorManifestException(
        'api_connector_manifest_auth_fields_invalid',
      );
    }
    return const _ApiConnectorAuth(type, null, '');
  }

  final header = (map['header'] ?? (type == ApiConnectorAuthType.bearer
      ? 'Authorization'
      : 'X-API-Key')).toString().trim();
  final normalized = header.toLowerCase();
  if (!const {
    'authorization',
    'x-api-key',
    'api-key',
    'x-goog-api-key',
  }.contains(normalized)) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_auth_header_invalid',
    );
  }
  final prefixRaw = map['prefix'] ?? (type == ApiConnectorAuthType.bearer
      ? 'Bearer'
      : '');
  if (prefixRaw is! String ||
      !const {'', 'Bearer', 'Token', 'ApiKey'}.contains(prefixRaw)) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_auth_prefix_invalid',
    );
  }
  if (type == ApiConnectorAuthType.bearer &&
      (normalized != 'authorization' || prefixRaw != 'Bearer')) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_bearer_auth_invalid',
    );
  }
  return _ApiConnectorAuth(type, header, prefixRaw);
}

String _safeOperationPath(String value) {
  if (!value.startsWith('/') ||
      value.length > 512 ||
      value.contains('?') ||
      value.contains('#') ||
      value.contains('%') ||
      value.contains(r'\') ||
      value.contains(RegExp(r'[\x00-\x20\x7f]')) ||
      !RegExp(r'^/[A-Za-z0-9._~/-]*$').hasMatch(value)) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_path_invalid',
    );
  }
  if (value != '/' &&
      value.substring(1).split('/').any(
        (part) => part.isEmpty || part == '.' || part == '..',
      )) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_path_invalid',
    );
  }
  return value;
}

Uri _publicHttpsBaseUri(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port != 443 ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_base_url_invalid',
    );
  }
  if (!_isPublicHostname(uri.host)) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_host_invalid',
    );
  }
  return uri.replace(path: '/');
}

bool _isPublicHostname(String host) {
  final value = host.toLowerCase();
  if (value.length > 253 ||
      value.endsWith('.') ||
      value == 'localhost' ||
      value.endsWith('.localhost') ||
      value.endsWith('.local') ||
      InternetAddress.tryParse(value) != null) {
    return false;
  }
  return RegExp(
    r'^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
  ).hasMatch(value);
}

Map<String, Object?> _map(Object? raw, String field) {
  if (raw is! Map || raw.keys.any((key) => key is! String)) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_object_invalid:$field',
    );
  }
  return {
    for (final entry in raw.entries) entry.key as String: entry.value,
  };
}

void _onlyKeys(Map<String, Object?> map, Set<String> allowed, String field) {
  if (map.keys.any((key) => !allowed.contains(key))) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_unknown_field:$field',
    );
  }
}

String _requiredString(Map<String, Object?> map, String key, int max) {
  final value = map[key];
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > max ||
      value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_string_invalid:$key',
    );
  }
  return value.trim();
}

int _boundedInt(
  Object? raw, {
  required int fallback,
  required int min,
  required int max,
  required String field,
}) {
  if (raw == null) return fallback;
  if (raw is! int || raw < min || raw > max) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_limit_invalid:$field',
    );
  }
  return raw;
}

int? _optionalBoundInt(
  Object? raw, {
  required int min,
  required int max,
  required String field,
}) {
  if (raw == null) return null;
  if (raw is! int || raw < min || raw > max) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_schema_limit_invalid:$field',
    );
  }
  return raw;
}

num? _optionalFiniteNumber(Object? raw, String field) {
  if (raw == null) return null;
  if (raw is! num || !raw.toDouble().isFinite) {
    throw ApiConnectorManifestException(
      'api_connector_manifest_schema_number_invalid:$field',
    );
  }
  return raw;
}

final _safeId = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');
final _safePropertyName = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]{0,63}$');

final class _YamlBudget {
  int nodes = 0;
}

Object? _toPlain(Object? value, [_YamlBudget? budget, int depth = 0]) {
  final state = budget ?? _YamlBudget();
  if (depth > 32 || ++state.nodes > 8192) {
    throw const ApiConnectorManifestException(
      'api_connector_manifest_complexity_limit',
    );
  }
  if (value is Map) {
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_string_keys_required',
        );
      }
      final key = entry.key as String;
      if (result.containsKey(key)) {
        throw const ApiConnectorManifestException(
          'api_connector_manifest_duplicate_key',
        );
      }
      result[key] = _toPlain(entry.value, state, depth + 1);
    }
    return result;
  }
  if (value is List) {
    return [for (final item in value) _toPlain(item, state, depth + 1)];
  }
  if (value is String || value is num || value is bool || value == null) {
    return value;
  }
  throw const ApiConnectorManifestException(
    'api_connector_manifest_value_unsupported',
  );
}
