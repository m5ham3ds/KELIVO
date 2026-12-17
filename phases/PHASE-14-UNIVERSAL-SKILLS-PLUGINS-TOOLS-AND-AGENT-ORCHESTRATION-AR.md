# PHASE 14 — Universal Skills, Plugins, Tools & Agent Orchestration

**الحالة المرجعية — 17 ديسمبر 2026 بعد CI #314:** Phase 14A–14D مقبولة عبر CI #162/#164/#199/#204، وPhase 14E مقبولة عبر CI #233، وPhase 14F مغلقة بعد CI #309. الشريحة 14G.1 مقبولة عبر CI #312، و14G.2 مقبولة عبر CI #314 بما فيها Extension Registry lifecycle وبصمة ملف Manifest الفعلية والتحقق بعد الموافقة وAndroid JVM/Robolectric وEmulator وبناء APK ARM64 ورفعه. الشريحة 14G.3 تضيف Tool Registry/Parent Gateway integration وتنتظر CI مستقل. [CI #314](https://github.com/m5ham3ds/KELIVO/actions/runs/49667261522).
**خط الأساس:** 9abb9dcc40881b005902265fdbd86d93248cb906 — KELIVO 1.3.4+84، Flutter 3.47.6، Android ARM64.
**المبدأ:** تطوير الأنظمة القائمة وإضافة adapters مستقلة؛ لا استبدال النواة ولا إدخال Runtime إلزامي غير مناسب لـAndroid.

## 1. الهدف العام

تحويل KELIVO من منظومة قادرة على استيراد Skill وتشخيصها وتشغيل بعض local scripts إلى منصة قابلة للتوسعة تتعامل بوضوح مع:
- Skills: تعليمات وملفات وprocedures قابلة للتحميل عند الحاجة.
- Plugins: حزم تجمع Skills وCommands وAgents وHooks وMCP server declarations.
- Tools: أدوات native وCLI وMCP وBrowser وHTTP/API مع schemas وexecutors وصلاحيات.
- Agents/Subagents: وحدات متخصصة مع حدود سياق وميزانية تنفيذ وتفويض آمن.
- Workflows: DAGs وعقود ملفات ونتائج قابلة للتحقق.
- Runtime: تهيئة الاعتماديات وملفات التشغيل والموافقات والإلغاء وتسجيل النتائج.

يجب أن يتعامل النظام مع القدرة المعلنة والقدرة القابلة للتنفيذ كحالتين مختلفتين. لا يعني وجود ملف أو manifest أن KELIVO يستطيع تشغيله.

## 2. نموذج الكيانات والعقود

### 2.1 Skill
المحتوى القياسي: SKILL.md + supporting files. يجب أن يحافظ KELIVO على الأصل كما هو، ويخزن مصدره وبصمة الملفات وحالة التوافق. تعليمات Skill لا تمنح صلاحيات ولا تشغل سكربتاً تلقائياً.

### 2.2 Plugin
حزمة ذات plugin.json أو manifest متوافق، وقد تضم:
- skills/ أو Agent Skills folders.
- commands/ وslash commands.
- agents/ وSubagent descriptors.
- hooks/ وأحداث دورة الحياة.
- .mcp.json أو MCP server declarations.
- scripts/ وassets/references.

يتم حفظ unknown fields وملفات المصدر؛ ويكون التحليل read-only أولاً. لا يبدأ Hook أو خادم أو سكربت لمجرد تثبيت Plugin.

### 2.3 Tool
لكل Tool:
- ID ثابت وnamespace يحدد مصدره/الـPlugin/الخادم.
- input/output schema وإصدارها.
- capability kind وexecutor adapter.
- declared permissions وحدود الحدث/النطاق.
- timeout/cancellation وoutput limit.
- provenance digest وlifecycle.
- سياسة model exposure: direct/deferred/hidden، وليست هي نفسها صلاحية التنفيذ.

### 2.4 Agent / Subagent
ملف تعريفي يحدد المهمة والتعليمات والأدوات المسموحة ومصادر السياق وميزانية tokens/وقت/استدعاءات. الوكيل الفرعي لا يرث كل صلاحيات الوكيل الأب تلقائياً؛ يجب أن تكون capabilities مفوضة وصريحة.

### 2.5 Hook
مستمع لأحداث محددة مثل SessionStart وBeforeTool/AfterTool وStop وSubagent lifecycle. لا تُفعّل Hooks الخارجية تلقائياً، ويجب أن تكون disabled-by-default إلى أن يراجع المستخدم مصدرها وأحداثها وصلاحياتها.

