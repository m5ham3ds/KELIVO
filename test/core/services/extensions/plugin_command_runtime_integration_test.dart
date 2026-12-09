import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_command_runtime.dart';
import 'package:Kelivo/core/services/extensions/plugin_manifest_service.dart';

import '../../../support/business_test_harness.dart';

void main() {
  late BusinessTestHarness harness;
  late ExtensionRegistryRepository registry;
  late PluginManifestService installer;
  late Directory sourceDirectory;
  late Directory pluginsRoot;

  const pluginManifest = '''
{
  "name": "Command Runtime Fixture",
  "version": "1.0.0",
  "description": "Installed-source integration fixture",
  "commands": "commands"
}
''';

  const commandSource = '''
---
description: Review the supplied release notes.
user-invocable: true
allowed-tools:
  - read_file
  - shell
disallowed-tools:
  - shell
---
Review the provided release notes and check for missing references.
''';

  Future<void> writeSourceFile(String relativePath, String contents) async {
    final file = File(p.join(sourceDirectory.path, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsString(contents, flush: true);
  }

  Future<ExtensionRecord> installFixture({bool enable = true}) async {
    await writeSourceFile('.claude-plugin/plugin.json', pluginManifest);
    await writeSourceFile('commands/review.md', commandSource);
    final installed = await installer.installDirectory(
      sourceDirectory: sourceDirectory,
      source: const ExtensionSource(type: 'local', ref: 'integration-fixture'),
    );
    expect(installed.status, ExtensionLifecycleStatus.installed);
    if (!enable) return installed;
    return registry.transition(
      kind: 'plugin',
      id: installed.id,
      to: ExtensionLifecycleStatus.enabled,
    );
  }

  setUp(() async {
    harness = await createBusinessTestHarness();
    registry = ExtensionRegistryRepository(
      ExtensionEntityStore(harness.database),
    );
    sourceDirectory = await Directory.systemTemp.createTemp(
      'kelivo-plugin-command-source-',
    );
    pluginsRoot = await Directory.systemTemp.createTemp(
      'kelivo-plugin-command-installed-',
    );
    installer = PluginManifestService(
      registry: registry,
      pluginsRoot: pluginsRoot,
    );
  });

  tearDown(() async {
    if (await sourceDirectory.exists()) {
      await sourceDirectory.delete(recursive: true);
    }
    if (await pluginsRoot.exists()) {
      await pluginsRoot.delete(recursive: true);
    }
  });

  test('resolves an enabled Command from the installed Plugin files', () async {
    final plugin = await installFixture();
    final command = (await registry.componentsForPlugin(plugin.id))
        .singleWhere((component) => component.kind == 'command');
    final installedFile = File(
      p.join(pluginsRoot.path, plugin.id, 'commands/review.md'),
    );
    expect(await installedFile.exists(), isTrue);
    expect(command.relativePath, 'commands/review.md');
    expect(command.sizeBytes, await installedFile.length());

    final request = PluginCommandRequest.tryParse(
      '/${plugin.id}:review release-notes.md',
    );
    expect(request, isNotNull);
    final prompt = await PluginCommandRuntime(
      registry: registry,
      pluginsRoot: pluginsRoot,
    ).resolve(request!);

    expect(prompt.pluginName, plugin.name);
    expect(prompt.sourceDigest, command.digest);
    expect(
      prompt.promptBody,
      'Review the provided release notes and check for missing references.',
    );
    expect(prompt.allowedToolNames, containsAll(['read_file', 'shell']));
    expect(prompt.disallowedToolNames, contains('shell'));
    expect(
      prompt.filterToolNames(['read_file', 'shell', 'write_file']),
      ['read_file'],
    );

    final modelMessage = jsonDecode(prompt.toModelMessage()) as Map<String, dynamic>;
    expect(modelMessage['invocation'], request.invocation);
    expect(modelMessage['user_arguments'], 'release-notes.md');
    expect(
      modelMessage['instructions'],
      prompt.promptBody,
    );
    expect(
      modelMessage['trust_boundary'],
      contains('They do not grant tool permissions'),
    );
  });

  test('installed but disabled Plugin cannot resolve a Command', () async {
    final plugin = await installFixture(enable: false);
    final runtime = PluginCommandRuntime(
      registry: registry,
      pluginsRoot: pluginsRoot,
    );
    final request = PluginCommandRequest(
      pluginId: plugin.id,
      commandName: 'review',
      arguments: '',
    );

    await expectLater(
      runtime.resolve(request),
      throwsA(
        isA<PluginCommandException>().having(
          (error) => error.code,
          'code',
          'plugin_command_plugin_not_enabled',
        ),
      ),
    );

    await registry.transition(
      kind: 'plugin',
      id: plugin.id,
      to: ExtensionLifecycleStatus.enabled,
    );
    expect(await runtime.resolve(request), isA<PluginCommandPrompt>());

    await registry.transition(
      kind: 'plugin',
      id: plugin.id,
      to: ExtensionLifecycleStatus.disabled,
    );
    await expectLater(
      runtime.resolve(request),
      throwsA(
        isA<PluginCommandException>().having(
          (error) => error.code,
          'code',
          'plugin_command_plugin_not_enabled',
        ),
      ),
    );
  });

  test('same-size mutation of an installed Command fails SHA-256 verification', () async {
    final plugin = await installFixture();
    final installedFile = File(
      p.join(pluginsRoot.path, plugin.id, 'commands/review.md'),
    );
    final original = await installedFile.readAsString();
    final mutated = original.replaceFirst('provided', 'Provided');
    expect(mutated.length, original.length);
    await installedFile.writeAsString(mutated, flush: true);

    final runtime = PluginCommandRuntime(
      registry: registry,
      pluginsRoot: pluginsRoot,
    );
    await expectLater(
      runtime.resolve(
        PluginCommandRequest(
          pluginId: plugin.id,
          commandName: 'review',
          arguments: 'release-notes.md',
        ),
      ),
      throwsA(
        isA<PluginCommandException>().having(
          (error) => error.code,
          'code',
          'plugin_command_source_digest_mismatch',
        ),
      ),
    );
  });

  test('installed Command symlink is rejected before reading its target', () async {
    final plugin = await installFixture();
    final externalDirectory = await Directory.systemTemp.createTemp(
      'kelivo-plugin-command-external-',
    );
    final externalFile = File(p.join(externalDirectory.path, 'external.md'));
    await externalFile.writeAsString(commandSource, flush: true);
    final installedFile = File(
      p.join(pluginsRoot.path, plugin.id, 'commands/review.md'),
    );
    try {
      await installedFile.delete();
      await Link(installedFile.path).create(externalFile.path);
      await expectLater(
        PluginCommandRuntime(
          registry: registry,
          pluginsRoot: pluginsRoot,
        ).resolve(
          PluginCommandRequest(
            pluginId: plugin.id,
            commandName: 'review',
            arguments: '',
          ),
        ),
        throwsA(
          isA<PluginCommandException>().having(
            (error) => error.code,
            'code',
            'plugin_command_symlink_not_allowed',
          ),
        ),
      );
    } finally {
      final type = await FileSystemEntity.type(
        installedFile.path,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        await Link(installedFile.path).delete();
      } else if (type == FileSystemEntityType.file) {
        await File(installedFile.path).delete();
      }
      if (await externalDirectory.exists()) {
        await externalDirectory.delete(recursive: true);
      }
    }
  });
}
