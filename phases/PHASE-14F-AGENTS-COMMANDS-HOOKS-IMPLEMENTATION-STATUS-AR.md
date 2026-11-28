# Phase 14F — Agents, Commands, Hooks & Multi-Agent Orchestration

**الحالة:** بدأت بعد قبول Phase 14E عبر CI #233. أول شريحة هي تحليل metadata لملفات Plugin Agent/Command؛ لا يعني ذلك أن Agent executor أو Hook runtime جاهز.

## 1. خط الأساس

- المستودع: `m5ham3ds/KELIVO`.
- الفرع: `main`.
- CI الذي أغلق المرحلة السابقة: [#233](https://github.com/m5ham3ds/KELIVO/actions/runs/46181238429).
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

**الحالة الحالية:** التنفيذ والاختبارات أضيفت إلى `main`، وقبول هذه الشريحة ينتظر CI بعد commit التنفيذ. لا يُفعّل Agent executor أو Hooks حتى اكتمال قيود الصلاحيات والـhandoff والـtimeout والـrecursion في بقية 14F.

## 5. ما لم يُنفذ بعد

- Agent executor على Tool Registry.
- structured handoff وsubagent scope.
- budgets وtimeouts وإلغاء ومحدودية nested agents.
- least-privilege tool allow-list.
- Hook registry وترتيب الأحداث وسياسة الفشل.
- تنفيذ Hooks بعد موافقة مستقلة ومن خلال Runtime القائم.