## 3. ترتيب المراحل التنفيذية

### PHASE 14A — Progressive Skill Discovery & Lazy Instruction Loading

**الأولوية الأولى؛ تحسين الموجود بدلاً من إضافة مدير جديد.**

النطاق:
1. بناء فهرس metadata خفيف للمهارات المثبتة: ID/name/description/tags/source digest/readiness/lifecycle.
2. الاعتماد على extension_search الموجودة في البحث عن المهارات المخفية خلف حد العرض، وإظهار طريقة استخدامها للنموذج بوضوح.
3. تحويل skill_compose إلى مرحلتين: metadata/frontmatter أولاً، ثم قراءة تعليمات SKILL.md للمرشحين الذين اختيروا فقط.
4. بقاء frontmatter contracts/dependencies/conflicts/platforms/permissions وmanifest completeness وsource digest متاحة أثناء التخطيط.
5. بعد التحميل الفعلي، إعادة حساب instruction token estimate؛ إذا تجاوز السياق budget، يكون الناتج blocked ولا تُحقن تعليمات مبتورة أو غير متحققة.
6. تحميل references/ وassets/ فقط عندما يطلبها workflow أو أداة الملف؛ لا تُحمل سكربتات/أصول إلى prompt بلا حاجة.
7. عدم تغيير نتائج explicit/all_enabled/default modes أو ترتيب dependency DAG بدون اختبارات تكافؤ.

**المخرجات:** metadata index، progressive planner، lazy load contract، اختبارات performance/selection parity.
**بوابة القبول:** إثبات أن عدد القراءات الكاملة يساوي Skills المختارة لا جميع المرشحين؛ اختيار Skill رقم 21+ عبر البحث؛ الحفاظ على النتائج/الصلاحيات/DAG؛ رفض stale digest؛ احترام context budget؛ لا script/network/package/MCP action أثناء compose.

### PHASE 14B — Plugin Manifest & Component Registry

النطاق:
1. تعريف Dart model/validator لـPlugin manifest مع إصدار schema وsource provenance.
2. توافق قراءة Claude plugin directory structure: .claude-plugin/plugin.json، commands/، agents/، skills/، hooks/hooks.json، .mcp.json، وscripts/.
3. تحويل component paths إلى relative safe paths تحت Plugin root فقط؛ منع absolute paths وtraversal/symlinks.
4. دمج سجل المكونات في ExtensionRecord وExtensionRegistryRepository دون إزالة سجلات Skills الحالية.
5. إبقاء مكونات Plugin كـdescriptors بعد import/inspect. يدعم UI عرض كل Component وحالته.
6. تحذيرات واضحة للـmanifest غير المدعوم، وليس silent dropping.
7. تثبيت/تحديث/حذف Parent Plugin بشكل transaction-safe، مع الاحتفاظ بمحتوى كل Skill/Component الأصلي وبـrollback.

**ما لا يدخل:** لا تشغيل Commands/Hooks أو تشغيل MCP تلقائي عند تثبيت/تفعيل Plugin.
**بوابة القبول:** fixtures من أمثلة Plugin حقيقية، مسارات خبيثة، duplicate names، unknown fields، paths غير موجودة، إلغاء التثبيت/rollback، عدم تنفيذ أي أمر خلال import/inspect.

### PHASE 14C — MCP Base Protocol Compatibility & Skills over MCP

