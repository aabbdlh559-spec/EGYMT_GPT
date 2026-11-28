# EGYMT-V4 — تطبيق الدردشة

> هذا المستودع هو نسخة العمل `EGYMT-V4`، منفصل عن `EGYMT-V2` و`EGYMT-V3`.

## الحالة الحالية

- GitHub Actions نجح في التحليل والاختبارات وبناء Android Debug APK في التشغيل الذي أنشأ الإصدار التجريبي **build #9**.
- [تنزيل APK التجريبي من Releases](https://github.com/aabbdlh559-spec/EGYMT-V4/releases/tag/egymt-v4-build-9).
- ملف `pubspec.lock` تم توليده بواسطة CI وحفظه في المستودع.
- تم تحديث طريقة نشر APK لتستخدم GitHub CLI بدلاً من action قديم يصدر تحذير Node.js 20؛ يلزم تشغيل جديد للتحقق من التعديل.
- هذا بناء Debug للتجربة، وليس إصدار متجر نهائياً. ولم يُختبر بصرياً على هاتف المستخدم بعد.

## المتطلبات

- Flutter 3.7.12 (Dart 2.19.6) و Java 11.
- مشروع Firebase: `egymt-5d3ac`، ومعرّف التطبيق: `com.etechviral.self_host_group_chat_app`.

## التشغيل محلياً

1. أنشئ `android/local.properties` وفيه `flutter.sdk=/path/to/flutter`.
2. نفّذ بالترتيب:
   ```
   flutter pub get
   flutter gen-l10n
   flutter analyze
   flutter test
   flutter build apk --debug
   ```
   ملف `app_localizations.dart` يُولَّد من ملفي ARB، ولا يوجد في المستودع قبل `pub get`.

## ملف pubspec.lock

الملف موجود في المستودع، وقد ولّده GitHub Actions بواسطة `flutter pub get` وحُفظ في commit `0fa7dff`. لا تعدّله يدوياً؛ Workflow يعيد حله عند تغيّر الاعتماديات ويحفظ التغيير على `main`.

## اللغة

- العربية (RTL) والإنجليزية (LTR)، وتتبع لغة الجهاز عند أول تشغيل.
- الاختيار يُحفظ على الجهاز (`shared_preferences`) وفي `users/{uid}.language`.
  لذلك يبقى بعد إعادة التشغيل وبعد تسجيل الخروج. إذا كان للحساب لغة محفوظة فهي تتغلب على لغة الجهاز.
- تغيير اللغة: صفحة الحساب، أو من شاشة الدخول عندما لا يكون أحد مسجلاً.
- كل النصوص في `lib/l10n/app_en.arb` و`app_ar.arb`. لا تكتب نصاً ظاهراً للمستخدم في ملفات Dart؛ الاختبارات تفشل إن فعلت.

## تسجيل الدخول والحساب

- أول فتح: دخول تلقائي كضيف. إعادة الفتح تعيد نفس الضيف.
- صفحة الحساب: ربط بريد وكلمة مرور (نفس UID)، ربط Google (إن فُعّل)، الدخول إلى حساب موجود، تسجيل الخروج.
- الخروج من حساب مربوط يفتح شاشة الدخول. الخروج من ضيف ينهيه نهائياً (يظهر تحذير).
- الحسابات لا تُدمج تلقائياً أبداً.

## Google Sign-In

الكود فعلي (`google_auth_gateway.dart`) لكنه **معطّل افتراضياً ولا يظهر له زر**. لتفعيله:
1. فعّل مزوّد Google في Firebase Console ← Authentication.
2. أضف بصمتي SHA-1 وSHA-256 لتطبيق Android ونزّل `google-services.json` جديداً (`oauth_client` فيه فارغ حالياً).
3. ابنِ بالعلم: `flutter build apk --dart-define=GOOGLE_SIGNIN_ENABLED=true`.

## المجموعات

القواعد المنشورة تمنع قراءة قائمة الأعضاء وإزالتهم وتغيير أدوارهم وتعديل بيانات المجموعة وتعديل/حذف الرسائل.
لذلك لا تظهر هذه العناصر؛ تُظهر صفحة معلومات المجموعة الاسم والصورة والمالك ودورك فقط.
الأعلام في `lib/features/data/groups/group_capabilities.dart`، وتُفعَّل بعد نشر القواعد المقترحة
(`PROPOSED_FIRESTORE_RULES.md`) بموافقتك. **لم تُنشر أي قاعدة.**

## سير العمل (GitHub Actions)

الموجود فعلياً في `.github/workflows/`:
- `verify-flutter.yml`: عند الدفع إلى `main` أو `development/**` وعند pull request ويدوياً. يشغّل pub get وgen-l10n وanalyze وtest وبناء APK debug، ويرفع APK وpubspec.lock.
- `unpack-project.yml`: يدوي، يفك أرشيف المشروع من جذر المستودع (الاسم الافتراضي `EGYMT-V3-REDESIGN-BATCH2.zip`).

ملفا `dev-verify.yml` و`android.yml` المذكوران في وثائق سابقة **غير موجودين** في هذا المشروع.

## الحضور (Presence)

- "متصل" فقط عند جلسة مفتوحة ونبضة حديثة. نبضة كل 5 دقائق، والانقطاع المفاجئ يُكتشف بعد 12 دقيقة كحد أقصى.
- قواعد `presence` والمحادثات الخاصة في `firestore.rules.proposed` ولم تُنشر، لذلك **الحضور والمحادثات الخاصة موقوفان** (`ProposedRulesFeatures` = false) ولا يظهران كأنهما يعملان. بعد نشر القواعد بموافقتك اقلب العلمين إلى true.
