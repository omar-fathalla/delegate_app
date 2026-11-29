# تنضيف بيانات الإنتاج بعد نسخة المتجر (TAS-439 و TAS-440)

السكريبتين دول مش بيتنشروا، ومش متسجلين في `index.js`. الاتنين:
- بيشتغلوا **dry-run** افتراضيًا.
- محتاجين `--apply` علشان يكتبوا.
- مايشتغلوش على الإنتاج غير بـ `--allow-prod-project=practice-firebase-72df1`، وبموافقة المستخدم مكتوبة في نفس السيشن.

| السكريبت | التيكت | بيمسح إيه |
| --- | --- | --- |
| `cleanup-roleless-users-docs.js` | TAS-439 | مستندات `users/{uid}` اللي من غير role، واللي النسخ القديمة عملتها وقت رفع صورة البروفايل أو مسحها |
| `cleanup-ghost-delegate-docs.js` | TAS-440 | مستندات المناديب الفاضية (ghost) تحت `organizations/*/companies/*/delegates` |

## اللي مشترك بين الاتنين (`doc-backup.js`)

- **backup قبل أي مسح:**
  - `--backup=<file.json>` إجباري مع `--apply`.
  - الملف بيتكتب بصلاحية `0600`، ومش بيتكتب فوق ملف موجود.
  - فيه المسار والبيانات كاملة لكل مستند هيتمسح، والـ Timestamp والـ GeoPoint والـ reference بعلامات بترجع زي ما كانت.
- **مسح كل مستند لوحده:**
  - كل مستند بيتمسح لوحده، وبشرط إن `updateTime` بتاعه ماتغيرش من ساعة ما اتقرا.
  - التقرير بيعدّ اللي حصل فعلًا: `deleted` و`skippedChanged` و`alreadyGone` (اتمسح من حد تاني) و`failed`.
  - ولو فيه `failed`، السكريبت بيخرج بكود 2.
- **سجل المسح:** كل مسار بيتمسح فعلًا بيتكتب في `<backup>.deleted` أول ما يتمسح.
  - لو الكتابة في السجل فشلت، المستند بيكون اتمسح خلاص. السكريبت بيطبع مساره على stderr، وبيعدّه في `logFailed`. ضيفه في `<backup>.deleted` بإيدك قبل أي rollback.
- **`--expect=N`:**
  - إجباري مع `--apply` على الإنتاج، وN هو `toDelete` من الـ dry-run اللي المستخدم وافق عليه.
  - ولو العدد اتغير، السكريبت بيقف من غير ما يكتب حاجة، ولا حتى الـ backup.
- **rollback:**
  - `--rollback=<file.json>` بيرجّع **اللي السكريبت مسحه بس**، يعني المسارات اللي في `<backup>.deleted`. أما المستند اللي اتمسح من حد تاني فمابيرجعش.
  - من غير `--apply` بيعرض العدد بس.
  - عمره ما بيكتب فوق مستند رجع اتعمل تاني، لأنه بيستعمل `create()`.
  - بيرفض لو الـ backup من سكريبت تاني أو من مشروع تاني، أو لو ملف `.deleted` مش موجود.

## TAS-439: مستندات `users` اللي من غير role

**الـ role الفاضي** يعني: الحقل مش موجود، أو قيمته `''`، أو مش string. وده نفس `roleOf()` اللي في `firestore.rules`.

**الحقول المسموحة:** `photoURL`، `profileImageUrl`، `personalPhotoURL`، `profileImagePath`، `updatedAt`، `uid`. ولو المستند فيه أي حقل تاني (اسم، `phoneNumber`، `fcmToken`، ...) بيتساب.

بعد كده بيدوّر على مستندات المندوب اللي ليها نفس الـ id (بالـ doc id أو بحقل `uid`)، وبيقسّم:

| القسم | المعنى | بيحصل إيه |
| --- | --- | --- |
| `onlyTimestamp` | مفيش صورة خالص («مسح الصورة» في النسخة القديمة) | يتمسح |
| `photoMatches` | كل لينك صورة موجود في مستند مندوب (الحقول أو `documents[personalPhoto]`) | يتمسح |
| `photoDiffers` | فيه لينك صورة مش موجود في أي مستند مندوب | يتساب |
| `noDelegateDoc` | فيه صورة ومفيش مستند مندوب | يتساب |
| `extraKeys` | فيه حقل برّه القايمة، أو role قيمته غريبة (`null` أو رقم) | يتساب |