النطاق:
1. تدقيق التغييرات بين revisions 2025-11-25 و2026-07-28: initialize/session semantics، stateless transport، capability discovery، cancellation، HTTP headers، OAuth، resource reads.
2. دعم عدة revisions مع version negotiation واختبارات per-version؛ لا حذف دعم السيرفرات القديمة.
3. إضافة discovery للامتداد io.modelcontextprotocol/skills فقط عند إعلانه من الخادم.
4. إضافة typed skills/list وskills/get، pagination، TTL/cache scope، وresource manifest.
5. قراءة resources/read lazily والتحقق من size وSHA-256 وfrontmatter قبل تحميل Skill.
6. الهوية تكون pair(server identity, skill URI)، لا URI فقط. يجب ألا تطغى remote Skill على local Skill باسم مماثل.
7. approval binding إلى server identity + URI + complete resource digest set؛ تغير manifest يبطل الموافقة.
8. رفض/تحذير resources: dynamic حسب سياسة الثقة؛ وعدم معاملتها كمحتوى مضمون السلامة.
9. واجهة Remote Skills discovery metadata-first (14C.4) مع مصدر مُعرّف مسبقاً، HTTPS/DNS/IP pinning، موافقة منفصلة قبل list وقبل كل resource read، وعدم عرض المحتوى remote كـMarkdown أو تنفيذه. اجتازت 19 اختباراً مخصصاً في CI #193.
10. دعم MRTR / `InputRequiredResult` في 14C.5 للطلبات الثلاثة المسموح بها فقط (`prompts/get` و`resources/read` و`tools/call`)، مع capability-gated input handlers و`inputResponses` وrequest IDs جديدة وecho حرفي لـ`requestState` وحدود anti-loop.
11. دعم `subscriptions/listen` في 14C.5 بفلتر object محدد الحقول، وإقرار مرتبط بـ`_meta.subscriptionId`، وعزل الإشعارات حسب الفلتر والمعرّف، وإغلاق منظم؛ HTTP يلغي stream بإغلاق POST، وSTDIO يرسل `notifications/cancelled`. لا GET stream ولا Last-Event-ID resume. رفض server-initiated JSON-RPC requests في 2026 مع إبقاء التوافق القديم؛ log level يصبح per-request metadata، و`ping` و`logging/setLevel` و`roots/list_changed` القديمة لا تُرسل في 2026.
12. إبقاء استيراد Remote Skill إلى Local Registry وSkill-owned MCP lifecycle خارج Phase 14C؛ import/provenance وSkill-owned servers تتبع 14D.

**بوابة القبول:** compatibility matrix لكل إصدار؛ mock servers مطابقة للمواصفة؛ pagination/partial lists/cache invalidation؛ stale digest/frontmatter mismatch؛ URI collision بين خادمين؛ nested skills؛ رفض الموارد الزائدة؛ no connection/list/read without explicit consent؛ SSRF/DNS rebinding/redirect/cross-origin credential tests؛ no automatic install or execution؛ MRTR positive/negative and retry-state tests؛ subscriptions/listen ack/filter/stream/cancel tests؛ legacy revision regression suite.

### PHASE 14D — Skill-owned MCP Lifecycle (تكامل STDIO الحقيقي وإغلاق 13Q.2–13Q.5)

**الحالة: مقبولة بالكامل بعد CI #204 على `main`.** Phase 13Q.2–13Q.5 backend/lifecycle tests اجتازت CI #199، ثم اجتازت Phase 14D الاختبارات التكاملية الحقيقية والعدائية في CI #204. هذه المرحلة لا تعيد كتابة `McpProvider` أو `SkillMcpConnectionService` أو `SkillMcpOwnerRegistry`؛ بل أضافت دليلاً تكاملياً مستقلاً عبر عملية STDIO حقيقية واختبارات خادم عدائي. التفاصيل في [تقرير قبول 14D](PHASE-14D-SKILL-OWNED-MCP-LIFECYCLE-ACCEPTANCE-AR.md).

النطاق:
1. تثبيت owner identity = Skill ID + source digest + capability ID + server ID، وبقاء التسجيلات disabled افتراضياً.
2. اختبار الموافقة قبل إنشاء عملية الخادم، وموافقة مستقلة لكل tool call، والتحقق من عدم إرسال أي طلب عند الرفض.
3. تشغيل خادم MCP benign كعملية child process عبر `WorkspaceStdioRuntime`، والتحقق من initialize و`tools/list` و`tools/call` وبيئة التشغيل المصغرة.
4. إثبات عدم تمرير Environment العامة أو الأسرار غير المصرح بها، وتنقيح القيم السرية من مخرجات الأدوات.
5. خادم عدائي يعيد أسماء أدوات مكررة، وخادم يعيد JSON Schema يحتوي remote `$ref`؛ يجب رفضهما قبل التعريض أو التنفيذ.
6. عند حذف Skill أو disconnect/revoke، يجب إنهاء العملية فعلياً، وإغلاق جلسة MCP، وحذف مجلد نسخة الجلسة وإبطال بيانات الدخول التابعة لها.
7. لا خادم HTTP بعيد مملوك لـSkill في هذه الشريحة؛ يبقى مرفوضاً حتى مراجعة DNS pinning/SSRF/redirect/host approval مستقلة.

**اختبارات التكامل المضافة إلى بوابة CI:** `test/core/providers/skill_mcp_real_process_test.dart`، ويجري تشغيلها مع اختبارات ملكية Skill MCP عبر `.github/scripts/run_phase13q_tests.sh`.

