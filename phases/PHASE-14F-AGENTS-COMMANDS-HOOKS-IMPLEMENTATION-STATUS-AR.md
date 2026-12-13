## قرار القبول النهائي — CI #309، 12 ديسمبر 2026

<badge>مقبولة نهائياً</badge>

**الحالة: Phase 14F مغلقة.** اجتاز CI #309 التشغيل كاملاً على الالتزام `9034ec84609496aeac679f7ff11792f13fbdb453` في `main`. نجحت وظيفتا Android ARM64 audit/build وجمع السجلات ونشر تقرير Markdown، وجميع البوابات التي شُغّلت.

[CI #309](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555)

### ما تحقق في #309

- Flutter Analyze وEnvironment install lifecycle وPhase 14A/14B/14E/14F: نجاح.
- Plugin Command runtime وAgentExecutor وStructured Handoff وArtifact Ledger وHook Manifest/Registry/runtime/approval: نجاح.
- أُصلحت حدود تفويض الأدوات المتداخلة: نطاق الوكيل الابن ينتقل عبر Parent Tool Gateway كتقاطع غير قابل للتوسيع؛ Hook MCP وHook Command يُرفضان عندما لا تكون الأداة ضمن allowlist المفوّضة.
- اختبار Tool Registry الجديد يثبت أن انتقال الاستدعاء من البوابة الابنة إلى بوابة الأب لا يوسّع الصلاحيات.
- اختبارات Gemini/OAuth وRemote Skills 14C.4 وSkill-owned MCP/STDIO 14D والحزم المحلية: نجاح.
- Android JVM/Robolectric وPhase 13P Emulator E2E: نجاح.
- بناء Android ARM64 وABI verification وSHA-256 ورفع Artifacts: نجاح.

### APK — CI #309

- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **42,072,375 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `c0768b186edbe9cbec052f45bdafce49f522845d8510773b7862aa3e909b9fcc`.
- APK Artifact ID: `16643214195`؛ [تنزيل APK](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643214195).
- Build report Artifact ID: `16643616301`؛ [تقرير البناء](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643616301).
- Raw diagnostics Artifact ID: `16643821344`؛ [السجلات الخام](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643821344).

**حدود التحقق:** workflow لا يشغّل كامل Flutter root unit/widget suite ولا جميع runners التاريخية 13E–13O. كما أن APK عند غياب `android/key.properties` لا يثبت توقيع تحديث ثابت أو ترقية فوق نسخة مثبتة؛ يبقى ذلك مانع إصدار مستقلاً.

**قرار المرحلة:** اكتملت شروط قبول 14F، وأُغلقت رسمياً بعد CI #309. بدأ العمل على Phase 14G وفق تقرير [PHASE-14G-IMPLEMENTATION-STATUS-AR.md](PHASE-14G-IMPLEMENTATION-STATUS-AR.md). لا فروع جديدة؛ العمل على `main` فقط.

---

# Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

## السجل التاريخي — الحالة المرجعية بعد CI #303، 11 ديسمبر 2026

**الحالة: نشطة وغير مقبولة نهائياً.** اجتاز CI #303 جميع وظائف وخطوات التحقق على `main` commit `8b4dc77878cbfaad46090585b2d6faa44df31601`، بما فيها Flutter Analyze وEnvironment lifecycle وPhase 14A/14B/14E/14F وGemini/OAuth وRemote Skills 14C.4 وSkill-owned MCP/14D STDIO والحزم المحلية وAndroid JVM/Robolectric وPhase 13P Emulator وبناء APK ARM64 ورفع Artifacts. رابط التشغيل: [CI #303](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981).

### ما ثبت نجاحه في CI #303

- **Phase 14F: 102 اختباراً عبر 15 ملفاً**؛ تشمل Plugin Command descriptors/runtime/integration، AgentExecutor، Structured Handoff، Artifact Ledger، Hook Registry/Manifest lifecycle/runtime/approvals، ToolCall persistence وواجهة Handoff.
- **Tool Registry/ToolHandler: 110 اختبارات ناجحة**؛ يتضمن اختبار التكامل `Plugin Hook MCP runtime approval` حالات الموافقة اليدوية، وإلغاء المحادثة أثناء انتظار الموافقة، وتعطيل Plugin أثناء انتظار الموافقة. في الحالتين السلبيتين تم منع استدعاء MCP ولم تبق موافقات معلقة.
- Plugin Command Runtime يتحقق من أن الإضافة enabled، ومن المسار المثبت ورفض symlink وبصمة الملف؛ وتعيد خدمة إنشاء الرسائل التحقق من المصدر قبل حقن prompt الأمر في المحادثة.
- AgentExecutor يستخدم Parent Tool Gateway مع allowlist مقيدة، وموافقة مستقلة وحدود runtime وإلغاء ومنع nested spawn. Artifact Ledger ينسخ الملفات إلى snapshots خاصة، ويعيد التحقق من SHA-256 عند القراءة؛ واجهة Handoff لا تعرض task أو raw tool arguments.
- Hook `mcp_tool` وحده يملك callback تنفيذي حالياً. الموافقة اليدوية مربوطة ببصمتي Plugin وHook، وتُعاد مراجعة route والحالة والبصمات مباشرة قبل الأثر الجانبي.

### فجوة قبول 14F المتبقية

- اختبار `runs approved MCP handlers only and leaves command handlers inert` يثبت أن Hook `command` ما زال inert. أنواع `http` و`prompt` و`agent` تبقى inert أيضاً.
- بند Hook command execution في الخطة يتطلب Runtime مقيداً وapproval وmanifest/permission gates؛ هذا الجزء غير منفذ بعد. لا يجوز اعتبار نجاح CI أو نجاح Hook MCP بديلاً عن هذا البند.
- يلزم بناء Hook command adapter آمن لا يقبل shell fragments حرة أو تنفيذ child process اعتباطياً، ويرتبط بموافقة يدوية لكل تشغيل حتى في Full Access، وبصلاحيات الأب والإلغاء والمهلة والتحقق من المصدر.
- يلزم إضافة اختبارات إيجابية وسلبية تغطي deny/approval، source mutation، plugin disable، timeout/cancellation، recursion، ومنع تجاوز Parent Gateway. ثم إعادة تشغيل CI وقبول 14F صراحة.

### Android ARM64 artifact — CI #303

- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **42,067,703 bytes**؛ ABI `arm64-v8a` فقط.
- SHA-256: `1a06df23c8d89edf0d7b3ad38a179be81014ade41f0fd64c4d145e9fe4b45834`.
- APK Artifact ID: `16476752027`؛ [APK](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16476752027).
- Build report Artifact ID: `16477486322`؛ [التقرير](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16477486322).
- Raw diagnostics Artifact ID: `16477276330`؛ [السجلات الخام](https://github.com/m5ham3ds/KELIVO/actions/runs/48688521981/artifacts/16477276330).

**حدود التحقق:** CI #303 لا يشغّل كامل Flutter root unit/widget suite ولا كل runners التاريخية 13E–13O. كما أن APK CI عند غياب `android/key.properties` لا يثبت توقيع تحديث ثابت أو ترقية فوق نسخة مثبتة.

**قرار المرحلة:** CI #303 ناجح ولا توجد خطوة CI فاشلة تحتاج إصلاحاً. مع ذلك تبقى 14F مفتوحة بسبب Hook command runtime غير المنفذ؛ 14G لم تبدأ. يستمر العمل على `main` فقط، دون إنشاء فرع جديد.

---

## الحالة التاريخية بعد CI #281 — 7 ديسمبر 2026

**الحالة:** Phase 14F نشطة وغير مقبولة نهائياً. اجتاز CI #281 الالتزام `2ab442738af2eb7071097c965e9a84f0ac5ad492` بنجاح، واجتازت بوابة Phase 14F **76 اختباراً عبر 11 ملفاً**. الوظيفتان الرئيسيتان وكل الخطوات المنفذة انتهت بنجاح.

- نجح Flutter Analyze وAndroid JVM/Robolectric (`BUILD SUCCESSFUL in 5m 13s`) وPhase 13P Emulator E2E وبناء ARM64 ورفع التقرير والسجلات.
- نجح الاختبار `Agent Handoff result survives ToolCall persistence and database reload`. ثبت حفظ ToolCall/Envelope وإعادة تحميله من SQLite؛ لا نعيد هذا الاختبار بلا تغيير يمس العقد.
- #279 فشل عند nullable String واحدة في `chat_message_widget.dart`، وعولجت في `594803c1`.
- #280 فشل في اختبارَي بطاقة Handoff، وعولجا في `2ab4427`.
- التفاصيل في [تقرير CI #278–#281](CI-278-281-VERIFICATION-AND-PHASE-14F-STATUS-2026-12-07-AR.md).

### المتبقي لقبول 14F بعد CI #281

1. تنفيذ Plugin Commands عبر مسار المحادثة وAgent/Tool Registry مع التحقق من Plugin enabled وsource digest والموافقة اليدوية؛ `allowed-tools` تبقى metadata ولا تمنح grants.
2. إكمال Hook command runtime آمن؛ فهرس Manifest والموافقات الدائمة الحالية inert ولا تنشئ callbacks.
3. ربط مراجع Handoff بمصدر Artifact Ledger فعلي والتحقق من وجود كل Artifact وبصمته.
4. توصيل Agent progress والجولات واستدعاءات الأدوات بواجهة المحادثة دون تسريب المهمة أو الملفات أو الأسرار.
5. اختبارات ToolHandler تكاملية لتغيير/تعطيل Plugin أثناء الموافقة، وفشل/إلغاء Hook، ورفض privilege escalation وعدم تجاوز Parent Gateway.
6. بوابة قبول نهائية بعد استكمال البنود ثم قرار صريح بقبول 14F.

لا يُعاد تنفيذ AgentExecutor أو Hook Registry/approval tests التي اجتازت #281. لا يبدأ 14G قبل الإغلاق الرسمي لهذه القائمة.

## سجل تاريخي — الحالة المرجعية بعد CI #276، 6 ديسمبر 2026

**الحالة:** Phase 14F نشطة وغير مقبولة نهائياً. اجتاز CI #276 الالتزام `c6749d91a234af093e8854e0f71a6e9bb32f2c95` بنجاح. نجحت بوابات Flutter Analyze وPhase 14F وAndroid JVM/Robolectric وPhase 13P Emulator وبناء ARM64 ووظيفة التقرير. تفاصيل التشغيل في [CI #276](https://github.com/m5ham3ds/KELIVO/actions/runs/47599089383).

### تدقيق إضافي لبيانات Frontmatter — إصلاح أمني قيد التحقق

- كشف فحص إعادة الاستئناف أن `PluginPromptDescriptor` كان يسجل أسماء بعض الحقول ضمن `ignoredPluginFields` لكنه ينسخ قيمها أيضاً داخل `frontmatter` المحفوظ.
- عُدّل المحلل ليحذف قيم الحقول غير المدعومة من البيانات المستمرة: Agent `hooks` و`mcpServers` و`permissionMode` و`initialPrompt`، وCommand `hooks` و`shell`. تبقى أسماء الحقول في قائمة التجاهل للتحذير.
- أضيفت اختبارات تمنع ظهور أوامر Hook أو قيم MCP أو Permission Mode داخل JSON المحفوظ.
- هذا التعديل لا ينفذ Hooks ولا يمنح `allowed-tools` صلاحيات. حالة التحقق ستُحسم بعد CI التالي.

### ما اكتمل منذ CI #247

- أضيف `PluginHookManifest` لتحليل Hook manifests إلى metadata محدودة وخاملة.
- أضيف `PluginHookRegistry` للأحداث الداخلية، مع disabled-by-default، وموافقة صريحة ومطابقة source digest، وترتيب حتمي، وحدود زمنية وسياقية، وعزل للفشل، ومنع recursion.
- رُبط `AgentExecutor` بسجل Hooks المشترك على مستوى التطبيق.
- يرسل `agentStart` بعد الموافقة اليدوية فقط، ويرسل `agentComplete` عند الإنهاء، مع بيانات وصفية لا تحمل نص المهمة أو محتوى الملفات.
- اجتازت مجموعة Phase 14F **56 اختباراً** في CI #266 عبر ستة ملفات؛ واجتاز Flutter Analyze وAndroid JVM/Robolectric ومحاكي 13P وبناء APK ARM64.
- تم إصلاح مسار Maven Central: #264 فشل بسبب HTTP 429 أثناء تنزيل الاعتماديات، و#265 أُلغي قبل مرحلة الاختبارات، ثم نجح #266 بعد توسيع المرآة والتحقق من سياسة التوجيه.

### تكامل Hook Manifest مع Registry — فهرس أحداث خامل

- أضيف `PluginHookManifestAdapter` لربط أسماء الأحداث الخارجية المسموح بها فقط: `SessionStart` و`PreToolUse` و`PostToolUse` و`Stop` بالأحداث الداخلية المقابلة.
- الأحداث غير المعروفة لا تُحوّل بالتخمين، بل تظهر ضمن `unmappedEventNames`.
- أضيفت سجلات `PluginHookManifestBinding` إلى فهرس منفصل داخل `PluginHookRegistry`. هذه السجلات تحمل هوية Plugin وHook وبصمة ملف Hooks وأعداد المجموعات/المعالجات فقط؛ ولا تحمل أوامر أو Prompts أو URLs أو matcher payloads.
- إعادة المزامنة تستبدل بصمات Manifest القديمة، وتعطيل Plugin يزيل فهرس أحداثه.
- **قيد أمني مقصود:** الفهرس ليس Hook callback. لا يدخل في dispatch ولا يمكن تفعيله عبر `enable` قبل تسجيل callback موثوق منفصل. لذلك لم تُفتح أوامر `command/http/mcp_tool/prompt/agent` بعد، ولم تُنشأ موافقات دائمة بعد.
- أضيفت ستة اختبارات محوّلة تغطي allowlist، والأحداث المجهولة، ورفض metadata غير الصالحة، وتحديث digest، وتعطيل Plugin، وعدم قابلية الفهرس للتنفيذ. سيُحسم قبولها في CI التالي.

### موافقات Hook الدائمة — اجتازت CI #276

- يراقب `PluginHookManifestLifecycleService` سجل Plugins ومخزن الموافقات، ويعيد بناء الفهرس الخامل عند بدء التطبيق.
- أضيف سجل دائم منفصل لموافقة المستخدم على كل حدث، مربوط بهوية Plugin وHook واسم الحدث وبصمتي Plugin package وملف Hook.
- لا تُستعاد إلا الموافقات التي تطابق البصمتين الحاليتين حرفياً؛ تغيير المصدر يسحب الموافقات القديمة تلقائياً، وحذف Plugin يزيل جميع موافقاته.
- تعطيل Plugin يخفي أحداثه من الفهرس مع الاحتفاظ بموافقاته المطابقة؛ إعادة التفعيل تستعيد الفهرس وفق الموافقات القائمة.
- صفحة Plugins تعرض الأحداث المدعومة وتسمح بالموافقة أو السحب بعد تأكيد المستخدم. الموافقة لا تشغّل handler ولا تفعّل callback.
- اجتازت اختبارات إعادة التحميل والتفعيل والتعطيل والإزالة وتغيير البصمات ومخزن الموافقات. لا يزال الفهرس inert ولا يحتوي callbacks.

### تعزيز سلامة الموافقات — متابعة بعد CI #276

- مفاتيح الموافقة الجديدة مشتقة من SHA-256 لهوية Plugin وHook معاً لمنع تصادم الحدود، مع قراءة مفاتيح الإصدار الأول وترحيلها عند إعادة الموافقة.
- إعادة المزامنة تشمل Plugin IDs الموجودة في سجل الموافقات، فتزيل موافقات Plugins المحذوفة قبل بدء العملية الحالية.
- عند خطأ أي stream تُمسح اللقطتان المؤقتتان ويُفرغ الفهرس؛ لا يمكن إعادة بنائه إلا بعد وصول اللقطتين الحديثتين.
- الواجهة تعيد قراءة Plugin والمكونات والتحقق من حالة enabled والبصمتين قبل وبعد نافذة تأكيد الموافقة، ولا تسمح بالموافقة الجديدة لإضافة معطلة.
- أضيفت اختبارات تصادم المفاتيح، وترحيل مفاتيح الإصدار الأول، وإزالة الموافقات اليتيمة عند بدء التطبيق. تنتظر هذه المتابعة CI الخاص بها.

### ما بقي لقبول 14F

1. توصيل الموافقات المقيدة بالبصمات مع Runtime التنفيذي عند بنائه؛ الفهرس والموافقة يظلان غير تنفيذيين ولا يمنحان callback تلقائياً.
2. تنفيذ Plugin Commands وHook commands فقط عبر Runtime وpermission gateway الموجودين، مع manifest/approval gates ورفض أي arbitrary shell/process execution.
3. إثبات Handoff end-to-end: توليد envelope من Agent runtime، حفظه مع ToolCall في المحادثة، إعادة تحميله والتحقق من schema وdigest والحالات.
4. توصيل Agent progress والجولات والأدوات بواجهة المحادثة دون كشف المهمة أو الملفات أو الأسرار.
5. ربط Artifact references بمصدر Artifact Ledger فعلي والتحقق من وجود كل مرجع وبصمته.
6. اختبارات تكامل من ToolHandler تشمل رفض Plugin غير المفعّل/تغيره أثناء approval، وإلغاء/فشل Hook وعدم تجاوز الصلاحيات.
7. إعادة تشغيل بوابات CI المتخصصة وتحديث قرار القبول بعد التحقق.

**لا يُعاد تنفيذ** AgentExecutor runtime أو Hook Registry unit tests التي اجتازت #266. و14G لم تبدأ ولا تبدأ قبل إغلاق هذه القائمة.


**الحالة المرجعية — مراجعة 3 ديسمبر 2026:** Phase 14F **مستمرة وغير مقبولة بعد**. رأس `main` الحالي هو `79ba6507ff7d996e8d09e30c33534896cd439f15`، وآخر تشغيل موثق هو CI #247 بتاريخ 30 نوفمبر 2026 ونتيجته نجاح كامل. اجتازت بوابة Phase 14F فيه 27 حالة، بما فيها 12 اختباراً مستقلاً لعقد Structured Handoff serialization/deserialization. لا تزال اختبارات `AgentExecutor.execute` runtime وHooks وPlugin Commands والتكاملات النهائية مطلوبة قبل الإغلاق.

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

## 5. سجل تاريخي حتى CI #247 — استُبدل المرجع الحالي بتحديث 6 ديسمبر

### CI #247 — آخر تحقق ناجح

[فتح GitHub Actions #247](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049)

- رأس التشغيل: `79ba6507ff7d996e8d09e30c33534896cd439f15` على `main`.
- وقت التشغيل المسجل: 30 نوفمبر 2026، من 20:27:14 إلى 20:53:33 UTC.
- خطوات خط الأنابيب الأساسية: **37/37 ناجحة**؛ كما اكتملت خطوات الإعداد والتنظيف اللاحقة بنجاح.
- وظيفة جمع السجلات وإنشاء التقرير ورفعه اكتملت بنجاح.
- Flutter Analyze وAndroid-only audit والتوطين العربي: نجاح.
- Environment lifecycle وPhase 14A و14B و14E و14F: نجاح.
- Gemini/OAuth وRemote Skills 14C.4 وMCP/STDIO 13Q/14D: نجاح.
- Android JVM/Robolectric وPhase 13P Emulator E2E: نجاح.
- ARM64 APK وABI verification وSHA-256 ورفع Artifact: نجاح.
- لا توجد خطوة CI فاشلة.

**Phase 14F في #247 — 27 اختباراً ناجحاً**
- `plugin_prompt_descriptor_test.dart`: 6 حالات Agent/Command descriptors.
- `agent_handoff_test.dart`: 12 حالة لعقد Structured Handoff، تشمل round-trip، terminal outcomes، عدم حفظ task/prompt، schema version، result digest، حدود الأحجام، Artifact references، وصحة error fields.
- `plugin_manifest_service_test.dart`: 9 حالات جرد/استيراد/تحديث/rollback/رفض المسارات الخطرة وعدم تنفيذ Scripts عند inspection/install.
- الإجمالي: **27 اختباراً ناجحاً**.

**APK #247**
- الاسم: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **41,976,783 bytes**.
- ABI: `arm64-v8a` فقط.
- SHA-256: `f5004b0c2853a59371afb54bae00f5aa26d286d10521bb07e57c45aa2567ed23`.
- APK Artifact: [15422942162](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049/artifacts/15422942162).
- Build report Artifact: [15423361783](https://github.com/m5ham3ds/KELIVO/actions/runs/46506189049/artifacts/15423361783).

**حدود الدليل:** نجاح #247 يثبت تنفيذ الاختبارات المدرجة أعلاه فقط. لا يوجد اختبار runtime مخصص يستدعي `AgentExecutor.execute` ويغطي authorization وenabled/disabled Plugin وsource digest وtool allowlist ومنع privilege escalation والحدود والمهلة والإلغاء والفشل. كما لا توجد بعد بوابة قبول مكتملة لـHook registry أو Plugin Commands/Hook commands، ولا تكامل تقدم Agent وArtifact Ledger. نجاح Handoff model tests لا يعادل إثبات Handoff end-to-end. لذلك تظل Phase 14F مفتوحة ولا يبدأ 14G بعد.

**ملاحظات تشغيلية:** سجل المحاكي يظهر محاولات ADB غير ناجحة أثناء بدء التشغيل، ثم بدأ daemon واستمرت اختبارات Android Emulator حتى نجاح Phase 13P E2E. هذه رسائل استرداد أثناء bootstrap وليست خطوة CI فاشلة. كما أن CI لا يشغّل كامل Flutter root unit/widget suite ولا كل runners التاريخية 13E–13O. ومشكلة Release signing الثابت وتحديث APK فوق نسخة مثبتة ما زالت مانع إصدار مستقلاً.

## 6. الفجوات المسجلة قبل CI #266 (مرجع تاريخي)

1. اختبارات Agent runtime: موافقة مستقلة، رفض Plugin بحالة installed/disabled، تطابق digest، tool allowlist، رفض privilege escalation، تطبيق disallowedTools، حدود الجولات والاستدعاءات والمخرجات، timeout، cancellation، والفشل.
2. استكمال قبول Handoff في سياق runtime: ربط نواتج AgentExecutor الفعلية بالـEnvelope المحفوظ في ToolCall، والتحقق من round-trip بعد إعادة تحميل المحادثة، وسلامة Artifact references وعدم تسريب الأسرار. اختبارات النموذج المستقلة لهذه البنية اجتازت 12 حالة في CI #247.
3. Hook registry typed للأحداث المسموحة، ترتيب حتمي، timeout، failure isolation وسياسة إيقاف؛ كل Hook معطل افتراضياً.
4. Plugin Commands وHook commands: manifest gates، موافقة قبل كل عملية ذات side-effect، وربط التنفيذ بالـRuntime والصلاحيات الحالية؛ لا arbitrary process execution.
5. ربط تقدم Agent وأحداث الجولات والأدوات برسالة المحادثة.
6. ربط Artifact references بمصدر Artifact Ledger الفعلي بدلاً من إبقائها قائمة مراجع فارغة.
7. إعادة تشغيل CI المتخصص ثم مراجعة APK/ABI/metadata قبل قرار القبول.

## 7. قرار التسلسل بعد CI #281

- Phase 14F ما زالت مفتوحة وغير مقبولة نهائياً.
- Handoff ToolCall persistence وإعادة تحميله اجتازا اختبار SQLite في #281؛ لا تُعد هذه الخطوة من البداية.
- الخطوة الوظيفية التالية هي تنفيذ Plugin Command runtime فوق ToolHandler/Parent Tool Registry الحالي، بعد تثبيت عقد الموافقة والتحقق من enabled state/source digest، لا عبر تشغيل Markdown كنص shell.
- بعد ذلك يُستكمل Hook callback runtime المقيد، ثم Artifact Ledger وAgent progress واختبارات الصلاحيات الشاملة.
- لا يبدأ Phase 14G قبل استكمال شروط قبول 14F.
- العمل على `main` فقط؛ لا فرع جديد ولا فرع اختبار.
- مانع توقيع APK والتحديث فوق النسخة المثبتة مستقل عن قبول 14F وما زال مفتوحاً.
