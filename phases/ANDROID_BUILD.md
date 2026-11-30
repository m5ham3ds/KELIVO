# Android-only build and CI

This repository targets Android only. iOS, Windows, Linux desktop, macOS and Web runner projects/native payloads have been removed. Flutter/Dart shared code and the Linux PRoot userland remain.

## Automatic GitHub Actions

.github/workflows/android-build.yml runs automatically on push and pull-request events. The project's authorized development target is main; no parallel phase branches should be created.

Automatic runs use Release. Manual dispatch remains available for Debug or Release.

## Artifacts

- Kelivo-Android-arm64-v8a-*: ARM64 APK plus SHA-256, uploaded only after successful checks/build.
- Kelivo-Build-Report-*: Markdown report, full build log when available, per-stage logs and metadata.
- Kelivo-Build-Report-Raw-*: raw diagnostics and stage metadata.

## Current pipeline

1. Checkout and Android-only/ARM64/PRoot audit.
2. Java/Flutter setup and toolchain capture.
3. Dependency resolution and Linux host dependencies for native-asset hooks.
4. Arabic localization parity and generation.
5. Analyze all production lib, test and integration_test sources.
6. Environment lifecycle regressions.
7. Phase 14A and 14B focused tests.
8. Phase 14F read-only Plugin Agent/Command Frontmatter parser and Plugin inventory tests.
9. Phase 14E Tool Registry/Toolsets/deferred loading and provider parity.
10. Gemini/OAuth, Phase 14C.4 Remote Skills and Phase 13Q/14D real STDIO.
11. Five vendored local-package test suites.
12. Complete Android JVM/Robolectric suite and Phase 13P Android Emulator E2E.
13. ARM64 APK build, archive ABI inspection, SHA-256 and artifact upload.
14. Separate report job downloads logs, creates Markdown and uploads report/raw diagnostics.

## Test scope

The workflow does not run the complete root Flutter unit/widget suite or every historical focused suite for Phases 13E–13O. It also does not run a dedicated AgentExecutor/Handoff runtime test yet. Static analysis is not a substitute for those tests. Android Emulator success does not prove Force Stop recovery on a user's phone.

Toolchain: Flutter 3.47.6, Java 21, Gradle 8.14, Android NDK 28.2.13676358 and CMake 3.22.1.

## Latest verified run — CI #241

Run: https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088
Commit: 98d47639f6300ce84ddf8271023c311350734922
Android audit/build job: 43/43 successful steps. Report job: 9/9 successful steps.
APK: 41,976,379 bytes; arm64-v8a only; SHA-256 267724cdc8e15fbadd8b03fc1324f70f6c808b94841d4e401abbd60f1c899c0e.
APK Artifact: 15314044514; Build report: 15315101339; raw diagnostics: 15314886782.

The dedicated Phase 14F parser gate passed 15 tests. It did not execute AgentExecutor/Handoff runtime behavior.

## Release signing limitation

Without android/key.properties, Release builds use the debug signing key. This is a test artifact, not a Play Store signing credential. The confirmed APK in-place update blocker remains open until a stable signing key and a successful upgrade test with adb install -r are demonstrated.
