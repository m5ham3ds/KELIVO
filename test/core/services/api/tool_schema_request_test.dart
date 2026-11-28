import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/claude_official.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/workspace/workspace_tools_service.dart';
import 'package:Kelivo/features/home/services/local_tools_service.dart';
import 'package:Kelivo/features/home/services/tool_handler_service.dart';
import 'package:Kelivo/core/services/tools/tool_registry.dart';

import 'package:Kelivo/core/models/tool_schema_override.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/api/providers/google_gemini.dart';
import 'package:Kelivo/core/services/memory/memory_prompts.dart';
import 'package:Kelivo/core/services/search/search_tool_service.dart';
import 'package:Kelivo/core/services/tools/built_in_tool_catalog.dart';
import 'package:Kelivo/core/services/tools/tool_schema_overrides.dart';

import '../../../support/tool_schema_reference_cases.dart';

const _schema = <String, dynamic>{
  'type': 'object',
  'properties': {
    'nullable': {
      'type': ['string', 'null'],
    },
    'batch': {
      'type': 'array',
      'allOf': [
        {
          'items': {'type': 'integer'},
        },
      ],
    },
  },
  'required': ['value'],
  'allOf': [
    {
      'properties': {
        'value': {
          'anyOf': [
            {'type': 'string'},
            {'type': 'integer'},
          ],
        },
      },
    },
    {
      'properties': {
        'mode': {
          'oneOf': [
            {'type': 'string'},
            {'type': 'boolean'},
          ],
        },
      },
    },
  ],
};

const _arguments = <String, dynamic>{
  'value': 123,
  'nullable': null,
  'batch': [1],
};

const _constraintsSchema = <String, dynamic>{
  'type': 'object',
  'properties': {
    'text': {
      'oneOf': [
        {'type': 'string', 'pattern': '^a'},
        {'type': 'string', 'pattern': '^b'},
      ],
    },
    'number': {
      'oneOf': [
        {'type': 'number', 'maximum': 0},
        {'type': 'number', 'minimum': 10},
      ],
    },
    'values': {
      'type': 'array',
      'contains': {'type': 'integer', 'minimum': 1},
    },
  },
  'required': ['limit'],
  'patternProperties': {
    r'^limit$': {'type': 'integer', 'minimum': 1},
  },
};

