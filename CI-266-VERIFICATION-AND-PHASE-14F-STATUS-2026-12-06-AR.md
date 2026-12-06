# تقرير التحقق من CI #266 وتحديث حالة Phase 14F

**تاريخ المراجعة:** 6 ديسمبر 2026  
**المستودع:** `m5ham3ds/KELIVO`  
**الفرع:** `main` فقط  
**الرأس المرجعي:** `7a4d00da53470c05af663b3138ea985706f22b69`  
**النتيجة:** CI #266 ناجح بالكامل؛ Phase 14F ما زالت مفتوحة وليست مقبولة نهائياً.

هذا التقرير يستأنف العمل من الحالة الموجودة بعد تكامل Agent lifecycle hooks. لا يعيد تنفيذ ما اجتاز الاختبارات ولا يعيد مراحل 14A–14E.

## 1. الحالة الموثقة عند الاستئناف

- بقيت التغييرات على `main`، ولم يُنشأ فرع عمل جديد.
- HEAD الحالي هو `7a4d00da53470c05af663b3138ea985706f22b69`.
- المقارنة مع baseline `79ba6507ff7d996e8d09e30c33534896cd439f15` تظهر 19 التزاماً متقدماً بلا تراجع، وتشمل تكامل Hook manifest وRegistry وAgent runtime وCI.
- Phase 14A–14D و14E مقبولة وفق سجلاتها السابقة. المرحلة النشطة الحالية هي 14F.
- 14G و14H لم تبدآ، ويظل بدء 14G محظوراً حتى قبول 14F.

## 2. مراجعة عمليات CI #263–#266

| التشغيل | الالتزام | النتيجة | الدليل والسبب |
|---|---|---|---|
| #263 | `4daa951d84ec532325729cb9bc1c77363e67ddc7` | نجاح | اجتازت وظيفتا البناء والتقرير؛ استعاد الالتزام البنية canonical لخدمة Plugin Manifest بعد فساد الاستبدال النصي السابق |
| #264 | `8a680b48c0ec5869b1c07befcfe9f8f078cde935` | فشل بيئي | فشلت خطوة Android JVM/Robolectric أثناء تنزيل Kotlin وASM وcommons-io وغيرها من Maven Central بسبب HTTP 429؛ لا يثبت السجل فشل assertion في الاختبارات |
| #265 | `c0974afd6e830baf6a0da06a28e9af50d0778717` | أُلغي | أُلغي قبل التحليل واختبارات Android بعد أن أوقف تشغيل أحدث عملية تجهيز الاعتماديات؛ لا يصنف كفشل اختبار |
| #266 | `7a4d00da53470c05af663b3138ea985706f22b69` | نجاح بالكامل | وظيفة Android audit/build ووظيفة التقرير انتهتا بنجاح، وتحققت خطوات الاختبار وRobolectric وEmulator وAPK ورفع التقرير |

### ما أصلح سبب #264

- جعل الالتزام `c0974afd` مرآة Google Hosted Maven Central تغطي جميع مجموعات Maven Central بدلاً من تقييدها إلى مجموعة Robolectric وحدها.
- حافظ إعداد المستودعات على Google Maven أولاً، ثم المرآة العامة، ثم Maven Central كمسار احتياطي.
- زاد مساعد إعادة المحاولة الحد إلى خمس محاولات مع تأخير تصاعدي.
- أضاف الالتزام `7a4d00d` فحص سياسة يمنع عودة التقييد الخاطئ للمرآة.
- #266 اجتاز خطوة التحقق من سياسة المستودعات، ثم اجتاز Android JVM/Robolectric فعلياً. لذلك نعد مشكلة 429 المعنية محلولة في هذا المسار، لا مجرد إعادة محاولة غير مفسرة.

## 3. نتائج CI #266

