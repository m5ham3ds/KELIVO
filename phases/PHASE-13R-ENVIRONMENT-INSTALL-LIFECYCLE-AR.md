# PHASE 13R — موثوقية دورة تثبيت Environment Image وPresets وMedia tools

**الفرع:** main فقط؛ لا تُنشأ فروع اختبار موازية.
**آخر تحقق آلي — CI #286، 9 ديسمبر 2026:** اجتازت اختبارات Environment install lifecycle وFlutter Analyze وAndroid JVM/Robolectric وPhase 13P Emulator E2E وبناء APK ARM64 ورفع التقرير بنجاح على `main` عند `4a2a026bb84ef6d73cf2c2a18d27bcca154b07e3`. أضاف الإصلاح إلغاءً أصلياً لاستخراج RootFS مرتبطاً بمعرّف العملية، ويوقف فاحص TAR العمل داخل معالجة الأرشيف عند وصول إشارة الإلغاء. أصبح زر الإلغاء متاحاً في جميع المراحل القابلة للإلغاء، مع حوار تأكيد وحالة انتظار، وتُحفظ صورة RootFS السابقة حتى نقطة الاستبدال الذري. يبقى اختبار الهاتف الفعلي عند مغادرة التطبيق/Recents وForce Stop مطلوباً قبل قبول الجهاز.


## امتداد إلغاء استخراج RootFS — CI #286

