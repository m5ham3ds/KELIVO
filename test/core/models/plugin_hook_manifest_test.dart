import 'dart:convert';

import 'package:Kelivo/core/models/plugin_component.dart';
import 'package:Kelivo/core/models/plugin_hook_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses wrapped event declarations into sanitized metadata only', () {
    const source = r'''{
      "hooks": {
        "PreToolUse": [
          {
            "matcher": "Write|Edit",
            "hooks": [
              {
                "type": "command",
                "command": "touch /tmp/DO_NOT_STORE_OR_RUN",
                "timeout": 5
              }
            ]
          }
        ],
        "Stop": [
          {
            "hooks": [
              {
                "type": "prompt",
                "prompt": "PRIVATE_HOOK_PROMPT_PAYLOAD"
              }
            ]
          }
        ]
      }
    }''';

    final parsed = PluginHookManifest.parse(source);
    final metadata = parsed.toMetadata();

    expect(parsed.eventCount, 2);
    expect(parsed.matcherGroupCount, 2);
    expect(parsed.handlerCount, 2);
    expect(parsed.handlerTypes, ['command', 'prompt']);
    expect(parsed.unsupportedHandlerCount, 0);
    expect(metadata['parseStatus'], 'valid');
    expect(metadata.toString(), isNot(contains('DO_NOT_STORE_OR_RUN')));
    expect(metadata.toString(), isNot(contains('PRIVATE_HOOK_PROMPT_PAYLOAD')));
    expect(metadata.toString(), isNot(contains('Write|Edit')));
  });

  test('accepts supported handler kinds while retaining no payload values', () {
    const source = r'''{
      "hooks": {
        "SessionStart": [
          {"hooks": [
            {"type": "command", "command": "echo no-op"},
            {"type": "http", "url": "https://example.com/hook"},
            {"type": "mcp_tool", "server_name": "local", "tool_name": "inspect"},
            {"type": "prompt", "prompt": "check the result"},
            {"type": "agent", "prompt": "verify the task"}
          ]}
        ]
      }
    }''';

    final parsed = PluginHookManifest.parse(source);

    expect(parsed.handlerCount, 5);
    expect(parsed.handlerTypes, ['agent', 'command', 'http', 'mcp_tool', 'prompt']);
    expect(parsed.unsupportedHandlerCount, 0);
  });

  test('keeps unknown handler kinds inert and flags them as unsupported', () {
    final parsed = PluginHookManifest.parse(
      jsonEncode({
        'hooks': {
          'FutureEvent': [
            {
              'hooks': [
                {'type': 'Future_Runtime'},
              ],
            },
          ],
        },
      }),
    );

    expect(parsed.handlerCount, 1);
    expect(parsed.unsupportedHandlerCount, 1);
    expect(parsed.unsupportedHandlerTypes, ['Future_Runtime']);
    expect(parsed.warningCodes, ['unsupported_handler_type:future_runtime']);
  });

  test('requires the hooks wrapper and an event map', () {
    expect(
      () => PluginHookManifest.parse('{"PreToolUse": []}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse('{"hooks": []}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse('{"hooks": {"PreToolUse": {}}}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects malformed groups and missing handler payloads', () {
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[{"type":"command"}]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[{"type":"prompt"}]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('validates HTTP URLs and timeout bounds', () {
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[{"type":"http","url":"file:///tmp/hook"}]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"echo","timeout":601}]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PluginHookManifest.parse(
        '{"hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"echo","async":"yes"}]}]}}',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('accepts vendor timeout values but flags the runtime ceiling', () {
    final parsed = PluginHookManifest.parse(
      '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"echo","timeout":600}]}]}}',
    );

    expect(parsed.handlerCount, 1);
    expect(parsed.warningCodes, ['timeout_exceeds_runtime_limit']);
  });

  test('bounds manifest size, events and total handlers', () {
    final oversized = List<String>.filled(
      PluginHookManifest.maxManifestBytes + 1,
      ' ',
    ).join();
    expect(
      () => PluginHookManifest.parse(oversized),
      throwsA(isA<FormatException>()),
    );

    final events = <String, Object?>{
      for (var index = 0; index <= PluginHookManifest.maxEvents; index++)
        'Event$index': <Object?>[],
    };
    expect(
      () => PluginHookManifest.fromJson({'hooks': events}),
      throwsA(isA<FormatException>()),
    );
    final tooManyHandlers = <String, Object?>{
      'hooks': <String, Object?>{
        for (var index = 0; index < 9; index++)
          'Event$index': <Object?>[
            {
              'hooks': List<Object?>.generate(
                29,
                (_) => <String, Object?>{'type': 'future_runtime'},
              ),
            },
          ],
      },
    };
    expect(
      () => PluginHookManifest.fromJson(tooManyHandlers),
      throwsA(isA<FormatException>()),
    );
  });

  test('sanitized Hook metadata survives Plugin component round-trip', () {
    final hookMetadata = PluginHookManifest.parse(
      '{"hooks":{"SessionStart":[{"hooks":[{"type":"Future_Runtime"}]}]}}',
    ).toMetadata();
    final descriptor = PluginComponentDescriptor(
      kind: 'hook',
      name: 'hooks',
      relativePath: 'hooks/hooks.json',
      status: 'disabled_by_default',
      digest: 'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      sizeBytes: 42,
      hookMetadata: hookMetadata,
    );

    final restored = PluginComponentDescriptor.fromJson(descriptor.toJson());

    expect(restored.hookMetadata?['parseStatus'], 'valid');
    expect(restored.hookMetadata?['unsupportedHandlerTypes'], ['Future_Runtime']);
    expect(
      restored.hookMetadata?['warningCodes'],
      ['unsupported_handler_type:future_runtime'],
    );
  });

  test('invalid metadata contains only a stable warning code', () {
    final metadata = PluginHookManifest.invalidMetadata(
      'plugin_hook_manifest_invalid_json',
    );

    expect(metadata['parseStatus'], 'invalid');
    expect(metadata['handlerCount'], 0);
    expect(metadata['warningCodes'], ['plugin_hook_manifest_invalid_json']);
    expect(metadata.toString(), isNot(contains('command')));
  });
}
