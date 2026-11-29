# Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

**الحالة المرجعية — 29 نوفمبر 2026 بعد CI #239:** Phase 14F مستمرة. محلّل Plugin Agent/Command وAgent executor المربوط بالمحادثة موجودان على `main`. CI #239 اجتاز التحليل الكامل واختبارات parser وبوابات Android ARM64؛ لكنه لا يشغّل بعد اختباراً متخصصاً لتنفيذ Agent runtime. الشريحة التالية تصلح أهلية Plugin لتقتصر على `enabled` وتضيف Structured Handoff durable contract وربط الإلغاء بدورة Generation الأب. لا Hooks أو Plugin Commands تنفيذية حتى الآن.

## 1. خط الأساس

- المستودع: `m5ham3ds/KELIVO`.
- الفرع: `main`.
- CI قبول Phase 14E: [#233](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429).
- CI قبول شريحة parser: [#235](https://github.com/m5ham3ds/KELIVO/actions/runs/46190857252) على `main` commit `18b634261730e7252a831a77f8d6751dc515a72a`.
- CI بناء Agent executor داخل المحادثة: [#239](https://github.com/m5ham3ds/KELIVO/actions/runs/46213283053) على `main` commit `0a3e1331729643b1490cd27b3760bb6558beb96d`؛ Android JVM/Robolectric 330 نجاحاً، Emulator وARM64 build ناجحان.
- Commit قبول 14E: `9d266e333455182c6556516e0ddf30b39268c1ca`.
- Phase 14B أضافت Plugin inventory وcomponent descriptors. كانت ملفات `agents/*.md` و`commands/*.md` تسجل كـ`inspect_only` دون قراءة Frontmatter.

## 2. المراجع الرسمية للعقد

- [Plugin components — Agents وCommands](https://code.claude.com/docs/en/plugins/components): ملفات Agent ضمن `agents/`، وملفات Command ضمن `commands/`؛ Command files تقبل حقول Skill frontmatter باستثناء `name` و`paths`.
- [Plugin Agent frontmatter fields](https://code.claude.com/docs/en/plugins/components#frontmatter-fields-in-plugin-agents): حقول Plugin agent المدعومة تختلف عن agent العام؛ `permissionMode` و`hooks` و`mcpServers` و`initialPrompt` متجاهلة لملفات Plugin agents.
- [Skill frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference): مصدر حقول Command Markdown.
- [Subagent frontmatter reference](https://code.claude.com/docs/en/sub-agents#frontmatter-reference): أنواع الحقول ومعانيها العامة.

## 3. التنفيذ في هذه الشريحة

- أضيف `PluginPromptDescriptor` لتحليل Agent/Command YAML metadata.
- القراءة bounded إلى 64 KiB من بداية الملف، وتتوقف عند نهاية Frontmatter.
- يدعم حالات `valid` و`no_frontmatter` و`invalid`; الملف بلا Frontmatter يحتفظ باسم الملف كـfallback.
- unknown frontmatter fields محفوظة ضمن metadata مع warnings.
- Plugin agent fields المتجاهلة رسمياً محفوظة تحت `ignoredPluginFields` ولا تُفسّر.
- `executionStatus=not_executable` و`grantedTools=[]` ثابتتان في المخرجات؛ `tools` و`disallowedTools` و`allowed-tools` مجرد metadata.
- يضاف `promptMetadata` اختيارياً إلى `PluginComponentDescriptor` مع توافق رجعي مع descriptors القديمة.
- `PluginManifestService.inspectDirectory` وinstall يخزنان metadata المنقاة فقط. لا يتم إنشاء child process أو استدعاء Tool Handler أو تشغيل Hook/Command/Agent.
- لا يتم تخزين نص body في record metadata؛ يبقى الملف الأصلي في مسار Plugin الخاضع للـdigest.

## 4. الاختبارات والبوابة

- Agent fields وplugin-forbidden fields.
- Command fields وallowed-tools non-grant.
- fallback عند غياب Frontmatter.
- malformed YAML وfrontmatter أكبر من الحد.
- unknown fields والحقول المتجاهلة.
- دمج metadata في Plugin inventory وround-trip عبر `PluginComponentDescriptor.fromJson`.
- عدم ظهور body في metadata.
- مجموعة الاختبار تضاف إلى CI كخطوة Phase 14F مستقلة.

**التنفيذ الحالي على main:**
- `ToolRegistrySession.createRestrictedSession` يبني جلسة فرعية من الأدوات المتاحة فعلياً للأب فقط؛ الأدوات المؤجلة لا تظهر قبل تحميلها في جلسة الأب، ولا يمكن للجلسة الفرعية توسيع Toolsets أو قائمة الأدوات.
- `AgentExecutor` يقرأ فقط مكون Agent من نوع `inspect_only` بعد طلب تنفيذ صريح وموافقة من المضيف.
- قبل التشغيل يتحقق من Plugin-relative path، ويرفض symlinks، ويطابق الحجم وSHA-256 مع descriptor المثبت، ثم يعيد تحليل Frontmatter من الملف نفسه.
- جميع الأدوات الممنوحة هي تقاطع `tools` المعلن مع الأدوات القابلة للتنفيذ في جلسة الأب، ثم تزال `disallowedTools`. التنفيذ يمر عبر `ToolRegistryCallGateway` الأب حتى تبقى موافقات KELIVO والصلاحيات الحالية هي المرجع النهائي.
- لا يقرأ أو يشغّل `hooks` أو `mcpServers` أو `permissionMode` أو ملفات Commands.
- التنفيذ يمر عبر `plugin_agent_list` و`plugin_agent_execute`، مع موافقة يدوية لكل تشغيل حتى في Full Access.
- يجب أن تكون حالة Parent Plugin `enabled`؛ حالة `installed` وحدها لا تتيح اكتشاف Agent أو تشغيله.
- جلسة الطفل لا تتجاوز أدوات جلسة الأب، وتعود استدعاءات الأدوات عبر Gateway الأب حتى تُطبّق صلاحيات المحادثة الأصلية.
- حدود التنفيذ: 25 جولة، 64 استدعاء أداة، 300 ثانية، 64 KiB للمدخل/المخرج، 256 KiB لملف Agent، و512 KiB إجمالي نواتج الأدوات.

**الحالة:** CI #239 أثبت نجاح Flutter Analyze و330 Android JVM/Robolectric وPhase 13P Emulator وARM64 APK. بوابة Phase 14F المتخصصة فيه تظل parser فقط، وليست اختباراً مباشراً لـAgent runtime. الشريحة الحالية تضيف `AgentHandoffEnvelope` بإصدار schema ثابت يتضمن هوية Plugin/Agent وبصمة المصدر والمهمة والنتيجة وبصمتها والوقت والاستخدام وحالات denied/failed/cancelled/timed_out، ويُحفظ داخل ناتج ToolCall الموجود دون قاعدة بيانات موازية. كما يُربط إلغاء الطلب بإلغاء Generation الأب. قبول هذه الشريحة ينتظر CI على commit التغيير. Hooks registry وHook runtime وسياسة failure isolation وباقي معايير 14F ما زالت غير مكتملة.

## 5. ما لم يُنفذ بعد

- عرض تقدم Agent تفصيلياً في UI وربط أحداث الجولات والأدوات بالرسالة؛ حالياً يظهر ناتج التفويض بعد اكتمال Agent عبر ToolCall.
- ربط artifact references مع Artifact Ledger الفعلي؛ عقد handoff الحالي يدعم قائمة مراجع موثقة لكنها فارغة إلى أن يُربط مصدر artifacts.
- إلغاء موحد مرتبط بدورة Generation Run وإظهار تقدم Agent في UI.
- bounded nested-agent orchestration؛ لا يسمح التنفيذ الحالي بإنشاء Agent فرعي.
- Hook registry وترتيب الأحداث وسياسة failure isolation، مع إبقاء كل Hook معطلاً افتراضياً.
- موافقة/manifest gates مستقلة لـPlugin Commands وHook commands، وربطها بالـRuntime القائم دون child process اعتباطي.