- كشف التدقيق أن زر الإلغاء كان يوقف تنزيل HTTP فقط؛ أما `extractRootfs` الأصلي فكان يعمل داخل Native `runAsync` بلا cancellation token. لذلك كان يمكن للواجهة أن تعرض تقدماً/إلغاءً دون أن توقف الاستخراج فعلياً.
- أضيف `operationId` فريد لكل عملية استخراج، وسجل Native للعملية النشطة مع `AtomicBoolean` مستقل. يسمح `cancelRootfsExtract` بطلب إلغاء العملية المقابلة فقط، ويزيل التسجيل في `finally`.
- يمرر `RootfsExtractor` دالة `isCancelled` إلى قارئ TAR، وتُفحص أثناء قراءة ومعالجة الأرشيف، وليس بين الملفات فقط. رُبط ذلك بـ`EnvironmentInstaller.cancel()`.
- يعرض Environment الآن تأكيداً قبل الإلغاء، وحالة `Cancelling` حتى رجوع العملية والتنظيف. زر الإلغاء يظهر أثناء التنزيل والاستخراج والترقيع قبل commit؛ ويبقى معطلاً بعد نقطة commit أو نجاح تثبيت الحزم وقبل التحقق النهائي.
- اختبار Flutter لدورة Environment واختبار Android JVM/Robolectric اجتازا في CI #286، وكذلك Android Emulator E2E. أضيف اختبار Native مخصص يتحقق من فحص الإلغاء أثناء payload كبير.
- [CI #286](https://github.com/m5ham3ds/KELIVO/actions/runs/48206161606) — APK Artifact `16238788109`، Build report `16240006106`.

**حدود الاختبار:** هذه نتائج CI ومحاكي Android، وليست اختبار Force Stop على هاتف فعلي. لا تدعي الخدمة إعادة إحياء عملية Dart/HTTP حية بعد قتل التطبيق أو إعادة تشغيل الجهاز.

## الهدف

يجب أن تظل واجهة التثبيت وإشعار Android وعمليات المثبّت متزامنة من بداية التنزيل/التثبيت حتى اكتمال التحقق النهائي. مغادرة الصفحة لا تعني انتهاء المهمة أو فقد إمكانية العودة إليها.

## الأسباب الجذرية المرصودة

1. منع مدخل Media tools من الفتح عندما تكون خدمة التثبيت busy حتى لو كانت المهمة التي تشغلها هي مهمة Media tools نفسها.
2. جعل busy المحلي في Environment pane مدخل System image غير متاح بعد مغادرة صفحة التثبيت والعودة.
3. تشغيل فحص شامل لجميع Presets بعد تثبيت Preset واحد. كان ذلك يشمل Browser Renderer وSmoke Test طويل لا علاقة له بالحزمة المثبتة.
4. استمرار قابلية الإلغاء بعد نجاح APT/APK، ما يسمح بتسجيل الإلغاء بعد وجود الحزمة بالفعل.
5. سماح إجراء Stop في إشعار Foreground بالتأثير على مهمة دخلت بالفعل مرحلة تحقق لا يمكن التراجع عن تثبيتها.

## الإصلاح

- إعادة فتح System image وMedia tools تعرض المهمة الحية نفسها ولا تنشئ تثبيتاً ثانياً.
- أصبح فحص Preset المفرد مقتصراً على أوامر ذلك الـPreset؛ وفحص أداة Media فردية مقتصر على أوامر Media tools؛ والتثبيت الجماعي يتحقق من الأدوات الست.
- خروج مدير الحزم بنجاح هو commit point. بعده يستمر التحقق لكن تتحول المهمة إلى non-cancellable ويُزال زر الإلغاء من الواجهة وإشعار Android.
- بعد استبدال RootFS ذرياً، يتجاهل المثبّت طلبات الإلغاء المتأخرة.
- تتضمن snapshot المهمة حقل cancellable؛ لا يوقف Android الخدمة حتى تصله الحالة النهائية التي تؤكد انتهاء عملية الإلغاء أو التحقق.
- يحافظ Android Foreground Service على المهمة أثناء نافذة إنهاء الإلغاء؛ لا يُزال إشعار الخدمة لمجرد أن المستخدم ضغط Stop.

## الاختبارات

- dependency_test_runtime وenvironment_dependencies_test: targeted probe، ومنع الإلغاء أثناء تحقق الحزمة بعد commit.
- environment_presets_test: إعادة فتح System image وMedia tools أثناء استمرار نفس المهمة.
- environment_installer_test: الإلغاء المتأخر بعد استبدال RootFS الذري لا يغير الحالة الجاهزة.
- mobile_background_test: flush فوري لحقل cancellable إلى Native snapshot.
- BackgroundRuntimeTest (Robolectric): Stop لا يزيل مهمة committed، والطلب المختلط يرسل الإلغاء للمهام القابلة للإلغاء فقط.
- GitHub Actions يشغل اختبار Flutter مركز لهذه الملفات قبل بقية بوابات البناء.

## بوابة القبول

يتطلب قبول Phase 13R نجاح Flutter Analyze، والاختبارات المركزة المضافة، وAndroid JVM/Robolectric، وPhase 13P Emulator E2E، وبناء Release ARM64 ورفع Artifact.

بعد صدور APK يلزم اختبار على هاتف Android: بدء تثبيت صورة النظام أو أداة Media، الانتقال إلى تطبيق آخر وإزالة KELIVO من Recents ثم العودة للتحقق من حالة المهمة والصفحة. يجب أيضاً تجربة Stop بعد خروج APT/APK وأثناء مرحلة التحقق؛ النتيجة الصحيحة هي استمرار التحقق حتى نتيجة verified.

Force Stop أو قتل العملية أو إعادة تشغيل الجهاز خارج ضمان استمرار stream حي؛ خدمة Foreground لا تستعيد عملية Dart/HTTP حية بعد موت عملية التطبيق.


## سجل CI #130 — تصحيح بيانات اختبار Stop في Robolectric

في 24 نوفمبر 2026، نجحت خطوات Flutter Analyze واختبارات دورة Environment واختبارات اكتشاف MCP والحزم المحلية. فشل اختبار Android JVM/Robolectric الوحيد من أصل 312:

- الاختبار: `BackgroundRuntimeTest.notificationStopOnlyRequestsCancellationForCancellableTasks`.
- موضع الفشل: assertion الخاص بإخفاء إجراء Stop بعد بقاء مهمة التحقق غير القابلة للإلغاء.
- السبب: مساعد الاختبار `sync()` كان يعيد بناء المهام عبر `task(id)`، وقيمة `cancellable` الافتراضية فيه هي `true`. لذلك حوّل fixture مهمة `keep-verifying` من غير قابلة للإلغاء إلى قابلة للإلغاء عند المزامنة الثانية، ثم كان الاختبار يتوقع عدم وجود زر Stop.
- لم يكن هذا إخفاقاً مثبتاً في منطق الإنتاج؛ فـ`BackgroundRuntime.stopTasks()` يرسل الإلغاء فقط للمهام التي تحمل `cancellable=true`.

**التصحيح:** أصبح مساعد الاختبار يقبل حالة `cancellable` صراحةً، ويعيد الاختبار تمرير `false` لمهمة التحقق، مع assertion مباشر على الحالة المستلمة قبل فحص الإشعار. لم يتم تخفيف assertion أو تعديل سلوك الإنتاج.

**التحقق المتبقي وقت كتابة هذا السجل:** كانت إعادة CI مطلوبة بعد هذا التصحيح. **تحديث 30 نوفمبر 2026:** اجتازت اختبارات Environment install lifecycle وAndroid JVM/Robolectric وPhase 13P Emulator وARM64 build في CI #241؛ لم يعد انتظار CI مفتوحاً. اختبار الهاتف الفعلي عند مغادرة التطبيق/Recents ومرحلة Stop بعد commit point ما زال مطلوباً.
