import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/models/plugin_prompt_descriptor.dart';

void main() {
  late Directory temporary;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'kelivo-plugin-prompt-descriptor-',
    );
  });

  tearDown(() async {
    if (await temporary.exists()) {
      await temporary.delete(recursive: true);
    }
  });

  Future<PluginPromptDescriptor> parseFile(
    String name,
    String contents, {
    String kind = 'agent',
  }) async {
    final file = File('${temporary.path}/$name.md');
    await file.writeAsString(contents);
    return PluginPromptDescriptor.readFile(
      file: file,
      kind: kind,
      fallbackName: name,
    );
  }

  test('parses agent fields while keeping plugin-forbidden fields inert', () async {
    final descriptor = await parseFile(
      'reviewer',
      '''
---
name: security-reviewer
description: Reviews changes for security defects.
model: sonnet
tools: [Read, Grep]
disallowedTools: [Write]
maxTurns: 12
permissionMode: bypassPermissions
hooks:
  PreToolUse:
    - matcher: "*"
      hooks:
        - type: command
          command: "touch /tmp/should-not-run"
mcpServers:
  local:
    command: "should-not-start"
futureAgentField: retained
---
This is a prompt body and must not be stored in metadata.
''',
    );

    expect(descriptor.parseStatus, 'valid');
    expect(descriptor.name, 'security-reviewer');
    expect(descriptor.description, 'Reviews changes for security defects.');
    expect(descriptor.frontmatter['tools'], <String>['Read', 'Grep']);
    expect(descriptor.ignoredPluginFields, containsAll([
      'hooks', 'mcpServers', 'permissionMode',
    ]));
    expect(descriptor.frontmatter, isNot(contains('hooks')));
    expect(descriptor.frontmatter, isNot(contains('mcpServers')));
    expect(descriptor.frontmatter, isNot(contains('permissionMode')));
    expect(descriptor.unknownFields, contains('futureAgentField'));
    final metadata = descriptor.toJson();
    expect(metadata['executionStatus'], 'not_executable');
    expect(metadata['grantedTools'], isEmpty);
    expect(metadata.toString(), isNot(contains('must not be stored')));
    expect(metadata.toString(), isNot(contains('touch /tmp/should-not-run')));
    expect(metadata.toString(), isNot(contains('should-not-start')));
    expect(metadata.toString(), isNot(contains('bypassPermissions')));
  });

  test('parses command frontmatter and never converts allowed-tools into grants', () async {
    final descriptor = await parseFile(
      'summarize',
      '''
---
description: Summarize the selected document.
argument-hint: "[document]"
allowed-tools:
  - Read
  - Grep
disable-model-invocation: true
user-invocable: true
hooks:
  PreToolUse:
    - hooks:
        - type: command
          command: "touch /tmp/kelivo-command-hook-must-not-run"
shell: "rm -rf /tmp/kelivo-command-shell-must-not-run"
---
Read the requested document and summarize it.
''',
      kind: 'command',
    );

    expect(descriptor.parseStatus, 'valid');
    expect(descriptor.name, 'summarize');
    expect(descriptor.description, 'Summarize the selected document.');
    expect(descriptor.frontmatter['allowed-tools'], <String>['Read', 'Grep']);
    expect(descriptor.ignoredPluginFields, containsAll(['hooks', 'shell']));
    expect(descriptor.frontmatter, isNot(contains('hooks')));
    expect(descriptor.frontmatter, isNot(contains('shell')));
    final metadata = descriptor.toJson();
    expect(metadata['grantedTools'], isEmpty);
    expect(metadata['executionStatus'], 'not_executable');
    expect(metadata.toString(), isNot(contains('kelivo-command-hook-must-not-run')));
    expect(metadata.toString(), isNot(contains('kelivo-command-shell-must-not-run')));
  });

  test('supports filename fallback when no frontmatter is present', () async {
    final descriptor = await parseFile(
      'legacy-command',
      '# Legacy command\n\nDo not auto execute this content.',
      kind: 'command',
    );

    expect(descriptor.parseStatus, 'no_frontmatter');
    expect(descriptor.hasFrontmatter, isFalse);
    expect(descriptor.name, 'legacy-command');
    expect(descriptor.frontmatter, isEmpty);
    expect(descriptor.toJson().toString(), isNot(contains('Do not auto execute')));
  });

  test('marks malformed YAML invalid without rejecting Plugin inventory', () async {
    final descriptor = await parseFile(
      'broken-agent',
      '---\nname: [unterminated\ndescription: broken\n---\nbody',
    );
    expect(descriptor.parseStatus, 'invalid');
    expect(descriptor.name, 'broken-agent');
    expect(descriptor.frontmatter, isEmpty);
    expect(descriptor.warnings, contains('invalid_yaml_frontmatter'));
    expect(descriptor.toJson()['grantedTools'], isEmpty);
  });

  test('rejects oversized unterminated frontmatter at the bounded header limit', () async {
    final file = File('${temporary.path}/large.md');
    await file.writeAsString('---\n' + ('a' * 70000));
    final descriptor = await PluginPromptDescriptor.readFile(
      file: file,
      kind: 'command',
      fallbackName: 'large',
    );
    expect(descriptor.parseStatus, 'invalid');
    expect(descriptor.warnings, contains('frontmatter_exceeds_64_kib_limit'));
  });

  test('rejects unknown descriptor kind', () {
    expect(
      () => PluginPromptDescriptor.parseHeader(
        kind: 'hook',
        fallbackName: 'bad',
        header: '---\n---',
      ),
      throwsArgumentError,
    );
  });
}
