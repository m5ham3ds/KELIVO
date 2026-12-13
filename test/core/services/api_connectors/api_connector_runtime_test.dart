import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_credential_store.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_runtime.dart' show ApiConnectorCancellation;
import 'package:Kelivo/core/services/api_connectors/api_connector_manifest.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_runtime.dart';

import '../../../support/api_connector_fixture.dart';

ApiConnectorManifest _manifest({String? source}) =>
    ApiConnectorManifest.parse(source ?? apiConnectorManifestFixture);

Map<String, Object?> _profile = const {
  'id': 'u-1',
  'active': true,
};

void main() {
  group('ApiConnectorRuntime', () {
    late MemoryApiConnectorCredentialStore credentials;

    setUp(() async {
      credentials = MemoryApiConnectorCredentialStore();
      await credentials.write(
        workspaceId: 'workspace-a',
        connectorId: 'example-api',
        credential: 'top-secret-test-token',
      );
    });

    test('approves each request and injects credentials without leaking them', () async {
      final requests = <http.Request>[];
      Map<String, Object?>? approval;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (request) async {
          approval = request.toSafeJson();
        },
        clientFactory: () => MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode(_profile),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final result = await runtime.execute(
        manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        workspaceId: 'workspace-a',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      );

      expect(result['ok'], isTrue);
      expect(result['data'], _profile);
      expect(result['credentialReturned'], isFalse);
      expect(approval?['requiresManualApproval'], isTrue);
      expect(approval.toString(), isNot(contains('u-1')));
      expect(approval.toString(), isNot(contains('top-secret-test-token')));
      expect(requests, hasLength(1));
      expect(requests.single.url.queryParameters, {'user_id': 'u-1'});
      final auth = requests.single.headers.entries.firstWhere(
        (entry) => entry.key.toLowerCase() == 'authorization',
      );
      expect(auth.value, 'Bearer top-secret-test-token');
      expect(result.toString(), isNot(contains('top-secret-test-token')));
    });

    test('rejects disabled or changed connector manifests before approval', () async {
      var approvals = 0;
      var clients = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async => approvals++,
        clientFactory: () {
          clients++;
          return MockClient((_) async => http.Response('{}', 200));
        },
      );

      Future<void> assertBlocked({
        required bool enabled,
        required String currentDigest,
      }) async {
        await expectLater(
          runtime.execute(
            manifest: _manifest(),
            connectorEnabled: enabled,
            currentManifestDigest: currentDigest,
            expectedManifestDigest:
                '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
            workspaceId: 'workspace-a',
            operationId: 'get_profile',
            input: const {'user_id': 'u-1'},
          ),
          throwsA(isA<ApiConnectorRuntimeException>()),
        );
      }

      await assertBlocked(
        enabled: false,
        currentDigest:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      );
      await assertBlocked(
        enabled: true,
        currentDigest:
            'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
      );
      expect(approvals, 0);
      expect(clients, 0);
    });

    test('validates input schema before asking for approval or opening HTTP', () async {
      var approvals = 0;
      var clients = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async => approvals++,
        clientFactory: () {
          clients++;
          return MockClient((_) async => http.Response('{}', 200));
        },
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'unexpected': 'value'},
        ),
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_input_schema_invalid',
          ),
        ),
      );
      expect(approvals, 0);
      expect(clients, 0);
    });

    test('fails closed when a required credential is missing', () async {
      var approvals = 0;
      var clients = 0;
      final emptyCredentials = MemoryApiConnectorCredentialStore();
      final runtime = ApiConnectorRuntime(
        credentials: emptyCredentials,
        authorize: (_) async => approvals++,
        clientFactory: () {
          clients++;
          return MockClient((_) async => http.Response('{}', 200));
        },
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'user_id': 'u-1'},
        ),
        throwsA(isA<ApiConnectorRuntimeException>()),
      );
      expect(approvals, 0);
      expect(clients, 0);
    });

    test('sends POST JSON only after a separate manual approval', () async {
      var approved = false;
      http.Request? sent;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (request) async {
          expect(request.method, 'POST');
          approved = true;
        },
        clientFactory: () => MockClient((request) async {
          expect(approved, isTrue);
          sent = request;
          return http.Response(
            jsonEncode({'id': 'record-1'}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final result = await runtime.execute(
        manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        workspaceId: 'workspace-a',
        operationId: 'create_record',
        input: const {'name': 'Kelivo', 'enabled': true},
      );

      expect(approved, isTrue);
      expect(sent?.method, 'POST');
      expect(jsonDecode(sent!.body), {'name': 'Kelivo', 'enabled': true});
      expect(result['data'], {'id': 'record-1'});
    });

    test('a denied manual approval prevents creating an HTTP client', () async {
      var clients = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {
          throw const ApiConnectorRuntimeException('api_connector_approval_denied');
        },
        clientFactory: () {
          clients++;
          return MockClient((_) async => http.Response('{}', 200));
        },
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
          connectorEnabled: true,
          currentManifestDigest:
              '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          expectedManifestDigest:
              '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'user_id': 'u-1'},
        ),
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_approval_denied',
          ),
        ),
      );
      expect(clients, 0);
    });

    test('bounds streamed response bytes before schema decoding', () async {
      final oversized = jsonEncode({
        'id': List.filled(1200, 'x').join(),
        'active': true,
      });
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        clientFactory: () => MockClient((_) async => http.Response(
          oversized,
          200,
          headers: {'content-type': 'application/json'},
        )),
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
          connectorEnabled: true,
          currentManifestDigest:
              '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          expectedManifestDigest:
              '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'user_id': 'u-1'},
        ),
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_response_size_exceeded',
          ),
        ),
      );
    });

    test('blocks redirects rather than following a server-supplied Location', () async {
      var calls = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        clientFactory: () => MockClient((request) async {
          calls++;
          expect(request.followRedirects, isFalse);
          expect(request.maxRedirects, 0);
          return http.Response(
            '',
            302,
            headers: {
              'location': 'https://127.0.0.1/internal',
              'content-type': 'application/json',
            },
          );
        }),
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'user_id': 'u-1'},
        ),
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_redirect_blocked',
          ),
        ),
      );
      expect(calls, 1);
    });

    test('retries only GET operations for transient HTTP responses', () async {
      final postStart = apiConnectorManifestFixture.indexOf(
        '  - id: create_record',
      );
      final readOnlySource = apiConnectorManifestFixture
          .substring(0, postStart)
          .replaceFirst('maxRetries: 0', 'maxRetries: 1');
      var calls = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        retryDelay: Duration.zero,
        clientFactory: () => MockClient((request) async {
          calls++;
          if (calls == 1) {
            return http.Response(
              '{}',
              503,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(_profile),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final result = await runtime.execute(
        manifest: _manifest(source: readOnlySource),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        workspaceId: 'workspace-a',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      );
      expect(calls, 2);
      expect(result['data'], _profile);
    });

    test('does not retry side-effecting POST requests', () async {
      var calls = 0;
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        retryDelay: Duration.zero,
        clientFactory: () => MockClient((_) async {
          calls++;
          return http.Response(
            '{}',
            503,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'create_record',
          input: const {'name': 'Kelivo', 'enabled': true},
        ),
        throwsA(isA<ApiConnectorRuntimeException>()),
      );
      expect(calls, 1);
    });

    test('rejects a successful HTTP response that violates output schema', () async {
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        clientFactory: () => MockClient((_) async => http.Response(
          jsonEncode({'id': 'u-1', 'active': 'yes'}),
          200,
          headers: {'content-type': 'application/json'},
        )),
      );

      await expectLater(
        runtime.execute(
          manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
          workspaceId: 'workspace-a',
          operationId: 'get_profile',
          input: const {'user_id': 'u-1'},
        ),
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_output_schema_invalid',
          ),
        ),
      );
    });

    test('cancellation stops a pending HTTP operation', () async {
      final requestStarted = Completer<void>();
      final releaseResponse = Completer<http.Response>();
      final cancel = Completer<void>();
      var cancelled = false;
      final cancellation = ApiConnectorCancellation(
        isCancelled: () => cancelled,
        cancelled: cancel.future,
      );
      final runtime = ApiConnectorRuntime(
        credentials: credentials,
        authorize: (_) async {},
        clientFactory: () => MockClient((_) {
          requestStarted.complete();
          return releaseResponse.future;
        }),
      );

      final pending = runtime.execute(
        manifest: _manifest(),
        connectorEnabled: true,
        currentManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        expectedManifestDigest: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        workspaceId: 'workspace-a',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
        cancellation: cancellation,
      );
      await requestStarted.future;
      cancelled = true;
      cancel.complete();

      await expectLater(
        pending,
        throwsA(
          isA<ApiConnectorRuntimeException>().having(
            (error) => error.code,
            'code',
            'api_connector_cancelled',
          ),
        ),
      );
      releaseResponse.complete(http.Response(
        jsonEncode(_profile),
        200,
        headers: {'content-type': 'application/json'},
      ));
    });
  });
}
