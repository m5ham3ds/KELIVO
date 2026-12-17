import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/models/workspace.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_credential_store.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_registry_service.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_tool_handler.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/core/services/workspace/workspace_paths.dart';
import 'package:Kelivo/core/services/workspace/workspace_tool_context.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';

import '../../../support/api_connector_fixture.dart';
import '../../../support/business_test_harness.dart';

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;
  late MemoryApiConnectorCredentialStore credentials;
  late Directory workspaceRoot;
  late WorkspaceToolContext workspaceContext;

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
    credentials = MemoryApiConnectorCredentialStore();
    workspaceRoot = await Directory.systemTemp.createTemp(
      'kelivo-api-connector-tool-',
    );
    final now = DateTime.now().toUtc();
    workspaceContext = WorkspaceToolContext(
      workspace: Workspace(
        id: 'workspace-a',
        name: 'Test Workspace',
        kind: WorkspaceKind.managed,
        createdAt: now,
        updatedAt: now,
      ),
      binding: const WorkspaceBinding(),
      paths: WorkspacePaths.native(
        workspaceHostRoot: workspaceRoot.path,
        sessionHostDir: '${workspaceRoot.path}/session',
        skillsHostDir: '${workspaceRoot.path}/skills',
      ),
      sessionDir: Directory('${workspaceRoot.path}/session'),
      outputsDir: Directory('${workspaceRoot.path}/session/outputs'),
    );
  });

  tearDown(() async {
    if (await workspaceRoot.exists()) {
      await workspaceRoot.delete(recursive: true);
    }
  });

  ApiConnectorToolHandler handler({
    required Future<void> Function(Map<String, Object?> preview) authorize,
    http.Client Function()? clientFactory,
  }) => ApiConnectorToolHandler(
    registry: registry,
    workspaceContext: workspaceContext,
    credentials: credentials,
    authorize: authorize,
    clientFactory: clientFactory,
  );

  test('install requires manual approval even when permission mode is Full Access', () async {
    final approvals = ToolApprovalService();
    addTearDown(approvals.dispose);
    final permission = ToolCallPermission(
      toolName: 'api_connector',
      toolCallId: 'api-install-1',
      workspaceId: 'workspace-a',
      readState: () => const ToolPermissionState(
        mode: ToolPermissionMode.fullAccess,
        workspaceId: 'workspace-a',
      ),
      approvals: approvals,
    );
    final tool = handler(
      authorize: (preview) async {
        await permission.authorize(
          needed: true,
          requireManualApproval: true,
          arguments: Map<String, dynamic>.from(preview),
        );
        permission.check();
      },
    );

    final pending = tool.handle(<String, dynamic>{
      'action': 'install',
      'manifest_yaml': apiConnectorManifestFixture,
    });
    await Future<void>.delayed(Duration.zero);

    final request = approvals.pendingFor(toolCallId: 'api-install-1');
    expect(request, isNotNull);
    expect(request!.toolName, 'api_connector');
    expect(request.arguments['action'], 'install');
    expect(request.arguments['connectorId'], 'example-api');
    expect(request.arguments.containsKey('manifest_yaml'), isFalse);
    expect(request.arguments.toString(), isNot(contains('schemaVersion')));
    expect(request.arguments.toString(), isNot(contains('manifest_yaml')));
    expect(
      await registry.list(kind: ApiConnectorRegistryService.extensionKind),
      isEmpty,
    );

    approvals.approve('api-install-1');
    final result = await pending;
    expect(result['ok'], isTrue);
    expect(result['status'], ExtensionLifecycleStatus.installed.wireValue);
    expect(
      (await registry.list(kind: ApiConnectorRegistryService.extensionKind))
          .single
          .status,
      ExtensionLifecycleStatus.installed,
    );
  });

  test('execute requests manual consent without exposing input or credentials', () async {
    final previews = <Map<String, Object?>>[];
    var httpCalls = 0;
    final clientFactory = () => MockClient((request) async {
      httpCalls++;
      expect(request.headers['authorization'], 'Bearer private-token');
      return http.Response(
        '{"id":"u-1","active":true}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final tool = handler(
      authorize: (preview) async {
        previews.add(preview);
      },
      clientFactory: clientFactory,
    );

    final install = await tool.handle(<String, dynamic>{
      'action': 'install',
      'manifest_yaml': apiConnectorManifestFixture,
    });
    expect(install['ok'], isTrue);
    await tool.handle(<String, dynamic>{
      'action': 'enable',
      'connector_id': 'example-api',
    });
    await credentials.write(
      workspaceId: 'workspace-a',
      connectorId: 'example-api',
      credential: 'private-token',
    );
    previews.clear();

    final result = await tool.handle(<String, dynamic>{
      'action': 'execute',
      'connector_id': 'example-api',
      'operation_id': 'get_profile',
      'input': const {'user_id': 'private-user-input'},
    });

    expect(result['ok'], isTrue);
    expect(httpCalls, 1);
    expect(previews, hasLength(1));
    expect(previews.single['connectorId'], 'example-api');
    expect(previews.single['operationId'], 'get_profile');
    expect(previews.single['method'], 'GET');
    expect(previews.single['host'], 'api.example.test');
    expect(previews.single.toString(), isNot(contains('private-user-input')));
    expect(previews.single.toString(), isNot(contains('private-token')));
    expect(result.toString(), isNot(contains('private-token')));
  });

  test('state-changing lifecycle actions require their own approval', () async {
    final previews = <Map<String, Object?>>[];
    final tool = handler(
      authorize: (preview) async {
        previews.add(preview);
      },
    );
    await tool.handle(<String, dynamic>{
      'action': 'install',
      'manifest_yaml': apiConnectorManifestFixture,
    });

    await tool.handle(<String, dynamic>{
      'action': 'enable',
      'connector_id': 'example-api',
    });
    await tool.handle(<String, dynamic>{
      'action': 'disable',
      'connector_id': 'example-api',
    });

    expect(previews.map((item) => item['action']), [
      'install',
      'enable',
      'disable',
    ]);
    expect(
      previews.every((preview) => !preview.containsKey('manifest_yaml')),
      isTrue,
    );
  });

  test('skills-only contexts cannot access Workspace API connectors', () async {
    final skillsOnly = WorkspaceToolContext.skillsOnly(
      skillsHostDir: workspaceRoot.path,
    );
    final tool = ApiConnectorToolHandler(
      registry: registry,
      workspaceContext: skillsOnly,
      credentials: credentials,
      authorize: (_) async {},
    );

    await expectLater(
      tool.handle(const <String, dynamic>{'action': 'list'}),
      throwsA(
        isA<ApiConnectorRegistryException>().having(
          (error) => error.code,
          'code',
          'api_connector_workspace_unavailable',
        ),
      ),
    );
  });
}