Map<String, dynamic> _response(String transport, bool first) {
  if (transport == 'claude') {
    return {
      'id': 'msg',
      'type': 'message',
      'role': 'assistant',
      'content': [
        if (first)
          {
            'type': 'tool_use',
            'id': 'call-1',
            'name': 'submit',
            'input': _arguments,
          }
        else
          {'type': 'text', 'text': 'done'},
      ],
      'stop_reason': first ? 'tool_use' : 'end_turn',
    };
  }
  if (transport == 'responses') {
    return {
      'id': 'resp',
      'status': 'completed',
      'output': [
        if (first)
          {
            'id': 'fc-1',
            'type': 'function_call',
            'call_id': 'call-1',
            'name': 'submit',
            'arguments': jsonEncode(_arguments),
          }
        else
          {
            'id': 'msg',
            'type': 'message',
            'role': 'assistant',
            'content': [
              {'type': 'output_text', 'text': 'done'},
            ],
          },
      ],
    };
  }
  return {
    'choices': [
      {
        'index': 0,
        'message': {
          'role': 'assistant',
          'content': first ? '' : 'done',
          if (first)
            'tool_calls': [
              {
                'id': 'call-1',
                'type': 'function',
                'function': {
                  'name': 'submit',
                  'arguments': jsonEncode(_arguments),
                },
              },
            ],
        },
        'finish_reason': first ? 'tool_calls' : 'stop',
      },
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final browserTool = LocalToolsService.definitionFor(LocalToolNames.browser);
  final schemas = {
    'submit': _schema,
    'constraints': _constraintsSchema,
    for (final tool in [
      ...WorkspaceToolsService.definitions(),
      LocalToolsService.definitionFor(LocalToolNames.phoneControl),
    ])
      (tool['function'] as Map)['name'] as String:
          (tool['function'] as Map)['parameters'] as Map<String, dynamic>,
    for (final (index, example) in toolSchemaReferenceCases().indexed)
      'reference_$index': example.schema,
  };

  test('OpenAI tool rounds receive a deferred schema immediately after loading', () async {
    final routeSnapshot = Object();
    final builder = ToolRegistryBuilder()
      ..registerToolset(
        const ToolsetDescriptor(
          id: 'video',
          title: 'Video',
          enabledByDefault: true,
        ),
      )
      ..register(
        ToolRegistryEntry(
          namespace: 'kelivo.video',
          name: 'video_engine',
          definition: {
            'type': 'function',
            'function': {
              'name': 'video_engine',
              'description': 'Inspect the selected video engine.',
              'parameters': {
                'type': 'object',
                'properties': {
                  'action': {'type': 'string'},
                },
                'required': ['action'],
              },
            },
          },
          exposure: ToolExposure.deferred,
          toolsetIds: const <String>{'video'},
        ),
      );
    final session = builder.build(adapterSnapshot: routeSnapshot).createSession();
    final gateway = ToolRegistryCallGateway(
      session: session,
      expectedAdapterSnapshot: routeSnapshot,
      delegate: (name, arguments, {toolCallId}) async {
        expect(name, 'video_engine');
        expect(arguments, {'action': 'inspect'});
        return 'engine ready';
      },
    );
    final requests = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      requests.add(jsonDecode(request.body) as Map<String, dynamic>);
      Map<String, dynamic> response;
      if (requests.length == 1) {
        response = {
          'choices': [
            {
              'index': 0,
              'message': {
                'role': 'assistant',
                'content': '',
                'tool_calls': [
                  {
                    'id': 'call-load',
                    'type': 'function',
                    'function': {
                      'name': ToolRegistrySession.loadDeferredToolName,
                      'arguments': jsonEncode({'tool_name': 'video_engine'}),
                    },
                  },
                ],
              },
              'finish_reason': 'tool_calls',
            },
          ],
        };
      } else if (requests.length == 2) {
        response = {
          'choices': [
            {
              'index': 0,
              'message': {
                'role': 'assistant',
                'content': '',
                'tool_calls': [
                  {
                    'id': 'call-video',
                    'type': 'function',
                    'function': {
                      'name': 'video_engine',
                      'arguments': jsonEncode({'action': 'inspect'}),
                    },
                  },
                ],
              },
              'finish_reason': 'tool_calls',
            },
          ],
        };
      } else {
        response = {
          'choices': [
            {
              'index': 0,
              'message': {'role': 'assistant', 'content': 'done'},
              'finish_reason': 'stop',
            },
          ],
        };
      }
      return http.Response(
        jsonEncode(response),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await sendOpenAIStream(
      client,
      ProviderConfig(
        id: 'OpenAI',
        enabled: true,
        name: 'OpenAI',
        apiKey: 'test-key',
        baseUrl: 'https://example.test/v1',
        providerType: ProviderKind.openai,
      ),
      'gpt-4.1',
      [
        {'role': 'user', 'content': 'Inspect the video engine'},
      ],
      tools: session.providerDefinitions,
      onToolCall: (name, arguments, {toolCallId}) => gateway.call(
        name,
        arguments,
        toolCallId: toolCallId,
      ),
      stream: false,
    ).toList();

    expect(requests, hasLength(3));
    List<String> toolNames(Map<String, dynamic> request) =>
        (request['tools'] as List)
            .map((tool) => (tool['function'] as Map)['name'] as String)
            .toList();
    expect(toolNames(requests[0]), [
      ToolRegistrySession.loadDeferredToolName,
    ]);
    expect(toolNames(requests[1]), ['video_engine']);
    expect(toolNames(requests[2]), ['video_engine']);
  });

  for (final transport in ['chat', 'responses', 'claude']) {
    test(
      '$transport preserves MCP and built-in schemas across tool rounds',
      () async {
        final requests = <Map<String, dynamic>>[];
        final client = MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode(_response(transport, requests.length == 1)),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        addTearDown(client.close);
        final kind = transport == 'claude'
            ? ProviderKind.claude
            : ProviderKind.openai;
        final config = ProviderConfig(
          id: 'DeepSeek',
          enabled: true,
          name: 'DeepSeek',
          apiKey: 'test-key',
          baseUrl: 'https://example.test/v1',
          providerType: kind,
          useResponseApi: transport == 'responses',
        );
        var calls = 0;
        final send = transport == 'claude'
            ? sendClaudeStream
            : sendOpenAIStream;
        await send(
          client,
          config,
          'deepseek-v4-flash',
          [
            {'role': 'user', 'content': 'Submit value 123'},
          ],
          tools: [
            browserTool,
            for (final entry in schemas.entries)
              {
                'type': 'function',
                'function': {
                  'name': entry.key,
                  'parameters':
                      ToolHandlerService.sanitizeToolParametersForProvider(
                        entry.value,
                        kind,
                      ),
                },
              },
          ],
          onToolCall: (name, args, {toolCallId}) async {
            calls++;
            expect(name, 'submit');
            expect(args, _arguments);
            return 'ok';
          },
          stream: false,
        ).toList();

        expect(calls, 1);
        expect(requests, hasLength(2));
        for (final request in requests) {
          final tools = request['tools'] as List;
          expect(tools, hasLength(schemas.length + 1));
          for (final tool in tools) {
            final function = transport == 'chat' ? tool['function'] : tool;
            final parameters = transport == 'claude'
                ? function['input_schema']
                : function['parameters'];
            if (function['name'] == LocalToolNames.browser) {
              expect(parameters, browserTool['function']['parameters']);
              if (transport != 'claude') {
                expect(function['strict'], isFalse);
              }
            } else {
              expect(parameters, schemas[function['name']]);
            }
          }
        }
      },
    );
  }
ToolRegistrySession _productionCatalogSession() {
  final entries = BuiltInToolCatalog.entries(
    lang: MemoryPromptLang.en,
    legacyMemoryMode: false,
  );
  final names = entries.map((entry) => entry.name).toList();
  if (names.length != names.toSet().length) {
    throw StateError('Built-in tool catalog contains duplicate names.');
  }

  final definitions = ToolSchemaOverrides.apply(
    entries.map((entry) => entry.defaultDefinition).toList(),
    {
      SearchToolService.toolName: const ToolSchemaOverride(
        description: 'Registry parity search override.',
        paramDescriptions: {
          'query': 'Registry parity query override.',
        },
      ),
    },
  );

  final snapshot = ToolRegistrySnapshot.fromProviderDefinitions(
    definitions,
    additionalToolsets: [
      for (final group in BuiltInToolGroup.values)
        ToolsetDescriptor(
          id: group.name,
          title: group.name,
          enabledByDefault: true,
        ),
    ],
    namespaceByToolName: {
      for (final entry in entries)
        entry.name: entry.group == BuiltInToolGroup.workspace
            ? 'workspace'
            : 'kelivo.${entry.group.name}',
    },
    toolsetByToolName: {
      for (final entry in entries) entry.name: entry.group.name,
    },
    exposureByToolName: {
      for (final entry in entries)
        if (entry.group == BuiltInToolGroup.video)
          entry.name: ToolExposure.deferred,
    },
  );

  return snapshot.createSession(
    selectedToolsets: {
      'core',
      for (final group in BuiltInToolGroup.values) group.name,
    },
  );
}

Map<String, dynamic> _toolMap(Map<String, dynamic> requestTool, String transport) {
  final raw = transport == 'chat'
      ? requestTool['function']
      : requestTool;
  return Map<String, dynamic>.from(raw as Map);
}

Map<String, dynamic> _providerTextResponse(String transport) {
  switch (transport) {
    case 'claude':
      return {
        'id': 'msg',
        'type': 'message',
        'role': 'assistant',
        'content': [
          {'type': 'text', 'text': 'done'},
        ],
        'stop_reason': 'end_turn',
      };
    case 'responses':
      return {
        'id': 'resp',
        'status': 'completed',
        'output': [
          {
            'id': 'msg',
            'type': 'message',
            'role': 'assistant',
            'content': [
              {'type': 'output_text', 'text': 'done'},
            ],
          },
        ],
      };
    default:
      return {
        'choices': [
          {
            'index': 0,
            'message': {'role': 'assistant', 'content': 'done'},
            'finish_reason': 'stop',
          },
        ],
      };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('production catalog is namespaced and video schemas stay deferred', () {
    final session = _productionCatalogSession();
    final deferredNames = session.deferredToolIndex
        .map((entry) => entry['exposedName'] as String)
        .toSet();
    final directNames = session.directDefinitions
        .map((definition) =>
            (definition['function'] as Map)['name'] as String)
        .toSet();

    expect(session.selectedToolsets, {
      'core',
      for (final group in BuiltInToolGroup.values) group.name,
    });
    expect(deferredNames, isNotEmpty);
    expect(
      session.deferredToolIndex.map((entry) => entry['namespace']).toSet(),
      {'kelivo.video'},
    );
    expect(directNames.intersection(deferredNames), isEmpty);
    expect(
      directNames,
      contains(ToolRegistrySession.loadDeferredToolName),
    );

    final search = session.directDefinitions.singleWhere(
      (definition) =>
          (definition['function'] as Map)['name'] ==
          SearchToolService.toolName,
    );
    final searchFunction = search['function'] as Map;
    expect(
      searchFunction['description'],
      'Registry parity search override.',
    );
    expect(
      searchFunction['parameters']['properties']['query']['description'],
      'Registry parity query override.',
    );
  });

  for (final transport in const ['chat', 'responses', 'claude']) {
    test(
      '$transport request preserves the complete ToolRegistry catalog and overrides',
      () async {
        final session = _productionCatalogSession();
        final requests = <Map<String, dynamic>>[];
        final client = http.MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode(_providerTextResponse(transport)),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        addTearDown(client.close);

        final kind = transport == 'claude'
            ? ProviderKind.claude
            : ProviderKind.openai;
        final config = ProviderConfig(
          id: 'RegistryParity',
          enabled: true,
          name: 'RegistryParity',
          apiKey: 'test-key',
          baseUrl: 'https://example.test/v1',
          providerType: kind,
          useResponseApi: transport == 'responses',
        );
        if (transport == 'claude') {
          await sendClaudeStream(
            client,
            config,
            'claude-3-7-sonnet-latest',
            [
              {'role': 'user', 'content': 'Inspect the available tools'},
            ],
            tools: session.providerDefinitions,
            stream: false,
          ).toList();
        } else {
          await sendOpenAIStream(
            client,
            config,
            'gpt-4.1',
            [
              {'role': 'user', 'content': 'Inspect the available tools'},
            ],
            tools: session.providerDefinitions,
            stream: false,
          ).toList();
        }

        expect(requests, hasLength(1));
        final expectedByName = {
          for (final definition in session.directDefinitions)
            (definition['function'] as Map)['name'] as String: definition,
        };
        final actualByName = <String, Map<String, dynamic>>{};
        for (final rawTool in requests.single['tools'] as List) {
          final tool = _toolMap(
            Map<String, dynamic>.from(rawTool as Map),
            transport,
          );
          final name = tool['name'] as String;
          expect(actualByName.containsKey(name), isFalse, reason: name);
          actualByName[name] = tool;
        }

        expect(actualByName.keys.toSet(), expectedByName.keys.toSet());
        for (final entry in expectedByName.entries) {
          final expectedFunction = entry.value['function'] as Map;
          final actualFunction = actualByName[entry.key]!;
          expect(actualFunction['description'], expectedFunction['description']);
          final actualSchema = transport == 'claude'
              ? actualFunction['input_schema']
              : actualFunction['parameters'];
          expect(actualSchema, expectedFunction['parameters'], reason: entry.key);
        }

        final search = actualByName[SearchToolService.toolName]!;
        expect(search['description'], 'Registry parity search override.');
        expect(
          search[transport == 'claude' ? 'input_schema' : 'parameters']
              ['properties']['query']['description'],
          'Registry parity query override.',
        );
      },
    );
  }

  test('Gemini request preserves the complete ToolRegistry catalog and overrides', () async {
    final session = _productionCatalogSession();
    final requests = <Map<String, dynamic>>[];
    final client = http.MockClient((request) async {
      requests.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'role': 'model',
                'parts': [
                  {'text': 'done'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final config = ProviderConfig(
      id: 'RegistryGeminiParity',
      enabled: true,
      name: 'RegistryGeminiParity',
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v1beta',
      providerType: ProviderKind.google,
    );
    await sendGoogleGeminiStream(
      client,
      config,
      'gemini-2.5-flash',
      [
        {'role': 'user', 'content': 'Inspect the available tools'},
      ],
      tools: session.providerDefinitions,
      stream: false,
    ).toList();

    expect(requests, hasLength(1));
    final declarations = [
      for (final tool in requests.single['tools'] as List)
        for (final declaration
            in (tool as Map)['function_declarations'] as List)
          Map<String, dynamic>.from(declaration as Map),
    ];
    final expectedByName = {
      for (final definition in session.directDefinitions)
        (definition['function'] as Map)['name'] as String: definition,
    };
    final actualByName = <String, Map<String, dynamic>>{};
    for (final declaration in declarations) {
      final name = declaration['name'] as String;
      expect(actualByName.containsKey(name), isFalse, reason: name);
      actualByName[name] = declaration;
    }
    expect(actualByName.keys.toSet(), expectedByName.keys.toSet());

    for (final entry in expectedByName.entries) {
      final expectedFunction = entry.value['function'] as Map;
      final actualFunction = actualByName[entry.key]!;
      expect(actualFunction['description'], expectedFunction['description']);
      expect(
        actualFunction['parameters'],
        cleanSchemaForGemini(
          Map<String, dynamic>.from(expectedFunction['parameters'] as Map),
          stringEnumOnly: true,
        ),
        reason: entry.key,
      );
    }

    final search = actualByName[SearchToolService.toolName]!;
    expect(search['description'], 'Registry parity search override.');
    expect(
      search['parameters']['properties']['query']['description'],
      'Registry parity query override.',
    );
  });
}

}
