> ملاحظة (الدفعة الثانية): الملف `dev-verify.yml` المذكور أدناه غير موجود في V3؛ الموجود فعلياً `verify-flutter.yml`.

# تقرير المرحلة صفر: توافق الحزم وسير عمل التحقق

## الحالة الصريحة
**لم تُنفَّذ أوامر Flutter في بيئة التنفيذ.** Flutter وDart غير مثبتين، ولا يوجد وصول إلى pub.dev أو GitHub من هذه البيئة (تم التحقق: `flutter: not found`، والمواقع غير قابلة للوصول). لذلك:
- **لم تُشغَّل** `flutter pub get` و`flutter analyze` و`flutter test` و`flutter build apk --debug`.
- **لم يُعدَّل** `pubspec.lock` يدوياً، لأن أي تعديل يدوي يكون تخميناً للإصدارات.
- **لم يُثبت أي نجاح.** النتيجة الحقيقية تظهر عند تشغيل `verify-flutter.yml` على الفرع `development/chat-upgrade`.

## 1. سبب عدم تزامن pubspec.lock مع pubspec.yaml
القراءة الفعلية للملفين:

| الحزمة | قيد pubspec.yaml | الإصدار المقفل | الملاحظة |
|---|---|---|---|
| firebase_core | ^2.15.1 | 1.6.0 | **يخالف القيد**، والقفل يصنفها تبعية غير مباشرة |
| firebase_auth | ^4.7.3 | 3.1.0 | **يخالف القيد** |
| cloud_firestore | ^4.8.0 | 2.5.1 | **يخالف القيد** |
| firebase_storage | ^11.2.6 | 10.0.3 | **يخالف القيد** |
| get_it, flutter_bloc, equatable, percent_indicator, flutter_svg, cached_network_image, intl, lottie, image_picker, bubble, cupertino_icons | قيود متوافقة | متوافقة | لا مشكلة |
| flutter_icons 1.1.0 | غير موجودة | مسجلة كـ"direct main" | **تبعية قديمة** |
| fluttertoast 8.0.8 | غير موجودة | مسجلة كـ"direct main" | **تبعية قديمة** غير مستخدمة في الكود |
| google_sign_in 5.1.0 | غير موجودة | مسجلة كـ"direct main" | **تبعية قديمة** غير مستخدمة في الكود |
| sdk | >=2.12.0 <3.0.0 | dart >=2.13.0 <3.0.0 | متوافق |

**السبب الجذري:** القفل توليد من `pubspec.yaml` قديم (عصر حزم Firebase 1.x و`flutter_icons`)، ثم رُفعت قيود `pubspec.yaml` دون إعادة توليد القفل. لذلك لا يحقق القفل قيود الملف، و`pub get` لا بد أن يعيد الحل.

**لماذا لا أستطيع إصلاحه الآن:** إعادة الحل تحتاج pub.dev، والإصدار الجديد المختار قد يتطلب Dart أحدث من 2.19.6، وهذا لا أستطيع التحقق منه دون شبكة.

## 2. الإصلاح المعتمد (يُنفَّذ في CI)
`verify-flutter.yml` يشغّل `flutter pub get` بإصدار Flutter 3.7.12 (Dart 2.19.x يتحقق منه الـ workflow نفسه). ثم يصدّر الملف المعاد توليده كـ artifact باسم `egymt-regenerated-pubspec-lock`. **لا يُرفع إلى الفرع تلقائياً.** المسار:
1. دفع التعديلات إلى `development/chat-upgrade`.
2. تشغيل الـ workflow، وإن فشل `pub get` يظهر سبب الفشل بالتحديد في السجل.
3. تنزيل artifact القفل، ومراجعته (يجب أن تختفي `flutter_icons` و`fluttertoast` و`google_sign_in`، وتُطابق إصدارات Firebase قيودها).
4. استبدال `pubspec.lock` بالملف المعاد توليده في commit مستقل، ثم إعادة تشغيل الـ workflow حتى تنجح كل الخطوات.

## 3. dev-verify.yml
- **الفرع:** تغيّر من `dev` إلى `development/chat-upgrade` كما طُلب. `workflow_dispatch` ما زال موجوداً للتشغيل اليدوي من أي فرع.
- **الخطوات:** كما هي (pub get، pub deps، analyze، test، build APK) مع إضافة خطوة تصدير القفل.
- **تأكيد الفرع:** لا يعمل على `main` ولا على `dev`.

## 4. android.yml
- **لم يُحذف ولم يُعدَّل** (تحقق بالمقارنة مع الأصل: متطابق).
- يحتوي على `flutter pub upgrade file platform`، وهذه الخطوة ما زالت لازمة كخطوة مؤقتة، وقرار حذفها يكون بعد نجاح البناء دون الخطوة.

## 5. توافق Gradle وJava وFlutter (قراءة من الملفات، لم يُتحقق بالتشغيل)

| المكوّن | الإصدار | التوافق |
|---|---|---|
| Flutter | 3.7.12 (Dart 2.19.6) | مثبت في CI، والـ workflow يتحقق من Dart 2.19.x |
| Java | 11 (temurin) في CI | متوافق مع AGP 7.3 وGradle 7.5 |
| Gradle | 7.5 (`gradle-wrapper.properties`) | Gradle 7.5 يلزم AGP 7.3 ما دام أعلى من 7.4 |
| Android Gradle Plugin | 7.3.0 | متوافق مع Gradle 7.5 |
| Kotlin | 1.7.10 | متوافق مع AGP 7.3 |
| google-services plugin | 4.3.15 | متوافق مع AGP 7.x |
| compileSdk / targetSdk | 33 | مناسب لـ AGP 7.3 |
| minSdk | 21 | مناسب |

**ملاحظة:** هذا التقييم من قراءة الملفات ومعرفة بتوافق الإصدارات، وليس نتيجة بناء. أما توافق Firebase مع Dart 2.19 فلا يمكن الجزم به قبل `pub get`.

## 6. ما لم يتغير
- ميزات المراحل الأولى والثانية والثالثة: لم تُمس.
- قواعد Firebase المنشورة (`firestore.rules`): لم تُمس. القواعد المقترحة لم تُنشر.
- مشروع Firebase `egymt-5d3ac` ومعرّف الحزمة: كما هما.
- لا خدمات مدفوعة مضافة.

## 7. ما يبقى قبل إغلاق المرحلة صفر
1. نتيجة `dev-verify` على `development/chat-upgrade`، بكل خطواتها.
2. artifact القفل المعاد توليده، واستبداله في commit مستقل بعد المراجعة.
3. إثبات نجاح `flutter analyze` و`flutter test` و`flutter build apk --debug` من CI، لا من هذه البيئة.
