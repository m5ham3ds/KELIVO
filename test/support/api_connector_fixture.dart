const apiConnectorManifestFixture = '''
schemaVersion: 1
id: example-api
name: Example API
version: 1.0.0
description: A small declarative test connector.
baseUrl: https://api.example.test/
auth:
  type: bearer
limits:
  timeoutSeconds: 5
  maxRequestBytes: 4096
  maxResponseBytes: 1024
  maxRetries: 0
operations:
  - id: get_profile
    name: Get profile
    description: Read one profile.
    method: GET
    path: /v1/profile
    input:
      type: object
      properties:
        user_id:
          type: string
          minLength: 1
          maxLength: 32
      required: [user_id]
      additionalProperties: false
    output:
      type: object
      properties:
        id:
          type: string
          minLength: 1
          maxLength: 64
        active:
          type: boolean
      required: [id, active]
      additionalProperties: false
  - id: create_record
    name: Create record
    description: Create a record with a side effect.
    method: POST
    path: /v1/records
    input:
      type: object
      properties:
        name:
          type: string
          minLength: 1
          maxLength: 40
        enabled:
          type: boolean
      required: [name, enabled]
      additionalProperties: false
    output:
      type: object
      properties:
        id:
          type: string
          minLength: 1
          maxLength: 64
      required: [id]
      additionalProperties: false
''';