**حدود اختبار المضيف:** مشغل الاختبار يحاكي عقد `/workspace` mount على مضيف Linux ويشغّل child process حقيقياً ويتحقق من STDIO وPID/exit/cleanup. هذا إثبات IPC ودورة حياة على المضيف، وليس ادعاء sandbox kernel أو اختبار PRoot على هاتف فعلي.

**القبول:** اجتازت هذه البوابة CI #204 على `main`، وأعيد مرور الاختبارات ضمن CI #208. لذلك أُغلقت 14D وأصبح الانتقال إلى 14E مسموحاً. حدود الاختبار باقية: child process يعمل على مضيف Linux بعقد `/workspace` محاكى، وليس اختبار PRoot على هاتف فعلي أو إثبات عزل Kernel.

### PHASE 14E — Universal Tool Registry, Toolsets & Deferred Tool Exposure

**الحالة: مقبولة بالكامل بعد CI #233 على `main` commit `9d266e333455182c6556516e0ddf30b39268c1ca`.**

- **14E.1 — Registry foundation:** اجتازت CI #206 اختبارات Registry/Toolsets وnamespace collision وdirect/deferred/hidden وbudgets وfreeze/cancellation/output limits.
- **14E.2 — Turn-scoped integration:** اجتازت CI #208 تكامل Registry gateway مع دورة المحادثة وMCP route snapshot.
- **Assistant Toolsets:** اجتازت CI #227 واجهة الاختيار والحفظ والنسخ.
- **Conversation binding وprovider parity:** اجتازت CI #232؛ ثم أصلح CI #233 مسار البيانات غير الصالحة ليفشل مغلقاً إلى core-only بدلاً من fallback إلى قائمة المساعد الأوسع.
- **CI #233:** 42/42 build steps و9/9 report steps ناجحة؛ Android JVM/Robolectric وPhase 13P Emulator وARM64 APK كلها ناجحة.
- اختبارات التوافق عبر OpenAI Chat/Responses وClaude وGemini حافظت على تعريفات schema بعد التحويل والـoverrides.
- Toolsets وWorkspace/MCP/deferred exposure والحدود والـapproval/cancellation/route snapshot بقيت داخل Registry/ToolHandler الأصلي دون dispatcher موازٍ.

**APK قبول 14E — CI #233:** 41,951,527 bytes، ABI `arm64-v8a` فقط، SHA-256 `37bfb347c75d7298bca4f872d4affcfe1970a80473a8d21e67602ca4448dee3c`، Artifact ID `15278179763`.

**حدود الإثبات:** لا يشغّل CI كامل Flutter root unit/widget suite أو جميع runners التاريخية لـ13E–13O. Android Emulator لا يثبت Force Stop على هاتف فعلي. debug signing fallback عند غياب `android/key.properties` لا يمثل توقيع متجر، ومشكلة تحديث APK فوق نسخة مثبتة تبقى مانع إصدار مستقلاً.

**القرار:** 14E مغلقة؛ يبدأ العمل في 14F.

### PHASE 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

**الحالة: نشطة وغير مقبولة نهائياً بعد CI #303.** نجحت اختبارات Runtime وHandoff وArtifact Ledger وPlugin Commands وHook MCP، لكن Hook `command` execution ما زال فجوة ضمن نطاق المرحلة.

النطاق:
1. تحليل ملفات Markdown ضمن `agents/` و`commands/` وقراءة YAML Frontmatter بصيغة Plugin الفعلية.
2. الاحتفاظ باسم الملف كـfallback، وتمييز الحقول المدعومة والمجهولة والحقول التي تتجاهلها Plugin agents.
3. حفظ metadata فقط مع حدود قراءة؛ عدم حفظ prompt body في سجل المكونات أو اعتباره تعليمات موثوقة.
4. Agent executor فوق Tool Registry الموجود، وليس فوق shell مفتوح.
5. subagent scopes ومخرجات structured handoff وسياق محدود وbudget/timeout.
6. إسناد أدوات وصلاحيات لكل agent، والوكيل الأب يمنح least privilege فقط.
7. Hook registry لأحداث داخلية محددة، ordering وtimeouts وfailure policy؛ تبقى Hooks وCommands التنفيذية معطّلة حتى approval/runtime/manifest gating.
8. Hook command execution يمر عبر Runtime وapproval وmanifest وpermissions نفسها؛ لا arbitrary code injection.
9. منع recursion/unbounded spawn وعدد subagents وتكلفة tokens.

