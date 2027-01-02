// ignore_for_file: text_direction_code_point_in_literal

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get adminMenuHrSystem => 'نظام HR (HR System)';

  @override
  String get adminMenuPhotosAndPermissions => 'الصور وأذونات التصوير';

  @override
  String get adminMenuSessionControl => 'إدارة جلسات المناديب والخروج الإجباري';

  @override
  String get adminSessionControlTitle => 'إدارة الجلسات والخروج الإجباري';

  @override
  String get adminSessionControlSubtitle =>
      'تحكم إداري مباشر لإجبار المناديب على إعادة التحقق';

  @override
  String get adminMenuManageDelegates => 'المناديب — تعديل وإيقاف';

  @override
  String get adminMenuFeedbacks => 'إدارة المقترحات';

  @override
  String get adminMenuSendNotification => 'إرسال إشعار جديد';

  @override
  String get adminMenuPermissionsReport => 'تقرير أذونات التصوير';

  @override
  String get adminMenuCollections => 'التحصيلات والفواتير';

  @override
  String get adminMenuWallets => 'إدارة المحافظ والمستحقات';

  @override
  String get adminMenuTasksManagement => 'إدارة المهام';

  @override
  String get adminMenuSearch => 'الاستعلامات والبحث';

  @override
  String get appTitle => 'تسهيل';

  @override
  String get delegateApp => 'تطبيق الموظفين';

  @override
  String get login => 'تسجيل الدخول';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get loginToContinue => 'مرحباً بعودتك، يرجى إدخال بياناتك';

  @override
  String get loginSuccessful => 'تم تسجيل الدخول بنجاح!';

  @override
  String get loginButton => 'تسجيل الدخول';

  @override
  String get mobileNumber => 'رقم الجوال';

  @override
  String get password => 'كلمة المرور';

  @override
  String get motherName => 'اسم الأم';

  @override
  String get enterMobileNumber => 'يرجى إدخال رقم الموبايل';

  @override
  String get enterPassword => 'يرجى إدخال كلمة المرور';

  @override
  String get nationalIdNumber => 'الرقم القومي / الهوية الإماراتية';

  @override
  String get enterNationalId => 'يرجى إدخال الرقم القومي';

  @override
  String get invalidNationalId =>
      'الرقم القومي 14 رقمًا، أو الهوية الإماراتية 15 رقمًا تبدأ بـ 784';

  @override
  String get invalidMobileNumber => 'يرجى إدخال رقم موبايل صحيح';

  @override
  String get loginNationalIdHelp =>
      'المندوب يسجّل الدخول بالرقم القومي. باقي الأدوار تستخدم كلمة المرور.';

  @override
  String get invalidLoginCredentials =>
      'رقم الهاتف أو الرقم القومي أو كلمة المرور غير صحيح.';

  @override
  String get delegateAccountInactive =>
      'هذا الحساب موقوف حاليًا. يرجى التواصل مع إدارة تسهيل.';

  @override
  String get tooManyLoginAttempts =>
      'تم تجاوز عدد المحاولات. يرجى المحاولة لاحقاً.';

  @override
  String get loginOtpPhoneLinkedElsewhere =>
      'رقم الجوال مرتبط بحساب آخر، فلا يمكن إرسال رمز التحقق. تواصل مع الدعم الفني.';

  @override
  String get loginOtpPhoneUnavailable =>
      'تعذر تجهيز التحقق من رقم الجوال. يرجى المحاولة مرة أخرى.';

  @override
  String get loginTemporarilyUnavailable =>
      'تعذر تسجيل الدخول حالياً. يرجى المحاولة مرة أخرى.';

  @override
  String get appCheckRejected =>
      'النسخة دي من التطبيق أو الجهاز ده مش متأكد منه. حدّث التطبيق من المتجر، ولو المشكلة فضلت كلّم الدعم الفني.';

  @override
  String get rememberMe => 'تذكرني';

  @override
  String get home => 'الرئيسية';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get attendance => 'الحضور';

  @override
  String get myProfile => 'ملفي الشخصي';

  @override
  String get personalInformation => 'المعلومات الشخصية';

  @override
  String get delegateId => 'رقم المندوب';

  @override
  String get delegateRole => 'مندوب';

  @override
  String get checkIn => 'تسجيل الحضور';

  @override
  String get checkOut => 'تسجيل الانصراف';

  @override
  String get checkedInSuccessfully => 'تم تسجيل الحضور بنجاح';

  @override
  String get checkedOutSuccessfully => 'تم تسجيل الانصراف بنجاح';

  @override
  String get scanToCheckIn => 'مسح لتسجيل الحضور';

  @override
  String get scanToCheckOut => 'مسح لتسجيل الانصراف';

  @override
  String get scanQrInstruction =>
      'اعمل اسكان لـ QR Code المتواجد في مكتب التسويق.';

  @override
  String scanForAction(String action) {
    return 'امسح ل$action';
  }

  @override
  String pointCameraToQR(String action) {
    return 'وجه الكاميرا نحو QR Code لـ $action';
  }

  @override
  String checkingInAt(String branch) {
    return 'تسجيل حضور في $branch...';
  }

  @override
  String get invalidQRCode => 'QR Code غير صالح. يرجى مسح كود فرع صحيح.';

  @override
  String get currentStatus => 'الحالة الحالية';

  @override
  String get online => 'متصل';

  @override
  String get offline => 'غير متصل';

  @override
  String get active => 'نشط';

  @override
  String inLabel(String time) {
    return 'دخول: $time';
  }

  @override
  String outLabel(String time) {
    return 'خروج: $time';
  }

  @override
  String noRecordsForMonth(String month) {
    return 'لا توجد سجلات حضور لشهر $month';
  }

  @override
  String get recentHistory => 'السجل الأخير';

  @override
  String get noHistoryAvailable => 'لا توجد سجلات حضور';

  @override
  String get somethingWentWrong => 'حدث خطأ';

  @override
  String get unspecifiedBranch => 'غير محدد';

  @override
  String helloUser(String name) {
    return 'مرحباً، $name';
  }

  @override
  String historyInOut(String inTime, String outTime) {
    return 'دخول: $inTime - خروج: $outTime';
  }

  @override
  String get errorGeneral => 'حدث خطأ. يرجى المحاولة مرة أخرى.';

  @override
  String get errorNetwork => 'لا يوجد اتصال بالإنترنت.';

  @override
  String get serverUnreachableNetwork =>
      'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.';

  @override
  String get serverUnreachableDeadline =>
      'استغرق الاتصال بالخادم وقتاً أطول من المعتاد. يرجى التحقق من جودة الشبكة وإعادة المحاولة.';

  @override
  String get serverUnreachableTimeout =>
      'انتهت مهلة الاتصال بالخادم. يرجى التحقق من الإنترنت.';

  @override
  String get errorLocation => 'لم يتم العثور على موقعك.';

  @override
  String get errorOutOfRange => 'أنت خارج نطاق موقع العمل.';

  @override
  String get errorMockLocation => 'تم اكتشاف موقع وهمي. لا يمكن تسجيل الحضور.';

  @override
  String get errorAuth => 'بيانات الدخول غير صحيحة.';

  @override
  String get success => 'تمت العملية بنجاح';

  @override
  String get loading => 'جاري التحميل...';

  @override
  String get pendingSync => 'في انتظار المزامنة';

  @override
  String get settings => 'الإعدادات';

  @override
  String get companies => 'الشركات';

  @override
  String get search => 'بحث';

  @override
  String get language => 'اللغة';

  @override
  String get changeLanguage => 'تغيير اللغة';

  @override
  String get arabic => 'العربية';

  @override
  String get english => 'English';

  @override
  String languageChangedTo(String language) {
    return 'تم تغيير اللغة إلى $language';
  }

  @override
  String duration(String hours, String minutes) {
    return 'المدة: $hours س $minutes د';
  }

  @override
  String get missingCheckOut => 'انصراف مش متسجل';

  @override
  String get fullName => 'الاسم الكامل';

  @override
  String get phoneNumber => 'رقم الهاتف';

  @override
  String get birthDate => 'تاريخ الميلاد';

  @override
  String get cityLabel => 'المدينة';

  @override
  String get organizationAndCompany => 'المنظمة والشركة';

  @override
  String get organizationLabel => 'المنظمة';

  @override
  String get companyLabel => 'الشركة';

  @override
  String get positionLabel => 'المنصب';

  @override
  String get documents => 'المستندات';

  @override
  String get requestHistory => 'سجل الطلبات';

  @override
  String get personalPhoto => 'الصورة الشخصية';

  @override
  String get profileDocReplaceBlockedDuringIdReview =>
      'المندوب مستني مراجعة البطاقة الجديدة. تقدر تغيّر الصورة أو الإيصال بعد ما الإدارة توافق.';

  @override
  String profileDocEditSheetTitle(String title) {
    return 'تحديث $title';
  }

  @override
  String get profileDocEditTakePhoto => 'التقاط صورة بالكاميرا';

  @override
  String get profileDocEditPickFromGallery => 'اختيار صورة من المعرض';

  @override
  String get profileDocEditUploading => 'جاري رفع وتحديث المستند...';

  @override
  String profileDocEditSupervisorIdSent(String title) {
    return 'تم تحديث $title. المندوب هيقف لحد ما الإدارة تراجع البطاقة.';
  }

  @override
  String profileDocEditSupervisorDocSent(String title) {
    return 'تم تحديث $title وهيتراجع من الإدارة، والمندوب يفضل شغال.';
  }

  @override
  String profileDocEditUpdated(String title) {
    return 'تم تحديث $title بنجاح!';
  }

  @override
  String profileDocEditSentForReview(String title) {
    return 'اترفع $title، ومستني مراجعة. تقدر تشتغل عادي لحد ما يتراجع';
  }

  @override
  String get profileDocNationalIdFront => 'بطاقة الرقم القومي (الوجه)';

  @override
  String get profileDocNationalIdBack => 'بطاقة الرقم القومي (الظهر)';

  @override
  String get profileDocEditReplace => 'تعديل / استبدال';

  @override
  String get profileDocApprove => 'اعتماد';

  @override
  String get profileDocReject => 'رفض';

  @override
  String profileDocApproved(String title) {
    return 'تم اعتماد $title';
  }

  @override
  String profileDocRejected(String title) {
    return 'تم رفض $title';
  }

  @override
  String get nationalId => 'رقم الهوية الوطنية';

  @override
  String get authorizationLetter => 'خطاب التفويض';

  @override
  String get insuranceLetter => 'خطاب التأمين';

  @override
  String get healthCertificate => 'شهادة صحية';

  @override
  String get paymentReceipt => 'إيصال الدفع';

  @override
  String get electronicPaymentReceipt => 'إيصال دفع إلكتروني';

  @override
  String get pendingStatus => 'قيد الانتظار';

  @override
  String uploadedOn(String date) {
    return 'تم التحميل: $date';
  }

  @override
  String get clickToView => 'انقر للعرض';

  @override
  String receiptCode(String code) {
    return 'رمز الإيصال: $code';
  }

  @override
  String get noRequestsYet => 'لا توجد طلبات حتى الآن';

  @override
  String get approvedStatus => 'مقبول';

  @override
  String get rejectedStatus => 'مرفوض';

  @override
  String get noDocumentsUploaded => 'لا توجد مستندات مرفوعة';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get gender => 'الجنس';

  @override
  String get male => 'ذكر';

  @override
  String get female => 'أنثى';

  @override
  String get joinDate => 'تاريخ الانضمام';

  @override
  String get employmentDetails => 'تفاصيل العمل';

  @override
  String get statusReason => 'سبب الحالة';

  @override
  String get profileComplete => 'الملف مكتمل';

  @override
  String get profileIncomplete => 'الملف غير مكتمل';

  @override
  String reviewedBy(String name) {
    return 'تمت المراجعة بواسطة: $name';
  }

  @override
  String get notProvidedStatus => 'لم يتم تقديمها';

  @override
  String get adminDashboard => 'لوحة الإدارة';

  @override
  String get addBranch => 'إضافة فرع';

  @override
  String get branchName => 'اسم الفرع';

  @override
  String get branchLocation => 'موقع الفرع';

  @override
  String get geofenceRadius => 'نطاق الحضور (بالأمتار)';

  @override
  String get saveBranch => 'حفظ الفرع';

  @override
  String get branchAddedSuccessfully => 'تمت إضافة الفرع بنجاح';

  @override
  String get pleaseEnterBranchName => 'يرجى إدخال اسم الفرع';

  @override
  String get pleaseSelectLocation => 'يرجى تحديد الموقع على الخريطة';

  @override
  String get searchCityOrRegion => 'ابحث عن مدينة أو منطقة...';

  @override
  String get addBranchOrgsLoadFailed =>
      'فشل في تحميل المنظمات. يرجى المحاولة مرة أخرى.';

  @override
  String get addBranchSelectOrgTitle => 'اختر المنظمة التابع لها الفرع';

  @override
  String get addBranchSearchOrgHint => 'ابحث عن منظمة...';

  @override
  String get addBranchLoadingOrgs => 'جاري تحميل المنظمات...';

  @override
  String get addBranchNoMatchingOrgs => 'لا توجد منظمات مطابقة للبحث';

  @override
  String get addBranchSelectOrgFirst => 'يرجى اختيار المنظمة أولاً';

  @override
  String get addBranchSelectOrgRequired => 'يرجى اختيار المنظمة';

  @override
  String addBranchLocationNotFound(String query) {
    return 'تعذر العثور على موقع: $query';
  }

  @override
  String addBranchGeofenceRadius(int radius) {
    return 'نطاق السياج الجغرافي: $radius متر';
  }

  @override
  String get addBranchSelectLocationOnMap => 'اختر الموقع على الخريطة';

  @override
  String get addBranchFullscreen => 'شاشة كاملة';

  @override
  String get addBranchZoomIn => 'تكبير';

  @override
  String get addBranchZoomOut => 'تصغير';

  @override
  String get addBranchCenterPin => 'توسيط الدبوس';

  @override
  String get branches => 'الفروع';

  @override
  String get roleBranchMarketing => 'تسويق الفروع';

  @override
  String get roleBranchesMarketingManager => 'مدير تسويق الفروع';

  @override
  String get roleBranchesMarketingMgrShort => 'مدير تسويق فروع';

  @override
  String get roleMarketingPromotion => 'تسويق العروض';

  @override
  String get branchMarketingFollowUp => 'متابعة تسويق الفروع';

  @override
  String get branchMarketingCoordination => 'تنسيق تسويق الفروع';

  @override
  String get admin => 'المدير';

  @override
  String get myLocation => 'موقعي الحالي';

  @override
  String get locationServicesDisabled => 'خدمات الموقع معطلة.';

  @override
  String get locationPermissionDenied => 'لم يُسمح بالوصول إلى الموقع';

  @override
  String get errorFetchingLocation => 'حدث خطأ أثناء جلب الموقع.';

  @override
  String get branchDetails => 'تفاصيل الفرع';

  @override
  String get downloadQR => 'تحميل كصورة';

  @override
  String branchQrSigned(int version) {
    return 'كود موقّع، الإصدار $version';
  }

  @override
  String get branchQrLegacy => 'كود قديم من غير توقيع. اعمل كود جديد واطبعه.';

  @override
  String get branchQrRegenerate => 'اعمل كود جديد';

  @override
  String get branchQrRegenerateTitle => 'تعمل كود حضور جديد؟';

  @override
  String get branchQrRegenerateBody =>
      'الكود المطبوع دلوقتي في الفرع هيبطل، والمناديب مش هيقدروا يسجلوا بيه. لازم تطبع الكود الجديد وتعلّقه في الفرع.';

  @override
  String get branchQrRegenerateConfirm => 'اعمل كود جديد';

  @override
  String get branchQrRegenerated => 'اتعمل كود جديد. اطبعه وعلّقه في الفرع.';

  @override
  String get branchQrLoadFailed => 'مقدرناش نجيب الكود الموقّع. جرّب تاني.';

  @override
  String get qrSavedToGallery => 'تم حفظ رمز QR في المعرض بنجاح!';

  @override
  String get editName => 'تعديل الاسم';

  @override
  String get editBranch => 'تعديل الفرع';

  @override
  String get branchUpdatedSuccessfully => 'تم تعديل الفرع بنجاح.';

  @override
  String get deleteBranch => 'مسح الفرع';

  @override
  String get deleteBranchConfirmation =>
      'هل أنت متأكد من مسح هذا الفرع بالكامل؟';

  @override
  String get branchDeletedSuccessfully => 'تم مسح الفرع بنجاح.';

  @override
  String get saveChanges => 'حفظ التعديلات';

  @override
  String get networkStatusOffline => 'غير متصل بالشبكة';

  @override
  String get networkStatusOnline => 'متصل بالشبكة';

  @override
  String get noAccountContact => 'ليس لديك حساب؟ تواصل على الرقم التالي';

  @override
  String get noAccountTitle => 'ليس لديك حساب؟';

  @override
  String get noAccountSubtitle => 'تواصل على الرقم التالي';

  @override
  String get contactNumber => '01211857725';

  @override
  String get darkMode => 'الوضع الداكن';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get employeeConsentTitle => 'خصوصيتك في العمل';

  @override
  String get employeeConsentBody =>
      'يسجّل تطبيق تسهيل للموظفين موقعك (GPS) عند تسجيل الحضور أو الانصراف. وإذا فعّلته شركتك فإنه يُظهر موقعك لمشرفك فقط أثناء ورديتك، ويظهر إشعار أثناء عمله. كما نفحص الموقع المزيف ونربط حسابك بهاتفك. وتُحفظ الصور الميدانية التي تلتقطها مع اسم الفرع وموقعك (GPS) والتاريخ والوقت. وتُخزَّن بياناتك على خوادم Google Cloud وقد يكون ذلك خارج بلدك. يمكنك قراءة سياسة الخصوصية كاملة، أو طلب الاطلاع على بياناتك أو حذفها، أو سحب الموافقة من الإعدادات.';

  @override
  String get employeeConsentBox1 =>
      'قرأتُ سياسة الخصوصية وأفهم كيف يُستخدم موقعي وصوري.';

  @override
  String get employeeConsentBox2 =>
      'أوافق على استخدام الموقع أثناء جلسات عملي فقط.';

  @override
  String get employeeConsentBox3 =>
      'أوافق صراحةً على تخزين بياناتي ومعالجتها خارج بلد عملي.';

  @override
  String get employeeConsentRequired => 'إلزامي';

  @override
  String get employeeConsentRequiredGps => 'إلزامي لاستخدام الحضور بالـ GPS';

  @override
  String get employeeConsentRequiredApp => 'إلزامي لاستخدام التطبيق';

  @override
  String get employeeConsentAccept => 'موافقة ومتابعة';

  @override
  String get employeeConsentNotNow => 'ليس الآن';

  @override
  String get employeeConsentReadPolicy => 'قراءة سياسة الخصوصية';

  @override
  String get employeeConsentLimitedTitle => 'لم تتم الموافقة بعد';

  @override
  String get employeeConsentLimitedBody =>
      'لا يمكن استخدام التطبيق قبل الموافقة على تخزين بياناتك ومعالجتها. يمكنك مراجعة الموافقة في أي وقت، أو قراءة سياسة الخصوصية، أو تسجيل الخروج.';

  @override
  String get employeeConsentReview => 'مراجعة الموافقة';

  @override
  String get employeeConsentGpsPaused =>
      'الحضور بالـ GPS متوقف لحين الموافقة على استخدام الموقع. يمكنك الموافقة من الإعدادات، أو طلب تسجيل حضورك يدويًا من الموارد البشرية.';

  @override
  String get employeeConsentSettingsTitle => 'الخصوصية والموافقة';

  @override
  String employeeConsentStatusGiven(String version) {
    return 'وافقت على استخدام الموقع أثناء العمل (الإصدار $version).';
  }

  @override
  String get employeeConsentStatusNoGps =>
      'وافقت على استخدام التطبيق بدون استخدام الموقع.';

  @override
  String get employeeConsentStatusNone => 'لم توافق بعد.';

  @override
  String get employeeConsentWithdraw => 'سحب الموافقة';

  @override
  String get employeeConsentWithdrawConfirm =>
      'سيتوقف التتبع فورًا، ولن تستطيع استخدام التطبيق حتى توافق مرة أخرى.';

  @override
  String get employeeConsentRequestData => 'طلب بياناتي';

  @override
  String get employeeConsentRequestDataMessage =>
      'أطلب الاطلاع على بياناتي الشخصية المحفوظة في تطبيق تسهيل للموظفين (أو حذفها).';

  @override
  String get liveTrackingOnBanner =>
      'التتبع المباشر يعمل. يُشارَك موقعك مع مشرفك خلال جلسة العمل هذه.';

  @override
  String get liveTrackingOffBanner => 'التتبع المباشر متوقف.';

  @override
  String get liveTrackingSupervisorOn =>
      'قام مشرفك بتشغيل التتبع المباشر. ويتوقف عند تسجيل انصرافك.';

  @override
  String get helpCenter => 'مركز المساعدة';

  @override
  String version(String version) {
    return 'مندوب تسهيل - الإصدار $version';
  }

  @override
  String webVersion(String version) {
    return 'الإصدار $version';
  }

  @override
  String get account => 'الحساب';

  @override
  String get privacyPolicyDesc =>
      'تطبيق تسهيل للموظفين هو تطبيق لإدارة القوى العاملة والفرق الميدانية تشغّله شركة Switch Point (⁦https://www.sw-point.com⁩). جهة عملك هي المتحكّمة في بيانات عملك، بينما تشغّل Switch Point التطبيق وتستضيف البيانات بأمان. لطلبات الخصوصية أو البيانات تواصل عبر ⁦support@sw-point.com⁩.';

  @override
  String get locationData => 'بيانات الموقع';

  @override
  String get locationDataDesc =>
      'يقرأ التطبيق موقعك عبر GPS عند تسجيل الحضور والانصراف للتحقق من وجودك في الفرع. وإذا فعّلته شركتك، يعمل التتبع المباشر فقط أثناء الشيفت النشط حتى الانصراف أو تسجيل الخروج أو إيقافه من المشرف. لا يتم جمع الموقع أبداً عند الانصراف أو تسجيل الخروج.';

  @override
  String get cameraAccess => 'الوصول للكاميرا';

  @override
  String get cameraAccessDesc =>
      'يُستخدم الوصول إلى الكاميرا والصور فقط عندما تلتقط أو ترفع صور العمل الميداني (مثل صور الأرفف والعروض والميرتشنديزنج) أو صورة ملفك الشخصي.';

  @override
  String get dataSecurity => 'أمن البيانات';

  @override
  String get dataSecurityDesc =>
      'تُشفَّر البيانات أثناء النقل والتخزين وتُستضاف على Firebase وعلى Google Cloud (قاعدة بيانات Cloud Firestore في المنطقة المتعددة بالولايات المتحدة nam5). وعند اكتشاف موقع GPS وهمي أو مزيف، يتحقق التطبيق من عنوان IP العام للجهاز عبر ⁦ipapi.co⁩ (ويُستخدم ⁦ipify.org⁩ كبديل احتياطي) لمكافحة التلاعب. لا نبيع بياناتك الشخصية، ويمكنك إرسال طلبات الاطلاع أو التصحيح أو الحذف إلى ⁦support@sw-point.com⁩.';

  @override
  String get fullPrivacyPolicy => 'سياسة الخصوصية الكاملة';

  @override
  String get swPointPrivacyUrl => 'https://www.sw-point.com/privacy';

  @override
  String get contactUs => 'تواصل معنا';

  @override
  String get website => 'الموقع الإلكتروني';

  @override
  String get emailAddress => 'البريد الإلكتروني';

  @override
  String get egyptOffice => 'مكتب مصر';

  @override
  String get uaeOffice => 'مكتب الإمارات';

  @override
  String get swPointWebsite => 'https://www.sw-point.com';

  @override
  String get swPointEmail => 'support@sw-point.com';

  @override
  String get swPointEgyptPhone => 'Alexandria, Egypt +20 121 185 7725';

  @override
  String get swPointUaePhone =>
      'United Arab Emirates WhatsApp: +971 55 871 5615';

  @override
  String get createAdmin => 'إنشاء أدمن';

  @override
  String get adminName => 'اسم الأدمن';

  @override
  String get adminPhone => 'رقم الهاتف';

  @override
  String get adminEmail => 'البريد الإلكتروني';

  @override
  String get pleaseEnterAdminName => 'يرجى إدخال اسم الأدمن';

  @override
  String get pleaseEnterAdminPhone => 'يرجى إدخال رقم الهاتف';

  @override
  String get pleaseEnterAdminEmail => 'يرجى إدخال البريد الإلكتروني';

  @override
  String get invalidPhoneNumber => 'رقم هاتف غير صالح';

  @override
  String get invalidEmail => 'بريد إلكتروني غير صالح';

  @override
  String get adminCreatedSuccessfully =>
      'تم إنشاء حساب الأدمن بنجاح! تم إرسال بريد التفعيل.';

  @override
  String get manageAdmins => 'إدارة الأدمن';

  @override
  String get noAdminsFound => 'لا يوجد أدمن';

  @override
  String get suspended => 'موقوف';

  @override
  String get editAdmin => 'تعديل';

  @override
  String get deleteAdmin => 'حذف';

  @override
  String get suspendAdmin => 'إيقاف';

  @override
  String get activateAdmin => 'تفعيل';

  @override
  String get deleteAdminConfirmation =>
      'هل أنت متأكد من حذف هذا الأدمن؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get cancel => 'إلغاء';

  @override
  String get companyDelegates => 'المناديب';

  @override
  String get viewAttendance => 'عرض الحضور';

  @override
  String get noDelegatesFound => 'لا يوجد مناديب';

  @override
  String get viewProfileData => 'عرض البيانات';

  @override
  String get addDelegate => 'إضافة مندوب';

  @override
  String get addDelegateViaWeb => 'إضافة عبر الموقع';

  @override
  String get tasks => 'المهام';

  @override
  String get todayOverview => 'نظرة عامة اليوم';

  @override
  String get totalDelegates => 'إجمالي المناديب';

  @override
  String get checkedInToday => 'الحاضرون اليوم';

  @override
  String get absentToday => 'الغائبون';

  @override
  String get onLeaveToday => 'في إجازة';

  @override
  String get addTask => 'إضافة مهمة';

  @override
  String get taskTitle => 'عنوان المهمة';

  @override
  String get taskDescription => 'وصف المهمة';

  @override
  String get taskPriority => 'الأولوية';

  @override
  String get high => 'عالية';

  @override
  String get medium => 'متوسطة';

  @override
  String get low => 'منخفضة';

  @override
  String get taskDueDate => 'تاريخ التنفيذ';

  @override
  String get assignTo => 'تعيين إلى';

  @override
  String get allDelegates => 'جميع المناديب';

  @override
  String get createTask => 'إنشاء مهمة';

  @override
  String get taskCreatedSuccessfully => 'تم إنشاء المهمة بنجاح';

  @override
  String get taskUpdatedSuccessfully => 'تم تحديث المهمة بنجاح';

  @override
  String get noTasksFound => 'لا توجد مهام حالياً';

  @override
  String get taskStatus => 'حالة المهمة';

  @override
  String get taskPending => 'معلقة';

  @override
  String get taskInProgress => 'قيد التنفيذ';

  @override
  String get taskCompleted => 'منجزة';

  @override
  String get all => 'الكل';

  @override
  String get today => 'اليوم';

  @override
  String get yesterday => 'أمس';

  @override
  String get taskCancelled => 'ملغاة';

  @override
  String get taskDetails => 'تفاصيل المهمة';

  @override
  String get taskSchedule => 'الجدول الزمني';

  @override
  String get selectDelegate => 'اختر المندوب';

  @override
  String get errorFieldRequired => 'هذا الحقل مطلوب';

  @override
  String get addTaskToGetStarted => 'أضف مهمة للبدء';

  @override
  String get myTasks => 'مهامي';

  @override
  String get noTasksYet => 'لا توجد مهامي بعد';

  @override
  String get complete => 'إكمال';

  @override
  String get delete => 'حذف';

  @override
  String get deleteTask => 'حذف المهمة';

  @override
  String get deleteTaskConfirmation =>
      'هل أنت متأكد من رغبتك في حذف هذه المهمة؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get notesHint => 'اكتب ملاحظاتك هنا';

  @override
  String get notes => 'الملاحظات';

  @override
  String get tasksSummary => 'ملخص المهام';

  @override
  String get total => 'الإجمالي';

  @override
  String get searchDelegates => 'البحث عن مندوب...';

  @override
  String get filterByStatus => 'تصفية حسب الحالة';

  @override
  String get noDelegateSearchResults => 'لا توجد نتائج مطابقة لبحثك';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get noNotifications => 'لا توجد إشعارات';

  @override
  String get markAllRead => 'تعليم الكل كمقروء';

  @override
  String get newNotification => 'إشعار جديد';

  @override
  String get searchCompanies => 'البحث عن الشركات';

  @override
  String get searchCompaniesHint => 'ابحث عن الشركات باستخدام كود الشركة';

  @override
  String get enterCompanyCode => 'أدخل كود الشركة';

  @override
  String get clear => 'مسح';

  @override
  String get noCompaniesFound => 'لا توجد شركات';

  @override
  String get searchQuery => 'البحث';

  @override
  String get errorOccurred => 'حدث خطأ';

  @override
  String get tryAgain => 'حاول مرة أخرى';

  @override
  String get manageMarketing => 'إدارة موظفي التسويق';

  @override
  String get noMarketingEmployeesFound => 'لا يوجد موظفي تسويق';

  @override
  String get searchByPhone => 'البحث برقم الموبايل...';

  @override
  String get filterByOrganization => 'تصفية حسب المنظمة';

  @override
  String get allOrganizations => 'جميع المنظمات';

  @override
  String get marketingEmployee => 'موظف تسويق';

  @override
  String get editMarketingEmployee => 'تعديل بيانات الموظف';

  @override
  String get deleteMarketingEmployee => 'حذف الموظف';

  @override
  String get deleteMarketingEmployeeConfirmation =>
      'هل أنت متأكد من حذف هذا الموظف؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get suspendMarketingEmployee => 'إيقاف الموظف';

  @override
  String get activateMarketingEmployee => 'تفعيل الموظف';

  @override
  String get employeeSuspended => 'تم إيقاف الموظف';

  @override
  String get employeeActivated => 'تم تفعيل الموظف';

  @override
  String get employeeDeleted => 'تم حذف الموظف بنجاح';

  @override
  String get employeeUpdated => 'تم تحديث بيانات الموظف بنجاح';

  @override
  String get employeeName => 'اسم الموظف';

  @override
  String get employeePhone => 'رقم الهاتف';

  @override
  String get employeeEmail => 'البريد الإلكتروني';

  @override
  String get organization => 'المنظمة';

  @override
  String get forgotCheckoutTitle => 'تنبيه حضور معلق';

  @override
  String forgotCheckoutMessage(String oldBranch, String newBranch) {
    return 'لديك حضور معلق في $oldBranch. هل تريد تسجيل الانصراف منه وتسجيل الحضور في $newBranch؟';
  }

  @override
  String previousDayCheckoutMessage(String oldBranch, String newBranch) {
    return 'لديك حضور معلق من يوم سابق في $oldBranch. سيتم إغلاقه وتسجيل حضورك لليوم في $newBranch.';
  }

  @override
  String get confirmAction => 'تأكيد';

  @override
  String get photoPermissions => 'أذونات التصوير';

  @override
  String get photoPermissionsDesc =>
      'إدارة أذونات التصوير ومتابعة تقارير الصور';

  @override
  String get supervisor => 'مشرف';

  @override
  String supervisorUser(String name) {
    return 'مشرف: $name';
  }

  @override
  String adminUser(String name) {
    return 'المدير: $name';
  }

  @override
  String get paymentReceiptsReport => 'تقرير إيصالات الدفع الإلكتروني';

  @override
  String get uploadsCount => 'عدد الإيصالات';

  @override
  String get totalUploadedReceipts => 'إجمالي الإيصالات';

  @override
  String get companiesWithUploads => 'الشركات المفعلة';

  @override
  String get receiptsReport => 'تقرير إيصالات الدفع الإلكتروني';

  @override
  String get accountant => 'إدارة الحسابات';

  @override
  String get accountantDashboard => 'لوحة تحكم الحسابات والماليات';

  @override
  String get financialReports => 'التقارير المالية';

  @override
  String get paymentReceipts => 'إيصالات السداد';

  @override
  String get subscriptionRequests => 'طلبات الاشتراك';

  @override
  String get walletsManagement => 'إدارة المحافظ';

  @override
  String get violationsPolicy => 'لائحة المخالفات';

  @override
  String get mySalary => 'مرتبي';

  @override
  String get myViolations => 'مخالفاتي';

  @override
  String get switchOrganization => 'تبديل المنظمة';

  @override
  String get manageOrganizationsChains => 'إدارة المنظمات والسلاسل';

  @override
  String get delegateSubscriptionsMenu => 'اشتراكات واعتماد المندوبين';

  @override
  String get mainMenu => 'القائمة الرئيسية';

  @override
  String get navRequests => 'طلباتي';

  @override
  String get navPhotoReports => 'تقارير الصور';

  @override
  String get roleDelegate => 'مندوب';

  @override
  String get roleSupervisor => 'مشرف';

  @override
  String get liveTrackingTitle => 'التتبع المباشر';

  @override
  String departmentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count قسم',
      many: '$count قسمًا',
      few: '$count أقسام',
      two: 'قسمين',
      one: 'قسم واحد',
      zero: 'لا توجد أقسام',
    );
    return '$_temp0';
  }

  @override
  String get dutiesGuideOrgAdmin => 'دليل المهام والمسؤوليات للمدير العام:';

  @override
  String get dutiesGuideCompanySupervisor =>
      'دليل المهام والمسؤوليات لمشرف الشركة:';

  @override
  String get routeNotFoundTitle => 'الصفحة مش موجودة';

  @override
  String get routeNotFoundBody =>
      'اللينك ده قديم أو غلط. ارجع للرئيسية وكمّل من هناك.';

  @override
  String get backToHome => 'الرجوع للرئيسية';

  @override
  String get taskNotFound => 'المهمة دي مش موجودة أو مابقتش متاحة ليك.';

  @override
  String taskInOtherChain(String chain) {
    return 'المهمة دي في سلسلة $chain.';
  }

  @override
  String get taskSwitchChainAndOpen => 'بدّل للسلسلة دي وافتح المهمة';

  @override
  String get taskChainUnavailable => 'المهمة دي في سلسلة مش متاحة على حسابك.';

  @override
  String get prescribedActionLabel => 'الإجراء في اللائحة';

  @override
  String get incidentDetailsHint =>
      'اكتب اللي حصل. النص ده بيوصل للمندوب كسبب الجزاء.';

  @override
  String get roleCompanyAdmin => 'مسؤول شركة';

  @override
  String get roleSuperAdmin => 'سوبر أدمن';

  @override
  String get roleOrgAdmin => 'أدمن منظمة';

  @override
  String get roleTechSupport => 'دعم فني';

  @override
  String get roleMarketing => 'تسويق';

  @override
  String get roleHr => 'موارد بشرية (HR)';

  @override
  String get defaultUserName => 'مستخدم';

  @override
  String get offlineBannerTitle => 'أنت غير متصل';

  @override
  String offlineLastSync(Object time) {
    return 'آخر تحديث $time';
  }

  @override
  String get offlineNoSyncYet => 'سيتم التحديث عند عودة الاتصال';

  @override
  String get offlineNotifications =>
      'لا يمكن تحميل الإشعارات بدون إنترنت. اتصل بالإنترنت وحاول مرة أخرى.';

  @override
  String get refreshFailed => 'تعذّر التحديث. تحقق من الاتصال وحاول مرة أخرى.';

  @override
  String get startPhotosCta => 'ابدأ التصوير';

  @override
  String get switchOn => 'مفعّل';

  @override
  String get switchOff => 'متوقف';

  @override
  String releaseVersionDate(Object version, Object date) {
    return 'الإصدار $version – $date';
  }

  @override
  String get feedbackTypeFeature => 'فكرة تطويرية';

  @override
  String get feedbackTypeBug => 'الإبلاغ عن مشكلة';

  @override
  String get feedbackTypeQuestion => 'استفسار عام';

  @override
  String get feedbackTypeImprovement => 'تحسين';

  @override
  String get feedbackTypeOther => 'أخرى';

  @override
  String get reqTitle => 'طلباتي';

  @override
  String get refreshAction => 'تحديث';

  @override
  String get newRequest => 'طلب جديد';

  @override
  String get reqEmptyAll => 'لا توجد طلبات بعد';

  @override
  String get reqEmptyFilter => 'لا توجد طلبات بهذه الحالة';

  @override
  String get reqEmptyHint => 'اضغط «طلب جديد» لإرسال طلبك إلى المشرف';

  @override
  String get annualLeaveBalance => 'رصيد الإجازات السنوي';

  @override
  String get weeklyOffPlan => 'نظام الراحة الأسبوعية';

  @override
  String get daysOffPerMonth => '4 أيام راحة شهريًا';

  @override
  String get weeklyDayOff => 'راحة أسبوعية';

  @override
  String get oneDayEvery7 => 'يوم كل 7 أيام';

  @override
  String get hourlyPermission => 'استئذان بالساعة';

  @override
  String get availableLabel => 'متاح';

  @override
  String get annualBalance21 => 'السنوي: 21 يومًا';

  @override
  String get onceActivated => 'بعد التفعيل';

  @override
  String get filterAll => 'الكل';

  @override
  String get statusPendingReview => 'قيد المراجعة';

  @override
  String get statusApprovedPl => 'مقبولة';

  @override
  String get statusRejectedPl => 'مرفوضة';

  @override
  String get leaveSick => 'إجازة مرضية';

  @override
  String get leaveEmergency => 'إجازة عارضة';

  @override
  String get excuseLate => 'عذر تأخير';

  @override
  String get excuseEarlyLeave => 'إذن انصراف مبكر';

  @override
  String get excuseAbsence => 'غياب بعذر';

  @override
  String get leaveUnpaid => 'إجازة بدون أجر';

  @override
  String get leaveAnnual => 'إجازة اعتيادية';

  @override
  String get statusApproved => 'مقبول';

  @override
  String get statusRejected => 'مرفوض';

  @override
  String get statusPending => 'قيد المراجعة';

  @override
  String get previewAttachment => 'معاينة المرفق';

  @override
  String get cancelRequest => 'إلغاء الطلب';

  @override
  String get cancelRequestConfirm => 'هل تريد إلغاء هذا الطلب؟';

  @override
  String get keepRequest => 'تراجع';

  @override
  String get yesCancel => 'نعم، إلغاء';

  @override
  String get requestCancelled => 'تم إلغاء الطلب';

  @override
  String get requestType => 'نوع الطلب';

  @override
  String get weeklyPlanAvailableInfo =>
      'المتاح لك حاليًا: استئذان بالساعة، أو غياب بعذر، أو إجازة بدون أجر.';

  @override
  String remainingDays(int count) {
    return 'المتبقي: $count يوم';
  }

  @override
  String usedDays(int count) {
    return 'المستهلك: $count يوم';
  }

  @override
  String totalQuotaDays(int count) {
    return 'إجمالي الرصيد: $count يوم';
  }

  @override
  String forYear(int year) {
    return 'لعام $year';
  }

  @override
  String reasonLabel(Object reason) {
    return 'السبب: $reason';
  }

  @override
  String rejectReasonLabel(Object reason) {
    return 'سبب الرفض: $reason';
  }

  @override
  String approvedBy(Object name) {
    return 'اعتمده: $name';
  }

  @override
  String get homeSupervisorsTitle => 'المشرفون';

  @override
  String homeGreeting(Object firstName) {
    return 'أهلًا، $firstName';
  }

  @override
  String get roleFieldSupervisor => 'مشرف ميداني';

  @override
  String get homeCoreDuties => 'مهامك الأساسية';

  @override
  String get homeDutyAttendance => 'سجّل حضورك وانصرافك من موقع الفرع';

  @override
  String get homeDutyTasks => 'نفّذ مهامك اليومية وتابِعها';

  @override
  String get homeDutyPhotos =>
      'صوّر العروض والعلامات التجارية في الهايبر ماركت والفروع';

  @override
  String get whatsapp => 'واتساب';

  @override
  String get companySupervisor => 'مشرف الشركة';

  @override
  String supervisorOfCompany(Object companyName) {
    return 'مشرف – $companyName';
  }

  @override
  String get assignedCompanySupervisor => 'مشرف الشركة المنتدبة';

  @override
  String get callAction => 'اتصال';

  @override
  String get supervisorNoPhone => 'لا يوجد رقم';

  @override
  String get offerPhotosTitle => 'تصوير العروض';

  @override
  String get offerPhotosSubtitle => 'صوّر العروض من داخل الهايبر ماركت';

  @override
  String homeAttendanceSummary(Object monthName) {
    return 'الحضور والغياب – $monthName';
  }

  @override
  String get detailsAction => 'التفاصيل';

  @override
  String get statAttended => 'حضور';

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 يوم',
    );
    return '$_temp0';
  }

  @override
  String get statAbsent => 'غياب';

  @override
  String get statDaysOff => 'إجازة';

  @override
  String leavesOfFour(int count) {
    return '$count من 4 أيام';
  }

  @override
  String get workPolicyNote =>
      '26 يوم عمل شهريًا • 4 أيام راحة لا تُحسب غيابًا';

  @override
  String get chainGomlaMarket => 'جملة ماركت';

  @override
  String get chainFathallaMarket => 'فتح الله ماركت';

  @override
  String get chainZahranMarket => 'زهران ماركت';

  @override
  String get recentBranchActivity => 'آخر النشاط';

  @override
  String get viewLog => 'عرض السجل';

  @override
  String get unknownBranch => 'فرع غير محدد';

  @override
  String durationHm(Object hours, Object minutes) {
    return '$hours س $minutes د';
  }

  @override
  String branchLabel(Object cleanBranchName) {
    return 'الفرع: $cleanBranchName';
  }

  @override
  String get homeRequestsSubtitle => 'قدّم طلبات الإجازة والأعذار وتابع رصيدك';

  @override
  String companySupervisorWithName(Object companyName) {
    return 'مشرف الشركة ($companyName)';
  }

  @override
  String errorWithMessage(Object error) {
    return 'خطأ: $error';
  }

  @override
  String get noSupervisorForCompany => 'لا يوجد مشرف مسجّل لهذه الشركة حاليًا';

  @override
  String pendingCountBadge(Object count) {
    return '$count قيد المراجعة';
  }

  @override
  String get orgMarketing => 'إدارة التسويق';

  @override
  String get orgAdminPanel => 'الإدارة';

  @override
  String get orgAccounting => 'الحسابات والمالية';

  @override
  String switchedToOrg(Object orgLabel) {
    return 'تم التبديل إلى: $orgLabel';
  }

  @override
  String get unknownOrganization => 'مؤسسة غير محددة';

  @override
  String get alreadyInOrg => 'أنت تعمل ضمن هذه المنظمة بالفعل.';

  @override
  String get logoutConfirm =>
      'تسجيل الخروج؟\nستُحفظ بياناتك المحلية قبل الخروج.';

  @override
  String get logoutDialogTitle => 'تسجيل الخروج؟';

  @override
  String get logoutDialogBody => 'بياناتك المحلية هتتحفظ قبل الخروج';

  @override
  String logoutPendingPhotosWarning(int count) {
    return 'استنى! $count صور لسه على الموبايل، لو خرجت دلوقتي مش هيترفعوا لحد ما تدخل تاني بنفس الحساب.';
  }

  @override
  String get logoutWaitForPhotos => 'استنى';

  @override
  String get logoutAnyway => 'اخرج برضه';

  @override
  String photoSyncFailedRetry(int count) {
    return '$count صور فشل رفعها، اضغط لإعادة المحاولة';
  }

  @override
  String logoutFailed(String code) {
    return 'تعذّر تسجيل الخروج. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get backAction => 'رجوع';

  @override
  String get sendFeedback => 'إرسال ملاحظات';

  @override
  String get rateTheApp => 'قيّم التطبيق';

  @override
  String get manageFeedback => 'إدارة الملاحظات';

  @override
  String get myFeedback => 'ملاحظاتي';

  @override
  String get photoPermissions2 => 'أذونات التصوير';

  @override
  String get appColor => 'لون التطبيق';

  @override
  String get attCheckingZone => 'جارٍ فحص النطاق...';

  @override
  String get attVerifyingCoords => 'جارٍ التحقق من موقعك…';

  @override
  String get attInsideZone => 'أنت داخل نطاق العمل';

  @override
  String attWithinBranchRange(Object branch) {
    return 'داخل نطاق فرع $branch';
  }

  @override
  String get attOutsideZone => 'أنت خارج نطاق العمل';

  @override
  String attMoveCloserTo(Object branch) {
    return 'اقترب من فرع $branch لتسجيل الحضور';
  }

  @override
  String get attOutsideApprovedBranches => 'أنت خارج نطاق الفروع المعتمدة';

  @override
  String distanceKmM(Object km, Object meters) {
    return '$km كم ($meters م)';
  }

  @override
  String get previousMonth => 'الشهر السابق';

  @override
  String get currentMonth => 'الشهر الحالي';

  @override
  String get nextMonth => 'الشهر التالي';

  @override
  String get attWorkPolicyNote => '26 يوم عمل • 4 أيام راحة لا تُحسب غيابًا';

  @override
  String distanceLabel(Object formattedDistance) {
    return 'المسافة: $formattedDistance';
  }

  @override
  String radiusLabel(Object allowedRadius) {
    return 'النطاق المسموح: $allowedRadius م';
  }

  @override
  String get recheckLocation => 'تحقق مجددًا';

  @override
  String get activeChain => 'السلسلة الحالية';

  @override
  String get attChainLabel => 'السلسلة';

  @override
  String get attBranchLabel => 'الفرع';

  @override
  String get attAllBranches => 'كل الفروع';

  @override
  String get attMonthProgressTitle => 'أيام الحضور من أيام الشغل';

  @override
  String attMonthProgress(int count, int total) {
    return 'حضرت $count من $total يوم شغل';
  }

  @override
  String get attDurationLabel => 'المدة';

  @override
  String get attCheckInLabel => 'الدخول';

  @override
  String get attCheckOutLabel => 'الخروج';

  @override
  String get notifKindAttention => 'محتاج انتباهك';

  @override
  String get notifKindDone => 'تم';

  @override
  String get notifKindChange => 'تغيير';

  @override
  String get notifKindWork => 'مطلوب منك';

  @override
  String get notifKindAttendance => 'حضور';

  @override
  String get notifKindInfo => 'معلومة';

  @override
  String get reqRejectReasonTitle => 'سبب الرفض';

  @override
  String get reqDecidedBy => 'الرد من';

  @override
  String reqHoursWord(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ساعة',
      few: 'ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return '$_temp0';
  }

  @override
  String reqDaysWord(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يوم',
      few: 'أيام',
      two: 'يومين',
      one: 'يوم',
    );
    return '$_temp0';
  }

  @override
  String get reqDurationLabel => 'المدة';

  @override
  String get reqFilterPending => 'معلّق';

  @override
  String get photosCaptureAction => 'صوّر عرض';

  @override
  String get photoLoadFailed => 'تعذّر تحميل الصورة';

  @override
  String get photoPendingBanner =>
      'الصورة لسه على الموبايل، وهتترفع أول ما النت يرجع.';

  @override
  String get photoBannerOk => 'تمام';

  @override
  String get photoShare => 'مشاركة';

  @override
  String get photoShareFailed => 'تعذّرت مشاركة الصورة';

  @override
  String get photoOpenMap => 'افتح على الخريطة';

  @override
  String get photoMapFailed => 'تعذّر فتح الخريطة';

  @override
  String get photoPrevious => 'الصورة السابقة';

  @override
  String get photoNext => 'الصورة التالية';

  @override
  String photoCounter(int index, int total) {
    return '$index من $total';
  }

  @override
  String photoSemantic(String branch, String time) {
    return 'صورة في $branch، $time';
  }

  @override
  String get profileWorkInfo => 'بيانات العمل';

  @override
  String get profileDelegateCode => 'كود المندوب';

  @override
  String get profileChains => 'السلاسل';

  @override
  String get profileCopy => 'نسخ';

  @override
  String get profileCopied => 'اتنسخ الكود';

  @override
  String get profileShowId => 'إظهار الرقم';

  @override
  String get profileHideId => 'إخفاء الرقم';

  @override
  String get taskStart => 'ابدأ المهمة';

  @override
  String get taskFinish => 'خلّصت المهمة';

  @override
  String get taskOverdueLabel => 'متأخرة';

  @override
  String taskOverdueBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'المهمة دي متأخرة $count يوم',
      few: 'المهمة دي متأخرة $count أيام',
      two: 'المهمة دي متأخرة يومين',
      one: 'المهمة دي متأخرة يوم',
    );
    return '$_temp0';
  }

  @override
  String taskDueInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بعد $count يوم',
      few: 'بعد $count أيام',
      two: 'بعد يومين',
      one: 'بكرة',
    );
    return '$_temp0';
  }

  @override
  String get taskProofSection => 'إثبات التنفيذ';

  @override
  String get taskFrom => 'من';

  @override
  String get taskAssignedToLabel => 'لمين';

  @override
  String get taskAssignedAll => 'كل المناديب';

  @override
  String get taskSentAt => 'اتبعتت';

  @override
  String get taskDoneAt => 'اتنفذت';

  @override
  String get taskSharedForYouOnly =>
      'دي مهمة للكل: لما تعلّمها تم بتتعلم ليك إنت بس';

  @override
  String get taskProofRequiredMessage =>
      'محتاج صورة: المهمة دي لازم صورة تثبت إنك عملتها';

  @override
  String get taskProofRequiredOption => 'لازم صورة إثبات قبل «تم»';

  @override
  String taskCompletedByCount(int count) {
    return 'خلّصوها: $count';
  }

  @override
  String get tasksFilterOpen => 'المفتوحة';

  @override
  String get tasksFilterDone => 'المنجزة';

  @override
  String get tasksGroupOverdue => 'متأخرة';

  @override
  String get tasksGroupOpen => 'الجاية';

  @override
  String get tasksGroupDone => 'خلصت';

  @override
  String taskLateBy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'متأخرة $count يوم',
      few: 'متأخرة $count أيام',
      two: 'متأخرة يومين',
      one: 'متأخرة يوم',
    );
    return '$_temp0';
  }

  @override
  String get captureStepPlace => 'المكان';

  @override
  String get captureStepPhotos => 'الصور';

  @override
  String capturePermissionUntil(String date) {
    return 'الإذن ساري لحد $date';
  }

  @override
  String get photoStampLocating => 'جارٍ تحديد موقعك…';

  @override
  String get photoStampReady => 'سيُكتب هذا الموقع على الصورة';

  @override
  String get photoStampNoLocation => 'الموقع غير متاح';

  @override
  String get photoStampNoLocationHint =>
      'ستُحفظ الصورة بدون موقع. تأكد من تشغيل GPS وإذن الموقع.';

  @override
  String get photoStampMocked =>
      'الموقع غير موثوق (موقع وهمي)، وسيُكتب ذلك على الصورة';

  @override
  String get photoStampRetry => 'إعادة تحديد الموقع';

  @override
  String get captureTapToReview =>
      'دوس على أي صورة علشان تشوفها كبيرة، أو تعيدها، أو تمسحها.';

  @override
  String get settingsAppearance => 'المظهر';

  @override
  String get settingsAuto => 'تلقائي';

  @override
  String get settingsContrast => 'التباين';

  @override
  String get settingsContrastHint => 'للنص والحدود. «عالي» أوضح في الشمس.';

  @override
  String get settingsContrastStandard => 'عادي';

  @override
  String get settingsContrastMedium => 'متوسط';

  @override
  String get settingsContrastHigh => 'عالي';

  @override
  String get settingsColorHint => 'كل ألوان التطبيق بتتولّد من اللون ده.';

  @override
  String get settingsAbout => 'عن التطبيق';

  @override
  String get feedbackOpen => 'مفتوحة';

  @override
  String get feedbackAnswered => 'اتردّ عليها';

  @override
  String get feedbackSentAt => 'اتبعتت';

  @override
  String get feedbackHasAnswer => 'فيه رد';

  @override
  String get feedbackNoAnswer => 'لسه';

  @override
  String get feedbackYourMessage => 'رسالتك';

  @override
  String get feedbackScreenshot => 'الصورة المرفقة';

  @override
  String get feedbackNoAnswerYet =>
      'لسه مفيش رد. هيوصلك إشعار أول ما الإدارة ترد.';

  @override
  String get allChains => 'كل السلاسل';

  @override
  String attNoSessionsInChain(Object chain) {
    return 'لا توجد سجلات حضور في $chain هذا الشهر';
  }

  @override
  String attDaysInOtherChains(Object count) {
    return 'لديك $count يوم حضور مسجّل في السلاسل الأخرى.';
  }

  @override
  String get attAutoClosedNote =>
      'أُغلق الانصراف تلقائيًا بعد 11.5 ساعة من بداية الوردية لعدم تسجيله يدويًا';

  @override
  String get autoClosedAuto => 'أُغلق تلقائيًا (11.5 س)';

  @override
  String get checkOut2 => 'تسجيل الانصراف';

  @override
  String get attCheckingLocation => 'جارٍ فحص الموقع...';

  @override
  String get checkIn2 => 'تسجيل الحضور';

  @override
  String get noBranchesForOrg => 'لا توجد فروع لهذه المؤسسة بعد';

  @override
  String attYouAreWithinBranch(Object branch) {
    return 'أنت داخل نطاق فرع $branch';
  }

  @override
  String get attMoveCloser => 'اقترب من الفرع لتسجيل الحضور';

  @override
  String get attCheckInSavedOffline =>
      'سُجّل الحضور على الجهاز، وستتم المزامنة عند الاتصال بالإنترنت.';

  @override
  String get attCheckOutSavedOffline =>
      'سُجّل الانصراف على الجهاز، وستتم المزامنة عند الاتصال بالإنترنت.';

  @override
  String get syncDone => 'تمت المزامنة';

  @override
  String get syncFailed => 'تعذّرت المزامنة';

  @override
  String attDelegateOfCompany(Object companyName) {
    return 'مندوب – $companyName';
  }

  @override
  String get attendanceLog => 'سجل الحضور';

  @override
  String distanceMeters(Object meters) {
    return '$meters م';
  }

  @override
  String get attLocatingYou => 'جارٍ تحديد موقعك والتحقق من الفروع...';

  @override
  String get attLocatingShort => 'جارٍ تحديد موقعك…';

  @override
  String get attEarlyCheckOutTitle => 'متأكد إنك عايز تسجّل انصراف؟';

  @override
  String attEarlyCheckOutBody(int minutes) {
    return 'إنت لسه مسجّل حضور من $minutes دقيقة. لو سجّلت انصراف دلوقتي هيتقفل الحضور ده.';
  }

  @override
  String get attEarlyCheckOutConfirm => 'أيوه، سجّل انصراف';

  @override
  String get attEarlyCheckOutCancel => 'لأ، خليني حاضر';

  @override
  String get attOutsideCheckOutTitle => 'إنت بعيد عن الفرع';

  @override
  String attOutsideCheckOutBody(int meters) {
    return 'انصرافك هيتسجل، بس هيظهر للمشرف إنه من برّه الفرع ($meters متر).';
  }

  @override
  String get attOutsideCheckOutBodyNoDistance =>
      'انصرافك هيتسجل، بس هيظهر للمشرف إنه من برّه الفرع.';

  @override
  String get attOutsideCheckOutConfirm => 'انصراف';

  @override
  String get attOutsideCheckOutCancel => 'إلغاء';

  @override
  String get attLocationUnavailable => 'تعذّر تحديد موقعك. فعّل GPS.';

  @override
  String get attLocationUnknown => 'تعذّر تحديد موقعك.';

  @override
  String attInsideBranchWithDistance(Object branch, Object meters) {
    return 'أنت داخل نطاق فرع $branch ($meters متر)';
  }

  @override
  String get attPickBranchTitle =>
      'أنت داخل نطاق أكثر من فرع. اختر الفرع الذي تعمل فيه';

  @override
  String attOutsideBranchWithRadius(Object meters, Object radius) {
    return 'أنت خارج نطاق الفرع ($meters متر). النطاق المسموح: $radius متر.';
  }

  @override
  String get attEnsureGps => 'تأكد من تشغيل GPS وانتظر حتى يُحدَّد موقعك.';

  @override
  String attCannotActOutside(Object action, Object distance) {
    return 'لا يمكنك $action وأنت خارج نطاق الفرع ($distance). كن داخل الفرع.';
  }

  @override
  String attCannotActOutsideNoDistance(Object action) {
    return 'لا يمكنك $action وأنت خارج نطاق الفرع. كن داخل الفرع.';
  }

  @override
  String attCannotActOutsideAtBranch(
    Object action,
    Object branch,
    Object distance,
  ) {
    return 'لا يمكنك $action وأنت خارج نطاق $branch ($distance). كن داخل الفرع.';
  }

  @override
  String attCannotActOutsideBranchOnly(Object action, Object branch) {
    return 'لا يمكنك $action وأنت خارج نطاق $branch. كن داخل الفرع.';
  }

  @override
  String attCheckingInAt(Object branchName) {
    return 'تسجيل الحضور في $branchName...';
  }

  @override
  String get locationServicesOff => 'خدمات الموقع متوقفة. فعّلها.';

  @override
  String get locationPermissionDenied2 => 'تم رفض إذن الوصول للموقع';

  @override
  String get locationPermissionDeniedForever =>
      'الوصول إلى الموقع متوقف. فعّله من الإعدادات.';

  @override
  String get fakeGpsDetected =>
      'تم اكتشاف تطبيق لتزييف الموقع. أوقفه لتتمكن من تسجيل الحضور والانصراف.';

  @override
  String get locationTimeout =>
      'لم نتمكن من تحديد موقعك. قف في مكان مفتوح، وافتح خرائط Google حتى تثبت النقطة الزرقاء، وشغّل «دقة الموقع من Google»، ثم حاول مرة أخرى.';

  @override
  String get locationError => 'تعذّر تحديد موقعك. حاول مرة أخرى.';

  @override
  String get trustedTime => 'وقت موثوق';

  @override
  String get attActionCheckIn => 'تسجيل الحضور';

  @override
  String get attActionCheckOut => 'تسجيل الانصراف';

  @override
  String get userNotFound => 'لم يتم العثور على المستخدم';

  @override
  String get accountNotIdentified => 'تعذّر تحديد الحساب';

  @override
  String get profilePhotoUpdated => 'تم تحديث الصورة الشخصية';

  @override
  String photoUploadFailed(String code) {
    return 'تعذّر رفع الصورة. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get profilePhotoDeleted => 'تم حذف الصورة الشخصية';

  @override
  String photoDeleteFailed(String code) {
    return 'تعذّر حذف الصورة. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get profilePhoto => 'الصورة الشخصية';

  @override
  String get takePhotoCamera => 'التقط صورة بالكاميرا';

  @override
  String get chooseFromGallery => 'اختر من معرض الصور';

  @override
  String get removeCurrentPhoto => 'حذف الصورة';

  @override
  String get roleSuperAdmin2 => 'المشرف العام';

  @override
  String get roleTechSupport2 => 'الدعم الفني';

  @override
  String get roleOrgAdmin2 => 'مسؤول المنظمة';

  @override
  String get roleCompanyAdmin2 => 'مشرف الشركة';

  @override
  String get roleHrOfficer => 'موارد بشرية (HR)';

  @override
  String get roleAccountant => 'إدارة الحسابات';

  @override
  String get roleMarketing2 => 'التسويق والعلاقات';

  @override
  String get personalInfo => 'المعلومات الشخصية';

  @override
  String get nameLabel => 'الاسم';

  @override
  String get emailLabel => 'البريد الإلكتروني';

  @override
  String get phoneNumberLabel => 'رقم الجوال';

  @override
  String get securitySection => 'الأمان';

  @override
  String get changePassword => 'تغيير كلمة المرور';

  @override
  String editField(Object label) {
    return 'تعديل $label';
  }

  @override
  String get nameUpdated => 'تم تحديث الاسم';

  @override
  String get emailUpdated => 'تم تحديث البريد الإلكتروني';

  @override
  String get phoneUpdated => 'تم تحديث رقم الجوال';

  @override
  String get editName2 => 'تعديل الاسم';

  @override
  String get editEmail => 'تعديل البريد الإلكتروني';

  @override
  String get editPhone => 'تعديل رقم الجوال';

  @override
  String get fullName2 => 'الاسم الكامل';

  @override
  String get newEmail => 'البريد الإلكتروني الجديد';

  @override
  String get newPhone => 'رقم الجوال الجديد';

  @override
  String get enterName => 'أدخل الاسم';

  @override
  String get enterEmail => 'أدخل البريد الإلكتروني';

  @override
  String get enterPhone => 'أدخل رقم الجوال';

  @override
  String get nameMin3 => 'يجب ألا يقل الاسم عن 3 أحرف';

  @override
  String get invalidEmail2 => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get invalidPhone => 'أدخل رقم جوال صحيحًا';

  @override
  String get saveAction => 'حفظ';

  @override
  String get passwordChanged => 'تم تغيير كلمة المرور';

  @override
  String get currentPassword => 'كلمة المرور الحالية';

  @override
  String get enterCurrentPassword => 'أدخل كلمة المرور الحالية';

  @override
  String get newPassword => 'كلمة المرور الجديدة';

  @override
  String get enterNewPassword => 'أدخل كلمة المرور الجديدة';

  @override
  String get passwordMin6 => 'يجب ألا تقل كلمة المرور عن 6 أحرف';

  @override
  String get confirmPassword => 'تأكيد كلمة المرور';

  @override
  String get enterConfirmPassword => 'أكّد كلمة المرور';

  @override
  String get passwordsDontMatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get refreshPolicy => 'تحديث';

  @override
  String allPolicyItems(Object count) {
    return 'كل البنود ($count)';
  }

  @override
  String get penPolicyCardBody =>
      'قيمة الخصم لكل مخالفة عند أول مرة وعند التكرار.';

  @override
  String get searchPolicy => 'ابحث في اللائحة';

  @override
  String allWithCount(Object count) {
    return 'الكل ($count)';
  }

  @override
  String get adminRestricted => 'للإدارة فقط';

  @override
  String get firstTime => 'أول مرة';

  @override
  String amountEgp(Object amount) {
    return '$amount ج.م';
  }

  @override
  String get whenRepeated => 'عند التكرار';

  @override
  String get perManagementDecision => 'حسب قرار الإدارة';

  @override
  String plannedAction(Object action) {
    return 'الإجراء: $action';
  }

  @override
  String get noResults => 'لا توجد نتائج';

  @override
  String get tryOtherSearch => 'جرّب كلمات أخرى أو تصنيفًا مختلفًا.';

  @override
  String get noViolationDocs => 'لا توجد مرفقات';

  @override
  String get violationReceipt => 'مستند المخالفة';

  @override
  String get closeAction => 'إغلاق';

  @override
  String get imageLoadFailed => 'تعذّر تحميل الصورة';

  @override
  String get openInBrowser => 'فتح في المتصفح';

  @override
  String get attachedDocuments => 'المرفقات';

  @override
  String receiptNumber(Object number) {
    return 'مستند $number';
  }

  @override
  String get photoReceipt => 'صورة المستند';

  @override
  String get tapToPreview => 'اضغط للمعاينة';

  @override
  String get tapToOpen => 'اضغط للفتح';

  @override
  String get deleteAllNotifications => 'حذف جميع الإشعارات';

  @override
  String get deleteAllNotificationsConfirm =>
      'حذف كل الإشعارات من قائمتك؟\n(لن تظهر في حسابك مرة أخرى، لكنها تبقى في سجل النظام).';

  @override
  String get allNotificationsDeleted => 'تم حذف كل الإشعارات من قائمتك';

  @override
  String get deleteAll => 'حذف الكل';

  @override
  String get sendNewNotification => 'إرسال إشعار';

  @override
  String get deleteNotification => 'حذف الإشعار';

  @override
  String get deleteNotificationConfirm =>
      'حذف هذا الإشعار من قائمتك؟\n(يبقى مسجّلًا في سجل النظام).';

  @override
  String get notificationDeleted => 'تم حذف الإشعار';

  @override
  String get notificationDeleteFailed => 'تعذّر حذف الإشعار. حاول مرة أخرى.';

  @override
  String get allNotificationsDeleteFailed =>
      'تعذّر حذف الإشعارات. حاول مرة أخرى.';

  @override
  String get markAllReadFailed =>
      'تعذّر تعليم الإشعارات كمقروءة. حاول مرة أخرى.';

  @override
  String get systemAdministration => 'إدارة النظام';

  @override
  String senderLine(Object name, Object role) {
    return 'المرسل: $name ($role)';
  }

  @override
  String get markAsRead => 'تحديد كمقروء';

  @override
  String get viewTask => 'عرض المهمة';

  @override
  String get viewPhotoRequest => 'عرض الطلب';

  @override
  String get photoRequestNotLoaded =>
      'لم نتمكن من تحميل الطلب الآن. اختره من القائمة.';

  @override
  String get photoRequestNotOpen => 'لا يمكن فتح هذا الطلب للتصوير الآن.';

  @override
  String get updateAppNow => 'حدّث الآن';

  @override
  String get justNow => 'الآن';

  @override
  String get taskCompletedConfirmed => 'تم تأكيد إنجاز المهمة';

  @override
  String get taskStarted => 'بدأت العمل على المهمة';

  @override
  String get noTasksNow => 'لا توجد مهام حاليًا';

  @override
  String get tasksAppearHere => 'ستظهر هنا المهام فور إسنادها إليك.';

  @override
  String get taskDeleted => 'تم حذف المهمة';

  @override
  String taskDeleteFailed(String code) {
    return 'تعذّر حذف المهمة. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String timeAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count يوم',
      many: 'منذ $count يومًا',
      few: 'منذ $count أيام',
      two: 'منذ يومين',
      one: 'منذ يوم',
    );
    return '$_temp0';
  }

  @override
  String timeAgoHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count ساعة',
      many: 'منذ $count ساعة',
      few: 'منذ $count ساعات',
      two: 'منذ ساعتين',
      one: 'منذ ساعة',
    );
    return '$_temp0';
  }

  @override
  String timeAgoMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count دقيقة',
      many: 'منذ $count دقيقة',
      few: 'منذ $count دقائق',
      two: 'منذ دقيقتين',
      one: 'منذ دقيقة',
    );
    return '$_temp0';
  }

  @override
  String get confirmDeletePhoto => 'حذف الصورة؟';

  @override
  String deletePhotoFromConfirm(Object delegateName, Object branch) {
    return 'حذف هذه الصورة المرسلة من «$delegateName» في فرع «$branch»؟';
  }

  @override
  String get photoDeletePermanentNote =>
      'ستُحذف الصورة نهائيًا من قاعدة البيانات والتخزين.';

  @override
  String get deletePermanently => 'حذف نهائي';

  @override
  String get chooseMonth => 'اختر الشهر';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صورة',
      many: '$count صورة',
      few: '$count صور',
      two: 'صورتان',
      one: 'صورة واحدة',
      zero: 'لا توجد صور',
    );
    return '$_temp0';
  }

  @override
  String get photoReportsTitle => 'تقارير الصور';

  @override
  String get refreshPhotos => 'تحديث الصور';

  @override
  String get photosArchiveNote =>
      'الصور محفوظة في أرشيف الشركة بشكل مستقل عن حسابات المندوبين';

  @override
  String get totalPhotos => 'إجمالي الصور';

  @override
  String get branchesVisited => 'الفروع';

  @override
  String get activeDelegates => 'المندوبون النشطون';

  @override
  String get byDate => 'حسب التاريخ';

  @override
  String get byBranch => 'حسب الفرع';

  @override
  String get byDelegate => 'حسب المندوب';

  @override
  String get photoReportsLoadFailed => 'تعذّر تحميل تقارير الصور';

  @override
  String get unknownDelegate => 'مندوب غير محدد';

  @override
  String get pendingOnPhone => 'على الهاتف';

  @override
  String get uploadedToServer => 'مرفوعة';

  @override
  String noPhotosInMonth(Object month) {
    return 'لا توجد صور في $month';
  }

  @override
  String get useArrowsForMonths => 'استخدم الأسهم بالأعلى لعرض الشهور السابقة.';

  @override
  String get photoDetails => 'تفاصيل الصورة';

  @override
  String get deletePhotoPermanently => 'حذف الصورة نهائيًا';

  @override
  String get pinchToZoom => 'قرّب بإصبعين لتكبير التفاصيل';

  @override
  String get deletePhoto => 'حذف الصورة';

  @override
  String get photoSavedToGallery => 'تم حفظ الصورة في معرض الهاتف.';

  @override
  String get grantPhotosPermission =>
      'اسمح بالوصول إلى الصور من إعدادات الهاتف.';

  @override
  String photoSaveFailed(String code) {
    return 'تعذّر حفظ الصورة. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get savingPhoto => 'جارٍ حفظ الصورة...';

  @override
  String get savedToPhone => 'تم الحفظ في الهاتف';

  @override
  String get savePhoto => 'حفظ الصورة';

  @override
  String get branchField => 'الفرع';

  @override
  String get capturedAtField => 'وقت الالتقاط';

  @override
  String get delegateField => 'المندوب';

  @override
  String get delegateCommentField => 'تعليق المندوب';

  @override
  String cameraOpenFailed(String code) {
    return 'تعذّر فتح الكاميرا. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get photoRemovedFromSession => 'تم حذف الصورة';

  @override
  String get photoStampFailed =>
      'تعذّر كتابة التاريخ والفرع على الصورة، وستُرفع الصورة من غيرهم.';

  @override
  String get offerPhotosSupervisor => 'تصوير العروض (مشرف)';

  @override
  String photosSavedOffline(Object count) {
    return 'حُفظت $count صور على الجهاز، وستُرفع تلقائيًا عند الاتصال بالإنترنت.';
  }

  @override
  String photosUploaded(Object count) {
    return 'تم رفع $count صور وحفظ التقرير.';
  }

  @override
  String get photoSavedOffline =>
      'حُفظت الصورة على الجهاز، وستُرفع تلقائيًا عند الاتصال بالإنترنت.';

  @override
  String get photoUploaded => 'تم رفع الصورة وحفظ التقرير.';

  @override
  String get loadingPhotoPermissions => 'جارٍ تحميل أذونات التصوير...';

  @override
  String get choosePhotoPermission => 'اختر إذن التصوير *';

  @override
  String permissionOption(Object companyName, Object dept, Object length) {
    return '$companyName$dept - $length فرع';
  }

  @override
  String branchWithId(Object id) {
    return 'فرع $id';
  }

  @override
  String offerPhotoPermissionOf(Object companyName) {
    return 'إذن التصوير: $companyName';
  }

  @override
  String companyLabel2(Object companyName) {
    return 'الشركة: $companyName';
  }

  @override
  String departmentLabel(Object department) {
    return 'القسم: $department';
  }

  @override
  String noBranchesInPermissionFor(Object organizationName) {
    return 'لا توجد فروع مسجّلة لـ($organizationName) في هذا الإذن.';
  }

  @override
  String get noBranchesInPermission =>
      'لا توجد فروع محددة لهذا الإذن حاليًا. تواصل مع مشرفك لإضافة الفروع.';

  @override
  String chooseBranchOf(Object organizationName) {
    return 'اختر الفرع ($organizationName) *';
  }

  @override
  String get chooseBranchRequired => 'اختر الفرع *';

  @override
  String get takeOfferPhotos => 'صوّر العرض بالكاميرا';

  @override
  String get multiPhotoHint =>
      'يمكنك التقاط عدة صور لمنتجات وستاندات هذا الفرع مرة واحدة';

  @override
  String get takeFirstPhoto => 'التقط أول صورة';

  @override
  String get visitGallery => 'صور الزيارة';

  @override
  String get addPhoto => 'إضافة صورة';

  @override
  String photoNumber(Object number) {
    return 'صورة $number';
  }

  @override
  String get retakePhoto => 'إعادة الالتقاط';

  @override
  String get viewPhotoFullScreen => 'عرض الصورة بحجم الشاشة';

  @override
  String get addAction => 'إضافة';

  @override
  String visitNotesLabel(Object count) {
    return 'ملاحظات الزيارة ($count صور) (اختياري)';
  }

  @override
  String get visitNotesHint =>
      'مثال: تم عرض المنتجات وتنسيق الرف بالكامل والتأكد من وضوح الأسعار...';

  @override
  String uploadingPhotoXofY(Object current, Object total) {
    return 'جارٍ رفع الصورة $current من $total...';
  }

  @override
  String get uploadingPhotosReport => 'جارٍ رفع الصور وحفظ التقرير...';

  @override
  String nameCompanySupervisor(Object fullName) {
    return '$fullName (مشرف الشركة)';
  }

  @override
  String get chooseBranchFirst => 'اختر الفرع أولًا.';

  @override
  String get takeAtLeastOnePhoto => 'التقط صورة واحدة على الأقل قبل الحفظ.';

  @override
  String submitReportCount(Object count) {
    return 'إرسال التقرير ($count صور)';
  }

  @override
  String get chooseBranchToStart => 'اختر الفرع أولًا لبدء التصوير';

  @override
  String get chooseBranchHint =>
      'حدد الفرع الذي أنت فيه من القائمة بالأعلى لتفعيل زر التصوير.';

  @override
  String get noPhotoPermissions => 'لا توجد أذونات تصوير حاليًا';

  @override
  String get askSupervisorForPermission => 'تواصل مع مشرفك لطلب إذن تصوير.';

  @override
  String photoReportsOf(Object companyName) {
    return 'تقارير الصور: $companyName';
  }

  @override
  String get loadingPhotoReports => 'جارٍ تحميل تقارير الصور...';

  @override
  String get noUploadedPhotos => 'لا توجد صور مرفوعة بعد';

  @override
  String get filterByBranch => 'تصفية حسب الفرع';

  @override
  String get allBranches => 'كل الفروع';

  @override
  String get filterByDelegate => 'تصفية حسب المندوب';

  @override
  String get allDelegates2 => 'كل المندوبين';

  @override
  String shownResults(Object shown, Object total) {
    return 'المعروض: $shown من $total';
  }

  @override
  String get clearFilters => 'مسح الفلاتر';

  @override
  String get noComment => 'بدون تعليق';

  @override
  String showMorePhotos(Object count) {
    return 'عرض المزيد ($count صورة إضافية)';
  }

  @override
  String get loadingPhotosReports => 'جارٍ تحميل الصور والتقارير...';

  @override
  String syncingPhotosXofY(Object synced, Object total) {
    return 'جارٍ رفع الصور ($synced من $total)...';
  }

  @override
  String get syncingRemainingPhotos => 'جارٍ رفع الصور المتبقية...';

  @override
  String photosSavedOnPhone(Object count) {
    return '$count صور محفوظة على الهاتف';
  }

  @override
  String get waitingToUpload => 'ستُرفع عند الاتصال بالإنترنت';

  @override
  String get syncNow => 'مزامنة الآن';

  @override
  String get noFeedbackYet => 'لا توجد ملاحظات بعد';

  @override
  String get sendFirstFeedback => 'أرسل ملاحظتك الأولى';

  @override
  String get adminResponse => 'رد الإدارة';

  @override
  String get feedbackIntro => 'رأيك يهمنا، ساعدنا نحسّن التطبيق';

  @override
  String get feedbackType => 'النوع';

  @override
  String get yourMessage => 'رسالتك';

  @override
  String get feedbackHint => 'اكتب ملاحظتك';

  @override
  String get enterMessage => 'اكتب رسالتك';

  @override
  String get messageTooShort => 'الرسالة قصيرة جدًا (10 أحرف على الأقل)';

  @override
  String get screenshotOptional => 'لقطة شاشة (اختياري)';

  @override
  String get chooseImage => 'اختر صورة';

  @override
  String get sendRequestAction => 'إرسال الطلب';

  @override
  String get sendAction => 'إرسال';

  @override
  String get thankYou => 'شكرًا لك!';

  @override
  String get feedbackReceived => 'استلمنا ملاحظتك وسنراجعها قريبًا.';

  @override
  String get okAction => 'حسنًا';

  @override
  String get loginSubtitleStaff => 'اختر نوع الحساب وسجّل الدخول بكلمة المرور';

  @override
  String get loginSubtitleDelegate => 'اختر نوع الحساب وأدخل بياناتك';

  @override
  String get staffLabel => 'موظف إداري';

  @override
  String get forgotPasswordQ => 'نسيت كلمة المرور؟';

  @override
  String get phoneHelper => 'رقم الجوال المسجَّل في الشركة';

  @override
  String get nationalIdHelper =>
      'الرقم القومي (14 رقمًا) أو الهوية الإماراتية (15 رقمًا)';

  @override
  String get showAction => 'إظهار';

  @override
  String get hideAction => 'إخفاء';

  @override
  String get enterPassword2 => 'أدخل كلمة المرور';

  @override
  String get signingIn => 'جارٍ تسجيل الدخول…';

  @override
  String get contactSupport => 'تواصل مع الدعم الفني';

  @override
  String get checkHighlightedFields => 'راجع الحقول المحددة';

  @override
  String get resetLinkSentIfRegistered =>
      'إذا كان البريد مسجّلًا، سيصلك رابط لتغيير كلمة المرور.';

  @override
  String get resetLinkFailed =>
      'تعذّر إرسال رابط تغيير كلمة المرور. حاول مرة أخرى.';

  @override
  String get forgotPassword => 'نسيت كلمة المرور';

  @override
  String get sendLink => 'إرسال الرابط';

  @override
  String get selectOrganization => 'اختر المؤسسة';

  @override
  String get multipleOrgsChoose =>
      'أنت مسجّل في أكثر من مؤسسة. اختر واحدة للمتابعة.';

  @override
  String get weeklyPlanNote =>
      'لك يوم راحة كل أسبوع (4 أيام شهريًا). يُفعَّل رصيد الإجازة السنوية بعد موافقة المشرف.';

  @override
  String dateWithHours(Object date, Object hours) {
    return '$date • ($hours س)';
  }

  @override
  String hoursCount(Object count) {
    return '$count ساعة';
  }

  @override
  String cancelRequestFailed(String code) {
    return 'تعذّر إلغاء الطلب. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get requestAttachment => 'مرفق';

  @override
  String get attachmentLoadFailed => 'تعذّر تحميل صورة المرفق';

  @override
  String get annualLeaveFromBalance => 'إجازة سنوية (تُخصم من الرصيد السنوي)';

  @override
  String get annualLeaveUnavailable => 'إجازة سنوية (غير متاحة حاليًا)';

  @override
  String get lateArrivalHourly => 'تأخير صباحي (بالساعة)';

  @override
  String get earlyLeaveHourly => 'انصراف مبكر (بالساعة)';

  @override
  String get excusedAbsenceFullDay => 'غياب بعذر (يوم كامل)';

  @override
  String get dateField => 'التاريخ';

  @override
  String get timeField => 'الوقت';

  @override
  String get fromField => 'من';

  @override
  String get toField => 'إلى';

  @override
  String get periodField => 'الفترة';

  @override
  String daysExceedBalance(Object requested, Object remaining) {
    return 'الأيام المطلوبة ($requested يوم) أكثر من رصيدك المتبقي ($remaining يوم)';
  }

  @override
  String get reasonField => 'السبب';

  @override
  String get reasonHint => 'اكتب السبب باختصار';

  @override
  String get attachmentOptional => 'مرفق (اختياري)';

  @override
  String get cameraLabel => 'الكاميرا';

  @override
  String get galleryLabel => 'المعرض';

  @override
  String get sendingRequest => 'جارٍ رفع المرفق وإرسال الطلب إلى المشرف...';

  @override
  String get enterLeaveReason => 'اكتب سبب الإجازة أو العذر';

  @override
  String get annualNotActive =>
      'رصيد الإجازة السنوية غير مفعّل لحسابك حاليًا. اختر نوعًا آخر.';

  @override
  String get requestSent => 'أُرسل طلبك إلى المشرف وهو قيد المراجعة.';

  @override
  String sendRequestFailed(String code) {
    return 'تعذّر إرسال الطلب. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get sendingEllipsis => 'جارٍ الإرسال…';

  @override
  String durationLabel(Object duration) {
    return 'المدة: $duration';
  }

  @override
  String get settingsGeneral => 'عام';

  @override
  String get senderRoleSystem => 'النظام';

  @override
  String get senderRoleCompanySupervisor => 'مشرف الشركة';

  @override
  String get senderRoleOrgAdmin => 'مسؤول المؤسسة';

  @override
  String get senderRoleBranchesMarketing => 'مسؤول تسويق الفروع';

  @override
  String get senderRolePromotionMarketing => 'مسؤول تسويق العروض';

  @override
  String get senderRoleMarketing => 'مسؤول التسويق';

  @override
  String get senderRoleTechSupport => 'الدعم الفني';

  @override
  String codeLabel(Object code) {
    return 'كود: $code';
  }

  @override
  String get policyOfficialSubtitle =>
      'دليل بنود المخالفات والجزاءات المالية الرسمية';

  @override
  String get catBranchRules => 'مخالفة تعليمات الفرع';

  @override
  String get catTheftDamage => 'سرقة / تلفيات';

  @override
  String get chainCarrefour => 'كارفور';

  @override
  String get chainBeitElGomla => 'بيت الجملة';

  @override
  String get penSelectBranchesFirst =>
      'يرجى تحديد فرع أو أكثر لتثبيتها كقطاع افتراضي';

  @override
  String get penDefaultUnpinned => 'تم إلغاء تثبيت القطاع الافتراضي للفروع';

  @override
  String get penBranchPinned => 'تم تثبيت الفرع كفرع افتراضي لقسم الغرامات';

  @override
  String penBranchesPinned(Object count) {
    return 'تم تثبيت ($count فروع) كقطاع افتراضي لقسم الغرامات';
  }

  @override
  String get penSelectDisplayBranches => 'تحديد فروع العرض (قطاع الفروع)';

  @override
  String get penShowingAllBranches => 'يتم عرض جميع الفروع حاليًا';

  @override
  String penBranchesSelected(Object count) {
    return 'تم تحديد $count فرع للفلترة';
  }

  @override
  String get clearSelection => 'مسح التحديد';

  @override
  String get searchBranchName => 'ابحث باسم الفرع…';

  @override
  String get allBranchesAll => 'جميع الفروع (الكل)';

  @override
  String get selectAll => 'تحديد الكل';

  @override
  String get noMatchingBranches => 'لا توجد فروع مطابقة للبحث';

  @override
  String get inDefault => 'ضمن الافتراضي';

  @override
  String get confirmShowAllBranches => 'تأكيد (عرض جميع الفروع)';

  @override
  String confirmFilterCount(Object count) {
    return 'تأكيد الفلترة ($count فروع)';
  }

  @override
  String get finesSection => 'قسم الغرامات والمخالفات';

  @override
  String get promoNoFinesAccess =>
      'غير مسموح لحسابات تسويق العروض الوصول لنظام الغرامات والمخالفات';

  @override
  String get myViolationsTitle => 'سجل مخالفاتي وغراماتي';

  @override
  String get violationsRecord => 'سجل المخالفات والغرامات';

  @override
  String get finesSettings => 'إعدادات ولائحة الغرامات';

  @override
  String get recordViolation => 'تسجيل مخالفة';

  @override
  String get unknownCompany => 'شركة غير محددة';

  @override
  String get allBranchesOverview => 'جميع الفروع (عرض شامل)';

  @override
  String selectedGroupCount(Object count) {
    return 'قطاع محدد: ($count فروع)';
  }

  @override
  String get finesPolicyCardSubtitle =>
      'قيمة الخصم لكل مخالفة، أول مرة وعند التكرار';

  @override
  String get showViolationsFor => 'عرض مخالفات الفرع / القطاع:';

  @override
  String get unpinDefaultGroup => 'إلغاء تثبيت القطاع الافتراضي';

  @override
  String get pinSelectedAsDefault => 'تثبيت الفروع المحددة كقطاع افتراضي';

  @override
  String get refreshFinesData => 'تحديث بيانات الغرامات';

  @override
  String get pinnedDefaultGroup => 'القطاع الافتراضي المثبت';

  @override
  String get showAll => 'عرض الكل';

  @override
  String get mySummary => 'الملخص';

  @override
  String finesSummaryOf(Object branch) {
    return 'ملخص الغرامات ($branch)';
  }

  @override
  String get companiesFinesSummary => 'ملخص غرامات ومخالفات الشركات';

  @override
  String get finesSummary => 'ملخص الغرامات والمخالفات';

  @override
  String get myTotalFines => 'إجمالي غراماتي';

  @override
  String get totalFines => 'إجمالي الغرامات';

  @override
  String get deductedFromMe => 'المخصوم مني';

  @override
  String get deducted => 'المخصوم';

  @override
  String get violationsCountLabel => 'عدد المخالفات';

  @override
  String get companiesCount => 'عدد الشركات';

  @override
  String get filterByCompany => 'تصفية حسب الشركة:';

  @override
  String allCompaniesCount(Object count) {
    return 'جميع الشركات ($count)';
  }

  @override
  String get recordClean => 'سجلك نظيف ومتميز!';

  @override
  String get noViolationsAnyCompany => 'لا توجد مخالفات مسجلة على أية شركة بعد';

  @override
  String get noViolationsThisCompany => 'لا توجد مخالفات مسجلة على هذه الشركة';

  @override
  String get noViolationsRecorded => 'لا توجد مخالفات مسجلة عليك حتى الآن.';

  @override
  String get rejectionReason => 'سبب الرفض';

  @override
  String get rejectionReasonHint => 'اكتب سبب رفض المخالفة…';

  @override
  String get confirmRejection => 'تأكيد الرفض';

  @override
  String get repeatedViolation => 'مخالفة مكررة';

  @override
  String get confidential => 'سرية ومقيدة';

  @override
  String targetDelegate(Object name) {
    return 'المندوب المستهدف: $name';
  }

  @override
  String get violationDetails => 'تفاصيل المخالفة:';

  @override
  String branchesMarketingApproval(Object name) {
    return 'موافقة مدير تسويق الفروع: $name';
  }

  @override
  String generalManagerApproval(Object name) {
    return 'اعتماد المدير العام: $name';
  }

  @override
  String attachmentsCount(Object count) {
    return 'المرفقات ($count)';
  }

  @override
  String get tapToPreview2 => 'اضغط للمعاينة والتكبير';

  @override
  String editorName(Object name) {
    return 'المحرر: $name';
  }

  @override
  String documentsCount(Object count) {
    return 'المستندات ($count)';
  }

  @override
  String get approveAction => 'اعتماد';

  @override
  String get rejectAction => 'رفض';

  @override
  String violationsWithCount(Object count) {
    return 'المخالفات: $count';
  }

  @override
  String totalWithValue(Object value) {
    return 'الإجمالي: $value';
  }

  @override
  String deductedWithValue(Object value) {
    return 'المخصوم: $value';
  }

  @override
  String get catUnauthorizedPhoto => 'تصوير بدون إذن رسمي';

  @override
  String get catDataMissing => 'عدم تفعيل خصائص / بيانات ناقصة';

  @override
  String get catOther => 'أخرى';

  @override
  String get prsPageTitle => 'إعدادات ولائحة الغرامات';

  @override
  String get prsPageSubtitle => 'إدارة بنود المخالفات وضوابط السرية والظهور';

  @override
  String get prsSyncTitle => 'مزامنة اللائحة الرسمية';

  @override
  String prsSyncBody(int count) {
    return 'سيتم استيراد أي بنود مفقودة من اللائحة الرسمية المعتمدة ($count مخالفة)، ولن تتغير البنود الموجودة. هل تود المتابعة؟';
  }

  @override
  String get prsSyncAction => 'مزامنة';

  @override
  String prsSyncAddedSnack(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمت إضافة $count بندًا ناقصًا من اللائحة الرسمية.',
      few: 'تمت إضافة $count بنود ناقصة من اللائحة الرسمية.',
      two: 'تمت إضافة بندين ناقصين من اللائحة الرسمية.',
      one: 'تمت إضافة بند واحد ناقص من اللائحة الرسمية.',
    );
    return '$_temp0';
  }

  @override
  String get prsSyncNothingMissingSnack =>
      'كل بنود اللائحة الرسمية موجودة بالفعل، ولم يتغير شيء.';

  @override
  String prsSyncError(String error) {
    return 'فشل في مزامنة اللائحة الرسمية: $error';
  }

  @override
  String get prsSeedErrorTitle => 'تعذّر تحميل اللائحة الرسمية';

  @override
  String get prsSeedErrorBody =>
      'لا توجد بنود غرامات بعد، وفشلت إضافة اللائحة الرسمية. تحقق من الاتصال ثم أعد المحاولة.';

  @override
  String get prsAddFab => 'إضافة غرامة';

  @override
  String get prsStatTotal => 'إجمالي البنود';

  @override
  String get prsConfidentialShort => 'سرية ومقيدة';

  @override
  String get prsPublicShort => 'عامة';

  @override
  String get prsSearchHint => 'بحث في بنود الغرامات أو التصنيفات...';

  @override
  String get prsFilterConfidential => 'سرية ومقيدة (4 أدوار فقط)';

  @override
  String get prsConfidentialRule => 'غرامة سرية ومقيدة';

  @override
  String get prsPublicRule => 'غرامة عامة';

  @override
  String get prsConfidentialExplain =>
      'هذه الغرامة مقيدة وسرية، ومرئية فقط لـ:\n• المشرف العام (Super Admin)\n• الدعم الفني (Technical Support)\n• أدمن / مشرف الشركة المعني\n• المندوب المعني بالمخالفة فقط.';

  @override
  String get prsPublicExplain =>
      'هذه الغرامة عامة وتظهر لكافة المشرفين ومديري تسويق الفروع المعنيين.';

  @override
  String get prsGotIt => 'حسناً';

  @override
  String get prsConfidentialTooltip => 'غرامة سرية (اضغط للتفاصيل)';

  @override
  String get prsPublicTooltip => 'غرامة عامة (اضغط للتفاصيل)';

  @override
  String get prsMakePublicTooltip => 'إلغاء التقييد (تحويل لعامة)';

  @override
  String get prsMakeConfidentialTooltip => 'تقييد الغرامة (تحويل لسرية ومقيدة)';

  @override
  String get prsEditTooltip => 'تعديل';

  @override
  String get prsFirstFineTooltip => 'الغرامة الأولى';

  @override
  String get prsRepeatFineTooltip => 'في حال التكرار';

  @override
  String get prsEmptyTitle => 'لا توجد بنود غرامات تطابق بحثك';

  @override
  String get prsEmptyBody =>
      'يمكنك إضافة غرامة جديدة عبر الزر العائم بالأسفل أو مزامنة اللائحة الرسمية.';

  @override
  String prsRestrictedSnack(String title) {
    return 'تم تقييد الغرامة ($title) لتصبح سرية ومحصورة لـ 4 أدوار فقط.';
  }

  @override
  String prsUnrestrictedSnack(String title) {
    return 'تم إلغاء تقييد الغرامة ($title) لتصبح عامة.';
  }

  @override
  String prsToggleError(String error) {
    return 'فشل في تعديل حالة سرية الغرامة: $error';
  }

  @override
  String get prsEditRuleTitle => 'تعديل بند الغرامة';

  @override
  String get prsAddRuleTitle => 'إضافة غرامة جديدة';

  @override
  String get prsFormSection => 'بيانات الغرامة والمخالفة';

  @override
  String get prsNameLabel => 'اسم الغرامة / المخالفة *';

  @override
  String get prsNameHint =>
      'مثال: التأخر عن موعد العمل، عدم حيازة بطاقة تعريف...';

  @override
  String get prsNameRequired => 'يرجى إدخال اسم الغرامة';

  @override
  String get prsFirstFineLabel => 'قيمة الغرامة الأولى *';

  @override
  String get prsRequired => 'مطلوب';

  @override
  String get prsInvalidAmount => 'أدخل مبلغ صحيح';

  @override
  String get prsRepeatFineLabel => 'قيمة التكرار (اختياري)';

  @override
  String get prsCategoryLabel => 'تصنيف المخالفة';

  @override
  String get prsConfidentialSwitchHint =>
      'عند التفعيل: لا تظهر إلا للسوبر أدمن، الدعم الفني، مشرف الشركة، والمندوب المعني.';

  @override
  String get prsUpdatedSnack => 'تم تحديث بيانات الغرامة بنجاح.';

  @override
  String get prsAddedSnack => 'تم إضافة بند الغرامة الجديد بنجاح.';

  @override
  String prsSaveError(String error) {
    return 'فشل في حفظ بند الغرامة: $error';
  }

  @override
  String get prsSaveChanges => 'حفظ التعديلات';

  @override
  String get prsAddRuleButton => 'إضافة الغرامة';

  @override
  String get prsDeleteConfirmTitle => 'تأكيد الحذف';

  @override
  String prsDeleteConfirmBody(String title) {
    return 'هل أنت متأكد من حذف بند الغرامة:\n\"$title\" من اللائحة؟';
  }

  @override
  String get prsDeletedSnack => 'تم حذف بند الغرامة بنجاح.';

  @override
  String prsDeleteError(String error) {
    return 'فشل في حذف البند: $error';
  }

  @override
  String get catLateArrival => 'تأخير عن الحضور';

  @override
  String get themeModeTitle => 'المظهر';

  @override
  String get themeModeSystem => 'تلقائي (حسب الموبايل)';

  @override
  String get themeModeSystemHint => 'يتبع إعداد الوضع الداكن في جهازك';

  @override
  String get themeModeLight => 'فاتح';

  @override
  String get themeModeDark => 'داكن';

  @override
  String get taskImageAttach => 'إرفاق صورة';

  @override
  String get taskImageFromCamera => 'التقاط صورة';

  @override
  String get taskImageFromGallery => 'اختيار من المعرض';

  @override
  String get taskImageReplace => 'تغيير الصورة';

  @override
  String get taskImageRemove => 'إزالة الصورة';

  @override
  String get taskImageUploading => 'جارٍ رفع الصورة…';

  @override
  String get taskImageUploadFailed => 'تعذّر رفع الصورة. حاول مرة أخرى.';

  @override
  String get taskImageRetry => 'إعادة المحاولة';

  @override
  String get taskImageLoadFailed => 'تعذّر تحميل الصورة';

  @override
  String get taskImageAttached => 'صورة مرفقة';

  @override
  String get taskImageTooLarge => 'حجم الصورة كبير. اختر صورة أصغر.';

  @override
  String get taskImageAttachAnother => 'إرفاق صورة أخرى';

  @override
  String get taskImageMaxReached => 'يمكن إرفاق حتى 3 صور';

  @override
  String get taskProofTitle => 'إثبات العمل';

  @override
  String get taskProofAttach => 'إرفاق إثبات';

  @override
  String taskProofBy(String name) {
    return 'إثبات العمل — $name';
  }

  @override
  String get taskProofSave => 'حفظ إثبات العمل';

  @override
  String get taskEditedLabel => 'معدّلة';

  @override
  String get taskEditAction => 'تعديل';

  @override
  String get taskDeleteAction => 'حذف';

  @override
  String get taskMoreActions => 'خيارات المهمة';

  @override
  String get taskCloseImage => 'إغلاق';

  @override
  String get splashConnectionFailed => 'تعذّر الاتصال';

  @override
  String get splashRetry => 'إعادة المحاولة';

  @override
  String get splashSignIn => 'تسجيل الدخول';

  @override
  String get mapUnavailable => 'الخريطة غير متاحة';

  @override
  String get mapRetry => 'إعادة المحاولة';

  @override
  String get deviceLockTitle => 'تنبيه أمان: الحساب مقترن بجهاز آخر';

  @override
  String deviceLockSupervisorName(String name) {
    return 'المشرف: $name';
  }

  @override
  String deviceLockSupervisorPhone(String phone) {
    return 'رقمه: $phone';
  }

  @override
  String deviceLockWaitingHours(int hours) {
    return 'الطلب مستني بقاله $hours ساعة';
  }

  @override
  String get deviceLockCallSupervisor => 'كلّم المشرف';

  @override
  String get deviceLockCallSupport => 'كلّم الدعم الفني';

  @override
  String get deviceLockPendingUnbindButton => 'طلب فك ارتباط قيد المراجعة';

  @override
  String get deviceLockSendUnbindButton => 'إرسال طلب لفك الارتباط';

  @override
  String get deviceLockRetryButton => 'حاول مرة أخرى';

  @override
  String get deviceLockRetryHint =>
      'بعد موافقة المشرف على الطلب، اضغط «حاول مرة أخرى» لتسجيل الدخول من هذا الجهاز.';

  @override
  String get deviceLockSignInHint =>
      'سجّل الدخول برقمك وكلمة السر من الشاشة الجاية علشان طلب تغيير الجهاز يوصل للمشرف. وبعد ما يوافق، اضغط «حاول مرة أخرى».';

  @override
  String get deviceLockGoToLoginButton => 'تسجيل الدخول';

  @override
  String get deviceLockNotSent =>
      'الطلب ماوصلش للمشرف. حاول تاني بعد شوية أو كلّم المشرف.';

  @override
  String get deviceLockSubmitting => 'جاري إرسال الطلب...';

  @override
  String get deviceLockRequestSent => 'تم إرسال الطلب إلى المشرف';

  @override
  String get deviceLockCannotIdentifyDelegate =>
      'تعذر تحديد بيانات المندوب لإرسال الطلب';

  @override
  String deviceLockSendError(String code) {
    return 'تعذّر إرسال الطلب. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get chainPickerTitle => 'المنظمة / السلسلة التجارية المستهدفة';

  @override
  String get chainPickerSelectAll => 'اختيار الكل';

  @override
  String get chainPickerOneSubscriptionNote =>
      'طلب واحد، موافقة واحدة، واشتراك واحد. لا تُحتسب رسوم لكل سلسلة.';

  @override
  String get chainPickerRequired => 'يرجى اختيار سلسلة واحدة على الأقل.';

  @override
  String get updateRequiredTitle => 'مطلوب تحديث التطبيق';

  @override
  String get updateRequiredBody =>
      'هذه النسخة من تسهيل لم تعد مدعومة. يرجى تثبيت آخر تحديث للمتابعة.';

  @override
  String updateRequiredVersions(String current, String minimum) {
    return 'النسخة المثبتة $current · الحد الأدنى $minimum';
  }

  @override
  String get updateRequiredButton => 'تحديث الآن';

  @override
  String get updateRequiredNoStoreLink =>
      'افتح App Store وحدّث تطبيق تسهيل، ثم افتح التطبيق مرة أخرى.';

  @override
  String get updateRequiredOpenFailed =>
      'تعذّر فتح المتجر. يرجى فتحه بنفسك وتحديث تطبيق تسهيل.';

  @override
  String get profileIdentityEditViaSupervisor =>
      'لتغيير الاسم أو البريد الإلكتروني، يرجى التواصل مع المشرف.';

  @override
  String attOutsideChainBranches(String chain) {
    return 'أنت خارج نطاق فروع $chain';
  }

  @override
  String attMoveCloserInChain(String chain) {
    return 'اقترب من فرع في $chain لتسجيل الحضور';
  }

  @override
  String get attSwitchChain => 'غيّر السلسلة';

  @override
  String attYouAreAtChainBranch(String chain, String branch) {
    return 'أنت في $chain - $branch';
  }

  @override
  String autoSwitchedToChainBranch(String branch, String chain) {
    return 'أنت في $branch — تم التبديل تلقائياً إلى $chain';
  }

  @override
  String get autoSwitchUndo => 'تراجع';

  @override
  String autoSwitchPickCompany(String branch, String chain) {
    return 'أنت في $branch التابع لـ $chain. اختر الشركة';
  }

  @override
  String autoSwitchBlockedActiveSession(String branch, String chain) {
    return 'أنت في $branch التابع لـ $chain، لكن لديك حضور مفتوح. سجّل الانصراف أولاً.';
  }

  @override
  String get phoneChangeTitle => 'تغيير رقم الموبايل';

  @override
  String get phoneChangeIntro =>
      'اكتب الرقم الجديد ورقمك القومي، وهيوصلك كود تأكيد على الرقم الجديد.';

  @override
  String get phoneChangeNewPhone => 'رقم الموبايل الجديد';

  @override
  String get phoneChangeNationalId => 'الرقم القومي';

  @override
  String get phoneChangeSendCode => 'إرسال الكود';

  @override
  String phoneChangeCodeSent(String phone) {
    return 'اكتب الكود اللي وصل على $phone';
  }

  @override
  String get phoneChangeCodeLabel => 'كود التأكيد';

  @override
  String get phoneChangeConfirm => 'تأكيد';

  @override
  String get phoneChangeResend => 'إعادة إرسال الكود';

  @override
  String get phoneChangeDone =>
      'تم تغيير رقم الموبايل. استخدم الرقم الجديد في تسجيل الدخول بعد كده.';

  @override
  String get phoneChangeErrBadPhone => 'اكتب رقم موبايل مصري أو إماراتي صحيح.';

  @override
  String get phoneChangeErrNationalId => 'الرقم القومي مش مطابق لبياناتك.';

  @override
  String get phoneChangeErrSamePhone => 'ده رقمك الحالي.';

  @override
  String get phoneChangeErrTaken => 'الرقم ده مستخدم في حساب تاني.';

  @override
  String get phoneChangeErrTooMany => 'محاولات كتير النهارده. جرّب بكرة.';

  @override
  String get phoneChangeErrExpired => 'الطلب انتهى. ابدأ من الأول.';

  @override
  String get phoneChangeErrWrongCode => 'الكود غلط. اتأكد منه وجرّب تاني.';

  @override
  String get phoneChangeErrGeneric => 'حصلت مشكلة. جرّب تاني بعد شوية.';

  @override
  String get phoneChangeSignInAgain =>
      'رقمك اتغيّر. هتخرج دلوقتي، ادخل تاني بالرقم الجديد.';

  @override
  String get phoneChangeErrNoProfile =>
      'مش لاقيين بياناتك بالرقم ده. اخرج وادخل تاني بالرقم الجديد.';

  @override
  String get countryEgypt => 'مصر';

  @override
  String get countryUae => 'الإمارات';

  @override
  String get phoneCountryLabel => 'كود الدولة';

  @override
  String get locHelpTitle => 'الموقع مش شغال؟ جرّب الخطوات دي';

  @override
  String get locHelpOpenLocationSettings => 'فتح إعدادات الموقع';

  @override
  String get locHelpOpenAppSettings => 'فتح إعدادات التطبيق';

  @override
  String get locHelpRetry => 'إعادة فحص الموقع';

  @override
  String get locHelpStepGoogleAccuracy =>
      'شغّل «دقة الموقع من Google» من إعدادات الموقع.';

  @override
  String get locHelpStepPermission =>
      'إذن الموقع للتطبيق: «أثناء استخدام التطبيق» مع «الموقع الدقيق».';

  @override
  String get locHelpStepBattery =>
      'طلّع تطبيق تسهيل من توفير البطارية وخليه «بلا قيود» (مهم في موبايلات OPPO أو Realme أو Xiaomi).';

  @override
  String get attFetchingLocation => 'جاري تحديد موقعك...';

  @override
  String get locHelpStepMapsRetry =>
      'لو الموقع ما اشتغلش: افتح خرائط Google واستنى النقطة الزرقا تثبت، وبعدين ارجع ودوس «إعادة فحص الموقع».';

  @override
  String get locHelpStepMapsTryAgain =>
      'لو الموقع ما اشتغلش: افتح خرائط Google واستنى النقطة الزرقا تثبت، وبعدين ارجع وجرّب تاني.';

  @override
  String get locationWeakSignal =>
      'الموقع مش واضح: الإشارة ضعيفة جوه المكان. اطلع جنب الباب أو شباك دقيقة وجرّب تاني.';

  @override
  String get locHelpReasonWeakSignal =>
      'الموقع مش واضح: الإشارة ضعيفة جوه المكان. اطلع جنب الباب أو شباك دقيقة وجرّب تاني.';

  @override
  String get locHelpReasonNoFix =>
      'مقدرناش نعرف موقعك. اقف في مكان مفتوح دقيقة وجرّب تاني.';

  @override
  String get attWeakSignalNearBranch =>
      'الموقع مش واضح، فمش متأكدين إنك جوه الفرع. اطلع جنب الباب أو شباك دقيقة وجرّب تاني.';

  @override
  String attBranchOtherChain(String chain) {
    return 'الفرع ده تبع سلسلة $chain. بدّل للسلسلة دي الأول وبعدين جرّب تاني.';
  }

  @override
  String get attBranchNotYourChain =>
      'الفرع ده مش تبع أي سلسلة من سلاسلك. امسح كود الفرع بتاعك.';

  @override
  String leaveOverlapExists(String type, String from, String to) {
    return 'عندك إجازة في الأيام دي: فيه طلب $type من $from لـ $to. غيّر التاريخ أو امسح القديم';
  }

  @override
  String leaveTooOld(int days) {
    return 'تقدر تطلب لحد $days أيام فاتوا بس، وللأقدم كلّم الـ HR';
  }

  @override
  String get leaveMustStartToday =>
      'الطلب ده لازم يبدأ من النهارده أو بعده، وللأقدم كلّم الـ HR';

  @override
  String attPendingOfflineCount(int count) {
    return '$count حضور/انصراف مستني يتبعت';
  }

  @override
  String logoutPendingAttendanceWarning(int count) {
    return 'استنى! $count حضور/انصراف لسه على الموبايل وماتبعتش. لو خرجت دلوقتي مش هيتبعتوا لحد ما تدخل تاني بنفس الحساب، فاستنى النت يرجع.';
  }

  @override
  String get homeChainsSheetTitle => 'سلاسلك وفروعها';

  @override
  String homeChainBranchesTitle(String chain) {
    return 'فروع $chain';
  }

  @override
  String get homeChainChipHint => 'اعرض السلاسل والفروع';

  @override
  String get homeSearchChains => 'دوّر على سلسلة';

  @override
  String get homeSearchBranches => 'دوّر على فرع';

  @override
  String homeBranchesCount(int count) {
    return '$count فرع';
  }

  @override
  String get homeNoBranches => 'مفيش فروع متسجلة للسلسلة دي';

  @override
  String get homeBranchesLoadFailed =>
      'الفروع ماتحمّلتش. اتأكد من النت وجرّب تاني';

  @override
  String get homeNoSearchResults => 'مفيش نتايج';

  @override
  String get homeCurrentChain => 'السلسلة الحالية';

  @override
  String get delegateMsgBadCredentialsTitle => 'البيانات مش مظبوطة';

  @override
  String get delegateMsgBadCredentialsBody =>
      'اتأكد من رقم الموبايل اللي الشركة سجّلتك بيه، والرقم القومي (14 رقم). لو مش فاكر الرقم، المشرف يعرفه';

  @override
  String get delegateMsgWrongPhoneTitle => 'رقم الموبايل غلط';

  @override
  String get delegateMsgWrongPhoneBody =>
      'رقم الموبايل ده مش متسجل عليك. كلّم المشرف بتاعك يتأكد من رقمك.';

  @override
  String get delegateMsgWrongNationalIdTitle => 'رقم البطاقة غلط';

  @override
  String get delegateMsgWrongNationalIdBody =>
      'رقم البطاقة اللي كتبته غلط. كلّم المشرف بتاعك يتأكد منه.';

  @override
  String get delegateMsgTooManyAttemptsTitle => 'استنى شوية';

  @override
  String get delegateMsgTooManyAttemptsBody =>
      'جرّبت كذا مرة غلط، فالدخول اتقفل شوية علشان حماية حسابك. جرّب تاني بعد 15 دقيقة';

  @override
  String get delegateMsgNoInternetTitle => 'مفيش نت';

  @override
  String get delegateMsgNoInternetBody =>
      'الدخول محتاج نت. شغّل البيانات أو الواي فاي وجرّب تاني';

  @override
  String get delegateMsgServerDownTitle => 'فيه مشكلة عندنا';

  @override
  String get delegateMsgServerDownBody => 'المشكلة مش منك. جرّب تاني بعد دقيقة';

  @override
  String get delegateMsgSlowNetworkTitle => 'النت بطيء';

  @override
  String get delegateMsgSlowNetworkBody => 'استنى ثواني وجرّب تاني';

  @override
  String get delegateMsgPendingReviewTitle => 'حسابك لسه بيتراجع';

  @override
  String get delegateMsgPendingReviewBody =>
      'الشركة ضافتك، والإدارة لسه بتراجع ورقك. هيوصلك إشعار أول ما يتفعّل';

  @override
  String get delegateMsgSuspendedTitle => 'حسابك موقوف';

  @override
  String get delegateMsgSuspendedBody =>
      'الإدارة وقفت حسابك. كلّم المشرف بتاعك يعرّفك السبب';

  @override
  String get delegateMsgSubscriptionExpiredTitle => 'اشتراك شركتك خلص';

  @override
  String get delegateMsgSubscriptionExpiredBody =>
      'حسابك مش موقوف بسببك. الشركة محتاجة تجدد الاشتراك، وأول ما تدفع هتقدر تدخل على طول';

  @override
  String get delegateMsgBillingCycleTitle => 'حسابك مستني تجديد';

  @override
  String get delegateMsgBillingCycleBody =>
      'السلسلة بدأت فترة جديدة، والشركة لازم تجدد لك. كلّم المشرف';

  @override
  String get delegateMsgRejectedTitle => 'طلب تسجيلك اترفض';

  @override
  String get delegateMsgRejectedBody =>
      'الإدارة رفضت الطلب. المشرف يقدر يعرّفك السبب ويقدّم تاني';

  @override
  String get delegateMsgAccountStoppedTitle => 'حسابك واقف';

  @override
  String get delegateMsgAccountStoppedBody =>
      'حسابك مش شغال دلوقتي. كلّم المشرف بتاعك يعرّفك السبب';

  @override
  String get delegateMsgRemovedTitle => 'حسابك اتشال من الشركة';

  @override
  String get delegateMsgRemovedBody =>
      'الإدارة شالت حسابك من كل السلاسل، فالجلسة اتقفلت. لو ده غلط، كلّم المشرف.';

  @override
  String get delegateMsgSignInAgainTitle => 'محتاج تدخل تاني';

  @override
  String get delegateMsgSignInAgainBody =>
      'فيه تحديث في النظام. ادخل بنفس رقم الموبايل والرقم القومي';

  @override
  String get delegateMsgIdCardChangedBody =>
      'بطاقتك اتغيرت ومستنية مراجعة الإدارة. هتقدر تدخل أول ما تتراجع.';

  @override
  String get delegateMsgDeviceUnreadableTitle => 'فيه مشكلة في الموبايل';

  @override
  String get delegateMsgDeviceUnreadableBody =>
      'اقفل التطبيق خالص وافتحه تاني. لو فضلت، كلّم الدعم';

  @override
  String get delegateMsgNotAllowedTitle => 'مش قادرين نفتح ده';

  @override
  String get delegateMsgNotAllowedBody =>
      'ممكن حسابك اتغير. اخرج وادخل تاني، ولو فضلت كلّم الدعم';

  @override
  String get delegateMsgUnexpectedTitle => 'حصلت مشكلة';

  @override
  String delegateMsgUnexpectedBody(String code) {
    return 'جرّب تاني. لو فضلت، كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get delegateMsgActionRetry => 'جرّب تاني';

  @override
  String get delegateMsgActionContactSupervisor => 'كلّم المشرف';

  @override
  String get delegateMsgActionContactSupport => 'كلّم الدعم';

  @override
  String get delegateMsgActionSignInAgain => 'ادخل تاني';

  @override
  String get delegateMsgActionOk => 'تمام';

  @override
  String get delegateMsgPhotoUploadFailedTitle => 'الصور ماتحفظتش';

  @override
  String delegateMsgPhotoUploadFailedBody(String code) {
    return 'مقدرناش نحفظها على الموبايل. اتأكد إن فيه مساحة وجرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String photosNotSaved(int count, String code) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صور ماتحفظتش',
      one: 'صورة ماتحفظتش',
    );
    return '$_temp0، ولسه قدامك. اتأكد إن فيه مساحة وجرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get delegateMsgLocationOffTitle => 'الموقع مقفول';

  @override
  String get delegateMsgLocationOffBody =>
      'شغّل «الموقع» من الموبايل علشان نعرف إنك في الفرع';

  @override
  String get delegateMsgLocationDeniedTitle => 'التطبيق مش مسموحله بالموقع';

  @override
  String get delegateMsgLocationDeniedBody =>
      'ادخل الإعدادات ← تسهيل ← الموقع، واختار «دايماً» أو «وقت الاستخدام»';

  @override
  String get delegateMsgFakeLocationTitle => 'فيه برنامج بيغيّر موقعك';

  @override
  String get delegateMsgFakeLocationBody =>
      'لقينا برنامج على الموبايل بيغيّر الموقع، فالحضور ماتسجلش. اقفله أو امسحه وجرّب تاني. (المحاولة اتسجلت عند الإدارة)';

  @override
  String delegateMsgActiveElsewhereTitle(String branch) {
    return 'إنت لسه حاضر في $branch';
  }

  @override
  String delegateMsgActiveElsewhereBody(String branch) {
    return 'اعمل انصراف من $branch الأول، وبعدين حضور هنا';
  }

  @override
  String get delegateMsgSameBranchTodayTitle => 'حضرت هنا النهارده';

  @override
  String get delegateMsgSameBranchTodayBody =>
      'مينفعش تسجل في نفس الفرع مرتين في اليوم. لو ده غلط، كلّم المشرف';

  @override
  String get delegateMsgAlreadyCheckedInTitle => 'إنت حاضر بالفعل';

  @override
  String get delegateMsgAlreadyCheckedInBody =>
      'حضورك في الفرع ده متسجل، والجلسة لسه شغالة';

  @override
  String get delegateMsgNotBranchCodeTitle => 'الكود ده مش كود فرع';

  @override
  String get delegateMsgNotBranchCodeBody =>
      'امسح الكود المتعلّق في الفرع بتاعك';

  @override
  String get delegateMsgBranchLocationMissingTitle => 'مكان الفرع مش متسجل';

  @override
  String delegateMsgBranchLocationMissingBody(String branch) {
    return 'مكان $branch ناقص عندنا، فمش هنقدر نسجّل حضورك. كلّم المشرف يسجلك';
  }

  @override
  String get delegateMsgOfflineBranchUnknownTitle =>
      'مكان الفرع مش متحفظ على الموبايل';

  @override
  String get delegateMsgOfflineBranchUnknownBody =>
      'مفيش نت، ومكان الفرع ده مش متحفظ على الموبايل. افتح شاشة الحضور مرة وإنت على النت، أو كلّم المشرف يسجلك';

  @override
  String get delegateMsgOfflineOpenSessionTitle =>
      'عندك حضور مفتوح على الموبايل';

  @override
  String get delegateMsgOfflineOpenSessionBody =>
      'فيه حضور متحفظ على الموبايل لسه مفتوح. سجّل انصراف الأول، والاتنين هيتبعتوا لما النت يرجع';

  @override
  String get delegateMsgAttendanceFailedTitle => 'الحضور ماتسجلش';

  @override
  String delegateMsgAttendanceFailedBody(String code) {
    return 'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم المشرف يسجلك. (رقم المشكلة: $code)';
  }

  @override
  String get delegateMsgTaskUpdateFailedTitle => 'التحديث ماتسجلش';

  @override
  String get delegateMsgTaskUpdateFailedBody => 'اتأكد من النت وجرّب تاني';

  @override
  String get delegateMsgDocUploadFailedTitle => 'الصورة ماترفعتش';

  @override
  String get delegateMsgDocUploadFailedBody => 'اتأكد من النت وجرّب تاني';

  @override
  String get delegateMsgDocStorageDeniedTitle => 'مش قادرين نحفظ الصورة';

  @override
  String get delegateMsgDocStorageDeniedBody =>
      'المشكلة عندنا، مش منك. كلّم الدعم';

  @override
  String get delegateMsgActionOpenSettings => 'افتح الإعدادات';

  @override
  String get staffContactPhoneTaken => 'الرقم ده مسجل على حساب تاني.';

  @override
  String get staffContactBadPhone => 'اكتب رقم موبايل مصري صحيح.';

  @override
  String get staffContactStaffOnly => 'تغيير الرقم من هنا للموظفين بس.';

  @override
  String get staffContactNoConnection => 'مفيش اتصال بالسيرفر، جرّب تاني.';

  @override
  String get staffContactUpdateFailed => 'حصل خطأ أثناء التحديث، جرّب تاني.';

  @override
  String get staffEmailLinkSentIfFree =>
      'لو الإيميل ده مش مستعمل في حساب تاني، هيوصلك عليه رابط تأكيد. الإيميل هيتغيّر بعد ما تفتح الرابط.';

  @override
  String get staffSignInAgain =>
      'لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.';

  @override
  String get staffEmailTooManyRequests =>
      'محاولات كتير. استنى شوية وجرّب تاني.';

  @override
  String get staffEmailAlreadyInUse => 'الإيميل ده مستعمل في حساب تاني.';

  @override
  String get staffContactRateLimited => 'محاولات كتير. جرّب تاني بعد ساعة.';

  @override
  String get changePasswordWrongCurrent => 'كلمة السر الحالية غلط.';

  @override
  String get changePasswordTooMany =>
      'محاولات غلط كتير. استنى شوية وجرّب تاني.';

  @override
  String get changePasswordSignInAgain =>
      'لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.';

  @override
  String get changePasswordNoEmail =>
      'الحساب ده مالوش إيميل، فمش هينفع تغيّر كلمة السر من هنا. كلّم الدعم.';

  @override
  String get changePasswordMfaUnsupported =>
      'هذا الحساب مفعّل عليه تحقق بخطوتين بطريقة غير مدعومة في التطبيق. يرجى التواصل مع الدعم الفني.';

  @override
  String get attMsgCheckInOffline =>
      'مفيش اتصال بالإنترنت، الحضور ما اتسجّلش. اتأكد من النت وجرّب تاني.';

  @override
  String get attMsgCheckOutOffline =>
      'مفيش اتصال بالإنترنت، الانصراف ما اتسجّلش. اتأكد من النت وجرّب تاني.';

  @override
  String get attMsgCheckInUnknown =>
      'النت ضعيف ومقدرناش نتأكد إن الحضور اتسجّل. جرّب تاني، ومش هيتسجّل مرتين.';

  @override
  String get attMsgCheckOutUnknown =>
      'النت ضعيف ومقدرناش نتأكد إن الانصراف اتسجّل. جرّب تاني، ومش هيتسجّل مرتين.';

  @override
  String get attMsgAlreadyCheckedOut => 'إنت مسجّل انصراف بالفعل.';

  @override
  String get attMsgOfflineBranchUnknown =>
      'مفيش نت، ومكان الفرع ده مش متحفظ على الموبايل. افتح شاشة الحضور مرة وإنت على نت، أو كلّم المشرف يسجلك.';

  @override
  String get attMsgOfflineOpenSession =>
      'عندك حضور محفوظ على الموبايل لسه مفتوح. سجّل انصراف الأول.';

  @override
  String get attMsgOfflineSyncRetry =>
      'الحضور المحفوظ على الموبايل لسه ماتبعتش، النت ضعيف. هنحاول تاني لوحدنا.';

  @override
  String attMsgOfflineCheckInSaved(String time) {
    return 'الحضور اتحفظ على الموبايل: مفيش نت دلوقتي، فحفظنا حضورك الساعة $time، وهيتبعت أول ما النت يرجع. ماتمسحش التطبيق.';
  }

  @override
  String attMsgOfflineCheckOutSaved(String time) {
    return 'الانصراف اتحفظ على الموبايل: مفيش نت دلوقتي، فحفظنا انصرافك الساعة $time، وهيتبعت أول ما النت يرجع. ماتمسحش التطبيق.';
  }

  @override
  String attMsgOfflineRecordRejected(String reason) {
    return 'حضور اتحفظ من غير نت ماتسجلش: $reason';
  }

  @override
  String get attSrvNotDelegate => 'تسجيل الحضور للمناديب بس.';

  @override
  String get attSrvBadRequest =>
      'البيانات اللي اتبعتت ناقصة. حدّث التطبيق وجرّب تاني.';

  @override
  String get attSrvNoBranch => 'اختار الفرع الأول.';

  @override
  String get attSrvBranchNotFound =>
      'الفرع ده مش موجود. اتأكد من الكود أو كلّم المشرف.';

  @override
  String get attSrvBranchWithoutLocation =>
      'مكان الفرع مش متسجل في النظام. بلّغ المشرف.';

  @override
  String get attSrvBranchOtherChain => 'الفرع ده تبع سلسلة إنت مش فيها.';

  @override
  String get attSrvNotMember => 'إنت مش مسجل في الشركة دي. كلّم المشرف.';

  @override
  String get attSrvNoPosition =>
      'مش قادرين نحدد مكانك. شغّل الـ GPS وجرّب تاني.';

  @override
  String get attSrvOutsideBranch => 'إنت برّه نطاق الفرع.';

  @override
  String attSrvOutsideBranchDistance(String distance, String allowed) {
    return 'إنت برّه نطاق الفرع ($distance متر). المسموح $allowed متر.';
  }

  @override
  String get attSrvOpenSessionSameBranch =>
      'إنت مسجل حضور في الفرع ده بالفعل، والجلسة لسه مفتوحة.';

  @override
  String get attSrvOpenSessionOtherBranch =>
      'عندك حضور مفتوح في فرع تاني. سجّل انصراف الأول.';

  @override
  String get attSrvSameBranchToday =>
      'ماينفعش تسجل حضور في نفس الفرع مرتين في نفس اليوم.';

  @override
  String get attSrvRecordNotFound => 'سجل الحضور مش موجود.';

  @override
  String get attSrvNotOwner => 'سجل الحضور ده مش بتاعك.';

  @override
  String get attSrvAlreadyCheckedOut => 'إنت سجلت انصراف بالفعل.';

  @override
  String get attSrvQrInvalid =>
      'الكود ده مش كود حضور سليم للفرع ده. امسح الكود المطبوع في الفرع.';

  @override
  String get attOldQrCode =>
      'الكود ده قديم ومابقاش شغال. امسح الكود الجديد المتعلّق في الفرع، ولو مش موجود كلّم مشرفك.';

  @override
  String get attSrvQrOld =>
      'الكود ده قديم، والمشرف عمل كود جديد للفرع. امسح الكود المطبوع في الفرع دلوقتي.';

  @override
  String get attSrvQrMissing =>
      'الفرع ده الحضور فيه بالـ QR. امسح الكود المطبوع في الفرع.';

  @override
  String get attSrvGenericFailure => 'تعذّر تسجيل العملية. حاول مرة تانية.';

  @override
  String get attCliAlreadyCheckedInHere =>
      'أنت مسجل حضور بالفعل في هذا الفرع وما زالت الجلسة جارية.';

  @override
  String attCliActiveSessionAt(String branch) {
    return 'لديك تسجيل حضور نشط في فرع $branch. يرجى تسجيل الانصراف أولاً.';
  }

  @override
  String attCliOutsideZone(String distance, String allowed, String action) {
    return 'أنت خارج نطاق الفرع ($distance متر). النطاق المسموح: $allowed متر لـ$action.';
  }

  @override
  String get attCliActionCheckIn => 'تسجيل الحضور';

  @override
  String get attCliActionCheckOut => 'تسجيل الانصراف';

  @override
  String get attCliBranchNotFound =>
      'لم يتم العثور على بيانات الفرع. يرجى التأكد من الرمز.';

  @override
  String attCliBranchCoordsMissing(String branch) {
    return 'بيانات إحداثيات الفرع ($branch) غير مكتملة في النظام. يرجى إبلاغ الإدارة.';
  }

  @override
  String get attCliSameBranchSameDay =>
      'لا يمكن تكرار زيارة نفس الفرع في نفس اليوم';

  @override
  String get attCliCheckInFailed => 'فشل في تسجيل الحضور. حاول مرة أخرى.';

  @override
  String get attCliCheckOutFailed => 'فشل في تسجيل الانصراف. حاول مرة أخرى.';

  @override
  String get attCliCheckInUnexpected => 'حدث خطأ غير متوقع أثناء تسجيل الحضور.';

  @override
  String get attCliCheckOutUnexpected =>
      'حدث خطأ غير متوقع أثناء تسجيل الانصراف.';

  @override
  String get attCliRecordNotFound => 'سجل الحضور غير موجود.';

  @override
  String get attCliTimeout => 'انتهت مهلة الاتصال بالخادم.';

  @override
  String get attCliNoInternet => 'لا يوجد اتصال بالإنترنت (وضع عدم الاتصال)';

  @override
  String get attCliLoadHistoryFailed => 'فشل في تحميل سجل الحضور.';

  @override
  String get attCliOtherBranch => 'آخر';

  @override
  String get hrAttFromYesterdayLine => 'من الأمس';

  @override
  String hrAttFromYesterday(String time) {
    return 'من الأمس $time';
  }

  @override
  String get hrAttExcuseAbsence => 'عذر غياب';

  @override
  String get hrAttLeaveApproved => 'إجازة معتمدة';

  @override
  String get hrAttCheckOutNotRecorded => 'انصراف غير مسجل';

  @override
  String hrAttDurationHm(int hours, int minutes) {
    return '$hours س و$minutes د';
  }

  @override
  String hrAttDurationH(int hours) {
    return '$hours س';
  }

  @override
  String hrAttDurationM(int minutes) {
    return '$minutes د';
  }

  @override
  String get hrAttNoCheckOut => 'لم يسجل انصراف';

  @override
  String hrAttDurationHours(int hours) {
    return '$hours ساعة';
  }

  @override
  String hrAttDurationMinutes(int minutes) {
    return '$minutes دقيقة';
  }

  @override
  String hrAttLoadError(String error) {
    return 'حدث خطأ أثناء تحميل البيانات: $error';
  }

  @override
  String get hrAttReasonFakeGpsApp => 'استخدام تطبيق تزييف الموقع (Fake GPS)';

  @override
  String get hrAttReasonMockLocation =>
      'رصد تزييف موقع (Mock Location / Fake GPS)';

  @override
  String get hrAttReasonVpn => 'رصد اتصال مشبوه عبر VPN/Proxy';

  @override
  String hrAttReasonFarAway(String distance) {
    return 'تسجيل من مسافة بعيدة جداً عن الفرع ($distanceم)';
  }

  @override
  String hrAttReasonOutsideRadius(String distance, int radius) {
    return 'تسجيل خارج نطاق الفرع ($distanceم - الحد المسموح: $radiusم)';
  }

  @override
  String get hrAttReasonUnauthorizedDevice =>
      'محاولة فتح الحساب من هاتف غير مقترن';

  @override
  String hrAttReasonGeofenceBreach(String distance) {
    return 'خروج مؤكد عن نطاق الفرع أثناء الدوام ($distanceم)';
  }

  @override
  String get hrAttReasonOutsideGeofence => 'تسجيل خارج النطاق الجغرافي للفرع';

  @override
  String hrAttReasonInsideClean(String distance) {
    return 'مطابق للنطاق الجغرافي للفرع ($distanceم) وبدون تنبيهات احتيال';
  }

  @override
  String get hrAttReasonClean => 'سليم وبدون تنبيهات احتيال';

  @override
  String get hrAttPickCompanyOrChain =>
      'اختار شركة أو سلسلة من شاشة الأدمن عشان تشوف الحضور.';

  @override
  String get hrAttViewerDenied => 'حسابك مالوش صلاحية يشوف الحضور ده.';

  @override
  String get hrAttViewerCheckFailed =>
      'تعذّر التحقق من حسابك. اتأكد من الإنترنت وجرّب تاني.';

  @override
  String get hrAttAuditLoadError =>
      'تعذّر تحميل تنبيهات الأمان لليوم، فالحضور مش معروض. جرّب تاني.';

  @override
  String get hrAttLeavesLoadError =>
      'تعذّر تحميل الإجازات المعتمدة، فالحضور مش معروض. جرّب تاني.';

  @override
  String hrAttRefreshError(String error) {
    return 'فشل تحديث بيانات الحضور: $error';
  }

  @override
  String get hrAttNoRecordsToExport => 'لا توجد سجلات لتصديرها.';

  @override
  String get hrAttDailyCsvHeader =>
      'اسم المندوب,رقم الهاتف,التاريخ,وقت الحضور,وقت الانصراف,صافي ساعات العمل,الفرع,مؤشر النزاهة (%),حالة النزاهة الرقمية,فحص Fake GPS,فحص الـ VPN,حالة النطاق الجغرافي,المسافة المقدرة بالمتر,حالة الحضور,بيانات الجهاز,معرف الجهاز UUID';

  @override
  String get hrAttNotRecorded => 'لم يسجل';

  @override
  String get hrAttNotCheckedOut => 'لم ينصرف';

  @override
  String get hrAttIntegrityTrusted => 'موثوق بالكامل';

  @override
  String get hrAttIntegrityWarning => 'تنبيه أمني مشبوه';

  @override
  String get hrAttIntegrityViolation => 'مخالفة أمنية خطيرة';

  @override
  String get hrAttFakeGpsDetected => 'تم رصد Fake GPS';

  @override
  String get hrAttClean => 'سليم';

  @override
  String get hrAttVpnDetected => 'تم رصد VPN';

  @override
  String get hrAttNotAvailable => 'غير متوفر';

  @override
  String get hrAttInsideZone => 'داخل النطاق';

  @override
  String get hrAttOutsideZone => 'خارج النطاق';

  @override
  String hrAttMetersShort(String distance) {
    return '$distanceم';
  }

  @override
  String get hrAttAbsent => 'غائب';

  @override
  String get hrAttPresentNow => 'حاضر الآن';

  @override
  String get hrAttDeparted => 'انصرف';

  @override
  String hrAttOnLeaveType(String type) {
    return 'إجازة ($type)';
  }

  @override
  String hrAttDailyShareText(String company, String date) {
    return 'تقرير حضور وانصراف شركة $company ($date)';
  }

  @override
  String get hrAttDailyExported => 'تم تصدير كشف الحضور اليومي بنجاح';

  @override
  String hrAttDailyExportFailed(String error) {
    return 'فشل في تصدير التقرير اليومي: $error';
  }

  @override
  String get hrAttMonthlyPreparing =>
      'جاري تجميع وإعداد التقرير الشهري للشركة...';

  @override
  String get hrAttMonthlyCsvHeader =>
      'اسم المندوب,رقم الهاتف,المسمى الوظيفي,الشهر,أيام الحضور الفعلي,أيام الغياب التقريبية,إجمالي ساعات العمل,متوسط الساعات اليومي,مرات الحضور المعتمد داخل النطاق,مخالفات خارج النطاق,مرات عدم تسجيل الانصراف';

  @override
  String get hrAttDelegatePromoter => 'مندوب / مروج';

  @override
  String hrAttMonthlyShareText(String company, String month) {
    return 'التقرير التجميعي الشهري لشركة $company ($month)';
  }

  @override
  String get hrAttMonthlyExported => 'تم تصدير التقرير الشهري التجميعي بنجاح';

  @override
  String hrAttMonthlyExportFailed(String error) {
    return 'فشل في تصدير التقرير الشهري: $error';
  }

  @override
  String hrAttBadgeViolation(int score) {
    return '$score% مخالفة';
  }

  @override
  String hrAttBadgeViolationTooltip(int score, String reason) {
    return 'مخالفة أمنية خطيرة ($score%): $reason - اضغط لعرض تفاصيل الفحص الأمني';
  }

  @override
  String hrAttBadgeWarning(int score) {
    return '$score% تنبيه';
  }

  @override
  String hrAttBadgeWarningTooltip(int score, String reason) {
    return 'تنبيه أمني مشبوه ($score%): $reason - اضغط لعرض تفاصيل الفحص الأمني';
  }

  @override
  String get hrAttOutsideSafeZone => 'خارج النطاق الآمن';

  @override
  String get hrAttBadgeTrusted => '100% موثوق';

  @override
  String get hrAttBadgeTrustedTooltip =>
      'موثوق بالكامل (100%): لا توجد أي تنبيهات احتيال ومسافة التسجيل أقل من 50م - اضغط لعرض تفاصيل الفحص الأمني';

  @override
  String get hrAttTrustViolationTitle => 'مخالفة أمنية خطيرة (Fake GPS)';

  @override
  String get hrAttTrustViolationSubtitle =>
      'تم رصد محاولة تلاعب أو تزييف بالموقع الجغرافي';

  @override
  String get hrAttTrustWarningTitle => 'تنبيه أمني (سجل مشبوه)';

  @override
  String get hrAttTrustWarningSubtitle =>
      'تم رصد مؤشرات اشتباه أو تسجيل خارج النطاق الآمن';

  @override
  String get hrAttTrustTrustedTitle => 'موثوق بنسبة 100%';

  @override
  String get hrAttTrustTrustedSubtitle =>
      'سجل حضور سليم ومطابق تماماً للنطاق الجغرافي المعتمد';

  @override
  String get hrAttTrustDialogTitle => 'مؤشر النزاهة الرقمية ومكافحة الاحتيال';

  @override
  String hrAttDelegateName(String name) {
    return 'المندوب: $name';
  }

  @override
  String get hrAttSecurityCheckDetails => 'تفاصيل الفحص الأمني لحظة التسجيل';

  @override
  String get hrAttFakeGpsAppsTitle => 'تطبيقات تزييف الموقع (Fake GPS)';

  @override
  String get hrAttFakeGpsDetectedWarn => 'تم رصد Fake GPS / Mock Location ⚠️';

  @override
  String get hrAttFakeGpsClean => 'سليم - لم يُرصد أي تزييف للموقع ✅';

  @override
  String get hrAttVpnTitle => 'برامج إخفاء الهوية والبروكسي (VPN)';

  @override
  String get hrAttVpnDetectedWarn => 'تم رصد استخدام VPN / Proxy ⚠️';

  @override
  String get hrAttVpnClean => 'سليم - اتصال محلي مباشر بدون VPN ✅';

  @override
  String get hrAttDistanceTitle => 'المسافة عن الصيدلية / الفرع';

  @override
  String hrAttDistanceMetersWithZone(String distance, String zone) {
    return '$distance متر ($zone)';
  }

  @override
  String get hrAttPreciseZone => 'نطاق دقيق < 50م';

  @override
  String get hrAttOutsidePreciseZone => 'خارج النطاق الدقيق';

  @override
  String get hrAttNotAvailableF => 'غير متوفرة';

  @override
  String hrAttTargetBranchSubtitle(String branch) {
    return 'الفرع المستهدف: $branch';
  }

  @override
  String get hrAttDeviceUuidTitle => 'معلومات الجهاز ومعرف الـ UUID';

  @override
  String get hrAttUnknown => 'غير معروف';

  @override
  String get hrAttNotRegistered => 'غير مسجل';

  @override
  String get hrAttNetworkTitle => 'بيانات الشبكة وعنوان IP';

  @override
  String get hrAttLocalConnection => 'اتصال محلي معتمد';

  @override
  String hrAttIsp(String isp) {
    return 'مزود الخدمة: $isp';
  }

  @override
  String get hrAttExactCheckInTime => 'توقيت التسجيل الدقيق';

  @override
  String get hrAttNoCheckIn => 'لم يسجل حضور';

  @override
  String get hrAttAntiFraudCenter => 'مركز مكافحة الاحتيال';

  @override
  String get hrAttGeoInsideTitle => 'داخل النطاق الجغرافي المعتمد ✅';

  @override
  String hrAttGeoInsideBody(String distance, int radius) {
    return 'المندوب سجل حضوره على مسافة $distance متراً من نقطة الفرع، ضمن النطاق المسموح ($radius متر).';
  }

  @override
  String get hrAttGeoOutsideTitle => 'خارج النطاق الجغرافي المحدد ⚠️';

  @override
  String hrAttGeoOutsideBody(String distance, int radius) {
    return 'المندوب سجل حضوره على مسافة $distance متراً من الفرع، متجاوزاً النطاق المحدد ($radius متر).';
  }

  @override
  String get hrAttGeoCoordsTitle => 'إحداثيات الموقع مسجلة 📍';

  @override
  String get hrAttGeoCoordsBody =>
      'تم تسجيل إحداثيات GPS بدقة، ولم يتم العثور على إحداثيات مطابقة للفرع لمقارنة المسافة.';

  @override
  String get hrAttGeoNoCoordsTitle => 'لم يتم تسجيل إحداثيات الموقع';

  @override
  String get hrAttGeoNoCoordsCheckedIn =>
      'سجل المندوب الحضور ولكن لم تتوفر إحداثيات GPS لحظة التسجيل.';

  @override
  String get hrAttGeoNotCheckedIn =>
      'لم يقم المندوب بتسجيل الحضور اليوم حتى الآن.';

  @override
  String get hrAttGeoDialogTitle => 'فحص النطاق الجغرافي والموقع';

  @override
  String get hrAttGeoDetails => 'تفاصيل الموقع والنطاق الجغرافي';

  @override
  String get hrAttTargetBranch => 'الفرع المستهدف';

  @override
  String hrAttBranchCoords(String lat, String lng, int radius) {
    return 'إحداثيات الفرع: $lat, $lng\nنصف القطر المعتمد: $radius متر';
  }

  @override
  String get hrAttNoBranchCoords => 'لم يتم العثور على إحداثيات مسجلة للفرع';

  @override
  String get hrAttDelegateLocationTitle => 'موقع المندوب لحظة الحضور';

  @override
  String hrAttDistanceFromBranch(String distance) {
    return 'المسافة المحسوبة عن الفرع: $distance متر';
  }

  @override
  String get hrAttCheckInTimeTitle => 'وقت تسجيل الحضور';

  @override
  String get hrAttDeviceInfo => 'معلومات الجهاز';

  @override
  String hrAttDeviceId(String id) {
    return 'معرف الجهاز: $id';
  }

  @override
  String get hrAttWalkingRoute => 'مسار السير للفرع';

  @override
  String get hrAttViewOnGoogleMaps => 'عرض على Google Maps';

  @override
  String get hrAttTotal => 'إجمالي';

  @override
  String get hrAttNotAttended => 'لم يحضر';

  @override
  String get hrAttSecurityViolations => 'مخالفات أمنية';

  @override
  String get hrAttLeaves => 'إجازات';

  @override
  String get hrAttViolations => 'مخالفات';

  @override
  String get hrAttNoMatchingRecords =>
      'لا توجد سجلات حضور تطابق البحث في هذا اليوم';

  @override
  String get hrAttPickAnotherDate => 'اضغط لاختيار تاريخ آخر';

  @override
  String get hrAttSearchHint => 'بحث باسم المندوب أو الهاتف أو الفرع...';

  @override
  String get hrAttAllChains => 'جميع السلاسل';

  @override
  String get hrAttFilterByChain => 'تصفية حسب السلسلة';

  @override
  String get hrAttAllBranches => 'جميع الفروع';

  @override
  String get hrAttViewTable => 'جدول';

  @override
  String get hrAttViewCards => 'بطاقات';

  @override
  String get hrAttCheckedOutAuto => 'انصرف (تلقائي)';

  @override
  String get hrAttCheckedOutToday => 'انصرف اليوم';

  @override
  String get hrAttStatusNoCheckIn => 'لم يسجل';

  @override
  String get hrAttAutoClosedTooltip =>
      'تم إغلاق الانصراف تلقائياً بعد مرور 11.5 ساعة على بداية الوردية لعدم تسجيل الانصراف يدوياً';

  @override
  String hrAttAutoClosedTooltipWithTime(String time) {
    return 'تم إغلاق الانصراف تلقائياً بعد مرور 11.5 ساعة على بداية الوردية لعدم تسجيل الانصراف يدوياً ($time)';
  }

  @override
  String get hrAttAutoCloseBadge => 'إغلاق تلقائي (11.5 س)';

  @override
  String get hrAttNetHoursLabel => 'صافي الساعات: ';

  @override
  String hrAttCardGeoInside(String distance) {
    return 'نطاق جغرافي سليم (داخل حدود الفرع: $distanceم)';
  }

  @override
  String hrAttCardGeoOutside(String distance) {
    return 'تنبيه: خارج حدود الفرع بمسافة $distanceم';
  }

  @override
  String get hrAttCheckInCoordsRecorded => 'إحداثيات الحضور مسجلة';

  @override
  String get hrAttShowCoordsOnMap => 'عرض الإحداثيات على الخريطة';

  @override
  String get hrAttCallDelegate => 'اتصال بالمندوب';

  @override
  String get hrAttWhatsAppMessage => 'مراسلة عبر واتساب';

  @override
  String get hrAttMonthlyLog => 'السجل الشهري والتفصيلي';

  @override
  String get hrAttColStatus => 'الحالة';

  @override
  String get hrAttColTimes => 'الحضور • الانصراف • الساعات';

  @override
  String get hrAttColGeofence => 'النطاق الجغرافي';

  @override
  String get hrAttColActions => 'الإجراءات';

  @override
  String get hrAttGeoDetailsTooltip =>
      'انقر للاطلاع على تفاصيل النطاق الجغرافي والخريطة';

  @override
  String hrAttInsideZoneDist(String distance) {
    return 'داخل النطاق ($distanceم)';
  }

  @override
  String hrAttOutsideZoneDist(String distance) {
    return 'خارج النطاق ($distanceم)';
  }

  @override
  String get hrAttLocationRecorded => 'موقع مسجل 📍';

  @override
  String get hrAttPhoneCall => 'اتصال هاتفي';

  @override
  String get hrAttWhatsAppChat => 'محادثة واتساب';

  @override
  String hrAttCheckInTimeTooltip(String time) {
    return 'وقت الحضور: $time';
  }

  @override
  String hrAttCheckOutTimeTooltip(String time) {
    return 'وقت الانصراف: $time';
  }

  @override
  String get hrAttNoCheckOutYet => 'لم يسجل انصراف بعد';

  @override
  String get hrAttAutoBadge => 'تلقائي (11.5 س)';

  @override
  String hrAttNetWorkingHours(String duration) {
    return 'صافي ساعات العمل: $duration';
  }

  @override
  String hrAttTotalWorkingHours(String duration) {
    return 'إجمالي ساعات العمل: $duration';
  }

  @override
  String get hrAttExportOptions => 'خيارات تصدير Excel';

  @override
  String get hrAttDailySheet => 'كشف يومي';

  @override
  String get hrAttMonthlyReport => 'تقرير شهري';

  @override
  String get hrAttScreenTitle => 'سجل الحضور والانصراف';

  @override
  String get hrAttAdjustmentsLogTooltip => 'سجل تعديلات الحضور والانصراف';

  @override
  String get hrAttManualTitle => 'إضافة حضور يدوي';

  @override
  String get hrAttManualSave => 'إضافة الحضور';

  @override
  String get hrAttManualDay => 'اليوم';

  @override
  String get hrAttManualCheckIn => 'وقت الحضور';

  @override
  String get hrAttManualCheckOut => 'وقت الانصراف';

  @override
  String get hrAttManualNoBranch => 'بدون فرع';

  @override
  String get hrAttManualNotes => 'ملاحظة (اختياري)';

  @override
  String get hrAttManualPickTime => 'اختر الوقت';

  @override
  String get hrAttManualHint =>
      'الأوقات بالتوقيت المحلي للشركة. تُحسب الجلسة حضورًا عاديًا في الرواتب، وتظهر بعلامة «يدوي» مع السبب. إذا كان للمندوب حضور في هذا اليوم، فعدّل الجلسة الموجودة بدلًا من إضافة جلسة جديدة. الحضور اليدوي لليوم الحالي يمنع المندوب من تسجيل حضور آخر في الفرع نفسه اليوم.';

  @override
  String get hrAttManualNeedDate => 'اختر اليوم';

  @override
  String get hrAttManualNeedTimes => 'اختر وقت الحضور ووقت الانصراف';

  @override
  String get hrAttManualOutBeforeIn =>
      'يجب أن يكون وقت الانصراف بعد وقت الحضور';

  @override
  String get hrAttManualFuture => 'لا يمكن إضافة حضور لوقت لم يأتِ بعد';

  @override
  String get hrAttManualNeedReason => 'اختر السبب';

  @override
  String get hrAttManualAdded => 'تمت إضافة الحضور اليدوي';

  @override
  String get hrAttManualFailed => 'تعذّرت إضافة الحضور. حاول مرة أخرى.';

  @override
  String get hrAttManualLabel => 'يدوي';

  @override
  String get hrAttManualReasonNewDevice => 'جهاز جديد بانتظار الموافقة';

  @override
  String get hrAttManualReasonAppProblem => 'مشكلة في التطبيق أو الهاتف';

  @override
  String get hrAttManualReasonOffsite => 'عمل خارج الفرع بتكليف';

  @override
  String get hrAttManualReasonOther => 'سبب آخر';

  @override
  String get hrAttManualAddedByHr => 'حضور أضافه قسم الموارد البشرية يدويًا';

  @override
  String hrAttManualAddedByHrReason(String reason) {
    return 'حضور أضافه قسم الموارد البشرية: $reason';
  }

  @override
  String get hrDetailMissingCheckOut => 'انصراف غير مسجل';

  @override
  String get hrDetailWorkingNow => 'قيد العمل الآن';

  @override
  String get hrDetailNotRecorded => 'غير مسجل';

  @override
  String hrDetailDurationHm(int hours, int minutes) {
    return '$hours س و$minutes د';
  }

  @override
  String hrDetailDurationHours(int hours) {
    return '$hours ساعة';
  }

  @override
  String hrDetailDurationMinutes(int minutes) {
    return '$minutes دقيقة';
  }

  @override
  String hrDetailDiffHours(int hours) {
    return '$hours س ';
  }

  @override
  String get hrDetailDelegateNotFound => 'المندوب غير موجود';

  @override
  String get hrDetailDelegateNotFoundMessage =>
      'لا يوجد مندوب بهذا الرابط في شركتك.';

  @override
  String get hrDetailIssueDeviceUntrusted =>
      'ساعة الهاتف غير موثوقة (أُعيد تشغيله أو تغيّرت ساعته)';

  @override
  String get hrDetailIssueNoCapturedTime => 'لم يُرسل الهاتف وقت التسجيل';

  @override
  String get hrDetailIssueInFuture => 'وقت الهاتف كان في المستقبل';

  @override
  String get hrDetailIssueTooOld => 'وصل التسجيل بعد أكثر من 24 ساعة';

  @override
  String get hrDetailIssueBeforeLastSync => 'وقت الهاتف أقدم من آخر مزامنة له';

  @override
  String get hrDetailIssueBeforeLastSession =>
      'وقت التسجيل يسبق تسجيلًا سابقًا له';

  @override
  String get hrDetailBasisAdjusted => 'وكان الوقت المعتمد';

  @override
  String get hrDetailBasis => 'والوقت المعتمد';

  @override
  String hrDetailOfflineTrustedLine(String what, String basis) {
    return '$what: سُجّل على الهاتف بدون إنترنت وأُرسل لاحقًا، $basis هو وقت التسجيل على الهاتف.';
  }

  @override
  String hrDetailOfflineUntrustedLine(
    String what,
    String reason,
    String basis,
  ) {
    return '$what: سُجّل على الهاتف بدون إنترنت، ووقت الهاتف غير مؤكد$reason، $basis هو وقت وصوله إلى الخادم.';
  }

  @override
  String hrDetailOfflineReason(String why) {
    return ' (السبب: $why)';
  }

  @override
  String get hrDetailCheckInWord => 'الحضور';

  @override
  String get hrDetailCheckOutWord => 'الانصراف';

  @override
  String get hrDetailOfflineAdjusted =>
      'ثم عدّل الـ HR الوقت، والوقت المعتمد الآن هو تعديل الـ HR.';

  @override
  String get hrDetailOfflineCanEdit => 'يمكنك تعديل الوقت.';

  @override
  String get hrDetailQrNoneOnQrBranch =>
      'لا يحتوي السجل على قراءة QR، والفرع لديه QR.';

  @override
  String get hrDetailQrNoneOfflineQrMode =>
      'سُجّل بدون إنترنت بدون قراءة QR، والحضور في هذه السلسلة بالـ QR.';

  @override
  String get hrDetailQrSignedStale =>
      'سُجّل بدون إنترنت برمز QR مُسح قبل أن يُصدر للفرع رمز جديد.';

  @override
  String get hrDetailQrOldOffline => 'سُجّل بدون إنترنت برمز QR قديم.';

  @override
  String get hrDetailQrInvalidOffline =>
      'سُجّل بدون إنترنت برمز QR غير صالح لهذا الفرع.';

  @override
  String get hrDetailQrUnknown => 'قيمة QR غير معروفة.';

  @override
  String get hrDetailOfflineBoth => 'حضور وانصراف بدون إنترنت';

  @override
  String get hrDetailOfflineIn => 'حضور بدون إنترنت';

  @override
  String get hrDetailOfflineOut => 'انصراف بدون إنترنت';

  @override
  String hrDetailTimeUnconfirmed(String what) {
    return '$what (الوقت غير مؤكد)';
  }

  @override
  String hrDetailMetersSuffix(int meters) {
    return ' ($meters م)';
  }

  @override
  String hrDetailOutsideCheckOut(String meters) {
    return 'انصراف من برّه الفرع$meters';
  }

  @override
  String get hrDetailOutsideCheckOutTooltip =>
      'السيرفر حسب مكان الانصراف بعيد عن الفرع أكتر من النطاق + 50 م';

  @override
  String get hrDetailQrReview => 'QR للمراجعة';

  @override
  String get hrDetailErrPermission =>
      'ليس لديك صلاحية لعرض سجل حضور هذا المندوب.';

  @override
  String get hrDetailErrNetwork =>
      'تعذر الاتصال بالخادم. تحقق من الاتصال بالإنترنت ثم أعد المحاولة.';

  @override
  String get hrDetailErrGeneric =>
      'حدث خطأ أثناء تحميل سجل الحضور. يرجى المحاولة مرة أخرى.';

  @override
  String hrDetailTotalHours(int hours, int minutes) {
    return '$hours ساعة و$minutes دقيقة';
  }

  @override
  String hrDetailAvgPerDay(String avg) {
    return '$avg ساعة/يوم';
  }

  @override
  String hrDetailTotalHoursShort(int hours, int minutes) {
    return '$hoursس $minutesد';
  }

  @override
  String hrDetailAvgPerDayShort(String avg) {
    return '$avg س/يوم';
  }

  @override
  String get hrDetailNoRecordsToExport =>
      'لا توجد سجلات حضور لتصديرها في هذا الشهر';

  @override
  String hrDetailCsvFileName(String name, String month) {
    return 'تقرير_حضور_${name}_$month.csv';
  }

  @override
  String get hrDetailCsvTitle => 'تقرير الحضور والانصراف التفصيلي';

  @override
  String get hrDetailCsvDelegate => 'المندوب:';

  @override
  String get hrDetailCsvPhone => 'الهاتف:';

  @override
  String get hrDetailCsvNationalId => 'الرقم القومي:';

  @override
  String get hrDetailCsvMonth => 'الشهر:';

  @override
  String get hrDetailCsvPresentDays => 'أيام الحضور:';

  @override
  String get hrDetailCsvTotalHours => 'إجمالي ساعات العمل:';

  @override
  String get hrDetailCsvAvgHours => 'متوسط ساعات العمل اليومي:';

  @override
  String get hrDetailCsvHeader =>
      'التاريخ,اليوم,الفرع,وقت الحضور,وقت الانصراف,ساعات العمل,الحالة,الجهاز المستخدم,المسافة من الفرع';

  @override
  String hrDetailAutoClosedSuffix(String time) {
    return '$time (إغلاق تلقائي)';
  }

  @override
  String get hrDetailNoCheckOut => 'لم يسجل انصراف';

  @override
  String get hrDetailStatusCompletedAuto => 'مكتمل (تلقائي)';

  @override
  String get hrDetailStatusCompleted => 'مكتمل';

  @override
  String get hrDetailStatusPresentNow => 'حاضر الآن';

  @override
  String get hrDetailStatusIncomplete => 'غير مكتمل';

  @override
  String hrDetailDistance(int meters, String zone) {
    return '$meters م ($zone)';
  }

  @override
  String get hrDetailInsideRange => 'داخل النطاق';

  @override
  String get hrDetailOutsideRange => 'خارج النطاق';

  @override
  String hrDetailCsvShareText(String name, String month) {
    return 'تقرير حضور $name لشهر $month';
  }

  @override
  String hrDetailExportSuccess(String fileName) {
    return 'تم تصدير التقرير الشهري بنجاح: $fileName';
  }

  @override
  String get hrDetailAdjustSuccess =>
      'تم تعديل توقيت جلسة الحضور بنجاح وتسجيل العملية في سجل التدقيق.';

  @override
  String get hrDetailLoadErrorTitle => 'تعذر تحميل سجل الحضور';

  @override
  String get hrDetailTitleWide => 'سجل الحضور والانصراف التفصيلي';

  @override
  String get hrDetailTitleNarrow => 'سجل حضور المندوب';

  @override
  String get hrDetailAdminEditsLog => 'سجل التعديلات الإدارية';

  @override
  String get hrDetailExportCsvTooltip => 'تصدير التقرير الشهري (CSV)';

  @override
  String get hrDetailAttendanceEdits => 'سجل تعديلات الحضور';

  @override
  String get hrDetailExportMonthly => 'تصدير التقرير الشهري';

  @override
  String get hrDetailCallDelegate => 'اتصال هاتفي بالمندوب';

  @override
  String get hrDetailWhatsApp => 'مراسلة عبر واتساب';

  @override
  String get hrDetailRoleDelegatePromoter => 'مندوب / مروج';

  @override
  String get hrDetailKpiPresentDays => 'أيام الحضور';

  @override
  String hrDetailDaysCount(int count) {
    return '$count يوم';
  }

  @override
  String get hrDetailKpiThisMonth => 'خلال هذا الشهر';

  @override
  String get hrDetailKpiCheckOuts => 'مرات الانصراف';

  @override
  String hrDetailTimesCount(int count) {
    return '$count مرة';
  }

  @override
  String get hrDetailKpiCompletedSessions => 'جلسات مكتملة';

  @override
  String get hrDetailKpiTotalHours => 'إجمالي الساعات';

  @override
  String get hrDetailKpiActualWork => 'وقت العمل الفعلي';

  @override
  String get hrDetailKpiAvgHours => 'متوسط الساعات';

  @override
  String get hrDetailKpiPerWorkDay => 'لكل يوم عمل';

  @override
  String get hrDetailKpiVisitedBranches => 'الفروع المزارة';

  @override
  String hrDetailBranchesCount(int count) {
    return '$count فرع';
  }

  @override
  String get hrDetailNoBranches => 'لا فروع';

  @override
  String hrDetailVisitedBranchesCount(int count) {
    return 'الفروع المزارة ($count)';
  }

  @override
  String hrDetailAllBranchesCount(int count) {
    return 'جميع الفروع ($count)';
  }

  @override
  String hrDetailNoRecordsForMonth(String month) {
    return 'لا توجد سجلات حضور مسجلة لهذا المندوب في شهر $month';
  }

  @override
  String get hrDetailNoRecordsHint =>
      'يمكنك التنقل للأشهر السابقة أو التالية باستخدام أزرار التنقل أعلاه.';

  @override
  String get hrDetailEditSessionTime => 'تعديل توقيت الجلسة';

  @override
  String get hrDetailViewSessionDetails => 'عرض تفاصيل الجلسة';

  @override
  String get hrDetailCheckOutAuto => 'الانصراف (تلقائي)';

  @override
  String get hrDetailWorkDuration => 'مدة العمل';

  @override
  String get hrDetailColDateDay => 'التاريخ واليوم';

  @override
  String get hrDetailColStatus => 'الحالة';

  @override
  String get hrDetailColActions => 'الإجراءات';

  @override
  String get hrDetailAutoClosedTooltip =>
      'تم إغلاق الانصراف تلقائياً بعد مرور 11.5 ساعة على بداية الوردية لعدم تسجيل الانصراف يدوياً';

  @override
  String get hrDetailAutoBadge => 'تلقائي (11.5 س)';

  @override
  String get hrDetailStatusMissingZero => 'انصراف غير مسجل (صفر ساعات)';

  @override
  String get hrDetailStatusCheckedOut => 'مكتمل الانصراف';

  @override
  String get hrDetailStatusIncompleteNoCheckOut => 'غير مكتمل - لم يسجل انصراف';

  @override
  String get hrDetailAdjustedByAdmin => 'مُعدّل إدارياً';

  @override
  String get hrDetailReasonForgot => 'نسيان تسجيل الانصراف من قِبل المندوب';

  @override
  String get hrDetailReasonPhone => 'عطل في هاتف المندوب أو نفاد البطارية';

  @override
  String get hrDetailReasonTech => 'مشكلة تقنية في تطبيق المندوب أو الاتصال';

  @override
  String get hrDetailReasonDirective =>
      'توجيه إداري بتمديد أو تعديل فترة العمل';

  @override
  String get hrDetailReasonPriorPermission =>
      'إذن مسبق وموافق عليه من المشرف الميداني';

  @override
  String get hrDetailReasonCorrection =>
      'تصحيح توقيت الحضور (حضور مبكر/متأخر معتمد)';

  @override
  String get hrDetailReasonOther => 'أخرى (يرجى التوضيح في الملاحظات الإدارية)';

  @override
  String get hrDetailAm => 'ص';

  @override
  String get hrDetailPm => 'م';

  @override
  String get hrDetailNoTimeChange => 'لم تقم بتغيير وقت الحضور أو الانصراف.';

  @override
  String get hrDetailNotesRequiredForOther =>
      'يرجى كتابة الملاحظات الإدارية عند اختيار سبب أخرى.';

  @override
  String hrDetailSaveError(String error) {
    return 'حدث خطأ أثناء حفظ التعديل: $error';
  }

  @override
  String get hrDetailNoDurationChange => 'بدون تغيير في المدة';

  @override
  String get hrDetailEditDialogTitle => 'تعديل توقيت جلسة الحضور';

  @override
  String get hrDetailBranchPrefix => 'الفرع: ';

  @override
  String get hrDetailSetTimes => 'ضبط الأوقات';

  @override
  String get hrDetailWithoutCheckOut => 'بدون انصراف';

  @override
  String get hrDetailCheckInTime => 'وقت الحضور';

  @override
  String get hrDetailCheckOutTime => 'وقت الانصراف';

  @override
  String get hrDetailTapToEdit => 'انقر للتعديل';

  @override
  String get hrDetailEnableFromSwitch => 'تفعيل من المفتاح';

  @override
  String get hrDetailCheckOutBeforeCheckIn =>
      'تنبيه: وقت الانصراف يجب أن يكون بعد وقت الحضور!';

  @override
  String get hrDetailNewDuration => 'المدة الجديدة: ';

  @override
  String hrDetailDiffFromPrevious(String diff, String previous) {
    return 'الفارق عن السابق: $diff (سابقاً: $previous)';
  }

  @override
  String get hrDetailReasonLabel => 'سبب التعديل الإداري (إلزامي للتدقيق):';

  @override
  String get hrDetailSelectReason => 'تحديد سبب التعديل';

  @override
  String get hrDetailNotesLabel => 'ملاحظات إضافية (اختياري):';

  @override
  String get hrDetailNotesHint =>
      'أدخل أي تفاصيل إدارية توضيحية لتسجيلها في ملف التدقيق...';

  @override
  String get hrDetailSaving => 'جارٍ الحفظ...';

  @override
  String get hrDetailSaveEdit => 'حفظ التعديل';

  @override
  String get hrDetailNoCheckOutRecorded => 'لم يتم تسجيل انصراف';

  @override
  String get hrDetailSessionDetailsTitle => 'تفاصيل جلسة الحضور';

  @override
  String get hrDetailAutoClosedTitle =>
      'تم إغلاق الانصراف تلقائياً (نظام الـ 11.5 ساعة)';

  @override
  String get hrDetailAutoClosedBody =>
      'تم إغلاق الجلسة تلقائياً لاكتمال مدة الوردية (11.5 ساعة) دون تسجيل انصراف يدوي من المندوب.';

  @override
  String get hrDetailAdjustedTitle => 'تم تعديل هذه الجلسة إدارياً';

  @override
  String hrDetailAdjustedBy(String name) {
    return 'المسؤول: $name';
  }

  @override
  String get hrDetailHrManagement => 'إدارة الموارد البشرية';

  @override
  String hrDetailAdjustReason(String reason) {
    return 'السبب: $reason';
  }

  @override
  String hrDetailAdjustDate(String date) {
    return 'تاريخ التعديل: $date';
  }

  @override
  String get hrDetailExactCheckInTime => 'وقت الحضور الدقيق';

  @override
  String get hrDetailCheckInCoords => 'إحداثيات الحضور';

  @override
  String get hrDetailCheckInDevice => 'جهاز الحضور';

  @override
  String get hrDetailExactCheckOutTime => 'وقت الانصراف الدقيق';

  @override
  String get hrDetailCheckOutCoords => 'إحداثيات الانصراف';

  @override
  String get hrDetailCheckOutDevice => 'جهاز الانصراف';

  @override
  String get hrDetailTotalWorkDuration => 'إجمالي مدة العمل';

  @override
  String get hrDetailDistanceFromBranch => 'المسافة من الفرع';

  @override
  String hrDetailDistanceMetersValue(int meters, String zone) {
    return '$meters متر ($zone)';
  }

  @override
  String get hrDetailInsideGeofence => 'داخل النطاق الجغرافي';

  @override
  String get hrDetailOutsideGeofence => 'خارج النطاق الجغرافي';

  @override
  String get hrDetailEditTime => 'تعديل التوقيت';

  @override
  String get hrLeaveBalanceSheetTitle => 'إدارة رصيد الإجازات السنوية للمناديب';

  @override
  String get hrLeaveBalanceSheetSubtitle =>
      'تفعيل أو إيقاف رصيد الإجازات السنوية (21 يوم) للمناديب الجدد وفترة التجربة';

  @override
  String get hrLeaveNoDelegates => 'لا يوجد مناديب مسجلين في الشركة';

  @override
  String hrLeaveAnnualEnabled(int days) {
    return 'رصيد سنوي مفعّل ($days يوم)';
  }

  @override
  String get hrLeaveWeeklyOnly => 'إجازات أسبوعية فقط (فترة تجربة)';

  @override
  String hrLeaveSaveFailed(String error) {
    return 'فشل حفظ التعديل: $error';
  }

  @override
  String get hrLeaveManageBalances => 'إدارة الأرصدة';

  @override
  String get hrLeaveManageTooltip => 'إدارة إجازات وأرصدة المناديب';

  @override
  String get hrLeaveTitle => 'الإجازات';

  @override
  String get hrLeaveRecord => 'تسجيل';

  @override
  String get hrLeaveKpiTotal => 'إجمالي الطلبات';

  @override
  String get hrLeaveKpiTotalSub => 'طلبات مسجلة';

  @override
  String get hrLeaveKpiPendingSub => 'تحتاج إجراء من الإدارة';

  @override
  String get hrLeaveKpiApproved => 'الإجازات المعتمدة';

  @override
  String get hrLeaveKpiApprovedSub => 'إجازات مقبولة';

  @override
  String get hrLeaveKpiRejected => 'الطلبات المرفوضة';

  @override
  String get hrLeaveKpiRejectedSub => 'تم رفض الإجازة';

  @override
  String get hrLeaveSearchHint => 'بحث باسم المندوب أو رقم الهاتف أو العذر...';

  @override
  String hrLeaveTabPending(int count) {
    return 'قيد المراجعة ($count)';
  }

  @override
  String hrLeaveTabApproved(int count) {
    return 'المعتمدة ($count)';
  }

  @override
  String hrLeaveTabRejected(int count) {
    return 'المرفوضة ($count)';
  }

  @override
  String hrLeaveTabAll(int count) {
    return 'الكل ($count)';
  }

  @override
  String get hrLeaveRecordLeave => 'تسجيل إجازة';

  @override
  String get hrLeaveNoSearchResults => 'لا توجد نتائج مطابقة لبحثك';

  @override
  String get hrLeaveEmptyTab => 'لا توجد طلبات إجازات في هذا التبويب';

  @override
  String hrLeaveTimeRange(String date, String from, String to) {
    return '$date ($from إلى $to)';
  }

  @override
  String hrLeaveDateHours(String date, String hours) {
    return '$date ($hours ساعة)';
  }

  @override
  String hrLeaveDateRange(String from, String to) {
    return '$from إلى $to';
  }

  @override
  String get hrLeaveStatusApproved => 'معتمد';

  @override
  String get hrLeaveExcuseAbsence => 'عذر غياب';

  @override
  String hrLeaveHours(String hours) {
    return '$hours ساعة';
  }

  @override
  String hrLeaveDays(int days) {
    return '$days يوم';
  }

  @override
  String hrLeaveReasonLine(String reason) {
    return 'السبب: $reason';
  }

  @override
  String hrLeaveRejectReasonLine(String reason) {
    return 'سبب الرفض: $reason';
  }

  @override
  String get hrLeaveViewAttachment => 'معاينة المرفق (تقرير / مستند)';

  @override
  String get hrLeaveApprove => 'اعتماد الإجازة';

  @override
  String get hrLeaveCreateTitle => 'تسجيل إجازة / عذر غياب جديد';

  @override
  String get hrLeaveDelegateLabel => 'المندوب:';

  @override
  String get hrLeaveTypeLabel => 'نوع الطلب:';

  @override
  String get hrLeavePeriodDays => 'الفترة بالأيام:';

  @override
  String hrLeaveDurationDay(int days) {
    return 'المدة: $days يوم';
  }

  @override
  String hrLeaveDurationDays(int days) {
    return 'المدة: $days أيام';
  }

  @override
  String get hrLeaveFromDate => 'من تاريخ';

  @override
  String get hrLeaveToDate => 'إلى تاريخ';

  @override
  String get hrLeaveReasonLabel => 'سبب الطلب:';

  @override
  String get hrLeaveReasonHint => 'اكتب السبب باختصار...';

  @override
  String get hrLeaveRecordedApproved => 'تم تسجيل واعتماد الإجازة بنجاح';

  @override
  String get hrLeaveSaveApprove => 'حفظ واعتماد';

  @override
  String hrLeaveOverlapBlocked(String label, String from, String to) {
    return 'لا يمكن الاعتماد: توجد $label معتمدة لنفس المندوب من $from إلى $to.';
  }

  @override
  String get hrLeaveOverlapTitle => 'يوجد طلب آخر على نفس الأيام';

  @override
  String hrLeaveOverlapPending(String label, String from, String to) {
    return 'يوجد طلب $label قيد المراجعة لنفس المندوب من $from إلى $to. هل تريد الاعتماد على أي حال؟';
  }

  @override
  String hrLeaveApprovedSnack(String name) {
    return 'تم اعتماد طلب الإجازة لـ \"$name\" بنجاح';
  }

  @override
  String hrLeaveApproveFailed(String error) {
    return 'فشل في اعتماد الإجازة: $error';
  }

  @override
  String get hrLeaveRejectTitle => 'رفض طلب الإجازة / العذر';

  @override
  String hrLeaveRejectConfirm(String name) {
    return 'هل أنت متأكد من رفض طلب \"$name\"؟';
  }

  @override
  String hrLeaveRejectedSnack(String name) {
    return 'تم رفض طلب إجازة \"$name\"';
  }

  @override
  String hrLeaveRejectFailed(String error) {
    return 'فشل في رفض الطلب: $error';
  }

  @override
  String get hrLeaveAttachmentTitle => 'مرفق الطلب';

  @override
  String get hrLeaveAttachmentLoadFailed => 'فشل في تحميل صورة المرفق';

  @override
  String get hrLeaveAdjNoChange => 'بدون تغيير';

  @override
  String hrLeaveAdjDiffHm(String sign, int hours, int minutes) {
    return '$sign$hours س و$minutes د';
  }

  @override
  String hrLeaveAdjDiffH(String sign, int hours) {
    return '$sign$hours ساعة';
  }

  @override
  String hrLeaveAdjDiffM(String sign, int minutes) {
    return '$sign$minutes دقيقة';
  }

  @override
  String get hrLeaveAdjErrPermission => 'ليس لديك صلاحية لعرض سجل التعديلات.';

  @override
  String get hrLeaveAdjErrNetwork =>
      'تعذر الاتصال بالخادم. تحقق من الاتصال بالإنترنت ثم أعد المحاولة.';

  @override
  String get hrLeaveAdjErrGeneric =>
      'حدث خطأ أثناء تحميل سجل التعديلات. يرجى المحاولة مرة أخرى.';

  @override
  String get hrLeaveAdjNoExport => 'لا توجد سجلات تعديل لتصديرها';

  @override
  String hrLeaveAdjCsvFileName(String date) {
    return 'سجل_تعديلات_الحضور_والانصراف_$date.csv';
  }

  @override
  String get hrLeaveAdjCsvTitle =>
      'سجل التعديلات الإدارية على الحضور والانصراف';

  @override
  String get hrLeaveAdjCsvCompany => 'الشركة:';

  @override
  String get hrLeaveAdjCsvExportDate => 'تاريخ التصدير:';

  @override
  String get hrLeaveAdjCsvTotal => 'إجمالي السجلات المصدرة:';

  @override
  String get hrLeaveAdjCsvHeader =>
      'التاريخ,اسم المندوب,الهاتف,الفرع,الحضور الأصلي,الحضور المعدل,الانصراف الأصلي,الانصراف المعدل,فارق الساعات,سبب التعديل,الملاحظات,المسؤول المنفذ,توقيت التعديل';

  @override
  String get hrLeaveAdjNotRecorded => 'لم يسجل';

  @override
  String hrLeaveAdjExported(String fileName) {
    return 'تم تصدير $fileName بنجاح';
  }

  @override
  String get hrLeaveAdjTitle => 'سجل تعديلات الحضور والانصراف';

  @override
  String get hrLeaveAdjSubtitleFallback => 'إدارة الرقابة الإدارية والامتثال';

  @override
  String get hrLeaveAdjLoadFailed => 'تعذر تحميل سجل التعديلات';

  @override
  String get hrLeaveAdjKpiTotal => 'إجمالي التعديلات';

  @override
  String hrLeaveAdjKpiTotalValue(int count) {
    return '$count واقعة';
  }

  @override
  String get hrLeaveAdjKpiTotalSub => 'مسجلة في النظام';

  @override
  String get hrLeaveAdjKpiMonth => 'تعديلات هذا الشهر';

  @override
  String hrLeaveAdjKpiMonthValue(int count) {
    return '$count تعديل';
  }

  @override
  String get hrLeaveAdjKpiToday => 'تعديلات اليوم';

  @override
  String hrLeaveAdjKpiTodayValue(int count) {
    return '$count اليوم';
  }

  @override
  String get hrLeaveAdjKpiDelegates => 'المناديب المعدل لهم';

  @override
  String hrLeaveAdjKpiDelegatesValue(int count) {
    return '$count مندوب';
  }

  @override
  String get hrLeaveAdjKpiDelegatesSub => 'مستفيد من التعديل';

  @override
  String get hrLeaveAdjPeriodWeek => 'الأسبوع';

  @override
  String get hrLeaveAdjPeriodMonth => 'الشهر';

  @override
  String get hrLeaveAdjSearchHint => 'بحث باسم المندوب أو الهاتف...';

  @override
  String get hrLeaveAdjClearSearch => 'مسح البحث';

  @override
  String hrLeaveAdjDelegateChip(String name) {
    return 'المندوب: $name';
  }

  @override
  String get hrLeaveAdjSelectedDelegate => 'مندوب محدد';

  @override
  String get hrLeaveAdjShowAllDelegates => 'عرض كل المناديب';

  @override
  String get hrLeaveAdjAllReasons => 'جميع الأسباب';

  @override
  String get hrLeaveAdjFilterByReason => 'تصفية حسب السبب';

  @override
  String hrLeaveAdjCount(int count) {
    return 'عدد: $count';
  }

  @override
  String get hrLeaveAdjExportCsv => 'تصدير ملف CSV';

  @override
  String get hrLeaveAdjColDelegateBranch => 'المندوب والفرع';

  @override
  String get hrLeaveAdjColSessionDate => 'تاريخ الجلسة';

  @override
  String get hrLeaveAdjCheckInTime => 'وقت الحضور';

  @override
  String get hrLeaveAdjCheckOutTime => 'وقت الانصراف';

  @override
  String get hrLeaveAdjColHoursDiff => 'فارق الساعات';

  @override
  String get hrLeaveAdjReason => 'سبب التعديل';

  @override
  String get hrLeaveAdjPerformedBy => 'المسؤول المنفذ';

  @override
  String get hrLeaveAdjViewDetails => 'عرض تفاصيل التعديل كاملة';

  @override
  String get hrLeaveAdjNewCheckIn => 'حضور معدل';

  @override
  String get hrLeaveAdjNewCheckOut => 'انصراف معدل';

  @override
  String get hrLeaveAdjEmptyTitle => 'لا توجد تعديلات إدارية مسجلة';

  @override
  String get hrLeaveAdjEmptyBody =>
      'جميع جلسات الحضور والانصراف مسجلة تلقائياً بدون تعديل يدوي، أو لا توجد نتائج تطابق الفلاتر المحددة.';

  @override
  String get hrLeaveAdjDetailsTitle => 'تفاصيل التعديل الإداري';

  @override
  String get hrLeaveAdjSessionDate => 'تاريخ جلسة الحضور';

  @override
  String hrLeaveAdjOrigToNew(String original, String updated) {
    return 'الأصلي: $original ➔ الجديد: $updated';
  }

  @override
  String get hrLeaveAdjWorkDiff => 'فارق مدة العمل';

  @override
  String get hrLeaveAdjNotes => 'ملاحظات إدارية';

  @override
  String get hrLeaveAdjRecordedAt => 'توقيت تسجيل الواقعة';

  @override
  String hrPayLoadError(String error) {
    return 'حدث خطأ في احتساب مسير الرواتب: $error';
  }

  @override
  String get hrPayCsvHeader =>
      'اسم المندوب,رقم الهاتف,المسمى الوظيفي,أيام الحضور,أيام الإجازات المدفوعة,إجازات غير مدفوعة,أيام الغياب,ساعات العمل الفعلية,الساعات المستهدفة,الراتب الأساسي (ج.م),أجر الساعة (ج.م),الاستحقاق الفعلي (ج.م),استقطاع الغياب/العجز (ج.م),خصومات الجزاءات (ج.م),صافي الصرف المستحق (ج.م)';

  @override
  String get hrPayPositionDelegatePromoter => 'مندوب / مروج';

  @override
  String hrPayExportShareText(String company, String month) {
    return 'كشف مسير الرواتب لشركة $company ($month)';
  }

  @override
  String get hrPayExportSuccess => 'تم تصدير كشف مسير الرواتب بنجاح';

  @override
  String hrPayExportFailed(String error) {
    return 'فشل في تصدير مسير الرواتب: $error';
  }

  @override
  String get hrPayPolicySaved =>
      'تم حفظ وتطبيق سياسة الرواتب بنجاح على كافة المناديب';

  @override
  String hrPayPolicySaveFailed(String error) {
    return 'فشل في حفظ سياسة الرواتب: $error';
  }

  @override
  String hrPayDelegateSalaryUpdated(String name) {
    return 'تم تحديث إعدادات الراتب للمندوب $name بنجاح';
  }

  @override
  String hrPaySalarySaveFailed(String error) {
    return 'فشل في حفظ تعديلات الراتب: $error';
  }

  @override
  String get hrPayTitle => 'مسيرات الرواتب الشهرية';

  @override
  String get hrPayPolicyTooltip => 'قواعد وسياسة الرواتب للشركة';

  @override
  String get hrPayExportTooltip => 'تصدير مسير الرواتب إلى Excel';

  @override
  String get hrPayRecalculateTooltip => 'إعادة الاحتساب والتحديث';

  @override
  String get hrPayRulesButton => 'قواعد الرواتب';

  @override
  String get hrPayExportExcel => 'تصدير Excel';

  @override
  String get hrPayTotalPayroll => 'إجمالي الرواتب';

  @override
  String hrPayWorkedHoursSubtitle(int hours, int minutes) {
    return '$hours س و$minutes د عمل';
  }

  @override
  String get hrPayPenaltyDeductions => 'خصومات الجزاءات';

  @override
  String hrPayAbsenceDeductionSubtitle(String amount) {
    return 'استقطاع غياب: $amount';
  }

  @override
  String get hrPayNetPayable => 'صافي المستحق للصرف';

  @override
  String hrPayForDelegatesCount(int count) {
    return 'لـ $count مندوب ومروج';
  }

  @override
  String get hrPaySearchHintEllipsis => 'بحث باسم المندوب أو رقم الهاتف...';

  @override
  String get hrPaySearchHint => 'بحث باسم المندوب أو رقم الهاتف';

  @override
  String get hrPayColLeaves => 'الإجازات';

  @override
  String get hrPayColAbsence => 'الغياب';

  @override
  String get hrPayColWorkHours => 'ساعات العمل';

  @override
  String get hrPayColBaseHourly => 'الأساسي / الساعة';

  @override
  String get hrPayColEarned => 'الاستحقاق';

  @override
  String get hrPayColTotalDeductions => 'إجمالي الخصومات';

  @override
  String get hrPayColNetPayout => 'صافي الصرف';

  @override
  String get hrPayColAction => 'إجراء';

  @override
  String hrPayDaysCount(int count) {
    return '$count يوم';
  }

  @override
  String hrPayOfTargetHours(String hours) {
    return 'من $hours س مطلوب';
  }

  @override
  String hrPayHourlyRateValue(String rate) {
    return '$rate ج.م/س';
  }

  @override
  String hrPayAbsenceShort(String amount) {
    return 'غياب: $amount';
  }

  @override
  String hrPayPenaltyShort(String amount) {
    return ' | جزاء: $amount';
  }

  @override
  String hrPayPenaltiesShort(String amount) {
    return ' | جزاءات: $amount';
  }

  @override
  String get hrPayEditDelegateSalaryTooltip => 'تعديل راتب وساعات المندوب';

  @override
  String get hrPayColBase => 'الأساسي';

  @override
  String get hrPayColDeductions => 'الخصومات';

  @override
  String get hrPayColNet => 'الصافي';

  @override
  String get hrPayClearSearch => 'مسح البحث';

  @override
  String get hrPayDelegatesCount => 'عدد المناديب';

  @override
  String get hrPayTotalEarned => 'إجمالي الاستحقاق';

  @override
  String get hrPayActions => 'الإجراءات';

  @override
  String get hrPayEditSalary => 'تعديل الراتب';

  @override
  String get hrPayViewDetails => 'عرض التفاصيل';

  @override
  String get hrPayNoDataForMonth => 'لا توجد بيانات رواتب لهذا الشهر.';

  @override
  String get hrPayNoSearchResults => 'لا توجد نتائج مطابقة للبحث.';

  @override
  String get hrPayDateMonth => 'التاريخ / الشهر';

  @override
  String get hrPayCurrentShort => 'الحالي';

  @override
  String get hrPayPickMonthTooltip => 'اضغط لاختيار شهر آخر';

  @override
  String get hrPayPolicyTitle => 'قواعد وسياسة الرواتب';

  @override
  String get hrPayPolicySubtitle =>
      'ضبط معايير الورديات واحتساب الساعات للشركة';

  @override
  String get hrPayCalcMethodLabel => 'طريقة احتساب مسير الرواتب:';

  @override
  String get hrPayModeMonthlyLabel =>
      'راتب شهري أساسي مع استقطاع الغياب ونقص الساعات';

  @override
  String get hrPayModeMonthlyDesc =>
      'يُحدد راتب أساسي ثابت، ويُخصم منه ما يعادل ساعات الغياب أو العجز عن ساعات الوردية المحددة لكل موظف';

  @override
  String get hrPayModeHourlyOption =>
      'احتساب بالساعات المنجزة (ساعات العمل × أجر الساعة)';

  @override
  String get hrPayModeHourlyLabel =>
      'احتساب ديناميكي بالساعات المنجزة (ساعات العمل × أجر الساعة)';

  @override
  String get hrPayModeHourlyDesc =>
      'يتقاضى المندوب أجراً مباشراً عن كل ساعة عمل منجزة + الإجازات الرسمية المعتمدة';

  @override
  String get hrPayModeMonthlyShort => 'شهري مع استقطاع';

  @override
  String get hrPayModeHourlyShort => 'بالساعات المنجزة';

  @override
  String get hrPayDailyShiftHours => 'ساعات الوردية اليومية';

  @override
  String get hrPayHoursSuffix => 'ساعات';

  @override
  String get hrPayMonthlyWorkingDays => 'أيام العمل الرسمية بالشهر';

  @override
  String get hrPayDaysSuffix => 'أيام';

  @override
  String get hrPayDefaultBaseSalary => 'الراتب الأساسي الافتراضي';

  @override
  String get hrPayCurrencySuffix => 'ج.م';

  @override
  String get hrPayCustomHourlyRateOptional => 'أجر الساعة المخصص (اختياري)';

  @override
  String get hrPayPerHourSuffix => 'ج.م/س';

  @override
  String get hrPayEffectiveHourlyRateLabel => 'أجر الساعة الفعلي المعتمد:';

  @override
  String hrPayRatePerHour(String rate) {
    return '$rate ج.م / ساعة';
  }

  @override
  String hrPayFullShiftWage(String hours) {
    return 'أجر الوردية الكاملة ($hours ساعات):';
  }

  @override
  String hrPayRatePerDay(String rate) {
    return '$rate ج.م / يوم';
  }

  @override
  String get hrPayMonthlyTargetHoursLabel => 'الساعات المستهدفة للشهر:';

  @override
  String hrPayWorkHoursValue(String hours) {
    return '$hours ساعة عمل';
  }

  @override
  String get hrPayDelegateSalaryTitle =>
      'تعديل معايير الراتب وساعات الوردية الخاصة بالمندوب';

  @override
  String get hrPayDelegateBaseSalary => 'الراتب الأساسي للمندوب';

  @override
  String get hrPayCustomHourlyRate => 'أجر الساعة المخصص';

  @override
  String get hrPayDelegateModeLabel => 'نمط الاحتساب الخاص بهذا المندوب:';

  @override
  String get hrPayWeeklyDayOff => 'يوم الإجازة الأسبوعية:';

  @override
  String get hrPayDayOffFixed => 'يوم ثابت';

  @override
  String get hrPayDayOffFlexible => 'يوم مفتوح';

  @override
  String get hrPayDayOffWeekday => 'يوم الإجازة';

  @override
  String get hrPayDayOffFlexibleHint =>
      'أول يوم المندوب مايحضرش فيه كل أسبوع يتحسب إجازة، وأي يوم زيادة في نفس الأسبوع يتحسب غياب. الأسبوع من السبت للجمعة.';

  @override
  String get hrPayResultingHourlyRate => 'أجر الساعة الناتج:';

  @override
  String hrPayRatePerHourCompact(String rate) {
    return '$rate ج.م/ساعة';
  }

  @override
  String get hrPayClose => 'غلق';

  @override
  String get hrPayCalcRuleSection => 'قاعدة الاحتساب وساعات الوردية';

  @override
  String get hrPayCalcMethodShort => 'طريقة الاحتساب:';

  @override
  String get hrPayDailyShiftHoursColon => 'ساعات الوردية اليومية:';

  @override
  String hrPayHoursPerDay(String hours) {
    return '$hours ساعات / يوم';
  }

  @override
  String get hrPayMonthlyBaseSalaryColon => 'الراتب الأساسي الشهري:';

  @override
  String get hrPayApprovedHourlyRateColon => 'أجر الساعة المعتمد:';

  @override
  String get hrPayFullDayWageColon => 'أجر يوم العمل الكامل:';

  @override
  String get hrPayAttendanceSection => 'تفاصيل الحضور وساعات العمل للشهر';

  @override
  String get hrPayElapsedWorkingDays => 'أيام العمل المنقضية للشهر:';

  @override
  String get hrPayActualAttendanceDays => 'أيام الحضور الفعلي:';

  @override
  String get hrPayPaidLeaveColon => 'إجازات معتمدة (مدفوعة):';

  @override
  String hrPayDaysWithAmount(int days, String amount) {
    return '$days يوم ($amount ج.م)';
  }

  @override
  String get hrPayUnpaidLeaveColon =>
      'إجازات غير مدفوعة (مرضية / طارئة / بدون أجر):';

  @override
  String get hrPayAbsenceDaysColon => 'أيام الغياب:';

  @override
  String get hrPayPayableDaysColon => 'الأيام المستحقة للصرف:';

  @override
  String get hrPayTotalWorkHoursColon => 'إجمالي ساعات العمل الفعلية:';

  @override
  String hrPayHoursWithAmount(String hours, String amount) {
    return '$hours ($amount ج.م)';
  }

  @override
  String hrPayAbsenceDeductionDetail(
    String unpaidPart,
    int days,
    String rate,
    String amount,
  ) {
    return 'استقطاع أيام الغياب$unpaidPart ($days يوم × $rate ج.م): $amount';
  }

  @override
  String get hrPayAndUnpaidLeave => ' والإجازات غير المدفوعة';

  @override
  String hrPayPenaltiesSection(int count) {
    return 'الجزاءات والخصومات ($count)';
  }

  @override
  String get hrPayNoPenalties =>
      'لا توجد أي جزاءات مسجلة على المندوب في هذا الشهر';

  @override
  String get hrPayPenaltyFallback => 'مخالفة جزاء';

  @override
  String hrPayPayableForDays(int days) {
    return 'مستحق عن $days يوم عمل (بعد الخصومات والجزاءات)';
  }

  @override
  String hrPayHoursMinutes(int hours, int minutes) {
    return '$hours س و$minutes د';
  }

  @override
  String get hrShellOverviewSubtitle => 'حضور اليوم والسلاسل';

  @override
  String get hrShellProfileSubtitle => 'بيانات الحساب';

  @override
  String get hrShellSubscriptionsTitle => 'طلبات اشتراك واعتماد المناديب';

  @override
  String get hrShellSubscriptionsSubtitle =>
      'اعتماد طلبات تسجيل المناديب واشتراكاتهم';

  @override
  String get hrShellSectionStaff => 'الكوادر والاشتراكات';

  @override
  String get hrShellRenewalTitle => 'تجديد المناديب';

  @override
  String get hrShellRenewalSubtitle => 'تجديد اشتراك مناديب الشركة';

  @override
  String get hrShellAttendanceTitle => 'سجل الحضور والانصراف';

  @override
  String get hrShellAttendanceWebTitle => 'الحضور والانصراف';

  @override
  String get hrShellAttendanceSubtitle => 'متابعة حضور وانصراف مناديب الشركة';

  @override
  String get hrShellSectionField => 'الحضور والميدان';

  @override
  String get hrShellDelegatesTitle => 'مناديب الشركة';

  @override
  String get hrShellDelegatesSubtitle => 'دليل مناديب الشركة';

  @override
  String get hrShellLiveMap => 'الخريطة الحية';

  @override
  String get hrShellTrackingSubtitle => 'المواقع الميدانية اللحظية';

  @override
  String get hrShellPhotosTitle => 'الصور والزيارات الميدانية';

  @override
  String get hrShellPhotosSubtitle => 'صور الزيارات وأذونات التصوير';

  @override
  String get hrShellAdjustmentsTitle => 'سجل تعديلات الحضور والانصراف';

  @override
  String get hrShellAdjustmentsWebTitle => 'تعديلات الحضور';

  @override
  String get hrShellAdjustmentsSubtitle => 'التعديلات اليدوية على البصمات';

  @override
  String get hrShellLeavesTitle => 'طلبات الإجازات والأعذار';

  @override
  String get hrShellLeavesWebTitle => 'طلبات الإجازات';

  @override
  String get hrShellLeavesSubtitle => 'اعتماد الإجازات والأعذار';

  @override
  String get hrShellSectionRequests => 'الطلبات والماليات';

  @override
  String get hrShellPayrollTitle => 'مسير الرواتب والعمولات';

  @override
  String get hrShellPayrollWebTitle => 'الرواتب';

  @override
  String get hrShellPayrollSubtitle => 'كشوف الرواتب والبدلات';

  @override
  String get hrShellFraudTitle => 'تدقيق الأمان ومكافحة الاحتيال';

  @override
  String get hrShellFraudWebTitle => 'تدقيق الأمان';

  @override
  String get hrShellFraudSubtitle => 'محاولات التلاعب بالموقع والجهاز';

  @override
  String get hrShellSectionControl => 'الرقابة والأدوات';

  @override
  String get hrShellDevicesTitle => 'طلبات فك وربط الأجهزة';

  @override
  String get hrShellDevicesWebTitle => 'فك الأجهزة';

  @override
  String get hrShellDevicesSubtitle => 'طلبات تغيير هاتف المندوب';

  @override
  String get hrShellBranchReportsTitle => 'بلاغات أماكن الفروع';

  @override
  String get hrShellBranchReportsWebTitle => 'أماكن الفروع';

  @override
  String get hrShellBranchReportsSubtitle =>
      'بلاغات المناديب إن مكان الفرع غلط';

  @override
  String get hrShellTasksSubtitle => 'مهام المناديب ومتابعتها';

  @override
  String get hrShellPenaltyCatalogTitle => 'لائحة الغرامات والجزاءات';

  @override
  String get hrShellPenaltyCatalogWebTitle => 'لائحة الغرامات';

  @override
  String get hrShellPenaltyCatalogSubtitle => 'اللائحة المعتمدة للجزاءات';

  @override
  String get hrShellPenaltiesTitle => 'نظام الغرامات والمخالفات';

  @override
  String get hrShellPenaltiesWebTitle => 'نظام الغرامات';

  @override
  String get hrShellPenaltiesSubtitle => 'إصدار ومتابعة الغرامات';

  @override
  String get hrShellSettingsSubtitle => 'إعدادات الحساب';

  @override
  String get hrShellPortalTitle => 'بوابة الموارد البشرية';

  @override
  String get hrShellNavMap => 'الخريطة';

  @override
  String get hrShellNavRequests => 'الطلبات';

  @override
  String get hrShellNavMore => 'المزيد';

  @override
  String get hrShellRefreshData => 'تحديث البيانات';

  @override
  String get hrShellTopAttendanceTitle => 'لوحة الحضور والانصراف';

  @override
  String get hrShellTopTrackingTitle => 'الخريطة الحية والتتبع';

  @override
  String get hrShellTopDevicesTitle => 'طلبات فك ربط الأجهزة';

  @override
  String get hrShellTopLeavesTitle => 'الإجازات والاستئذانات';

  @override
  String get hrShellTopPayrollTitle => 'مسيرات الرواتب الشهرية';

  @override
  String get hrShellTopFraudTitle => 'الرقابة ومكافحة الاحتيال';

  @override
  String get hrShellTopPhotosTitle => 'الصور والتغطية الميدانية';

  @override
  String get hrShellTopDelegatesTitle => 'دليل كوادر ومناديب الشركة';

  @override
  String hrShellTopAttendanceSubtitle(String company) {
    return 'متابعة مباشرة ومؤتمتة لحضور وانصراف مناديب $company';
  }

  @override
  String get hrShellTopTrackingSubtitle =>
      'عرض المواقع الميدانية اللحظية ومسارات الزيارات';

  @override
  String get hrShellTopDevicesSubtitle =>
      'مراجعة طلبات فك وربط الأجهزة الذكية لضمان الأمان';

  @override
  String get hrShellTopLeavesSubtitle =>
      'إدارة وقبول الأعذار والإجازات والغياب الميداني';

  @override
  String get hrShellTopPayrollSubtitle =>
      'احتساب ومراجعة الساعات والرواتب الشهرية';

  @override
  String get hrShellTopFraudSubtitle =>
      'التدقيق في البصمات الجغرافية واستخدام VPN أو Mock GPS';

  @override
  String get hrShellTopPhotosSubtitle =>
      'أرشيف وتدقيق صور الزيارات والأرفف وأذونات التصوير';

  @override
  String hrShellTopDelegatesSubtitle(String company) {
    return 'قائمة مناديب ومروجي $company المسجلين بالنظام';
  }

  @override
  String get hrShellTopAdjustmentsSubtitle =>
      'أرشيف وتدقيق كافة التعديلات الإدارية على أوقات الحضور وساعات العمل';

  @override
  String get hrShellLive => 'مباشر';

  @override
  String get hrShellLightMode => 'الوضع النهاري';

  @override
  String get hrShellDarkMode => 'الوضع الليلي';

  @override
  String get hrShellSideSectionOperations => 'العمليات والميدان';

  @override
  String get hrShellSidePhotos => 'الصور والميداني';

  @override
  String get hrShellSideSectionStaff => 'إدارة الكوادر';

  @override
  String get hrShellSideDevices => 'طلبات فك الأجهزة';

  @override
  String get hrShellSideSectionFinance => 'الماليات والطلبات';

  @override
  String get hrShellSideLeaves => 'الإجازات والأعذار';

  @override
  String get hrShellSidePayroll => 'مسيرات الرواتب';

  @override
  String get hrShellSideSectionCompliance => 'الرقابة والامتثال';

  @override
  String get hrShellSideFraud => 'سجل الاحتيال';

  @override
  String get hrShellCollapseSidebar => 'طي القائمة';

  @override
  String get hrShellExpandSidebar => 'توسيع القائمة';

  @override
  String get hrShellHrOfficer => 'مسؤول الموارد البشرية';

  @override
  String get hrShellMoreTitle => 'المزيد من الأقسام والخدمات';

  @override
  String get hrShellMoreSubtitle =>
      'اختر القسم المطلوب للمتابعة وإدارة العمليات';

  @override
  String get hrShellMorePayrollSubtitle =>
      'كشوف الحسابات الشهرية والبدلات والسلف والمكافآت';

  @override
  String get hrShellMoreDevicesSubtitle =>
      'اعتماد ومراجعة طلبات تغيير الهواتف المقيدة للمناديب';

  @override
  String get hrShellMoreFraudSubtitle =>
      'رصد محاولات التلاعب بالموقع الجغرافي والروت والمحاكاة';

  @override
  String get hrShellMorePhotosSubtitle =>
      'معرض صور إثبات الحضور والزيارات وتوثيق الفروع';

  @override
  String get hrShellMoreAdjustmentsSubtitle =>
      'مراجعة وتدقيق التعديلات اليدوية المعتمدة على البصمات';

  @override
  String hrShellCloseNamed(String title) {
    return 'إغلاق $title';
  }

  @override
  String get hrShellTimeAm => 'ص';

  @override
  String get hrShellTimePm => 'م';

  @override
  String get hrShellTodayAttendance => 'حضور اليوم';

  @override
  String get hrShellFullAttendanceLog => 'كل سجل الحضور';

  @override
  String get hrShellAttended => 'حضروا';

  @override
  String hrShellOfTotal(int total) {
    return 'من $total';
  }

  @override
  String get hrShellNotCheckedInYet => 'لم يسجلوا بعد';

  @override
  String get hrShellAbsent => 'غائبون';

  @override
  String get hrShellStillCheckedIn => 'لم ينصرف بعد';

  @override
  String get hrShellCheckedOut => 'انصرف';

  @override
  String get hrShellFilterByChain => 'فلترة حسب السلسلة';

  @override
  String get hrShellSearchNameOrCode => 'ابحث بالاسم أو الكود';

  @override
  String get hrShellClearSearch => 'مسح البحث';

  @override
  String get hrShellChainAndBranch => 'السلسلة والفرع';

  @override
  String get hrShellPreviousPage => 'الصفحة السابقة';

  @override
  String get hrShellNextPage => 'الصفحة التالية';

  @override
  String hrShellPageRange(int start, int end, int total) {
    return '$start–$end من $total';
  }

  @override
  String get hrShellShowLess => 'عرض أقل';

  @override
  String hrShellShowAllPresent(int count) {
    return 'عرض كل الحاضرين ($count)';
  }

  @override
  String get hrShellNoCheckInsToday => 'لم يسجّل أحد حضوره اليوم بعد';

  @override
  String get hrShellViewDelegates => 'عرض المناديب';

  @override
  String get hrShellTodayAttendanceLoadFailed => 'تعذر تحميل حضور اليوم';

  @override
  String hrShellErrorCode(String code) {
    return 'رمز الخطأ: $code';
  }

  @override
  String get hrShellNoFilterMatches => 'لا توجد نتائج مطابقة للفلتر أو البحث';

  @override
  String get hrShellChainsTitle => 'سلاسل مناديبك';

  @override
  String get hrShellAddChain => 'إضافة سلسلة';

  @override
  String hrShellPendingRequests(int count) {
    return 'طلبات قيد المراجعة ($count)';
  }

  @override
  String hrShellMoreRequests(int count) {
    return '+$count طلبات أخرى';
  }

  @override
  String get hrShellNoChainsYet => 'لا توجد سلاسل مرتبطة بمناديبك بعد';

  @override
  String get hrShellAddFirstChain => 'أضف أول سلسلة';

  @override
  String get hrShellExclusiveBadge => 'ميزة حصرية للشركات';

  @override
  String hrShellExclusiveFreeUntil(String date) {
    return 'مجاناً حتى $date';
  }

  @override
  String get hrShellExclusiveTitle =>
      'متابعة مناديبك في كافة السلاسل من مكان واحد';

  @override
  String hrShellExclusiveBodyFree(String date) {
    return 'يمكنك الآن إضافة المناديب للسلاسل والمنظمات الأخرى ومتابعة حضورهم وانصرافهم ورفع التصوير مجاناً بالكامل حتى $date بدون أي رسوم اشتراك.';
  }

  @override
  String get hrShellExclusiveBody =>
      'الآن يمكن لشركتك إضافة ومتابعة حضور وانصراف مناديبها المتواجدين في فروع السلاسل التجارية والمنظمات الأخرى، مع تقارير انضباط ميداني موحدة ولحظية.';

  @override
  String get hrShellHowToLink => 'كيفية الربط';

  @override
  String get hrShellDutiesGuide => 'دليل المهام والمسؤوليات';

  @override
  String hrShellChainRequestSent(int count) {
    return 'تم إرسال طلب ضم $count سلسلة للشركة. بعد الموافقة تظهر فروعها لكل المناديب النشطين المدفوع اشتراكهم.';
  }

  @override
  String hrShellAbsentToday(int count) {
    return 'الغائبون اليوم ($count)';
  }

  @override
  String get hrShellCloseNotifications => 'إغلاق الإشعارات';

  @override
  String get hrShellNoUnreadNotifications => 'لا توجد إشعارات غير مقروءة';

  @override
  String get hrShellShowOlder => 'عرض الأقدم';

  @override
  String get hrShellUnread => 'غير مقروء';

  @override
  String get hrShellOlder => 'أقدم';

  @override
  String hrShellMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count دقيقة',
      few: 'منذ $count دقائق',
      two: 'منذ دقيقتين',
      one: 'منذ دقيقة',
    );
    return '$_temp0';
  }

  @override
  String hrShellHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count ساعة',
      few: 'منذ $count ساعات',
      two: 'منذ ساعتين',
      one: 'منذ ساعة',
    );
    return '$_temp0';
  }

  @override
  String get hrTabsNationalIdCopied => 'تم نسخ الرقم القومي بنجاح';

  @override
  String get hrTabsPhoneCopied => 'تم نسخ رقم الهاتف بنجاح';

  @override
  String hrTabsLinkedToChains(int count) {
    return 'مرتبط بـ $count سلسلة';
  }

  @override
  String hrTabsChainsList(String names) {
    return 'السلاسل: $names';
  }

  @override
  String get hrTabsListSeparator => '، ';

  @override
  String get hrTabsDelegateActions => 'إجراءات المندوب';

  @override
  String get hrTabsViewProfile => 'عرض الملف';

  @override
  String get hrTabsAttendanceLog => 'سجل الحضور والانصراف';

  @override
  String get hrTabsLeaveSystemAnnual => 'نظام الإجازات: سنوية';

  @override
  String get hrTabsLeaveSystemWeekly => 'نظام الإجازات: أسبوعية';

  @override
  String get hrTabsManageLeaveSystem => 'إدارة نظام الإجازات';

  @override
  String hrTabsAnnualLeaveEnabledQuota(int quota) {
    return 'مفعّل له رصيد الإجازات السنوية ($quota يوم)';
  }

  @override
  String get hrTabsWeeklyLeaveOnly => 'نظام الإجازات الأسبوعية فقط';

  @override
  String get hrTabsAnnualLeaveNote =>
      'المندوب مثبت ويحق له التقديم على إجازات اعتيادية تُخصم من رصيده السنوي.';

  @override
  String get hrTabsWeeklyLeaveNote =>
      'المندوب جديد أو في فترة اختبار؛ يحصل على الإجازات الأسبوعية الاعتيادية فقط (يوم أسبوعياً بمعدل 4 أيام شهرياً). لا يظهر له رصيد الـ 21 يوماً السنوي.';

  @override
  String get hrTabsEnableAnnualLeave => 'تفعيل الإجازات السنوية';

  @override
  String get hrTabsAnnualLeaveSubtitleOn =>
      'إتاحة رصيد الإجازات السنوي والتقديم الاعتيادي';

  @override
  String get hrTabsAnnualLeaveSubtitleOff =>
      'اقتصار المندوب على الإجازات الأسبوعية فقط';

  @override
  String get hrTabsAnnualLeaveQuotaLabel =>
      'إجمالي رصيد الإجازات السنوية (أيام):';

  @override
  String get hrTabsDaysSuffix => 'يوم';

  @override
  String get hrTabsSaving => 'جارٍ الحفظ...';

  @override
  String get hrTabsSaveChanges => 'حفظ التغييرات';

  @override
  String hrTabsAnnualLeaveEnabledSnack(int quota) {
    return 'تم تفعيل رصيد الإجازات السنوية للمندوب ($quota يوم)';
  }

  @override
  String get hrTabsWeeklyLeaveSetSnack =>
      'تم ضبط المندوب على نظام الإجازات الأسبوعية فقط';

  @override
  String hrTabsSaveSettingsError(String error) {
    return 'حدث خطأ أثناء حفظ الإعدادات: $error';
  }

  @override
  String get hrTabsSearchHintLong =>
      'بحث بالاسم، رقم الهاتف، أو الرقم القومي...';

  @override
  String hrTabsAllDelegatesCount(int count) {
    return 'جميع المناديب ($count)';
  }

  @override
  String hrTabsActiveCount(int count) {
    return 'نشط ($count)';
  }

  @override
  String hrTabsSuspendedCount(int count) {
    return 'متوقف ($count)';
  }

  @override
  String get hrTabsSuspended => 'متوقف';

  @override
  String get hrTabsTable => 'جدول';

  @override
  String get hrTabsCards => 'بطاقات';

  @override
  String get hrTabsRefreshList => 'تحديث القائمة';

  @override
  String get hrTabsNoDelegatesMatchSearch =>
      'لا يوجد مناديب مسجلين يطابقون شروط البحث';

  @override
  String get hrTabsSearchHint => 'بحث بالاسم أو رقم الهاتف أو الرقم القومي';

  @override
  String get hrTabsClearSearch => 'مسح البحث';

  @override
  String get hrTabsNoDelegates => 'لا يوجد مناديب';

  @override
  String get hrTabsNoDelegatesMessage => 'سيظهر المناديب هنا عند إضافتهم.';

  @override
  String get hrTabsNoDelegatesMatchFilter =>
      'لا يوجد مناديب يطابقون البحث أو الفلتر الحالي.';

  @override
  String get hrTabsClearSearchAndFilter => 'مسح البحث والفلتر';

  @override
  String get hrTabsColDelegatePromoter => 'المندوب / المروج';

  @override
  String get hrTabsColNationalIdPhone => 'الرقم القومي / الهاتف';

  @override
  String get hrTabsColStatus => 'الحالة';

  @override
  String get hrTabsColActions => 'الإجراءات';

  @override
  String hrTabsAnnualQuotaChip(int quota) {
    return 'سنوية ($quota يوم)';
  }

  @override
  String get hrTabsWeeklyOnly => 'أسبوعية فقط';

  @override
  String get hrTabsColCityGovernorate => 'المدينة / المحافظة';

  @override
  String get hrTabsColActionsProfile => 'الإجراءات والملف';

  @override
  String get hrTabsDelegatePromoter => 'مندوب / مروج';

  @override
  String get hrTabsCopyNationalId => 'نسخ الرقم القومي';

  @override
  String get hrTabsCopyPhone => 'نسخ رقم الهاتف';

  @override
  String hrTabsAnnualQuotaShort(int quota) {
    return 'سنوي ($quota يوم)';
  }

  @override
  String get hrTabsWeeklyOnlyTrial => 'أسبوعي فقط (تجربة)';

  @override
  String hrTabsCallPhone(String phone) {
    return 'اتصال هاتفي ($phone)';
  }

  @override
  String hrTabsWhatsApp(String phone) {
    return 'مراسلة عبر واتساب ($phone)';
  }

  @override
  String hrTabsAnnualLeaveOnTooltip(int quota) {
    return 'الإجازات السنوية: مفعّلة ($quota يوم) - اضغط للتعديل';
  }

  @override
  String get hrTabsAnnualLeaveOffTooltip =>
      'الإجازات السنوية: غير مفعّلة (أسبوعية فقط) - اضغط للتفعيل';

  @override
  String get hrTabsAnnual => 'سنوية';

  @override
  String get hrTabsWeekly => 'أسبوعية';

  @override
  String get hrTabsProfileAndDocuments => 'الملف والوثائق الرسمية';

  @override
  String get hrTabsProfile => 'الملف';

  @override
  String get hrTabsFieldPhotosAndVisits => 'الصور والزيارات الميدانية';

  @override
  String get hrTabsRefreshData => 'تحديث البيانات';

  @override
  String get hrTabsPhotoPermissionExists =>
      'يوجد بالفعل إذن تصوير فعال أو معلق قيد المراجعة لهذه الشركة. لا يمكن تقديم طلب جديد حتى انتهاء الإذن الحالي.';

  @override
  String get hrTabsRequestPhotoPermission => 'طلب إذن تصوير';

  @override
  String get hrTabsConfirmDeletePhoto => 'تأكيد حذف الصورة';

  @override
  String hrTabsDeletePhotoBody(String delegate, String branch) {
    return 'هل أنت متأكد من حذف هذه الصورة المرسلة من المندوب \"$delegate\" بفرع \"$branch\"؟\n\nسيتم حذف الصورة بشكل نهائي من قاعدة البيانات ومساحة التخزين.';
  }

  @override
  String get hrTabsCancelPhotoRequestTitle => 'إلغاء طلب إذن التصوير';

  @override
  String get hrTabsCancelPhotoRequestBody =>
      'هل أنت متأكد من رغبتك في إلغاء هذا الطلب المعلق؟';

  @override
  String get hrTabsGoBack => 'تراجع';

  @override
  String get hrTabsConfirmCancel => 'تأكيد الإلغاء';

  @override
  String get hrTabsFieldPhotoPreview => 'معاينة الصورة الميدانية';

  @override
  String get hrTabsBranchUnspecified => 'الفرع غير محدد';

  @override
  String hrTabsNotes(String comment) {
    return 'ملاحظات: $comment';
  }

  @override
  String get hrTabsPhotoSavedToPhone => 'تم حفظ الصورة في الهاتف بنجاح';

  @override
  String get hrTabsGrantPhotosAccess =>
      'يرجى منح إذن الوصول للصور من الإعدادات.';

  @override
  String hrTabsPhotoSaveFailed(String error) {
    return 'تعذر حفظ الصورة: $error';
  }

  @override
  String get hrTabsSavingPhoto => 'جاري حفظ الصورة...';

  @override
  String get hrTabsSavedToPhone => 'تم الحفظ في الهاتف';

  @override
  String get hrTabsFieldPhotos => 'الصور الميدانية';

  @override
  String get hrTabsPhotoPermissions => 'أذونات التصوير';

  @override
  String get hrTabsNoFieldPhotos => 'لا توجد صور ميدانية';

  @override
  String get hrTabsNoPhotosMatchFilter => 'لا توجد صور مطابقة للفلتر';

  @override
  String get hrTabsFieldPhotosEmptyMessage =>
      'ستظهر هنا الصور التي يلتقطها المناديب أثناء الزيارات.';

  @override
  String get hrTabsShowAll => 'إظهار الكل';

  @override
  String get hrTabsNoFieldPhotosYet =>
      'لا توجد صور معاينة ميدانية مسجلة حتى الآن';

  @override
  String get hrTabsNoFieldPhotosMatchFilter =>
      'لا توجد صور معاينة ميدانية مطابقة للفلتر';

  @override
  String get hrTabsClearFiltersShowAll => 'إلغاء الفلاتر وإظهار الكل';

  @override
  String get hrTabsMonthlyReport => 'التقرير الشهري';

  @override
  String hrTabsAllCount(int count) {
    return 'الكل ($count)';
  }

  @override
  String hrTabsActivePluralCount(int count) {
    return 'النشطة ($count)';
  }

  @override
  String hrTabsPendingCount(int count) {
    return 'المعلقة ($count)';
  }

  @override
  String hrTabsExpiredCount(int count) {
    return 'المنتهية ($count)';
  }

  @override
  String get hrTabsAllBranches => 'جميع الفروع';

  @override
  String get hrTabsFilterByBranch => 'تصفية حسب الفرع';

  @override
  String get hrTabsFilterByDelegate => 'تصفية حسب المناديب';

  @override
  String get hrTabsNoPhotoPermissions => 'لا توجد أذونات تصوير';

  @override
  String get hrTabsNoPermissionsMatchFilter => 'لا توجد أذونات مطابقة للفلتر';

  @override
  String get hrTabsPermissionsEmptyMessage =>
      'لطلب إذن جديد استخدم زر «طلب إذن تصوير» في أعلى الصفحة.';

  @override
  String hrTabsResultsShown(int shown, int total) {
    return 'النتائج المعروضة: $shown من أصل $total';
  }

  @override
  String get hrTabsClearFilters => 'إلغاء الفلاتر';

  @override
  String get hrTabsNoCompanyPermissions =>
      'لا توجد أذونات تصوير مسجلة للشركة حالياً';

  @override
  String get hrTabsNoPermissionsMatchSelectedFilter =>
      'لا توجد أذونات مطابقة للفلتر المختار';

  @override
  String get hrTabsSendNewPhotoRequest => 'إرسال طلب إذن تصوير جديد';

  @override
  String get hrTabsPhotoPermission => 'إذن تصوير';

  @override
  String hrTabsAuthorizedPeriod(int days, String start, String end) {
    return 'الفترة المصرحة ($days يوم): من $start إلى $end';
  }

  @override
  String get hrTabsActiveAuthorized => 'نشط ومصرح';

  @override
  String get hrTabsExpired => 'منتهي';

  @override
  String hrTabsDepartment(String department) {
    return 'القسم: $department';
  }

  @override
  String hrTabsApprovedBranches(int count) {
    return 'الفروع المعتمدة ($count):';
  }

  @override
  String hrTabsRequestedBranches(int count) {
    return 'الفروع المطلوبة ($count):';
  }

  @override
  String get hrTabsCancelRequest => 'إلغاء الطلب';

  @override
  String get hrTabsViewPermissionPhotos => 'عرض صور هذا الإذن';

  @override
  String get hrTabsAllCompanyBranches => 'جميع فروع الشركة';

  @override
  String get hrTabsShowLess => 'عرض أقل';

  @override
  String hrTabsShowMoreBranches(int count) {
    return 'عرض المزيد ($count فروع)';
  }

  @override
  String get hrTabsDepartmentToPhotograph => 'القسم المطلوب للتصوير:';

  @override
  String get hrTabsPermissionDuration => 'مدة إذن التصوير:';

  @override
  String get hrTabsOneMonth => 'شهر واحد (30 يوم)';

  @override
  String hrTabsStartDate(String date) {
    return 'تاريخ البداية: $date';
  }

  @override
  String hrTabsEndDate(String date) {
    return 'تاريخ النهاية: $date';
  }

  @override
  String get hrTabsBranchScope => 'نطاق الفروع:';

  @override
  String get hrTabsPermissionAppliesAllBranches =>
      'سيتم تطبيق إذن التصوير تلقائياً على كافة فروع الشركة المعتمدة.';

  @override
  String get hrTabsChainsLoadError =>
      'تعذر تحميل السلاسل الآن. تحقق من الاتصال وحاول مرة أخرى.';

  @override
  String get hrTabsChainsSubmitError => 'تعذر إرسال الطلب الآن، حاول مرة أخرى.';

  @override
  String get hrTabsAddCompanyChains => 'إضافة سلاسل للشركة';

  @override
  String get hrTabsChainJoinRequest => 'طلب ضم سلسلة';

  @override
  String get hrTabsLoadingChains => 'جاري تحميل السلاسل…';

  @override
  String hrTabsRegisteredInChains(int count) {
    return 'مسجلة في $count سلسلة';
  }

  @override
  String get hrTabsSearchChainName => 'ابحث باسم السلسلة';

  @override
  String get hrTabsCompanyChains => 'سلاسل الشركة';

  @override
  String get hrTabsCompanyAlreadyJoined => 'الشركة مسجلة فيها بالفعل.';

  @override
  String get hrTabsNoJoinedChains => 'لا توجد سلاسل مسجلة بعد.';

  @override
  String get hrTabsNoResultsDot => 'لا توجد نتائج.';

  @override
  String get hrTabsJoined => 'مسجلة';

  @override
  String get hrTabsOtherChains => 'سلاسل أخرى (تحتاج موافقة)';

  @override
  String get hrTabsOtherChainsSubtitle =>
      'تُسجَّل الشركة فيها بعد موافقة مسؤول السلسلة.';

  @override
  String hrTabsSelectedCount(int count) {
    return '$count مختارة';
  }

  @override
  String get hrTabsDeselectAll => 'إلغاء الكل';

  @override
  String get hrTabsAllChainsJoined => 'الشركة مسجلة في كل السلاسل المتاحة.';

  @override
  String get hrTabsNoChainsMatchSearch => 'لا توجد سلاسل مطابقة للبحث';

  @override
  String get hrTabsRequestUnderReview => 'طلب قيد المراجعة';

  @override
  String get hrTabsPendingCheckFailed =>
      'تعذر التحقق من الطلبات السابقة الآن. يمكنك الإرسال، وسيراجع المسؤول أي طلب مكرر.';

  @override
  String get hrTabsChainApprovalNote =>
      'بعد الموافقة تظهر فروع السلسلة تلقائياً لكل مناديب الشركة النشطين والمدفوع اشتراكهم. لا رسوم إضافية لكل سلسلة.';

  @override
  String get hrTabsSendingRequest => 'جاري إرسال الطلب...';

  @override
  String hrTabsSendJoinRequest(int count) {
    return 'إرسال طلب الضم ($count)';
  }

  @override
  String get penSelectBranchesToPin =>
      'يرجى تحديد فرع أو أكثر من نافذة الفروع لتثبيتها كقطاع افتراضي';

  @override
  String get penBranchPinnedOne =>
      'تم تثبيت الفرع المختار كفرع افتراضي لسجل المخالفات';

  @override
  String penBranchPinnedMany(int count) {
    return 'تم تثبيت ($count فروع) كقطاع افتراضي لسجل المخالفات';
  }

  @override
  String get penSelectViolationToPin =>
      'يرجى اختيار نوع مخالفة محدد من القائمة لتثبيته كبند افتراضي';

  @override
  String get penViolationPinRemoved => 'تم إلغاء تثبيت نوع الغرامة الافتراضي';

  @override
  String penViolationPinned(String title) {
    return 'تم تثبيت \"$title\" كبند افتراضي لسجل المخالفات';
  }

  @override
  String get penSelectPenaltyType => 'تحديد نوع الغرامة / البند';

  @override
  String penShowingAllItems(int count) {
    return 'يتم عرض جميع البنود حالياً ($count مخالفة)';
  }

  @override
  String penSelectedItem(String title) {
    return 'البند المختار: $title';
  }

  @override
  String get penSearchViolationHint => 'بحث باسم المخالفة أو البند...';

  @override
  String penAllItemsCount(int count) {
    return 'جميع البنود ($count)';
  }

  @override
  String get penNoMatchingItems => 'لا توجد بنود مخالفات مطابقة للبحث';

  @override
  String get penPinned => 'المثبت';

  @override
  String penRecordedCount(int count) {
    return '$count مخالفة مسجلة';
  }

  @override
  String get penNotRecorded => 'غير مسجلة حالياً';

  @override
  String get penShowingAllBranchesLog => 'يتم عرض جميع الفروع حالياً';

  @override
  String get penSearchBranchHint => 'بحث باسم الفرع...';

  @override
  String get penInDefault => 'ضمن الافتراضي';

  @override
  String get penConfirmDeleteTitle => 'تأكيد حذف المخالفة';

  @override
  String penConfirmDeleteBody(String title) {
    return 'هل أنت متأكد من رغبتك في حذف المخالفة \"$title\" نهائياً؟';
  }

  @override
  String get penMyPenalties => 'مخالفاتي وغراماتي';

  @override
  String get penSettingsTooltip => 'إعدادات الغرامات والمخالفات';

  @override
  String get penRefreshData => 'تحديث البيانات';

  @override
  String get penNewPenalty => 'تسجيل غرامة جديدة';

  @override
  String get penPinnedDefaultBranches => 'القطاع الافتراضي المثبت';

  @override
  String get penPinBranchesTooltip =>
      'تثبيت الفروع المحددة كقطاع افتراضي عند الفتح';

  @override
  String get penRefreshPenalties => 'تحديث بيانات وسجلات الغرامات';

  @override
  String get penTypeAllItems => 'نوع الغرامة: جميع البنود (الكل)';

  @override
  String penItemLabel(String title) {
    return 'البند: $title';
  }

  @override
  String get penPinnedDefaultItem => 'البند الافتراضي المثبت';

  @override
  String get penUnpinDefaultItem => 'إلغاء تثبيت البند الافتراضي';

  @override
  String get penPinItemTooltip => 'تثبيت البند المحدد كافتراضي عند فتح السجل';

  @override
  String get penSearchHint => 'بحث باسم المندوب، الشركة، أو المخالفة...';

  @override
  String get penStatusAll => 'حالة الغرامة: جميع الحالات (الكل)';

  @override
  String get penStatusPending => 'حالة الغرامة: بانتظار الموافقة';

  @override
  String get penStatusIssued => 'حالة الغرامة: معتمدة ومحررة';

  @override
  String get penStatusDeducted => 'حالة الغرامة: تم الخصم';

  @override
  String get penStatusRejected => 'حالة الغرامة: مرفوضة / ملغاة';

  @override
  String get penCount => 'العدد';

  @override
  String get penAwaitingAction => 'بانتظار الإجراء';

  @override
  String get penNoMatchingPenalties =>
      'لا توجد مخالفات مطابقة لخيارات الفلترة الحالية';

  @override
  String get penNoMatchingHint =>
      'جرّب تعديل الفروع المختارة أو إزالة شروط البحث لتصفح باقي السجلات';

  @override
  String get penRepeated => 'مكررة';

  @override
  String get penIncidentDetailsNotes => 'تفاصيل الواقعة / الملاحظات:';

  @override
  String penAttachmentsCount(int count) {
    return 'المرفقات والمستندات ($count)';
  }

  @override
  String get penNoAttachments => 'لا توجد مستندات أو صور مرفقة بهذه المخالفة';

  @override
  String get penChangeStatus => 'تغيير حالة المخالفة';

  @override
  String penCallIssuer(String name) {
    return 'اتصال بمحرر المخالفة ($name)';
  }

  @override
  String get penEditPenalty => 'تعديل بيانات ومستندات الغرامة';

  @override
  String get penDeletePenalty => 'حذف المخالفة';

  @override
  String get penRejectReasonTitle => 'سبب رفض المخالفة';

  @override
  String get penRejectReasonHint => 'أدخل سبب رفض المخالفة...';

  @override
  String get penAttachReceipt => 'إرفاق إيصال / مستند المخالفة';

  @override
  String get penTakePhoto => 'التقاط صورة بالكاميرا';

  @override
  String get penTakePhotoSubtitle => 'تصوير الإيصال أو الواقعة مباشرة';

  @override
  String get penGallerySubtitle => 'تحديد صورة أو إيصال محفوظ بالجهاز';

  @override
  String get penSelectCompanyError => 'الرجاء اختيار الشركة المستهدفة';

  @override
  String get penSelectBranchError => 'الرجاء اختيار الفرع الذي حدثت به الواقعة';

  @override
  String get penSelectViolationError =>
      'الرجاء اختيار المخالفة من اللائحة الرسمية';

  @override
  String get penNewPenaltyTitle => 'تسجيل غرامة ومخالفة جديدة';

  @override
  String get penTargetCompany => 'الشركة المستهدفة بالشأن';

  @override
  String get penChooseCompanyHint => 'اختر الشركة...';

  @override
  String get penTargetDelegate => 'المندوب المستهدف بالشركة (اختياري)';

  @override
  String get penNoDelegateHint => 'بدون تحديد مندوب (على الشركة فقط)';

  @override
  String get penNoDelegateOption =>
      'بدون تحديد مندوب (تطبيق المخالفة على الشركة بالكامل)';

  @override
  String get penIncidentBranch => 'الفرع الذي حدثت به الواقعة';

  @override
  String get penYourPinnedBranches => 'قطاعك المثبت';

  @override
  String get penChooseBranchHint => 'اختر الفرع...';

  @override
  String get penChooseBranchError => 'الرجاء اختيار الفرع';

  @override
  String get penChooseViolation => 'اختيار المخالفة من اللائحة الرسمية';

  @override
  String penChooseViolationHint(int count) {
    return 'اختر المخالفة حسب اللائحة (1 - $count)...';
  }

  @override
  String get penConfidentialNotice =>
      '🔒 هذه الغرامة محددة كغرامة سرية ومقيدة (مرئية فقط لـ 4 أدوار: السوبر أدمن، الدعم الفني، مشرف الشركة، والمندوب المعني).';

  @override
  String get penRestrictConfidential =>
      'تقييد الغرامة كسرية ومحصورة لـ 4 أدوار';

  @override
  String get penOccurrence => 'طبيعة وقوع المخالفة';

  @override
  String get penFirstOccurrence => 'المرة الأولى (أول واقعة)';

  @override
  String get penRepeatOccurrence => 'مخالفة مكررة (المرة الثانية)';

  @override
  String get penFineAmount => 'قيمة الغرامة المستحقة';

  @override
  String penCurrencyBySchedule(String currency) {
    return '$currency (محدد باللائحة)';
  }

  @override
  String get penChooseViolationForAmount =>
      'الرجاء اختيار المخالفة لتحديد المبلغ';

  @override
  String get penInvalidAmount => 'مبلغ غير صحيح';

  @override
  String get penIncidentDetails => 'تفاصيل الواقعة';

  @override
  String get penEnterIncidentDetails => 'الرجاء ادخل تفاصيل الواقعة';

  @override
  String get penEvidence => 'المستندات والأدلة المرفقة';

  @override
  String get penAddFiles => 'إضافة ملفات';

  @override
  String penExistingDocs(int count) {
    return 'المستندات الحالية المحفوظة ($count):';
  }

  @override
  String get penDocPreview => 'معاينة المستند';

  @override
  String penNewFiles(int count) {
    return 'الملفات الجديدة المضافة حديثاً ($count):';
  }

  @override
  String get penNoFilesYet => 'لم يتم إرفاق أي صور أو مستندات حتى الآن';

  @override
  String get penSavingChanges => 'جاري حفظ التعديلات والمستندات...';

  @override
  String get penRecording => 'جاري تسجيل الغرامة...';

  @override
  String get penSaveChanges => 'حفظ التعديلات والمستندات';

  @override
  String get penRecordAndIssue => 'تسجيل وإصدار الغرامة';

  @override
  String penChooseCompanyCount(int count) {
    return 'اختر الشركة المستهدفة ($count)';
  }

  @override
  String get penSearchCompanyHint => 'ابحث باسم الشركة...';

  @override
  String get penNoCompanyFound => 'لم يتم العثور على أي شركة بهذا الاسم';

  @override
  String penDisputeMine(String reason) {
    return 'اعترضت على الجزاء ده: $reason. مستنيين رد الإدارة، ومش هيتخصم لحد ما ترد.';
  }

  @override
  String penDisputeOther(String reason) {
    return 'المندوب اعترض على الجزاء: $reason';
  }

  @override
  String penDisputeUpheldMine(String reason, String month) {
    return 'اعتراضك اترفض، السبب: $reason. هيتخصم في مرتب شهر القرار$month.';
  }

  @override
  String penDisputeUpheldOther(String reason, String month) {
    return 'الاعتراض اترفض: $reason. هيتخصم في شهر القرار$month.';
  }

  @override
  String penDisputeCancelledMine(String reason) {
    return 'اعتراضك اتقبل والجزاء اتلغى. السبب: $reason';
  }

  @override
  String penDisputeCancelledOther(String reason) {
    return 'الاعتراض اتقبل والجزاء اتلغى: $reason';
  }

  @override
  String penDisputeUntil(String date) {
    return 'لو شايف إن الجزاء غلط تقدر تعترض لحد $date.';
  }

  @override
  String get penAcknowledge => 'اطلعت عليه';

  @override
  String get penDisputeTitle => 'اعتراض على الجزاء';

  @override
  String get penDisputeHint => 'اكتب ليه شايف إن الجزاء غلط';

  @override
  String get penSendDispute => 'ابعت الاعتراض';

  @override
  String get penDispute => 'اعتراض';

  @override
  String get penUphold => 'الجزاء يفضل';

  @override
  String get penUpholdHint => 'سبب رفض الاعتراض (هيوصل للمندوب)';

  @override
  String get penRejectDispute => 'رفض الاعتراض';

  @override
  String get penCancelPenalty => 'إلغاء الجزاء';

  @override
  String get penCancelHint => 'سبب قبول الاعتراض (هيوصل للمندوب)';

  @override
  String get penSupFailed => 'تعذر تسجيل الجزاء.';

  @override
  String get penSupSessionExpired => 'جلستك انتهت. سجّل الخروج وادخل تاني.';

  @override
  String get penSupNoInternet =>
      'مفيش اتصال بالإنترنت. اتأكد من النت وحاول تاني.';

  @override
  String get penSupUnsure =>
      'مش متأكدين إن الجزاء اتسجل. راجع جزاءات المندوب قبل ما تسجله تاني.';

  @override
  String get penSupRecorded => 'تم تسجيل الجزاء، وهيتخصم من مرتب الشهر.';

  @override
  String get penSupRetry =>
      'تعذر تسجيل الجزاء. حاول تاني من غير ما تقفل الشاشة.';

  @override
  String penSupAddTitle(String name) {
    return 'إضافة جزاء: $name';
  }

  @override
  String get penSupInfo => 'الجزاء بيتسجل على طول ويتخصم من مرتب الشهر الحالي.';

  @override
  String get penSupCategory => 'نوع المخالفة';

  @override
  String get penSupReason => 'سبب الجزاء';

  @override
  String get penSupReasonRequired => 'اكتب سبب الجزاء';

  @override
  String get penSupReasonTooLong => 'السبب طويل (أقصى 120 حرف)';

  @override
  String penSupAmount(String currency) {
    return 'قيمة الجزاء ($currency)';
  }

  @override
  String get penSupAmountPositive => 'اكتب قيمة أكبر من صفر';

  @override
  String penSupAmountMax(String max, String currency) {
    return 'أقصى قيمة $max $currency';
  }

  @override
  String get penSupDetails => 'تفاصيل (اختياري)';

  @override
  String get penSupSubmit => 'تسجيل الجزاء';

  @override
  String penNoIssuerPhone(String name) {
    return 'لم يتم العثور على رقم هاتف متاح لمحرر المخالفة ($name)';
  }

  @override
  String get supervisorPaymentHistoryTitle => 'سجل المدفوعات';

  @override
  String get payrollCurrencyAed => 'د.إ';

  @override
  String payrollAmount(String amount, String currency) {
    return '$amount $currency';
  }

  @override
  String payrollPerHour(String currency) {
    return '$currency/س';
  }

  @override
  String payrollHourlyRate(String rate, String currency) {
    return '$rate $currency/س';
  }

  @override
  String get ltJustNow => 'الآن';

  @override
  String ltMinutesAgo(int minutes) {
    return 'منذ $minutes د';
  }

  @override
  String get ltTimeAm => 'ص';

  @override
  String get ltTimePm => 'م';

  @override
  String get ltStatusSuspended => 'موقوف';

  @override
  String get ltStatusForgotSignature => 'نسيان توقيع';

  @override
  String get ltStatusCheckedOut => 'منصرف';

  @override
  String get ltStatusOffline => 'غير متصل';

  @override
  String ltStatusGrace(int seconds) {
    return 'سماح ($secondsث)';
  }

  @override
  String ltStatusOutsideBy(int meters) {
    return 'خارج (+$metersم)';
  }

  @override
  String ltStatusInsideAt(int meters) {
    return 'داخل ($metersم)';
  }

  @override
  String get ltPresent => 'حاضر';

  @override
  String get ltAvatarFallback => 'م';

  @override
  String get ltTrackingOn => 'تتبع نشط';

  @override
  String get ltStopped => 'متوقف';

  @override
  String get ltMoving => 'متحرك';

  @override
  String get ltCallFailed => 'تعذر بدء المكالمة الهاتفية.';

  @override
  String get ltWhatsAppFailed => 'تعذر فتح تطبيق واتساب.';

  @override
  String get ltMapsFailed => 'تعذر فتح تطبيق الخرائط.';

  @override
  String get ltCallFailedShort => 'تعذر بدء المكالمة الهاتفية';

  @override
  String get ltWhatsAppFailedShort => 'تعذر فتح تطبيق واتساب';

  @override
  String get ltMapsFailedShort => 'تعذر فتح تطبيق الخرائط';

  @override
  String get ltNoPhone => 'رقم الهاتف غير متوفر';

  @override
  String get ltNoCoordinates => 'إحداثيات الموقع غير متوفرة لهذا المندوب';

  @override
  String ltPingCheckedOut(String name) {
    return 'المندوب $name سجّل انصرافه، ولا يوجد تتبع حالياً.';
  }

  @override
  String ltPingNoTracking(String name) {
    return 'المندوب $name لم يبدأ التتبع اليوم.';
  }

  @override
  String ltPingNotAllowed(String name) {
    return 'لا يمكن طلب موقع $name: لم يبدأ التتبع اليوم، أو المندوب خارج نطاق صلاحياتك.';
  }

  @override
  String get ltPingNotConfirmed =>
      'طلب الموقع لم يصل للخادم بعد، وسيُرسل تلقائياً عند عودة الاتصال.';

  @override
  String get ltPingFailed => 'تعذّر إرسال طلب الموقع. حاول مرة أخرى.';

  @override
  String ltPingSent(String name) {
    return 'تم إرسال طلب الموقع إلى هاتف $name، وسيتحدث موقعه عندما يرد الهاتف.';
  }

  @override
  String ltPingAnswered(String name) {
    return 'تم تحديث موقع $name.';
  }

  @override
  String ltPingNoAnswer(String name) {
    return 'لم يرد هاتف $name. قد يكون التطبيق مغلقاً، أو التتبع متوقفاً على هاتفه، أو نسخة التطبيق عنده قديمة. ويظهر آخر تحديث حقيقي له.';
  }

  @override
  String ltTrackingEnabledFor(String name) {
    return 'تم تفعيل التتبع الميداني للمندوب $name';
  }

  @override
  String ltTrackingDisabledFor(String name) {
    return 'تم إيقاف التتبع الميداني للمندوب $name';
  }

  @override
  String get ltToggleFailed =>
      'فشل تحديث حالة التتبع للمندوب. يرجى المحاولة لاحقاً.';

  @override
  String get ltTrackingNotAllowed =>
      'غير مسموح لك بتغيير حالة التتبع لهذا المندوب.';

  @override
  String ltMockFlagCleared(String name) {
    return 'اتشالت علامة الموقع الوهمي من $name';
  }

  @override
  String get ltMockFlagClearFailed => 'ماقدرناش نشيل العلامة. جرّب تاني.';

  @override
  String get ltEnableAllTitle => 'تفعيل التتبع للجميع';

  @override
  String get ltDisableAllTitle => 'إيقاف التتبع للجميع';

  @override
  String ltEnableAllConfirm(int count) {
    return 'هل ترغب في تفعيل التتبع الميداني الحي لجميع المناديب الحاضرين اليوم ($count مندوب)؟';
  }

  @override
  String ltDisableAllConfirm(int count) {
    return 'هل ترغب في إيقاف التتبع الميداني لجميع المناديب الحاضرين ($count مندوب)؟';
  }

  @override
  String get ltConfirmEnable => 'تأكيد التفعيل';

  @override
  String get ltConfirmDisable => 'تأكيد الإيقاف';

  @override
  String ltBulkEnabled(int count) {
    return 'تم تفعيل التتبع الميداني لـ $count مندوب بنجاح.';
  }

  @override
  String get ltBulkDisabled => 'تم إيقاف التتبع الميداني لجميع المناديب بنجاح.';

  @override
  String get ltBulkFailed =>
      'حدث خطأ أثناء تنفيذ الإجراء الجماعي. حاول مرة أخرى.';

  @override
  String get ltShowList => 'عرض القائمة';

  @override
  String get ltShowLiveMap => 'عرض الخريطة الحية';

  @override
  String get ltRefreshPresent => 'تحديث الحاضرين';

  @override
  String get ltRefreshPresentData => 'تحديث بيانات الحاضرين';

  @override
  String get ltEmptyNoneTitle => 'لا يوجد مناديب مسجلين حضور في الفروع اليوم';

  @override
  String get ltEmptyNoMatchTitle =>
      'لا توجد نتائج مطابقة لخيارات الفلترة الحالية';

  @override
  String get ltEmptyNoneMessage =>
      'عند تسجيل أي مندوب لحضوره في الفرع، سيظهر تلقائياً هنا لتتمكن من تفعيل التتبع المباشر.';

  @override
  String get ltEmptyNoMatchMessage =>
      'جرّب البحث باسم آخر أو تغيير خيارات الفلترة المحددة.';

  @override
  String get ltSearchHint => 'بحث باسم المندوب أو الفرع أو الهاتف...';

  @override
  String get ltFilterAllStatuses => 'جميع الحالات';

  @override
  String get ltFilterTrackingActive => 'التتبع مفعّل';

  @override
  String get ltFilterInside => 'داخل النطاق';

  @override
  String get ltFilterOutside => 'خارج النطاق';

  @override
  String get ltFilterOfflineOrNotCheckedIn => 'غير متصل / لم يسجل';

  @override
  String ltLabelWithCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String get ltFilterByStatus => 'فلترة حسب الحالة';

  @override
  String get ltFilterByBranch => 'فلترة حسب الفرع';

  @override
  String ltDisableAllCount(int count) {
    return 'إيقاف التتبع للجميع ($count)';
  }

  @override
  String ltEnableAllCount(int count) {
    return 'تفعيل التتبع للجميع ($count)';
  }

  @override
  String get ltEmptyMapNoneTitle => 'لا يوجد مناديب حاضرون الآن';

  @override
  String get ltEmptyMapNoMatchTitle => 'لا توجد نتائج مطابقة للفلترة الحالية';

  @override
  String get ltEmptyMapNoMatchMessage =>
      'غيّر البحث أو الفلترة لعرض المناديب على الخريطة.';

  @override
  String get ltEmptyMapNoBranches =>
      'سيظهر المناديب على الخريطة عند تسجيل حضورهم.';

  @override
  String get ltEmptyMapWithBranches =>
      'تظهر فروع الشركة على الخريطة، وسيظهر المناديب عند تسجيل حضورهم.';

  @override
  String ltDetailedList(int count) {
    return 'قائمة تفصيلية ($count)';
  }

  @override
  String ltInsideZoneCount(int count) {
    return '$count داخل النطاق';
  }

  @override
  String ltOutsideZoneCount(int count) {
    return '$count خارج النطاق';
  }

  @override
  String ltInsideShortCount(int count) {
    return '$count داخل';
  }

  @override
  String ltOutsideShortCount(int count) {
    return '$count خارج';
  }

  @override
  String get ltStatTracking => 'التتبع';

  @override
  String get ltStatInside => 'داخل';

  @override
  String get ltLoadErrorTitle => 'تعذّر تحميل التتبع المباشر';

  @override
  String get ltLoadErrorMessage =>
      'حدث خطأ أثناء جلب بيانات المناديب. تأكد من الاتصال ثم أعد المحاولة.';

  @override
  String get ltStillLoadingTitle => 'ما زلنا نحمّل المناديب';

  @override
  String get ltStillLoadingMessage =>
      'الاتصال بطيء ولم تصل البيانات من الخادم بعد. تأكد من الاتصال ثم أعد المحاولة.';

  @override
  String get ltMismatchLabel => 'موقع غير مطابق';

  @override
  String get ltMismatchTooltip =>
      'حالة الموقع المرسلة من جهاز المندوب لا تطابق حساب الخادم من موقع الفرع';

  @override
  String get ltMockDetected => 'تم رصد استخدام تطبيق موقع وهمي!';

  @override
  String get ltMockClearHint => 'دوس عشان تشيل العلامة بعد المراجعة';

  @override
  String get ltMockClearTitle => 'تشيل علامة الموقع الوهمي؟';

  @override
  String ltMockClearBody(String name) {
    return 'راجعت موقف $name؟ العلامة هتختفي، وهترجع تاني لو التطبيق شاف موقع وهمي.';
  }

  @override
  String get ltMockClearAction => 'شيل العلامة';

  @override
  String ltBatteryTooltip(String level) {
    return 'نسبة شحن البطارية: $level';
  }

  @override
  String get ltNotAvailable => 'غير متوفر';

  @override
  String get ltSpeedTooltip => 'سرعة التحرك الحالية';

  @override
  String ltSpeedKm(String speed) {
    return '$speed كم';
  }

  @override
  String get ltMotionMoving => 'حالة الحركة: متحرك';

  @override
  String get ltMotionStopped => 'حالة الحركة: متوقف';

  @override
  String ltLastSignalTooltip(String time) {
    return 'توقيت آخر إشارة: $time';
  }

  @override
  String ltTrackingStale(String time) {
    return 'التتبع واقف • $time';
  }

  @override
  String ltTrackingStaleTooltip(String time) {
    return 'مفيش إشارة من موبايل المندوب من $time. لو التطبيق عنده في الخلفية، التتبع بيرجع أول ما يفتحه.';
  }

  @override
  String get ltCall => 'اتصال هاتفي';

  @override
  String get ltWhatsApp => 'واتساب';

  @override
  String get ltCenterRoute => 'توسيط المسار على الخريطة';

  @override
  String get ltShowOnMap => 'عرض على الخريطة';

  @override
  String get ltRefreshSignal => 'تحديث الإشارة';

  @override
  String get ltSwipeHint => 'اسحب أفقياً لعرض كافة بيانات الجدول';

  @override
  String get ltColDelegate => 'المندوب';

  @override
  String get ltColBranch => 'الفرع';

  @override
  String get ltColAttendance => 'الحضور';

  @override
  String get ltColZone => 'نطاق التواجد';

  @override
  String get ltColTracking => 'حالة التتبع';

  @override
  String get ltColLive => 'القياسات الحية';

  @override
  String get ltColActions => 'إجراءات';

  @override
  String get ltShowDelegateOnMap => 'عرض التتبع المباشر للمندوب على الخريطة';

  @override
  String get ltUnspecified => 'غير محدد';

  @override
  String ltSpeedKmh(String speed) {
    return '$speed كم/س';
  }

  @override
  String get ltCallPhone => 'اتصال هاتفياً';

  @override
  String get ltMessageWhatsApp => 'مراسلة عبر واتساب';

  @override
  String get ltShowLiveOnMap => 'عرض التتبع المباشر على الخريطة';

  @override
  String get ltRequestLocation => 'طلب تحديث الموقع';

  @override
  String get ltRouteToday => 'مسار اليوم';

  @override
  String ltPointsCount(int count) {
    return '$count نقطة';
  }

  @override
  String ltDistanceKm(String distance) {
    return '$distance كم';
  }

  @override
  String get ltCenterRouteAndDelegate => 'توسيط نطاق المسار والمندوب';

  @override
  String get ltCloseRoute => 'إغلاق المسار';

  @override
  String ltDelegatesCount(int count) {
    return 'المناديب ($count)';
  }

  @override
  String ltPresentDelegatesCount(int count) {
    return 'المناديب الحاضرين ($count)';
  }

  @override
  String ltMarkerBranch(String branch) {
    return 'فرع: $branch';
  }

  @override
  String ltMarkerRadius(int meters) {
    return 'نطاق الأمان: $meters متر';
  }

  @override
  String get ltMarkerStart => 'نقطة الانطلاق (البداية)';

  @override
  String ltMarkerOutside(int meters) {
    return 'خارج النطاق بـ $meters متر';
  }

  @override
  String get ltMarkerOffline => 'غير متصل بالشبكة / لم يسجل';

  @override
  String ltMarkerInside(int meters) {
    return 'داخل النطاق ($metersم)';
  }

  @override
  String get ltCenterLocal => 'توسيط النطاق المحلي (المحافظة/المندوب)';

  @override
  String get ltRefreshNow => 'تحديث فوري';

  @override
  String get ltPresentDelegates => 'المناديب الحاضرين';

  @override
  String ltCheckedInToday(int count) {
    return '$count مندوب مسجل حضور اليوم';
  }

  @override
  String get ltPanelSearchHint => 'بحث بالاسم أو الفرع...';

  @override
  String ltAllCount(int count) {
    return 'الكل ($count)';
  }

  @override
  String ltInsideCountShort(int count) {
    return 'داخل ($count)';
  }

  @override
  String ltOutsideCountShort(int count) {
    return 'خارج ($count)';
  }

  @override
  String ltOfflineCount(int count) {
    return 'غير متصل ($count)';
  }

  @override
  String get ltNoCheckInsYet => 'لم يتم تسجيل حضور أي مندوب اليوم بعد';

  @override
  String get ltNoSearchResults => 'لا توجد نتائج مطابقة للبحث';

  @override
  String get ltRefreshList => 'تحديث القائمة';

  @override
  String ltOutsideZoneMeters(int meters) {
    return 'خارج النطاق ($metersم)';
  }

  @override
  String ltInsideZoneMeters(int meters) {
    return 'داخل النطاق ($metersم)';
  }

  @override
  String ltCallDelegate(String phone) {
    return 'اتصال هاتفي بالمندوب ($phone)';
  }

  @override
  String get ltLocateOnMap => 'تحديد الموقع على الخريطة';

  @override
  String get ltColorGuide => 'دليل الألوان';

  @override
  String get sppDeleteTitle => 'تأكيد حذف إذن التصوير';

  @override
  String sppDeleteBody(String company) {
    return 'هل أنت متأكد من رغبتك في حذف إذن التصوير لشركة \"$company\" نهائياً؟\n\nسيتم حذف هذا الإذن وجميع الصور الميدانية المرفوعة داخله بشكل نهائي لا يمكن التراجع عنه.';
  }

  @override
  String get sppDeleteForever => 'حذف نهائي';

  @override
  String get sppMonthlyArchiveTooltip => 'الأرشيف الشهري لصور الشركة';

  @override
  String get sppHeaderTitle => 'منظومة تصوير العروض والتقارير';

  @override
  String get sppHeaderSubtitle =>
      'توثيق العروض الميدانية للمشرف ومتابعة تقارير المناديب';

  @override
  String get sppTakePhoto => 'التقاط صورة';

  @override
  String get sppMonthlyArchive => 'الأرشيف الشهري';

  @override
  String sppFilterAll(int count) {
    return 'الكل ($count)';
  }

  @override
  String sppFilterActive(int count) {
    return 'النشطة ($count)';
  }

  @override
  String sppFilterPending(int count) {
    return 'المعلقة ($count)';
  }

  @override
  String sppFilterExpired(int count) {
    return 'المنتهية ($count)';
  }

  @override
  String get sppPullToLoad => 'اضغط على تحديث لجلب البيانات.';

  @override
  String get sppRequestPermission => 'طلب إذن تصوير';

  @override
  String get sppNoMatch => 'لا توجد أذونات تطابق هذا الفلتر';

  @override
  String get sppEmptyTitle => 'لا توجد أذونات تصوير مسجلة';

  @override
  String get sppEmptyMessage => 'اضغط على الزر بالأسفل لطلب إذن جديد لشركتك.';

  @override
  String get sppStatusApproved => 'مقبول';

  @override
  String get sppStatusRejected => 'مرفوض';

  @override
  String get sppStatusPending => 'معلق';

  @override
  String get sppEnabled => 'مفعّل';

  @override
  String get sppDisabled => 'معطّل';

  @override
  String sppAllowedPeriod(int days) {
    return 'الفترة المصرحة ($days يوم):';
  }

  @override
  String sppDateRange(String start, String end) {
    return 'من: $start  -  إلى: $end';
  }

  @override
  String sppDepartment(String department) {
    return 'القسم: $department';
  }

  @override
  String get sppDeleteTooltip => 'حذف الإذن نهائياً';

  @override
  String get sppActions => 'إجراءات الإذن:';

  @override
  String get sppViewPhotos => 'عرض الصور';

  @override
  String get sppAlreadyActive =>
      'يوجد بالفعل إذن تصوير فعال أو معلق قيد المراجعة لهذه الشركة. لا يمكن تقديم طلب جديد حتى انتهاء الإذن الحالي.';

  @override
  String sppApprovedBranches(int count) {
    return 'الفروع المعتمدة ($count)';
  }

  @override
  String sppRequestedBranches(int count) {
    return 'الفروع المطلوبة ($count)';
  }

  @override
  String get sppNoRequestedBranches => 'مفيش فروع مطلوبة';

  @override
  String get sppNoApprovedBranches => 'لا توجد فروع معتمدة';

  @override
  String get sppShowLess => 'عرض أقل';

  @override
  String get sppShowMore => 'عرض المزيد';

  @override
  String get listSeparator => '، ';

  @override
  String get reqToTimeAfterFrom => 'وقت النهاية لازم يكون بعد وقت البداية';

  @override
  String get hrExcuseApprove => 'اعتماد الطلب';

  @override
  String hrExcuseApprovedSnack(String name) {
    return 'تم اعتماد طلب \"$name\" بنجاح';
  }

  @override
  String hrExcuseApproveFailed(String error) {
    return 'فشل في اعتماد الطلب: $error';
  }

  @override
  String hrExcuseRejectedSnack(String name) {
    return 'تم رفض طلب \"$name\"';
  }

  @override
  String get supDelAllStatusesHint => 'كل الحالات';

  @override
  String supDelAllChainsCount(int count) {
    return 'جميع السلاسل ($count)';
  }

  @override
  String supDelAllStatusesCount(int count) {
    return 'جميع الحالات ($count)';
  }

  @override
  String get supDelFollowUpRequests =>
      'متابعة طلبات الاعتمادات والمناديب الجدد (قيد الانتظار / المعتمدة)';

  @override
  String get supDelActionsTooltip => 'إجراءات المندوب';

  @override
  String get supDelSuspendTitle => 'إيقاف المندوب';

  @override
  String get supDelReactivateTitle => 'إعادة تفعيل المندوب';

  @override
  String supDelSuspendBody(String name) {
    return 'هل تريد إيقاف المندوب \"$name\"؟\n\nسيتم إيقاف حساب المندوب وتسجيل خروجه. إذا كان عليه إيقاف آخر (مثل انتهاء الاشتراك) فسيبقى موقوفاً حتى تُرفع كل أسباب الإيقاف.';
  }

  @override
  String supDelReactivateBody(String name) {
    return 'هل تريد إعادة تفعيل المندوب \"$name\"؟\n\nسيتم رفع إيقاف الإدارة فقط. إذا كان المندوب موقوفاً لسبب آخر (مثل انتهاء الاشتراك) فسيبقى موقوفاً.';
  }

  @override
  String get supDelConfirmSuspend => 'تأكيد إيقاف';

  @override
  String get supDelConfirmReactivate => 'تأكيد إعادة تفعيل';

  @override
  String get supDelOutOfScope => 'هذا المندوب خارج نطاق صلاحيتك.';

  @override
  String get supDelHoldNotAllowed => 'لا يمكنك رفع هذا الإيقاف.';

  @override
  String get supDelHoldSeededNotAllowed =>
      'هذا الإيقاف قديم وسببه غير معروف، ويرفعه الدعم الفني أو مدير النظام فقط.';

  @override
  String get supDelHoldMissingStillSuspended =>
      'هذا الإيقاف غير موجود. المندوب ما زال موقوفاً لسبب آخر.';

  @override
  String get supDelHoldMissing => 'هذا الإيقاف غير موجود على حساب المندوب.';

  @override
  String get supDelHoldNoPermission =>
      'ليس لديك صلاحية إيقاف أو إعادة تفعيل هذا المندوب.';

  @override
  String get supDelHoldCallerInactive => 'حسابك غير نشط.';

  @override
  String get supDelHoldStatusNotActionable =>
      'لا يمكن تغيير حالة هذا المندوب حالياً.';

  @override
  String get supDelHoldFailed => 'تعذر إتمام العملية. حاول مرة أخرى.';

  @override
  String get supDelSuspendedDone => 'تم إيقاف المندوب.';

  @override
  String get supDelAdminHoldLiftedStillSuspended =>
      'تم رفع إيقاف الإدارة. المندوب ما زال موقوفاً لسبب آخر.';

  @override
  String get supDelReactivatedDone => 'تم إعادة تفعيل المندوب.';

  @override
  String get supDelForceLogoutTitle => 'تسجيل خروج إجباري';

  @override
  String supDelForceLogoutBody(String name) {
    return 'هل تريد إجبار المندوب \"$name\" على تسجيل الخروج؟\n\nسيتم إعادته لشاشة تسجيل الدخول لإدخال رقم الهاتف والرقم القومي للتحقق من شركته الحالية وتحديث بياناته.';
  }

  @override
  String get supDelForceLogoutConfirm => 'تأكيد الخروج الإجباري';

  @override
  String supDelForceLogoutDone(String name) {
    return 'تم تسجيل خروج المندوب \"$name\" بنجاح.';
  }

  @override
  String get supDelForceLogoutFailed => 'فشل تنفيذ تسجيل الخروج الإجباري';

  @override
  String get supDelForceLogoutNotFound => 'المندوب ده مش موجود في الشركة دي.';

  @override
  String get supDelForceLogoutNotAllowed =>
      'مش مسموح لك تعمل خروج إجباري للمندوب ده.';

  @override
  String get supDelForceLogoutSignIn => 'سجّل دخول تاني وبعدين جرّب.';

  @override
  String get supDelForceLogoutMissingData =>
      'بيانات المندوب ناقصة، فمش هينفع نعمل له خروج إجباري.';

  @override
  String get supDelForceLogoutRetry => 'حصلت مشكلة في السيرفر، حاول تاني.';

  @override
  String get supDelForceLogoutNetwork =>
      'تعذر إنهاء الجلسة. تأكد من الاتصال بالإنترنت.';

  @override
  String get supDelForceLogoutServiceMissing =>
      'الخدمة دي مش متاحة لسه، حاول بعدين.';

  @override
  String supDelForceLogoutSingleCopy(String name) {
    return 'اتعمل خروج للمندوب \"$name\" من النسخة دي بس، الرقم القومي ناقص أو مش مطابق';
  }

  @override
  String supDelLinkedChainsCount(int count) {
    return 'السلاسل والمنظمات التابع لها ($count)';
  }

  @override
  String get supDelPrimaryChip => 'الأساسية';

  @override
  String get supDelMenuEdit => 'تعديل البيانات';

  @override
  String get supDelMenuEditHint => 'الاسم أو الموبايل أو الصور';

  @override
  String get supDelMenuPenalty => 'إضافة جزاء';

  @override
  String get supDelMenuPenaltyHint => 'بيتسجل على طول ويتخصم من المرتب';

  @override
  String get supDelMenuSuspend => 'إيقاف المندوب';

  @override
  String get supDelMenuSuspendHint => 'بيوقف الحساب ويسجّل خروجه';

  @override
  String get supDelMenuReactivate => 'إعادة تفعيل';

  @override
  String get supDelMenuReactivateHint => 'بيرفع إيقاف الإدارة بس';

  @override
  String get supDelMenuForceLogout => 'خروج إجباري';

  @override
  String get supDelMenuForceLogoutHint => 'للتحقق من الشركة';

  @override
  String get supDelMenuDeleteRequest => 'طلب حذف';

  @override
  String get supDelMenuDeleteRequestHint =>
      'طلب للإدارة العليا بحذف المندوب نهائياً';

  @override
  String get editDlgTitle => 'تعديل بيانات المندوب';

  @override
  String get editDlgFallbackName => 'مندوب';

  @override
  String get editDlgNameRequired => 'الاسم مطلوب';

  @override
  String get editDlgPhoneLabel => 'رقم الموبايل';

  @override
  String get editDlgPhoneHelper => 'سيتم رفض الرقم إن كان مسجلاً لمندوب آخر';

  @override
  String get editDlgPhoneRequired => 'رقم الموبايل مطلوب';

  @override
  String get editDlgPhoneIncomplete => 'رقم الموبايل غير مكتمل';

  @override
  String get editDlgPersonalPhoto => 'الصورة الشخصية';

  @override
  String get editDlgPersonalPhotoHint =>
      'اختيار صورة جديدة يستبدل الصورة الحالية مباشرة';

  @override
  String get editDlgIdFront => 'صورة البطاقة الأمامية';

  @override
  String get editDlgIdFrontHint => 'وجه بطاقة الرقم القومي';

  @override
  String get editDlgIdBack => 'صورة البطاقة الخلفية';

  @override
  String get editDlgIdBackHint => 'ظهر بطاقة الرقم القومي';

  @override
  String get editDlgIdNumber => 'الرقم القومي';

  @override
  String get editDlgNotAvailable => 'غير متوفر';

  @override
  String get editDlgIdLockedNote =>
      'لا يمكن تعديل الرقم القومي مباشرة. أرسل طلباً للإدارة العليا أو الدعم الفني للاعتماد.';

  @override
  String get editDlgRequestIdChange => 'طلب تعديل الرقم القومي';

  @override
  String get editDlgSaving => 'جاري الحفظ...';

  @override
  String get editDlgChoose => 'اختيار';

  @override
  String get editDlgNoChanges => 'لم يتم تغيير أي بيان.';

  @override
  String get editDlgImagesFailed => 'تعذر رفع الصور. حاول مرة أخرى.';

  @override
  String get editDlgSaved => 'تم حفظ تعديلات المندوب في كل السلاسل.';

  @override
  String get editDlgSaveFailed => 'تعذر حفظ التعديلات. حاول مرة أخرى.';

  @override
  String get editDlgTextSavedImagesFailed =>
      'تم حفظ الاسم ورقم الموبايل، وتعذر رفع الصور. حاول رفع الصور مرة أخرى.';

  @override
  String get editDlgImageUnreadable => 'تعذر قراءة الصورة.';

  @override
  String get editDlgIdRequestSent =>
      'تم إرسال طلب تعديل الرقم القومي للإدارة العليا.';

  @override
  String get delDlgSent =>
      'تم إرسال طلب حذف المندوب إلى الإدارة العليا (Super Admin) للاعتماد بنجاح.';

  @override
  String get delDlgTitle => 'طلب حذف المندوب من المنظومة';

  @override
  String get delDlgSubtitle =>
      'إرسال طلب رسمي للإدارة العليا لاعتماد الحذف النهائي';

  @override
  String get delDlgInfo =>
      'بعد إرسال الطلب، ستراجعه الإدارة العليا (Super Admin)، وعند اعتماده يُحذف المندوب وبياناته من جميع السلاسل.';

  @override
  String get delDlgReasonLabel => 'سبب طلب الحذف (اختياري)';

  @override
  String get delDlgReasonHint =>
      'اكتب سبب الحذف (مثال: انتهاء فترة العمل، استقالة، مخالفة...)';

  @override
  String get delDlgSubmit => 'إرسال طلب الحذف';

  @override
  String afContactOfficial(String company) {
    return 'مسؤول $company';
  }

  @override
  String get afCompanySupervisor => 'مشرف الشركة';

  @override
  String get afDirectSupervisorOfDelegate => 'المشرف المباشر للمندوب';

  @override
  String get afDirectSupervisor => 'المشرف المباشر';

  @override
  String get afCompanyAdmin => 'مسؤول الشركة';

  @override
  String get afContactsSheetTitle => 'مشرفو ومسؤولو الشركة';

  @override
  String afContactsSheetCompany(String company, int count) {
    return 'شركة: $company ($count أرقام متاحة)';
  }

  @override
  String afContactsSheetCount(int count) {
    return 'قائمة الأرقام المتاحة ($count)';
  }

  @override
  String get afClose => 'إغلاق';

  @override
  String get afContactAvatarFallback => 'م';

  @override
  String get afCall => 'اتصال هاتفي';

  @override
  String get afWhatsApp => 'مراسلة عبر واتساب';

  @override
  String get afFetchingContacts => 'جاري جلب أرقام مشرفي الشركة...';

  @override
  String afNoContactsForCompany(String company) {
    return 'لم يتم العثور على أرقام مسجلة لمشرفي شركة ($company).';
  }

  @override
  String get afNoContacts => 'لم يتم العثور على أرقام مسجلة لمشرفي الشركة.';

  @override
  String get afCallDelegate => 'اتصال بالمندوب';

  @override
  String afCallingSupervisor(String name, String phone) {
    return 'الاتصال بمشرف الشركة ($name): $phone';
  }

  @override
  String get afNoLogsToExport => 'لا توجد سجلات لتصديرها حالياً';

  @override
  String get afCsvIndex => 'م';

  @override
  String get afCsvDelegateName => 'اسم المندوب';

  @override
  String get afCsvPhone => 'رقم الهاتف';

  @override
  String get afCsvDevice => 'الجهاز المستخدم';

  @override
  String get afCsvCompany => 'اسم الشركة';

  @override
  String get afCsvBranch => 'الفرع المرصود';

  @override
  String get afCsvAttemptTime => 'تاريخ وتوقيت المحاولة';

  @override
  String get afCsvCoords => 'الإحداثيات المرصودة (Lat, Lng)';

  @override
  String get afCsvLat => 'خط العرض (Latitude)';

  @override
  String get afCsvLng => 'خط الطول (Longitude)';

  @override
  String get afCsvMapLink => 'رابط خرائط جوجل (Google Maps)';

  @override
  String get afCsvNetwork => 'موقع اتصال الإنترنت الفعلي (ISP & Location)';

  @override
  String get afCsvIp => 'عنوان الـ IP';

  @override
  String get afCsvActionType => 'نوع العملية';

  @override
  String get afCsvStatus => 'حالة الرصد';

  @override
  String get afCsvStatusBlocked => 'محظورة (Fake GPS)';

  @override
  String afCsvShareText(String date) {
    return 'تقرير سجلات كشف التزييف والأمان (Fake GPS Audit Report) - $date';
  }

  @override
  String afExportError(String error) {
    return 'حدث خطأ أثناء تصدير الملف: $error';
  }

  @override
  String get afUnspecified => 'غير محدد';

  @override
  String get afUnknown => 'غير معروف';

  @override
  String get afDelegateIdMissing => 'تعذر تحديد معرف المندوب';

  @override
  String get afUnbindDeviceTitle => 'فك ربط الجهاز';

  @override
  String afUnbindDeviceConfirm(String name) {
    return 'هل أنت متأكد من فك ربط جهاز المندوب \"$name\"؟';
  }

  @override
  String get afUnbindDeviceInfo =>
      'سيتمكن المندوب من ربط جهازه الجديد تلقائياً بمجرد تسجيل دخوله القادم.';

  @override
  String get afCancel => 'إلغاء';

  @override
  String get afConfirmUnbind => 'تأكيد فك الربط';

  @override
  String afUnbindDeviceDone(String name) {
    return 'تم فك ربط جهاز المندوب \"$name\" بنجاح. يستطيع الآن الدخول من هاتفه الجديد.';
  }

  @override
  String afUnbindDeviceError(String error) {
    return 'حدث خطأ أثناء فك الربط: $error';
  }

  @override
  String get afLogIdMissing => 'تعذر تحديد معرف السجل الأمني';

  @override
  String get afDeleteLogTitle => 'حذف السجل الأمني';

  @override
  String afDeleteLogConfirm(String name) {
    return 'هل أنت متأكد من حذف سجل المخالفة الأمني للمندوب \"$name\"؟';
  }

  @override
  String get afConfirmDelete => 'تأكيد الحذف';

  @override
  String get afDeleteLogDone => 'تم حذف السجل الأمني بنجاح';

  @override
  String afDeleteLogError(String error) {
    return 'حدث خطأ أثناء الحذف: $error';
  }

  @override
  String get afUnspecifiedDevice => 'جهاز غير محدد';

  @override
  String afDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أيام',
      two: 'يومان (2)',
      one: 'يوم واحد (1)',
    );
    return '$_temp0';
  }

  @override
  String afIncidentDetected(String device) {
    return 'تم رصد محاولة تزييف موقع جغرافي (Fake GPS) بواسطة جهاز ($device)';
  }

  @override
  String afIncidentDuring(String action) {
    return ' أثناء $action';
  }

  @override
  String afIncidentAtBranch(String branch) {
    return ' بفرع $branch';
  }

  @override
  String afIncidentOnDate(String date) {
    return ' بتاريخ $date';
  }

  @override
  String afIncidentNetwork(String location) {
    return '، مع رصد اتصاله بالإنترنت من موقع ($location)';
  }

  @override
  String afIncidentDays(String days) {
    return '، مع توثيق رصد تزييف الموقع للمندوب في ($days منفصلة)';
  }

  @override
  String get afIncidentEnd =>
      '، وتم اعتراض الإحداثيات وتوثيق الواقعة في سجل الأمان.';

  @override
  String get afTitle => 'سجل الأمان وكشف التزييف';

  @override
  String get afRefresh => 'تحديث';

  @override
  String get afExportExcel => 'تصدير إكسيل';

  @override
  String afSearchResults(String query, int count) {
    return 'نتائج البحث عن: \"$query\" ($count سجل)';
  }

  @override
  String get afClear => 'إلغاء';

  @override
  String afDetectedViolations(int count) {
    return 'سجلات محاولات التزييف المكتشفة ($count)';
  }

  @override
  String get afLogClean => 'سجل الأمان نظيف تماماً';

  @override
  String get afLogCleanBody =>
      'لم يتم تسجيل أي محاولات لاستخدام برامج Fake Location مطابقة للبحث المحدد.';

  @override
  String get afMonitorTitle => 'منظومة كشف التزييف والأمان';

  @override
  String get afMonitorSubtitle =>
      'رصد محاولات الـ Fake GPS وبصمات الأجهزة المخالفة';

  @override
  String get afStatTotal => 'إجمالي المحاولات';

  @override
  String get afStatToday => 'اليوم';

  @override
  String get afStatDelegates => 'المناديب';

  @override
  String get afStatDevices => 'الأجهزة';

  @override
  String get afColDelegate => 'المندوب / الموظف';

  @override
  String get afColBranch => 'الفرع والشركة';

  @override
  String get afColDevice => 'الجهاز والشبكة';

  @override
  String get afColAttempt => 'توقيت المحاولة والموقع';

  @override
  String get afColActions => 'الإجراءات والقرارات';

  @override
  String get afUnspecifiedDelegate => 'مندوب غير محدد';

  @override
  String get afUnknownDevice => 'جهاز غير معروف';

  @override
  String get afBlocked => 'محظورة';

  @override
  String afOperation(String action) {
    return 'العملية: $action';
  }

  @override
  String get afViewOnMap => 'عرض الموقع على الخريطة';

  @override
  String afCallCompanySupervisor(String company) {
    return 'اتصال بمشرف الشركة ($company)';
  }

  @override
  String get afTheCompany => 'الشركة';

  @override
  String get afWhatsAppDelegate => 'مراسلة المندوب عبر واتساب';

  @override
  String get afIssuePenalty => 'تطبيق مخالفة وغرامة للمندوب';

  @override
  String get afUnbindDelegateDevice => 'فك ربط جهاز المندوب';

  @override
  String get afDeleteLog => 'حذف السجل';

  @override
  String afDeviceUsed(String device) {
    return 'الجهاز المستخدم: $device';
  }

  @override
  String afBranchLabel(String branch) {
    return 'الفرع: $branch';
  }

  @override
  String afCompanyLabel(String company) {
    return 'الشركة: $company';
  }

  @override
  String get afAttemptTimeLabel => 'توقيت المحاولة: ';

  @override
  String get afCoordsLabel => 'الإحداثيات المرصودة: ';

  @override
  String get afShowOnMap => 'عرض بالخريطة';

  @override
  String get afNetworkLabel => 'اتصال الإنترنت الفعلي: ';

  @override
  String get afActionTypeLabel => 'نوع العملية: ';

  @override
  String get afTabViolations => 'سجلات كشف التزييف';

  @override
  String get afTabDevices => 'ربط أجهزة المناديب';

  @override
  String get afSectionsTitle => 'أقسام الرقابة';

  @override
  String get afSectionsSubtitle => 'سجلات الاحتيال والأجهزة';

  @override
  String get afSearchHint => 'بحث بالمندوب، الشركة، الفرع، أو نوع الجهاز...';

  @override
  String get afClearSearch => 'مسح البحث';

  @override
  String get afRunSearch => 'تنفيذ البحث';

  @override
  String get afFilterBranches => 'تصفية الفروع';

  @override
  String get afAllDetectedBranches => 'جميع الفروع المرصودة';

  @override
  String afAllBranchesCount(int count) {
    return 'جميع الفروع ($count)';
  }

  @override
  String get afBindingTitle => 'منظومة قفل وربط أجهزة المناديب';

  @override
  String get afBindingSubtitle =>
      'حساب كل مندوب مقترن بهاتفه المعتمد لمنع تبادل الحسابات';

  @override
  String get afStatBound => 'مقترنة';

  @override
  String get afStatAvailable => 'متاحة';

  @override
  String get afStatUnbindRequests => 'طلبات فك';

  @override
  String get afDeviceSearchHintRequests => 'بحث بالاسم، الهاتف، أو الجهاز...';

  @override
  String get afDeviceSearchHintAll =>
      'بحث بالاسم، الهاتف، الشركة، أو الجهاز...';

  @override
  String get afSearch => 'بحث';

  @override
  String afDeviceSearchResultsRequests(String query, int count) {
    return 'نتائج البحث عن: \"$query\" ($count طلب)';
  }

  @override
  String afDeviceSearchResultsDelegates(String query, int count) {
    return 'نتائج البحث عن: \"$query\" ($count مندوب)';
  }

  @override
  String afUnbindRequestsCount(int count) {
    return 'طلبات فك الارتباط ($count)';
  }

  @override
  String afPendingCount(int count) {
    return '$count معلق';
  }

  @override
  String afBoundDevicesCount(int count) {
    return 'الأجهزة المقترنة ($count)';
  }

  @override
  String get afBoundDevices => 'الأجهزة المقترنة';

  @override
  String afAvailableDevicesCount(int count) {
    return 'الأجهزة المتاحة للربط ($count)';
  }

  @override
  String get afAvailableDevices => 'الأجهزة المتاحة للربط';

  @override
  String afAllDelegatesDevicesCount(int count) {
    return 'كافة المناديب والأجهزة ($count)';
  }

  @override
  String get afAllDelegatesDevices => 'كافة المناديب والأجهزة';

  @override
  String afUnbindRequestsUnderReview(int count) {
    return 'طلبات فك الارتباط قيد المراجعة ($count)';
  }

  @override
  String get afNeedsAction => 'تتطلب اتخاذ إجراء';

  @override
  String get afNoPendingUnbind => 'لا توجد طلبات فك ارتباط معلقة حالياً';

  @override
  String get afNoMatchingUnbind => 'لا توجد طلبات فك مطابقة للبحث';

  @override
  String get afAllDevicesRegular =>
      'كافة حسابات وأجهزة المناديب منتظمة، ويمكنك استعراض وإدارة قائمة الأجهزة بالكامل.';

  @override
  String get afBrowseAllDelegates => 'استعراض كافة المناديب والأجهزة';

  @override
  String get afLoadingDevices => 'جاري تحميل بيانات أجهزة المناديب...';

  @override
  String get afTapToLoadDevices => 'اضغط لتحميل بيانات أجهزة المناديب';

  @override
  String get afLoadNow => 'تحميل البيانات الآن';

  @override
  String afDelegatesListCount(int count) {
    return 'قائمة المناديب وحالة الأجهزة ($count)';
  }

  @override
  String get afRefreshDelegates => 'تحديث بيانات المناديب';

  @override
  String get afNoMatchingDelegates => 'لا يوجد مناديب مطابقين للبحث';

  @override
  String get afDelegate => 'مندوب';

  @override
  String get afBoundNow => 'الجهاز المقترن حالياً: ';

  @override
  String get afRequestedDevice => 'الجهاز الجديد المطلوب: ';

  @override
  String afReason(String reason) {
    return 'السبب: $reason';
  }

  @override
  String afRequestDate(String date) {
    return 'تاريخ الطلب: $date';
  }

  @override
  String get afTheDelegate => 'المندوب';

  @override
  String afApproveUnbindBody(String name) {
    return 'هل تريد الموافقة على طلب فك ارتباط جهاز \"$name\"؟\n\nسيتم إزالة قفل الجهاز القديم، وإرسال إشعار للمندوب ليتمكن من تسجيل الدخول من جهازه الجديد واعتماده تلقائياً.';
  }

  @override
  String afApproveUnbindDone(String name) {
    return 'تمت الموافقة وفك ارتباط جهاز \"$name\" بنجاح';
  }

  @override
  String afApproveUnbindError(String error) {
    return 'حدث خطأ أثناء فك الارتباط: $error';
  }

  @override
  String afRejectUnbindBody(String name) {
    return 'هل أنت متأكد من رفض طلب فك الارتباط للمندوب \"$name\"؟';
  }

  @override
  String get afRejectReasonLabel => 'سبب الرفض (اختياري)';

  @override
  String get afRejectReasonHint => 'مثال: يلزم مراجعة الإدارة أولاً';

  @override
  String afRejectUnbindDone(String name) {
    return 'تم رفض طلب فك ارتباط \"$name\"';
  }

  @override
  String afRejectUnbindError(String error) {
    return 'حدث خطأ أثناء رفض الطلب: $error';
  }

  @override
  String afBoundDevice(String device) {
    return 'الجهاز المقترن: $device';
  }

  @override
  String afBoundDate(String date) {
    return 'تاريخ الاعتماد: $date';
  }

  @override
  String get afAvailableToBind =>
      'متاح للربط: سيتم اعتماد أول هاتف يسجل منه المندوب تلقائياً.';

  @override
  String get afActionCheckInOut => 'تسجيل حضور/انصراف';

  @override
  String get afActionCheckInOutAlt => 'تسجيل الحضور/الانصراف';

  @override
  String get afActionCheckIn => 'تسجيل حضور';

  @override
  String get afActionCheckOut => 'تسجيل انصراف';

  @override
  String get afActionGeofenceCheck => 'فحص النطاق الجغرافي';

  @override
  String get afActionAutoBranch => 'تحديد الفرع تلقائياً';

  @override
  String get afActionUnauthorizedDeviceLogin =>
      'محاولة تسجيل دخول من جهاز غير مصرح به';

  @override
  String get afActionEndDelegateSession => 'إنهاء جلسة مندوب (فردي)';

  @override
  String get afActionEndCompanySessions => 'إنهاء جلسات شركة كاملة (جماعي)';

  @override
  String get afActionGlobalReset =>
      'خروج طارئ عام لجميع المناديب (Global Reset)';

  @override
  String get afBranchDeviceSwitchAttempt => 'محاولة تبديل جهاز';

  @override
  String get duApprove => 'فك الارتباط';

  @override
  String get duReject => 'رفض';

  @override
  String get duConfirmReject => 'رفض';

  @override
  String get duApproveTitle => 'فك الارتباط؟';

  @override
  String get duRejectTitle => 'رفض الطلب؟';

  @override
  String get duCancel => 'إلغاء';

  @override
  String get duRequestClosed => 'تم إغلاق هذا الطلب بالفعل ولا يحتاج إلى قرار.';

  @override
  String get duStatusCancelled => 'ملغي';

  @override
  String get photoDeptGeneral => 'عام';

  @override
  String get photoDeptCanned => 'معلبات';

  @override
  String get photoDeptSpices => 'عطارة';

  @override
  String get photoDeptGroceryFrozen => 'بقالة ومجمدات';

  @override
  String get photoDeptSweets => 'حلويات';

  @override
  String get photoDeptDetergents => 'منظفات';

  @override
  String get photoDeptBeauty => 'تجميل';

  @override
  String get photoDeptPaper => 'ورقيات';

  @override
  String get photoDeptComputers => 'الكمبيوتر ومستلزماته';

  @override
  String get photoDeptClothingFurnishings => 'قسم الملابس والمفروشات';

  @override
  String get photoDeptHomeAppliances => 'ادوات واجهزة منزلية';

  @override
  String get photoReqDepartmentHint => 'اختر القسم (إرشادات التصوير)';

  @override
  String photoReqStartDateToday(String date) {
    return 'تاريخ البداية (اليوم): $date';
  }

  @override
  String photoReqEndDateAuto(String date) {
    return 'تاريخ النهاية تلقائياً: $date';
  }

  @override
  String photoReqAppliesChainBranches(String chain) {
    return 'سيتم تطبيق إذن التصوير تلقائياً على كافة فروع ($chain) فقط.';
  }

  @override
  String photoReqBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فرع',
      many: '$count فرع',
      few: '$count فروع',
      two: 'فرعين',
      one: 'فرع واحد',
      zero: 'مفيش فروع',
    );
    return '$_temp0';
  }

  @override
  String get photoReqSubmitForApproval => 'إرسال الطلب للاعتماد';

  @override
  String get photoReqBranchesLoadFailed =>
      'تعذّر تحميل فروع السلسلة، ولا يمكن إرسال الطلب. حاول مرة أخرى.';

  @override
  String get photoReqNoBranches =>
      'لا توجد فروع لهذه السلسلة بعد، ولا يمكن إرسال الطلب.';

  @override
  String get photoReqSent => 'اتبعت طلب إذن التصوير للموافقة';

  @override
  String get approverChainAdministration => 'إدارة السلسلة';

  @override
  String get branchReportAction => 'الفرع مكانه غلط؟';

  @override
  String get branchReportSheetTitle => 'الفرع مكانه غلط؟';

  @override
  String get branchReportSheetIntro =>
      'اختار الفرع اللي إنت واقف فيه دلوقتي. المشرف هيراجع البلاغ، ومكان الفرع مش هيتغير غير بعد ما يتراجع.';

  @override
  String get branchReportNearest => 'الأقرب ليك';

  @override
  String get branchReportNoteLabel => 'ملاحظة (اختياري)';

  @override
  String get branchReportNoteHint => 'مثلاً: أنا واقف قدام باب الفرع';

  @override
  String get branchReportSend => 'ابعت البلاغ';

  @override
  String get branchReportChooseBranch => 'اختار الفرع الأول';

  @override
  String get branchReportSent => 'البلاغ اتبعت للمشرف';

  @override
  String get branchReportMockedWarning =>
      'موقعك جاي من برنامج تغيير مكان، والمشرف هيشوف ده.';

  @override
  String branchReportDistance(Object distance) {
    return 'على بُعد $distance حسب السيستم';
  }

  @override
  String branchReportKm(Object km) {
    return '$km كم';
  }

  @override
  String branchReportMeters(Object meters) {
    return '$meters متر';
  }

  @override
  String get branchReportAlreadyOpen =>
      'عندك بلاغ مفتوح عن الفرع ده. استنى رد المشرف.';

  @override
  String get branchReportFailed => 'البلاغ ماتبعتش. اتأكد من النت وجرّب تاني.';

  @override
  String get usageAnalyticsTitle => 'مشاركة إحصائيات الاستخدام';

  @override
  String get usageAnalyticsSubtitle =>
      'إحصائيات عن استعمال التطبيق تساعدنا نحسّنه، من غير اسمك أو رقمك أو موقعك.';

  @override
  String get privacyUsageAnalytics => 'إحصائيات الاستخدام';

  @override
  String get privacyUsageAnalyticsDesc =>
      'نسخة المتجر من التطبيق ترسل إحصائيات استخدام عن طريق Google Analytics for Firebase: الشاشات التي تُفتح، ونجاح أو فشل الدخول والحضور والانصراف والمزامنة، ونوع الإشعار الذي فُتح. ومعها نوع حسابك (مثل مندوب أو موارد بشرية) ورمز مُشفّر لشركتك يُستخدم لتجميع الأرقام فقط. لا ترسل اسمك أو رقم هاتفك أو الرقم القومي أو موقعك أو فرعك، ولا أي معرّف إعلاني. يمكنك إيقافها في أي وقت من الإعدادات، «مشاركة إحصائيات الاستخدام».';

  @override
  String adminHomeChainsRequested(int count) {
    return 'تم إرسال طلب ضم $count سلسلة للشركة. بعد الموافقة تظهر فروعها لكل المناديب النشطين المدفوع اشتراكهم.';
  }

  @override
  String get adminAttSheetTitle => 'سجل حضور وانصراف اليوم';

  @override
  String adminAttSheetCheckedIn(int count) {
    return 'الحاضرون اليوم ($count)';
  }

  @override
  String adminAttSheetAbsent(int count) {
    return 'الغائبون اليوم ($count)';
  }

  @override
  String adminAttSheetTotal(int count) {
    return 'إجمالي المناديب ($count)';
  }

  @override
  String get adminAttSheetSearchHint => 'ابحث باسم المندوب أو رقم الهاتف...';

  @override
  String get adminAttSheetEmpty => 'لا توجد بيانات مناديب تطابق هذا البحث';

  @override
  String adminAttSheetPhone(String phone) {
    return 'الهاتف: $phone';
  }

  @override
  String get adminAttSheetPresent => 'حاضر';

  @override
  String adminAttSheetCheckIn(String time) {
    return 'الحضور: $time';
  }

  @override
  String adminAttSheetCheckOut(String time) {
    return 'الانصراف: $time';
  }

  @override
  String get adminAttSheetNoCheckOut => 'لم يسجل انصراف بعد';

  @override
  String get adminAttSheetBranchPrefix => 'الفرع: ';

  @override
  String get penaltyStatusLabelPendingBranchesMarketing =>
      'بانتظار موافقة مدير تسويق الفروع';

  @override
  String get penaltyStatusLabelRejectedByBranchesMarketing =>
      'مرفوضة من مدير تسويق الفروع';

  @override
  String get penaltyStatusLabelPendingGeneralManager =>
      'بانتظار موافقة المدير العام';

  @override
  String get penaltyStatusLabelRejectedByGeneralManager =>
      'مرفوضة من المدير العام';

  @override
  String get penaltyStatusLabelIssued => 'محررة وموافق عليها';

  @override
  String get penaltyStatusLabelAcknowledged => 'تم الإشعار';

  @override
  String get penaltyStatusLabelDeducted => 'تم الخصم';

  @override
  String get penaltyStatusLabelDisputed => 'قيد الاعتراض';

  @override
  String get penaltyStatusLabelCancelled => 'ملغاة';

  @override
  String get dsrTitleAdmin => 'متابعة اعتمادات وطلبات المناديب';

  @override
  String get dsrTitleStaff => 'طلبات تسجيل واشتراك المناديب';

  @override
  String get dsrFinancialReportTooltip => 'التقرير المالي والجرد';

  @override
  String get dsrCompanyBillingTooltip => 'مستحقات الشركات';

  @override
  String get dsrLoadError => 'حدث خطأ أثناء تحميل الطلبات. حاول مرة أخرى.';

  @override
  String dsrFilterAll(String count) {
    return 'الكل $count';
  }

  @override
  String dsrFilterPending(String count) {
    return 'قيد الانتظار $count';
  }

  @override
  String dsrFilterApproved(String count) {
    return 'المعتمدة $count';
  }

  @override
  String dsrFilterRejected(String count) {
    return 'المرفوضة $count';
  }

  @override
  String get dsrSearchHint => 'البحث باسم المندوب، الشركة، أو الهاتف...';

  @override
  String dsrTotal(String count) {
    return 'الإجمالي: $count';
  }

  @override
  String get dsrEmptySearchTitle => 'لا توجد نتائج مطابقة للبحث';

  @override
  String get dsrEmptySearchSubtitle => 'جرب البحث باسم آخر أو رقم هاتف مختلف';

  @override
  String get dsrEmptyPendingTitle => 'لا توجد طلبات اشتراك معلقة حالياً';

  @override
  String get dsrEmptyPendingSubtitle =>
      'تمت مراجعة واعتماد كافة طلبات المناديب المسجلة بنجاح';

  @override
  String get dsrEmptyApprovedTitle => 'لا توجد طلبات معتمدة';

  @override
  String get dsrEmptyApprovedSubtitle =>
      'لم يتم اعتماد أي طلبات في هذه الدورة حتى الآن';

  @override
  String get dsrEmptyRejectedTitle => 'لا توجد طلبات مرفوضة';

  @override
  String get dsrEmptyRejectedSubtitle => 'سجل الطلبات المرفوضة فارغ تماماً';

  @override
  String get dsrEmptyAllTitle => 'لا توجد طلبات اشتراك';

  @override
  String get dsrEmptyAllSubtitle => 'لم يتم تقديم أي طلبات تسجيل حتى الآن';

  @override
  String get dsrShowAll => 'عرض جميع الطلبات';

  @override
  String get dsrApproveNid => 'اعتماد تعديل الرقم القومي';

  @override
  String get dsrRejectNid => 'رفض تعديل الرقم القومي';

  @override
  String dsrNidApproveBody(String name, String from, String to) {
    return 'اعتماد تغيير الرقم القومي للمندوب \"$name\" من $from إلى $to؟ سيتم التحديث في كل سجلات الشركة بعد التحقق من عدم التكرار.';
  }

  @override
  String dsrNidRejectBody(String name, String proposed) {
    return 'رفض طلب تعديل الرقم القومي للمندوب \"$name\" (المقترح: $proposed).';
  }

  @override
  String get dsrRejectReasonHint => 'اكتب سبب الرفض هنا...';

  @override
  String get dsrRejectReasonLabel => 'سبب الرفض';

  @override
  String get dsrRejectReasonRequired => 'يرجى إدخال سبب الرفض';

  @override
  String get dsrCancel => 'إلغاء';

  @override
  String get dsrApproveChange => 'اعتماد التعديل';

  @override
  String get dsrConfirmReject => 'تأكيد الرفض';

  @override
  String get dsrApproveDocs => 'اعتماد المستندات';

  @override
  String get dsrRejectDocs => 'رفض المستندات';

  @override
  String dsrDocsApproveBody(String docs, String name) {
    return 'اعتماد $docs للمندوب \"$name\". لو البطاقة اتغيرت، المندوب هيقدر يدخل تاني.';
  }

  @override
  String dsrDocsRejectBody(String docs, String name) {
    return 'رفض $docs للمندوب \"$name\". المشرف يقدر يرفع غيرها.';
  }

  @override
  String get dsrDocsApproved => 'تم اعتماد المستندات.';

  @override
  String get dsrDocsRejected => 'تم رفض المستندات.';

  @override
  String get dsrReviewFailed => 'تعذر إتمام المراجعة. حاول مرة أخرى.';

  @override
  String get dsrNidApproved =>
      'تم اعتماد الرقم القومي الجديد وتحديثه في كل السلاسل.';

  @override
  String get dsrNidRejected => 'تم رفض طلب تعديل الرقم القومي.';

  @override
  String get dsrDeleteConfirmTitle => 'تأكيد حذف المندوب نهائياً';

  @override
  String get dsrApproveConfirmTitle => 'تأكيد الاعتماد';

  @override
  String dsrDeleteConfirmBody(String name, String supervisor) {
    return 'هل أنت متأكد من الموافقة على طلب الحذف للمندوب \"$name\" المقدم من المشرف $supervisor؟\n\n⚠️ تحذير: سيتم حذف المندوب وكافة بياناته وسجلاته نهائياً من قاعدة البيانات والمنظومة، ولا يمكن التراجع عن هذا الإجراء.\n\n';
  }

  @override
  String dsrDeleteReason(String reason) {
    return 'سبب طلب الحذف: $reason';
  }

  @override
  String dsrSubjectRenewal(String name) {
    return 'تجديد $name';
  }

  @override
  String dsrSubjectDelegate(String name) {
    return 'المندوب \"$name\"';
  }

  @override
  String dsrCompanyDeductionConfirmBody(
    String subject,
    String company,
    String amount,
    String cycle,
  ) {
    return 'اعتماد $subject بالخصم من حساب الشركة $company؟\n\nالمبلغ التقريبي $amount لدورة $cycle، والخادم بيحسب المبلغ النهائي بالتناسب ويضيفه على مستحقات الشركة. المندوب بيتفعّل بعد الاعتماد على طول.';
  }

  @override
  String dsrAddOrgConfirmBody(String name, String org) {
    return 'هل أنت متأكد من الموافقة على ربط المندوب \"$name\" بسلسلة \"$org\"؟ (بدون رسوم: الاشتراك الواحد يغطي كل السلاسل)\n\n';
  }

  @override
  String dsrApproveConfirmBody(
    String name,
    String amount,
    String months,
    String payment,
    String cycle,
  ) {
    return 'هل أنت متأكد من اعتماد المندوب \"$name\" وتفعيل اشتراكه بقيمة $amount ($months، $payment) حتى نهاية دورة $cycle؟\n\n';
  }

  @override
  String dsrPaymentMethodLine(String method) {
    return 'طريقة الدفع: $method';
  }

  @override
  String dsrReceiptCodeSuffix(String code) {
    return ' (كود: $code)';
  }

  @override
  String get dsrConfirmDelete => 'تأكيد الحذف النهائي';

  @override
  String get dsrApproveCompanyDeduction => 'اعتماد الخصم من الشركة';

  @override
  String get dsrApproveActivate => 'اعتماد وتفعيل';

  @override
  String dsrDeletedSuccess(String name) {
    return 'تم حذف المندوب $name نهائياً من المنظومة بنجاح.';
  }

  @override
  String dsrApprovedSuccess(String name) {
    return 'تم اعتماد المندوب $name بنجاح وتفعيل حسابه!';
  }

  @override
  String get dsrFollowUpTitle => 'إكمال اعتماد المندوب';

  @override
  String get dsrClose => 'إغلاق';

  @override
  String get dsrRetry => 'إعادة المحاولة';

  @override
  String get dsrFollowUpDone => 'تم إكمال بيانات حساب المندوب بنجاح.';

  @override
  String get dsrRejectDeleteTitle => 'رفض طلب حذف المندوب';

  @override
  String get dsrRejectRequestTitle => 'رفض طلب المندوب';

  @override
  String dsrRejectDeleteBody(String name) {
    return 'يرجى توضيح سبب رفض طلب حذف المندوب \"$name\":';
  }

  @override
  String dsrRejectRequestBody(String name) {
    return 'يرجى توضيح سبب رفض طلب المندوب \"$name\":';
  }

  @override
  String dsrDeleteRejectedSuccess(String name) {
    return 'تم رفض طلب حذف المندوب $name.';
  }

  @override
  String get dsrRejectedSuccess => 'تم رفض الطلب وإشعار المشرف بالسبب.';

  @override
  String get dsrImageLoadFailed => 'فشل تحميل الصورة';

  @override
  String get dsrDeleteBanner => 'طلب حذف مندوب نهائياً من المنظومة';

  @override
  String dsrDocReuploadBanner(String docs) {
    return 'المشرف غيّر $docs، ومستنية المراجعة';
  }

  @override
  String dsrNidBanner(String from, String to) {
    return 'طلب تعديل الرقم القومي: $from إلى $to';
  }

  @override
  String dsrAddOrgBanner(String from, String to) {
    return 'طلب ربط بسلسلة إضافية: $from ➔ $to';
  }

  @override
  String get dsrCurrentOrg => 'المنظمة الحالية';

  @override
  String get dsrDeleteNoReason => 'طلب حذف مقدم من المشرف بدون سبب إضافي';

  @override
  String get dsrIdFront => 'وجه البطاقة';

  @override
  String get dsrIdBack => 'ظهر البطاقة';

  @override
  String get dsrProfilePhoto => 'الصورة الشخصية';

  @override
  String get dsrPaymentReceipt => 'إيصال الدفع';

  @override
  String dsrIdFrontOf(String name) {
    return 'بطاقة الرقم القومي (الوجه) - $name';
  }

  @override
  String dsrIdBackOf(String name) {
    return 'بطاقة الرقم القومي (الظهر) - $name';
  }

  @override
  String dsrProfilePhotoOf(String name) {
    return 'الصورة الشخصية - $name';
  }

  @override
  String dsrPaymentReceiptOf(String name) {
    return 'إيصال الدفع - $name';
  }

  @override
  String get dsrEditRequest => 'تعديل بيانات الطلب';

  @override
  String dsrStatusDeleteDone(String by) {
    return 'تم تنفيذ الحذف النهائي للمندوب بنجاح$by!';
  }

  @override
  String dsrStatusNidApproved(String by) {
    return 'تم اعتماد الرقم القومي الجديد$by';
  }

  @override
  String dsrStatusDocsApproved(String by) {
    return 'تم اعتماد المستندات$by';
  }

  @override
  String dsrStatusActivated(String by) {
    return 'تم اعتماد وتفعيل المندوب بنجاح$by!';
  }

  @override
  String dsrStatusDeleteRejected(String reason, String by) {
    return 'تم رفض طلب الحذف: $reason$by';
  }

  @override
  String dsrStatusRejected(String reason, String by) {
    return 'تم رفض الطلب: $reason$by';
  }

  @override
  String get dsrNoReason => 'بدون سبب';

  @override
  String get dsrPaymentStartFailed => 'تعذر فتح صفحة الدفع. حاول مرة أخرى.';

  @override
  String get dsrChipFreePromo => 'مجاني (سجل 2026)';

  @override
  String get dsrChipCompanyDeduction => 'خصم شركة';

  @override
  String get dsrChipInstaPay => 'انستاباي';

  @override
  String get dsrInstaPayReceiptTooltip => 'عرض إشعار تحويل انستاباي';

  @override
  String dsrInstaPayReceiptOf(String name) {
    return 'إشعار تحويل انستاباي - $name';
  }

  @override
  String get dsrChipPaymob => 'دفع إلكتروني عبر Paymob';

  @override
  String dsrAmountEgp(String amount) {
    return '$amount ج.م';
  }

  @override
  String dsrMonthsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أشهر',
      one: '$count شهر',
    );
    return '$_temp0';
  }

  @override
  String dsrMonthsShort(int count) {
    return '$count ش';
  }

  @override
  String get dsrChipBranchReceipt => 'إيصال إلكتروني';

  @override
  String dsrReceiptCode(String code) {
    return 'كود: $code';
  }

  @override
  String get dsrViewReceiptTooltip => 'عرض الإيصال الإلكتروني';

  @override
  String dsrReceiptOf(String code) {
    return 'إيصال إلكتروني - كود $code';
  }

  @override
  String get dsrBadgePendingDelete => 'معلق للحذف';

  @override
  String get dsrBadgeDeleted => 'تم الحذف';

  @override
  String get dsrBadgeRejected => 'مرفوض';

  @override
  String get dsrBadgeCancelled => 'ملغى';

  @override
  String get dsrBadgeExpired => 'منتهٍ';

  @override
  String get dsrBadgeAwaitingPaymob => 'بانتظار الدفع الإلكتروني';

  @override
  String get dsrBadgePaymentFailed => 'فشل الدفع';

  @override
  String get dsrBadgePaidAwaitingApproval => 'مدفوع — بانتظار الاعتماد';

  @override
  String dsrBadgePaidNeedsReview(String reason) {
    return 'مدفوع — يحتاج مراجعة: $reason';
  }

  @override
  String get dsrBadgePending => 'قيد الانتظار';

  @override
  String get dsrBadgeApproved => 'معتمد';

  @override
  String get dsrWaitPaymob =>
      'بانتظار الدفع الإلكتروني. لا يمكن الاعتماد قبل تأكيد الدفع.';

  @override
  String get dsrWaitCompanyDeduction =>
      'يخصم من الشركة: بانتظار موافقة السوبر أدمن، والمبلغ يتضاف على حساب الشركة بعد الموافقة.';

  @override
  String get dsrWaitRenewal =>
      'طلب التجديد يُعتمد تلقائياً بعد تأكيد الدفع الإلكتروني.';

  @override
  String get dsrWaitReview => 'الطلب قيد الانتظار وبانتظار المراجعة والاعتماد.';

  @override
  String get dsrApproveDelete => 'اعتماد الحذف النهائي';

  @override
  String get dsrRejectDelete => 'رفض طلب الحذف';

  @override
  String get dsrRejectRequest => 'رفض الطلب';

  @override
  String get dsrPayNow => 'ادفع الآن';

  @override
  String dsrPayWait(String time) {
    return 'فيه صفحة دفع مفتوحة، تقدر تحاول بعد $time';
  }

  @override
  String get dsrPmCompanyDeduction => 'خصم من حساب الشركة';

  @override
  String get dsrPmInstaPay => 'تحويل عبر انستاباي (InstaPay)';

  @override
  String get dsrPmBranchReceipt => 'إيصال إلكتروني من تسويق الفرع';

  @override
  String get dsrPmFreePromotion => 'مجاني (سجل 2026)';

  @override
  String get dsrPmPaymob => 'دفع إلكتروني (Paymob)';

  @override
  String get dsrPmNotRequired => 'بدون رسوم (مشمول في اشتراك المندوب)';

  @override
  String get dsrPmFreeChain => 'مجاني (السلسلة الأساسية)';

  @override
  String get dsrPsPending => 'بانتظار الدفع';

  @override
  String get dsrPsPaid => 'مدفوع';

  @override
  String get dsrPsFailed => 'فشل الدفع';

  @override
  String get dsrPsWaived => 'مجاني (سجل 2026)';

  @override
  String get dsrPsNotRequired => 'بدون رسوم';

  @override
  String get dsrPsExpired => 'منتهية';

  @override
  String get dsrPsRefunded => 'تم استرداد الدفع';

  @override
  String get dsrPsVoided => 'تم إلغاء الدفع';

  @override
  String get dsrDocIdCard => 'البطاقة';

  @override
  String get dsrDocPersonalPhoto => 'الصورة الشخصية';

  @override
  String get dsrDocPaymentReceipt => 'إيصال الدفع';

  @override
  String get dsrDocsGeneric => 'مستندات';

  @override
  String dsrRenewalHead(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'طلب تجديد ($count مندوب)',
    );
    return '$_temp0';
  }

  @override
  String get dsrRenewalCompanyDeductionTail =>
      'يخصم من الشركة • بانتظار موافقة السوبر أدمن';

  @override
  String get dsrRenewalAutoTail => 'يُعتمد تلقائياً بعد الدفع';

  @override
  String get dsrFailRenewalAuto =>
      'طلبات التجديد تُعتمد تلقائياً بعد تأكيد الدفع الإلكتروني (Paymob)، ولا تحتاج اعتماداً يدوياً.';

  @override
  String get dsrFailPaymentNotSettled =>
      'لا يمكن اعتماد المندوب قبل تأكيد دفع الاشتراك إلكترونياً (Paymob).';

  @override
  String get dsrFailChainUnavailable =>
      'لا يمكن الطلب على سلسلة غير متاحة. حدّث الصفحة واختر سلسلة أخرى.';

  @override
  String get dsrFailAddOrgNeedsSubscription =>
      'لا يمكن اعتماد ربط سلسلة إضافية إلا لمندوب له اشتراك نشط في الشركة. التغطية واحدة: جدّد الاشتراك مرة واحدة ثم أضف السلسلة بدون رسوم.';

  @override
  String get dsrFailRegisterCompanyDenied =>
      'تعذر تسجيل الشركة في السلسلة الجديدة: ليس لديك صلاحية على كل السلاسل المطلوبة.';

  @override
  String get dsrFailApprovalDenied =>
      'تعذّر اعتماد الطلب ولم يُحفظ أي تغيير. تأكد أن الطلب ما زال قيد المراجعة. إذا كان على المندوب مستندات كثيرة قيد المراجعة فيعتمده السوبر أدمن.';

  @override
  String get dsrFailAddOrgStaleId =>
      'تعذّر اعتماد طلب إضافة السلسلة لأن الرقم القومي على الطلب لا يطابق الرقم الحالي للمندوب. أعد المحاولة بعد تحديث الرقم، أو اعتمده من حساب سوبر أدمن.';

  @override
  String get dsrFailFollowUp =>
      'تم اعتماد الطلب وتفعيل المندوب، لكن تعذّر إكمال بيانات حسابه. اضغط \"إعادة المحاولة\".';

  @override
  String get dsrFailFollowUpRetry =>
      'تعذّر إكمال بيانات حساب المندوب، حاول مرة أخرى.';

  @override
  String get dsrFailApprove => 'فشل اعتماد طلب المندوب. حاول مرة أخرى.';

  @override
  String get dsrFailReject => 'فشل رفض الطلب. حاول مرة أخرى.';

  @override
  String get dsrFailCompanyDeduction => 'تعذر اعتماد طلب الخصم من الشركة.';

  @override
  String get dsrFailDelete => 'فشل حذف المندوب. حاول مرة أخرى.';

  @override
  String get dsrFailDeleteReject => 'فشل رفض طلب الحذف. حاول مرة أخرى.';

  @override
  String get dsrBadgePaidNeedsReviewNoReason => 'مدفوع — يحتاج مراجعة';

  @override
  String dsrDocsJoinPair(String first, String next) {
    return '$first و$next';
  }

  @override
  String get phoneOtpTitle => 'تأكيد رقم الجوال';

  @override
  String get phoneOtpSentTo => 'أدخل رمز التحقق المرسل إلى';

  @override
  String get phoneOtpEnterCode => 'أدخل رمز التحقق';

  @override
  String get phoneOtpResend => 'إعادة إرسال الرمز';

  @override
  String phoneOtpResendIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'إعادة الإرسال بعد $seconds ثانية',
      many: 'إعادة الإرسال بعد $seconds ثانية',
      few: 'إعادة الإرسال بعد $seconds ثوانٍ',
      two: 'إعادة الإرسال بعد ثانيتين',
      one: 'إعادة الإرسال بعد ثانية',
      zero: 'إعادة الإرسال بعد $seconds ث',
    );
    return '$_temp0';
  }

  @override
  String get phoneOtpInvalidCode => 'الرمز غير صحيح. حاول مرة أخرى.';

  @override
  String get phoneOtpExpired =>
      'انتهت صلاحية الرمز. أعد الإرسال ثم أدخل الرمز الجديد.';

  @override
  String get phoneOtpAlreadyInUse =>
      'هذا الرقم مرتبط بحساب آخر. لا يمكن ربطه بهذا الحساب.';

  @override
  String get phoneOtpRetrySignIn => 'حاول تسجيل الدخول مرة أخرى.';

  @override
  String get phoneOtpNotSignedIn => 'انتهت جلسة الدخول. سجّل الدخول من جديد.';

  @override
  String get phoneOtpGeneric => 'تعذر التحقق من الرقم. حاول مرة أخرى.';

  @override
  String get phoneOtpSendFailed => 'تعذر إرسال رمز التحقق. حاول مرة أخرى.';

  @override
  String get otpConfirm => 'تأكيد';

  @override
  String get twoStepTitle => 'التحقق بخطوتين';

  @override
  String get totpCodeHint =>
      'أدخل الرمز المكوّن من 6 أرقام من تطبيق المصادقة (مثل Google Authenticator).';

  @override
  String get totpCodeLengthError => 'أدخل الرمز المكوّن من 6 أرقام';

  @override
  String get totpInvalidCode =>
      'رمز التحقق غير صحيح. تأكد من الرمز الحالي في تطبيق المصادقة وحاول مرة أخرى.';

  @override
  String get totpSessionExpired =>
      'انتهت مهلة التحقق. ارجع وأدخل كلمة المرور من جديد.';

  @override
  String get totpRecentLogin =>
      'لأمان حسابك، سجّل الخروج ثم ادخل من جديد، وبعدها فعّل التحقق بخطوتين.';

  @override
  String get totpGenericError =>
      'تعذر التحقق من الرمز حالياً. تأكد من الاتصال بالإنترنت وحاول مرة أخرى.';

  @override
  String get totpEmailUnverified =>
      'لازم تأكّد إيميل حسابك الأول قبل تفعيل التحقق بخطوتين. ابعت رابط التأكيد وافتحه من إيميلك، وبعدين دوس «أكّدت الإيميل».';

  @override
  String get totpSendVerificationEmail => 'ابعت رابط التأكيد';

  @override
  String get totpVerificationEmailSent =>
      'بعتنا رابط التأكيد على إيميلك. افتحه، وبعدين دوس «أكّدت الإيميل».';

  @override
  String get totpEmailVerifiedRetry => 'أكّدت الإيميل';

  @override
  String get totpVerificationEmailFailed =>
      'تعذر إرسال رابط التأكيد. حاول مرة أخرى بعد شوية.';

  @override
  String get mfaUnsupported =>
      'هذا الحساب مفعّل عليه تحقق بخطوتين بطريقة غير مدعومة في التطبيق. يرجى التواصل مع الدعم الفني.';

  @override
  String get totpPasswordChangeSubtitle => 'مطلوب لتأكيد تغيير كلمة المرور.';

  @override
  String get totpEnrollDone =>
      'تم تفعيل التحقق بخطوتين. من الدخول القادم هيُطلب منك الرمز من تطبيق المصادقة.';

  @override
  String get totpEnrollAlreadyOn => 'التحقق بخطوتين مفعّل على حسابك.';

  @override
  String get totpEnrollClose => 'إغلاق';

  @override
  String get totpEnrollScanStep =>
      '1. امسح الرمز ده من تطبيق المصادقة (مثل Google Authenticator)، أو انسخ المفتاح وأضفه يدوياً.';

  @override
  String totpEnrollCodeStep(String hint) {
    return '2. $hint';
  }

  @override
  String get totpCopySecret => 'نسخ المفتاح';

  @override
  String get totpSecretCopied => 'تم نسخ المفتاح';

  @override
  String get totpEnable => 'تفعيل';

  @override
  String get marketingPhotoPermissionsTab => 'أذونات التصوير';

  @override
  String get marketingPhotoPermissionsNavLabel => 'التصوير';

  @override
  String get marketingAddBranch => 'إضافة فرع';

  @override
  String marketingPinnedDepartments(int count) {
    return 'أقسام مثبتة ($count)';
  }

  @override
  String get mktFloorStatusTitle => 'تحديد حالة التواجد بالصالة';

  @override
  String get mktTheDelegate => 'المندوب';

  @override
  String get mktFloorPresentVerified => 'متواجد بالصالة (تم التحقق)';

  @override
  String get mktFloorPresentHint => 'المندوب حاضر ومتواجد في مكانه/الستاند';

  @override
  String get mktFloorMissing => 'غير متواجد بالصالة';

  @override
  String get mktFloorMissingHint =>
      'مسجل حضور في التطبيق لكنه غير متواجد فعلياً';

  @override
  String get mktFloorReset => 'إعادة تعيين (لم يتم المرور بعد)';

  @override
  String get mktBranchAttendanceTitle => 'متابعة حضور الفروع';

  @override
  String get mktExpandAll => 'فتح الكل';

  @override
  String get mktCollapseAll => 'طي الكل';

  @override
  String get mktChangeDate => 'تغيير التاريخ';

  @override
  String get mktRefresh => 'تحديث';

  @override
  String get mktNoBranchesYet => 'لم تضف أي فرع بعد';

  @override
  String get mktAddBranchesHint => 'أضف فروعك لمتابعة الحضور اليومي';

  @override
  String get mktLoadingNamesPhotos => 'جاري استكمال الأسماء والصور…';

  @override
  String mktLastSyncAt(String time) {
    return 'آخر مزامنة ناجحة مع السيرفر: $time';
  }

  @override
  String get mktSearchDelegateOrCompany => 'ابحث باسم المندوب أو الشركة';

  @override
  String get mktClearSearch => 'مسح البحث';

  @override
  String mktFollowedBranches(int count) {
    return 'الفروع المتابعة ($count)';
  }

  @override
  String get mktNoAttendance => 'مفيش حضور';

  @override
  String mktBranchSummary(
    int present,
    int checkedOut,
    int verified,
    int total,
  ) {
    return '$present حاضر • $checkedOut منصرف • اتراجع $verified من $total';
  }

  @override
  String get mktExportBranchSheet => 'تصدير كشف الفرع (Excel)';

  @override
  String get mktRemoveBranchFromList => 'إزالة الفرع من القائمة';

  @override
  String get mktBranchOptions => 'خيارات الفرع';

  @override
  String get mktLoadingBranchData => 'جاري تحميل بيانات الفرع...';

  @override
  String get mktNoDelegateMatchesSearch =>
      'لا يوجد مندوب مطابق للبحث في هذا الفرع';

  @override
  String get mktNoAttendanceToday => 'لا يوجد حضور اليوم';

  @override
  String get mktFloorRounds => 'المرور على المناديب';

  @override
  String mktCheckedOfTotal(int verified, int total, String percent) {
    return '$verified من $total ($percent)';
  }

  @override
  String get docReplaceErrNotAllowed =>
      'حسابك مش مسموحله يبدّل مستندات المناديب.';

  @override
  String get docReplaceErrOutOfScope =>
      'المندوب ده مش في نطاق شركتك، فمش هتقدر تبدّل مستنداته.';

  @override
  String get docReplaceErrDelegateNotFound => 'المندوب ده مش موجود، أو اتمسح.';

  @override
  String get docReplaceErrSignInAgain => 'محتاج تسجّل دخول تاني.';

  @override
  String get docReplaceErrMissingFields =>
      'فيه بيانات ناقصة في الطلب. اقفل الشاشة وجرّب تاني.';

  @override
  String get docReplaceErrInvalidPath =>
      'الصورة اترفعت في مكان غلط. صوّرها وارفعها تاني.';

  @override
  String get docReplaceErrUnknownDocType =>
      'نوع المستند ده مش معروف. حدّث التطبيق وجرّب تاني.';

  @override
  String get docReplaceErrDelegateNotActive =>
      'المندوب ده مش شغال دلوقتي (مستني مراجعة أو موقوف)، فمش هتقدر تبدّل مستنداته.';

  @override
  String get docReplaceErrSelf => 'مش هتقدر تبدّل مستنداتك من هنا.';

  @override
  String get docReplaceErrServerUpdate =>
      'تعذر تحديث المستند على الخادم. حاول مرة أخرى.';

  @override
  String get docReplaceErrReviewUpdate =>
      'تعذر تحديث حالة المستند على الخادم. حاول مرة أخرى.';

  @override
  String get docReplaceErrUploadCanceled => 'تم إلغاء رفع المستند.';

  @override
  String get docReplaceErrUploadNetwork =>
      'الصورة ماترفعتش. اتأكد من النت وجرّب تاني';

  @override
  String get uploadIntentErrFolderRequired => 'تعذر تحديد مجلد المستندات.';

  @override
  String get uploadIntentErrCompanyRequired =>
      'اختر الشركة أولاً ثم أعد المحاولة.';

  @override
  String get uploadIntentErrOtherCompany =>
      'لا يمكن رفع المستندات لمجلد يخص شركة أخرى.';

  @override
  String get uploadIntentErrSignIn => 'يجب تسجيل الدخول أولاً.';

  @override
  String get uploadIntentErrTaskNotAllowed =>
      'لا يمكن إرفاق إثبات لهذه المهمة.';

  @override
  String get uploadIntentErrNoPermission =>
      'ليس لديك صلاحية رفع مستندات لهذا المجلد.';

  @override
  String get uploadIntentErrFailed =>
      'تعذر تجهيز مجلد المستندات. أعد المحاولة.';

  @override
  String get docReplaceErrInvalidInput =>
      'فيه بيانات ناقصة أو مش صحيحة. راجعها وجرّب تاني.';

  @override
  String docReplaceErrProblem(String code) {
    return 'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String get mktFilterAll => 'الكل';

  @override
  String get mktFilterNotCheckedOut => 'لم ينصرف';

  @override
  String get mktFilterRemaining => 'المتبقي للمرور';

  @override
  String get mktFilterChecked => 'اتراجع';

  @override
  String get mktFilterMissing => 'غير متواجد';

  @override
  String get mktFilterCheckedOut => 'منصرف';

  @override
  String get mktPresent => 'حاضر';

  @override
  String get mktAllChecked => 'اكتمل المرور على جميع مناديب الفرع!';

  @override
  String mktCheckedDelegates(int count) {
    return 'تم التحقق من $count مندوب';
  }

  @override
  String mktMissingSuffix(int count) {
    return ' ورصد $count غير متواجد';
  }

  @override
  String get mktShowAllDelegates => 'عرض جميع المناديب';

  @override
  String get mktEmptyNoMatch => 'لا توجد عناصر مطابقة';

  @override
  String get mktEmptyAllCheckedOut =>
      'جميع المناديب في هذا الفرع قاموا بتسجيل الانصراف';

  @override
  String get mktEmptyNoneCheckedOut => 'لم يقم أي مندوب بتسجيل الانصراف بعد';

  @override
  String get mktEmptyNoneChecked => 'لم يتم التحقق من أي مندوب بعد';

  @override
  String get mktEmptyNoneMissing => 'لا يوجد أي مندوب رُصد كغير متواجد';

  @override
  String get mktShowAll => 'عرض الكل';

  @override
  String get mktDelegateFallback => 'مندوب';

  @override
  String mktCheckedAt(String time) {
    return 'اتراجع $time';
  }

  @override
  String mktMissingAt(String time) {
    return 'غير متواجد $time';
  }

  @override
  String get mktCheckDone => 'تم المرور';

  @override
  String get mktCheck => 'فحص';

  @override
  String get mktTapToUndo => 'اضغط للإلغاء، أو ضغطة مطولة لتغيير الحالة';

  @override
  String get mktTapToConfirm =>
      'اضغط لتأكيد التواجد بالصالة، أو ضغطة مطولة للخيارات';

  @override
  String get mktNoDelegateData => 'لا توجد بيانات للمندوب';

  @override
  String get mktCannotOpenAttendance => 'تعذّر فتح سجل الحضور';

  @override
  String get mktCannotShowImage => 'تعذّر عرض الصورة';

  @override
  String get mktRemoveBranchTitle => 'إزالة الفرع من القائمة';

  @override
  String get mktRemoveBranchAction => 'إزالة';

  @override
  String mktRemoveBranchConfirm(String branch) {
    return 'هل تريد إزالة \"$branch\" من قائمة فروعك المتابعة؟';
  }

  @override
  String get mktNoBranchesToExport => 'لا توجد فروع لتصدير بياناتها';

  @override
  String get mktLoadBranchesFailed => 'فشل في جلب الفروع';

  @override
  String get mktChooseChain => 'اختر السلسلة / المنظمة';

  @override
  String get mktSearchBranch => 'ابحث عن فرع...';

  @override
  String get mktNoBranchesForChain => 'لا توجد فروع مطابقة لهذه السلسلة';

  @override
  String get mktBranchFallback => 'فرع';

  @override
  String get mktAdded => 'مضاف';

  @override
  String get docReplaceErrServerDenied =>
      'مش هتقدر تعدّل مستندات المندوب ده دلوقتي.';

  @override
  String get docReplaceErrNotFound =>
      'مالقيناش المندوب أو المستند ده. حدّث الصفحة وجرّب تاني.';

  @override
  String get docReplaceErrStateChanged =>
      'المستند ده مايتعدلش في حالته دي (ممكن يكون اتراجع خلاص). حدّث الصفحة وجرّب تاني.';

  @override
  String get docReplaceErrInvalidLink =>
      'رابط المستند مش صالح. ارفع الصورة تاني.';

  @override
  String get docReplaceErrOtherBucket =>
      'رابط المستند من برّه تخزين التطبيق. ارفع الصورة تاني.';

  @override
  String get docReplaceErrFileMissing =>
      'الملف مش موجود في التخزين. ارفعه تاني وجرّب.';

  @override
  String get docReplaceErrStorageCheckFailed =>
      'ماقدرناش نتأكد من ملف المستند دلوقتي. جرّب تاني.';

  @override
  String get docReplaceErrDelegateNotEditable =>
      'المندوب ده اتمسح أو اتقفل، فمستنداته مش هتتعدل.';

  @override
  String get docReplaceErrRejectionReasonRequired => 'اكتب سبب الرفض.';

  @override
  String get docReplaceErrDocNotFound =>
      'المندوب ده مالوش المستند ده. حدّث الصفحة وجرّب تاني.';

  @override
  String get docReplaceErrAlreadyApproved => 'المستند ده معتمد خلاص.';

  @override
  String get marketingLockedChainFallback => 'السلسلة';

  @override
  String get adminPenaltiesTitle => 'المخالفات والغرامات';

  @override
  String get adminPenaltiesTab => 'الغرامات';

  @override
  String get profileStatusLabel => 'حالة الملف';

  @override
  String get uploadIntentErrNetwork =>
      'تعذر الاتصال. اتأكد من النت وجرّب تاني.';

  @override
  String uploadIntentErrProblem(String code) {
    return 'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
  }

  @override
  String chainReqPanelTitle(int count) {
    return 'طلبات ضم سلاسل ($count)';
  }

  @override
  String chainReqCompanyLine(int count, String supervisor) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'طلب ضم $count سلسلة',
    );
    return '$_temp0 · $supervisor';
  }

  @override
  String get chainReqApproveAll => 'موافقة على الكل';

  @override
  String get chainReqApprove => 'موافقة';

  @override
  String get chainReqReject => 'رفض';

  @override
  String get chainReqReasonHint => 'اكتب السبب (اختياري)';

  @override
  String chainReqApprovedMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'تمت الموافقة على $count طلب ضم. فروع السلسلة ستظهر لمناديب الشركة النشطين المدفوع اشتراكهم.',
    );
    return '$_temp0';
  }

  @override
  String chainReqRejectedMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم رفض $count طلب ضم.',
    );
    return '$_temp0';
  }

  @override
  String get chainReqChainUnavailable =>
      'السلسلة غير متاحة (غير موجودة أو مخفية). ارفض الطلب.';

  @override
  String get chainReqDecisionFailed =>
      'تعذر تنفيذ القرار على بعض الطلبات. حاول مرة أخرى.';

  @override
  String get adfFixErrors => 'يرجى استكمال البيانات المطلوبة وتصحيح الأخطاء.';

  @override
  String get adfAlreadyInCompany => 'المندوب ده متسجل بالفعل في الشركة.';

  @override
  String get adfBlockPendingRequest =>
      'يوجد طلب سابق لهذا المندوب قيد المراجعة بالفعل، ولا يمكن إرسال طلب جديد قبل مراجعته.';

  @override
  String get adfBlockAlreadyInCompany =>
      'المندوب مسجّل في الشركة بالفعل، ويُربط تلقائياً بكل سلاسل الشركة. لإضافة سلسلة جديدة استخدم «إضافة سلاسل للشركة».';

  @override
  String get adfLookupFailed =>
      'تعذر التحقق من المندوبين المسجلين. أعد المحاولة.';

  @override
  String get adfLookupMultipleIdentities =>
      'تم العثور على أكثر من هوية لنفس المندوب في هذه الشركة. تواصل مع الدعم الفني.';

  @override
  String get adfLookupPhoneWithoutNationalId =>
      'رقم الهاتف مسجّل لمندوب دون رقم قومي مؤكد. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.';

  @override
  String get adfLookupPhoneNationalIdMismatch =>
      'رقم الهاتف مسجّل لمندوب برقم قومي مختلف. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.';

  @override
  String get adfUploadProfilePhoto => 'يرجى رفع الصورة الشخصية للمندوب.';

  @override
  String get adfUploadIdPhotos =>
      'يرجى رفع صورة بطاقة الرقم القومي (الوجه والظهر).';

  @override
  String get adfReceiptCodeFiveDigits =>
      'كود الإيصال الإلكتروني يجب أن يتكون من 5 أرقام بالضبط.';

  @override
  String get adfAttachBranchReceipt =>
      'يرجى إرفاق صورة الإيصال الإلكتروني من تسويق الفرع.';

  @override
  String get adfAttachInstaPayReceipt =>
      'يرجى إرفاق صورة إيصال التحويل أو إشعار الدفع من تطبيق انستاباي.';

  @override
  String get adfCheckoutFailedTitle => 'تعذر بدء الدفع الإلكتروني';

  @override
  String adfCheckoutFailedBody(String error) {
    return '$error\n\nتم حفظ طلب التسجيل، لكن لم يبدأ الدفع. يمكنك إعادة المحاولة من شاشة الاعتمادات.';
  }

  @override
  String get adfBackToDelegates => 'العودة للمناديب';

  @override
  String get adfOpenApprovals => 'عرض شاشة الاعتمادات';

  @override
  String get adfSentFreePromotion =>
      'تم إرسال طلب تسجيل المندوب بنجاح (مجاناً ضمن العرض الترويجي)! بانتظار اعتماد الإدارة.';

  @override
  String get adfSentFreeChain =>
      'الطلب اتبعت مجاناً (السلسلة الأساسية)، ومستني اعتماد الإدارة.';

  @override
  String get adfSentByCompany =>
      'الطلب اتبعت للإدارة، وهيتفعّل المندوب بعد الموافقة، والمبلغ يتضاف على حساب الشركة.';

  @override
  String get adfSentAwaitingPayment =>
      'تم إرسال طلب التسجيل بانتظار الدفع الإلكتروني، ثم اعتماد الدعم الفني.';

  @override
  String get adfSentTitle => 'تم إرسال الطلب بنجاح';

  @override
  String get adfSentBody =>
      'تم إرسال طلب تسجيل المندوب بنجاح! يمكنك الآن متابعة حالة اعتماد المندوب (قيد الانتظار / تم الاعتماد / مرفوض) من شاشة الاعتمادات.';

  @override
  String get adfTitle => 'إضافة مندوب لمنظمة جديدة';

  @override
  String get adfPersonalSection => 'البيانات الشخصية للمندوب';

  @override
  String get adfDocumentsSection => 'المستندات والصور المرفقة';

  @override
  String adfPromoSectionTitle(String date) {
    return 'الاشتراك والربط (مجاناً حتى $date)';
  }

  @override
  String get adfFreeChainSectionTitle => 'الاشتراك (مجاني: السلسلة الأساسية)';

  @override
  String adfPaidSectionTitle(String months, String fee) {
    return 'الاشتراك والدفع ($months أشهر - $fee ج.م)';
  }

  @override
  String get adfBaseChainMissing =>
      'تعذر تحديد سلسلة المندوب. حاول مرة تانية أو كلم الدعم الفني.';

  @override
  String get adfLoadingCompany => 'جاري تحميل بيانات الشركة...';

  @override
  String adfBaseChainNote(String chain) {
    return 'المندوب هيتسجل في الشركة على $chain، وبعد الاعتماد بيتربط تلقائياً بباقي سلاسل الشركة ماعدا فتح الله. لإضافة سلسلة جديدة استخدم «إضافة سلاسل للشركة».';
  }

  @override
  String get adfEnterPhone => 'يرجى إدخال رقم الهاتف';

  @override
  String get adfInvalidPhone =>
      'يرجى إدخال رقم هاتف مصري صحيح (11 رقم يبدأ بـ 01)';

  @override
  String get adfEnterNationalId => 'يرجى إدخال الرقم القومي';

  @override
  String get adfImpossibleNationalId =>
      'الرقم القومي مش صحيح. راجعه من البطاقة، ممكن يكون مكتوب بالعكس';

  @override
  String get adfInvalidNationalId =>
      'الرقم القومي 14 رقماً، أو الهوية الإماراتية 15 رقماً تبدأ بـ 784';

  @override
  String get adfProfilePhotoTitle => 'الصورة الشخصية للمندوب *';

  @override
  String get adfProfilePhotoHint => 'صورة واضحة للوجه بخلفية مضيئة';

  @override
  String get adfIdFrontTitle => 'بطاقة الرقم القومي (الوجه) *';

  @override
  String get adfIdFrontHint => 'صورة واضحة لوجه البطاقة القومية';

  @override
  String get adfIdBackTitle => 'بطاقة الرقم القومي (الظهر) *';

  @override
  String get adfIdBackHint => 'صورة واضحة لظهر البطاقة القومية';

  @override
  String get adfSummaryTitle => 'ملخص الطلب';

  @override
  String get adfBaseChain => 'سلسلة التسجيل';

  @override
  String get adfLinkedAfterApproval =>
      'بعد الاعتماد يتربط المندوب تلقائياً بباقي سلاسل الشركة ماعدا فتح الله.';

  @override
  String get adfSummaryDelegate => 'المندوب';

  @override
  String get adfSummaryPhotos => 'الصور';

  @override
  String adfPhotosCount(int count, int total) {
    return '$count من $total';
  }

  @override
  String get adfSubscriptionCost => 'تكلفة الاشتراك';

  @override
  String get adfFreeZero => 'مجاناً 0 ج.م';

  @override
  String get subFailDuplicateSameCompany =>
      'يوجد مندوب بهذا الرقم القومي أو رقم الهاتف مسجل بالفعل في هذه الشركة.';

  @override
  String get subFailDuplicateOtherCompany =>
      'مسجل بالفعل في شركة أخرى. يرجى حذفه منها أولاً.';

  @override
  String subFailDuplicateOtherNamedCompany(String company) {
    return 'مسجل بالفعل في شركة: $company. يرجى حذفه منها أولاً.';
  }

  @override
  String get subFailOrgAdminNoCompany =>
      'مسؤول السلسلة لا يسجّل المندوب مباشرة. سجّل المندوب من حساب مشرف أو أدمن الشركة.';

  @override
  String get subFailDuplicatePhoneSameCompany =>
      'رقم الموبايل مسجل بالفعل لمندوب آخر في هذه الشركة.';

  @override
  String get subFailDuplicatePhoneOtherCompany =>
      'رقم الموبايل مسجل بالفعل في شركة أخرى.';

  @override
  String subFailDuplicatePhoneOtherNamedCompany(String company) {
    return 'رقم الموبايل مسجل بالفعل في شركة: $company.';
  }

  @override
  String get subFailNationalIdFormat =>
      'الرقم القومي مش صحيح. راجعه من البطاقة.';

  @override
  String get subFailNoCompany => 'اختر الشركة أولاً ثم أعد المحاولة.';

  @override
  String get subFailRateLimited =>
      'تم تجاوز عدد محاولات التحقق. حاول مرة أخرى بعد قليل.';

  @override
  String get subFailDuplicateCheckFailed =>
      'تعذر التحقق من تسجيل المندوب. حاول مرة أخرى.';

  @override
  String get subFailReceiptCodeLength =>
      'كود الإيصال الخماسي مطلوب ويجب أن يتكون من 5 أرقام بالضبط.';

  @override
  String get subFailReceiptImageMissing =>
      'يرجى إرفاق صورة الإيصال الإلكتروني الصادر من تسويق الفرع.';

  @override
  String get subFailInstaPayImageMissing =>
      'يرجى إرفاق صورة إيصال التحويل أو إشعار الدفع من تطبيق انستاباي.';

  @override
  String get subFailReceiptCheckFailed =>
      'تعذر التحقق من رقم الإيصال، حاول تاني';

  @override
  String get subFailReceiptCodeUsed =>
      'الرقم ده مستخدم قبل كده، برجاء التواصل مع الإدارة';

  @override
  String subFailSaveDenied(String code) {
    return 'تعذر إرسال طلب التسجيل: لا توجد صلاحية لحفظ الطلب. تواصل مع الدعم الفني. ($code)';
  }

  @override
  String subFailSaveNetwork(String code) {
    return 'تعذر إرسال طلب التسجيل: تحقق من الاتصال بالإنترنت ثم حاول مرة أخرى. ($code)';
  }

  @override
  String subFailSaveFailedCode(String code) {
    return 'تعذر إرسال طلب التسجيل. حاول مرة أخرى. ($code)';
  }

  @override
  String get subFailSaveFailed => 'تعذر إرسال طلب التسجيل. حاول مرة أخرى.';

  @override
  String get mppActiveTitle => 'أذونات التصوير النشطة';

  @override
  String get mppManageTitle => 'إدارة واعتماد أذونات التصوير';

  @override
  String get mppRefresh => 'تحديث البيانات';

  @override
  String get mppTabPending => 'طلبات معلقة';

  @override
  String get mppTabOngoing => 'الأذونات الجارية';

  @override
  String get mppFilterSheetTitle => 'تصفية وتثبيت الأقسام';

  @override
  String get mppAllDepartments => 'كل الأقسام';

  @override
  String get mppFilterSheetHint =>
      'يمكنك اختيار أكثر من قسم معاً لعرضها وتثبيتها كفلتر افتراضي:';

  @override
  String get mppPinOn => 'تثبيت الفلتر مفعل';

  @override
  String get mppPinAsDefault => 'تثبيت الفلتر كافتراضي';

  @override
  String get mppPinAllHint => 'سيتم فتح الشاشة دائماً على كل الأقسام';

  @override
  String mppPinSaveHint(String departments) {
    return 'سيتم حفظ $departments كافتراضي عند فتح التطبيق';
  }

  @override
  String get mppShowAllDepartments => 'عرض كل الأقسام';

  @override
  String mppApply(String departments) {
    return 'تطبيق ($departments)';
  }

  @override
  String mppPinnedOne(String department) {
    return 'تم تثبيت قسم ($department) كفلتر افتراضي';
  }

  @override
  String mppPinnedMany(String departments) {
    return 'تم تثبيت $departments كفلتر افتراضي';
  }

  @override
  String mppPinnedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تثبيت ($count) قسم كفلتر افتراضي',
    );
    return '$_temp0';
  }

  @override
  String get mppUnpinned => 'تم إلغاء تثبيت الفلتر';

  @override
  String get mppPickDepartmentFirst =>
      'يرجى اختيار قسم أو أكثر أولاً لتثبيته كافتراضي';

  @override
  String get mppUnpinFilter => 'إلغاء تثبيت الفلتر';

  @override
  String get mppPinFilter => 'تثبيت الفلتر';

  @override
  String get mppNoScope =>
      'لا يمكن عرض أذونات التصوير بدون منظمة أو شركة مرتبطة بالحساب.';

  @override
  String get mppNoPendingInDepartments =>
      'لا توجد طلبات تصوير معلقة في الأقسام المحددة';

  @override
  String get mppNoPending => 'لا توجد طلبات تصوير معلقة حالياً';

  @override
  String get mppLoadingData => 'جاري تحميل البيانات...';

  @override
  String get mppSearchHint => 'البحث بكود الشركة أو اسم الشركة';

  @override
  String get mppClearSearch => 'مسح البحث';

  @override
  String mppFilterExpiredRejected(int count) {
    return 'المنتهية / المرفوضة ($count)';
  }

  @override
  String mppNoSearchResults(String query) {
    return 'لا توجد نتائج تطابق \"$query\"';
  }

  @override
  String get mppNoPermissionsInDepartments =>
      'لا توجد أذونات تصوير في الأقسام المحددة';

  @override
  String get mppNoActivePermissions =>
      'لا توجد أذونات تصوير نشطة في الوقت الحالي';

  @override
  String get mppNoPermissions => 'لا توجد أذونات تصوير في الوقت الحالي';

  @override
  String get mppLoadingOngoing => 'جاري تحميل الأذونات الجارية...';

  @override
  String mppCardDates(String start, String end, String days) {
    return '$start ← $end · $days';
  }

  @override
  String mppDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
    );
    return '$_temp0';
  }

  @override
  String mppBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فروع',
    );
    return '$_temp0';
  }

  @override
  String get mppSupervisorEnabled => 'مفعّل للمشرف';

  @override
  String get mppReject => 'رفض';

  @override
  String get mppApproveAction => 'موافقة';

  @override
  String get mppFieldPhotos => 'الصور الميدانية';

  @override
  String get mppContactSupervisor => 'تواصل مع مشرف الشركة';

  @override
  String get mppEditDuration => 'تعديل المدة';

  @override
  String get mppDeletePermission => 'حذف الإذن';

  @override
  String get mppPermissionOptions => 'خيارات الإذن';

  @override
  String get mppStatusAwaitingApproval => 'في انتظار الاعتماد';

  @override
  String get mppStatusExpired => 'منتهي';

  @override
  String get mppStatusPaused => 'معطل مؤقتاً';

  @override
  String get mppStatusActive => 'نشط';

  @override
  String get mppNoBranches => 'لا توجد فروع مسجلة';

  @override
  String get mppSupervisorDetails => 'بيانات مشرف الشركة';

  @override
  String get mppSupervisorLoading => 'جاري البحث عن بيانات المشرف...';

  @override
  String get mppCompanySupervisor => 'مشرف الشركة';

  @override
  String get mppSupervisorName => 'اسم المشرف:';

  @override
  String get mppPhoneNumber => 'رقم الهاتف:';

  @override
  String get mppPhoneNotRegistered => 'غير مسجل بالمنظومة';

  @override
  String get mppAllowedDepartment => 'القسم المصرح:';

  @override
  String get mppPhoneCall => 'اتصال هاتف';

  @override
  String get mppNoSupervisorPhone =>
      'لا يتوفر رقم هاتف مسجل لهذا المشرف في الوقت الحالي.';

  @override
  String get mppEditDurationTitle => 'تعديل مدة إذن التصوير';

  @override
  String mppCompanyLabel(String company) {
    return 'الشركة: $company';
  }

  @override
  String get mppStartDate => 'تاريخ البداية:';

  @override
  String get mppEndDate => 'تاريخ النهاية:';

  @override
  String get mppQuickDurations => 'مدد سريعة محددة:';

  @override
  String get mppSixMonths => '6 شهور';

  @override
  String get mppOneYear => 'سنة';

  @override
  String get mppEndBeforeStart => 'تاريخ النهاية يسبق البداية!';

  @override
  String get mppTotalDays => 'إجمالي عدد الأيام:';

  @override
  String get mppSaveDuration => 'حفظ المدة الجديدة';

  @override
  String mppDeleteQuestion(String company) {
    return 'هل أنت متأكد من رغبتك في حذف إذن التصوير لشركة \"$company\" نهائياً؟';
  }

  @override
  String get mppDeleteWarning =>
      'سيتم حذف هذا الإذن وجميع الصور الميدانية المرفوعة داخله بشكل نهائي لا يمكن التراجع عنه.';

  @override
  String mppRequestedBranches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'الفروع المطلوبة للتصوير ($count)',
    );
    return '$_temp0';
  }

  @override
  String get ppActionApprovedActive =>
      'تمت الموافقة على إذن التصوير وتفعيله بنجاح.';

  @override
  String get ppActionApprovedWaiting =>
      'تمت الموافقة على إذن التصوير، وفي انتظار تفعيله من المشرف.';

  @override
  String get ppActionRejected => 'تم رفض طلب إذن التصوير.';

  @override
  String get ppActionEnabled => 'تم تفعيل إذن التصوير بنجاح للمناديب.';

  @override
  String get ppActionPaused => 'تم إيقاف/تجميد إذن التصوير مؤقتاً.';

  @override
  String get ppActionPhotoDeleted => 'تم حذف الصورة بنجاح';

  @override
  String get ppActionPermissionDeleted => 'تم حذف إذن التصوير بنجاح.';

  @override
  String get ppActionBranchesUpdated => 'تم تعديل الفروع بنجاح';

  @override
  String get ppActionDatesUpdated => 'تم تعديل تاريخ صلاحية إذن التصوير بنجاح';

  @override
  String get mppPauseTitle => 'إيقاف إذن التصوير؟';

  @override
  String mppPauseBody(String company) {
    return 'لن يتمكن مناديب شركة \"$company\" من التصوير حتى يتم تفعيل الإذن مرة أخرى.';
  }

  @override
  String get mppPauseConfirm => 'إيقاف';

  @override
  String get sapHubTitle => 'الصور وأذونات التصوير';

  @override
  String get sapHubSubtitle =>
      'إدارة واعتماد الأذونات والزيارات الميدانية والفواتير';

  @override
  String get sapTabPermissions => 'أذونات التصوير';

  @override
  String get sapTabBilling => 'التقرير المالي';

  @override
  String get sapFieldPhotoDeleted => 'تم حذف الصورة الميدانية بنجاح.';

  @override
  String get sapNoMatchingPermissions =>
      'لا توجد أذونات تصوير مطابقة للفلاتر المحددة.';

  @override
  String get sapKpiTotal => 'إجمالي الأذونات';

  @override
  String get sapKpiActive => 'أذونات نشطة';

  @override
  String get sapKpiPending => 'قيد الاعتماد';

  @override
  String get sapSearchHint => 'البحث باسم الشركة أو كودها...';

  @override
  String get sapResetFilters => 'إعادة ضبط كل الفلاتر';

  @override
  String get sapStatusPaused => 'معطلة مؤقتاً';

  @override
  String sapDepartmentsSelected(int count) {
    return '$count أقسام محددة';
  }

  @override
  String get sapFilterByDepartment => 'تصفية حسب القسم';

  @override
  String get sapAllDepartmentsShowAll => 'كل الأقسام (عرض الكل)';

  @override
  String get sapPickSeveralDepartments => 'تحديد أقسام متعددة...';

  @override
  String get sapDepartmentSheetTitle => 'تصفية أذونات التصوير حسب القسم';

  @override
  String get sapApplyFilter => 'تطبيق الفلتر';

  @override
  String get sapAllCompanies => 'كل الشركات';

  @override
  String get sapFilterByCompany => 'تصفية حسب الشركة';

  @override
  String get sapPendingDecision => 'طلب إذن تصوير ينتظر قرار السوبر أدمن:';

  @override
  String sapValidity(String start, String end) {
    return 'الصلاحية: $start - $end';
  }

  @override
  String get sapCoveredBranches => 'الفروع المشمولة بالإذن:';

  @override
  String get sapReactivateApprove => 'إعادة التفعيل والموافقة';

  @override
  String get sapRevokeReject => 'إلغاء الاعتماد / رفض';

  @override
  String get sapEditValidity => 'تعديل الصلاحية';

  @override
  String get sapApproveTitle => 'اعتماد وموافقة إذن التصوير';

  @override
  String sapApproveBody(String company) {
    return 'هل أنت متأكد من الموافقة على إذن التصوير لشركة \"$company\" وتفعيله فورياً عبر الفروع المحددة؟';
  }

  @override
  String get sapApproveConfirm => 'تأكيد الموافقة';

  @override
  String get sapRejectTitle => 'رفض طلب إذن التصوير';

  @override
  String sapRejectBody(String company) {
    return 'هل أنت متأكد من رفض طلب إذن التصوير لشركة \"$company\"؟';
  }

  @override
  String get sapDeleteTitle => 'حذف إذن التصوير نهائياً';

  @override
  String get sapDeleteBody =>
      'سيؤدي هذا الإجراء إلى حذف هذا الإذن وسجلاته نهائياً من قاعدة البيانات.';

  @override
  String get sapPickNewValidity => 'اختر فترة الصلاحية الجديدة للإذن';

  @override
  String get sapBranchesTitle => 'فروع الزيارات والتصوير الميداني';

  @override
  String get sapBranchesHint =>
      'اختر الفرع لعرض الشركات المعتمدة واستعراض الصور الملتقطة';

  @override
  String sapSearchBranchesHint(int count) {
    return 'البحث في الفروع ($count فرع)...';
  }

  @override
  String sapNoBranchesForQuery(String query) {
    return 'لا توجد فروع مطابقة للبحث \"$query\"';
  }

  @override
  String sapCompaniesRegistered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شركات مسجلة',
    );
    return '$_temp0';
  }

  @override
  String get sapBrowsePhotos => 'تصفح الصور';

  @override
  String sapBranchCrumb(String branch) {
    return 'فرع $branch';
  }

  @override
  String get sapAllCompaniesInBranch => 'جميع الشركات بالفرع';

  @override
  String get sapShowAllBranchPhotos => 'عرض جميع صور هذا الفرع (لكل الشركات)';

  @override
  String sapLatestBranchPhotos(String branch) {
    return 'استعراض أحدث 20 صورة تم التقاطها في فرع \"$branch\"';
  }

  @override
  String sapSearchCompanyInBranch(String branch) {
    return 'البحث عن شركة في فرع $branch...';
  }

  @override
  String sapBranchCompanies(int count) {
    return 'الشركات المسجلة بهذا الفرع ($count)';
  }

  @override
  String get sapNoBranchCompanies =>
      'لم يتم تسجيل أذونات تصوير مسبقة لشركات بهذا الفرع.';

  @override
  String get sapNoCompaniesForQuery => 'لا توجد شركات مطابقة للبحث.';

  @override
  String get sapOrPickAnyCompany =>
      'أو يمكنك اختيار أي شركة مسجلة بالنظام للاستعلام:';

  @override
  String sapNoCompanyPhotos(String company, String branch) {
    return 'لا توجد صور ملتقطة لـ \"$company\" في فرع \"$branch\".';
  }

  @override
  String get sapNoPhotosForFilters =>
      'لا توجد صور مطابقة لفلاتر البحث المحددة.';

  @override
  String sapLoadMorePhotos(int count) {
    return 'تحميل المزيد من الصور (+20) • المعروض: $count';
  }

  @override
  String sapAllPhotosShown(int count) {
    return 'تم عرض جميع الصور المتاحة ($count صورة)';
  }

  @override
  String get sapSearchPhotosHint => 'البحث باسم المندوب أو الملاحظة...';

  @override
  String get sapListView => 'عرض كقائمة';

  @override
  String get sapGridView => 'عرض كشبكة صور';

  @override
  String get sapTodayPhotos => 'صور اليوم';

  @override
  String get sapCoveredBranchesKpi => 'الفروع المغطاة';

  @override
  String get sapDateAll => 'كل التواريخ';

  @override
  String get sapLast7Days => 'آخر 7 أيام';

  @override
  String get sapThisMonth => 'هذا الشهر';

  @override
  String get sapPickDate => 'تاريخ محدد...';

  @override
  String get sapFilterByDate => 'تصفية حسب التاريخ';

  @override
  String sapNotes(String comment) {
    return 'ملاحظات: $comment';
  }

  @override
  String sapLocation(String lat, String lng) {
    return 'الموقع الجغرافي: $lat, $lng (فتح الخريطة)';
  }

  @override
  String get sapDeletePhotoTooltip => 'حذف الصورة نهائياً';

  @override
  String sapShareText(String branch) {
    return 'صورة ميدانية - $branch';
  }

  @override
  String get sapSharePhoto => 'مشاركة الصورة';

  @override
  String get sapDeletePhotoTitle => 'تأكيد حذف الصورة الميدانية';

  @override
  String sapDeletePhotoBody(String delegate, String branch) {
    return 'هل أنت متأكد من حذف هذه الصورة الملتقطة بواسطة \"$delegate\" بفرع \"$branch\" نهائياً؟';
  }

  @override
  String get sapActiveSubscribedCompanies => 'الشركات المشتركة المفعّلة';

  @override
  String get sapMonthlySubscriptionActive => 'اشتراك شهري سارٍ';

  @override
  String get sapTotalMonthlyBills => 'إجمالي الفواتير الشهرية';

  @override
  String get sapPricePerCompany => '500 ج.م / شركة شهرياً';

  @override
  String get sapBillingDetails => 'تفاصيل فواتير الشركات النشطة';

  @override
  String get sapNoActiveSubscriptions =>
      'لا توجد شركات لديها اشتراكات أذونات تصوير نشطة حالياً.';

  @override
  String get sapCompanyCode => 'كود الشركة';

  @override
  String get sapDepartmentColumn => 'القسم';

  @override
  String get sapMonthlyPrice => 'قيمة الإذن شهرياً';

  @override
  String get sapEndDate => 'تاريخ الانتهاء';

  @override
  String get sapPriceCell => '500 ج.م';

  @override
  String get sapCsvHeader =>
      'اسم الشركة,كود الشركة,القسم,قيمة الاشتراك الشهري (ج.م),تاريخ البدء,تاريخ الانتهاء';

  @override
  String get sapCsvShareText => 'تقرير فواتير واشتراكات أذونات التصوير للشركات';

  @override
  String get firestoreReloadMessage => 'حدث خطأ في الاتصال – أعد تحميل الصفحة';

  @override
  String get deferredUpdateTitle => 'فيه نسخة جديدة من النظام';

  @override
  String get deferredUpdateMessage =>
      'الصفحة دي اتحدثت. أعد تحميل الصفحة علشان تفتح النسخة الجديدة.';

  @override
  String get deferredOfflineMessage =>
      'الصفحة دي محتاجة إنترنت علشان تفتح أول مرة. اتصل بالإنترنت وجرّب تاني.';

  @override
  String get firestoreReloadButton => 'إعادة تحميل الصفحة';

  @override
  String get mktExportNoRecords => 'لا توجد سجلات مطابقة للخيارات المحددة';

  @override
  String mktExportSuccess(String fileName) {
    return 'تم تصدير كشف Excel بنجاح: $fileName';
  }

  @override
  String mktExportFailed(String error) {
    return 'حدث خطأ أثناء التصدير: $error';
  }

  @override
  String get mktExportSheetTitle => 'تصدير كشف الحضور إلى Excel';

  @override
  String get mktExportTargetBranch => 'الفرع المستهدف:';

  @override
  String mktExportAllBranches(int count) {
    return 'جميع الفروع المتابعة ($count)';
  }

  @override
  String get mktExportScope => 'نطاق التصدير:';

  @override
  String get mktExportNotCheckedOutTitle => 'المناديب الذين لم ينصرفوا فقط';

  @override
  String mktExportPresentCount(int count) {
    return '$count حاضر';
  }

  @override
  String get mktExportNotCheckedOutBody =>
      'تصدير اسم الشركة، المندوب، اليوم، ورقم التليفون للمتواجدين بالفرع';

  @override
  String get mktExportFullTitle => 'كشف الحضور الكامل (الكل)';

  @override
  String mktExportDelegateCount(int count) {
    return '$count مندوب';
  }

  @override
  String get mktExportFullBody =>
      'يشمل كافة المناديب الحاضرين والمنصرفين خلال اليوم';

  @override
  String get mktExportButton => 'تصدير Excel';

  @override
  String get adfFirstName => 'الاسم الأول';

  @override
  String get adfFatherName => 'اسم الأب';

  @override
  String get adfFamilyName => 'اللقب';

  @override
  String get adfPhoneLabel => 'رقم الهاتف';

  @override
  String get adfPhoneSupporting => 'يُستخدم لتسجيل الدخول، مثال: 01xxxxxxxxx';

  @override
  String get adfNationalIdLabel => 'رقم الهوية';

  @override
  String get adfNationalIdSupporting =>
      'الرقم القومي 14 رقم أو الهوية الإماراتية 15 رقم، ويُعتمد ككلمة مرور افتراضية لتسجيل دخول المندوب';

  @override
  String get adfBannerFreeTitle => 'عرض ترويجي مجاني ممتد لنهاية العام';

  @override
  String adfBannerFreeTitleUntil(String date) {
    return 'عرض ترويجي مجاني ممتد حتى $date';
  }

  @override
  String get adfBannerPaidTitle => 'دورة الاشتراك النصف سنوية المطبقة';

  @override
  String adfBannerFreeBody(String date) {
    return 'الخدمة مجانية بالكامل لجميع السلاسل والمنظمات حتى $date';
  }

  @override
  String adfCycleTitleH1(String year) {
    return 'دورة النصف الأول ($year) • 1 يناير حتى 30 يونيو';
  }

  @override
  String adfCycleTitleH2(String year) {
    return 'دورة النصف الثاني ($year) • 1 يوليو حتى 31 ديسمبر';
  }

  @override
  String adfCycleShortH1(String year) {
    return 'النصف الأول $year';
  }

  @override
  String adfCycleShortH2(String year) {
    return 'النصف الثاني $year';
  }

  @override
  String get adfPayOnline => 'دفع إلكتروني';

  @override
  String get adfPayByCompany => 'يخصم من الشركة';

  @override
  String get adfPayByCompanyTitle => 'يخصم من حساب الشركة';

  @override
  String get adfPayPaymobTitle => 'الدفع إلكترونيًا عبر Paymob';

  @override
  String adfPaidMonthsUntil(int months, String cycle) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: 'اشتراك $months أشهر حتى نهاية $cycle.',
      one: 'اشتراك $months شهر حتى نهاية $cycle.',
    );
    return '$_temp0';
  }

  @override
  String get adfOneSubscriptionAllChains => 'الاشتراك الواحد يغطي كل السلاسل.';

  @override
  String get adfPayByCompanyNote =>
      'الطلب يروح للإدارة، ويتفعّل المندوب بعد موافقتها، والمبلغ يتضاف على حساب الشركة.';

  @override
  String get adfPaymobNote =>
      'يتم تفعيل المندوب بعد تأكيد الدفع واعتماد المستندات.';

  @override
  String get adfSubmitBusy => 'جاري رفع البيانات وإرسال الطلب...';

  @override
  String get adfSubmitFree => 'إرسال طلب التسجيل (مجاناً)';

  @override
  String get adfSubmit => 'إرسال طلب التسجيل';

  @override
  String adfFreeOfferBadge(String date) {
    return 'عرض خاص حتى $date';
  }

  @override
  String adfFreeCardTitle(String date) {
    return 'اشتراك ومتابعة مجاناً بالكامل حتى $date';
  }

  @override
  String adfFreeCardNote(String date) {
    return 'يمكنك الآن إضافة المناديب للسلاسل والمنظمات الأخرى ومتابعة حضورهم وانصرافهم ورفع التصوير مجاناً بالكامل حتى $date بدون أي رسوم اشتراك.';
  }

  @override
  String get adfBenefitChainsTitle => 'إضافة غير محدودة لكافة السلاسل الشريكة';

  @override
  String get adfBenefitChainsBody =>
      'سجل مناديبك في زهران ماركت، جملة ماركت، كارفور، وبيت الجملة.';

  @override
  String get adfBenefitAttendanceTitle => 'متابعة لحظية للحضور والانصراف';

  @override
  String get adfBenefitAttendanceBody =>
      'تقارير ميدانية موحدة لضبط التواجد والالتزام بساعات العمل.';

  @override
  String get adfBenefitPhotosTitle => 'رفع تقارير وأذونات التصوير الميداني';

  @override
  String get adfBenefitPhotosBody =>
      'إدارة وتفعيل أذونات التصوير الشهرية ومراجعة معروضات المندوب.';

  @override
  String get adfBenefitNoPaymentTitle => 'بدون أي إجراء مالي أو إيصالات';

  @override
  String get adfBenefitNoPaymentBody =>
      'لا يلزم سداد أي مبالغ أو إرفاق إيصالات دفع خلال فترة العرض.';

  @override
  String get adfFreeCardReassurance =>
      'سيتم اعتماد وتفعيل حساب المندوب فور مراجعة المستندات من الدعم الفني.';

  @override
  String get adfFreeChainTitle => 'مجاني (السلسلة الأساسية)';

  @override
  String get adfFreeChainBody =>
      'الشركة مسجّلة في سلاسل مجانية بس، فالمندوب الجديد مش هيدفع حاجة. لو الشركة دخلت سلسلة مدفوعة قبل الاعتماد، الطلب هيترفض وتعمل طلب جديد بالدفع.';

  @override
  String get kitRequiredFieldsNote => 'العلامة * معناها إن الحقل مطلوب';

  @override
  String kitFieldRequiredSemantics(String label) {
    return '$label، مطلوب';
  }

  @override
  String get kitFieldError => 'خطأ';

  @override
  String get kitFieldValid => 'صحيح';

  @override
  String get kitFieldClear => 'مسح';

  @override
  String get kitFieldReadOnly => 'للقراءة بس، مش بيتعدّل';

  @override
  String get trackingNotificationTitle => 'تسهيل: الشيفت شغال';

  @override
  String get trackingNotificationText => 'موقعك بيتسجل لحد الانصراف';

  @override
  String get sadReceiptsIntro =>
      'إحصائيات إيصالات الدفع الإلكتروني والنظام لحظة بلحظة مع التحديث المباشر.';

  @override
  String get sadReceiptsStatsTitle => 'إحصائيات إيصالات الدفع';

  @override
  String get sadUploadedWithPhoto => 'مرفوعة بالصورة';

  @override
  String get sadUploadedWithPhotoSub => 'إيصال دفع إلكتروني مخزن';

  @override
  String get sadEmptyPending => 'ملفات فارغة / معلقة';

  @override
  String get sadEmptyPendingSub => 'بدون صورة أو لم يتم الرفع';

  @override
  String get sadApprovedReceipts => 'إيصالات معتمدة';

  @override
  String get sadApprovedReceiptsSub => 'تمت مراجعتها واعتمادها';

  @override
  String get sadCompanyDeduction => 'خصم من الشركة';

  @override
  String get sadCompanyDeductionSub => 'مندوب بنظام الخصم';

  @override
  String get sadQuickActions => 'إجراءات سريعة';

  @override
  String get sadDelegateSubscriptionRequests => 'طلبات اشتراك المناديب';

  @override
  String get sadReceiptsReport => 'تقرير الإيصالات';

  @override
  String get sadSubscriptionsFinancialReport => 'التقرير المالي للاشتراكات';

  @override
  String get sadPhotosAndPermissions => 'الصور وأذونات التصوير';

  @override
  String get sadAddBranch => 'إضافة فرع';

  @override
  String get sadCreateAdmin => 'إنشاء أدمن جديد';

  @override
  String get sadFinesSettings => 'إعدادات الغرامات';

  @override
  String get sadWalletsAndDues => 'إدارة المحافظ والمستحقات';

  @override
  String get sadManagersAndSupport => 'إدارة المديرين والدعم الفني';

  @override
  String get sadFeedbackIntro =>
      'لوحة متابعة المقترحات والشكاوى وبلاغات مشاكل الفروع والمستخدمين.';

  @override
  String get sadFeedbackStatsTitle => 'إحصائيات إدارة المقترحات والشكاوى';

  @override
  String get sadTotalSuggestions => 'إجمالي المقترحات';

  @override
  String get sadTotalSuggestionsSub => 'مقترح وشكوى مبعوثة';

  @override
  String get sadUnderReview => 'قيد المراجعة';

  @override
  String get sadUnderReviewSub => 'في انتظار رد الدعم الفني';

  @override
  String get sadInProgress => 'قيد المعالجة';

  @override
  String get sadInProgressSub => 'جاري العمل عليها';

  @override
  String get sadResolved => 'تم الحل والمكالمة';

  @override
  String get sadResolvedSub => 'مقترح وشكوى مكتملة';

  @override
  String get sadDelegateSessions => 'إدارة جلسات المناديب';

  @override
  String get sadManageSuggestions => 'إدارة المقترحات';

  @override
  String get sadFakeDetection => 'كشف التزييف والأجهزة';

  @override
  String get sadBroadcastNotifications => 'بث الإشعارات السحابية';

  @override
  String get sadMarketingManagement => 'إدارة التسويق';

  @override
  String get sadFinesLog => 'سجل الغرامات والمخالفات';

  @override
  String get sadLatestFeedback => 'أحدث المقترحات والشكاوى الواردة';

  @override
  String get sadViewAll => 'عرض الكل';

  @override
  String get sadNoFeedback => 'لا توجد مقترحات أو شكاوى مسجلة حتى الآن';

  @override
  String sadWelcome(String name) {
    return 'أهلاً بك، $name';
  }

  @override
  String sadDelegatesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مندوب',
    );
    return '$_temp0';
  }

  @override
  String get sadStatsLoadFailed => 'فشل تحميل الإحصائيات';

  @override
  String get ppActionRequestCanceled => 'تم إلغاء طلب التصوير.';

  @override
  String get ppActionRequestCancelFailed =>
      'تعذّر إلغاء طلب التصوير. جرّب تاني.';

  @override
  String get ppActionPermissionDeleteFailed =>
      'تعذّر حذف إذن التصوير. جرّب تاني.';

  @override
  String get marketingMenuFieldPhotoReports => 'تقارير الصور الميدانية';

  @override
  String get logoutConfirmSemantics => 'تأكيد تسجيل الخروج';

  @override
  String get hrShellNavAttendance => 'الحضور';

  @override
  String get mpHomePulseTitle => 'المؤشرات والنبض اللحظي';

  @override
  String mpHomeWelcome(String name) {
    return 'مرحباً بك، $name';
  }

  @override
  String get mpHomeRoleTitle => 'مسؤول تسويق العروض الترويجية';

  @override
  String get mpHomeResponsibilities => 'المهام والمسؤوليات التشغيلية:';

  @override
  String get mpHomeDutyApproveTitle => 'مراجعة واعتماد أذونات التصوير';

  @override
  String get mpHomeDutyApproveSubtitle =>
      'فحص واعتماد طلبات تصوير العروض المقدمة من الشركات مع تحديد الأقسام والمدد الزمنية.';

  @override
  String get mpHomeDutyTasksSubtitle =>
      'إرسال وتوجيه المهام الميدانية لمسؤولي الفروع لمتابعة تجهيز العروض والالتزام بالمعايير.';

  @override
  String get mpHomeDutyAuditTitle => 'متابعة تقارير الصور الميدانية';

  @override
  String get mpHomeDutyAuditSubtitle =>
      'الاطلاع على الصور المرفوعة ميدانياً من المناديب داخل الفروع المعتمدة والتأكد من صحتها.';

  @override
  String get mpHomePendingRequests => 'طلبات بانتظار الاعتماد';

  @override
  String get mpHomeActivePermissions => 'أذونات نشطة وسارية';

  @override
  String get mpHomeGuidanceTitle => 'إرشادات تشغيلية للمسؤول';

  @override
  String get mpHomeGuidancePin =>
      'تأكد من اختيار وتثبيت الأقسام التي تتابعها من شريط الفلترة لظهور الإشعارات والطلبات الخاصة بك فوراً.';

  @override
  String get mpHomeGuidanceContact =>
      'استخدم أيقونة الاتصال أو الواتساب بجانب زر الحذف للتواصل السريع مع مشرف الشركة عند الحاجة لتعديل الفروع أو المدة.';

  @override
  String get mpHomeGuidanceTasks =>
      'أرسل مهام واضحة لمسؤولي تسويق الفروع مع تحديد الفرع وتفاصيل العرض الترويجي المطلوب تصويره ومتابعته.';

  @override
  String get needsReviewTab => 'محتاج مراجعة';

  @override
  String get needsReviewEmpty => 'مفيش طلبات مدفوعة محتاجة مراجعة.';

  @override
  String get needsReviewLoadError => 'تعذر تحميل الطلبات اللي محتاجة مراجعة.';

  @override
  String get needsReviewRefunded => 'تم الاسترداد';

  @override
  String get needsReviewCredit => 'تحويل الرصيد';

  @override
  String get needsReviewCancel => 'إلغاء';

  @override
  String get needsReviewDone => 'اتسجّل القرار.';

  @override
  String get needsReviewFailed => 'تعذر تسجيل القرار.';

  @override
  String get needsReviewNoAction =>
      'مفيش استرداد هنا، الطلب ده بيتعالج من شاشة الطلبات.';

  @override
  String get needsReviewConfirmRefundTitle => 'تسجّل إن المبلغ اترجع؟';

  @override
  String needsReviewConfirmRefundBody(String amount) {
    return '$amount رجع للي دفع برّه التطبيق. مفيش فلوس بتتحوّل من هنا، القرار بس اللي بيتسجّل.';
  }

  @override
  String get needsReviewConfirmCreditTitle => 'تحوّل المبلغ رصيد للشركة؟';

  @override
  String needsReviewConfirmCreditBody(String amount, String company) {
    return '$amount هيتضاف لرصيد $company. مفيش فلوس بتتحوّل من هنا.';
  }

  @override
  String needsReviewDelegates(int count) {
    return '$count مندوب';
  }

  @override
  String get needsReviewMethodPaymob => 'Paymob';

  @override
  String get needsReviewMethodInstaPay => 'InstaPay';

  @override
  String get needsReviewMethodCompanyDeduction => 'خصم من الشركة';

  @override
  String get needsReviewReasonAfterReversal => 'اتدفع تاني بعد استرداد';

  @override
  String get needsReviewReasonReversed => 'اترجع من Paymob';

  @override
  String get needsReviewReasonDuplicate => 'اتدفع مرتين';

  @override
  String get needsReviewReasonRejected => 'اترفض بعد الدفع';

  @override
  String get needsReviewReasonCoverage => 'المندوب مشترك بطلب تاني';

  @override
  String get needsReviewReasonDelegateDeleted => 'المندوب اتمسح بعد الدفع';

  @override
  String get needsReviewReasonLateEvent => 'حدث متأخر من Paymob على طلب مدفوع';

  @override
  String get needsReviewReasonApplyFailed => 'الاشتراك ماتطبّقش';

  @override
  String get needsReviewReasonAutoApprove => 'الموافقة التلقائية وقفت';

  @override
  String get needsReviewReasonSuperseded => 'دفع على محاولة قديمة';

  @override
  String get needsReviewReasonUnknown => 'محتاج مراجعة';

  @override
  String get regTitle => 'طلب تعديل حضور';

  @override
  String get regSend => 'إرسال الطلب';

  @override
  String get regDay => 'اليوم';

  @override
  String get regDayHelper => 'خلال آخر 7 أيام';

  @override
  String get regSession => 'الجلسة';

  @override
  String get regNoSession => 'لا يوجد حضور مسجّل في هذا اليوم';

  @override
  String get regNoCheckOut => 'بدون انصراف';

  @override
  String regRecordedNow(String times) {
    return 'المسجّل: $times';
  }

  @override
  String get regCheckIn => 'وقت الحضور';

  @override
  String get regCheckOut => 'وقت الانصراف';

  @override
  String get regPickTime => 'اختر الوقت';

  @override
  String get regReason => 'السبب';

  @override
  String get regAttach => 'إرفاق صورة (اختياري)';

  @override
  String get regAttachChange => 'تغيير الصورة';

  @override
  String get regRecorded => 'المسجّل';

  @override
  String get regRequested => 'المطلوب';

  @override
  String get regNothing => 'لا يوجد حضور';

  @override
  String get regStatusPending => 'قيد المراجعة';

  @override
  String get regStatusApproved => 'تمت الموافقة';

  @override
  String get regStatusRejected => 'مرفوض';

  @override
  String get regStatusCancelled => 'ملغي';

  @override
  String get regSent => 'تم إرسال طلب تعديل الحضور';

  @override
  String get regFailed => 'تعذّر تنفيذ الطلب. حاول مرة أخرى.';

  @override
  String get regNeedTimes => 'اختر وقت الحضور ووقت الانصراف';

  @override
  String get regOutBeforeIn => 'يجب أن يكون وقت الانصراف بعد وقت الحضور';

  @override
  String get regFuture => 'لا يمكن طلب تعديل لوقت لم يأتِ بعد';

  @override
  String get regNeedReason => 'اكتب سبب الطلب';

  @override
  String get regNoChange => 'الأوقات المطلوبة هي نفس المسجّلة';

  @override
  String get regSection => 'طلبات تعديل الحضور';

  @override
  String get regCancel => 'إلغاء الطلب';

  @override
  String get regCancelConfirm => 'إلغاء طلب تعديل الحضور؟';

  @override
  String get regCancelBody => 'يمكنك إرسال طلب جديد لنفس اليوم بعد الإلغاء.';

  @override
  String get regCancelled => 'تم إلغاء الطلب';

  @override
  String regReviewedBy(String name) {
    return 'راجعه: $name';
  }

  @override
  String regRejectNote(String note) {
    return 'سبب الرفض: $note';
  }

  @override
  String get regApprove => 'قبول';

  @override
  String get regReject => 'رفض';

  @override
  String get regRejectTitle => 'رفض طلب تعديل الحضور';

  @override
  String get regRejectField => 'سبب الرفض';

  @override
  String get regRejectConfirm => 'رفض الطلب';

  @override
  String get regApproveTitle => 'قبول طلب تعديل الحضور؟';

  @override
  String regApproveBody(String name, String day) {
    return 'سيتم تعديل حضور $name يوم $day إلى المطلوب، ويُسجّل في سجل التعديلات.';
  }

  @override
  String get regApproveConfirm => 'قبول وتعديل الحضور';

  @override
  String get regApproved => 'تم قبول الطلب وتعديل الحضور';

  @override
  String get regRejected => 'تم رفض الطلب';

  @override
  String get regHrEmpty => 'لا توجد طلبات في هذا التصنيف';

  @override
  String get regViewAttachment => 'عرض المرفق';

  @override
  String get regAttachmentFailed => 'تعذّر فتح المرفق';

  @override
  String get regLoadFailed => 'تعذّر تحميل طلبات تعديل الحضور';

  @override
  String get regNewRequest => 'طلب تعديل حضور';

  @override
  String get regTabDelegate => 'تعديل الحضور';

  @override
  String get regTabLeaves => 'الإجازات والأعذار';

  @override
  String get regTabHrRequests => 'طلبات التعديل';

  @override
  String get regTabHrLog => 'سجل التعديلات';

  @override
  String get regEmptyDelegate => 'لا توجد طلبات تعديل حضور بعد';

  @override
  String get taskChecklistTitle => 'الخطوات الفرعية';

  @override
  String taskChecklistCount(int count) {
    return '$count من 20 خطوة';
  }

  @override
  String get taskChecklistAddStep => 'إضافة خطوة';

  @override
  String taskChecklistStepLabel(int number) {
    return 'الخطوة $number';
  }

  @override
  String get taskChecklistRemoveStep => 'حذف الخطوة';

  @override
  String get taskChecklistReorderStep => 'اسحب لتغيير الترتيب';

  @override
  String get taskChecklistRequireAll => 'لازم كل الخطوات تخلص قبل «تم»';

  @override
  String get taskChecklistRequireAllHint =>
      'المندوب مش هيقدر ينهي المهمة غير لما يعلّم كل الخطوات';

  @override
  String taskChecklistDoneAt(String time) {
    return 'اتعملت $time';
  }

  @override
  String taskChecklistStepsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'فاضل $count خطوة. علّم كل الخطوات علشان تقدر تنهي المهمة',
      few: 'فاضل $count خطوات. علّم كل الخطوات علشان تقدر تنهي المهمة',
      two: 'فاضل خطوتين. علّم كل الخطوات علشان تقدر تنهي المهمة',
      one: 'فاضل خطوة واحدة. علّم كل الخطوات علشان تقدر تنهي المهمة',
    );
    return '$_temp0';
  }

  @override
  String get taskChecklistSharedHint => 'الخطوات للمهام اللي رايحة لمندوب واحد';

  @override
  String get taskChecklistMaxReached => '20 خطوة بالكتير';

  @override
  String get taskChecklistSaveFailed => 'الخطوة ماتحفظتش. جرّب تاني';

  @override
  String taskChecklistProgressLabel(int done, int total) {
    return '$done من $total خطوات خلصت';
  }

  @override
  String get helpVideosTitle => 'شرح التطبيق';

  @override
  String get helpVideosNewSection => 'الجديد في التطبيق';

  @override
  String get helpVideosNewLabel => 'جديد';

  @override
  String get helpVideosForSupervisor => 'شرح المشرف';

  @override
  String get helpVideosForDelegate => 'شرح المندوب';

  @override
  String helpVideosStepsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count خطوة',
      few: '$count خطوات',
      two: 'خطوتين',
      one: 'خطوة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get helpVideosSteps => 'الخطوات';

  @override
  String get helpVideosRelated => 'كمّل في نفس الموضوع';

  @override
  String get helpVideosOpenScreen => 'افتح الشاشة';

  @override
  String get helpVideosOther => 'مواضيع تانية';

  @override
  String get helpVideosEmpty => 'لسه مفيش فيديوهات شرح';

  @override
  String get helpVideosEmptyBody => 'أول ما ينزل فيديو جديد هيظهر هنا.';

  @override
  String get helpVideosLoadFailed => 'الفيديوهات ماظهرتش';

  @override
  String get helpVideosPlaybackFailed => 'الفيديو ماشتغلش';

  @override
  String get helpVideosCheckConnection => 'اتأكد من النت وجرّب تاني.';

  @override
  String get helpVideosNotOnWeb => 'الفيديو بيشتغل من تطبيق الموبايل.';

  @override
  String get helpVideosWatch => 'شوف الفيديو';

  @override
  String get notifKindGuide => 'شرح';

  @override
  String get supervisorTabLeaves => 'الإجازات والأعذار';

  @override
  String get supervisorTabSubscriptions => 'اشتراكات المناديب';

  @override
  String get supervisorTabUnbinds => 'طلبات الفك';

  @override
  String get supervisorStatAttempts => 'المحاولات';

  @override
  String get supervisorTabBinding => 'ربط الأجهزة';

  @override
  String filterPendingCount(String count) {
    return 'قيد المراجعة $count';
  }

  @override
  String filterApprovedCount(String count) {
    return 'المعتمدة $count';
  }

  @override
  String filterRejectedCount(String count) {
    return 'المرفوضة $count';
  }

  @override
  String filterAllCount(String count) {
    return 'الكل $count';
  }

  @override
  String filterTodayCount(String count) {
    return 'اليوم $count';
  }

  @override
  String filterBoundCount(String count) {
    return 'مربوط $count';
  }

  @override
  String filterUnboundCount(String count) {
    return 'متاح للربط $count';
  }

  @override
  String get supervisorPhotosTitle => 'نظام الصور';

  @override
  String get supervisorTabPhotoPermissions => 'أذونات الصور';

  @override
  String get supervisorAttendanceLog => 'سجل الحضور';

  @override
  String get supervisorSearchDelegate => 'بحث باسم المندوب';

  @override
  String get supervisorFilterTooltip => 'تصفية';

  @override
  String get supervisorExportTooltip => 'تصدير Excel';

  @override
  String get supervisorPreviousDay => 'اليوم السابق';

  @override
  String get supervisorNextDay => 'اليوم التالي';

  @override
  String get supervisorPickDay => 'اختيار اليوم';

  @override
  String get supervisorThisMonth => 'الشهر ده';

  @override
  String get supervisorPermissionWaiting => 'في انتظار الموافقة';

  @override
  String get supervisorCheckIn => 'حضور';

  @override
  String get supervisorCheckOut => 'انصراف';

  @override
  String supervisorAdjustedBy(String name) {
    return 'بواسطة $name';
  }

  @override
  String get supervisorApprovedBy => 'اعتمده: ';

  @override
  String get supervisorSecurityCheck => 'الفحص الأمني للتسجيل';

  @override
  String get supervisorGeofenceCheck => 'فحص مكان التسجيل';

  @override
  String supervisorBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فرع',
      few: '$count فروع',
      two: 'فرعين',
      one: 'فرع واحد',
      zero: 'بدون فروع',
    );
    return '$_temp0';
  }

  @override
  String filterPresentCount(String count) {
    return 'حاضر $count';
  }

  @override
  String filterDepartedCount(String count) {
    return 'انصرف $count';
  }

  @override
  String filterAbsentCount(String count) {
    return 'لم يحضر $count';
  }

  @override
  String filterLeaveCount(String count) {
    return 'إجازات $count';
  }

  @override
  String filterViolationCount(String count) {
    return 'مخالفات $count';
  }

  @override
  String filterActiveCount(String count) {
    return 'النشطة $count';
  }

  @override
  String filterWaitingCount(String count) {
    return 'المعلقة $count';
  }

  @override
  String filterExpiredCount(String count) {
    return 'المنتهية $count';
  }

  @override
  String get supervisorAllDelegates => 'جميع المناديب';

  @override
  String get sppPermissionTitle => 'إذن تصوير';

  @override
  String get afPeriodToday => 'اليوم';

  @override
  String get afPeriodLast7 => 'آخر 7 أيام';

  @override
  String get afPeriodLast30 => 'آخر 30 يوم';

  @override
  String get afPeriodCustom => 'فترة محددة…';

  @override
  String afPeriodRange(String from, String to) {
    return 'من $from إلى $to';
  }

  @override
  String get afPeriodTooltip => 'اختيار الفترة';

  @override
  String afPeriodPickerHelp(int days) {
    return 'اختر فترة لا تزيد عن $days يوم';
  }

  @override
  String afPeriodTooLong(int days) {
    return 'الفترة أطول من $days يوم. اختر فترة أقصر.';
  }

  @override
  String afPeriodNote(String period) {
    return 'المعروض والبحث والتصدير وعدد المناديب والأجهزة عن فترة: $period';
  }

  @override
  String get afLoadError => 'تعذر تحميل سجلات كشف التزييف';

  @override
  String afIncidentDaysInPeriod(String days, String period) {
    return '، مع توثيق رصد تزييف الموقع للمندوب في ($days منفصلة) خلال فترة: $period';
  }

  @override
  String afFraudDaysInPeriod(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أيام مختلفة',
      two: 'يومين مختلفين',
      one: 'يوم واحد',
    );
    return 'رُصدت محاولات التزييف في $count $_temp0 خلال الفترة المعروضة';
  }

  @override
  String get msrCompanyCode => 'كود الشركة';

  @override
  String get msrCompanyCodeHint => 'مثال: 4818';

  @override
  String get msrClear => 'مسح';

  @override
  String get msrSearchCompany => 'بحث عن الشركة';

  @override
  String get msrDelegateName => 'اسم المندوب';

  @override
  String get msrDelegateNameHint => 'مثال: أحمد محمد';

  @override
  String get msrPhone => 'رقم الموبايل';

  @override
  String get msrOptional => 'اختياري';

  @override
  String get msrSearchDelegate => 'بحث عن المندوب';

  @override
  String get msrTitle => 'البحث';

  @override
  String get msrResults => 'النتائج';

  @override
  String get msrNotSearched => 'لم يتم البحث بعد';

  @override
  String get msrUseFields => 'استخدم حقول البحث أعلاه';

  @override
  String get msrSearching => 'جاري البحث...';

  @override
  String get msrNoCompanies => 'لا توجد شركات مطابقة';

  @override
  String get msrNoDelegates => 'لا يوجد مندوبين مطابقين';

  @override
  String get msrError => 'حدث خطأ';

  @override
  String get msrEnterCompanyCode => 'يرجى إدخال كود الشركة';

  @override
  String get msrEnterDelegate => 'يرجى إدخال اسم المندوب أو رقم الموبايل';

  @override
  String get msrNoOrgError => 'خطأ: لم يتم العثور على معرف المنظمة';

  @override
  String get msrNoOrg => 'لم يتم العثور على معرف المنظمة';

  @override
  String get msrSignInAgain => 'يرجى تسجيل الدخول مرة أخرى';

  @override
  String get msrClearSearch => 'مسح البحث';

  @override
  String get msrCompany => 'شركة';

  @override
  String get msrDelegate => 'مندوب';

  @override
  String get msrDeferredPayment => 'دفع مؤجل';

  @override
  String msrResultsCount(String count) {
    return 'النتائج: $count';
  }

  @override
  String msrFoundCompanies(int count) {
    return 'وُجد $count شركة';
  }

  @override
  String msrFoundDelegates(int count) {
    return 'وُجد $count مندوب';
  }

  @override
  String msrQuery(String query) {
    return 'البحث: \"$query\"';
  }

  @override
  String msrCode(String code) {
    return 'الكود: $code';
  }

  @override
  String msrDelegatesCount(int count) {
    return '$count مندوب';
  }

  @override
  String get tableViolation => 'المخالفة';

  @override
  String get tableAmount => 'المبلغ';

  @override
  String get tableRecordedBy => 'المحرر';

  @override
  String get tableTask => 'المهمة';

  @override
  String get tableApprovedBy => 'وافق عليه';

  @override
  String tableDateRange(String start, String end) {
    return '$start ← $end';
  }

  @override
  String get bmmPendingPhotos => 'طلبات تصوير معلقة';

  @override
  String get bmmPendingPenalties => 'غرامات مستنية اعتمادك';

  @override
  String get bmmOpenTasks => 'المهام المفتوحة';

  @override
  String get bmmNoPendingPenalties => 'مفيش غرامات مستنية اعتمادك';

  @override
  String get bmmNoOpenTasks => 'مفيش مهام مفتوحة';

  @override
  String get taskCreatedColumn => 'تاريخ الإنشاء';

  @override
  String bmmRequestsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب',
      few: '$count طلبات',
      two: 'طلبين',
      one: 'طلب واحد',
    );
    return '$_temp0';
  }

  @override
  String bmmPenaltiesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count غرامة',
      few: '$count غرامات',
      two: 'غرامتين',
      one: 'غرامة واحدة',
    );
    return '$_temp0';
  }

  @override
  String bmmTasksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مهمة',
      few: '$count مهام',
      two: 'مهمتين',
      one: 'مهمة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get permReportTitle => 'تقرير أذونات التصوير المالي';

  @override
  String get permReportActiveCompanies => 'الشركات المفعّلة';

  @override
  String get permReportTotalDeduction => 'إجمالي الخصم';

  @override
  String get permReportDetails => 'تفاصيل الأذونات النشطة';

  @override
  String get permReportMonthlyValue => 'قيمة الإذن شهرياً';

  @override
  String get permReportEmpty => 'لا توجد شركات لديها أذونات تصوير نشطة حالياً.';

  @override
  String get permReportExport => 'تصدير Excel';

  @override
  String get permReportExportFailed =>
      'فشل في تصدير التقرير، يرجى المحاولة لاحقاً.';

  @override
  String get permReportShareText => 'تقرير فواتير أذونات التصوير للشركات';

  @override
  String get permReportCsvHeader =>
      'اسم الشركة,كود الشركة,قيمة الاشتراك الشهري';

  @override
  String get penCreatedDone => 'تم تسجيل الغرامة والمخالفة بنجاح.';

  @override
  String get penUpdatedDone => 'تم حفظ وتعديل بيانات ومستندات المخالفة بنجاح.';

  @override
  String get penStatusUpdatedDone => 'تم تحديث حالة المخالفة بنجاح.';

  @override
  String get penDeletedDone => 'تم حذف المخالفة بنجاح.';

  @override
  String penSavedUploadsFailed(int count) {
    return 'اتحفظت المخالفة، لكن تعذر رفع المرفقات ($count). افتح المخالفة وعدّلها لإضافتها.';
  }

  @override
  String get sndTitle => 'إرسال إشعار';

  @override
  String get sndTabNew => 'إشعار جديد';

  @override
  String get sndTabSent => 'المرسلة';

  @override
  String get sndTemplates => 'قوالب سريعة';

  @override
  String get sndTplUpdate => 'تحديث إلزامي';

  @override
  String get sndTplRelease => 'إصدار جديد';

  @override
  String get sndTplMaintenance => 'صيانة مجدولة';

  @override
  String get sndTplNotice => 'تعميم إداري';

  @override
  String get sndType => 'نوع الإشعار';

  @override
  String get sndTypeUpdate => 'تحديث';

  @override
  String get sndTypeAnnouncement => 'إعلان';

  @override
  String get sndTypeAlert => 'تنبيه';

  @override
  String get sndFieldTitle => 'عنوان الإشعار';

  @override
  String get sndFieldBody => 'نص الإشعار';

  @override
  String get sndTitleRequired => 'اكتب عنوان الإشعار';

  @override
  String get sndBodyRequired => 'اكتب نص الإشعار';

  @override
  String get sndAudience => 'يوصل لمين';

  @override
  String get sndAllApp => 'كل مستخدمي التطبيق';

  @override
  String get sndAllCompany => 'كل مستخدمي شركتك';

  @override
  String get sndAllOrg => 'كل مستخدمي منظمتك';

  @override
  String get sndByRole => 'وظيفة محددة';

  @override
  String get sndByOrg => 'منظمة محددة';

  @override
  String get sndByUser => 'شخص واحد برقم موبايله';

  @override
  String get sndRole => 'الوظيفة';

  @override
  String get sndRoleDelegates => 'المناديب والمروجين';

  @override
  String get sndRoleSupervisors => 'المشرفين';

  @override
  String get sndRoleMarketing => 'تسويق الفروع';

  @override
  String get sndRoleAdmins => 'مسؤولي الشركات';

  @override
  String get sndPhoneRequired => 'اكتب رقم الموبايل';

  @override
  String get sndSendingNow => 'جاري الإرسال…';

  @override
  String get sndConfirmTitle => 'ترسل الإشعار؟';

  @override
  String sndConfirmBody(String audience) {
    return 'هيوصل إلى: $audience. ومش هينفع ترجع فيه.';
  }

  @override
  String get sndNobody => 'مفيش حد مطابق للاختيار ده في نطاقك.';

  @override
  String sndSentTo(String audience) {
    return 'اتبعت الإشعار إلى $audience';
  }

  @override
  String get sndPreview => 'المعاينة';

  @override
  String get sndPreviewHint => 'شكله على الموبايل';

  @override
  String get sndPreviewTitle => 'العنوان هيظهر هنا';

  @override
  String get sndPreviewBody => 'النص هيظهر هنا';

  @override
  String get sndAppName => 'تساهيل';

  @override
  String get sndNow => 'الآن';

  @override
  String get sndUpdateNow => 'حدّث الآن';

  @override
  String get sndLoadError => 'تعذر تحميل الإشعارات المرسلة';

  @override
  String get sndEmpty => 'لسه مفيش إشعارات مرسلة';

  @override
  String get sndEmptyHint => 'أي إشعار هتبعته هيظهر هنا، وتقدر تبعته تاني.';

  @override
  String get sndUntitled => 'بدون عنوان';

  @override
  String get sndTo => 'المستهدف';

  @override
  String get sndBy => 'المرسل';

  @override
  String get sndDate => 'تاريخ الإرسال';

  @override
  String get sndResend => 'إرسال تاني';

  @override
  String get sndDetails => 'تفاصيل الإشعار';

  @override
  String get sndErrGlobalOnly =>
      'البث العام لجميع المستخدمين متاح للإدارة العليا والدعم الفني فقط.';

  @override
  String get sndErrType =>
      'إشعارات تحديث التطبيق متاحة للإدارة العليا والدعم الفني فقط.';

  @override
  String get sndErrScope => 'لا يمكنك الإرسال خارج نطاق شركتك أو منظمتك.';

  @override
  String get sndErrRole => 'ليست لديك صلاحية إرسال الإشعارات.';

  @override
  String get sndErrNotFound =>
      'لم يتم العثور على مستخدم بهذا الرقم داخل نطاقك.';

  @override
  String get sndErrPhone => 'رقم الهاتف غير صحيح.';

  @override
  String get sndErrTooMany =>
      'عدد المستلمين كبير جداً لإرسال واحد. اختر فئة أو نطاقاً أصغر.';

  @override
  String get sndErrTooLong => 'العنوان أو نص الإشعار طويل جداً.';

  @override
  String get sndErrDenied => 'ليست لديك صلاحية لهذا الإرسال.';

  @override
  String get sndErrSignIn => 'يرجى تسجيل الدخول مرة أخرى.';

  @override
  String get sndErrNetwork =>
      'تعذّر الاتصال بالخادم. تحقق من الإنترنت وحاول مرة أخرى.';

  @override
  String get sndErrFailed => 'تعذر إرسال الإشعار. حاول مرة أخرى.';

  @override
  String get ctAssigneeTitle => 'اختر جهة تعيين المهمة';

  @override
  String get ctAssigneeSearch => 'ابحث بالاسم';

  @override
  String get ctAssigneeEmpty => 'مفيش نتايج مطابقة';

  @override
  String get ctTeams => 'القطاعات';

  @override
  String get ctBranchMarketing => 'تسويق الفروع';

  @override
  String get ctPromotionMarketing => 'تسويق العروض';

  @override
  String get ctDelegates => 'المناديب';

  @override
  String get ctTeamBranchMarketing => 'قطاع تسويق الفروع';

  @override
  String get ctTeamPromotion => 'قطاع تسويق العروض';

  @override
  String get ctAllSupervisors => 'جميع مشرفي الشركة';

  @override
  String get ctAllDelegatesHint => 'كل مناديب الشركة';

  @override
  String get ctAllStaffHint => 'كل موظفي القطاع';

  @override
  String get ctFieldDelegate => 'مندوب ميداني';

  @override
  String get ctBranchMarketer => 'موظف تسويق الفروع';

  @override
  String get ctPromotionMarketer => 'موظف تسويق العروض';

  @override
  String get salaryEstimated => 'تقديري';

  @override
  String get salaryEstimateNote =>
      'ده تقدير، والرقم النهائي بيحدده الـ HR آخر الشهر';

  @override
  String get salaryPreviousMonthNote => 'تقديري، ممكن يختلف عن اللي اتصرف';

  @override
  String get salaryLoadFailedBody => 'مش منك. جرّب تاني بعد دقيقة';

  @override
  String get salaryExpectedNet => 'الصافي المتوقع';

  @override
  String get salaryAttendedDays => 'أيام الحضور';

  @override
  String get salaryWorkHours => 'ساعات الشغل';

  @override
  String get salaryPaidLeave => 'إجازات مدفوعة';

  @override
  String get salaryUnpaidLeave => 'إجازات من غير مرتب';

  @override
  String get salaryAbsence => 'الغياب';

  @override
  String get salaryPenalties => 'الجزاءات اللي هتتخصم';

  @override
  String salaryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      few: '$count أيام',
      two: 'يومين',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String salaryForgottenDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      few: '$count أيام',
      two: 'يومين',
      one: 'يوم واحد',
    );
    return '$_temp0 من غير انصراف، فساعاتهم مش محسوبة لحد ما الـ HR يسجلها. كلّم المشرف';
  }

  @override
  String get addChoiceQuestion => 'المندوب هيشتغل فين؟';

  @override
  String get addChoiceHint =>
      'اختار المكان الأول، وهنفتح لك الورق المطلوب ليه.';

  @override
  String get addChoiceFathallaTitle => 'فتح الله ماركت';

  @override
  String get addChoiceFathallaSubtitle => 'نفس ورق وخطوات موقع فتح الله';

  @override
  String get addChoiceFathallaPapers => '7 أوراق، منهم إيصالين بالكود';

  @override
  String get addChoiceFathallaReview => 'أدمن فتح الله بيراجع الطلب';

  @override
  String get addChoiceFathallaAttendance => 'الحضور بالـ QR';

  @override
  String get addChoiceFathallaNotRegistered =>
      'شركتك لسه مش مسجلة في فتح الله. أدمن فتح الله لازم يسجلها الأول.';

  @override
  String get addChoiceGeneralTitle => 'الشركات العامة';

  @override
  String get addChoiceGeneralSubtitle => 'باقي سلاسل شركتك ماعدا فتح الله';

  @override
  String get addChoiceGeneralPapers => 'صورة شخصية ووش وضهر البطاقة';

  @override
  String get addChoiceGeneralAttendance => 'الحضور بالموقع';

  @override
  String get addChoiceGeneralNoChains =>
      'شركتك مش مشتركة في سلسلة تانية غير فتح الله. ضيف سلسلة للشركة الأول.';

  @override
  String get addChoiceNote =>
      'المندوب اللي يتضاف من «الشركات العامة» مش بيدخل فتح الله.';

  @override
  String get addChoiceLoadFailed => 'ماقدرناش نحمّل سلاسل شركتك';

  @override
  String get addChoiceLoadFailedHint => 'اتأكد من النت وجرّب تاني.';

  @override
  String get fatTitle => 'ورق فتح الله ماركت';

  @override
  String get fatStepInfo => 'بيانات المندوب';

  @override
  String get fatStepPapers => 'الورق';

  @override
  String get fatStepReview => 'المراجعة';

  @override
  String fatStepOf(int step) {
    return 'خطوة $step من 3';
  }

  @override
  String get fatFirstName => 'الاسم الأول';

  @override
  String get fatMiddleName => 'الاسم الأوسط';

  @override
  String get fatLastName => 'الاسم الأخير';

  @override
  String get fatMotherName => 'اسم الأم';

  @override
  String get fatNationalId => 'الرقم القومي أو الهوية الإماراتية';

  @override
  String get fatNationalIdHint =>
      'مع الهوية الإماراتية: الأوسط واسم الأم والمدينة اختياري';

  @override
  String get fatPhone => 'رقم الموبايل';

  @override
  String get fatPhoneHint => 'بيدخل بيه التطبيق';

  @override
  String get fatPhoneInvalid =>
      'اكتب رقم مصري 11 رقم بيبدأ بـ 01، أو رقم إماراتي بيبدأ بـ 05';

  @override
  String get fatGender => 'النوع';

  @override
  String get fatCity => 'المدينة';

  @override
  String get fatCityHint => 'اختار المدينة';

  @override
  String get fatFieldRequired => 'الخانة دي مطلوبة';

  @override
  String get fatNameShort => 'حرفين على الأقل';

  @override
  String get fatDraftNote => 'المسودة بتتحفظ على موبايلك أول بأول';

  @override
  String get fatDraftRestored => 'رجّعنا لك المسودة اللي ماكملتش';

  @override
  String get fatDraftDiscard => 'مسح المسودة';

  @override
  String get fatDraftDiscardTitle => 'تمسح المسودة؟';

  @override
  String get fatDraftDiscardBody =>
      'البيانات والورق اللي ضفتهم هيتمسحوا من الموبايل.';

  @override
  String get fatNextPapers => 'التالي: الورق';

  @override
  String get fatNextReview => 'التالي: المراجعة';

  @override
  String get fatPrevious => 'السابق';

  @override
  String get fatSend => 'إرسال الطلب';

  @override
  String fatPapersReady(int ready) {
    return '$ready من 7 أوراق جاهزة';
  }

  @override
  String get fatPapersTypes => 'صور أو PDF';

  @override
  String get fatPaperPhoto => 'الصورة الشخصية';

  @override
  String get fatPaperPhotoHint => 'خلفية بيضا والوش واضح';

  @override
  String get fatPaperId => 'البطاقة';

  @override
  String get fatPaperIdHint => 'الوش والضهر في ملف واحد';

  @override
  String get fatPaperAuth => 'خطاب التفويض';

  @override
  String get fatPaperAuthHint => 'مستند تفويض موقّع';

  @override
  String get fatPaperInsurance => 'التأمين';

  @override
  String get fatPaperOneOf => 'اختار ورقة واحدة';

  @override
  String get fatInsuranceLetter => 'خطاب';

  @override
  String get fatInsuranceS1 => 'س 1';

  @override
  String get fatPaperHealth => 'الشهادة الصحية';

  @override
  String get fatHealthCertificate => 'الشهادة';

  @override
  String get fatHealthReceipt => 'إيصالها';

  @override
  String get fatPaperReceipt => 'إيصال الدفع';

  @override
  String get fatPaperReceiptHint => 'مين هيدفع؟';

  @override
  String get fatPaysDelegate => 'المندوب';

  @override
  String get fatPaysCompany => 'الشركة';

  @override
  String get fatPaysCompanyNote =>
      'المبلغ يتخصم من حساب الشركة، ومش محتاج إيصال ولا رقم.';

  @override
  String get fatPaperElectronic => 'إيصال الدفع الإلكتروني';

  @override
  String get fatPaperElectronicHint => 'لكل مندوب جديد';

  @override
  String fatAmount(String amount) {
    return 'المبلغ: $amount';
  }

  @override
  String get fatReceiptNumber => 'رقم الإيصال';

  @override
  String get fatReceiptNumberHint => 'أرقام بس';

  @override
  String get fatCodeSame => 'رقمين الإيصالين لازم يكونوا مختلفين';

  @override
  String get fatOptional => 'اختياري';

  @override
  String get fatAttach => 'إرفاق الملف';

  @override
  String fatAttachFor(String paper) {
    return 'إرفاق $paper';
  }

  @override
  String get fatReplace => 'تغيير';

  @override
  String fatRemoveFor(String paper) {
    return 'حذف $paper';
  }

  @override
  String get fatFromCamera => 'تصوير بالكاميرا';

  @override
  String get fatFromGallery => 'صورة من المعرض';

  @override
  String get fatFromFiles => 'ملف PDF أو صورة';

  @override
  String get fatPaperMissing => 'الورقة دي مطلوبة';

  @override
  String get fatFileType => 'الملف لازم يكون صورة (JPG أو PNG أو WEBP) أو PDF';

  @override
  String fatFileSize(int mb) {
    return 'الملف أكبر من $mb ميجا';
  }

  @override
  String get fatFileEmpty => 'الملف فاضي أو مش مقروء';

  @override
  String get fatPickFailed =>
      'ماقدرناش نفتح الملف. اتأكد من إذن الكاميرا أو الصور.';

  @override
  String get fatFixPapers => 'كمّل الورق الناقص الأول';

  @override
  String get fatReviewInfo => 'البيانات';

  @override
  String get fatReviewName => 'الاسم';

  @override
  String fatReviewPapers(int count) {
    return 'الورق: $count من 7';
  }

  @override
  String get fatEdit => 'تعديل';

  @override
  String get fatNotAttached => 'مش مرفق';

  @override
  String fatNumber(String code) {
    return 'رقم $code';
  }

  @override
  String get fatTotalReceipts => 'إجمالي الإيصالات';

  @override
  String get fatReviewNote => 'الطلب هيروح لأدمن فتح الله يراجعه.';

  @override
  String get fatSending => 'بنرفع الورق ونبعت الطلب…';

  @override
  String get fatSent => 'الطلب اتبعت لأدمن فتح الله';

  @override
  String get fatSentEarlier =>
      'الطلب كان اتبعت خلاص من المحاولة اللي فاتت، بالبيانات والورق اللي كانوا فيها';

  @override
  String get fatMaintenance =>
      'فتح الله واقفة مؤقتاً للصيانة. مسودتك محفوظة، جرّب بعدين.';

  @override
  String get fatCompanyMissing =>
      'شركتك لسه مش مسجلة في فتح الله. أدمن فتح الله لازم يسجلها الأول.';

  @override
  String get fatUploadFailed => 'رفع الملفات ماكملش. اتأكد من النت وجرّب تاني.';

  @override
  String get fatUnconfirmed =>
      'النت قطع والطلب بيتبعت. دوس «إرسال الطلب» تاني، ومش هيتكرر.';

  @override
  String get fatReviewDeducted => 'خصم من الشركة';

  @override
  String get fatTab => 'فتح الله';

  @override
  String get fatSearch => 'بحث باسم المندوب أو كوده';

  @override
  String fatFilterAll(int count) {
    return 'الكل ($count)';
  }

  @override
  String fatFilterFix(int count) {
    return 'مطلوب تعديل ($count)';
  }

  @override
  String fatFilterPending(int count) {
    return 'قيد المراجعة ($count)';
  }

  @override
  String get fatStatusPending => 'قيد المراجعة';

  @override
  String get fatStatusFix => 'مطلوب تعديل';

  @override
  String get fatStatusApproved => 'اتوافق عليه';

  @override
  String get fatStatusRejected => 'مرفوض';

  @override
  String get fatStatusCancelled => 'ملغي';

  @override
  String get fatStatusOther => 'حالة تانية';

  @override
  String get fatActionCreate => 'مندوب جديد';

  @override
  String get fatActionUpdate => 'تعديل بيانات أو ورق';

  @override
  String get fatActionSuspend => 'إيقاف مندوب';

  @override
  String get fatActionActivate => 'تفعيل مندوب';

  @override
  String get fatActionDelete => 'حذف مندوب';

  @override
  String get fatActionNewCard => 'كارنيه جديد';

  @override
  String get fatActionLostCard => 'بدل فاقد';

  @override
  String get fatActionOther => 'طلب';

  @override
  String fatAdminReason(String reason) {
    return 'الأدمن: $reason';
  }

  @override
  String get fatFixAndResend => 'عدّل وابعت تاني';

  @override
  String get fatNoRequests => 'مفيش طلبات عند فتح الله';

  @override
  String get fatNoRequestsHint =>
      'الطلبات اللي تبعتها لأدمن فتح الله هتظهر هنا.';

  @override
  String get fatNoMatches => 'مفيش طلبات بالبحث ده';

  @override
  String get fatLoadFailed =>
      'ماقدرناش نحمّل الطلبات. اتأكد من النت وجرّب تاني.';

  @override
  String get fatCancelRequest => 'إلغاء الطلب';

  @override
  String get fatCancelTitle => 'تلغي الطلب؟';

  @override
  String get fatCancelBody => 'أدمن فتح الله مش هيشوف الطلب ده تاني.';

  @override
  String get fatCancelCreateBody =>
      'المندوب وورقه هيتشالوا من فتح الله، ولازم تقدّمه من الأول لو احتجته.';

  @override
  String get fatKeepRequest => 'سيبه';

  @override
  String get fatCancelled => 'الطلب اتلغى';

  @override
  String get fatEditTitle => 'تعديل الطلب';

  @override
  String get fatUpdateTitle => 'تعديل بيانات أو ورق';

  @override
  String get fatAdminAsked => 'أدمن فتح الله طلب تعديل';

  @override
  String get fatNeedsChange => 'محتاج يتغيّر';

  @override
  String get fatOtherPapers => 'باقي الورق';

  @override
  String get fatAllPapers => 'الورق';

  @override
  String get fatEditInfo => 'تعديل البيانات';

  @override
  String get fatPaperStored => 'موجود عند فتح الله';

  @override
  String fatPaperRefused(String reason) {
    return 'مرفوض: $reason';
  }

  @override
  String get fatPaperRefusedNoReason => 'الأدمن رفض الورقة دي';

  @override
  String get fatPaperNeedsNew => 'ارفع ملف جديد للورقة دي';

  @override
  String fatChangeFor(String paper) {
    return 'تغيير $paper';
  }

  @override
  String get fatResend => 'إعادة الإرسال';

  @override
  String get fatNothingChanged => 'لسه ماغيرتش حاجة';

  @override
  String get fatAlreadyChanged => 'التعديل ده موجود عند فتح الله خلاص.';

  @override
  String get fatResent => 'الطلب رجع لأدمن فتح الله';

  @override
  String get fatLostTitle => 'بدل فاقد';

  @override
  String get fatLostReceipt => 'إيصال بدل الفاقد';

  @override
  String get fatDelegateSection => 'طلبات لأدمن فتح الله';

  @override
  String get fatDelegateSectionHint => 'بتتنفذ بعد موافقة أدمن فتح الله';

  @override
  String get fatDoUpdate => 'تعديل البيانات أو الورق';

  @override
  String get fatDoNewCard => 'كارنيه جديد';

  @override
  String get fatDoLostCard => 'بدل فاقد';

  @override
  String get fatDoSuspend => 'إيقاف المندوب';

  @override
  String get fatDoActivate => 'تفعيل المندوب';

  @override
  String get fatDoDelete => 'حذف المندوب';

  @override
  String get fatAskNewCard => 'تطلب كارنيه جديد؟';

  @override
  String get fatAskSuspend => 'تطلب إيقاف المندوب؟';

  @override
  String get fatAskActivate => 'تطلب تفعيل المندوب؟';

  @override
  String get fatAskDelete => 'تطلب حذف المندوب؟';

  @override
  String get fatAskBody =>
      'الطلب هيروح لأدمن فتح الله، ومش هيتنفذ غير بموافقته.';

  @override
  String get fatAskDeleteBody =>
      'بعد موافقة أدمن فتح الله المندوب بيتحذف من فتح الله بس. لو مسجل في سلاسل تانية بيفضل فيها.';

  @override
  String get fatReasonOptional => 'السبب (اختياري)';

  @override
  String fatOpenRequestNote(String action, String status) {
    return 'فيه طلب مفتوح: $action · $status';
  }

  @override
  String get fatOpenRequest =>
      'فيه طلب مفتوح للمندوب ده. تابعه من «الطلبات»، تاب «فتح الله».';

  @override
  String get fatRequestClosed => 'الطلب ده الأدمن خلّص فيه أو اتلغى.';

  @override
  String get fatNoAccess =>
      'حسابك مالوش صلاحية على طلبات الشركة عند فتح الله. كلّم أدمن فتح الله يراجع حسابك.';

  @override
  String get fatFollowupUnconfirmed =>
      'النت قطع وإحنا بنبعت. بص على الطلب في تاب «فتح الله» قبل ما تبعت تاني.';

  @override
  String get fatFollowupMaintenance =>
      'فتح الله واقفة مؤقتاً للصيانة. جرّب بعدين.';

  @override
  String get fatSendPapers => 'تقديم ورق فتح الله';

  @override
  String get fatSendPapersHint =>
      'المندوب ده مش في فتح الله. ابعت ورقه لأدمن فتح الله، ويفضل شغال في باقي السلاسل.';

  @override
  String get fatAlreadyThere => 'المندوب موجود في فتح الله خلاص.';

  @override
  String get fatNotActive =>
      'المندوب لازم يكون نشط في سلسلة من سلاسل الشركة الأول.';

  @override
  String get fatBadNationalId =>
      'الرقم القومي المسجل للمندوب مش صحيح. كلّم الدعم الفني يصلّحه الأول.';

  @override
  String get fatBadPhone =>
      'رقم الموبايل المسجل للمندوب مش صحيح. عدّله من بيانات المندوب الأول.';

  @override
  String get fatJustRemoved =>
      'المندوب لسه متشال من فتح الله. جرّب بعد 10 دقايق.';

  @override
  String get fatOldAccount =>
      'المندوب متسجل في شركتك بحساب تاني. كلّم الدعم الفني يراجعه الأول.';

  @override
  String get fatSentByOther =>
      'مشرف تاني من شركتك بعت ورق المندوب ده لفتح الله قبلك. مسودتك محفوظة.';

  @override
  String get fatIdentityLocked => 'نفس المسجل للمندوب، ومش بيتغير من هنا';

  @override
  String get fatWhereEdit => 'تعديل إيه؟';

  @override
  String get fatWhereDelete => 'حذف من فين؟';

  @override
  String get fatWhereBase => 'فتح الله بس';

  @override
  String get fatWhereBaseEdit => 'البيانات أو الورق، بموافقة أدمن فتح الله';

  @override
  String get fatWhereBaseDelete => 'ويفضل شغال في باقي السلاسل';

  @override
  String get fatWhereAll => 'كل السلاسل';

  @override
  String get fatWhereAllEdit => 'الاسم والموبايل والصور في كل السلاسل';

  @override
  String get fatWhereAllDelete => 'حذف نهائي من الشركة، ومنها فتح الله';

  @override
  String get inviteSignupTitle => 'حساب مشرف جديد';

  @override
  String inviteSignupIntro(String company) {
    return '$company بتدعوك تبقى مشرف على تسهيل.';
  }

  @override
  String get invitePhone => 'رقم موبايلك';

  @override
  String get inviteSendCode => 'ابعتلي الكود';

  @override
  String get inviteResendCode => 'ابعت كود تاني';

  @override
  String get inviteCodeSentWhatsApp =>
      'بعتنالك كود من 6 أرقام على واتساب، صالح 10 دقايق.';

  @override
  String get inviteCodeSentSms =>
      'بعتنالك كود من 6 أرقام في رسالة SMS، صالح 10 دقايق.';

  @override
  String get inviteCode => 'كود التأكيد';

  @override
  String get inviteCodeRequired => 'اكتب الكود، 6 أرقام.';

  @override
  String get inviteNameRequired => 'اكتب اسمك.';

  @override
  String get invitePasswordMismatch => 'الباسوردين مش زي بعض.';

  @override
  String get inviteSave => 'اعمل الحساب';

  @override
  String get inviteSaving => 'بنعمل الحساب…';

  @override
  String get inviteSignupDoneTitle => 'حسابك جاهز';

  @override
  String inviteSignupDone(String phone) {
    return 'ادخل برقم $phone والباسورد اللي كتبته.';
  }

  @override
  String get inviteSignupWeb => 'بنفتح صفحة التسجيل.';

  @override
  String get inviteSignupOpenWeb => 'افتح صفحة التسجيل';

  @override
  String get inviteErrorUsed => 'الدعوة دي اتستخدمت قبل كده.';

  @override
  String get inviteErrorExpired => 'الدعوة دي مابقتش صالحة. اطلب دعوة جديدة.';

  @override
  String get inviteErrorNotFound => 'الدعوة مش موجودة.';

  @override
  String get inviteErrorCodeWrong => 'الكود غلط.';

  @override
  String get inviteErrorCodeExpired => 'الكود انتهى. اطلب كود جديد.';

  @override
  String get inviteErrorCodeLocked => 'محاولات غلط كتير. اطلب كود جديد.';

  @override
  String get inviteErrorRateLimited => 'محاولات كتير. جرّب تاني بعد ساعة.';

  @override
  String get inviteErrorPhoneTaken => 'الرقم ده عليه حساب قبل كده.';

  @override
  String get inviteErrorWeakPassword => 'استخدم باسورد 8 حروف على الأقل.';

  @override
  String get inviteErrorSendFailed =>
      'ماقدرناش نبعت الكود. جرّب تاني بعد شوية.';

  @override
  String get inviteErrorSignIn =>
      'ماقدرناش نكمّل بالباسورد ده. جرّب تاني أو كلّم الدعم.';

  @override
  String get inviteErrorNetwork => 'الاتصال بالنت ضعيف أو مقطوع. جرّب تاني.';

  @override
  String get inviteErrorGeneric => 'ماقدرناش نكمّل التسجيل. جرّب تاني.';

  @override
  String get resetSentLinkOrCode =>
      'لو الرقم ده مسجّل، هيوصلك لينك على الإيميل، أو كود على الموبايل لو حسابك من غير إيميل.';

  @override
  String get resetHaveCode => 'عندي كود';

  @override
  String get inviteBackToApp => 'افتح التطبيق';
}
