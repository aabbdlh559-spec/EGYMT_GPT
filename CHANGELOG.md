## تنظيم المجموعات والأصدقاء (الخصوصية)

- مجموعاتي: عضويتي الفعلية فقط. اكتشاف المجموعات، المجموعات التي أديرها، أصدقائي، والبحث عن أصدقاء: صفحات منفصلة.
- حذف المجموعة (مالك فقط، بتأكيد) ومغادرة المالك بنقل الملكية (دالة `transferOwnership`)، ومغادرة العضو.
- مفتاح "الظهور في اكتشاف المستخدمين"، وتصنيفات المجموعات، وقواعد `userDirectory` و`friendRequests` و`friendships`.
- حذف مسارات تحميل كل المستخدمين وكل المجموعات. التفاصيل: `docs/GROUPS_FRIENDS_PRIVACY_AR.md`.

## EGYMT-V4 — CI validation and release

- Verified GitHub Actions run: dependencies, localization generation, static analysis, tests, and Android debug APK build succeeded.
- Published debug APK: [EGYMT-V4 build #9](https://github.com/aabbdlh559-spec/EGYMT-V4/releases/tag/egymt-v4-build-9).
- CI-generated `pubspec.lock` committed to `main` (commit `0fa7dff`).
- Updated release publishing from `softprops/action-gh-release@v2` to GitHub CLI to avoid the Node.js 20 deprecation warning; pending a fresh workflow run for verification.

## Redesign batch 1 — الترجمة واللغة والحساب (غير مُختبرة)

### مضاف
- `l10n.yaml`، `lib/l10n/app_en.arb`، `lib/l10n/app_ar.arb`.
- `lib/features/data/locale/locale_logic.dart`، `lib/features/presentation/cubit/locale/locale_cubit.dart`.
- `lib/features/presentation/pages/account_page.dart`.
- `lib/features/data/auth/google_auth_gateway.dart` (واجهة فقط).
- `lib/features/data/groups/group_capabilities.dart`.
- `test/l10n_arb_test.dart`، `test/locale_logic_test.dart`.
- `PROPOSED_FIRESTORE_RULES.md` (غير منشور)، `IMPLEMENTATION_REPORT.md`.

### معدّل
- `pubspec.yaml`: `flutter_localizations` و`generate: true`.
- `lib/main.dart`: `MaterialApp` بالترجمة واللغة المحفوظة، وإزالة مغلّف الاتجاه القديم.
- `startup_gate.dart`، `customTabBar.dart`، `home_page.dart`: نصوص مترجمة، وزر الحساب، وتحميل اللغة المحفوظة.
- `group_management_page.dart`: إخفاء إزالة الأعضاء، وترقية المشرف، وتعديل الاسم والصورة، لأن القواعد الحالية تمنعها.
- `widgets/theme/style.dart`: إزالة خط Cairo غير الموجود، وإزالة `egymtTextDirection`.

### لم يُعدَّل
- `firestore.rules` المنشورة، و`pubspec.lock`، و`dependency_overrides`، و`android.yml`، ومعرّف الحزمة، ومشروع Firebase، ومعرّف المستخدم الثماني الموجود.
## Phase 0 — توافق الحزم وسير العمل (غير مُختبرة في هذه البيئة)

### معدّل
- `.github/workflows/dev-verify.yml`: الفرع تغيّر إلى `development/chat-upgrade`، وأُضيف تصدير `pubspec.lock` المعاد توليده كـ artifact.

### لم يُعدَّل
- `pubspec.lock` (لم يُعدَّل يدوياً)، و`pubspec.yaml`، و`android.yml`، وقواعد Firebase المنشورة، وميزات المراحل الثلاث.

### تشخيص
- القفل لا يحقق قيود `pubspec.yaml` في 4 حزم Firebase، ويحتوي على 3 تبعيات قديمة غير موجودة في `pubspec.yaml`. التفاصيل في `PHASE0_REPORT.md`.

# CHANGELOG

## Redesign batch 2 — إكمال الترجمة والتصميم واللغة والمجموعات (غير مُختبرة)

### مضاف
- `language_store.dart`، `language_switch.dart`، `l10n_texts.dart`، `link_account_dialog.dart`، `user_search.dart`، `direct_chat_errors.dart`.
- 172 مفتاح ترجمة جديداً (المجموع 197)، ومكوّنات EgymtCard/Tile/EmptyState/Loading.
- حزمتا `shared_preferences` و`google_sign_in`، وعلم البناء `GOOGLE_SIGNIN_ENABLED`.
- اختبارات: cubit اللغة، الصلاحيات، الأخطاء، البحث، الواجهات، تغطية ARB.

### معدّل
- كل الشاشات: نصوص مترجمة، تصميم، حواشٍ اتجاهية. `LocaleCubit` يحفظ محلياً وعلى الحساب.
- `PresenceLogic` يُرجع بيانات (`PresenceStatus`) لا نصاً. أخطاء المحادثة الخاصة والمصادقة أصبحت enums.
- معلومات المجموعة لا تستعلم قائمة الأعضاء المحجوبة بالقواعد. إخفاء تعديل/حذف رسائل المجموعات.
- workflows: `verify-flutter.yml` يبلّغ عن غياب القفل، و`unpack-project.yml` لا يشترطه.

### محذوف
- `on_boarding_page.dart`، `onBoarding_entity.dart`، `custom_deaf_text_field_widget.dart` (كود ميت)، ودوال `toast` وأخواتها غير المستخدمة.
- `pubspec.lock` القديم غير المتزامن (يُعاد توليده في CI).

### لم يُعدَّل
- `firestore.rules` و`firestore.rules.proposed` (غير منشورة)، Firebase، معرّف الحزمة، بيانات المستخدمين.

## Unreleased — مراجعة الأمان والتنظيف والتكلفة للحضور (توثيق فقط)

### مضاف
- `REVIEW_PHASE3_SECURITY_COST.md`: تحليل ما تمنعه القواعد وما لا تمنعه، وحالة التنظيف، وقراءات `collectionGroup`، وتقديرات التكلفة بافتراضات موضحة.

### لم يُعدَّل
- الكود، وقواعد الجلسات المقترحة، و`firestore.rules` المنشورة.

## Unreleased — مراجعة المرحلة 3: الحضور بجلسات مستقلة (غير مُختبرة)

### أُصلح
- استُبدل عداد `openSessions` بمستند جلسة لكل تشغيل: `presence/{uid}/sessions/{sessionId}`.
  السبب: الإغلاقات المعلّقة والتطبيقات المقتولة كانت تُفسد العداد، وسقف القواعد (20) كان يقفل الحضور نهائياً.
- القواعد المقترحة تقبل `seenAt` ضمن نافذة زمنية حول وقت الخادم، فلا تُعاد كتابة نبضات قديمة كأنها جديدة.
- تنظيف جلسات الأيام السابقة عند بدء التطبيق.

### معدّل
- `presence_logic.dart`: الاتصال يعتمد على وجود جلسة حية بعمر أقل من 12 دقيقة.
- `presence_service.dart`: `PresenceTracker` يكتب ويحذف جلسته فقط، و`PresenceRepository` يقرأ الجلسات (واستعلام `collectionGroup` للقائمة).
- `test/presence_logic_test.dart`: مُحدَّث لنموذج الجلسات.
- `firestore.rules.proposed`: قواعد الجلسات (غير منشورة). `firestore.rules` المنشورة لم تتغير.
- `REVIEW_PHASE3.md`: تقرير المراجعة الكامل.

## Unreleased — المرحلة 3: الحضور (غير مُختبرة)

### مضاف
- `lib/features/data/presence/presence_logic.dart`: قواعد الاتصال وتنسيق آخر ظهور.
- `lib/features/data/presence/presence_service.dart`: `PresenceTracker` (كتابة) و`PresenceRepository` (قراءة).
- `test/presence_logic_test.dart`.
- قواعد `presence/{uid}` في `firestore.rules.proposed` (غير منشورة).

### معدّل
- `home_page.dart`: تشغيل الحضور عند فتح الشاشة الرئيسية وإيقافه عند الإغلاق.
- `all_users_page.dart` و`single_item_user_widget.dart`: عرض الحالة تحت كل مستخدم.
- `direct_chat_page.dart`: عرض الحالة في شريط المحادثة.

### لم يُعدَّل
- `firestore.rules` المنشورة، و`users` (حقل `isOnline` القديم لم يُستخدم ولم يُحذف)، والمحادثات الجماعية، و`pubspec.lock`.

## Unreleased — المرحلة 2: ميزات الرسائل (غير مُختبرة)

### مضاف
- الرد والتعديل والحذف (للمرسل فقط) والتوجيه والنسخ والتثبيت والبحث المحلي.
- حالات الإرسال والاستلام والقراءة، ومؤشر الكتابة.
- إعادة المحاولة بنفس المعرّف لمنع التكرار عند انقطاع الاتصال.
- `lib/features/data/direct_chat/message_rules.dart`: قواعد نقية قابلة للاختبار.
- `test/message_rules_test.dart`.

### معدّل
- `text_messsage_entity.dart`: إصلاح `props` (كانت تسقط عند `null`)، وإضافة الحقول الجديدة.
- `text_message_model.dart`: إضافة `toDirectDocument` للمحادثات الخاصة. `toDocument` للمجموعات لم يتغير.
- `direct_chat_service.dart` و`direct_chat_cubit.dart` و`direct_chat_page.dart`: أُعيد كتابتها للمرحلة 2.
- `firestore.rules.proposed`: قواعد التعديل والحذف والتثبيت والحالة والكتابة (غير منشورة).

### لم يُعدَّل
- `firestore.rules` المنشورة، والمحادثات الجماعية، و`pubspec.lock`.

## Unreleased — المرحلة 1: المحادثات الخاصة (غير مُختبرة)

### مضاف
- `lib/features/data/direct_chat/direct_chat_service.dart`: محادثات فردية في `directChats/{chatId}`، معرّف ثابت للطرفين، إرسال عبر Batch.
- `lib/features/presentation/cubit/direct_chat/direct_chat_cubit.dart`: فتح المحادثة وبث الرسائل والإرسال.
- `lib/features/presentation/pages/direct_chat_page.dart`: شاشة المحادثة الخاصة.
- `test/direct_chat_service_test.dart`: اختبارات معرّف المحادثة.
- `firestore.rules.proposed`: قواعد مقترحة للمحادثات الخاصة، غير منشورة.

### معدّل
- `single_item_user_widget.dart`: إضافة `onTap` اختياري.
- `all_users_page.dart`: الضغط على مستخدم يفتح المحادثة الخاصة.

### لم يُعدَّل
- `firestore.rules` (المنشورة)، والمحادثات الجماعية، و`pubspec.lock`.

## Unreleased — تعديلات المصادقة (غير مُختبرة)

### مضاف
- `lib/features/data/auth/account_link_service.dart`: ربط الحساب المجهول بالبريد وكلمة المرور باستخدام `linkWithCredential`.
- `lib/features/data/auth/auth_error_messages.dart`: رسائل خطأ واضحة لحالات الربط.
- `test/auth_error_messages_test.dart`: اختبارات لرسائل الأخطاء.
- `.github/workflows/dev-verify.yml`: سير عمل تحقق يعمل على فرع `dev`.
- `README_AR.md` و`STATUS.md` و`CHANGELOG.md`.

### معدّل
- `lib/features/presentation/cubit/auth/auth_cubit.dart`:
  - `appStarted` ينتظر استعادة الجلسة المحفوظة قبل إنشاء ضيف جديد.
  - إضافة `linkWithEmail` و`signOut` و`isGuest`.
  - الخروج يعرض شاشة الانتظار أولاً لإعادة بناء الصفحة الرئيسية بالـ UID الجديد.
- `lib/features/presentation/cubit/auth/auth_state.dart`: `Authenticated` تقارن الآن بالـ UID.
- `lib/features/presentation/pages/profile_page.dart`: قسم "Security" وحوار الربط وحوار الخروج، واستبدال `toast` برسالة `SnackBar` في حفظ الملف الشخصي.

### لم يُعدَّل
- قواعد Firestore، وقاعدة البيانات، ومشروع Firebase، واسم الحزمة، وملف `pubspec.lock`، وخطوات `android.yml`.
