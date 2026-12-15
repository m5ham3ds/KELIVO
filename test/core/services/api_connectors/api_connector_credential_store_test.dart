import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/api_connectors/api_connector_credential_store.dart';

void main() {
  group('MemoryApiConnectorCredentialStore', () {
    late MemoryApiConnectorCredentialStore store;

    setUp(() => store = MemoryApiConnectorCredentialStore());

    test('isolates credentials by Workspace and connector', () async {
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
        credential: '  secret-a  ',
      );
      await store.write(
        workspaceId: 'workspace-b',
        connectorId: 'connector-a',
        credential: 'secret-b',
      );
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-b',
        credential: 'secret-c',
      );

      expect(
        await store.read(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
        ),
        'secret-a',
      );
      expect(
        await store.read(
          workspaceId: 'workspace-b',
          connectorId: 'connector-a',
        ),
        'secret-b',
      );
      expect(
        await store.read(
          workspaceId: 'workspace-a',
          connectorId: 'connector-b',
        ),
        'secret-c',
      );
    });

    test('isolates credentials by the owning Skill as well as Workspace', () async {
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
        skillId: 'skill-one',
        credential: 'skill-one-key',
      );
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
        skillId: 'skill-two',
        credential: 'skill-two-key',
      );

      expect(
        await store.read(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
          skillId: 'skill-one',
        ),
        'skill-one-key',
      );
      expect(
        await store.read(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
          skillId: 'skill-two',
        ),
        'skill-two-key',
      );
      expect(
        await store.read(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
        ),
        isNull,
      );
    });

    test('clears only the selected credential scope', () async {
      await store.write(
        workspaceId: 'ws',
        connectorId: 'one',
        credential: 'one-key',
      );
      await store.write(
        workspaceId: 'ws',
        connectorId: 'two',
        credential: 'two-key',
      );

      await store.clear(workspaceId: 'ws', connectorId: 'one');

      expect(await store.has(workspaceId: 'ws', connectorId: 'one'), isFalse);
      expect(
        await store.read(workspaceId: 'ws', connectorId: 'two'),
        'two-key',
      );
    });

    test('rejects empty, oversized and control-character credentials', () async {
      for (final credential in [
        '',
        '  ',
        'secret\nheader',
        List.filled(4097, 'x').join(),
      ]) {
        await expectLater(
          store.write(
            workspaceId: 'ws',
            connectorId: 'connector',
            credential: credential,
          ),
          throwsA(isA<FormatException>()),
        );
      }
    });

    test('rejects invalid connector identities', () async {
      await expectLater(
        store.write(
          workspaceId: 'ws',
          connectorId: '../escape',
          credential: 'secret',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('clearConnector removes every skill and workspace scope only', () async {
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
        credential: 'workspace-secret',
      );
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
        skillId: 'skill-a',
        credential: 'skill-secret',
      );
      await store.write(
        workspaceId: 'workspace-a',
        connectorId: 'connector-b',
        credential: 'other-connector-secret',
      );

      await store.clearConnector(
        workspaceId: 'workspace-a',
        connectorId: 'connector-a',
      );

      expect(
        await store.has(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
        ),
        isFalse,
      );
      expect(
        await store.has(
          workspaceId: 'workspace-a',
          connectorId: 'connector-a',
          skillId: 'skill-a',
        ),
        isFalse,
      );
      expect(
        await store.has(
          workspaceId: 'workspace-a',
          connectorId: 'connector-b',
        ),
        isTrue,
      );
    });
  });
}