**المنفذ في أول شريحة:**
- محلّل محدود يقرأ حتى 64 KiB من بداية ملف Agent/Command ويتوقف عند نهاية Frontmatter.
- `commands/*.md` تقرأ حقول Command/Skill frontmatter المعتمدة، باستثناء `name` و`paths`.
- `agents/*.md` تقرأ الحقول المسموحة في Plugin agents؛ `permissionMode` و`hooks` و`mcpServers` و`initialPrompt` تُحفظ كحقول متجاهلة/غير مفعّلة.
- القيم `tools` و`allowed-tools` تبقى metadata ولا تمنح صلاحيات.
- Markdown body لا يُخزّن في metadata ولا يُنفّذ؛ الملفات الأصلية تبقى داخل Plugin directory مع digest.
- YAML malformed ينتج descriptor بحالة invalid وتحذير، ولا يمنح أي tool.

**بوابة القبول الكاملة لـ14F:** agent handoff test، tool allowlist، deny privilege escalation، hook disabled by default، timeout/cancel، failure isolation، nested/recursive spawn blocked، وعدم وجود arbitrary process execution أثناء inspect/import.

### قبول Phase 14F — بعد CI #309، 12 ديسمبر 2026

**الحالة: مقبولة نهائياً ومغلقة.** اجتاز CI #309 التشغيل على `main` عند الالتزام `9034ec84609496aeac679f7ff11792f13fbdb453`؛ نجحت اختبارات Analyze وEnvironment و14A/14B/14E/14F وGemini/OAuth و14C.4 و13Q/14D والحزم المحلية وAndroid JVM/Robolectric وPhase 13P Emulator وبناء APK ARM64 ورفع Artifacts.

- Hook Command أصبح قابلاً للتنفيذ عبر Runtime مقيد داخل PRoot مع موافقة يدوية مستقلة لكل تشغيل، وفحص Plugin/Hook source digest والحالة الحالية قبل الأثر الجانبي، والمهلة والإلغاء ومنع recursion.
- تم تمرير نطاق Tool Registry الخاص بالوكيل الأب عبر الاستدعاءات المتداخلة؛ لا يستطيع الوكيل الابن توسيع قائمة أدواته عند العودة إلى Parent Gateway.
- Hook MCP وHook Command يرفضان التنفيذ إن لم تكن أداة التنفيذ ضمن allowlist المفوّضة، ولا يتجاوزان صلاحيات الأب حتى في Full Access.
- اختبارات Phase 14F و14E الجديدة اجتازت؛ لم يظهر فشل في #309.

**APK #309:** `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`، 42,072,375 bytes، ABI `arm64-v8a`، SHA-256 `c0768b186edbe9cbec052f45bdafce49f522845d8510773b7862aa3e909b9fcc`. Artifact: [APK 16643214195](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643214195) · [Build report 16643616301](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643616301) · [Raw diagnostics 16643821344](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555/artifacts/16643821344).

