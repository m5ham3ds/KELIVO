import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_credential_store.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_registry_service.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_runtime.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';

import '../../../support/api_connector_fixture.dart';
import '../../../support/business_test_harness.dart';

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;
  late MemoryApiConnectorCredentialStore credentials;
  late Directory workspaceRoot;
  late String manifestSource;

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
    credentials = MemoryApiConnectorCredentialStore();
    workspaceRoot = await Directory.systemTemp.createTemp(
      'kelivo-api-connectors-',
    );
    manifestSource = apiConnectorManifestFixture;
  });

  tearDown(() async {
    if (await workspaceRoot.exists()) {
      await workspaceRoot.delete(recursive: true);
    }
  });

  ApiConnectorRuntime buildRuntime({
    Future<void> Function(ApiConnectorApprovalRequest request)? authorize,
    http.Client Function()? clientFactory,
  }) => ApiConnectorRuntime(
    credentials: credentials,
    authorize: authorize ?? (_) async {},
    clientFactory: clientFactory ??
        () => MockClient((_) async => http.Response(
          '{"id":"u-1","active":true}',
          200,
          headers: {'content-type': 'application/json'},
        )),
  );

  ApiConnectorRegistryService buildService({
    Future<void> Function(ApiConnectorApprovalRequest request)? authorize,
    http.Client Function()? clientFactory,
  }) => ApiConnectorRegistryService(
    registry: registry,
    credentials: credentials,
    runtime: buildRuntime(
      authorize: authorize,
      clientFactory: clientFactory,
    ),
  );

  Future<ExtensionRecord> install(
    ApiConnectorRegistryService service,
  ) => service.install(
    workspaceId: 'workspace-a',
    workspaceRoot: workspaceRoot,
    manifestSource: manifestSource,
  );

  File manifestFile() => File(
    '${workspaceRoot.path}/.kelivo/api-connectors/example-api/kelivo.api-connector.yaml',
  );

  test('installs inert connector using the digest of the stored file', () async {
    final service = buildService();
    final record = await install(service);

    expect(record.kind, ApiConnectorRegistryService.extensionKind);
    expect(record.status, ExtensionLifecycleStatus.installed);
    expect(record.digest, startsWith('sha256:'));
    expect(await manifestFile().readAsString(), manifestSource);
    expect(
      (await service.list(workspaceId: 'workspace-a')).map((item) => item.id),
      [record.id],
    );
    expect(record.metadata.containsKey('credential'), isFalse);
    expect(record.metadata['workspaceId'], 'workspace-a');
  });

  test('enable and disable use validated Extension Registry transitions', () async {
    final service = buildService();
    await install(service);

    final enabled = await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    expect(enabled.status, ExtensionLifecycleStatus.enabled);

    final disabled = await service.disable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    expect(disabled.status, ExtensionLifecycleStatus.disabled);
  });

  test('updates require disabled state and return to installed state', () async {
    final service = buildService();
    final first = await install(service);
    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );

    await expectLater(
      service.update(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        manifestSource: manifestSource,
      ),
      throwsA(
        isA<ApiConnectorRegistryException>().having(
          (error) => error.code,
          'code',
          'api_connector_disable_before_update',
        ),
      ),
    );

    await service.disable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    final changedSource = manifestSource.replaceFirst(
      'A small declarative test connector.',
      'Updated declarative connector.',
    );
    final updated = await service.update(
      workspaceId: 'workspace-a',
      workspaceRoot: workspaceRoot,
      manifestSource: changedSource,
    );

    expect(updated.status, ExtensionLifecycleStatus.installed);
    expect(updated.digest, isNot(first.digest));
    expect(await manifestFile().readAsString(), changedSource);
    await expectLater(
      service.execute(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        connectorId: 'example-api',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      ),
      throwsA(isA<ApiConnectorRegistryException>()),
    );
  });

  test('execution requires enabled status and configured scoped credential', () async {
    var approvals = 0;
    var requests = 0;
    final service = buildService(
      authorize: (_) async => approvals++,
      clientFactory: () => MockClient((_) async {
        requests++;
        return http.Response(
          '{"id":"u-1","active":true}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await install(service);

    await expectLater(
      service.execute(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        connectorId: 'example-api',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      ),
      throwsA(isA<ApiConnectorRegistryException>()),
    );
    expect(approvals, 0);
    expect(requests, 0);

    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
      credential: 'secret-token',
    );
    final result = await service.execute(
      workspaceId: 'workspace-a',
      workspaceRoot: workspaceRoot,
      connectorId: 'example-api',
      operationId: 'get_profile',
      input: const {'user_id': 'u-1'},
    );

    expect(result['ok'], isTrue);
    expect(approvals, 1);
    expect(requests, 1);
    expect(result.toString(), isNot(contains('secret-token')));
  });

  test('rejects a manifest changed before approval', () async {
    var approvals = 0;
    var requests = 0;
    final service = buildService(
      authorize: (_) async => approvals++,
      clientFactory: () => MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );
    await install(service);
    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    await manifestFile().writeAsString(manifestSource + '\n# tampered');

    await expectLater(
      service.execute(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        connectorId: 'example-api',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      ),
      throwsA(
        isA<ApiConnectorRegistryException>().having(
          (error) => error.code,
          'code',
          'api_connector_manifest_changed',
        ),
      ),
    );
    expect(approvals, 0);
    expect(requests, 0);
  });

  test('rechecks registry state and file digest after approval before HTTP', () async {
    var requests = 0;
    final service = buildService(
      authorize: (_) async {
        await manifestFile().writeAsString(
          manifestSource + '\n# changed after user approval',
        );
      },
      clientFactory: () => MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );
    await install(service);
    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
      credential: 'secret-token',
    );

    await expectLater(
      service.execute(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        connectorId: 'example-api',
        operationId: 'get_profile',
        input: const {'user_id': 'u-1'},
      ),
      throwsA(
        isA<ApiConnectorRuntimeException>().having(
          (error) => error.code,
          'code',
          'api_connector_manifest_changed',
        ),
      ),
    );
    expect(requests, 0);
  });

  test('remove clears all credential scopes for that connector only', () async {
    final service = buildService();
    await install(service);
    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    await service.disable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
      credential: 'workspace-secret',
    );
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
      skillId: 'skill-a',
      credential: 'skill-secret',
    );
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'another-api',
      credential: 'keep-secret',
    );

    await service.remove(
      workspaceId: 'workspace-a',
      workspaceRoot: workspaceRoot,
      connectorId: 'example-api',
    );

    expect(
      await credentials.has(
        workspaceId: 'workspace-a',
        connectorId: 'example-api',
      ),
      isFalse,
    );
    expect(
      await credentials.has(
        workspaceId: 'workspace-a',
        connectorId: 'example-api',
        skillId: 'skill-a',
      ),
      isFalse,
    );
    expect(
      await credentials.has(
        workspaceId: 'workspace-a',
        connectorId: 'another-api',
      ),
      isTrue,
    );
    expect(
      await registry.list(kind: ApiConnectorRegistryService.extensionKind),
      isEmpty,
    );
    expect(
      await Directory(
        '${workspaceRoot.path}/.kelivo/api-connectors/example-api',
      ).exists(),
      isFalse,
    );
  });

  test('does not remove a connector while enabled', () async {
    final service = buildService();
    await install(service);
    await service.enable(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
    );

    await expectLater(
      service.remove(
        workspaceId: 'workspace-a',
        workspaceRoot: workspaceRoot,
        connectorId: 'example-api',
      ),
      throwsA(
        isA<ApiConnectorRegistryException>().having(
          (error) => error.code,
          'code',
          'api_connector_disable_before_remove',
        ),
      ),
    );
  });
}
