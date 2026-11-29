# Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

**الحالة المرجعية — 29 نوفمبر 2026:** Phase 14F مستمرة. محلّل Plugin Agent/Command metadata اجتاز CI #235. الشريحة التنفيذية الحالية تضيف Agent executor فوق Tool Registry: تحقق من ملف Agent وبصمته ومساره، نطاق أدوات فرعي محصور في صلاحيات الأب، موافقة صريحة، وحدود زمن/جولات/مخرجات. لا يعني ذلك أن Hooks أو Plugin Commands أصبحت قابلة للتنفيذ.

## 1. خط الأساس

- المستودع: `m5ham3ds/KELIVO`.
- الفرع: `main`.
- CI قبول Phase 14E: [#233](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429).
- CI قبول شريحة parser: [#235](https://github.com/m5ham3ds/KELIVO/actions/runs/46190857252) على `main` commit `18b634261730e7252a831a77f8d6751dc515a72a`.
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
- حدود التنفيذ: 25 جولة، 64 استدعاء أداة، 300 ثانية، 64 KiB للمدخل والمخرج، 256 KiB لملف Agent، وإلغاء عند timeout أو تجاوز الحدود.

**الحالة:** Agent executor الأساسي أضيف إلى `main`؛ قبول هذه الشريحة ينتظر نتيجة CI التلقائية على commit التنفيذ. Hooks registry وHook runtime وسياسة failure isolation وباقي معايير 14F ما زالت غير مكتملة.

## 5. ما لم يُنفذ بعد

- عرض تقدم Agent تفصيلياً في UI وربط أحداث الجولات والأدوات بالرسالة؛ حالياً تظهر العملية عبر سجل استدعاء الأداة والنتيجة النهائية.
- structured handoff durable result/artifact contracts وربط سياق Agent الأب/الفرعي.
- إلغاء موحد مرتبط بدورة Generation Run وإظهار تقدم Agent في UI.
- bounded nested-agent orchestration؛ لا يسمح التنفيذ الحالي بإنشاء Agent فرعي.
- Hook registry وترتيب الأحداث وسياسة failure isolation، مع إبقاء كل Hook معطلاً افتراضياً.
- موافقة/manifest gates مستقلة لـPlugin Commands وHook commands.
- Hook registry وترتيب الأحداث وسياسة الفشل.
- تنفيذ Hooks بعد موافقة مستقلة ومن خلال Runtime القائم.
