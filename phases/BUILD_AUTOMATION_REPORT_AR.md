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
9. Phase 14F: Plugin Agent/Command Frontmatter parser وPlugin inventory؛ اختبار plugin_prompt_descriptor_test.dart مع plugin_manifest_service_test.dart.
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
- AgentExecutor/Handoff runtime tests المتخصصة؛ Phase 14F الحالية تختبر Parser/Plugin inventory فقط.
- Force Stop على هاتف المستخدم أو تحقق دورة حياة الجهاز الفعلي.

أعداد التحذيرات/الأخطاء التي تعتمد على Regex هي matches نصية وليست عدد بوابات فاشلة؛ المرجع هو conclusion لكل GitHub Actions step مع قراءة السجل الأصلي.

## آخر تشغيل ناجح — CI #241

[CI #241](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088) على main commit 98d47639f6300ce84ddf8271023c311350734922 اكتمل بنجاح.

- Android audit/build: 43/43 خطوة ناجحة.
- Report job: 9/9 خطوات ناجحة.
- Flutter Analyze، Environment lifecycle، 14A، 14B، 14F parser، 14E، Gemini/OAuth، 14C.4، 13Q/14D real STDIO، الحزم المحلية: نجاح.
- Android JVM/Robolectric: نجاح.
- Phase 13P Android Emulator E2E: نجاح.
- Android ARM64 build وABI verification وSHA-256 ورفع Artifact: نجاح.
- Markdown report وraw diagnostics: نجاح.

**APK:** 41,976,379 bytes؛ arm64-v8a فقط؛ SHA-256 267724cdc8e15fbadd8b03fc1324f70f6c808b94841d4e401abbd60f1c899c0e.
- APK Artifact ID: 15314044514.
- Build report Artifact ID: 15315101339.
- Raw diagnostics Artifact ID: 15314886782.

**حالة Phase 14:** 14A–14D و14E مقبولة. 14F مستمرة؛ 15 اختباراً لطبقة Parser/Plugin inventory نجحت في #241، لكن لم يجر اختبار Agent runtime متخصص. لا تبدأ 14G قبل قبول 14F.

**قيد التوقيع:** Release APK يستخدم debug signing fallback عند غياب android/key.properties. مشكلة التحديث فوق نسخة مثبّتة بسبب اختلاف شهادة التوقيع ما زالت مفتوحة في ANDROID-APK-IN-PLACE-UPDATE-FAILURE-REPORT-AR.md.
