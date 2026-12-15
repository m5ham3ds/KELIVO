# Phase 14G — Generic HTTP/API Connectors & Skill Workflows

## الحالة

**نشطة — الشريحة 14G.1 مقبولة عبر CI #312؛ الشريحة 14G.2 أُضيفت إلى المصدر وتنتظر تحقق CI الخاص بها.**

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

اجتازت 14G.1 بوابة `.github/workflows/android-build.yml` في CI #312، مع Analyze والاختبارات المركزة وبوابات Android المعتادة. أضيفت بوابة مستقلة للشريحة 14G.2 باسم `phase14g_api_connector_registry_tests` لاختبار Extension Registry lifecycle وبصمة الملف وإزالة بيانات الاعتماد وإعادة التحقق بعد الموافقة؛ لا تُقبل هذه الشريحة قبل اكتمال تشغيل CI التالي.

## التحقق الرسمي من الشريحة 14G.1 — CI #312

[GitHub Actions #312](https://github.com/m5ham3ds/KELIVO/actions/runs/49181116493) اكتمل بنجاح على رأس `main` والالتزام `8c729d30cc736d468ea338936ad9f3d33cd898b6`. نجحت Flutter Analyze، واختبارات Environment و14A/14B/14F/14G.1/14E وGemini/OAuth و14C.4 و14D والحزم المحلية، وAndroid JVM/Robolectric، ومحاكي Phase 13P، وبناء ورفع APK ARM64.

- APK: `Kelivo-Android-arm64-v8a-1.3.4+84-release.apk`.
- الحجم: **42,072,375 bytes**؛ ABI: `arm64-v8a`.
- SHA-256: `6f31c68ee41b3d866d45f8ae7e3b3b81b6ca33d45ef6cccd3dbc9157d9e15088`.
- [APK artifact 16704829443](https://github.com/m5ham3ds/KELIVO/actions/runs/49181116493/artifacts/16704829443) · [Build report 16704684262](https://github.com/m5ham3ds/KELIVO/actions/runs/49181116493/artifacts/16704684262) · [Raw diagnostics 16705157150](https://github.com/m5ham3ds/KELIVO/actions/runs/49181116493/artifacts/16705157150).

## الشريحة 14G.2 — Registry-bound connector lifecycle

أُضيفت `ApiConnectorRegistryService` لتوصيل API Connector بسجل Extension الموحد على مستوى Workspace. تشمل الخدمة install/update/enable/disable/remove وinspect/list؛ وتخزن ملف Manifest داخل مساحة العمل خارج PRoot، وتحسب SHA-256 من bytes الفعلية على القرص، وتحفظ الموصل في حالة `installed` غير المفعّلة افتراضياً. التحديث والإزالة يتطلبان تعطيل الموصل أولاً، وتوجد خطوات backup/rollback حول استبدال الملف وسجل Extension.

عند التنفيذ، تتحقق الخدمة من حالة السجل وبصمة الملف قبل الموافقة، ثم تعيد قراءة السجل والملف بعد رجوع موافقة المستخدم مباشرة وقبل إنشاء HTTP client. أضيف إلى credential store فهرس opaque محدود العدد لنطاقات Skills حتى يمكن إزالة أسرار الموصل لكل من Workspace وSkills التابعة له دون حذف أسرار موصلات أخرى. أضيفت اختبارات lifecycle وdigest tampering وcredential cleanup وmutation-during-approval، وبوابة CI منفصلة لها.

**حالة 14G.2:** تنفيذ مصدر أولي؛ لا يُعد مقبولاً قبل نجاح CI الجديد ومراجعة أي فشل. هذه الشريحة لا تسجل API Connector كأداة إنتاجية في Tool Registry ولا تنفذ بعد واجهة الموافقة المرئية؛ يبقيان بندين منفصلين.

## ما لم يكتمل بعد

1. اعتماد شريحة 14G.2 بعد نجاح CI: ثم وصل API Connector بأداة Tool Registry/ToolCatalog، مع تنفيذ جميع الاستدعاءات عبر Parent Gateway وتطبيق allowlist الأب/الوكيل دون توسيع الصلاحيات.
2. ربط `authorize` بواجهة موافقة المستخدم الفعلية في المحادثة، مع سياسة least privilege تمنع Full Access من تجاوز الموافقة الخاصة بالموصل.
3. OAuth authorization/token refresh/revocation؛ الموجود حالياً bearer/API-key storage فقط.
4. Skill Workflow executor يستهلك DAG الحالي وعقود typed inputs/outputs.
5. Artifact handoff عبر Artifact Ledger مع digest verification عند كل انتقال بين المراحل.
6. durable stage state، resume failed stages only، idempotency/no duplicate side effects، bounded parallelism، وcancellation propagation بين جميع مراحل Workflow.
7. mock-server integration أوسع واختبارات TLS/hostname، واختبار دورة حياة Android الفعلية على ARM64.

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
