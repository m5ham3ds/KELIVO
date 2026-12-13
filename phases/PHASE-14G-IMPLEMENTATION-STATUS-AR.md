# Phase 14G — Generic HTTP/API Connectors & Skill Workflows

## الحالة

**نشطة — الشريحة 14G.1 أُعدت على المصدر، والتحقق الآلي ينتظر CI التالي لهذا التغيير.**

بدأت المرحلة على `main` بعد قبول Phase 14F عبر CI #309 عند الأساس `9034ec84609496aeac679f7ff11792f13fbdb453`. لا تُعد هذه الشريحة قبولاً كاملاً لـ14G.

## الهدف العام

توفير موصل REST/API تصريحي عام يمكن أن تستخدمه Skills وAgents لاحقاً من خلال Tool Registry وParent permission gateway، ثم تحويل Skill Composition DAG وعقود Artifacts إلى Workflow executor حقيقي قابل للاستئناف، محدود التوازي، وآمن عند إعادة المحاولة.

## الشريحة 14G.1 — Declarative REST foundation

### ملفات المصدر

- `lib/core/services/api_connectors/api_connector_manifest.dart`
- `lib/core/services/api_connectors/api_connector_credential_store.dart`
- `lib/core/services/api_connectors/secure_api_http_transport.dart`
- `lib/core/services/api_connectors/api_connector_runtime.dart`

### حدود Manifest

- YAML schemaVersion 1 وحجم أقصى 64 KiB.
- حتى 32 عملية معلنة لكل Connector؛ لا scripts أو executable declarations أو unknown keys.
- أصل HTTPS عام على المنفذ 443 فقط، من دون userinfo أو query أو fragment أو path داخل base URL.
- المسارات ثابتة ومحدودة؛ يرفض traversal وpercent-encoding وquery/fragment/backslashes والعناصر الفارغة.
- أسماء auth headers محصورة في allowlist صغيرة؛ لا headers اعتباطية.
- input/output JSON Schema subset typed، مع عمق ومجموع خصائص وحدود قيم معلنة؛ `additionalProperties` يجب أن يكون false.
- timeout وrequest/response size وretry budgets لها سقوف ثابتة.
- retry لا يُسمح به إلا إذا كانت كل العمليات GET؛ التنفيذ لا يعيد عمليات POST/PUT/PATCH/DELETE.

### الأسرار والموافقة

- `SecureApiConnectorCredentialStore` يستخدم Flutter Secure Storage.
- مفتاح التخزين digest opaque لمجموعة `workspaceId + connectorId + skillId?`؛ لا تُحفظ قيمة السر في Manifest أو Extension metadata.
- bearer وAPI key فقط في هذه الشريحة؛ OAuth authorization/refresh lifecycle مؤجل.
- كل عملية تتطلب موافقة يدوية صريحة، بما فيها GET. معاينة الموافقة تعرض Connector/operation/method/host ولا تعرض input values أو secret أو raw headers.
- Runtime يرفض Connector المعطل ويرفض اختلاف current manifest digest عن digest الموافقة المقدم.
- cancellation token يوقف الطلب قيد التنفيذ ويمنع بدء محاولة إضافية.

### SSRF وHTTP transport

- `SecureApiHttpTransport` يجري DNS lookup عند إنشاء اتصال جديد.
- يجب أن تكون جميع العناوين التي يعيدها DNS عامة حسب السياسة؛ أي عنوان خاص/loopback/link-local/documentation/special-use يرفض النتيجة كلها.
- socket يتم فتحه مع `InternetAddress` نفسه الذي تم فحصه، بدلاً من فحص hostname ثم إعادة حل الاسم عند الاتصال؛ يبقى TLS على URI الأصلي للتحقق من اسم المضيف.
- لا يستخدم proxy، ويُرفض وجود proxy host/port في connection factory.
- `followRedirects=false`؛ أي 3xx يُرفض ولا يتبع إلى hostname آخر.
- يجب أن ينشئ Runtime HTTP client جديداً لكل عملية ويغلقه بعدها، بحيث لا تتجاوز sockets cached صلاحية فحص DNS.

### الاختبارات المضافة

- Manifest: parsing، strict keys، auth header allowlist، HTTPS origin restrictions، path traversal، JSON Schema types/bounds، GET-only retry.
- Credential store: عزل حسب Workspace/Connector/Skill، clear scope، رفض empty/oversized/control chars/invalid identity.
- SSRF transport: منع DNS المختلط العام/الخاص، pinning إلى IP الذي تم فحصه، رفض HTTP قبل DNS، ورفض private/loopback/link-local/documentation/special ranges.
- Runtime: manual approval، credential header isolation، connector enabled/digest check، schema input/output، redirect denial، request/response limits، GET retry، عدم إعادة side-effecting POST، cancellation.

### بوابة CI

يوجد اختبار مستقل في `.github/workflows/android-build.yml` باسم `Run Phase 14G declarative API connector tests`. ينتظر اعتماد هذا التغيير على `main` لتشغيل Analyze والاختبارات المركزة وبوابات Android المعتادة. لا يُسجل نجاح CI حتى يعود GitHub بنتيجته النهائية.

## ما لم يكتمل بعد

1. Extension Registry lifecycle لـinstall/enable/disable/update/remove، مع قراءة ملف Manifest الحالي وحساب SHA-256 داخلياً وقت التنفيذ؛ Runtime الحالي يستقبل حالة enabled والبصمتين من المستدعي ولا يقوم بمفرده بقراءة سجل Extension.
2. Tool Registry/ToolCatalog integration، بحيث تمر جميع استدعاءات Connector عبر Parent Gateway ولا يستطيع Skill أو Agent توسيع صلاحياته.
3. ربط `authorize` بواجهة موافقة المستخدم الفعلية، وسياسة least privilege التي تمنع Full Access من تجاوز موافقة Connector.
4. OAuth authorization/token refresh/revocation؛ الموجود هنا bearer/API-key storage فقط.
5. Skill Workflow executor يستهلك DAG الحالي وعقود typed inputs/outputs.
6. Artifact handoff عبر Artifact Ledger مع digest verification عند كل انتقال بين المراحل.
7. durable stage state، resume failed stages only، idempotency/no duplicate side effects، bounded parallelism، وcancellation propagation بين جميع مراحل Workflow.
8. mock-server integration أوسع، اختبار TLS/hostname، والاختبار على أجهزة ARM64 مع دورة حياة Android الفعلية.

## بوابة قبول Phase 14G الكاملة

- Mock HTTP server يختبر requests وauth وresponses.
- SSRF negatives تشمل DNS rebinding وprivate/mixed DNS وredirects.
- OAuth/secret handling وعدم التسريب إلى prompt/log/approval/child process.
- timeouts/retries مع GET فقط ورفض duplicate side effects.
- input/output schema validation وحدود الحجم.
- manifest digest + artifact digest handoff.
- retry failed stage فقط، resume بعد إعادة تشغيل التطبيق، bounded parallelism وcancellation.
- Tool Registry/Parent Gateway integration.
- Flutter Analyze، focused tests، Android JVM/Robolectric، Emulator وARM64 artifact مع SHA-256.

**قرار النطاق:** الشريحة 14G.1 هي أساس موصل HTTP آمن، وليست ادعاء بأن Skill workflows أصبحت قابلة للتنفيذ الكامل. تبقى Phase 14G نشطة حتى استيفاء البنود أعلاه.
