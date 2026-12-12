# Firebase Analytics (GA4) في التطبيق (TAS-683)

المرجع الوحيد لكل اسم بيتبعت لـ Google Analytics من تطبيق الموبايل. الأسماء في الكود في
`lib/core/services/analytics_events.dart`، والخدمة في `lib/core/services/analytics_service.dart`.
أي event أو param أو user property جديد يتضاف في الملفين دول وفي الجدول هنا في نفس الـ PR.

## إمتى بيتبعت حاجة

الجمع الـ native **مقفول افتراضياً في كل الـ builds**:

| المنصة | المكان | القيمة |
|---|---|---|
| Android (كل الـ flavors) | `android/app/src/main/AndroidManifest.xml` | `firebase_analytics_collection_enabled=false` |
| Android dev | `android/app/src/dev/AndroidManifest.xml` | `firebase_analytics_collection_deactivated=true` (مابيتفتحش أبداً) |
| iOS (كل الـ flavors) | `ios/Runner/Info.plist` | `FIREBASE_ANALYTICS_COLLECTION_ENABLED=NO` |
| iOS dev | `ios/scripts/firebase_config.sh` (ومعاه `tashil_plist_tools.py patch-info`) | `FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED=YES` |

Dart بيفتح الجمع (`setAnalyticsCollectionEnabled(true)`) بس لما الأربعة دول يتحققوا:

1. `ENV=prod` ومش web.
2. `--dart-define=ANALYTICS=on`: يتضاف في workflows المتجر بس (`android-release.yml` و`deploy-ios.yml`)، **بموافقة
   المستخدم** (لسه مااتضافش في PR الكود، فلحد ما يتضاف، نسخ المتجر كمان صامتة).
   نسخ `PR User Test builds` (prod من غير `ANALYTICS=on`) صامتة، والخدمة بتندَه فيها
   `setAnalyticsCollectionEnabled(false)` احتياطي.
3. زرار الإعدادات «مشاركة إحصائيات الاستخدام» شغال (شغال من الأول، ومتحفوظ في SharedPreferences
   بالـ key `analytics_user_opt_in`). الإيقاف = `setAnalyticsCollectionEnabled(false)` + `resetAnalyticsData()`.
4. Remote Config `analytics_enabled` مش `false` (الـ kill switch).

### الـ kill switch `analytics_enabled`

- من غير `setDefaults` (الـ native بيستبدل الـ defaults كلها، وده كان هيتسابق مع `DelegateOtpConfig`).
- القيمة بـ `getValue`: لو `source == valueStatic` (مش موجودة في الـ console أو لسه ماتعملهاش fetch) تبقى **مسموح**.
  بس `false` أو `0` أو `off` أو `no` بتقفل.
- مفيش `fetchAndActivate` تالت: الخدمة بتقرا القيمة بعد الـ fetch الموجود (`AppVersionGate.refresh()`، وبتستنى
  `AppVersionGate.ready` اللي بيخلص دايماً حتى لو الـ fetch فشل).
- **التوقيت:** `setAnalyticsCollectionEnabled(true)` بيتحفظ في الـ native. فأول ما الخدمة تبدأ، بتقرا القيمة اللي اتعملها
  activate في تشغيل قبل كده، ولو `false` بتقفل الجمع على طول قبل الـ fetch. يعني لو الـ switch اتقفل والقيمة وصلت
  الجهاز قبل كده، بيتطبق في نفس التشغيل. ولو لسه ماوصلتش، بيتطبق بعد الـ fetch بثواني (`activateTimeout` 12 ثانية
  بالكتير)، وممكن الـ native يكون بعت `session_start` في الثواني دي.

### الـ background isolates

الـ `callbackDispatcher` بتاع workmanager والـ FCM background handler مابيندهوش `AnalyticsService.initialize()`،
فكل methods الخدمة no-op هناك. و`offline_sync_done` بيتبعت من الـ repository (`syncPendingAttendance`) في الـ foreground isolate بس.

## الأحداث

الـ params كلها من قيم ثابتة (`AnalyticsParams.allowed`)، وأي قيمة تانية بتتبعت `other`، وأي param مش في القايمة
بيتشال. ممنوع uid أو تليفون أو رقم قومي أو اسم أو فرع أو أي نص حر.

