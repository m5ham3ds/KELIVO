# KELIVO — فهرس المراحل والحالة

الحالة المرجعية على `main` بعد CI #314 هي **Phase 14G — Generic HTTP/API Connectors & Skill Workflows**: 14G.1 و14G.2 مقبولتان؛ و14G.3 (Tool Registry/Parent Gateway) قيد التحقق عبر CI #315. الأداة تظهر كـToolset مستقل في إعدادات المساعد، وتتطلب موافقة يدوية لكل تغيير Lifecycle ولكل HTTP request حتى في Full Access.

## أحدث تحقق ناجح — CI #309، 12 ديسمبر 2026

[CI #309](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555) اكتمل بنجاح على `main` عند الالتزام `9034ec84609496aeac679f7ff11792f13fbdb453`. نجحت بوابات Flutter Analyze وEnvironment وPhase 14A/14B/14E/14F وGemini/OAuth وRemote Skills 14C.4 وMCP/STDIO/14D والحزم المحلية وAndroid JVM/Robolectric وPhase 13P Emulator وبناء ARM64 وSHA-256 ورفع Artifacts.

- Phase 14F أُغلقت رسمياً. نجاح Hook Command وAgent/Parent Gateway واختبار حدود التفويض المتداخل تحقق في #309.
- Android ARM64 APK: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **42,072,375 bytes**؛ ABI `arm64-v8a` فقط.
- SHA-256: `c0768b186edbe9cbec052f45bdafce49f522845d8510773b7862aa3e909b9fcc`.
- [APK Artifact 16643214195](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643214195) · [Build report 16643616301](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643616301) · [Raw diagnostics 16643821344](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643821344).

**حدود الإصدار:** نجاح APK CI لا يثبت توقيع تحديث دائم أو الترقية فوق نسخة مثبتة عند غياب `android/key.properties`. كما أن workflow لا يشغل كامل Flutter root suite ولا كل runners التاريخية 13E–13O.



## سجل تحقق سابق — CI #286، 9 ديسمبر 2026

[CI #286](https://github.com/m5ham3ds/KELIVO/actions/runs/48206161606) اكتمل بنجاح على الالتزام `4a2a026bb84ef6d73cf2c2a18d27bcca154b07e3` في `main`، واجتازت الوظيفتان جميع خطواتهما.

- Flutter Analyze وتكافؤ العربية وتوليد ملفات الترجمة: نجاح.
- Environment install lifecycle regression: نجاح، بما فيه الإلغاء أثناء استخراج RootFS والاحتفاظ بصورة النظام السابقة وتنظيف staging.
- Phase 14A و14B و14E و14F descriptor/runtime، Gemini/OAuth، Remote Skills 14C.4، وSkill-owned MCP/STDIO/14D: نجاح.
- اختبارات الحزم المحلية: نجاح.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 5m 17s`.
- Phase 13P Android Emulator E2E: نجاح.
- Android ARM64 APK build وABI verification وSHA-256 ورفع Artifact: نجاح.
- Phase 14F: **83 اختباراً عبر 12 ملفاً** اجتازت في هذا التشغيل. هذا تحقق regression وليس قرار قبول نهائياً للمرحلة.

**APK — CI #286**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم الفعلي: **42,037,063 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `70944d8fd117dbd15527d7b49a1270f3bec46533c0ed5857cecd9e8da0bd580d`.
- APK Artifact ID: `16238788109`؛ [تنزيل APK](https://github.com/m5ham3ds/KELIVO/actions/runs/48206161606/artifacts/16238788109).
- Build report Artifact ID: `16240006106`؛ [تقرير البناء](https://github.com/m5ham3ds/KELIVO/actions/runs/48206161606/artifacts/16240006106).
- Raw diagnostics Artifact ID: `16239677475`؛ [السجلات الخام](https://github.com/m5ham3ds/KELIVO/actions/runs/48206161606/artifacts/16239677475).

**حدود القبول:** CI #286 يثبت نجاح اختبار المحاكي وRobolectric، لكنه لا يثبت تجربة الإلغاء أو الاستمرار بعد إزالة التطبيق من Recents أو Force Stop على هاتف فعلي. يبقى هذا الاختبار مطلوباً لإغلاق قبول الجهاز في Phase 13R. كما أن شهادة توقيع APK الثابتة ومشكلة التحديث فوق نسخة مثبتة تبقيان مانع إصدار مستقلاً. Phase 14F ما زالت مفتوحة؛ لا تبدأ 14G قبل قبولها.

## سجل تاريخي — CI #281، 7 ديسمبر 2026

[CI #281](https://github.com/m5ham3ds/KELIVO/actions/runs/47863867905) اكتمل بنجاح على `main` عند الالتزام `2ab442738af2eb7071097c965e9a84f0ac5ad492`.

- الوظيفتان: Android audit/build وجمع السجلات/تقرير Markdown؛ كل خطواتهما المنفذة ناجحة.
- Flutter Analyze، Android-only audit، التوطين، Environment lifecycle، و14A/14B/14E: نجاح.
- Phase 14F: **76 اختباراً ناجحاً عبر 11 ملفاً**، بما فيها اختبار Handoff ToolCall persistence/SQLite reload.
- Gemini/OAuth و14C.4 وMCP/STDIO و14D والحزم المحلية: نجاح.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 5m 13s`.
- Phase 13P Android Emulator E2E: نجاح.
- APK: 42,027,975 bytes؛ ABI `arm64-v8a` فقط؛ SHA-256 `0d5a0339350253ffcf2d07060c1993fb281551a4d1770dd274704e43f74b7a47`.
- APK Artifact: `16081139220`؛ Build report: `16082471540`؛ Raw logs: `16080578602`.
- [APK](https://github.com/m5ham3ds/KELIVO/actions/runs/47863867905/artifacts/16081139220) · [Report](https://github.com/m5ham3ds/KELIVO/actions/runs/47863867905/artifacts/16082471540) · [Raw logs](https://github.com/m5ham3ds/KELIVO/actions/runs/47863867905/artifacts/16080578602).

**الإصلاحات:** #279 توقف عند nullable String في `chat_message_widget.dart` وأُصلح في `594803c1`. #280 كشف تكرار رسالة الرفض وتوقعاً غير مطابق للنص المركب لحالة التشغيل؛ أُصلحا في `2ab4427`. نجح #281 بعد الإصلاحين. التفاصيل في تقرير CI #278–#281.

**حدود القبول:** Handoff persistence اجتاز الاختبار لكنه لا يثبت Artifact Ledger. Phase 14F ما زالت مفتوحة، ولا يبدأ 14G قبل Plugin Commands وHook runtime وArtifact Ledger وAgent progress واختبارات الصلاحيات. مانع شهادة توقيع Release والتحديث فوق نسخة مثبتة مستقل وما زال مفتوحاً.

## مشكلة تحديث APK فوق النسخة المثبتة — مانع إصدار حرج

تم تأكيد اختلاف شهادة التوقيع بين APK #211 وAPK #217؛ السبب أن Release يعود إلى مفتاح Debug عند غياب `android/key.properties`، بينما لا يضمن CI مفتاحاً ثابتاً. لذلك لا يُقبل APK كتحديث فوق النسخة المثبتة حتى يُنفّذ التوقيع الدائم واختبار الترقية دون إزالة التطبيق.

- **التقرير الملزم:** [ANDROID-APK-IN-PLACE-UPDATE-FAILURE-REPORT-AR.md](ANDROID-APK-IN-PLACE-UPDATE-FAILURE-REPORT-AR.md)
- **الحالة:** السبب مؤكد؛ الإصلاح لم يُنفّذ بعد؛ جميع معايير القبول في التقرير مطلوبة قبل إغلاق المشكلة.

## تحقق سابق — CI #266

[GitHub Actions #266](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409) اكتمل بنجاح على `main` عند الالتزام `7a4d00da53470c05af663b3138ea985706f22b69` في 5 ديسمبر 2026.

- وظيفة Android audit/build: **75/75 خطوة ناجحة**.
- وظيفة جمع السجلات وتوليد التقرير: **15/15 خطوة ناجحة**.
- Flutter Analyze بلا أخطاء أو تحذيرات Analyzer.
- Phase 14F: **56 اختباراً ناجحاً** عبر ستة ملفات تشمل AgentExecutor runtime وHook Registry وHook Manifest.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 3m 32s`.
- Phase 13P Android Emulator E2E: نجاح.
- Android ARM64 Release APK، وفحص ABI الفعلي، وSHA-256، ورفع Artifact: نجاح.

**APK — CI #266**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم الفعلي: **41,987,031 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `3c7c32800ce58b4fdcee439275b0a52e492da43ab945088625cc7d4cc40a4bbd`.
- APK Artifact ID: `15954069380`.
- Build report Artifact ID: `15955241095`.
- [APK ARM64](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15954069380).
- [Build report والسجلات](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15955241095).

**حدود القبول:** #266 لا يشغل كامل Flutter root unit/widget suite ولا جميع runners التاريخية 13E–13O. نجاحه لا يثبت Force Stop على هاتف فعلي، ولا يحل مانع اختلاف شهادة التوقيع/تحديث APK فوق نسخة مثبتة. لذلك لا يساوي نجاح البناء قبول Phase 14F أو الجاهزية للنشر كتحديث.

## سجل بناء سابق — CI #247

[GitHub Actions #247](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049) اكتمل بنجاح على `main` عند الالتزام الكامل `79ba6507ff7d996e8d09e30c33534896cd439f15`. وفق تقرير البناء المؤرخ **30 نوفمبر 2026**:

- خطوات خط الأنابيب الأساسية: **37/37 ناجحة**، وجميع خطوات الإعداد والتنظيف اللاحقة ناجحة.
- وظيفة جمع السجلات ونشر التقرير اكتملت بنجاح.
- Flutter Analyze، فحوص Android-only والتوطين العربي، Environment lifecycle، وPhase 14A/14B/14E/14F: نجاح.
- اختبارات Gemini/OAuth وRemote Skills 14C.4 وMCP/STDIO 13Q/14D: نجاح.
- اختبارات Android JVM/Robolectric وPhase 13P على المحاكي: نجاح.
- ARM64 Release APK وABI verification وSHA-256 ورفع الـArtifact: نجاح.
- لم تسجل وظائف التشغيل أي خطوة فاشلة.

**بوابة Phase 14F في CI #247:** نجحت **27 حالة** عبر ملفات Plugin Prompt Descriptor وAgent Handoff وPlugin Manifest. يتضمن ذلك 12 اختباراً لعقد Handoff (التسلسل وفك التسلسل، حالات النتيجة، سلامة digest وحدود الحجم ومراجع Artifacts)، و6 حالات للـAgent/Command descriptors، و9 حالات لفهرس Plugin.

**APK — CI #247**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم الفعلي: **41,976,783 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `f5004b0c2853a59371afb54bae00f5aa26d286d10521bb07e57c45aa2567ed23`.
- APK Artifact ID: `15422942162`.
- Build report Artifact ID: `15423361783`.
- [APK ARM64](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049/artifacts/15422942162).
- [Build report والسجلات الخام](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049/artifacts/15423361783).

**قرار القبول:** نجاح CI #247 يثبت نجاح البوابات التي شغّلها، لكنه لا يغلق Phase 14F. لا يزال التشغيل المباشر لـ`AgentExecutor.execute` غير مغطى باختبارات runtime مستقلة؛ كما أن Hooks وPlugin Commands وواجهة تقدم Agent وربط Artifact Ledger لم تكتمل. لذلك تبقى 14F نشطة، ولا يبدأ 14G قبل قبولها. تفاصيل المراجعة في [تقرير التحقق وقرار المرحلة](CI-247-VERIFICATION-AND-PHASE-14F-DECISION-2026-12-03-AR.md).

## أحدث تحقق ناجح — CI #274، 6 ديسمبر 2026

[CI #274](https://github.com/m5ham3ds/KELIVO/actions/runs/47591545241) اكتمل بنجاح على `main` عند `303435de79f426859aa82239fbb63ee093435fda`.

- وظيفتا Android ARM64 build وBuild report: نجاح كامل؛ جميع خطواتهما المكتملة ناجحة.
- بوابة Phase 14F: **62 اختباراً ناجحاً** عبر سبعة ملفات، بما فيها Plugin Hook Manifest adapter.
- Flutter Analyze، Android JVM/Robolectric، Phase 13P Emulator E2E، وبناء APK ARM64 ورفع Artifact: نجاح.
- APK artifact: `15964115238`، الحجم 40,797,762 bytes.
- Build report artifact: `15964086083`؛ والتقرير الخام: `15964130000`.
- Phase 14F ما زالت مفتوحة. ربط الفهرس الخامل بمراقبة دورة حياة Plugin واستعادته عند بدء التطبيق هو التغيير الجاري، وينتظر CI الخاص به.

## أحدث تحقق ناجح — CI #275، 6 ديسمبر 2026

[CI #275](https://github.com/m5ham3ds/KELIVO/actions/runs/47593723773) اكتمل بنجاح على `main` عند `01666d6a0b49afe4aad6ad6372b6f7d9881e3b5c`.

- جميع خطوات وظيفة Android ARM64 build (75 خطوة) ووظيفة إنشاء التقرير (15 خطوة): نجاح.
- بوابة Phase 14F: **65 اختباراً ناجحاً عبر ثمانية ملفات**، بما فيها استعادة Hook catalog ومزامنة Plugin lifecycle.
- Flutter Analyze، Android JVM/Robolectric، Phase 13P Emulator E2E، وبناء APK ARM64 ورفع Artifact: نجاح.
- APK Artifact: `15964501791`، الحجم 40,817,938 bytes، وSHA-256: `3c92b56eb05d175a08ef8a87b8d6df4c5480ad3e5ab707a29e3c4691cfac6b29`.
- Build report Artifact: `15964223121`؛ والتقرير الخام: `15964506824`.
- Phase 14F لا تزال مفتوحة؛ مخزن الموافقات الدائمة لكل Hook حدث وربطها ببصمتي المصدر هما التغيير الجاري، ولا ينفذ handlers بعد.

## أحدث تحقق ناجح — CI #276، 6 ديسمبر 2026

[CI #276](https://github.com/m5ham3ds/KELIVO/actions/runs/47599089383) اكتمل بنجاح على `main` عند `c6749d91a234af093e8854e0f71a6e9bb32f2c95`.

- وظيفة Android ARM64 build ووظيفة إنشاء تقرير Markdown: نجاح كامل، دون خطوات فاشلة.
- بوابة Phase 14F: اجتازت اختبارات مخزن موافقات Hook الدائمة وربطها ببصمتي Plugin package وHook component.
- Flutter Analyze وAndroid JVM/Robolectric وPhase 13P Emulator E2E: نجاح.
- APK Artifact: `15966887489`، الحجم الفعلي 42,021,951 bytes، وSHA-256: `192c3b900e8ea97a2aa1b72afcb19a8feb14a5afcf49fb07f16c6c3403d07344`.
- Build report Artifact: `15967291493`، وraw report: `15967066754`.
- Phase 14F ما زالت مفتوحة. يجري تقوية مفاتيح تخزين الموافقات، وإزالة الموافقات اليتيمة، والتحقق من الحالة والبصمات عند لحظة موافقة المستخدم.

## سجل تحقق سابق — CI #303، 11 ديسمبر 2026

[CI #303](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981) اكتمل بنجاح على `main` عند الالتزام `8b4dc77878cbfaad46090585b2d6faa44df31601`. انتهت وظيفتا Android ARM64 audit/build ونشر تقرير Markdown بـ`success`، دون أي خطوة فاشلة.

- Flutter Analyze وArabic localization parity وGenerate l10n: نجاح.
- Environment install lifecycle regression: نجاح.
- Phase 14A و14B و14E و14F، Gemini/OAuth، Remote Skills 14C.4، Skill-owned MCP/STDIO و14D، والحزم المحلية: نجاح.
- Phase 14F: **102 اختباراً عبر 15 ملفاً**.
- Tool Registry/ToolHandler: **110 اختبارات**؛ تتضمن اختبار Hook MCP approval مع منع التنفيذ عند إلغاء المحادثة أو تعطيل Plugin أثناء انتظار الموافقة.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 7m 33s`.
- Phase 13P Android Emulator E2E: نجاح.
- Android ARM64 APK build وABI verification وSHA-256 ورفع Artifact: نجاح.
- [APK — Artifact 16476752027](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16476752027) · [تقرير البناء — Artifact 16477486322](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16477486322) · [Raw diagnostics — Artifact 16477276330](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16477276330).

**APK — CI #303**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **42,067,703 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `1a06df23c8d89edf0d7b3ad38a179be81014ade41f0fd64c4d145e9fe4b45834`.

**حدود القبول:** workflow لا يشغّل كامل Flutter root unit/widget suite ولا جميع runners التاريخية 13E–13O. كذلك غياب `android/key.properties` لا يثبت توقيعاً ثابتاً صالحاً لتحديث نسخة مثبتة؛ APK CI هنا Artifact اختبار، وليس ادعاء جاهزية متجر.

## الحالة الحالية للمراحل

- **Phase 00:** خط الأساس وعقد المصدر محفوظان.
- **Phase 01–02:** النواة المعيارية وأتمتة البناء منفذتان؛ Phase 02 لديها قبول CI/Android build تاريخي، مع إبقاء التحقق المنتجّي على الجهاز بحسب تقريرها.
- **Phase 03:** تنفيذ مصدر الاستيراد والتوافق موجود؛ القبول الرسمي المستقل لم يُغلق وفق التقرير.
- **Phase 04:** Skill composition planner وDAG موجودان؛ تنفيذ Scripts وتسليم Artifacts وتشغيل DAG فعلياً ما زالت فجوات قبول.
- **Phase 05–06:** Package Manager وRuntime Profiles موجودان في المصدر؛ القبول الكامل واختبارات الجهاز المحددة في التقارير لم تُغلق.
- **Phase 07–12:** أساسات محركات الفيديو والمشاريع والموصلات والهجين والجودة والأمان موجودة بدرجات متفاوتة؛ لا يوجد قبول شامل يثبت Render فعلياً مع محرك/مزود على هاتف ARM64.
- **Phase 13A–13D:** تقاريرها تسجل checkpoints وبوابات قبول غير مكتملة؛ لا تمنحها بوابات CI الحالية قبولاً رجعياً. فجوة Skill-owned MCP المحددة عولجت لاحقاً في 13Q و14D، لكنها لا تغلق بقية بنود 13A–13D.
- **Phase 13E–13O:** توجد تنفيذات وتصحيحات واختبارات تاريخية؛ الـworkflow الحالي لا يشغّل جميع runners الخاصة بها، ولذلك لا تعلن مقبولة على أساس Analyze أو APK فقط.
- **Phase 13P:** Android Emulator E2E اجتازت #303؛ لا يثبت ذلك Force Stop أو دورة حياة هاتف المستخدم.
- **Phase 13Q:** Backend/lifecycle اجتازت CI #199، وreal STDIO/hostile-server اجتازت 14D في #204، وأعيد التحقق من مجموعة 13Q/14D في #303. قبول Backend لا يعني اكتمال UX الموافقة المرئية على الهاتف.
- **Phase 13R:** اختبارات Environment install lifecycle وRobolectric وEmulator وبناء ARM64 اجتازت #309؛ اختبار الهاتف الفعلي عند مغادرة التطبيق/Recents وبعد commit point ما زال مطلوباً.
- **Phase 14A–14D:** مقبولة عبر CI #162 و#164 و#199 و#204.
- **Phase 14E:** مقبولة بالكامل عبر CI #233.
- **Phase 14F:** مقبولة ومغلقة بعد CI #309؛ Hook Command وParent permission scope وAgent/Tool Registry اجتازت بواباتها.
- **Phase 14G:** نشطة؛ 14G.1 مقبولة #312 و14G.2 مقبولة #314. الشريحة 14G.3 تضيف أداة API Connector في Tool Registry وParent Gateway وموافقة يدوية لا يتجاوزها Full Access، وتنتظر CI #315. Credential UI وOAuth وWorkflow executor ما زالت لاحقة.
- **Phase 14H:** لم تبدأ.

لا يساوي نجاح بناء APK إغلاق قبول جميع المراحل، ولا يحل مانع تحديث APK بسبب اختلاف شهادة التوقيع.

## المرحلة النشطة — Phase 14G

التقرير المرجعي: [PHASE-14G-IMPLEMENTATION-STATUS-AR.md](PHASE-14G-IMPLEMENTATION-STATUS-AR.md)، مع [الخطة المعمارية Phase 14](PHASE-14-UNIVERSAL-SKILLS-PLUGINS-TOOLS-AND-AGENT-ORCHESTRATION-AR.md).

- 14F مغلقة بعد CI #309.
- 14G.1 مقبولة عبر CI #312: Manifest REST محدود، credentials scoped، DNS-pinned HTTP transport، رفض redirects، manual approval، typed input/output، GET-only retry وcancellation.
- CI #312 اجتاز Flutter Analyze، الاختبارات المركزة، Android JVM/Robolectric، Emulator وAPK ARM64. APK حجمه 42,072,375 bytes وبصمة SHA-256 هي `6f31c68ee41b3d866d45f8ae7e3b3b81b6ca33d45ef6cccd3dbc9157d9e15088`.
- 14G.2 مقبولة عبر CI #314: خدمة Registry lifecycle تحفظ Manifest داخل Workspace وتحسب digest من الملف الفعلي وتعيد التحقق بعد الموافقة وتمسح credentials عند الإزالة. APK ARM64: 42,072,375 bytes؛ SHA-256 `145375ca64f54c43aa6784df68615dca49997d529a36dfdeee15040851877221`.
- 14G.3 قيد التحقق: `api_connector` داخل Tool Registry/Parent Gateway، Toolset مستقل، رفض الوصول دون Workspace، manual approval لكل تغييرات lifecycle وHTTP حتى عند Full Access، واختبار parent delegated allowlist. بوابة CI #315 مستقلة.
- Credential provisioning UI وOAuth refresh وWorkflow DAG executor مع Artifact handoff/resume ما زالت لاحقة.


## حالة الفروع

- خط العمل الحالي هو `main`؛ آخر رأس قبول Phase 14F كان `9034ec84609496aeac679f7ff11792f13fbdb453` قبل بدء شريحة Phase 14G.1.
- `phase-14c5-mrtr-subscriptions` متأخر 90 commit عن main، ومتقدم صفر؛ لا يحتوي commits فريدة.
- `phase-14f1-structured-agent-handoff` متأخر 46 commit عن main، ومتقدم صفر؛ لا يحتوي commits فريدة.
- لا توجد Pull Requests مفتوحة. لم يُنشأ فرع جديد ولم تُحرّك أو تُحذف الفروع القديمة.

## وثائق المرجع الحالية

- [تقرير التدقيق الشامل ومزامنة الحالة — 30 نوفمبر 2026](REPOSITORY-STATE-AUDIT-2026-11-30-AR.md)
- [الخطة الهندسية الرئيسية](MASTER-DEVELOPMENT-PLAN-AR.md)
- [الخطة المعمارية Phase 14](PHASE-14-UNIVERSAL-SKILLS-PLUGINS-TOOLS-AND-AGENT-ORCHESTRATION-AR.md)
- [تقرير قبول Phase 14E](PHASE-14E-IMPLEMENTATION-STATUS-AR.md)
- [تقرير قبول Phase 14F](PHASE-14F-AGENTS-COMMANDS-HOOKS-IMPLEMENTATION-STATUS-AR.md)
- [تقرير تنفيذ Phase 14G](PHASE-14G-IMPLEMENTATION-STATUS-AR.md)
- [الخطة المعمارية Phase 13](PHASE-13-SKILLS-WORKSPACE-ARCHITECTURE-AND-IMPLEMENTATION-PLAN.md)
- [Phase 13Q — Skill-owned MCP](PHASE-13Q-SKILL-MCP-ADAPTER-INTEGRATION-AR.md)
- [Phase 13R — Environment lifecycle](PHASE-13R-ENVIRONMENT-INSTALL-LIFECYCLE-AR.md)
- [دليل Android Build](ANDROID_BUILD_AR.md)
- [تقرير CI Automation](BUILD_AUTOMATION_REPORT_AR.md)
- [وصف المنتج](../PRODUCT.md)

## سجل بناء سابق — CI #241

راجع ملخص CI #241 وبيانات APK في قسم أحدث بناء ناجح أعلاه. تبقى السجلات #239 و#175 وما قبلهما أدلة تاريخية مستقلة، ولا تستبدل نتائجها القديمة.

## سجل بناء سابق — CI #175

[GitHub Actions #175](https://github.com/m5ham3ds/KELIVO/actions/runs/45539996937) اكتمل بنجاح على commit `821744e04fbf6ef525a42a80a2a220aa5a4f4f2b`، المطابق لرأس `main` وقت التشغيل.

- Flutter Analyze وEnvironment lifecycle و14A و14B وGemini/OAuth و13Q: نجاح.
- اختبارات الحزم المحلية: 160 نجاحاً.
- Android JVM/Robolectric: 440 نجاحاً.
- اختبارات محاكي Android: نجاح.
- بناء APK ARM64 ورفع التقرير والسجلات: نجاح.

**APK — CI #175**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم الفعلي: 41,894,251 bytes.
- ABI المتحقق من محتويات APK: `arm64-v8a` فقط.
- SHA-256 المتحقق محلياً: `a448f321903fa4bd871e96862f6ec6e18e480a85e6daf5bc43e72fd96a299f16`.
- Artifact ID: `14989478648`.
- [APK artifact](https://github.com/m5ham3ds/KELIVO/actions/runs/45539996937/artifacts/14989478648).
- [Build report](https://github.com/m5ham3ds/KELIVO/actions/runs/45539996937/artifacts/14990331011).
- [Raw logs](https://github.com/m5ham3ds/KELIVO/actions/runs/45539996937/artifacts/14990226810).

**ملاحظة نطاق:** هذا الـworkflow لا يشغّل Flutter root unit/widget suite كاملة ولا اختبارات Phase 13E–13O المركزة. نجاح #175 لا يغلق هذه البوابات بأثر رجعي.

**تدقيق ما بعد #175:** كشف تحسينات مطلوبة في أول stateless POST، SSE المرتبط بالطلب، `connectWithRetry`، وحفظ server capability extensions. هذه المتابعة تُختبر في CI مستقل؛ لا تُعلن 14C.1 مقبولة نهائياً قبل نجاح ذلك التشغيل.
## سجل بناء سابق — CI #164

[GitHub Actions #164](https://github.com/m5ham3ds/KELIVO/actions/runs/45517073229) اكتمل بنجاح في 25 نوفمبر 2026 على commit `0ef719649ff00f621a2fac62e801b15d41cc2239`، المطابق لرأس فرع `main`.

- Android-only source audit وFlutter 3.47.6 وJava/Gradle/NDK/CMake: نجاح.
- Arabic localization parity و`flutter gen-l10n`: نجاح.
- Flutter Analyze: نجاح.
- Environment installation lifecycle regression tests: نجاح.
- Phase 14A progressive Skill discovery tests: نجاح؛ وبذلك اجتازت 14A بوابة CI.
- Gemini schema وGoogle/Hugging Face OAuth regression tests: نجاح.
- Phase 13Q Skill MCP configuration discovery tests: نجاح (configuration discovery فقط، لا يغلق 13Q.5).\n- Phase 14B Plugin manifest/component registry tests: نجاح.
- vendored local package test suites: نجاح.
- Android JVM/Robolectric: نجاح.
- Phase 13P Android Emulator Skill lifecycle E2E: نجاح.
- Android ARM64 Release build، ABI verification، SHA-256 ورفع Artifact: نجاح.
- job جمع السجلات وتوليد تقرير Markdown: نجاح.

**APK — CI #164**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم الفعلي للـAPK: 41,889,227 bytes.
- ABI المتحقق: `arm64-v8a` فقط.
- SHA-256 للـAPK: `ab8dd504fe45699dd64f80dea2962e7e87aaeb6f076d153ef992c7dd20ec4292`.
- Artifact ID: `14978959033`.
- [تنزيل APK artifact](https://github.com/m5ham3ds/KELIVO/actions/runs/45517073229/artifacts/14978959033).
- [تقرير البناء Markdown — Artifact 14979194691](https://github.com/m5ham3ds/KELIVO/actions/runs/45517073229/artifacts/14979194691).
- [سجلات التشخيص الخام — Artifact 14978639624](https://github.com/m5ham3ds/KELIVO/actions/runs/45517073229/artifacts/14978639624).

**قيد التوقيع:** لا يعني نجاح بناء Release أن APK موقّع بمفتاح نشر متجر؛ سجل CI يستخدم debug key عند غياب `android/key.properties`.

## حالة Phase 13 — مزامنة 27 نوفمبر 2026

- **13A–13D:** تقاريرها الأصلية تسجل checkpoints وبوابات قبول غير مغلقة بالكامل. لا تمنحها CI #208 قبولاً رجعياً.
- **13B/MCP:** فجوة Skill-owned MCP التي كانت موثقة في التقرير القديم عولجت لاحقاً عبر 13Q ثم اختُبرت في 14D؛ لا تزال بقية معايير 13B وتقارير A–D بحاجة إلى مراجعة حسب تقاريرها.
- **13E–13O:** لا تُعلن مقبولة لمجرد نجاح Flutter Analyze أو Android build؛ الـworkflow الحالي لا يشغّل جميع اختبارات هذه المراحل التاريخية.
- **13P:** Android Emulator E2E اجتازت CI #208. هذا ليس اختبار Force Stop على هاتف المستخدم.
- **13Q:** 13Q.1–13Q.5 Backend/lifecycle اجتازت CI #199، وشغّلت اختبارات STDIO الحقيقية والعدائية في CI #204 ثم أعيد التحقق منها في #208. لا يدعي ذلك اكتمال تجربة الموافقة المرئية على الهاتف.
- **13R:** اختبارات Environment install lifecycle اجتازت CI #208، وكذلك Android JVM/Robolectric ومحاكي 13P وبناء ARM64. اختبار هاتف حقيقي عند مغادرة التطبيق/Recents ومرحلة Stop بعد commit point يبقى مطلوباً.
- **حد الأمان:** PRoot Linux userland فقط؛ RootFS مشترك وقابل للكتابة، والشبكة غير مقيدة بالكامل. لا Kernel Sandbox claim.

## التدقيق والخطة — Phase 14

تم تدقيق المستودع عند baseline commit `9abb9dcc40881b005902265fdbd86d93248cb906` في 24 نوفمبر. ملف Git tree manifest المؤرخ بذلك اليوم لقطة تاريخية وليس جرداً حياً لرأس المشروع الحالي.

- [Phase 14 — تقرير تدقيق المستودع ومصفوفة OSS](PHASE-14-REPOSITORY-AUDIT-AND-OSS-REUSE-MATRIX-AR.md)
- [Phase 14 — الخطة المعمارية](PHASE-14-UNIVERSAL-SKILLS-PLUGINS-TOOLS-AND-AGENT-ORCHESTRATION-AR.md)
- [Phase 14B — تقرير Plugin Registry](PHASE-14B-PLUGIN-MANIFEST-COMPONENT-REGISTRY-AR.md)
- [Phase 14C — تقرير MCP Protocol](PHASE-14C-MCP-BASE-PROTOCOL-AND-SKILLS-OVER-MCP-AR.md)
- [Phase 14D — تقرير قبول Skill-owned MCP](PHASE-14D-SKILL-OWNED-MCP-LIFECYCLE-ACCEPTANCE-AR.md)
- [Phase 14E — تقرير حالة التنفيذ والبوابات](PHASE-14E-IMPLEMENTATION-STATUS-AR.md)
- [لقطة Git tree المؤرخة 24 نوفمبر](PHASE-14-REPOSITORY-TREE-MANIFEST-2026-11-24.json).

**الحالة الحالية — 27 نوفمبر 2026:**
- **14A مقبولة:** CI #162.
- **14B مقبولة:** CI #164.
- **14C مقبولة بالكامل:** CI #199، بما في ذلك MRTR و`subscriptions/listen`.
- **14D مقبولة بالكامل:** CI #204، real STDIO وhostile-server tests.
- **14E.1 اختبارات ناجحة:** CI #206 على commit `05fadf6db2371a68bfa02869dc2efc6f84543d03`.
- **14E.2 اختبارات ناجحة:** CI #208 على commit `77736b783d55752a35a3aeb3b66b6b6dce7e87f1`; أضاف التصحيح `toolRegistrySession` المفقود في fixture الخاص بـ`workspace_prompt_test.dart`. لم يكن هذا فشلاً في منطق Registry.
- **14E ككل قيد التنفيذ:** تحتاج تكامل Toolsets الإنتاجية وتكافؤ الأدوات الأصلية والتعريض المؤجل والميزانيات وبوابات القبول الكاملة.
- **14F–14H:** لم تبدأ.

## تشخيص فشل CI السابق

- CI #137 فشل في Flutter Analyze بسبب import مفقود وsyntax comma؛ عولجا في commit 80c95c66e2786f579af0fbcc25a0ff18ed295059.
- CI #138 كشف خطأ استمرار سطر Bash في .github/workflows/android-build.yml نتج عنه مسار اختبار وهمي \؛ أصلح في commit 9abb9dcc40881b005902265fdbd86d93248cb906.
- CI #139 هو التحقق الناجح على commit الإصلاح، وليس مجرد retry على الكود القديم.

## تاريخ بناء سابق

[CI #120](https://github.com/m5ham3ds/KELIVO/actions/runs/45217166038) كان آخر بناء ناجح قبل تغييرات دورة Environment 13R. APK #120: 41,842,583 bytes، SHA-256 5791a197b30bb3a160c41739a788a1c1b5053ca77599a9ba007de84acd632654، Artifact ID 14840756161. هذه بيانات تاريخية استبدلها CI #143 في أحدث baseline.

تشغيلات #116–#119 أُلغيت أثناء commits متتالية ولم تصل إلى اختبارات فاشلة؛ لا تصنفها كفشل اختبار.

## تشخيص Robolectric التاريخي

- CI #76 أثبت HTTP 429 من Maven Central عند تنزيل org.robolectric:nativeruntime-dist-compat:1.0.18.
- CI #77 اجتاز حل الاعتماديات لكنه فشل في بعض اختبارات Robolectric عند MavenArtifactFetcher.java:129 مع IOException؛ السجل لم يثبت رمز HTTP لهذه المحاولة.
- أضيفت مرآة Google Hosted Maven Central لمسار Robolectric، ثم تأكد الإصلاح في تشغيل لاحق. لا تعاد فتح المشكلة دون ظهور دليل جديد.

راجع PHASE-13Q-CI-MAVEN-429-FIX-AR.md وANDROID_BUILD_AR.md.

## وثائق المرجع

- [الخطة الهندسية الرئيسية](MASTER-DEVELOPMENT-PLAN-AR.md)
- [وصف المنتج](../PRODUCT.md)
- [دليل بناء Android](ANDROID_BUILD_AR.md)
- [تدقيق Android-only](ANDROID_ONLY_AUDIT.md)
- [تقرير التشغيل التلقائي](BUILD_AUTOMATION_REPORT_AR.md)
- [الخطة المعمارية Phase 13](PHASE-13-SKILLS-WORKSPACE-ARCHITECTURE-AND-IMPLEMENTATION-PLAN.md)
- [Phase 13Q — موائم MCP للمهارات](PHASE-13Q-SKILL-MCP-ADAPTER-INTEGRATION-AR.md)
- [Phase 13R — موثوقية دورة تثبيت البيئة](PHASE-13R-ENVIRONMENT-INSTALL-LIFECYCLE-AR.md)
- [تدقيق Phase 14](PHASE-14-REPOSITORY-AUDIT-AND-OSS-REUSE-MATRIX-AR.md)
- [خطة Phase 14](PHASE-14-UNIVERSAL-SKILLS-PLUGINS-TOOLS-AND-AGENT-ORCHESTRATION-AR.md)

## المراحل الأساسية

| المرحلة | ملفاتها المرجعية | الحالة الحالية |
|---|---|---|
| 00–02 | مواصفات وتقارير Phases 00–02 | خط الأساس والتنفيذ موثقان؛ راجع سجلات القبول التاريخية |
| 03 | PHASE-03-IMPLEMENTATION-REPORT.md | القبول الرسمي يحتاج مراجعة |
| 04 | PHASE-04-MULTI-SKILL-COMPOSITION-ENGINE.md | التخطيط موجود؛ تنفيذ Skills/Artifact handoff ما زال فجوة |
| 05 | PHASE-05-UNIVERSAL-DEPENDENCY-PACKAGE-MANAGER.md | مدير الحزم موجود؛ القبول الشامل وفق بوابات المرحلة |
| 06 | PHASE-06-RUNTIME-PROFILES-AND-EXECUTION-ISOLATION.md | Runtime Profiles موجودة؛ PRoot ليس sandbox |
| 07–12 | مواصفات وتقارير Phases 07–12 | بوابات Render ومزودي الفيديو والجودة والأمان/الهاتف لم تُغلق كلها |
| 13A–13D | تقارير PHASE-13A/B/C/D | checkpoints؛ القبول الكامل لكل تقرير غير مثبت |
| 13E–13O | مواصفات وتقارير Phases 13E–13O | لا يُعمم نجاح CI الحالي على runners تاريخية غير مشغلة |
| 13P | PHASE-13P-END-TO-END-SKILL-TESTING-AR.md | Android Emulator E2E اجتازت #208 وأعيد التحقق في #241؛ لا Force Stop/هاتف فعلي |
| 13Q | PHASE-13Q-SKILL-MCP-ADAPTER-INTEGRATION-AR.md | Backend/lifecycle مقبول #199؛ real STDIO #204؛ إعادة تحقق #241 |
| 13R | PHASE-13R-ENVIRONMENT-INSTALL-LIFECYCLE-AR.md | Environment lifecycle/Robolectric/Emulator/ARM64 ناجحة #208 وأعيدت #241؛ اختبار الهاتف مطلوب |
| 14A | الخطة المعمارية Phase 14 | مقبولة CI #162 |
| 14B | PHASE-14B-PLUGIN-MANIFEST-COMPONENT-REGISTRY-AR.md | مقبولة CI #164 |
| 14C | PHASE-14C-MCP-BASE-PROTOCOL-AND-SKILLS-OVER-MCP-AR.md | مقبولة CI #199 |
| 14D | PHASE-14D-SKILL-OWNED-MCP-LIFECYCLE-ACCEPTANCE-AR.md | مقبولة CI #204 |
| 14E | PHASE-14E-IMPLEMENTATION-STATUS-AR.md | مقبولة بالكامل عبر CI #233 |
| 14F | PHASE-14F-AGENTS-COMMANDS-HOOKS-IMPLEMENTATION-STATUS-AR.md | مقبولة ومغلقة عبر CI #309 |
| 14G | PHASE-14G-IMPLEMENTATION-STATUS-AR.md | نشطة؛ 14G.1/14G.2 مقبولتان #312/#314، و14G.3 قيد التحقق؛ Credential UI/Workflow لاحقاً |
| 14H | الخطة المعمارية Phase 14 | لم تبدأ |
| Reel Studio | REEL-STUDIO-GAP-ANALYSIS-AR.md | Orchestrator والإنتاج المتزامن العام لا يزالان غير مكتملين |

## أرشيف CI

احتفظ بتقارير الفشل والإصلاح التاريخية. تقارير البناء الخام توجد في ../build-report/ عند توفرها.
