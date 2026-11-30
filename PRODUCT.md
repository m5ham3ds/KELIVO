# Product — Kelivo Android Edition

Kelivo is an Android-first, conversation-centric LLM workspace for model providers, chat, files, tools, search, voice, assistants, workspaces and optional Agent Skills.

The supported release target is Android only. Linux command-line environments run inside the Android PRoot workspace; they are not Linux desktop builds.

## Product principles

- Keep conversation and the user's current task visually primary.
- Explain what safety controls enforce and what they cannot enforce.
- Keep Skills, MCP servers, video engines and extensions optional.
- Never treat imported extension metadata as permission to execute code or connect to a service.
- Prefer recoverable, user-owned data flows with explicit outcomes.
- Preserve Android accessibility, localization, scalable text, keyboard/touch support and light/dark themes.

## Current capabilities and boundaries

- Skill-local Python/Bash/Node execution uses the approved Android PRoot path. PRoot is not a kernel sandbox; the active RootFS is shared and writable, and guest network access is not fully restricted.
- Skill-owned MCP ownership, approval, tools/list/tools/call, lifecycle invalidation and secret redaction have backend/lifecycle acceptance evidence in CI #199, with real STDIO child-process and hostile-server acceptance in Phase 14D / CI #204. CI #241 revalidated the real STDIO test group.
- Native Kelivo tools execute through the existing ToolCallHandler and permission gateway. The universal Tool Registry/Toolsets work in Phase 14E is accepted through CI #233.
- Plugin Agent execution is connected to the conversation through plugin_agent_list and plugin_agent_execute. Every run requires separate manual approval, a valid source digest and an enabled parent Plugin. Child tools are restricted to the parent's effective Tool Registry session.
- Structured Agent handoff and parent-generation cancellation are implemented. The current CI gate validates parser/Plugin metadata (15 tests in #241), not AgentExecutor runtime end-to-end; Phase 14F remains in progress.
- Hooks registry/runtime and executable Plugin Commands are not complete or enabled. Generic HTTP/API connector adapters and generic Skill workflow execution are not yet accepted as universal capabilities.
- Without private signing configuration, a successful CI APK is debug-signed and is not a Play Store publishing credential.

## Current development state

The active phase is **Phase 14F**. Phase 14A–14E are accepted. Remaining 14F work includes dedicated AgentExecutor/Handoff runtime tests, Hook registry/event ordering/failure policy, approval-gated Plugin Commands and Hook commands, Agent progress in chat and Artifact Ledger integration. Phase 14G and 14H must not start before 14F acceptance.