| الحدث | إمتى | الـ params |
|---|---|---|
| `login_success` | `AuthAuthenticated` بعد حدث دخول | `method`: `manual` / `auto` / `phone_otp` / `mfa` / `organization_select` |
| `login_failure` | `AuthError` أو `AuthDeviceMismatchState` بعد محاولة دخول (مش الدخول التلقائي) | `reason`: كود `AuthFailure` (`invalid_phone`، `invalid_credentials`، `device_mismatch`، …) أو `other` |
| `login_otp_required` | الدخول محتاج OTP | — |
| `login_mfa_required` | الدخول محتاج TOTP | — |
| `check_in_success` | `AttendanceCheckedIn` | `flow`: `normal` / `switch_branch` |
| `check_in_failure` | `AttendanceError` بعد حضور | `flow`، و`reason`: `outside_geofence` أو اسم `DelegateMessage` (snake_case) أو `other` |
| `check_out_success` | `AttendanceCheckedOut` | — |
| `check_out_failure` | `AttendanceError` بعد انصراف | `reason` |
| `offline_sync_done` | run واحد لإرسال طابور الحضور offline خلص، **وكان فيه سجلات مستنية لما بدأ** (`AttendanceOfflineQueue.pendingCount` > 0). مرة واحدة لكل run أياً كان اللي بدأه: الـ shell بتاع المندوب (`OfflineQueueSender`: الفتح والـ resume ورجوع النت والـ retry)، أو تاب الحضور، أو حضور/انصراف online. اللي بينضم لـ run شغال (TAS-787) مابيتحسبش تاني. والـ queue الفاضي وشاشة المشرف (`userId` فاضي) مابيتحسبوش. الـ hook: `offlineSyncRunObserver` في `attendance_repository_impl.dart` (قراية بس) | `result`: `success` / `failure` / `rejected` (`rejected` لما سجل اترفض ومفيش غيره مستني، TAS-790) |
| `notification_open` | كل دوسة على إشعار (قبل ما التطبيق يقرر يفتح صفحة ولا لأ؛ الإشعارات اللي مالهاش صفحة بتتحسب برضه) | `type`: نوع الإشعار من القايمة الثابتة أو `other` |
| `salary_viewed` | فتح «مرتبي» (`DelegateMySalaryScreen`) | — |
| `penalty_viewed` | فتح «المخالفات والغرامات» من قايمة المندوب | — |
| `task_opened` | فتح تفاصيل مهمة (`TaskDetailsScreen`) | — |
| `photo_submitted` | `PhotoUploadSuccess` أو `PhotoBatchUploadSuccess` فيها صورة واحدة على الأقل | `mode`: `online` / `offline` |
| `app_update_prompt` | بوابة التحديث الإجباري قفلت التطبيق (مرة في التشغيل) | `platform`: `android` / `ios` |

الأحداث اللي بتحصل قبل قرار البداية (قبل `AppVersionGate.ready`) بتستنى في الذاكرة (30 بالكتير)، وبتتبعت لو القرار
فتح الجمع، وإلا بتتشال.

## الشاشات (`screen_view`)

- `screen_view` التلقائي مقفول (`google_analytics_automatic_screen_reporting_enabled=false` و
  `FirebaseAutomaticScreenReportingEnabled=false`).
- كل صفحة من الـ router (GoRoute، ومنها `push` وصفحات HR shell اللي بتشارك page key واحد) بتتبعت باسم الـ route
  pattern (`/tasks/:taskId`)، مش الـ location الحقيقي، عن طريق listener على `routerDelegate`.
- observer على الـ root navigator بيبعت الـ routes اللي من غير page بس لو ليها اسم (`RouteSettings(name: '/…')`).
  الـ routes اللي من غير اسم (`Navigator.push(MaterialPageRoute)`، والـ dialogs والـ sheets) بتتتجاهل.
- مفيش `ShellRoute` في الـ router؛ الـ HR shell عبارة عن GoRoutes، فالـ listener بيغطيها.

## الـ user properties

| الاسم | القيمة |
|---|---|
| `role` | `UserRole.name` |
| `company_id_hash` | أول 16 حرف hex من SHA-256(`tashil-ga4-company-v1` + companyUID)، و`null` لو مفيش شركة |
| `private_label` | `true` / `false` بس: عنده صلاحية private label ولا لأ. بيتحط `false` مع الدخول (إلا super admin)، والقيمة الحقيقية من شاشة التسويق لما الصلاحيات تتحمّل |

- الـ salt جوه التطبيق، فأي حد يقدر يحسب الـ hash لـ company id معروف. ده مقبول لأن الهدف تجميع مش سرية.
  **الـ salt مايتغيرش بين النسخ** وإلا الأرقام تتقسم.
- مفيش `setUserId` بأي قيمة.
- مع الخروج (أو فقد الجلسة): `setUserId(null)`، والـ 3 properties بـ `null`، و`resetAnalyticsData()` (الأجهزة المشتركة، TAS-76).

## الإعلانات

- Android: `google_analytics_adid_collection_enabled=false`، و`google_analytics_default_allow_ad_personalization_signals=false`،
  وpermission `com.google.android.gms.permission.AD_ID` بتتشال في الـ merge (`tools:node="remove"`).
- iOS: `GOOGLE_ANALYTICS_ADID_COLLECTION_ENABLED=NO`، و`GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED=NO`،
  و`GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS=NO`، و`$FirebaseAnalyticsWithoutAdIdSupport = true`
  في `ios/Podfile` (النسخة من غير `AdSupport`، لما الـ plugin يتحل بـ CocoaPods). مفيش ATT.
- **Swift Package Manager:** لو الـ build بيحل `firebase_analytics` بـ SPM (`deploy-ios.yml` مابيقفلش SPM، عكس
  `pr-user-test-builds.yml`)، الـ `Package.swift` بتاعه بياخد `FirebaseAnalyticsCore` (من غير AdSupport) بس لو
  متغير البيئة `FIREBASE_ANALYTICS_WITHOUT_ADID` موجود وقت الـ build. فيتضاف `FIREBASE_ANALYTICS_WITHOUT_ADID=true`
  لخطوة الـ build في `deploy-ios.yml` مع `ANALYTICS=on` (بموافقة المستخدم)، ويتفحص الـ `.app` المبني إن
  `AdSupport.framework` مش مربوط قبل ملء App Privacy.

## التست

- `test/core/services/analytics_service_test.dart`: الـ gates، والزرار، والـ kill switch، والـ buffer، والخروج.
- `test/core/services/analytics_events_test.dart`: قواعد الأسماء والقيم، ومفيش بيانات شخصية.
- `test/core/services/analytics_trackers_test.dart`: الـ transitions والـ route patterns والـ observer
  (ومزامنة بتتحسب مرة واحدة حتى لو الـ bloc رجّع نفس `lastSync`).
- `test/android/analytics_manifest_test.dart` و`test/ios/analytics_info_plist_test.dart`: الإعدادات الـ native.
