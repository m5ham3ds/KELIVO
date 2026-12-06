# KELIVO — تقرير أتمتة البناء

## الأحداث

يعمل workflow تلقائياً عند push إلى الفروع، وفتح/تحديث Pull Request، وكذلك عند التشغيل اليدوي. هدف التطوير المعتمد للمشروع هو main فقط وفق سياسة الفروع.

## تسلسل الـPipeline الحالي

1. Checkout وتهيئة تقرير البناء.
2. Android-only audit وRelease-hardening audit.
3. إعداد Flutter 3.47.6 وحل اعتماديات التطبيق، وتجهيز Linux GTK/GLib للـnative-asset hooks.
4. Arabic ARB parity ثم flutter gen-l10n.
5. Flutter Analyze على lib/ وtest/ وintegration_test/.
6. Environment install lifecycle regressions.
7. Phase 14A progressive Skill discovery.
8. Phase 14B Plugin manifest/component registry.
9. Phase 14F: Plugin Agent/Command descriptors وStructured Handoff وPlugin inventory وAgentExecutor runtime وHook Registry وHook Manifest؛ ستة ملفات اختبار متخصصة.
10. Phase 14E Tool Registry/Toolsets/deferred-loading وToolHandler/Provider compatibility regressions.
11. Gemini schema وProvider OAuth، وPhase 14C.4 pinned Remote Skills.
12. Skill-owned MCP lifecycle وPhase 14D real Linux STDIO child-process tests.
13. اختبارات الحزم المحلية الخمس: mcp_client وdownsize وflutter_math_fork وmarkstream وterminal_view.
14. Java 21 وGradle 8.14 وNDK 28.2.13676358 وCMake 3.22.1.
15. Android JVM/Robolectric suite.
16. أربعة Android Emulator integration files، ومنها Phase 13P Skill lifecycle.
17. Build-mode Android plugin registrant preparation.
18. ARM64 APK build، actual ABI verification، SHA-256 وArtifact upload.
19. Report job منفصل يجمع logs وMetadata وينشر Markdown report وraw diagnostics.

## ما لا يشغله هذا الـworkflow

- كامل root Flutter unit/widget suite.
- كل runners التاريخية المركزة لـPhase 13E–13O.
- كامل Flutter root unit/widget suite، وجميع runners التاريخية 13E–13O.
- Force Stop على هاتف المستخدم أو إثبات عزل PRoot على مستوى Kernel.
- Force Stop على هاتف المستخدم أو تحقق دورة حياة الجهاز الفعلي.

أعداد التحذيرات/الأخطاء التي تعتمد على Regex هي matches نصية وليست عدد بوابات فاشلة؛ المرجع هو conclusion لكل GitHub Actions step مع قراءة السجل الأصلي.

## أحدث تشغيل ناجح — CI #266

[CI #266](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409) على `main` commit `7a4d00da53470c05af663b3138ea985706f22b69` اكتمل بنجاح.

- Android audit/build: 75/75 خطوة ناجحة.
- Report job: 15/15 خطوة ناجحة.
- Flutter Analyze بلا أخطاء أو تحذيرات Analyzer.
- Phase 14F: 56 اختباراً عبر ستة ملفات، بما فيها AgentExecutor runtime وHook Registry وHook Manifest.
- Environment lifecycle و14A و14B و14E وGemini/OAuth و14C.4 و13Q/14D real STDIO والحزم المحلية: نجاح.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 3m 32s`.
- Phase 13P Android Emulator E2E: نجاح.
- ARM64 APK وABI verification وSHA-256 ورفع Artifact وتوليد تقرير Markdown: نجاح.

**APK:** 41,987,031 bytes؛ arm64-v8a فقط؛ SHA-256 `3c7c32800ce58b4fdcee439275b0a52e492da43ab945088625cc7d4cc40a4bbd`.
- APK Artifact ID: 15954069380.
- Build report Artifact ID: 15955241095.
- [APK](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15954069380) · [Build report](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15955241095).

**حالة Phase 14F:** Hooks registry وAgent lifecycle dispatch صارا موجودين واختُبرا؛ لكن Hook manifest-to-registry adapter وPlugin Commands وAgent progress UI وArtifact Ledger وHandoff reload acceptance ما زالت مفتوحة. لا تبدأ 14G قبل قبول 14F.

**قيد التوقيع:** Release APK يستخدم debug signing fallback عند غياب `android/key.properties`; مشكلة التحديث فوق نسخة مثبّتة بسبب اختلاف شهادة التوقيع ما زالت Release Blocker.