ومع `--list-kept` بيطبع الـ ids اللي اتسابت، علشان تتراجع بالإيد.

## الترتيب على الإنتاج (كل خطوة بموافقة المستخدم)

**TAS-439** (بعد نسخة المتجر، **وبعد ما التحديث الإجباري TAS-66 يشتغل**):
1. `node scripts/cleanup-roleless-users-docs.js --project practice-firebase-72df1 --allow-prod-project=practice-firebase-72df1 --list-kept`
   - ده قراية بس. العدد بكل قسم يتكتب على التيكت.
2. بموافقة المستخدم:
   `... --apply --expect=<toDelete> --backup=/Users/fathalla/Tashil-Employee/prod/tas439-roleless-users-<YYYY-MM-DD>.json`
3. على الـ M31: نفتح بروفايل مندوب اتمسح مستنده، ونتأكد إن الصورة لسه ظاهرة.
4. بعد أسبوع: dry-run تاني علشان نشوف هل فيه مستندات رجعت اتعملت.
5. لو حصلت مشكلة:
   - `... --rollback=<نفس الملف>`، وده بيعرض العدد.
   - وبعده `... --rollback=<نفس الملف> --apply`.

**TAS-440** (بعد نشر القواعد TAS-226 على الإنتاج، **وبعد** dry-run بتاع TAS-439 ما يتعمل ويتسجل، علشان المسح هنا ممكن يغيّر أعداد TAS-439):

0. **قبل أي حاجة:** حدد نسخة `onDelegateLinkDeleted` اللي شغالة على الإنتاج (`FUNCTIONS-LEDGER.md`)، واكتبها على التيكت.
   - يوم 29 نوفمبر كانت من `deploy/ghost-fix-on-live-73269fd`.
   - النسخة دي بتمسح `deviceBindings/{id}`، وبتلغي طلبات فك الربط المفتوحة والجلسات والـ claims.
   - **مابتمسحش** `users/{id}`. أما نسخة `dev` فبتمسحه (TAS-217).
   - والاتنين بيدوّروا على النسخ الحية بحقل `uid` بس (أو بتليفون المستند اللي اتمسح، والـ ghost مفيهوش تليفون).
1. **الـ dry-run** (قراية بس، والعدد بكل قسم يتكتب على التيكت):
   `node scripts/cleanup-ghost-delegate-docs.js --project practice-firebase-72df1 --allow-prod-project=practice-firebase-72df1 --list-kept`

   | القسم | المعنى | بيحصل إيه |
   | --- | --- | --- |
   | `ghost` | مفيش نسخة حية للـ id ده | يتمسح |
   | `ghostLiveByUid` | فيه نسخة حية فيها `uid` == id، فالـ trigger هيشوفها | يتمسح |
   | `ghostLiveNoUid` | فيه نسخة حية **من غير** `uid` (تحت شركة أو برّه `companies`) | **يتساب** |

   - **ليه `ghostLiveNoUid` بيتساب:** مسحه هيخلي الـ trigger يفك ربط مندوب شغال، ويلغي جلساته (اتثبت على tashil-dev). ومساراته بتطلع في `keptLiveNoUid`، ومحتاج backfill لـ `uid` الأول.
2. **الـ apply**، لو `toDelete > 0` وبموافقة المستخدم:
   `... --apply --expect=<toDelete> --backup=/Users/fathalla/Tashil-Employee/prod/tas440-ghost-delegates-<YYYY-MM-DD>.json`
   - الـ backup فيه كمان `users/{id}` و`deviceBindings/{id}` لكل ghost هيتمسح (`related`).
3. **الـ rollback:**
   - `... --rollback=<نفس الملف> --include-related`، وده بيعرض العدد.
   - `--include-related` بيرجّع `users` و`deviceBindings` بتوع الـ ghosts اللي اتمسحت فعلًا بس.
   - **الـ rollback يتعمل على طول بعد الـ apply، مش بعد أيام.** لأن أي ربط اتفك بعد كده عن قصد هيرجع.
   - وبعده نفس الأمر بـ `--apply`.
   - طلبات فك الربط اللي الـ trigger لغاها، والجلسات والـ claims اللي اتلغت، **مابترجعش**.
   - ولو الـ rollback اتعمل، الـ triggers بتاعة الإنشاء (`auditDelegateCreateOrgs` و`stampDelegateSource` و...) هتشتغل تاني.
4. **بعد الـ apply:** على الـ M31، مندوب حقيقي كان ليه ghost اتمسح لازم يفضل داخل وشغال.