- Flutter Analyze: لا أخطاء ولا تحذيرات Analyzer؛ بقيت رسائل info/deprecation في التقرير ولا تعني فشل التحليل.
- بوابة Phase 14F: **56 اختباراً ناجحاً** ضمن ستة ملفات: Plugin Prompt Descriptor، Agent Handoff، Plugin Manifest Service، AgentExecutor runtime، Plugin Hook Registry، وPlugin Hook Manifest.
- Android JVM/Robolectric: `BUILD SUCCESSFUL in 3m 32s`.
- Phase 13P Android Emulator E2E: نجاح.
- ARM64 Release APK: نجاح؛ تحقق الأرشيف من ABI الفعلي `arm64-v8a` فقط.
- وظيفة البناء: 75 خطوة ناجحة؛ وظيفة التقرير: 15 خطوة ناجحة.
- تقرير البناء الكامل: [KELIVO_BUILD_REPORT.md عبر Artifact #15955241095](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15955241095).

التشغيل #266 لا يشغل كامل Flutter root unit/widget suite ولا كل runners التاريخية للمراحل 13E–13O. كما أن Emulator E2E لا يثبت Force Stop على هاتف فعلي.

## 4. ما دخل فعلياً إلى Phase 14F

### 4.1 Agent runtime

- `AgentExecutor` يعمل فوق `ToolRegistryCallGateway` المقيد بأدوات الأب، وليس فوق shell مفتوح.
- يتحقق ToolHandler من أن Plugin مفعّل، ويعيد التحقق من حالة Plugin وهوية Agent وبصمة المصدر بعد انتظار الموافقة اليدوية.
- بعد نجاح الموافقة فقط، يرسل `agentStart`؛ وعند انتهاء دورة التنفيذ يرسل `agentComplete`.
- بيانات البداية لا تتضمن نص المهمة؛ بل الاسم وعدد أحرف المهمة وعدد الأدوات المسموح بها والحدود الزمنية.
- بيانات الإكمال تحتوي الحالة وعدد الجولات واستدعاءات الأدوات والمدة، لا محتوى المهمة أو الملفات.
- اختبارات runtime تغطي الموافقة والرفض، تغير المصدر، allowlist، حدود الجولات والمخرجات، timeout، cancellation، وعدم تسريب نص المهمة.

### 4.2 Hook Registry

- أضيف `PluginHookRegistry` كسجل داخلي typed للأحداث؛ التسجيل معطل افتراضياً.
- التفعيل يتطلب موافقة صريحة ومطابقة تامة لـsource digest.
- ترتيب التنفيذ حتمي حسب priority ثم plugin ID ثم hook ID.
- توجد حدود لعدد التسجيلات وسياق JSON ومدة Hook، ومنع للتنفيذ recursive.
- حالات الفشل والمهلة معزولة، وسياسة stop-on-failure توقف بقية Hooks للحدث المحدد.
- اختبارات السجل تغطي التعطيل الافتراضي، الموافقة والبصمة، الترتيب، الفشل، المهلة، recursion، والتحقق من سياق البيانات.

### 4.3 Hook manifest

- `PluginHookManifest` يحلل `hooks/hooks.json` ضمن حدود حجم وعدد محددة، ويحتفظ بملخص metadata فقط.
- لا تُحفظ أوامر أو URLs أو prompts أو arguments التنفيذية داخل سجل المكونات.
- المكونات تبقى `disabled_by_default`؛ التحليل لا يسجل Hook ولا يوافق عليه ولا ينفذه.

## 5. الحدود الحالية — لا تعتبر 14F مقبولة بعد

1. لا يوجد adapter يربط أسماء أحداث Hook الخارجية في manifest بقائمة الأحداث الداخلية المسموحة داخل Registry. كما لا يوجد تسجيل حي مستمد من Plugin manifest مع دورة حياة الموافقة وتغيير البصمة والتعطيل/الإزالة.
2. Provider الخاص بـ`PluginHookRegistry` في التطبيق ينشئ سجلاً داخلياً في الذاكرة؛ لا يثبت ذلك حفظ موافقات Hooks أو تسجيلات Plugins واستعادتها عبر إعادة تشغيل التطبيق.
3. Plugin Commands وHook commands ما زالت descriptors/metadata غير قابلة للتنفيذ. لا توجد طبقة تنفيذ Runtime مكتملة لها، ويجب ألا تتحول إلى shell أو process اعتباطي.
4. `AgentHandoffEnvelope` وArtifact references لهما نماذج واختبارات round-trip؛ لكن لا يوجد بعد اختبار قبول end-to-end يثبت إنشاء Handoff فعلي ثم حفظه وإعادة تحميله من سجل المحادثة.
5. لم يتم ربط Agent progress والجولات والأدوات بواجهة تقدم مرئية في المحادثة.
6. لم يتم ربط Artifact references بمصدر Artifact Ledger فعلي؛ قائمة artifacts في نتيجة التنفيذ الحالية لا تثبت تسليم مخرجات فعلية.
7. ما زالت هناك حاجة لاختبارات تكامل من ToolHandler إلى دورة حياة Plugin/Hook الفعلية، لا اختبارات الوحدات وحدها.

## 6. مانع إصدار APK المستقل

APK #266 ناجح كأثر بناء ARM64 للاختبار، لكنه ليس دليلاً على تحديث النسخة المثبتة دون إزالة التطبيق:

- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **41,987,031 bytes**.
- SHA-256: `3c7c32800ce58b4fdcee439275b0a52e492da43ab945088625cc7d4cc40a4bbd`.
- APK Artifact ID: `15954069380`.
- تقرير البناء Artifact ID: `15955241095`.
- لا تزال مشكلة اختلاف شهادة التوقيع وغياب مفتاح Release ثابت قائمة؛ يستخدم CI debug signing fallback عند غياب `android/key.properties`. كما أن versionCode ما زال 84 وفق اسم APK.
- لا تعتمد هذا APK كتحديث فوق نسخة مثبتة قبل اجتياز معايير تقرير `ANDROID-APK-IN-PLACE-UPDATE-FAILURE-REPORT-AR.md`.

[تنزيل APK #266](https://github.com/m5ham3ds/KELIVO/actions/runs/47571647409/artifacts/15954069380).

## 7. حالة الفروع

- `main` هو خط العمل المطلوب حالياً.
- الفرعان القديمان `phase-14c5-mrtr-subscriptions` و`phase-14f1-structured-agent-handoff` متأخران عن main ولا يحتوي أي منهما commits فريدة مقارنة به.
- لا توجد Pull Requests مفتوحة.
- لم يتم تحريك الفرعين القديمين أو حذفهِما، ولم يُنشأ فرع جديد. العمل اللاحق يبقى على `main` وفق طلب مالك المستودع.

## 8. تسلسل الاستئناف — من حيث توقف العمل

1. استكمال تكامل Hook manifest مع Registry بمخطط whitelist واضح، وموافقة مرتبطة بالـPlugin ID وsource digest، مع بقاء Hook execution مغلقاً حتى مرور بوابات Runtime.
2. تصميم وتنفيذ Plugin Commands وHook commands عبر Runtime الحالي وصلاحياته وapproval gates، لا عبر تشغيل أوامر حرة.
3. إكمال اختبارات Handoff الفعلية عبر حفظ/إعادة تحميل رسالة المحادثة، وربط Artifact Ledger والتحقق من المراجع والبصمات.
4. توصيل تقدم Agent وأحداث الجولات والأدوات بواجهة المحادثة مع عدم كشف محتوى المهمة أو الملفات في telemetry.
5. تشغيل بوابة القبول المتخصصة ومراجعة CI وAPK والتقرير ثم تحديث قرار قبول 14F.
6. لا تبدأ 14G قبل إغلاق 14F، ولا تُعد تنفيذ 14E أو Agent runtime/Registry tests التي اجتازت #266.

**القرار:** #266 ناجح، ومرحلة 14F تقدمت بشكل ملموس، لكنها ما زالت نشطة. نقطة العمل التالية هي تكامل manifest-to-registry الآمن، لا إعادة بناء المرحلة من بدايتها.
