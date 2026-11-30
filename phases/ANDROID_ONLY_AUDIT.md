# Android-only source audit

المستودع المستهدف Android فقط. PRoot هو Linux userland داخل Android، وليس Linux desktop runner أو Kernel Sandbox. لا توجد أهداف إصدار أصلية مدعومة لـiOS أو Windows أو macOS أو Linux المكتبي أو Web.

## جرد الشجرة الحالي — 30 نوفمبر 2026

- رأس التدقيق: main commit 98d47639f6300ce84ddf8271023c311350734922.
- Git tree: **4,910 entries**؛ **4,274 blobs/files** و**636 trees/directories**. لم تكن استجابة الجرد مقتطعة.
- phases/: **98 ملفاً**: 96 Markdown، وملف JSON واحد، وملف YAML واحد.
- ملف PHASE-14-REPOSITORY-TREE-MANIFEST-2026-11-24.json يظل لقطة تاريخية عند commit 24 نوفمبر ولا يمثل الشجرة الحالية.
- تقرير التدقيق التفصيلي: [REPOSITORY-STATE-AUDIT-2026-11-30-AR.md](REPOSITORY-STATE-AUDIT-2026-11-30-AR.md).

## ABI

قد يحوي أرشيف PRoot المصدر مكتبات ARMv7 وARM64 وx86_64. APK الإنتاج يجب أن يحتوي arm64-v8a فقط؛ x86_64 محصور في اختبار المحاكي المؤقت. يتحقق package_android_apk.sh من محتويات APK الفعلية.

## بوابات CI النشطة

Android-only/Release-hardening audit، Flutter 3.47.6 dependencies، Arabic localization parity وgen-l10n، Flutter Analyze، Environment lifecycle، Phase 14A و14B و14F Agent/Command descriptor parser و14E Tool Registry، Gemini/OAuth، Phase 14C.4 Remote Skills، Phase 13Q/14D real STDIO، خمس حزم محلية، Android JVM/Robolectric، Phase 13P Android Emulator E2E، ARM64 APK + ABI check + SHA-256، ونشر تقرير Markdown.

## أحدث فحص مؤكد — CI #241

- [GitHub Actions #241](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088) على commit 98d47639f6300ce84ddf8271023c311350734922.
- Android audit/build: 43/43 خطوة ناجحة؛ report job: 9/9 خطوات ناجحة.
- Flutter Analyze وPhase 14F parser (15 اختباراً) وAndroid JVM/Robolectric وPhase 13P Emulator: نجاح.
- Android ARM64 APK: 41,976,379 bytes؛ ABI arm64-v8a؛ SHA-256 267724cdc8e15fbadd8b03fc1324f70f6c808b94841d4e401abbd60f1c899c0e.
- APK Artifact 15314044514؛ report 15315101339؛ raw logs 15314886782.

## ما لا يشغله المسار الحالي

- كامل Flutter root unit/widget suite.
- كل المجموعات التاريخية المركزة لـPhase 13E–13O.
- اختبار runtime متخصص لـAgentExecutor/Handoff؛ خطوة 14F في #241 تختبر Parser/Plugin inventory فقط.
- اختبار Force Stop على هاتف المستخدم أو تحقق دورة حياة كاملة على الجهاز.

التحليل الساكن ليس بديلاً عن تشغيل الاختبارات. ونجاح Android Emulator لا يثبت Force Stop على هاتف فعلي.

## حدود الإصدار والأمان

- غياب android/key.properties يؤدي إلى debug signing fallback في CI Release APK؛ لذلك لا يعد APK توقيع متجر أو دليلاً على تحديث نسخة مثبتة.
- مشكلة اختلاف شهادة التوقيع بين APK #211 و#217 ما زالت Release Blocker؛ لم يثبت adb install -r على APKين متتاليين بمفتاح ثابت.
- PRoot ليس Kernel sandbox؛ RootFS مشترك وقابل للكتابة، والشبكة غير مقيدة بالكامل.
- موافقة التطبيق ليست عزلاً يفرضه نظام التشغيل.
- اكتشاف MCP أو API أو Workflow لا يعني الاتصال أو التنفيذ.
