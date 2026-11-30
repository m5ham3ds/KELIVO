# Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

**الحالة المرجعية — 30 نوفمبر 2026:** Phase 14F **مستمرة وغير مقبولة بعد**. آخر رأس main هو 98d47639f6300ce84ddf8271023c311350734922، وآخر CI هو #241 بنجاح كامل. التنفيذ الحالي أكبر من حالة التقرير السابق: AgentExecutor مربوط بالمحادثة، وStructured Handoff وenabled-only Plugin gate وربط الإلغاء موجودة بالفعل. لم ينفذ هذا التحديث أي تعديل على كود التطبيق أو الاختبارات؛ هو مزامنة للتقرير فقط.

## 1. خط الأساس والتغييرات المدمجة على main

- 92801f8f2f26af5b898d0494b964cd254eac1368 — أساس Agent executor والجلسة المقيدة.
- fddda6d85c1e0cd1de04711952737462c1a0b254 — ربط التنفيذ بمسار المحادثة والموافقة اليدوية.
- 79b1d531636d6c330363683cc8c31c0c766a601d و0a3e1331729643b1490cd27b3760bb6558beb96d — إصلاحات parsing/Plugin state.
- d5d41b33f2c7131b898850a7deb3b5d86014ef28 — Structured Handoff وenabled-only Plugin gate وربط الإلغاء بدورة Generation الأب.
- 98d47639f6300ce84ddf8271023c311350734922 — توحيد/تطبيع رموز أخطاء Frontmatter.

كل هذه التغييرات موجودة في تاريخ main. لا حاجة إلى cherry-pick أو استعادة فرع قديم.

## 2. Parser وعقد المكونات

- PluginPromptDescriptor يقرأ حتى 64 KiB من بداية Agent/Command Markdown ويتوقف عند نهاية Frontmatter.
- الحالات: valid وno_frontmatter وinvalid؛ اسم الملف fallback عند غياب Frontmatter.
- يحتفظ بالحقول غير المعروفة والتحذيرات، ويضع الحقول التي تتجاهلها Plugin agents ضمن ignoredPluginFields.
- tools وallowed-tools وdisallowedTools metadata؛ لا تنشئ grants مستقلة.
- permissionMode وhooks وmcpServers وinitialPrompt محفوظة كحقول متجاهلة/غير مفعّلة حسب عقد Plugin agent.
- PluginComponentDescriptor.promptMetadata يحفظ metadata فقط. لا يُخزّن Markdown body في سجل المكونات ولا يُنفّذ عند inspect/import/update.

## 3. Agent execution الموجود فعلياً

- الأداتان: plugin_agent_list وplugin_agent_execute، ضمن مسار المحادثة.
- المنفذ: AgentExecutor فوق Tool Registry الحالي، وليس shell مفتوحاً أو dispatcher موازياً.
- قبل التنفيذ: يتحقق من المسار النسبي داخل Plugin، ويرفض symlinks، ويتحقق من حجم الملف وبصمة SHA-256، ثم يعيد تحليل Frontmatter من المصدر.
- يتطلب التنفيذ أن تكون Parent Plugin في حالة enabled؛ حالة installed وحدها لا تكفي.
- الأدوات الفرعية هي تقاطع الأدوات التي يعلنها Agent مع الأدوات المتاحة والقابلة للتنفيذ في جلسة الأب، ثم تطبق disallowedTools.
- تمر استدعاءات الأدوات عبر Parent ToolRegistryCallGateway، فتحافظ على صلاحيات وموافقات المحادثة الأصلية.
- كل تشغيل يتطلب موافقة مستقلة من المضيف، حتى في Full Access.
- يمنع التنفيذ الحالي إنشاء Agent آخر أو تشغيل Plugin Commands أو Hooks أو بدء MCP servers.
- حدود التنفيذ: 25 جولة، 64 استدعاء أداة، 300 ثانية، 64 KiB للمدخل/المخرج، 256 KiB لملف Agent، 512 KiB إجمالي نواتج الأدوات، و4096 output tokens.

## 4. Structured Handoff والإلغاء

