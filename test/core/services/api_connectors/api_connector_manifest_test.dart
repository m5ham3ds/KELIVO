import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_manifest.dart';

import '../../../support/api_connector_fixture.dart';

void main() {
  group('ApiConnectorManifest', () {
    test('parses bounded operations, auth and strict input/output schemas', () {
      final manifest = ApiConnectorManifest.parse(apiConnectorManifestFixture);

      expect(manifest.id, 'example-api');
      expect(manifest.baseUri.host, 'api.example.test');
      expect(manifest.authType, ApiConnectorAuthType.bearer);
      expect(manifest.authHeader, 'Authorization');
      expect(manifest.timeoutSeconds, 5);
      expect(manifest.operations, hasLength(2));
      expect(
        manifest.operation('get_profile')!.method,
        ApiConnectorHttpMethod.get,
      );
      expect(
        manifest.operation('get_profile')!.requiresManualApproval,
        isTrue,
      );
      expect(
        manifest.operation('create_record')!.requiresManualApproval,
        isTrue,
      );
      expect(
        manifest.operation('get_profile')!.inputSchema.accepts({
          'user_id': 'u-1',
        }),
        isTrue,
      );
      expect(
        manifest.operation('get_profile')!.inputSchema.accepts({
          'user_id': '',
        }),
        isFalse,
      );
      expect(
        manifest.operation('create_record')!.inputSchema.accepts({
          'name': 'Kelivo',
          'enabled': true,
        }),
        isTrue,
      );
      expect(
        manifest.operation('create_record')!.inputSchema.accepts({
          'name': 'Kelivo',
          'enabled': true,
          'unexpected': 'field',
        }),
        isFalse,
      );
      final summary = manifest.toSummaryJson().toString();
      expect(summary, contains('example-api'));
      expect(summary, isNot(contains('apiKey')));
      expect(summary, isNot(contains('secret')));
    });

    test('rejects HTTP, IP literals, credentials, query and nonstandard ports', () {
      for (final baseUrl in [
        'http://api.example.test/',
        'https://127.0.0.1/',
        'https://localhost/',
        'https://user:pass@api.example.test/',
        'https://api.example.test:8443/',
        'https://api.example.test/?token=x',
        'https://api.example.test/v1/',
      ]) {
        final source = apiConnectorManifestFixture.replaceFirst(
          'https://api.example.test/',
          baseUrl,
        );
        expect(
          () => ApiConnectorManifest.parse(source),
          throwsA(isA<ApiConnectorManifestException>()),
          reason: baseUrl,
        );
      }
    });

    test('rejects unsupported auth headers, prefixes and unknown fields', () {
      for (final source in [
        apiConnectorManifestFixture.replaceFirst(
          'type: bearer',
          'type: bearer\n  header: Cookie',
        ),
        apiConnectorManifestFixture.replaceFirst(
          'type: bearer',
          'type: bearer\n  prefix: Basic',
        ),
        apiConnectorManifestFixture.replaceFirst(
          'description: A small declarative test connector.',
          'description: A small declarative test connector.\nscript: run.sh',
        ),
      ]) {
        expect(
          () => ApiConnectorManifest.parse(source),
          throwsA(isA<ApiConnectorManifestException>()),
        );
      }
    });

    test('rejects traversal, encoded paths and duplicate operation ids', () {
      for (final replacement in [
        'path: /v1/../admin',
        'path: /v1/%2e%2e/admin',
        'path: /v1/profile?token=x',
        'path: /v1//profile',
      ]) {
        expect(
          () => ApiConnectorManifest.parse(
            apiConnectorManifestFixture.replaceFirst(
              'path: /v1/profile',
              replacement,
            ),
          ),
          throwsA(isA<ApiConnectorManifestException>()),
        );
      }
      expect(
        () => ApiConnectorManifest.parse(
          apiConnectorManifestFixture.replaceFirst(
            'id: create_record',
            'id: get_profile',
          ),
        ),
        throwsA(isA<ApiConnectorManifestException>()),
      );
    });

    test('retries are limited to read-only GET operations', () {
      final postOperation = apiConnectorManifestFixture.indexOf(
        '  - id: create_record',
      );
      final readOnly = apiConnectorManifestFixture
          .substring(0, postOperation)
          .replaceFirst('maxRetries: 0', 'maxRetries: 2');
      final manifest = ApiConnectorManifest.parse(readOnly);
      expect(manifest.operations, hasLength(1));
      expect(manifest.maxRetries, 2);

      expect(
        () => ApiConnectorManifest.parse(
          apiConnectorManifestFixture.replaceFirst(
            'maxRetries: 0',
            'maxRetries: 1',
          ),
        ),
        throwsA(isA<ApiConnectorManifestException>()),
      );
    });

    test('rejects unimplemented JSON Schema keywords and oversized manifests', () {
      final source = apiConnectorManifestFixture.replaceFirst(
        '          minLength: 1',
        '          pattern: ".*"\n          minLength: 1',
      );
      expect(
        () => ApiConnectorManifest.parse(source),
        throwsA(isA<ApiConnectorManifestException>()),
      );
      expect(
        () => ApiConnectorManifest.parse(
          List.filled(70 * 1024, 'x').join(),
        ),
        throwsA(isA<ApiConnectorManifestException>()),
      );
    });
  });
}
