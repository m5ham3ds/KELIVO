abstract final class ApiConnectorToolCatalog {
  static const String toolName = 'api_connector';
  static const String toolsetId = 'api_connectors';

  static Map<String, dynamic> get definition => <String, dynamic>{
    'type': 'function',
    'function': <String, dynamic>{
      'name': toolName,
      'description':
          'Manage declarative API connectors in the active Workspace. '
          'Actions: list, inspect, credential_status, install, update, enable, '
          'disable, remove, execute. Connector manifests are declarative YAML; '
          'they cannot execute scripts. Every state-changing action and every '
          'HTTP operation requires a separate manual user approval. Full Access '
          'does not bypass these approvals. Never include API secrets in tool input.',
      'parameters': <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'action': <String, dynamic>{
            'type': 'string',
            'enum': <String>[
              'list',
              'inspect',
              'credential_status',
              'install',
              'update',
              'enable',
              'disable',
              'remove',
              'execute',
            ],
            'description': 'The connector lifecycle or execution action.',
          },
          'connector_id': <String, dynamic>{
            'type': 'string',
            'description': 'Stable connector id declared in its Manifest.',
          },
          'manifest_yaml': <String, dynamic>{
            'type': 'string',
            'description':
                'Complete declarative kelivo.api-connector.yaml text for install/update.',
          },
          'operation_id': <String, dynamic>{
            'type': 'string',
            'description': 'Operation id declared by the installed Manifest.',
          },
          'input': <String, dynamic>{
            'type': 'object',
            'description':
                'JSON object validated against the selected operation input schema.',
            'additionalProperties': true,
          },
        },
        'required': <String>['action'],
        'additionalProperties': false,
      },
    },
  };
}
