// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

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
  String get loginTemporarilyUnavailable =>
      'تعذر تسجيل الدخول حالياً. يرجى المحاولة مرة أخرى.';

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
  String get inProgress => 'جاري...';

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
      'توضح سياسة الخصوصية هذه كيف نقوم بجمع، استخدام، والإفصاح عن معلوماتك الشخصية عند استخدامك لخدمات المندوب. نحن ملتزمون بحماية خصوصيتك وضمان التعامل مع بياناتك بشكل آمن.';

  @override
  String get locationData => 'بيانات الموقع';

  @override
  String get locationDataDesc =>
      'يجمع تطبيقنا بيانات الموقع لتمكين تتبع الطلبات في الوقت الفعلي ومطابقة المناديب مع الطلبات القريبة حتى عندما يكون التطبيق مغلقاً أو غير مستخدم. هذه البيانات أساسية للوظيفة الأساسية لخدمتنا.';

  @override
  String get cameraAccess => 'الوصول للكاميرا';

  @override
  String get cameraAccessDesc =>
      'نطلب الوصول إلى الكاميرا للسماح لك بالتقاط صور الفواتير، الطرود أو إثباتات التوصيل. يتم التقاط الصور فقط عندما تستخدم ميزة الكاميرا بوضوح داخل التطبيق.';

  @override
  String get dataSecurity => 'أمن البيانات';

  @override
  String get dataSecurityDesc =>
      'نطبّق معايير الأمان المعتمدة في الصناعة لحماية بياناتك. نحن لا نبيع بياناتك الشخصية. تتم مشاركة معلوماتك فقط مع الشركاء المعتمدين لمعالجة الخدمات.';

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
  String get swPointWebsite => 'https://sw-point.com/';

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
  String get taskNotFound => 'المهمة دي مش موجودة أو اتمسحت.';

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
  String get onShift => 'على رأس العمل';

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
  String attInsideBranchWithDistance(Object branch, Object meters) {
    return 'أنت داخل نطاق فرع $branch ($meters متر)';
  }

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
  String get finesDataRefreshed => 'تم تحديث بيانات الغرامات';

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
  String companiesN(Object count) {
    return '$count شركة';
  }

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
  String get delegateMsgSignInAgainTitle => 'محتاج تدخل تاني';

  @override
  String get delegateMsgSignInAgainBody =>
      'فيه تحديث في النظام. ادخل بنفس رقم الموبايل والرقم القومي';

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
}
