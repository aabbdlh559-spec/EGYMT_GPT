# قواعد Firestore المقترحة للمجموعات — غير منشورة

> **حالة هذا الملف:** مقترح فقط. لم يُنشر، ولم يُعدَّل `firestore.rules` المنشورة. كل قاعدة هنا تحتاج اختباراً في محاكي Firebase ثم موافقة صاحب المشروع قبل النشر. لم يُختبر أي من هذه القواعد في هذه البيئة.

## سجل نشاط الإدارة والحذف الآمن

أضيفت مسودة قاعدة للمسار `groupChatChannel/{groupId}/activity/{activityId}`:
- القراءة للمالك/المشرف فقط.
- الإنشاء للمالك/المشرف فقط، ويجب أن يطابق `actorUid` المستخدم المصادق وأن يكون `createdAt` وقت الخادم.
- لا يسمح بتعديل السجل أو حذفه.
- السجل تاريخ إدارة مفيد، لكنه **ليس تدقيقاً غير قابل للتلاعب**؛ المشرف الموثوق يستطيع تسجيل أحداث من العميل، وقد يفشل التسجيل بعد نجاح العملية. لا تستخدمه كدليل امتثال.

أضيفت أيضاً وظيفة callable في `functions/index.js` لحذف المجموعة باستخدام Admin SDK:
- تتحقق من أن المنفذ هو مالك المجموعة.
- تحذف شجرة `groupChatChannel/{groupId}` كاملة، ثم الدعوات والمراجع المخفية، ثم وثيقة المجموعة.
- تتيح إعادة المحاولة إذا انقطع التنفيذ في منتصف الحذف.
- تحتاج نشر Cloud Functions (قد يتطلب تفعيل الفوترة) واختبارها أولاً. واجهة الحذف معطلة حالياً عبر `GroupCapabilities.deleteGroup = false` إلى أن يتم النشر والاختبار بموافقة صاحب المشروع.

لا تنشر القواعد المقترحة ولا الوظيفة إلى Firebase تلقائياً من CI.

---

## لماذا نحتاجه

القواعد الحالية (وقت كتابة هذا الملف) تمنع الميزات التالية، وقد أُخفيت أو عُطّلت في الواجهة عبر `lib/features/data/groups/group_capabilities.dart`:

| الميزة | السبب في القواعد الحالية | الحالة في الواجهة |
|---|---|---|
| إزالة عضو | `members/{id}`: `allow delete: if false` | مخفية |
| ترقية مشرف / سحب الإشراف | `members/{id}`: التحديث مسموح لصاحب الوثيقة نفسه فقط | معطّلة |
| تعديل اسم المجموعة وصورتها | `groups/{id}`: التحديث مسموح لـ `lastMessage` و`creationTime` فقط | معطّلة |
| مغادرة المجموعة | لا توجد قاعدة حذف لعضوية الشخص نفسه | غير موجودة |
| حذف المجموعة | `groups` و`groupChatChannel`: `allow delete: if false` | غير موجودة |
| عرض قائمة الأعضاء كاملة | `members/{id}`: القراءة مسموحة لوثيقة صاحبها فقط، فلا تنجح قراءة المجموعة كلها | **تحتاج القاعدة أدناه** |

## الدوال المساعدة

تُضاف داخل `match /databases/{database}/documents` بجانب `isGroupMember` الموجودة:

```
function isGroupOwner(groupId) {
  return signedIn()
    && get(/databases/$(database)/documents/groups/$(groupId)).data.uid == request.auth.uid;
}

function isGroupStaff(groupId) {
  return signedIn()
    && exists(/databases/$(database)/documents/groupChatChannel/$(groupId)/members/$(request.auth.uid))
    && get(/databases/$(database)/documents/groupChatChannel/$(groupId)/members/$(request.auth.uid)).data.role in ['owner', 'moderator'];
}
```

## قواعد `groups/{groupId}` (بديل للكتلة الحالية)

```
match /groups/{groupId} {
  allow read: if signedIn();

  // Create: unchanged from the live rules.
  allow create: if signedIn()
    && request.resource.data.uid == request.auth.uid
    && request.resource.data.groupId == groupId;

  allow update: if isGroupMember(groupId) && (
    // 1. Any member updates the chat preview (unchanged behaviour).
    request.resource.data.diff(resource.data).affectedKeys()
      .hasOnly(['lastMessage', 'creationTime'])
    ||
    // 2. Owner or moderator edits the name and photo only.
    (isGroupStaff(groupId)
      && request.resource.data.diff(resource.data).affectedKeys()
        .hasOnly(['groupName', 'groupProfileImage'])
      && request.resource.data.groupName is string
      && request.resource.data.groupName.size() > 0
      && request.resource.data.groupName.size() <= 60)
  );

  // Delete: owner only. Subcollections must be removed first (see the group section below).
  allow delete: if signedIn() && request.auth.uid == resource.data.uid;
}
```

