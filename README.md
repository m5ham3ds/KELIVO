# Kelivo — Android Edition

This repository contains the Android edition of Kelivo. The production APK targets ARM64 (arm64-v8a) only. Linux userland tools run inside the Android PRoot workspace; they are not separate desktop targets.

## Current development state

- Active phase: **Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration**.
- Phase 14A–14D are accepted through dedicated CI gates (#162, #164, #199 and #204).
- Phase 14E is accepted through CI #233.
- AgentExecutor, plugin_agent_list, plugin_agent_execute, enabled-only Plugin authorization, structured handoff and parent-generation cancellation are present on main.
- CI #241 passed 43/43 Android build/audit steps and 9/9 report steps. Its Phase 14F-specific gate passed 15 parser/Plugin inventory tests; it did not directly test AgentExecutor/Handoff runtime.
- Phase 14F remains open. Hooks registry/runtime, executable Plugin Commands, Agent progress UI, Artifact Ledger integration and dedicated runtime tests remain.
- Phase 14G–14H have not started.
- Phase 13P Emulator E2E, Phase 13Q/14D real STDIO and Phase 13R Environment lifecycle regression gates were revalidated in CI #241; real-device lifecycle acceptance remains pending.

## Latest verified build

Run [#241](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088) completed successfully on main commit 98d47639f6300ce84ddf8271023c311350734922.

- Android audit/build: 43/43 steps succeeded.
- Markdown report job: 9/9 steps succeeded.
- Flutter Analyze, Phase 14F parser, Android JVM/Robolectric, Phase 13P Android Emulator E2E and ARM64 APK build passed.
- APK: 41,976,379 bytes; arm64-v8a only.
- SHA-256: 267724cdc8e15fbadd8b03fc1324f70f6c808b94841d4e401abbd60f1c899c0e.
- APK Artifact: 15314044514; [download APK](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088/artifacts/15314044514).
- Build report Artifact: 15315101339; [report](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088/artifacts/15315101339).
- Raw diagnostics Artifact: 15314886782; [logs](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088/artifacts/15314886782).

## Test-scope and release boundaries

The active workflow does not run the complete root Flutter unit/widget suite or every historical focused suite for Phases 13E–13O. It does not yet run dedicated AgentExecutor/Handoff runtime tests. Static analysis is not evidence that unlisted tests ran.

Without android/key.properties, the Release APK uses the debug signing key. A separate confirmed release blocker remains: APKs #211 and #217 had different signing certificates, so successful APK compilation does not prove upgrade compatibility. Do not describe CI APK #241 as a verified in-place update until stable signing and adb install -r are proven.

PRoot is Linux userland, not a kernel sandbox: the active RootFS remains shared/writable and guest network access is not fully restricted. Emulator success does not prove Force Stop recovery on a user's device.

See phases/README.md, phases/REPOSITORY-STATE-AUDIT-2026-11-30-AR.md, and phases/PHASE-14F-AGENTS-COMMANDS-HOOKS-IMPLEMENTATION-STATUS-AR.md.