[تفاصيل CI #309](https://github.com/m5ham3ds/KELIVO/actions/runs/49035574555) · [تقرير قبول Phase 14F](PHASE-14F-AGENTS-COMMANDS-HOOKS-IMPLEMENTATION-STATUS-AR.md).

**حدود التحقق:** CI لا يشغّل كامل Flutter root unit/widget suite ولا كل runners التاريخية 13E–13O. وغياب `android/key.properties` لا يثبت توقيعاً ثابتاً صالحاً لتحديث نسخة مثبتة.

### PHASE 14G — Generic HTTP/API Connectors & Skill Workflows

**الحالة: نشطة — 14G.1 مقبولة عبر CI #312، و14G.2 مقبولة عبر CI #314؛ 14G.3 قيد التحقق.** لا تبدأ هذه المرحلة من الصفر؛ تعيد استخدام Video Provider REST adapter وWorkspace secure credential storage وSkill Composition DAG وAgent Artifact Ledger.

#### الشريحة 14G.1 — Declarative REST foundation

- محلل Manifest YAML محدود (64 KiB / 32 عملية / مخطط typed محدود العمق)، ويرفض الحقول غير المعروفة والسكريبتات والرؤوس الحرة ومقاطع المسارات الخطرة.
- أصل API يقتصر على HTTPS العام والمنفذ 443 دون userinfo أو query أو fragment أو مسار أساس مخصص.
- Auth يدعم none وBearer وAPI key ضمن أسماء رؤوس معتمدة فقط؛ الأسرار في Keystore بمفتاح منفصل لكل Workspace/Connector/Skill.
- Secure HTTP transport يتحقق من DNS ويرفض الإجابات الخاصة/المختلطة ويصل TCP إلى عنوان IP نفسه الذي تم فحصه، مع بقاء TLS verification على اسم المضيف. الاتصال مباشر، والتحويلات معطلة.
- كل عملية تتطلب موافقة يدوية مستقلة؛ معاينة الموافقة لا تعرض قيم الإدخال أو السر أو الرؤوس. يعاد التحقق من حالة Connector وبصمة Manifest قبل التنفيذ.
- input/output schemas typed، وحدود request/response، والمهلة والإلغاء. إعادة المحاولة محصورة في GET؛ لا يعاد POST أو أي عملية ذات أثر جانبي تلقائياً.
- اختبارات Manifest وCredential isolation وSSRF/DNS pinning وApproval وSchema وRedirect وRetry وCancellation مربوطة ببوابة CI مستقلة.

#### الشريحة 14G.2 — Registry-bound API Connector lifecycle

- خدمة `ApiConnectorRegistryService` تربط الموصل بسجل Extension موحد، مع عزل السجل حسب Workspace بهوية مشتقة من `workspaceId + connectorId`.
- الملفات في `.kelivo/api-connectors/<id>/` داخل Workspace وخارج PRoot؛ لا يتم تشغيل أي script أو تنفيذ تعليمات من Manifest.
- تدعم الخدمة install/update/enable/disable/remove/list/inspect، مع import إلى حالة installed غير مفعّلة، واشتراط التعطيل قبل update/remove، وrollback عند فشل commit.
- SHA-256 يُحسب من bytes ملف Manifest الفعلي؛ لا يعتمد على digest يقدمه المستدعي. يتم التحقق من السجل والملف قبل الموافقة ثم إعادة التحقق بعد رجوع الموافقة وقبل إنشاء HTTP client.
- Credential store يضيف فهرس scopes opaque يسمح بمسح بيانات اعتماد Workspace وكل Skill المرتبطة بموصل محدد عند إزالته، دون مسح بيانات موصل آخر.
- اختبارات lifecycle وtampered manifest وcredential cleanup وmutation-during-approval مربوطة بخطوة CI مستقلة. **هذه الشريحة لا تُعلن مقبولة قبل نجاح ذلك CI.**
- لم يُنفذ بعد تسجيل الموصل كأداة production في Tool Registry، ولم تُربط موافقة Runtime بواجهة المحادثة الفعلية؛ لا يُدّعى وجود تكامل إنتاجي قبل ذلك.

#### الشريحة 14G.3 — Tool Registry / Parent Gateway integration

- `api_connector` أداة موحدة في Tool Registry ضمن Toolset مستقل `api_connectors` يظهر في إعدادات Toolsets للمساعد، ولا تظهر دون Workspace فعلي وخارج `skillsOnly`.
- الاسم محجوز ضمن `BuiltInToolNames` لمنع collisions مع MCP، وتبقى كل calls داخل turn-scoped Tool Registry session ثم Parent Gateway/ToolHandler الحالي.
- Agent/subagent لا يستطيع توسيع صلاحيات الأب؛ اختبار الجلسة المقيدة يمنع استدعاء الأداة ما لم تكن مفوضة ضمن allowlist.
- install/update/enable/disable/remove وHTTP operation تتطلب `ToolCallPermission.authorize(requireManualApproval: true)`; وضع Full Access لا يتجاوزها.
- approval preview لا يشمل manifest YAML ولا request input ولا secret أو Authorization header؛ يعرض metadata الآمنة فقط.
- Credential entry/management UI وOAuth token lifecycle ما زالا غير منفذين؛ لا تُقبل بيانات الأسرار عبر tool arguments.
- بوابة مستقلة `phase14g_api_connector_tool_registry_tests` تفحص Toolset exposure وParent delegation وmanual approval. الشريحة لا تُقبل قبل CI #315 الكامل.

#### ما لم يكتمل بعد في 14G

1. تركيب API Connector lifecycle مع Extension Registry (install/enable/disable/update/remove)، وحساب source digest داخلياً من الملف الحالي وربطه بسجل الموافقات.
2. تسجيل أداة التنفيذ في Tool Registry/Parent Gateway وتوصيل موافقة المستخدم الفعلية من واجهة المحادثة، دون السماح لـFull Access بتجاوزها.
3. دعم OAuth credential/token lifecycle وتجديد الرموز؛ الشريحة الحالية تدعم Bearer/API-key فقط.
4. Workflow executor حقيقي فوق Skill Composition DAG مع typed artifact inputs/outputs، وربطه بـArtifact Ledger والتحقق من digest وقت التسليم.
5. حفظ stage state واستئناف الفشل فقط، idempotency keys أو ضمان عدم تكرار side effects، bounded parallelism والإلغاء عبر مراحل DAG.
6. Mock-server integration وSSRF negatives وtimeout/retry/secret tests ثم Android JVM/Robolectric وEmulator وARM64 CI.

**بوابة قبول 14G الكاملة:** mock HTTP server، SSRF negatives، OAuth/secret handling، timeouts/retries، input/output schema، digest/artifact handoff، retry only failed stage، no duplicate side effects. نجاح شريحة 14G.1 لا يغلق المرحلة كلها.

### PHASE 14H — Android Hardening, Compatibility & Release Acceptance

النطاق:
- قياس وقت/ذاكرة/قراءة الملفات/عدد schemas/token payload وحجم runtime.
- اختبار ARM64 device paths، PRoot profile وdisk pressure، killed app/Force Stop truthfully, notifications, cancellation.
- تثبيت تراخيص كل dependency وSBOM/provenance وsource pins.
- اختبارات CI محددة لكل مرحلة مع تشغيل Android JVM/Robolectric وEmulator وARM64 release حسب تأثير التغيير.
- سجل phase وREADME وMaster Plan وتقرير acceptance.

**بوابة القبول:** لا assertions متروكة، جميع حالات الفشل fail-closed، no automatic third-party process start، CI كامل ناجح، artifact hash، اختبار هاتف حقيقي للميزات التي تحتاج lifecycle Android، security review.

## 4. قيود واجبة طوال Phase 14

### Android/architecture
- Flutter/Dart أولاً؛ لا شرط وجود PC أو Docker أو Root على الهاتف.
- ARM64 هو APK الإنتاج؛ x86_64 يظل لمحاكي CI عند الحاجة.
- PRoot optional execution environment وليس kernel sandbox.
- لا ترفع حجم APK/native dependencies لأجل وظيفة اختيارية يمكن تشغيلها في PRoot أو عبر MCP.
- لا تدخل Node/Rust/Python agent host إلزامي في التطبيق.

### Security/trust
- لا تنفيذ عند import/inspect/compose/doctor/preview.
- عدم اتساع صلاحيات Plugin من خلال manifest أو أسماء الملفات.
- الموافقة منفصلة لكل عملية ذات side-effect؛ Full Access لا يتجاوز موافقة Skill execution الحرجة.
- عدم وضع secrets في prompts/logs/pending approvals/child environment.
- لكل Skill/Plugin/MCP/Tool source digest and provenance.
- HTTP requires SSRF defenses; remote MCP HTTPS alone is not sufficient.
- no promise that PRoot is full sandbox.

### Compatibility/data
- عدم إعادة كتابة SKILL.md أو خسارة الملفات الثنائية/المشتركة.
- لا حذف Skill Packs أو تغيير ملكية أعضاءها.
- schema migrations backward-compatible؛ preserve unknown fields.
- دعم إصدارات MCP القديمة خلال migration؛ لا breaking upgrade.
- أي مصدر أو capability غير مدعوم يظل inspectable ولا يعلن جاهزاً للتنفيذ.

### Licensing
- لا نسخ كود قبل فحص الترخيص الفعلي والملفات الفرعية.
- عدم نسخ من MCP protocol repo ما دام GitHub لا يعرض license assertion.
- لا إعادة توزيع anthropics/skills/openai/skills المحتوى دون التحقق من licenses لكل عنصر.
- توثيق third-party notices عند نسخ الملفات مع مراجعة AGPL compatibility.

## 5. خطة التنفيذ في أول تغيير برمجي

### قبول 14A وبدء 14B

اجتازت Phase 14A بوابة CI #162 في 25 نوفمبر 2026. الاختبارات المستهدفة Progressive Skill discovery، وFlutter Analyze، والحزم المحلية، واختبارات Android JVM/Robolectric ومحاكي 13P وبناء ARM64 كلها اكتملت بنجاح. سجل التشغيل التفصيلي في `phases/README.md`.

بدأت Phase 14B بعد إغلاق بوابة 14A، والنطاق الحالي:
1. `PluginManifest` و`PluginComponentDescriptor` بإصدار schema وتحقق من حقول manifest والمسارات.
2. قراءة Claude Plugin directory وZIP؛ حفظ unknown/unsupported fields كبيانات وتحذيرات بدلاً من إسقاطها.
3. رفض المسارات المطلقة وtraversal والروابط الرمزية والملفات الخاصة، مع حدود لحجم/عدد الملفات.
4. استخدام `ExtensionRegistryRepository` الحالي وسجل Parent Plugin واحد يحتوي descriptors؛ لا قاعدة بيانات أو سجل موازٍ للـSkills.
5. staging ثم إعادة فحص SHA-256 قبل cutover، مع backup/rollback عند فشل تحديث السجل أو الاستبدال.
6. عرض Plugins ومكوناتها من واجهة Workspace؛ حالات المكونات metadata-only.
7. اختبارات لملفات fixture، والمكونات المكررة، والحقول غير المدعومة، والمسارات الخبيثة/المفقودة، وZIP، وrollback، وعدم تشغيل Scripts.

**حدود 14B:** لا تنفيذ Commands أو Hooks أو Scripts ولا تشغيل MCP server عند الفحص أو الاستيراد أو التحديث. لا تعتبر المرحلة مقبولة قبل نجاح CI الجديد على التغييرات وفحص Android ARM64.

## 6. تعريف Done لكل مرحلة

لا تعتبر المرحلة مكتملة بإنشاء ملفاتها أو بنجاح تحليل الكود فقط. يجب أن يحتوي سجل المرحلة على:
- مصدر الفكرة والمراجع المثبتة والنسخة/الترخيص.
- الملفات التي تغيرت وما لم يتغير.
- اختبارات إيجابية وسلبية.
- سجلات CI IDs ونتيجة كل job.
- APK artifact/ABI/SHA عند وجود بناء.
- قيود Android/PRoot والتجارب غير المنفذة.
- قرار قبول صريح أو قائمة بنود معلقة.

## 7. سجل قرارات التدقيق

- 2026-11-24: اختيار main commit 9abb9dcc40881b005902265fdbd86d93248cb906 baseline بعد CI #139 نجاحاً كاملاً.
- لا دمج تطبيقات OpenCode/Codex أو Python agent frameworks كخدمات إلزامية.
- بدء Phase 14A أولاً لأنه يحسن performance/discovery في نظام قائم، ولا يضيف Runtime جديداً.
- MCP Skills over MCP لا يبدأ قبل base protocol compatibility.
- Plugin manifest parsing يأتي قبل تنفيذ hooks/commands/agents.
- كل مراحل 14B–14H تعتمد على نتائج بوابات المراحل السابقة؛ لا تنفذ بالتوازي إذا كان بينها dependency.
- 2026-11-25: اجتازت Phase 14A بوابة CI #162 بنجاح على commit `14c7938617ccaab7b38542caebb891f292c7ef18`; أصبح الانتقال إلى 14B مسموحاً بعد مراجعة run/jobs/steps وAPK artifact وSHA-256.
- 2026-11-25: بدأ تنفيذ Phase 14B فوق ExtensionRegistry الحالي. ملفات التنفيذ والاختبارات الأولية مسجلة في `PHASE-14B-PLUGIN-MANIFEST-COMPONENT-REGISTRY-AR.md`; القبول النهائي ينتظر CI بعد commit التنفيذ.

- 2026-11-26: اجتازت Phase 14C.3 integrity/lazy resource وHTTP response-body limits بوابة CI #187 على `cfd74942`. لم يكن ذلك قبولاً لـfull MCP 2026-07-28 compliance.
- 2026-11-26: اجتازت Phase 14C.4 Secure Remote Skills discovery UI بوابة CI #193 على main commit `924ea5a2`؛ 19 اختباراً مخصصاً، مع Android JVM/Robolectric وPhase13P Emulator وARM64 release artifact. لم يُثبت هذا الاختبار تشغيل هاتف ARM64 فعلي.
- 2026-11-26 (سجل تاريخي): بدأ استكمال 14C.5 MRTR و`subscriptions/listen` على فرع `phase-14c5-mrtr-subscriptions`; كانت هذه هي الحالة وقت كتابة السجل. **تصحيح لاحق:** أُغلق تنفيذ 14C.5 واجتازت Phase 14C جميع بواباتها في CI #199 على main؛ لا ينطبق شرط الانتظار التاريخي على الحالة الحالية.