**الصلاحيات:**
- **المالك:** كل ما يخص المجموعة، بما فيه الحذف.
- **المشرف:** تعديل الاسم والصورة فقط.
- **العضو:** الرسائل وتحديث المعاينة، ولا يعدّل بيانات المجموعة.

## قواعد `groupChatChannel/{groupId}` (الحذف للمالك فقط)

```
match /groupChatChannel/{groupId} {
  allow read: if signedIn() && groupExists(groupId);
  allow create, update: if signedIn()
    && groupExists(groupId)
    && request.resource.data.groupChannelId == groupId
    && request.resource.data.keys().hasOnly(['groupChannelId']);
  allow delete: if isGroupOwner(groupId);
  ...
}
```

## قواعد `members/{memberId}` (قراءة الأعضاء، والترقية، والإزالة، والمغادرة)

استبدل كتلة `match /members/{memberId}` الحالية بما يلي:

```
match /members/{memberId} {
  // Any member can list the group's members.
  allow read: if isGroupMember(groupId);

  // Self-join: unchanged from the live rules (member creates own document, role computed).
  allow create: if signedIn()
    && request.auth.uid == memberId
    && groupExists(groupId)
    && request.resource.data.uid == request.auth.uid
    && request.resource.data.role ==
      (get(/databases/$(database)/documents/groups/$(groupId)).data.uid == request.auth.uid
        ? 'owner' : 'member')
    && request.resource.data.keys().hasOnly(['uid', 'role', 'joinedAt']);

  // Promote or demote: owner only, only the role field, never the owner's own role.
  allow update: if isGroupOwner(groupId)
    && request.auth.uid != memberId
    && resource.data.role != 'owner'
    && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['role'])
    && request.resource.data.role in ['member', 'moderator'];

  // Remove or leave:
  //  - a member leaves by deleting their own document (the owner cannot leave yet);
  //  - the owner removes any non-owner;
  //  - a moderator removes members only (not moderators, not the owner).
  allow delete: if signedIn() && resource.data.role != 'owner' && (
    request.auth.uid == memberId
    || isGroupOwner(groupId)
    || (isGroupStaff(groupId) && resource.data.role == 'member')
  );
}
```

**الصلاحيات:**
- **المالك:** ترقية وسحب الإشراف، وإزالة أي عضو غير المالك.
- **المشرف:** إزالة الأعضاء العاديين فقط، ولا يرقّي ولا يسحب الصلاحيات.
- **العضو:** المغادرة بحذف وثيقته. لا يستطيع المالك المغادرة قبل نقل الملكية، وهذا لم يُنفَّذ بعد.

## حذف المجموعة للمالك (ملاحظة تنفيذية مهمة)

قواعد Firestore لا تحذف الوثائق الفرعية تلقائياً. لذلك حذف المجموعة يحتاج من التطبيق:
1. حذف وثائق `members` و`messages` تحت `groupChatChannel/{groupId}` بدفعات (Batch)، وكل حذف مسموح للمالك فقط.
2. حذف `groupChatChannel/{groupId}`.
3. حذف `groups/{groupId}`.

هذا الترتيب مهم، لأن حذف `groups` أولاً يجعل `isGroupOwner` غير قابلة للتقييم في باقي الحذف.

## ما لم يُغطَّ هنا
- **الدعوات والانضمام:** تحتاج تصميماً مستقلاً (رابط دعوة أو كود)، ولن تُكتب قاعدة لها قبل الموافقة على التصميم.
- **نقل ملكية المجموعة:** لم يُكتب له تدفق.
- **حدود أحجام الصور:** الرابط الحالي يُخزَّن كنص، ولا تفرض القواعد صيغته.

## خطوات قبل النشر
1. اختبار كل قاعدة في محاكي Firebase بسيناريوهات: مالك، مشرف، عضو، غريب، وعضو يحاول ترقية نفسه.
2. التأكد من أن `get()` داخل الدوال المساعدة لا تتجاوز حد الاستدعاءات.
3. موافقة صاحب المشروع كتابةً.
4. النشر من لوحة Firebase أو Firebase CLI بعد الموافقة، ثم تفعيل الأعلام في `GroupCapabilities` واحداً واحداً مع اختبار كل تدفق على جهاز.
