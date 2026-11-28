# Phase 14E — Implementation Status & CI Evidence

**تاريخ المزامنة:** 28 نوفمبر 2026  
**المستودع:** `m5ham3ds/KELIVO`  
**الفرع:** `main`  
**آخر CI مكتمل موثق:** [#233](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429) على commit `9d266e333455182c6556516e0ddf30b39268c1ca`  
**الحالة:** Phase 14E مقبولة بالكامل بعد اجتياز Registry/Toolsets وprovider parity وconversation binding وبوابات Android.

## 1. خط الأساس والبوابات السابقة

- Phase 14A: مقبولة عبر CI #162.
- Phase 14B: مقبولة عبر CI #164.
- Phase 14C: مقبولة بالكامل عبر CI #199، بما فيها MRTR و`subscriptions/listen`.
- Phase 14D: مقبولة بالكامل عبر CI #204؛ تضمنت اختبار Skill-owned MCP STDIO الحقيقي والحالات العدائية.
- لا تُعاد هذه المراحل إلا إذا غيّر تعديل لاحق عقداً مشتركاً يخصها.

## 2. Phase 14E.1 — Registry foundation

اجتازت الاختبارات المخصصة في [CI #206](https://github.com/m5ham3ds/KELIVO/actions/runs/45915687173) على commit `05fadf6db2371a68bfa02869dc2efc6f84543d03`.

التغطية شملت Registry وToolsets، تعارض الأسماء عبر namespaces، direct/deferred/hidden exposure، التحميل المؤجل وإخفاء schema قبل الحاجة، حدود عدد الأدوات وحجم schema والمخرجات، تجميد التعريفات، الإلغاء وفحوص مسارات MCP القائمة.

## 3. Phase 14E.2 — Turn-scoped conversation integration

بدأ تكامل جلسة Registry مع دورة توليد المحادثة على commit `a3994d346944bc3b778bee2e5207d0b4fd6ed53c`، لكنه تعثر في CI #207 عند Flutter Analyze بسبب fixture اختبار لا يمرر الوسيط الإلزامي `toolRegistrySession` إلى `UnprocessedRequestContext`.

أصلح commit `77736b783d55752a35a3aeb3b66b6b6dce7e87f1` الاختبار بإضافة جلسة Registry للـfixture في `test/features/home/services/workspace_prompt_test.dart`. لم يتطلب التصحيح إنشاء dispatcher أو approval gateway موازٍ، وبقي التنفيذ والموافقة في مسار KELIVO الأصلي.

اجتازت خطوة `phase14e_tool_registry_tests` في CI #208، وشغّلت الملفات التالية:

- `test/core/services/tools/tool_registry_test.dart`
- `test/core/services/tools/built_in_tool_catalog_test.dart`
- `test/core/services/mcp/mcp_tool_service_test.dart`
- `test/features/home/services/tool_handler_service_test.dart`
- `test/features/home/services/message_generation_protocol_test.dart`
- `test/core/services/api/generation/tool_loop_runner_test.dart`

تثبت هذه البوابة تكامل الجلسة والـGateway مع اختبارات Registry وTool Handler وMCP ودورة طلبات الأدوات. لا تثبت إكمال كل متطلبات Toolsets/Deferred exposure في Phase 14E.

## 4. CI #208 — نتيجة البناء الشاملة

[GitHub Actions #208](https://github.com/m5ham3ds/KELIVO/actions/runs/45926843283) اكتمل بنجاح على `main` commit `77736b783d55752a35a3aeb3b66b6b6dce7e87f1`.

**وظيفة البناء:**
- Android-only audit وRelease hardening: نجاح.
- Flutter 3.47.6 dependency resolution وArabic parity وgen-l10n: نجاح.
- Flutter Analyze: نجاح.
- Environment lifecycle: نجاح.
- Phase 14A: نجاح (34 اختباراً).
- Phase 14B: نجاح (9 اختبارات).
- Phase 14E.2 Registry gateway: نجاح.
- Gemini/OAuth وPhase 14C.4: نجاح.
- Phase 13Q/14D real STDIO: نجاح.
- الحزم المحلية الخمس: نجاح.
- Android JVM/Robolectric: نجاح.
- Phase 13P Android Emulator E2E: نجاح.
- APK ARM64 وABI/SHA-256 ورفع Artifact: نجاح.

**وظيفة التقرير:** تنزيل السجلات، توليد تقرير Markdown ورفعه: نجاح.

## 5. APK المعتمد من CI #208

- الاسم: `Kelivo-Android-arm64-v8a-release.apk`.
- الحجم: 41,943,583 bytes.
- ABI: `arm64-v8a` فقط.
- SHA-256: `29fa1b9db0223dd0b9c6d8f170af3b86f6d44f2f5dd88a992843bd09f907f6fa`.
- APK Artifact ID: `15167472926`.
- Build report Artifact ID: `15167378117`.
- Raw diagnostics Artifact ID: `15167717401`.

الأدلة:
- [CI #208](https://github.com/m5ham3ds/KELIVO/actions/runs/45926843283)
- [APK ARM64](https://github.com/m5ham3ds/KELIVO/actions/runs/45926843283/artifacts/15167472926)
- [Build report](https://github.com/m5ham3ds/KELIVO/actions/runs/45926843283/artifacts/15167378117)
- [Raw diagnostics](https://github.com/m5ham3ds/KELIVO/actions/runs/45926843283/artifacts/15167717401)

## 6. حدود الإثبات

- الـworkflow لا يشغّل كامل Flutter root unit/widget suite.
- لا يشغّل جميع اختبارات Phases 13E–13O التاريخية؛ Analyze لا يعوضها.
- Android Emulator لا يثبت Force Stop على هاتف فعلي.
- APK CI يستخدم debug signing fallback عند غياب `android/key.properties`، ولا يمثل توقيع متجر.
- لا يثبت نجاح #208 أن جميع Toolsets الفعلية قد صُنفت أو أن كل أدوات التطبيق اختبرت parity مع كل مزود.

## 7. CI #227 — assistant-level Toolsets (مقبولة لهذه الشريحة)

[GitHub Actions #227](https://github.com/m5ham3ds/KELIVO/actions/runs/46109278842) اكتمل بنجاح على commit `fc5f432b9f9251cd86b8d78fe4ae5860946b3434`، مع 42/42 خطوة ناجحة ودون فشل.

- أضيف `Assistant.toolsetIds`؛ القيمة null تحفظ التوافق القديم وتُبقي كل المجموعات المتاحة.
- أضيفت سياسة اختيار تُبقي `core` دائماً وتتجاهل المعرفات القديمة.
- أضيفت مفاتيح اختيار عربية/إنجليزية في Local Tools مع الحفظ وإعادة الضبط.
- نسخ المساعد يحفظ إعداد Toolsets ضمن خيارات نسخ الأدوات.
- اختبارات النموذج والنسخ والواجهة وRegistry اجتازت Phase 14E gate.
- Android JVM/Robolectric ومحاكي Phase 13P وبناء ARM64 ورفع APK: نجاح.

**APK #227**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: 41,953,323 bytes.
- SHA-256: `c09153eeeffe4e59c8ff37dd8999cdab2fea70b0cd4e5e301ce90a46ed662c46`.
- Artifact ID: `15249920264`.

## 8. Conversation-scoped Toolset binding — مقبولة عبر CI #233

أضيف عقد `ToolsetBinding` إلى `Conversation.extras` ويُطبّق على جلسة Registry نفسها:

- غياب المفتاح أو القيمة `null` يرث اختيار المساعد.
- القائمة الفارغة تعني core-only.
- القائمة المحددة تُقاطع مع اختيار المساعد ومع Toolsets المتاحة في turn الحالي.
- القيمة النصية غير الصالحة والقائمة المختلطة تفشلان مغلقاً إلى قائمة فارغة؛ لا يحدث fallback إلى صلاحيات أوسع للمساعد.
- أضيف اختباران للحالتين غير الصالحتين، مع اختبارات الوراثة والقائمة الفارغة والاختيارات الصالحة.
- اختبارات ToolHandler وworkspace gating وprovider parity اجتازت البوابة المجمعة.

## 9. CI #233 — القبول النهائي لـPhase 14E

[GitHub Actions #233](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429) اكتمل بنجاح على `main` commit `9d266e333455182c6556516e0ddf30b39268c1ca`.

**الوظائف والبوابات:**
- وظيفة Android audit/build: 42/42 خطوة ناجحة.
- وظيفة جمع السجلات وإنشاء التقرير: 9/9 خطوات ناجحة.
- Android-only audit وFlutter Analyze وArabic parity وgen-l10n: نجاح.
- Environment lifecycle وPhase 14A و14B و14E Tool Registry/Toolsets/Deferred/provider parity: نجاح.
- Gemini/OAuth و14C.4 Remote Skills و13Q/14D real STDIO والحزم المحلية: نجاح.
- Android JVM/Robolectric: `BUILD SUCCESSFUL`.
- Phase 13P Android Emulator E2E: جميع اختبارات التكامل ناجحة.
- ARM64 APK build وABI verification وSHA-256 ورفع artifact: نجاح.
- لا توجد خطوات فاشلة في أي من الوظيفتين.

**APK — CI #233**
- الحجم الفعلي: 41,951,527 bytes.
- ABI: `arm64-v8a` فقط.
- SHA-256: `37bfb347c75d7298bca4f872d4affcfe1970a80473a8d21e67602ca4448dee3c`.
- APK Artifact ID: `15278179763`.
- Build report Artifact ID: `15277899411`.
- Raw diagnostics Artifact ID: `15279065608`.
- [APK ARM64](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429/artifacts/15278179763).
- [Build report](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429/artifacts/15277899411).
- [Raw diagnostics](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429/artifacts/15279065608).

## 10. حدود الإثبات والقرار

- الـworkflow لا يشغّل كامل Flutter root unit/widget suite ولا جميع runners التاريخية لـ13E–13O.
- Android Emulator لا يثبت Force Stop على هاتف فعلي أو عزل PRoot على مستوى Kernel.
- APK CI يستخدم debug signing fallback عند غياب `android/key.properties`، ولا يمثل توقيع متجر.
- مشكلة تثبيت APK فوق النسخة القديمة بسبب ثبات شهادة التوقيع تبقى مانع إصدار مستقلاً في `ANDROID-APK-IN-PLACE-UPDATE-FAILURE-REPORT-AR.md`.
- لا نعتبر فحص Markdown تنفيذاً لوكيل أو Command. جميع ملفات Agent/Command ما زالت inspect-only.

**قرار التسلسل:** Phase 14E مقبولة ويمكن بدء Phase 14F. لم يبدأ تنفيذ Agent executor أو Hooks بعد.