- AgentHandoffEnvelope يستخدم schemaVersion=1.
- يسجل هوية Plugin/Agent وsource digest وtask digest والنتيجة وresult digest والتوقيت والاستخدام وحالة النتيجة.
- الحالات تشمل success/denied/failed/cancelled/timed_out.
- حدود العقد: 64 KiB للنتيجة، 512 KiB للـEnvelope، و32 Artifact reference.
- يمر الـEnvelope عبر بنية ToolCall القائمة؛ لا توجد قاعدة بيانات موازية ولا تُنسخ bytes للـArtifacts داخل الـEnvelope.
- عند إلغاء Generation الأب يُلغى طلب Agent الجاري؛ كما يتعامل المنفذ مع timeout ويحرر مؤقتات/مستمعات الإلغاء.

## 5. CI وسجل البناء

### CI #241 — آخر تحقق ناجح

[فتح GitHub Actions #241](https://github.com/m5ham3ds/KELIVO/actions/runs/46270882088)

- رأس التشغيل: 98d47639f6300ce84ddf8271023c311350734922.
- Android audit/build: **43/43 خطوة ناجحة**.
- Report job: **9/9 خطوات ناجحة**.
- Flutter Analyze: نجاح.
- Phase 14F bounded read-only Agent/Command frontmatter + Plugin inventory: **15 اختباراً ناجحاً**.
- Android JVM/Robolectric: نجاح.
- Phase 13P Android Emulator E2E: نجاح.
- ARM64 APK build وABI verification وSHA-256 وArtifact upload: نجاح.
- لا توجد خطوات فاشلة أو متخطاة في الوظيفتين.

**APK #241**
- الاسم: Kelivo-Android-arm64-v8a-1.3.4+84-release.apk.
- الحجم: 41,976,379 bytes.
- ABI: arm64-v8a.
- SHA-256: 267724cdc8e15fbadd8b03fc1324f70f6c808b94841d4e401abbd60f1c899c0e.
- APK Artifact: 15314044514.
- Build report: 15315101339.
- Raw diagnostics: 15314886782.

**حد الدليل:** خطوة Phase 14F في #241 شغّلت plugin_prompt_descriptor_test.dart وplugin_manifest_service_test.dart. لم يظهر في الـworkflow اختبار مخصص يستدعي AgentExecutor.execute أو round-trip لـAgentHandoffEnvelope أثناء runtime. Analyze ونجاح APK لا يعوضان هذا الاختبار.

## 6. ما تبقى لإغلاق 14F

1. اختبارات Agent runtime: موافقة مستقلة، رفض Plugin بحالة installed/disabled، تطابق digest، tool allowlist، رفض privilege escalation، تطبيق disallowedTools، حدود الجولات والاستدعاءات والمخرجات، timeout، cancellation، والفشل.
2. اختبارات Handoff: serialization/deserialization، schema version، حدود الحجم، digest integrity، حالات denied/failed/cancelled/timed_out، وعدم تسريب الأسرار أو نصوص/بيانات حساسة غير لازمة.
3. Hook registry typed للأحداث المسموحة، ترتيب حتمي، timeout، failure isolation وسياسة إيقاف؛ كل Hook معطل افتراضياً.
4. Plugin Commands وHook commands: manifest gates، موافقة قبل كل عملية ذات side-effect، وربط التنفيذ بالـRuntime والصلاحيات الحالية؛ لا arbitrary process execution.
5. ربط تقدم Agent وأحداث الجولات والأدوات برسالة المحادثة.
6. ربط Artifact references بمصدر Artifact Ledger الفعلي بدلاً من إبقائها قائمة مراجع فارغة.
7. إعادة تشغيل CI المتخصص ثم مراجعة APK/ABI/metadata قبل قرار القبول.

## 7. قرار التسلسل

- Phase 14F ما زالت مفتوحة.
- لا يبدأ Phase 14G قبل إغلاق جميع بنود 14F وبوابات القبول المذكورة في الخطة.
- العمل التالي يبقى على main فقط؛ لا تنشئ فرعاً أو فرع اختبار.
- لم أضف ملفات اختبارات أو أغير كود التطبيق في مزامنة الوثائق هذه.
