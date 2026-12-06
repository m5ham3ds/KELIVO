# Android-only source audit

المستودع المستهدف Android فقط. PRoot هو Linux userland داخل Android، وليس Linux desktop runner أو Kernel Sandbox. لا توجد أهداف إصدار أصلية مدعومة لـiOS أو Windows أو macOS أو Linux المكتبي أو Web.

## جرد الشجرة الحالي — 6 ديسمبر 2026

- رأس المراجعة: main commit `7a4d00da53470c05af663b3138ea985706f22b69`.
- Git tree recursive audit: 100 ملفاً ضمن `phases/`؛ 98 Markdown وملف JSON واحد وملف YAML واحد، والاستجابة غير مقتطعة.
- ملف PHASE-14-REPOSITORY-TREE-MANIFEST-2026-11-24.json يظل لقطة تاريخية عند commit 24 نوفمبر ولا يمثل الشجرة الحالية.
- تقرير التدقيق التفصيلي: [REPOSITORY-STATE-AUDIT-2026-11-30-AR.md](REPOSITORY-STATE-AUDIT-2026-11-30-AR.md).

## ABI

قد يحوي أرشيف PRoot المصدر مكتبات ARMv7 وARM64 وx86_64. APK الإنتاج يجب أن يحتوي arm64-v8a فقط؛ x86_64 محصور في اختبار المحاكي المؤقت. يتحقق package_android_apk.sh من محتويات APK الفعلية.

## بوابات CI النشطة

Android-only/Release-hardening audit، Flutter 3.47.6 dependencies، Arabic localization parity وgen-l10n، Flutter Analyze، Environment lifecycle، Phase 14A و14B و14E Tool Registry، Phase 14F descriptors/Handoff/AgentExecutor runtime/Hook Registry/Hook Manifest، Gemini/OAuth، Phase 14C.4 Remote Skills، Phase 13Q/14D real STDIO، خمس حزم محلية، Android JVM/Robolectric، Phase 13P Android Emulator E2E، ARM64 APK + ABI check + SHA-256، ونشر تقرير Markdown.

## أحدث فحص مؤكد — CI #266

- [GitHub Actions #266](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409) على commit `7a4d00da53470c05af663b3138ea985706f22b69`.
- Android audit/build: 75/75 خطوة ناجحة؛ Report job: 15/15 خطوة ناجحة.
- Flutter Analyze بلا أخطاء أو تحذيرات Analyzer.
- Phase 14F: 56 اختباراً، تشمل AgentExecutor runtime وHook Registry وHook Manifest.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 3m 32s`.
- Phase 13P Android Emulator E2E: نجاح.
- Android ARM64 APK: 41,987,031 bytes؛ ABI arm64-v8a؛ SHA-256 `3c7c32800ce58b4fdcee439275b0a52e492da43ab945088625cc7d4cc40a4bbd`.
- APK Artifact 15954069380؛ report 15955241095.

## ما لا يشغله المسار الحالي

- كامل Flutter root unit/widget suite.
- كل المجموعات التاريخية المركزة لـPhase 13E–13O.
- لا يشغّل كامل Flutter root unit/widget suite ولا جميع runners التاريخية 13E–13O.
- اختبار Force Stop على هاتف المستخدم أو تحقق دورة حياة كاملة على الجهاز.

التحليل الساكن ليس بديلاً عن تشغيل الاختبارات. ونجاح Android Emulator لا يثبت Force Stop على هاتف فعلي.

## حدود الإصدار والأمان

- غياب android/key.properties يؤدي إلى debug signing fallback في CI Release APK؛ لذلك لا يعد APK توقيع متجر أو دليلاً على تحديث نسخة مثبتة.
- مشكلة اختلاف شهادة التوقيع بين APK #211 و#217 ما زالت Release Blocker؛ لم يثبت adb install -r على APKين متتاليين بمفتاح ثابت.
- PRoot ليس Kernel sandbox؛ RootFS مشترك وقابل للكتابة، والشبكة غير مقيدة بالكامل.
- موافقة التطبيق ليست عزلاً يفرضه نظام التشغيل.
- اكتشاف MCP أو API أو Workflow لا يعني الاتصال أو التنفيذ.
