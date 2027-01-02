// ignore_for_file: text_direction_code_point_in_literal

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get adminMenuHrSystem => 'HR System';

  @override
  String get adminMenuPhotosAndPermissions => 'Photos and photo permissions';

  @override
  String get adminMenuSessionControl => 'Delegate sessions and forced logout';

  @override
  String get adminSessionControlTitle => 'Sessions and forced logout';

  @override
  String get adminSessionControlSubtitle =>
      'Direct admin control to make delegates verify again';

  @override
  String get adminMenuManageDelegates => 'Delegates — edit and suspend';

  @override
  String get adminMenuFeedbacks => 'Manage suggestions';

  @override
  String get adminMenuSendNotification => 'Send a new notification';

  @override
  String get adminMenuPermissionsReport => 'Photo permissions report';

  @override
  String get adminMenuCollections => 'Collections and invoices';

  @override
  String get adminMenuWallets => 'Wallets and dues';

  @override
  String get adminMenuTasksManagement => 'Tasks management';

  @override
  String get adminMenuSearch => 'Search';

  @override
  String get appTitle => 'Tashil';

  @override
  String get delegateApp => 'Employees App';

  @override
  String get login => 'Login';

  @override
  String get logout => 'Log out';

  @override
  String get loginToContinue => 'Welcome back, please enter your details';

  @override
  String get loginSuccessful => 'Login Successful!';

  @override
  String get loginButton => 'Login';

  @override
  String get mobileNumber => 'Phone Number';

  @override
  String get password => 'Password';

  @override
  String get motherName => 'Mother\'s Name';

  @override
  String get enterMobileNumber => 'Please enter mobile number';

  @override
  String get enterPassword => 'Please enter password';

  @override
  String get nationalIdNumber => 'National ID / Emirates ID';

  @override
  String get enterNationalId => 'Please enter the national ID number';

  @override
  String get invalidNationalId =>
      'Enter a 14-digit national ID or a 15-digit Emirates ID starting with 784';

  @override
  String get invalidMobileNumber => 'Enter a valid mobile number';

  @override
  String get loginNationalIdHelp =>
      'Delegates sign in with their national ID. Other roles use their password.';

  @override
  String get invalidLoginCredentials =>
      'The phone number, national ID, or password is incorrect.';

  @override
  String get delegateAccountInactive =>
      'This account is pending or suspended. Please contact Tashil management.';

  @override
  String get tooManyLoginAttempts =>
      'Too many attempts. Please try again later.';

  @override
  String get loginOtpPhoneLinkedElsewhere =>
      'This mobile number belongs to another account, so we can\'t send the verification code. Contact support.';

  @override
  String get loginOtpPhoneUnavailable =>
      'Mobile verification is temporarily unavailable. Please try again.';

  @override
  String get loginTemporarilyUnavailable =>
      'Sign-in is temporarily unavailable. Please try again.';

  @override
  String get appCheckRejected =>
      'This app version or device could not be verified. Update the app from the store, and contact support if the problem continues.';

  @override
  String get rememberMe => 'Remember Me';

  @override
  String get home => 'Home';

  @override
  String get profile => 'Profile';

  @override
  String get attendance => 'Attendance';

  @override
  String get myProfile => 'My Profile';

  @override
  String get personalInformation => 'Personal Information';

  @override
  String get delegateId => 'Delegate ID';

  @override
  String get delegateRole => 'Delegate';

  @override
  String get checkIn => 'Check In';

  @override
  String get checkOut => 'Check Out';

  @override
  String get checkedInSuccessfully => 'Checked In Successfully';

  @override
  String get checkedOutSuccessfully => 'Checked Out Successfully';

  @override
  String get scanToCheckIn => 'Scan to Check In';

  @override
  String get scanToCheckOut => 'Scan to Check Out';

  @override
  String get scanQrInstruction => 'Scan the QR code in the marketing office.';

  @override
  String scanForAction(String action) {
    return 'Scan to $action';
  }

  @override
  String pointCameraToQR(String action) {
    return 'Point camera at QR Code for $action';
  }

  @override
  String checkingInAt(String branch) {
    return 'Checking in at $branch...';
  }

  @override
  String get invalidQRCode =>
      'Invalid QR Code. Please scan a valid branch code.';

  @override
  String get currentStatus => 'Current Status';

  @override
  String get online => 'ONLINE';

  @override
  String get offline => 'OFFLINE';

  @override
  String get active => 'Active';

  @override
  String inLabel(String time) {
    return 'In: $time';
  }

  @override
  String outLabel(String time) {
    return 'Out: $time';
  }

  @override
  String noRecordsForMonth(String month) {
    return 'No attendance records for $month';
  }

  @override
  String get recentHistory => 'Recent History';

  @override
  String get noHistoryAvailable => 'No attendance records';

  @override
  String get somethingWentWrong => 'Something went wrong';

  @override
  String get unspecifiedBranch => 'Unspecified';

  @override
  String helloUser(String name) {
    return 'Hello, $name';
  }

  @override
  String historyInOut(String inTime, String outTime) {
    return 'In: $inTime - Out: $outTime';
  }

  @override
  String get errorGeneral => 'An error occurred. Please try again.';

  @override
  String get errorNetwork => 'No internet connection.';

  @override
  String get serverUnreachableNetwork =>
      'No internet connection, or the server is temporarily unavailable. Check your network.';

  @override
  String get serverUnreachableDeadline =>
      'The server took longer than usual to respond. Check your network and try again.';

  @override
  String get serverUnreachableTimeout =>
      'The connection to the server timed out. Check your internet.';

  @override
  String get errorLocation => 'Could not determine your location.';

  @override
  String get errorOutOfRange => 'You are outside the worksite range.';

  @override
  String get errorMockLocation => 'Mock location detected. Cannot check in.';

  @override
  String get errorAuth => 'Invalid credentials.';

  @override
  String get success => 'Operation completed successfully';

  @override
  String get loading => 'Loading...';

  @override
  String get pendingSync => 'Pending sync';

  @override
  String get settings => 'Settings';

  @override
  String get companies => 'Companies';

  @override
  String get search => 'Search';

  @override
  String get language => 'Language';

  @override
  String get changeLanguage => 'Change Language';

  @override
  String get arabic => 'العربية';

  @override
  String get english => 'English';

  @override
  String languageChangedTo(String language) {
    return 'Language changed to $language';
  }

  @override
  String duration(String hours, String minutes) {
    return 'Duration: ${hours}h ${minutes}m';
  }

  @override
  String get missingCheckOut => 'Check-out not recorded';

  @override
  String get fullName => 'Full Name';

  @override
  String get phoneNumber => 'Phone Number';

  @override
  String get birthDate => 'Date of Birth';

  @override
  String get cityLabel => 'City';

  @override
  String get organizationAndCompany => 'Organization & Company';

  @override
  String get organizationLabel => 'Organization';

  @override
  String get companyLabel => 'Company';

  @override
  String get positionLabel => 'Position';

  @override
  String get documents => 'Documents';

  @override
  String get requestHistory => 'Request History';

  @override
  String get personalPhoto => 'Personal Photo';

  @override
  String get profileDocReplaceBlockedDuringIdReview =>
      'The delegate is waiting for the new ID card to be reviewed. You can change the photo or receipt after it is approved.';

  @override
  String profileDocEditSheetTitle(String title) {
    return 'Update $title';
  }

  @override
  String get profileDocEditTakePhoto => 'Take a photo with the camera';

  @override
  String get profileDocEditPickFromGallery => 'Choose a photo from the gallery';

  @override
  String get profileDocEditUploading =>
      'Uploading and updating the document...';

  @override
  String profileDocEditSupervisorIdSent(String title) {
    return '$title updated. The delegate is on hold until the admin reviews the ID card.';
  }

  @override
  String profileDocEditSupervisorDocSent(String title) {
    return '$title updated and will be reviewed by the admin. The delegate keeps working.';
  }

  @override
  String profileDocEditUpdated(String title) {
    return '$title updated successfully!';
  }

  @override
  String profileDocEditSentForReview(String title) {
    return '$title uploaded and waiting for review. You can keep working until it is reviewed.';
  }

  @override
  String get profileDocNationalIdFront => 'National ID card (front)';

  @override
  String get profileDocNationalIdBack => 'National ID card (back)';

  @override
  String get profileDocEditReplace => 'Edit / Replace';

  @override
  String get profileDocApprove => 'Approve';

  @override
  String get profileDocReject => 'Reject';

  @override
  String profileDocApproved(String title) {
    return '$title approved';
  }

  @override
  String profileDocRejected(String title) {
    return '$title rejected';
  }

  @override
  String get nationalId => 'National ID';

  @override
  String get authorizationLetter => 'Authorization Letter';

  @override
  String get insuranceLetter => 'Insurance Letter';

  @override
  String get healthCertificate => 'Health Certificate';

  @override
  String get paymentReceipt => 'Payment Receipt';

  @override
  String get electronicPaymentReceipt => 'Electronic Payment Receipt';

  @override
  String get pendingStatus => 'Pending';

  @override
  String uploadedOn(String date) {
    return 'Uploaded: $date';
  }

  @override
  String get clickToView => 'Click to View';

  @override
  String receiptCode(String code) {
    return 'Receipt Code: $code';
  }

  @override
  String get noRequestsYet => 'No requests yet';

  @override
  String get approvedStatus => 'Approved';

  @override
  String get rejectedStatus => 'Rejected';

  @override
  String get noDocumentsUploaded => 'No documents uploaded';

  @override
  String get retry => 'Retry';

  @override
  String get gender => 'Gender';

  @override
  String get male => 'Male';

  @override
  String get female => 'Female';

  @override
  String get joinDate => 'Join Date';

  @override
  String get employmentDetails => 'Employment Details';

  @override
  String get statusReason => 'Status Reason';

  @override
  String get profileComplete => 'Profile Complete';

  @override
  String get profileIncomplete => 'Profile Incomplete';

  @override
  String reviewedBy(String name) {
    return 'Reviewed By: $name';
  }

  @override
  String get notProvidedStatus => 'Not Provided';

  @override
  String get adminDashboard => 'Admin Dashboard';

  @override
  String get addBranch => 'Add New Branch';

  @override
  String get branchName => 'Branch Name';

  @override
  String get branchLocation => 'Branch Location';

  @override
  String get geofenceRadius => 'Attendance Radius (Meters)';

  @override
  String get saveBranch => 'Save Branch';

  @override
  String get branchAddedSuccessfully => 'Branch Added Successfully';

  @override
  String get pleaseEnterBranchName => 'Please enter branch name';

  @override
  String get pleaseSelectLocation => 'Please select a location on the map';

  @override
  String get searchCityOrRegion => 'Search city or region...';

  @override
  String get addBranchOrgsLoadFailed =>
      'Failed to load organizations. Please try again.';

  @override
  String get addBranchSelectOrgTitle => 'Choose the branch\'s organization';

  @override
  String get addBranchSearchOrgHint => 'Search organizations...';

  @override
  String get addBranchLoadingOrgs => 'Loading organizations...';

  @override
  String get addBranchNoMatchingOrgs => 'No organizations match your search';

  @override
  String get addBranchSelectOrgFirst => 'Please select an organization first';

  @override
  String get addBranchSelectOrgRequired => 'Please select an organization';

  @override
  String addBranchLocationNotFound(String query) {
    return 'Couldn\'t find location: $query';
  }

  @override
  String addBranchGeofenceRadius(int radius) {
    return 'Geofence Radius: ${radius}m';
  }

  @override
  String get addBranchSelectLocationOnMap => 'Select Location on Map';

  @override
  String get addBranchFullscreen => 'Fullscreen';

  @override
  String get addBranchZoomIn => 'Zoom in';

  @override
  String get addBranchZoomOut => 'Zoom out';

  @override
  String get addBranchCenterPin => 'Center on pin';

  @override
  String get branches => 'Branches';

  @override
  String get roleBranchMarketing => 'Branch Marketing';

  @override
  String get roleBranchesMarketingManager => 'Branches Marketing Manager';

  @override
  String get roleBranchesMarketingMgrShort => 'Branches Marketing Mgr';

  @override
  String get roleMarketingPromotion => 'Marketing Promotion';

  @override
  String get branchMarketingFollowUp => 'Branch Marketing Follow-up';

  @override
  String get branchMarketingCoordination => 'Branch Marketing Coordination';

  @override
  String get admin => 'Admin';

  @override
  String get myLocation => 'My Location';

  @override
  String get locationServicesDisabled => 'Location services are disabled.';

  @override
  String get locationPermissionDenied => 'Location access denied';

  @override
  String get errorFetchingLocation => 'Error fetching location.';

  @override
  String get branchDetails => 'Branch Details';

  @override
  String get downloadQR => 'Download QR';

  @override
  String branchQrSigned(int version) {
    return 'Signed code, version $version';
  }

  @override
  String get branchQrLegacy =>
      'Old unsigned code. Create a new one and print it.';

  @override
  String get branchQrRegenerate => 'Create new code';

  @override
  String get branchQrRegenerateTitle => 'Create a new attendance code?';

  @override
  String get branchQrRegenerateBody =>
      'The code printed at the branch now will stop working. Print the new code and put it up at the branch.';

  @override
  String get branchQrRegenerateConfirm => 'Create new code';

  @override
  String get branchQrRegenerated =>
      'New code created. Print it and put it up at the branch.';

  @override
  String get branchQrLoadFailed =>
      'We couldn\'t load the signed code. Try again.';

  @override
  String get qrSavedToGallery => 'QR Code saved to gallery successfully!';

  @override
  String get editName => 'Edit Name';

  @override
  String get editBranch => 'Edit Branch';

  @override
  String get branchUpdatedSuccessfully => 'Branch updated successfully.';

  @override
  String get deleteBranch => 'Delete Branch';

  @override
  String get deleteBranchConfirmation =>
      'Are you sure you want to delete this branch?';

  @override
  String get branchDeletedSuccessfully => 'Branch deleted successfully.';

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get networkStatusOffline => 'Offline';

  @override
  String get networkStatusOnline => 'Online';

  @override
  String get noAccountContact =>
      'Don\'t have an account? Contact the following number';

  @override
  String get noAccountTitle => 'Don\'t have an account?';

  @override
  String get noAccountSubtitle => 'Contact the following number';

  @override
  String get contactNumber => '01211857725';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get employeeConsentTitle => 'Your privacy at work';

  @override
  String get employeeConsentBody =>
      'Tashil Employee records your GPS position when you check in or out. If your company turns it on, it also shows your location to your supervisor only while you are on shift, and a notice appears while it runs. We also check for fake GPS and bind your account to your phone. Field photos you take are saved with the branch, your GPS location, date and time. Your data is stored on Google Cloud servers, possibly outside your country. You can read the full Privacy Policy, ask to see or delete your data, or withdraw consent in Settings.';

  @override
  String get employeeConsentBox1 =>
      'I have read the Privacy Policy and understand how my location and photos are used.';

  @override
  String get employeeConsentBox2 =>
      'I consent to location use during my work sessions only.';

  @override
  String get employeeConsentBox3 =>
      'I explicitly consent to my data being stored and processed outside my country of work.';

  @override
  String get employeeConsentRequired => 'Required';

  @override
  String get employeeConsentRequiredGps => 'Required to use GPS attendance';

  @override
  String get employeeConsentRequiredApp => 'Required to use the app';

  @override
  String get employeeConsentAccept => 'Accept and continue';

  @override
  String get employeeConsentNotNow => 'Not now';

  @override
  String get employeeConsentReadPolicy => 'Read the Privacy Policy';

  @override
  String get employeeConsentLimitedTitle => 'Consent not given yet';

  @override
  String get employeeConsentLimitedBody =>
      'You can\'t use the app before you consent to how your data is stored and processed. You can review the consent at any time, read the Privacy Policy, or log out.';

  @override
  String get employeeConsentReview => 'Review consent';

  @override
  String get employeeConsentGpsPaused =>
      'GPS attendance is paused until you consent to location use. You can consent in Settings, or ask HR to record your attendance manually.';

  @override
  String get employeeConsentSettingsTitle => 'Privacy and consent';

  @override
  String employeeConsentStatusGiven(String version) {
    return 'You consented to location use during work (version $version).';
  }

  @override
  String get employeeConsentStatusNoGps =>
      'You consented to use the app without location use.';

  @override
  String get employeeConsentStatusNone => 'You have not consented yet.';

  @override
  String get employeeConsentWithdraw => 'Withdraw consent';

  @override
  String get employeeConsentWithdrawConfirm =>
      'Tracking stops at once, and you can\'t use the app until you consent again.';

  @override
  String get employeeConsentRequestData => 'Request my data';

  @override
  String get employeeConsentRequestDataMessage =>
      'I request to see my personal data stored in Tashil Employee (or to delete it).';

  @override
  String get liveTrackingOnBanner =>
      'Live tracking is ON. Your location is shared with your supervisor during this work session.';

  @override
  String get liveTrackingOffBanner => 'Live tracking is OFF.';

  @override
  String get liveTrackingSupervisorOn =>
      'Your supervisor turned live tracking on. It stops when you check out.';

  @override
  String get helpCenter => 'Help center';

  @override
  String version(String version) {
    return 'Tashil Representative - Version $version';
  }

  @override
  String webVersion(String version) {
    return 'Version $version';
  }

  @override
  String get account => 'Account';

  @override
  String get privacyPolicyDesc =>
      'Tashil Employee is a workforce and field-team management app operated by Switch Point (https://www.sw-point.com). Your employer is the controller of your work data, while Switch Point operates the app and hosts data securely. For privacy or data requests, contact support@sw-point.com.';

  @override
  String get locationData => 'LOCATION DATA';

  @override
  String get locationDataDesc =>
      'The app reads your GPS location at check-in and check-out to verify branch attendance. If enabled by your company, live location tracking runs only during an active shift until check-out, logout, or supervisor disable. Location is never collected when you are checked out or logged out.';

  @override
  String get cameraAccess => 'CAMERA ACCESS';

  @override
  String get cameraAccessDesc =>
      'Camera and photo access are used only when you take or upload field work photos (such as shelf, offer, and merchandising photos) or your profile picture.';

  @override
  String get dataSecurity => 'DATA SECURITY';

  @override
  String get dataSecurityDesc =>
      'Data is encrypted in transit and at rest and hosted on Firebase / Google Cloud (Cloud Firestore US multi-region nam5). When mock or fake GPS is detected, the app checks your device\'s public IP via ipapi.co (with ipify.org as backup) for anti-fraud verification. We do not sell your personal data. Send access, correction, or deletion requests to support@sw-point.com.';

  @override
  String get fullPrivacyPolicy => 'Full Privacy Policy';

  @override
  String get swPointPrivacyUrl => 'https://www.sw-point.com/privacy';

  @override
  String get contactUs => 'Contact Us';

  @override
  String get website => 'Website';

  @override
  String get emailAddress => 'Email Address';

  @override
  String get egyptOffice => 'Egypt Office';

  @override
  String get uaeOffice => 'UAE Office';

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
  String get createAdmin => 'Create Admin';

  @override
  String get adminName => 'Admin Name';

  @override
  String get adminPhone => 'Phone Number';

  @override
  String get adminEmail => 'Email Address';

  @override
  String get pleaseEnterAdminName => 'Please enter admin name';

  @override
  String get pleaseEnterAdminPhone => 'Please enter phone number';

  @override
  String get pleaseEnterAdminEmail => 'Please enter email address';

  @override
  String get invalidPhoneNumber => 'Invalid phone number';

  @override
  String get invalidEmail => 'Invalid email address';

  @override
  String get adminCreatedSuccessfully =>
      'Admin account created successfully! Activation email sent.';

  @override
  String get manageAdmins => 'Manage Admins';

  @override
  String get noAdminsFound => 'No admins found';

  @override
  String get suspended => 'Suspended';

  @override
  String get editAdmin => 'Edit';

  @override
  String get deleteAdmin => 'Delete';

  @override
  String get suspendAdmin => 'Suspend';

  @override
  String get activateAdmin => 'Activate';

  @override
  String get deleteAdminConfirmation =>
      'Are you sure you want to delete this admin? This action cannot be undone.';

  @override
  String get cancel => 'Cancel';

  @override
  String get companyDelegates => 'Delegates';

  @override
  String get viewAttendance => 'View Attendance';

  @override
  String get noDelegatesFound => 'No delegates found';

  @override
  String get viewProfileData => 'View Profile';

  @override
  String get addDelegate => 'Add Delegate';

  @override
  String get addDelegateViaWeb => 'Add via Web';

  @override
  String get tasks => 'Tasks';

  @override
  String get todayOverview => 'Today\'s Overview';

  @override
  String get totalDelegates => 'Total Delegates';

  @override
  String get checkedInToday => 'Checked In Today';

  @override
  String get absentToday => 'Absent Today';

  @override
  String get onLeaveToday => 'On Leave';

  @override
  String get addTask => 'Add Task';

  @override
  String get taskTitle => 'Task Title';

  @override
  String get taskDescription => 'Task Description';

  @override
  String get taskPriority => 'Priority';

  @override
  String get high => 'High';

  @override
  String get medium => 'Medium';

  @override
  String get low => 'Low';

  @override
  String get taskDueDate => 'Due Date';

  @override
  String get assignTo => 'Assign To';

  @override
  String get allDelegates => 'All Delegates';

  @override
  String get createTask => 'Create Task';

  @override
  String get taskCreatedSuccessfully => 'Task created successfully';

  @override
  String get taskUpdatedSuccessfully => 'Task updated successfully';

  @override
  String get noTasksFound => 'No tasks found';

  @override
  String get taskStatus => 'Task Status';

  @override
  String get taskPending => 'Pending';

  @override
  String get taskInProgress => 'In progress';

  @override
  String get taskCompleted => 'Completed';

  @override
  String get all => 'All';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get taskCancelled => 'Cancelled';

  @override
  String get taskDetails => 'Task Details';

  @override
  String get taskSchedule => 'Schedule';

  @override
  String get selectDelegate => 'Select Delegate';

  @override
  String get errorFieldRequired => 'This field is required';

  @override
  String get addTaskToGetStarted => 'Add a task to get started';

  @override
  String get myTasks => 'My Tasks';

  @override
  String get noTasksYet => 'No tasks yet';

  @override
  String get complete => 'Complete';

  @override
  String get delete => 'Delete';

  @override
  String get deleteTask => 'Delete Task';

  @override
  String get deleteTaskConfirmation =>
      'Are you sure you want to delete this task? This action cannot be undone.';

  @override
  String get notesHint => 'Add notes here...';

  @override
  String get notes => 'Notes';

  @override
  String get tasksSummary => 'Tasks Summary';

  @override
  String get total => 'Total';

  @override
  String get searchDelegates => 'Search delegates...';

  @override
  String get filterByStatus => 'Filter by status';

  @override
  String get noDelegateSearchResults => 'No delegates match your search';

  @override
  String get notifications => 'Notifications';

  @override
  String get noNotifications => 'No notifications';

  @override
  String get markAllRead => 'Mark all as read';

  @override
  String get newNotification => 'New notification';

  @override
  String get searchCompanies => 'Search Companies';

  @override
  String get searchCompaniesHint => 'Search for companies using company code';

  @override
  String get enterCompanyCode => 'Enter company code';

  @override
  String get clear => 'Clear';

  @override
  String get noCompaniesFound => 'No companies found';

  @override
  String get searchQuery => 'Search Query';

  @override
  String get errorOccurred => 'Error Occurred';

  @override
  String get tryAgain => 'Try Again';

  @override
  String get manageMarketing => 'Manage Marketing Employees';

  @override
  String get noMarketingEmployeesFound => 'No marketing employees found';

  @override
  String get searchByPhone => 'Search by phone number...';

  @override
  String get filterByOrganization => 'Filter by organization';

  @override
  String get allOrganizations => 'All Organizations';

  @override
  String get marketingEmployee => 'Marketing Employee';

  @override
  String get editMarketingEmployee => 'Edit Employee';

  @override
  String get deleteMarketingEmployee => 'Delete Employee';

  @override
  String get deleteMarketingEmployeeConfirmation =>
      'Are you sure you want to delete this employee? This action cannot be undone.';

  @override
  String get suspendMarketingEmployee => 'Suspend Employee';

  @override
  String get activateMarketingEmployee => 'Activate Employee';

  @override
  String get employeeSuspended => 'Employee suspended';

  @override
  String get employeeActivated => 'Employee activated';

  @override
  String get employeeDeleted => 'Employee deleted successfully';

  @override
  String get employeeUpdated => 'Employee updated successfully';

  @override
  String get employeeName => 'Employee Name';

  @override
  String get employeePhone => 'Phone Number';

  @override
  String get employeeEmail => 'Email Address';

  @override
  String get organization => 'Organization';

  @override
  String get forgotCheckoutTitle => 'Pending Check-in Alert';

  @override
  String forgotCheckoutMessage(String oldBranch, String newBranch) {
    return 'You have a pending check-in at $oldBranch. Do you want to check out from it and check in to $newBranch?';
  }

  @override
  String previousDayCheckoutMessage(String oldBranch, String newBranch) {
    return 'You have a pending check-in from a previous day at $oldBranch. The system will check you out from it and check you in today at $newBranch.';
  }

  @override
  String get confirmAction => 'Confirm';

  @override
  String get photoPermissions => 'Photo';

  @override
  String get photoPermissionsDesc =>
      'Manage photo permissions and view photo reports';

  @override
  String get supervisor => 'Supervisor';

  @override
  String supervisorUser(String name) {
    return 'Supervisor: $name';
  }

  @override
  String adminUser(String name) {
    return 'Admin: $name';
  }

  @override
  String get paymentReceiptsReport => 'Payment Receipts Billing Report';

  @override
  String get uploadsCount => 'Uploads Count';

  @override
  String get totalUploadedReceipts => 'Total Uploaded Receipts';

  @override
  String get companiesWithUploads => 'Billed Companies';

  @override
  String get receiptsReport => 'Receipts Report';

  @override
  String get accountant => 'Financial Accountant';

  @override
  String get accountantDashboard => 'Financial Management Dashboard';

  @override
  String get financialReports => 'Financial Reports';

  @override
  String get paymentReceipts => 'Payment Receipts';

  @override
  String get subscriptionRequests => 'Subscription Requests';

  @override
  String get walletsManagement => 'Wallets Management';

  @override
  String get violationsPolicy => 'Violations policy';

  @override
  String get mySalary => 'My salary';

  @override
  String get myViolations => 'My violations';

  @override
  String get switchOrganization => 'Switch organization';

  @override
  String get manageOrganizationsChains => 'Manage organizations and chains';

  @override
  String get delegateSubscriptionsMenu => 'Delegate subscriptions';

  @override
  String get mainMenu => 'Main menu';

  @override
  String get navRequests => 'Requests';

  @override
  String get navPhotoReports => 'Photos';

  @override
  String get roleDelegate => 'Delegate';

  @override
  String get roleSupervisor => 'Supervisor';

  @override
  String get liveTrackingTitle => 'Live Tracking';

  @override
  String departmentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count departments',
      one: '1 department',
      zero: 'No departments',
    );
    return '$_temp0';
  }

  @override
  String get dutiesGuideOrgAdmin => 'Your core responsibilities:';

  @override
  String get dutiesGuideCompanySupervisor => 'Your core responsibilities:';

  @override
  String get routeNotFoundTitle => 'Page not found';

  @override
  String get routeNotFoundBody =>
      'This link is old or wrong. Go back to the home page and continue from there.';

  @override
  String get backToHome => 'Back to home';

  @override
  String get taskNotFound =>
      'This task does not exist or is no longer available to you.';

  @override
  String taskInOtherChain(String chain) {
    return 'This task is in the $chain chain.';
  }

  @override
  String get taskSwitchChainAndOpen => 'Switch to this chain and open the task';

  @override
  String get taskChainUnavailable =>
      'This task is in a chain that is not available on your account.';

  @override
  String get prescribedActionLabel => 'Action in the schedule';

  @override
  String get incidentDetailsHint =>
      'Describe what happened. The delegate receives this text as the reason for the penalty.';

  @override
  String get roleCompanyAdmin => 'Company admin';

  @override
  String get roleSuperAdmin => 'Super admin';

  @override
  String get roleOrgAdmin => 'Organization admin';

  @override
  String get roleTechSupport => 'Technical support';

  @override
  String get roleMarketing => 'Marketing';

  @override
  String get roleHr => 'HR';

  @override
  String get defaultUserName => 'User';

  @override
  String get offlineBannerTitle => 'You\'re offline';

  @override
  String offlineLastSync(Object time) {
    return 'Last updated $time';
  }

  @override
  String get offlineNoSyncYet => 'We\'ll update when you\'re back online';

  @override
  String get offlineNotifications =>
      'Notifications can\'t load while you\'re offline. Connect and try again.';

  @override
  String get refreshFailed =>
      'Couldn\'t refresh. Check your connection and try again.';

  @override
  String get startPhotosCta => 'Start photos';

  @override
  String get switchOn => 'On';

  @override
  String get switchOff => 'Off';

  @override
  String releaseVersionDate(Object version, Object date) {
    return 'Version $version – $date';
  }

  @override
  String get feedbackTypeFeature => 'Feature request';

  @override
  String get feedbackTypeBug => 'Report a problem';

  @override
  String get feedbackTypeQuestion => 'General question';

  @override
  String get feedbackTypeImprovement => 'Improvement';

  @override
  String get feedbackTypeOther => 'Other';

  @override
  String get reqTitle => 'My requests';

  @override
  String get refreshAction => 'Refresh';

  @override
  String get newRequest => 'New request';

  @override
  String get reqEmptyAll => 'No requests yet';

  @override
  String get reqEmptyFilter => 'No requests with this status';

  @override
  String get reqEmptyHint => 'Tap “New request” to send one to your supervisor';

  @override
  String get annualLeaveBalance => 'Annual leave balance';

  @override
  String get weeklyOffPlan => 'Weekly day-off plan';

  @override
  String get daysOffPerMonth => '4 days off/month';

  @override
  String get weeklyDayOff => 'Weekly day off';

  @override
  String get oneDayEvery7 => '1 day every 7 days';

  @override
  String get hourlyPermission => 'Hourly permission';

  @override
  String get availableLabel => 'Available';

  @override
  String get annualBalance21 => 'Annual: 21 days';

  @override
  String get onceActivated => 'Once activated';

  @override
  String get filterAll => 'All';

  @override
  String get statusPendingReview => 'Pending';

  @override
  String get statusApprovedPl => 'Approved';

  @override
  String get statusRejectedPl => 'Rejected';

  @override
  String get leaveSick => 'Sick leave';

  @override
  String get leaveEmergency => 'Emergency leave';

  @override
  String get excuseLate => 'Late arrival';

  @override
  String get excuseEarlyLeave => 'Early leave';

  @override
  String get excuseAbsence => 'Excused absence';

  @override
  String get leaveUnpaid => 'Unpaid leave';

  @override
  String get leaveAnnual => 'Annual leave';

  @override
  String get statusApproved => 'Approved';

  @override
  String get statusRejected => 'Rejected';

  @override
  String get statusPending => 'Pending';

  @override
  String get previewAttachment => 'Preview attachment';

  @override
  String get cancelRequest => 'Cancel request';

  @override
  String get cancelRequestConfirm => 'Cancel this request?';

  @override
  String get keepRequest => 'Keep';

  @override
  String get yesCancel => 'Yes, cancel';

  @override
  String get requestCancelled => 'Request cancelled';

  @override
  String get requestType => 'Request type';

  @override
  String get weeklyPlanAvailableInfo =>
      'You can request: hourly permission, an excused absence, or unpaid leave.';

  @override
  String remainingDays(int count) {
    return 'Remaining: $count days';
  }

  @override
  String usedDays(int count) {
    return 'Used: $count days';
  }

  @override
  String totalQuotaDays(int count) {
    return 'Total: $count days';
  }

  @override
  String forYear(int year) {
    return 'For $year';
  }

  @override
  String reasonLabel(Object reason) {
    return 'Reason: $reason';
  }

  @override
  String rejectReasonLabel(Object reason) {
    return 'Rejection reason: $reason';
  }

  @override
  String approvedBy(Object name) {
    return 'Approved by $name';
  }

  @override
  String get homeSupervisorsTitle => 'Your supervisors';

  @override
  String homeGreeting(Object firstName) {
    return 'Hi, $firstName';
  }

  @override
  String get roleFieldSupervisor => 'Field supervisor';

  @override
  String get homeCoreDuties => 'Your core duties';

  @override
  String get homeDutyAttendance => 'Check in and out from the branch location';

  @override
  String get homeDutyTasks => 'Complete and track your daily tasks';

  @override
  String get homeDutyPhotos => 'Take proof-of-work photos at your zone';

  @override
  String get whatsapp => 'WhatsApp';

  @override
  String get companySupervisor => 'Company supervisor';

  @override
  String supervisorOfCompany(Object companyName) {
    return 'Supervisor · $companyName';
  }

  @override
  String get assignedCompanySupervisor => 'Assigned company supervisor';

  @override
  String get callAction => 'Call';

  @override
  String get supervisorNoPhone => 'No phone number';

  @override
  String get offerPhotosTitle => 'Offer photos';

  @override
  String get offerPhotosSubtitle => 'Take and send photos from your zone';

  @override
  String homeAttendanceSummary(Object monthName) {
    return 'Attendance – $monthName';
  }

  @override
  String get detailsAction => 'Details';

  @override
  String get statAttended => 'Attended';

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get statAbsent => 'Absent';

  @override
  String get statDaysOff => 'Days off';

  @override
  String leavesOfFour(int count) {
    return '$count of 4 days';
  }

  @override
  String get workPolicyNote =>
      '26 workdays/month • 4 days off not counted as absence';

  @override
  String get chainGomlaMarket => 'Gomla Market';

  @override
  String get chainFathallaMarket => 'Fathalla Market';

  @override
  String get chainZahranMarket => 'Zahran Market';

  @override
  String get recentBranchActivity => 'Recent activity';

  @override
  String get viewLog => 'View history';

  @override
  String get unknownBranch => 'Unknown branch';

  @override
  String durationHm(Object hours, Object minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String branchLabel(Object cleanBranchName) {
    return 'Branch: $cleanBranchName';
  }

  @override
  String get homeRequestsSubtitle =>
      'Submit and track leave and excuse requests';

  @override
  String companySupervisorWithName(Object companyName) {
    return 'Company supervisor ($companyName)';
  }

  @override
  String errorWithMessage(Object error) {
    return 'Error: $error';
  }

  @override
  String get noSupervisorForCompany =>
      'No supervisor registered for this company yet';

  @override
  String pendingCountBadge(Object count) {
    return '$count pending';
  }

  @override
  String get orgMarketing => 'Marketing';

  @override
  String get orgAdminPanel => 'Administration';

  @override
  String get orgAccounting => 'Finance & accounting';

  @override
  String switchedToOrg(Object orgLabel) {
    return 'Switched to $orgLabel';
  }

  @override
  String get unknownOrganization => 'Unknown organization';

  @override
  String get alreadyInOrg => 'You\'re already in this organization.';

  @override
  String get logoutConfirm => 'Log out?\nYour local data will be saved first.';

  @override
  String get logoutDialogTitle => 'Log out?';

  @override
  String get logoutDialogBody => 'Your local data is saved first';

  @override
  String logoutPendingPhotosWarning(int count) {
    return 'Wait! $count photos are still on this phone. If you sign out now they will not upload until you sign in again with this account.';
  }

  @override
  String get logoutWaitForPhotos => 'Wait';

  @override
  String get logoutAnyway => 'Sign out anyway';

  @override
  String photoSyncFailedRetry(int count) {
    return '$count photos failed to upload, tap to retry';
  }

  @override
  String logoutFailed(String code) {
    return 'Couldn\'t log out. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get backAction => 'Back';

  @override
  String get sendFeedback => 'Send feedback';

  @override
  String get rateTheApp => 'Rate the app';

  @override
  String get manageFeedback => 'Manage feedback';

  @override
  String get myFeedback => 'My feedback';

  @override
  String get photoPermissions2 => 'Photo permissions';

  @override
  String get appColor => 'App color';

  @override
  String get attCheckingZone => 'Checking location…';

  @override
  String get attVerifyingCoords => 'Checking your location…';

  @override
  String get attInsideZone => 'You\'re in the work zone';

  @override
  String attWithinBranchRange(Object branch) {
    return 'Within range of $branch';
  }

  @override
  String get attOutsideZone => 'You\'re outside the work zone';

  @override
  String attMoveCloserTo(Object branch) {
    return 'Move closer to $branch to check in';
  }

  @override
  String get attOutsideApprovedBranches => 'You\'re not at an approved branch';

  @override
  String distanceKmM(Object km, Object meters) {
    return '$km km ($meters m)';
  }

  @override
  String get previousMonth => 'Previous month';

  @override
  String get currentMonth => 'Current month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get attWorkPolicyNote =>
      '26 workdays • 4 days off not counted as absence';

  @override
  String distanceLabel(Object formattedDistance) {
    return 'Distance: $formattedDistance';
  }

  @override
  String radiusLabel(Object allowedRadius) {
    return 'Allowed radius: $allowedRadius m';
  }

  @override
  String get recheckLocation => 'Check again';

  @override
  String get activeChain => 'Current chain';

  @override
  String get attChainLabel => 'Chain';

  @override
  String get attBranchLabel => 'Branch';

  @override
  String get attAllBranches => 'All branches';

  @override
  String get attMonthProgressTitle => 'Days attended of work days';

  @override
  String attMonthProgress(int count, int total) {
    return 'Attended $count of $total work days';
  }

  @override
  String get attDurationLabel => 'Duration';

  @override
  String get attCheckInLabel => 'Check-in';

  @override
  String get attCheckOutLabel => 'Check-out';

  @override
  String get notifKindAttention => 'Needs attention';

  @override
  String get notifKindDone => 'Done';

  @override
  String get notifKindChange => 'Change';

  @override
  String get notifKindWork => 'To do';

  @override
  String get notifKindAttendance => 'Attendance';

  @override
  String get notifKindInfo => 'Info';

  @override
  String get reqRejectReasonTitle => 'Reason for rejection';

  @override
  String get reqDecidedBy => 'Decided by';

  @override
  String reqHoursWord(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hours',
      one: 'hour',
    );
    return '$_temp0';
  }

  @override
  String reqDaysWord(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return '$_temp0';
  }

  @override
  String get reqDurationLabel => 'Duration';

  @override
  String get reqFilterPending => 'Pending';

  @override
  String get photosCaptureAction => 'Photograph a display';

  @override
  String get photoLoadFailed => 'Couldn\'t load the photo';

  @override
  String get photoPendingBanner =>
      'This photo is still on the phone. It uploads when you are back online.';

  @override
  String get photoBannerOk => 'OK';

  @override
  String get photoShare => 'Share';

  @override
  String get photoShareFailed => 'Couldn\'t share the photo';

  @override
  String get photoOpenMap => 'Open on the map';

  @override
  String get photoMapFailed => 'Couldn\'t open the map';

  @override
  String get photoPrevious => 'Previous photo';

  @override
  String get photoNext => 'Next photo';

  @override
  String photoCounter(int index, int total) {
    return '$index of $total';
  }

  @override
  String photoSemantic(String branch, String time) {
    return 'Photo at $branch, $time';
  }

  @override
  String get profileWorkInfo => 'Work details';

  @override
  String get profileDelegateCode => 'Delegate code';

  @override
  String get profileChains => 'Chains';

  @override
  String get profileCopy => 'Copy';

  @override
  String get profileCopied => 'Code copied';

  @override
  String get profileShowId => 'Show number';

  @override
  String get profileHideId => 'Hide number';

  @override
  String get taskStart => 'Start task';

  @override
  String get taskFinish => 'Mark as done';

  @override
  String get taskOverdueLabel => 'Overdue';

  @override
  String taskOverdueBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'This task is $count days overdue',
      one: 'This task is 1 day overdue',
    );
    return '$_temp0';
  }

  @override
  String taskDueInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'In $count days',
      one: 'Tomorrow',
    );
    return '$_temp0';
  }

  @override
  String get taskProofSection => 'Proof of work';

  @override
  String get taskFrom => 'From';

  @override
  String get taskAssignedToLabel => 'For';

  @override
  String get taskAssignedAll => 'All delegates';

  @override
  String get taskSentAt => 'Sent';

  @override
  String get taskDoneAt => 'Done';

  @override
  String get taskSharedForYouOnly =>
      'A task for everyone: marking it done marks it for you only';

  @override
  String get taskProofRequiredMessage =>
      'Photo needed: this task needs a photo proving you did it';

  @override
  String get taskProofRequiredOption => 'Require a proof photo before «Done»';

  @override
  String taskCompletedByCount(int count) {
    return 'Done by: $count';
  }

  @override
  String get tasksFilterOpen => 'Open';

  @override
  String get tasksFilterDone => 'Done';

  @override
  String get tasksGroupOverdue => 'Overdue';

  @override
  String get tasksGroupOpen => 'Coming up';

  @override
  String get tasksGroupDone => 'Finished';

  @override
  String taskLateBy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days late',
      one: '1 day late',
    );
    return '$_temp0';
  }

  @override
  String get captureStepPlace => 'Place';

  @override
  String get captureStepPhotos => 'Photos';

  @override
  String capturePermissionUntil(String date) {
    return 'Permission valid until $date';
  }

  @override
  String get photoStampLocating => 'Finding your location…';

  @override
  String get photoStampReady => 'This location goes on the photo';

  @override
  String get photoStampNoLocation => 'Location not available';

  @override
  String get photoStampNoLocationHint =>
      'The photo is saved without a location. Check that GPS and the location permission are on.';

  @override
  String get photoStampMocked =>
      'Location not trusted (mock location). The photo will say so';

  @override
  String get photoStampRetry => 'Find location again';

  @override
  String get captureTapToReview =>
      'Tap a photo to view it large, retake or remove it.';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsAuto => 'Auto';

  @override
  String get settingsContrast => 'Contrast';

  @override
  String get settingsContrastHint =>
      'For text and borders. «High» reads better in sunlight.';

  @override
  String get settingsContrastStandard => 'Standard';

  @override
  String get settingsContrastMedium => 'Medium';

  @override
  String get settingsContrastHigh => 'High';

  @override
  String get settingsColorHint =>
      'Every app colour is generated from this one.';

  @override
  String get settingsAbout => 'About';

  @override
  String get feedbackOpen => 'Open';

  @override
  String get feedbackAnswered => 'Answered';

  @override
  String get feedbackSentAt => 'Sent';

  @override
  String get feedbackHasAnswer => 'Answered';

  @override
  String get feedbackNoAnswer => 'Not yet';

  @override
  String get feedbackYourMessage => 'Your message';

  @override
  String get feedbackScreenshot => 'Attached screenshot';

  @override
  String get feedbackNoAnswerYet =>
      'No answer yet. You will get a notification when the team replies.';

  @override
  String get allChains => 'All chains';

  @override
  String attNoSessionsInChain(Object chain) {
    return 'No attendance records for $chain this month';
  }

  @override
  String attDaysInOtherChains(Object count) {
    return 'You have $count attended days in other chains.';
  }

  @override
  String get attAutoClosedNote =>
      'Checked out automatically 11.5 hours after the shift started, since no check-out was recorded';

  @override
  String get autoClosedAuto => 'Auto-closed (11.5h)';

  @override
  String get checkOut2 => 'Check out';

  @override
  String get attCheckingLocation => 'Checking location…';

  @override
  String get checkIn2 => 'Check in';

  @override
  String get noBranchesForOrg => 'No branches for this organization yet';

  @override
  String attYouAreWithinBranch(Object branch) {
    return 'You are within range of $branch';
  }

  @override
  String get attMoveCloser => 'Move closer to the branch to check in';

  @override
  String get attCheckInSavedOffline =>
      'Check-in saved on this device. It will sync when you are back online.';

  @override
  String get attCheckOutSavedOffline =>
      'Check-out saved on this device. It will sync when you are back online.';

  @override
  String get syncDone => 'Synced';

  @override
  String get syncFailed => 'Couldn\'t sync';

  @override
  String attDelegateOfCompany(Object companyName) {
    return 'Delegate · $companyName';
  }

  @override
  String get attendanceLog => 'Attendance history';

  @override
  String distanceMeters(Object meters) {
    return '$meters m';
  }

  @override
  String get attLocatingYou => 'Finding your location and checking branches…';

  @override
  String get attLocatingShort => 'Finding your location…';

  @override
  String get attEarlyCheckOutTitle => 'Check out already?';

  @override
  String attEarlyCheckOutBody(int minutes) {
    return 'You checked in $minutes min ago. Checking out now will close this attendance.';
  }

  @override
  String get attEarlyCheckOutConfirm => 'Yes, check out';

  @override
  String get attEarlyCheckOutCancel => 'Stay checked in';

  @override
  String get attOutsideCheckOutTitle => 'You are away from the branch';

  @override
  String attOutsideCheckOutBody(int meters) {
    return 'Your check-out will be saved, but your supervisor will see it was outside the branch ($meters m).';
  }

  @override
  String get attOutsideCheckOutBodyNoDistance =>
      'Your check-out will be saved, but your supervisor will see it was outside the branch.';

  @override
  String get attOutsideCheckOutConfirm => 'Check out';

  @override
  String get attOutsideCheckOutCancel => 'Cancel';

  @override
  String get attLocationUnavailable =>
      'Couldn\'t get your location. Turn on GPS.';

  @override
  String get attLocationUnknown => 'Couldn\'t get your location.';

  @override
  String attInsideBranchWithDistance(Object branch, Object meters) {
    return 'You are within range of $branch ($meters m)';
  }

  @override
  String get attPickBranchTitle =>
      'You are within range of more than one branch. Pick the branch you work at';

  @override
  String attOutsideBranchWithRadius(Object meters, Object radius) {
    return 'You are outside the branch range ($meters m). Allowed range: $radius m.';
  }

  @override
  String get attEnsureGps => 'Make sure GPS is on and wait for your location.';

  @override
  String attCannotActOutside(Object action, Object distance) {
    return 'You can\'t $action while outside the branch ($distance). Please be inside the branch.';
  }

  @override
  String attCannotActOutsideNoDistance(Object action) {
    return 'You can\'t $action while outside the branch. Please be inside the branch.';
  }

  @override
  String attCannotActOutsideAtBranch(
    Object action,
    Object branch,
    Object distance,
  ) {
    return 'You can\'t $action while outside $branch ($distance). Please be inside the branch.';
  }

  @override
  String attCannotActOutsideBranchOnly(Object action, Object branch) {
    return 'You can\'t $action while outside $branch. Please be inside the branch.';
  }

  @override
  String attCheckingInAt(Object branchName) {
    return 'Checking in at $branchName…';
  }

  @override
  String get locationServicesOff => 'Location services are off. Turn them on.';

  @override
  String get locationPermissionDenied2 => 'Location permission denied';

  @override
  String get locationPermissionDeniedForever =>
      'Location access is off. Turn it on in Settings.';

  @override
  String get fakeGpsDetected =>
      'A fake GPS app was detected. Turn it off to check in or out.';

  @override
  String get locationTimeout =>
      'We couldn\'t get your location. Stand in an open area, open Google Maps until the blue dot settles, turn on Google Location Accuracy, then try again.';

  @override
  String get locationError => 'Couldn\'t get your location. Try again.';

  @override
  String get trustedTime => 'Trusted time';

  @override
  String get attActionCheckIn => 'check in';

  @override
  String get attActionCheckOut => 'check out';

  @override
  String get userNotFound => 'User not found';

  @override
  String get accountNotIdentified => 'Couldn\'t identify the account';

  @override
  String get profilePhotoUpdated => 'Profile photo updated';

  @override
  String photoUploadFailed(String code) {
    return 'Couldn\'t upload the photo. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get profilePhotoDeleted => 'Profile photo deleted';

  @override
  String photoDeleteFailed(String code) {
    return 'Couldn\'t remove the photo. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get profilePhoto => 'Profile photo';

  @override
  String get takePhotoCamera => 'Take a photo';

  @override
  String get chooseFromGallery => 'Choose from gallery';

  @override
  String get removeCurrentPhoto => 'Delete photo';

  @override
  String get roleSuperAdmin2 => 'Super admin';

  @override
  String get roleTechSupport2 => 'Technical support';

  @override
  String get roleOrgAdmin2 => 'Organization admin';

  @override
  String get roleCompanyAdmin2 => 'Company supervisor';

  @override
  String get roleHrOfficer => 'HR officer';

  @override
  String get roleAccountant => 'Accounting';

  @override
  String get roleMarketing2 => 'Marketing';

  @override
  String get personalInfo => 'Personal information';

  @override
  String get nameLabel => 'Name';

  @override
  String get emailLabel => 'Email';

  @override
  String get phoneNumberLabel => 'Phone number';

  @override
  String get securitySection => 'Security';

  @override
  String get changePassword => 'Change password';

  @override
  String editField(Object label) {
    return 'Edit $label';
  }

  @override
  String get nameUpdated => 'Name updated';

  @override
  String get emailUpdated => 'Email updated';

  @override
  String get phoneUpdated => 'Phone number updated';

  @override
  String get editName2 => 'Edit name';

  @override
  String get editEmail => 'Edit email';

  @override
  String get editPhone => 'Edit phone number';

  @override
  String get fullName2 => 'Full name';

  @override
  String get newEmail => 'New email';

  @override
  String get newPhone => 'New phone number';

  @override
  String get enterName => 'Enter your name';

  @override
  String get enterEmail => 'Enter your email';

  @override
  String get enterPhone => 'Enter your phone number';

  @override
  String get nameMin3 => 'Name must be at least 3 characters';

  @override
  String get invalidEmail2 => 'Enter a valid email';

  @override
  String get invalidPhone => 'Enter a valid phone number';

  @override
  String get saveAction => 'Save';

  @override
  String get passwordChanged => 'Password changed';

  @override
  String get currentPassword => 'Current password';

  @override
  String get enterCurrentPassword => 'Enter your current password';

  @override
  String get newPassword => 'New password';

  @override
  String get enterNewPassword => 'Enter a new password';

  @override
  String get passwordMin6 => 'Password must be at least 6 characters';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get enterConfirmPassword => 'Confirm your password';

  @override
  String get passwordsDontMatch => 'Passwords don\'t match';

  @override
  String get refreshPolicy => 'Refresh';

  @override
  String allPolicyItems(Object count) {
    return 'All items ($count)';
  }

  @override
  String get penPolicyCardBody =>
      'The deduction for each violation, first time and when repeated.';

  @override
  String get searchPolicy => 'Search the policy';

  @override
  String allWithCount(Object count) {
    return 'All ($count)';
  }

  @override
  String get adminRestricted => 'Admin only';

  @override
  String get firstTime => 'First time';

  @override
  String amountEgp(Object amount) {
    return '$amount EGP';
  }

  @override
  String get whenRepeated => 'When repeated';

  @override
  String get perManagementDecision => 'Per management decision';

  @override
  String plannedAction(Object action) {
    return 'Action: $action';
  }

  @override
  String get noResults => 'No results';

  @override
  String get tryOtherSearch => 'Try other words or a different category.';

  @override
  String get noViolationDocs => 'No attachments';

  @override
  String get violationReceipt => 'Violation document';

  @override
  String get closeAction => 'Close';

  @override
  String get imageLoadFailed => 'Couldn\'t load image';

  @override
  String get openInBrowser => 'Open in browser';

  @override
  String get attachedDocuments => 'Attachments';

  @override
  String receiptNumber(Object number) {
    return 'Document $number';
  }

  @override
  String get photoReceipt => 'Document photo';

  @override
  String get tapToPreview => 'Tap to preview';

  @override
  String get tapToOpen => 'Tap to open';

  @override
  String get deleteAllNotifications => 'Delete all notifications';

  @override
  String get deleteAllNotificationsConfirm =>
      'Delete all notifications from your list?\n(They won\'t appear in your account again but stay in the system log.)';

  @override
  String get allNotificationsDeleted =>
      'All notifications deleted from your list';

  @override
  String get deleteAll => 'Delete all';

  @override
  String get sendNewNotification => 'Send notification';

  @override
  String get deleteNotification => 'Delete notification';

  @override
  String get deleteNotificationConfirm =>
      'Delete this notification from your list?\n(It stays in the system log.)';

  @override
  String get notificationDeleted => 'Notification deleted';

  @override
  String get notificationDeleteFailed =>
      'Couldn\'t delete the notification. Try again.';

  @override
  String get allNotificationsDeleteFailed =>
      'Couldn\'t delete the notifications. Try again.';

  @override
  String get markAllReadFailed =>
      'Couldn\'t mark the notifications as read. Try again.';

  @override
  String get systemAdministration => 'System administration';

  @override
  String senderLine(Object name, Object role) {
    return 'From: $name ($role)';
  }

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get viewTask => 'View task';

  @override
  String get viewPhotoRequest => 'View request';

  @override
  String get photoRequestNotLoaded =>
      'Could not load the request now. Pick it from the list.';

  @override
  String get photoRequestNotOpen =>
      'This request cannot be opened for photos now.';

  @override
  String get updateAppNow => 'Update now';

  @override
  String get justNow => 'Just now';

  @override
  String get taskCompletedConfirmed => 'Task marked as completed';

  @override
  String get taskStarted => 'Task started';

  @override
  String get noTasksNow => 'No tasks right now';

  @override
  String get tasksAppearHere =>
      'Tasks will appear here as soon as they are assigned to you.';

  @override
  String get taskDeleted => 'Task deleted';

  @override
  String taskDeleteFailed(String code) {
    return 'Couldn\'t delete the task. If it keeps happening, call support and give them the number $code';
  }

  @override
  String timeAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String timeAgoHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String timeAgoMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String get confirmDeletePhoto => 'Delete photo?';

  @override
  String deletePhotoFromConfirm(Object delegateName, Object branch) {
    return 'Delete this photo sent by \"$delegateName\" at \"$branch\"?';
  }

  @override
  String get photoDeletePermanentNote =>
      'The photo will be permanently deleted from the database and storage.';

  @override
  String get deletePermanently => 'Delete permanently';

  @override
  String get chooseMonth => 'Choose month';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
      zero: 'No photos',
    );
    return '$_temp0';
  }

  @override
  String get photoReportsTitle => 'Photo reports';

  @override
  String get refreshPhotos => 'Refresh photos';

  @override
  String get photosArchiveNote =>
      'Photos are stored in the company archive, separate from delegate accounts';

  @override
  String get totalPhotos => 'Total photos';

  @override
  String get branchesVisited => 'Branches visited';

  @override
  String get activeDelegates => 'Active delegates';

  @override
  String get byDate => 'By date';

  @override
  String get byBranch => 'By branch';

  @override
  String get byDelegate => 'By delegate';

  @override
  String get photoReportsLoadFailed => 'Couldn\'t load photo reports';

  @override
  String get unknownDelegate => 'Unknown delegate';

  @override
  String get pendingOnPhone => 'On phone';

  @override
  String get uploadedToServer => 'Uploaded';

  @override
  String noPhotosInMonth(Object month) {
    return 'No photos in $month';
  }

  @override
  String get useArrowsForMonths =>
      'Use the arrows above to view earlier months.';

  @override
  String get photoDetails => 'Photo details';

  @override
  String get deletePhotoPermanently => 'Delete photo permanently';

  @override
  String get pinchToZoom => 'Pinch to zoom in';

  @override
  String get deletePhoto => 'Delete photo';

  @override
  String get photoSavedToGallery => 'Photo saved to your gallery.';

  @override
  String get grantPhotosPermission =>
      'Allow photo access in your phone settings.';

  @override
  String photoSaveFailed(String code) {
    return 'Couldn\'t save the photo. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get savingPhoto => 'Saving photo…';

  @override
  String get savedToPhone => 'Saved to phone';

  @override
  String get savePhoto => 'Save photo';

  @override
  String get branchField => 'Branch';

  @override
  String get capturedAtField => 'Captured at';

  @override
  String get delegateField => 'Delegate';

  @override
  String get delegateCommentField => 'Delegate\'s comment';

  @override
  String cameraOpenFailed(String code) {
    return 'Couldn\'t open the camera. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get photoRemovedFromSession => 'Photo deleted';

  @override
  String get photoStampFailed =>
      'Couldn\'t add the date and branch to the photo. It will be uploaded without them.';

  @override
  String get offerPhotosSupervisor => 'Offer photos (supervisor)';

  @override
  String photosSavedOffline(Object count) {
    return '$count photos saved on this device. They will upload automatically when you are back online.';
  }

  @override
  String photosUploaded(Object count) {
    return '$count photos uploaded and the report saved.';
  }

  @override
  String get photoSavedOffline =>
      'Photo saved on this device. It will upload automatically when you are back online.';

  @override
  String get photoUploaded => 'Photo uploaded and the report saved.';

  @override
  String get loadingPhotoPermissions => 'Loading photo permissions…';

  @override
  String get choosePhotoPermission => 'Choose a photo permission *';

  @override
  String permissionOption(Object companyName, Object dept, Object length) {
    return '$companyName$dept - $length branches';
  }

  @override
  String branchWithId(Object id) {
    return 'Branch $id';
  }

  @override
  String offerPhotoPermissionOf(Object companyName) {
    return 'Photo permission: $companyName';
  }

  @override
  String companyLabel2(Object companyName) {
    return 'Company: $companyName';
  }

  @override
  String departmentLabel(Object department) {
    return 'Department: $department';
  }

  @override
  String noBranchesInPermissionFor(Object organizationName) {
    return 'No branches are registered for ($organizationName) in this permission.';
  }

  @override
  String get noBranchesInPermission =>
      'No branches are set for this permission yet. Ask your supervisor to add them.';

  @override
  String chooseBranchOf(Object organizationName) {
    return 'Select branch ($organizationName) *';
  }

  @override
  String get chooseBranchRequired => 'Select branch *';

  @override
  String get takeOfferPhotos => 'Take offer photos';

  @override
  String get multiPhotoHint =>
      'You can take several photos of this branch\'s products and stands at once';

  @override
  String get takeFirstPhoto => 'Take first photo';

  @override
  String get visitGallery => 'Visit photos';

  @override
  String get addPhoto => 'Add photo';

  @override
  String photoNumber(Object number) {
    return 'Photo $number';
  }

  @override
  String get retakePhoto => 'Retake';

  @override
  String get viewPhotoFullScreen => 'View full screen';

  @override
  String get addAction => 'Add';

  @override
  String visitNotesLabel(Object count) {
    return 'Visit notes ($count photos) (optional)';
  }

  @override
  String get visitNotesHint =>
      'e.g. Products displayed, shelf arranged and prices clearly visible…';

  @override
  String uploadingPhotoXofY(Object current, Object total) {
    return 'Uploading photo $current of $total…';
  }

  @override
  String get uploadingPhotosReport => 'Uploading photos and saving the report…';

  @override
  String nameCompanySupervisor(Object fullName) {
    return '$fullName (company supervisor)';
  }

  @override
  String get chooseBranchFirst => 'Choose a branch first.';

  @override
  String get takeAtLeastOnePhoto => 'Take at least one photo before saving.';

  @override
  String submitReportCount(Object count) {
    return 'Submit report ($count photos)';
  }

  @override
  String get chooseBranchToStart => 'Choose a branch to start taking photos';

  @override
  String get chooseBranchHint =>
      'Select the branch you are in from the list above to enable the camera button.';

  @override
  String get noPhotoPermissions => 'No photo permissions right now';

  @override
  String get askSupervisorForPermission =>
      'Ask your supervisor for a photo permission.';

  @override
  String photoReportsOf(Object companyName) {
    return 'Photo reports: $companyName';
  }

  @override
  String get loadingPhotoReports => 'Loading photo reports…';

  @override
  String get noUploadedPhotos => 'No uploaded photos yet';

  @override
  String get filterByBranch => 'Filter by branch';

  @override
  String get allBranches => 'All branches';

  @override
  String get filterByDelegate => 'Filter by delegate';

  @override
  String get allDelegates2 => 'All delegates';

  @override
  String shownResults(Object shown, Object total) {
    return 'Showing $shown of $total';
  }

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get noComment => 'No comment';

  @override
  String showMorePhotos(Object count) {
    return 'Show more ($count more photos)';
  }

  @override
  String get loadingPhotosReports => 'Loading photos and reports…';

  @override
  String syncingPhotosXofY(Object synced, Object total) {
    return 'Uploading photos ($synced of $total)…';
  }

  @override
  String get syncingRemainingPhotos => 'Uploading remaining photos…';

  @override
  String photosSavedOnPhone(Object count) {
    return '$count photos saved on the phone';
  }

  @override
  String get waitingToUpload => 'Will upload when you are online';

  @override
  String get syncNow => 'Sync now';

  @override
  String get noFeedbackYet => 'No feedback yet';

  @override
  String get sendFirstFeedback => 'Send your first feedback';

  @override
  String get adminResponse => 'Admin response';

  @override
  String get feedbackIntro => 'Your opinion matters. Help us improve the app';

  @override
  String get feedbackType => 'Type';

  @override
  String get yourMessage => 'Your message';

  @override
  String get feedbackHint => 'Write your feedback';

  @override
  String get enterMessage => 'Enter your message';

  @override
  String get messageTooShort => 'Message is too short (at least 10 characters)';

  @override
  String get screenshotOptional => 'Screenshot (optional)';

  @override
  String get chooseImage => 'Choose photo';

  @override
  String get sendRequestAction => 'Send request';

  @override
  String get sendAction => 'Send';

  @override
  String get thankYou => 'Thank you!';

  @override
  String get feedbackReceived =>
      'We\'ve received your feedback and will review it soon.';

  @override
  String get okAction => 'OK';

  @override
  String get loginSubtitleStaff => 'Choose your account type and sign in';

  @override
  String get loginSubtitleDelegate =>
      'Choose your account type and enter your details';

  @override
  String get staffLabel => 'Staff';

  @override
  String get forgotPasswordQ => 'Forgot password?';

  @override
  String get phoneHelper => 'The phone number registered with your company';

  @override
  String get nationalIdHelper =>
      'National ID (14 digits) or Emirates ID (15 digits)';

  @override
  String get showAction => 'Show';

  @override
  String get hideAction => 'Hide';

  @override
  String get enterPassword2 => 'Enter your password';

  @override
  String get signingIn => 'Signing in…';

  @override
  String get contactSupport => 'Contact support';

  @override
  String get checkHighlightedFields => 'Check the highlighted fields';

  @override
  String get resetLinkSentIfRegistered =>
      'If this email is registered, a reset link is on its way.';

  @override
  String get resetLinkFailed => 'Couldn\'t send the reset link. Try again.';

  @override
  String get forgotPassword => 'Forgot password';

  @override
  String get sendLink => 'Send link';

  @override
  String get selectOrganization => 'Select organization';

  @override
  String get multipleOrgsChoose =>
      'You\'re registered in more than one organization. Choose one to continue.';

  @override
  String get weeklyPlanNote =>
      'You get one day off a week (4 a month). Annual leave becomes available once your supervisor approves it.';

  @override
  String dateWithHours(Object date, Object hours) {
    return '$date • (${hours}h)';
  }

  @override
  String hoursCount(Object count) {
    return '$count h';
  }

  @override
  String cancelRequestFailed(String code) {
    return 'Couldn\'t cancel the request. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get requestAttachment => 'Attachment';

  @override
  String get attachmentLoadFailed => 'Couldn\'t load the attachment image';

  @override
  String get annualLeaveFromBalance => 'Annual leave (from annual balance)';

  @override
  String get annualLeaveUnavailable => 'Annual leave (not available yet)';

  @override
  String get lateArrivalHourly => 'Late arrival (hourly)';

  @override
  String get earlyLeaveHourly => 'Early leave (hourly)';

  @override
  String get excusedAbsenceFullDay => 'Excused absence (full day)';

  @override
  String get dateField => 'Date';

  @override
  String get timeField => 'Time';

  @override
  String get fromField => 'From';

  @override
  String get toField => 'To';

  @override
  String get periodField => 'Period';

  @override
  String daysExceedBalance(Object requested, Object remaining) {
    return 'Requested days ($requested) exceed your remaining balance ($remaining)';
  }

  @override
  String get reasonField => 'Reason';

  @override
  String get reasonHint => 'Briefly describe the reason';

  @override
  String get attachmentOptional => 'Attachment (optional)';

  @override
  String get cameraLabel => 'Camera';

  @override
  String get galleryLabel => 'Gallery';

  @override
  String get sendingRequest =>
      'Uploading the attachment and sending your request…';

  @override
  String get enterLeaveReason => 'Enter the reason for the leave or excuse';

  @override
  String get annualNotActive =>
      'Annual leave isn\'t active on your account yet. Choose another type.';

  @override
  String get requestSent =>
      'Your request was sent to your supervisor and is pending review.';

  @override
  String sendRequestFailed(String code) {
    return 'Couldn\'t send the request. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get sendingEllipsis => 'Sending…';

  @override
  String durationLabel(Object duration) {
    return 'Duration: $duration';
  }

  @override
  String get settingsGeneral => 'General';

  @override
  String get senderRoleSystem => 'System';

  @override
  String get senderRoleCompanySupervisor => 'Company supervisor';

  @override
  String get senderRoleOrgAdmin => 'Organization admin';

  @override
  String get senderRoleBranchesMarketing => 'Branch marketing';

  @override
  String get senderRolePromotionMarketing => 'Promotion marketing';

  @override
  String get senderRoleMarketing => 'Marketing';

  @override
  String get senderRoleTechSupport => 'Tech support';

  @override
  String codeLabel(Object code) {
    return 'Code: $code';
  }

  @override
  String get policyOfficialSubtitle => 'Official list of violations and fines';

  @override
  String get catBranchRules => 'Branch rule violation';

  @override
  String get catTheftDamage => 'Theft / damage';

  @override
  String get chainCarrefour => 'Carrefour';

  @override
  String get chainBeitElGomla => 'Beit El Gomla';

  @override
  String get penSelectBranchesFirst =>
      'Select one or more branches to pin as the default';

  @override
  String get penDefaultUnpinned => 'Default branch group unpinned';

  @override
  String get penBranchPinned => 'Branch pinned as the default for fines';

  @override
  String penBranchesPinned(Object count) {
    return '$count branches pinned as the default for fines';
  }

  @override
  String get penSelectDisplayBranches => 'Select branches to show';

  @override
  String get penShowingAllBranches => 'Showing all branches';

  @override
  String penBranchesSelected(Object count) {
    return '$count branches selected';
  }

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get searchBranchName => 'Search by branch name…';

  @override
  String get allBranchesAll => 'All branches';

  @override
  String get selectAll => 'Select all';

  @override
  String get noMatchingBranches => 'No matching branches';

  @override
  String get inDefault => 'In default';

  @override
  String get confirmShowAllBranches => 'Confirm (all branches)';

  @override
  String confirmFilterCount(Object count) {
    return 'Confirm filter ($count branches)';
  }

  @override
  String get finesSection => 'Fines and violations';

  @override
  String get promoNoFinesAccess =>
      'Promotion marketing accounts can\'t access fines and violations';

  @override
  String get myViolationsTitle => 'My violations';

  @override
  String get violationsRecord => 'Violations and fines';

  @override
  String get finesSettings => 'Fines settings and policy';

  @override
  String get recordViolation => 'Record violation';

  @override
  String get unknownCompany => 'Unknown company';

  @override
  String get allBranchesOverview => 'All branches';

  @override
  String selectedGroupCount(Object count) {
    return 'Selected group ($count branches)';
  }

  @override
  String get finesPolicyCardSubtitle =>
      'The deduction for each violation, first time and when repeated';

  @override
  String get showViolationsFor => 'Show violations for branch / group:';

  @override
  String get unpinDefaultGroup => 'Unpin default group';

  @override
  String get pinSelectedAsDefault => 'Pin selected branches as default';

  @override
  String get refreshFinesData => 'Refresh fines data';

  @override
  String get pinnedDefaultGroup => 'Pinned default group';

  @override
  String get showAll => 'Show all';

  @override
  String get mySummary => 'Summary';

  @override
  String finesSummaryOf(Object branch) {
    return 'Fines summary ($branch)';
  }

  @override
  String get companiesFinesSummary => 'Fines summary by company';

  @override
  String get finesSummary => 'Fines summary';

  @override
  String get myTotalFines => 'Total fines';

  @override
  String get totalFines => 'Total fines';

  @override
  String get deductedFromMe => 'Deducted';

  @override
  String get deducted => 'Deducted';

  @override
  String get violationsCountLabel => 'Violations';

  @override
  String get companiesCount => 'Companies';

  @override
  String get filterByCompany => 'Filter by company:';

  @override
  String allCompaniesCount(Object count) {
    return 'All companies ($count)';
  }

  @override
  String get recordClean => 'Your record is clean!';

  @override
  String get noViolationsAnyCompany =>
      'No violations recorded for any company yet';

  @override
  String get noViolationsThisCompany =>
      'No violations recorded for this company';

  @override
  String get noViolationsRecorded => 'No violations recorded.';

  @override
  String get rejectionReason => 'Rejection reason';

  @override
  String get rejectionReasonHint =>
      'Write the reason for rejecting this violation…';

  @override
  String get confirmRejection => 'Confirm rejection';

  @override
  String get repeatedViolation => 'Repeated violation';

  @override
  String get confidential => 'Confidential';

  @override
  String targetDelegate(Object name) {
    return 'Delegate: $name';
  }

  @override
  String get violationDetails => 'Violation details:';

  @override
  String branchesMarketingApproval(Object name) {
    return 'Branch marketing manager approval: $name';
  }

  @override
  String generalManagerApproval(Object name) {
    return 'General manager approval: $name';
  }

  @override
  String attachmentsCount(Object count) {
    return 'Attachments ($count)';
  }

  @override
  String get tapToPreview2 => 'Tap to preview';

  @override
  String editorName(Object name) {
    return 'Recorded by: $name';
  }

  @override
  String documentsCount(Object count) {
    return 'Documents ($count)';
  }

  @override
  String get approveAction => 'Approve';

  @override
  String get rejectAction => 'Reject';

  @override
  String violationsWithCount(Object count) {
    return 'Violations: $count';
  }

  @override
  String totalWithValue(Object value) {
    return 'Total: $value';
  }

  @override
  String deductedWithValue(Object value) {
    return 'Deducted: $value';
  }

  @override
  String get catUnauthorizedPhoto => 'Photography without permission';

  @override
  String get catDataMissing => 'Missing data / features not enabled';

  @override
  String get catOther => 'Other';

  @override
  String get prsPageTitle => 'Fine rules and settings';

  @override
  String get prsPageSubtitle =>
      'Manage violation items, confidentiality and visibility';

  @override
  String get prsSyncTitle => 'Sync the official schedule';

  @override
  String prsSyncBody(int count) {
    return 'Any items missing from the approved official schedule ($count violations) will be imported. Items already there will not change. Continue?';
  }

  @override
  String get prsSyncAction => 'Sync';

  @override
  String prsSyncAddedSnack(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missing items were added from the official schedule.',
      one: '1 missing item was added from the official schedule.',
    );
    return '$_temp0';
  }

  @override
  String get prsSyncNothingMissingSnack =>
      'All official schedule items are already there. Nothing was changed.';

  @override
  String prsSyncError(String error) {
    return 'Could not sync the official schedule: $error';
  }

  @override
  String get prsSeedErrorTitle => 'Could not load the official schedule';

  @override
  String get prsSeedErrorBody =>
      'There are no fine items yet and adding the official schedule failed. Check the connection and try again.';

  @override
  String get prsAddFab => 'Add fine';

  @override
  String get prsStatTotal => 'Total items';

  @override
  String get prsConfidentialShort => 'Confidential';

  @override
  String get prsPublicShort => 'Public';

  @override
  String get prsSearchHint => 'Search fine items or categories...';

  @override
  String get prsFilterConfidential => 'Confidential (4 roles only)';

  @override
  String get prsConfidentialRule => 'Confidential fine';

  @override
  String get prsPublicRule => 'Public fine';

  @override
  String get prsConfidentialExplain =>
      'This fine is confidential and visible only to:\n• Super Admin\n• Technical Support\n• The company admin / supervisor\n• The delegate who committed the violation.';

  @override
  String get prsPublicExplain =>
      'This fine is public and visible to all the supervisors and branches marketing managers involved.';

  @override
  String get prsGotIt => 'OK';

  @override
  String get prsConfidentialTooltip => 'Confidential fine (tap for details)';

  @override
  String get prsPublicTooltip => 'Public fine (tap for details)';

  @override
  String get prsMakePublicTooltip => 'Remove restriction (make public)';

  @override
  String get prsMakeConfidentialTooltip =>
      'Restrict the fine (make confidential)';

  @override
  String get prsEditTooltip => 'Edit';

  @override
  String get prsFirstFineTooltip => 'First fine';

  @override
  String get prsRepeatFineTooltip => 'If repeated';

  @override
  String get prsEmptyTitle => 'No fine items match your search';

  @override
  String get prsEmptyBody =>
      'Add a new fine with the button below, or sync the official schedule.';

  @override
  String prsRestrictedSnack(String title) {
    return 'The fine ($title) is now confidential and limited to 4 roles only.';
  }

  @override
  String prsUnrestrictedSnack(String title) {
    return 'The fine ($title) is now public.';
  }

  @override
  String prsToggleError(String error) {
    return 'Could not change the fine\'s confidentiality: $error';
  }

  @override
  String get prsEditRuleTitle => 'Edit fine item';

  @override
  String get prsAddRuleTitle => 'Add a new fine';

  @override
  String get prsFormSection => 'Fine and violation details';

  @override
  String get prsNameLabel => 'Fine / violation name *';

  @override
  String get prsNameHint => 'e.g. late for work, no ID card...';

  @override
  String get prsNameRequired => 'Enter the fine name';

  @override
  String get prsFirstFineLabel => 'First fine amount *';

  @override
  String get prsRequired => 'Required';

  @override
  String get prsInvalidAmount => 'Enter a valid amount';

  @override
  String get prsRepeatFineLabel => 'Repeat amount (optional)';

  @override
  String get prsCategoryLabel => 'Violation category';

  @override
  String get prsConfidentialSwitchHint =>
      'When on: shown only to Super Admin, Technical Support, the company supervisor and the delegate involved.';

  @override
  String get prsUpdatedSnack => 'The fine was updated.';

  @override
  String get prsAddedSnack => 'The new fine item was added.';

  @override
  String prsSaveError(String error) {
    return 'Could not save the fine item: $error';
  }

  @override
  String get prsSaveChanges => 'Save changes';

  @override
  String get prsAddRuleButton => 'Add fine';

  @override
  String get prsDeleteConfirmTitle => 'Confirm delete';

  @override
  String prsDeleteConfirmBody(String title) {
    return 'Are you sure you want to delete the fine item:\n\"$title\" from the schedule?';
  }

  @override
  String get prsDeletedSnack => 'The fine item was deleted.';

  @override
  String prsDeleteError(String error) {
    return 'Could not delete the item: $error';
  }

  @override
  String get catLateArrival => 'Late arrival';

  @override
  String get themeModeTitle => 'Appearance';

  @override
  String get themeModeSystem => 'System default';

  @override
  String get themeModeSystemHint => 'Follows your phone\'s dark theme setting';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get taskImageAttach => 'Attach image';

  @override
  String get taskImageFromCamera => 'Take photo';

  @override
  String get taskImageFromGallery => 'Choose from gallery';

  @override
  String get taskImageReplace => 'Replace image';

  @override
  String get taskImageRemove => 'Remove image';

  @override
  String get taskImageUploading => 'Uploading image…';

  @override
  String get taskImageUploadFailed => 'Couldn\'t upload the image. Try again.';

  @override
  String get taskImageRetry => 'Retry';

  @override
  String get taskImageLoadFailed => 'Couldn\'t load the image';

  @override
  String get taskImageAttached => 'Attached image';

  @override
  String get taskImageTooLarge =>
      'The image is too large. Choose a smaller one.';

  @override
  String get taskImageAttachAnother => 'Attach another image';

  @override
  String get taskImageMaxReached => 'You can attach up to 3 images';

  @override
  String get taskProofTitle => 'Proof of work';

  @override
  String get taskProofAttach => 'Attach proof';

  @override
  String taskProofBy(String name) {
    return 'Proof of work — $name';
  }

  @override
  String get taskProofSave => 'Save proof photos';

  @override
  String get taskEditedLabel => 'Edited';

  @override
  String get taskEditAction => 'Edit';

  @override
  String get taskDeleteAction => 'Delete';

  @override
  String get taskMoreActions => 'Task options';

  @override
  String get taskCloseImage => 'Close';

  @override
  String get splashConnectionFailed => 'Couldn\'t connect';

  @override
  String get splashRetry => 'Retry';

  @override
  String get splashSignIn => 'Sign in';

  @override
  String get mapUnavailable => 'Map unavailable';

  @override
  String get mapRetry => 'Retry';

  @override
  String get deviceLockTitle =>
      'Security alert: this account is bound to another device';

  @override
  String deviceLockSupervisorName(String name) {
    return 'Supervisor: $name';
  }

  @override
  String deviceLockSupervisorPhone(String phone) {
    return 'Phone: $phone';
  }

  @override
  String deviceLockWaitingHours(int hours) {
    return 'The request has waited $hours hours';
  }

  @override
  String get deviceLockCallSupervisor => 'Call the supervisor';

  @override
  String get deviceLockCallSupport => 'Call technical support';

  @override
  String get deviceLockPendingUnbindButton => 'Unbind request pending review';

  @override
  String get deviceLockSendUnbindButton => 'Send an unbind request';

  @override
  String get deviceLockRetryButton => 'Try again';

  @override
  String get deviceLockRetryHint =>
      'Once your supervisor approves the request, tap «Try again» to sign in on this device.';

  @override
  String get deviceLockSignInHint =>
      'Sign in with your number and password on the next screen so the device-change request reaches your supervisor. Once approved, tap «Try again».';

  @override
  String get deviceLockGoToLoginButton => 'Sign in';

  @override
  String get deviceLockNotSent =>
      'The request did not reach your supervisor. Try again in a little while or call your supervisor.';

  @override
  String get deviceLockSubmitting => 'Sending request...';

  @override
  String get deviceLockRequestSent => 'The request was sent to the supervisor';

  @override
  String get deviceLockCannotIdentifyDelegate =>
      'Could not identify the delegate to send the request';

  @override
  String deviceLockSendError(String code) {
    return 'Could not send the request. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get chainPickerTitle => 'Target organization / retail chain';

  @override
  String get chainPickerSelectAll => 'Select all';

  @override
  String get chainPickerOneSubscriptionNote =>
      'One request, one approval, and one subscription. There is no per-chain fee.';

  @override
  String get chainPickerRequired => 'Please select at least one chain.';

  @override
  String get updateRequiredTitle => 'Update required';

  @override
  String get updateRequiredBody =>
      'This version of Tashil is no longer supported. Please install the latest update to continue.';

  @override
  String updateRequiredVersions(String current, String minimum) {
    return 'Installed version $current · minimum $minimum';
  }

  @override
  String get updateRequiredButton => 'Update now';

  @override
  String get updateRequiredNoStoreLink =>
      'Open the App Store and update Tashil, then open the app again.';

  @override
  String get updateRequiredOpenFailed =>
      'Could not open the store. Please open it yourself and update Tashil.';

  @override
  String get profileIdentityEditViaSupervisor =>
      'To change your name or email, please contact your supervisor.';

  @override
  String attOutsideChainBranches(String chain) {
    return 'You\'re not at a branch of $chain';
  }

  @override
  String attMoveCloserInChain(String chain) {
    return 'Move closer to a branch of $chain to check in';
  }

  @override
  String get attSwitchChain => 'Change chain';

  @override
  String attYouAreAtChainBranch(String chain, String branch) {
    return 'You are at $chain - $branch';
  }

  @override
  String autoSwitchedToChainBranch(String branch, String chain) {
    return 'You are at $branch — switched to $chain automatically';
  }

  @override
  String get autoSwitchUndo => 'Undo';

  @override
  String autoSwitchPickCompany(String branch, String chain) {
    return 'You are at $branch ($chain). Choose the company';
  }

  @override
  String autoSwitchBlockedActiveSession(String branch, String chain) {
    return 'You are at $branch ($chain), but you have an open check-in. Check out first.';
  }

  @override
  String get phoneChangeTitle => 'Change phone number';

  @override
  String get phoneChangeIntro =>
      'Enter the new number and your national ID. A confirmation code will be sent to the new number.';

  @override
  String get phoneChangeNewPhone => 'New mobile number';

  @override
  String get phoneChangeNationalId => 'National ID';

  @override
  String get phoneChangeSendCode => 'Send code';

  @override
  String phoneChangeCodeSent(String phone) {
    return 'Enter the code sent to $phone';
  }

  @override
  String get phoneChangeCodeLabel => 'Confirmation code';

  @override
  String get phoneChangeConfirm => 'Confirm';

  @override
  String get phoneChangeResend => 'Resend code';

  @override
  String get phoneChangeDone =>
      'Your phone number was changed. Use the new number to sign in from now on.';

  @override
  String get phoneChangeErrBadPhone =>
      'Enter a valid Egyptian or UAE mobile number.';

  @override
  String get phoneChangeErrNationalId =>
      'The national ID does not match your profile.';

  @override
  String get phoneChangeErrSamePhone => 'This is already your number.';

  @override
  String get phoneChangeErrTaken => 'This number belongs to another account.';

  @override
  String get phoneChangeErrTooMany =>
      'Too many attempts today. Try again tomorrow.';

  @override
  String get phoneChangeErrExpired => 'The request expired. Start again.';

  @override
  String get phoneChangeErrWrongCode => 'Wrong code. Check it and try again.';

  @override
  String get phoneChangeErrGeneric =>
      'Something went wrong. Try again in a moment.';

  @override
  String get phoneChangeSignInAgain =>
      'Your number changed. You will be signed out now; sign in again with the new number.';

  @override
  String get phoneChangeErrNoProfile =>
      'We could not find your profile for this number. Sign out and sign in again with your new number.';

  @override
  String get countryEgypt => 'Egypt';

  @override
  String get countryUae => 'United Arab Emirates';

  @override
  String get phoneCountryLabel => 'Country code';

  @override
  String get locHelpTitle => 'Location not working? Try these steps';

  @override
  String get locHelpOpenLocationSettings => 'Open location settings';

  @override
  String get locHelpOpenAppSettings => 'Open app settings';

  @override
  String get locHelpRetry => 'Check location again';

  @override
  String get locHelpStepGoogleAccuracy =>
      'Turn on “Google Location Accuracy” in location settings.';

  @override
  String get locHelpStepPermission =>
      'Give the app location permission “While using the app” with “Precise location”.';

  @override
  String get locHelpStepBattery =>
      'Take Tashil out of battery saving and set it to “Unrestricted” (important on OPPO, Realme and Xiaomi).';

  @override
  String get attFetchingLocation => 'Fetching location...';

  @override
  String get locHelpStepMapsRetry =>
      'Still no location: open Google Maps, wait for the blue dot to settle, then come back and tap “Check location again”.';

  @override
  String get locHelpStepMapsTryAgain =>
      'Still no location: open Google Maps, wait for the blue dot to settle, then come back and try again.';

  @override
  String get locationWeakSignal =>
      'Your location isn\'t clear: the signal is weak inside. Stand by a door or window for a minute and try again.';

  @override
  String get locHelpReasonWeakSignal =>
      'Your location isn\'t clear: the signal is weak inside. Stand by a door or window for a minute and try again.';

  @override
  String get locHelpReasonNoFix =>
      'We couldn\'t find your location. Stand in an open area for a minute and try again.';

  @override
  String get attWeakSignalNearBranch =>
      'Your location isn\'t clear, so we can\'t tell if you\'re inside the branch. Stand by a door or window for a minute and try again.';

  @override
  String attBranchOtherChain(String chain) {
    return 'This branch belongs to $chain. Switch to that chain first, then try again.';
  }

  @override
  String get attBranchNotYourChain =>
      'This branch is not in any of your chains. Scan your own branch\'s code.';

  @override
  String leaveOverlapExists(String type, String from, String to) {
    return 'You already have leave on these days: a $type request from $from to $to. Change the dates or delete the old one';
  }

  @override
  String leaveTooOld(int days) {
    return 'You can only request up to $days days back; for older dates contact HR';
  }

  @override
  String get leaveMustStartToday =>
      'This request must start today or later; for older dates contact HR';

  @override
  String attPendingOfflineCount(int count) {
    return '$count attendance records waiting to send';
  }

  @override
  String logoutPendingAttendanceWarning(int count) {
    return 'Wait! $count attendance records are still on this phone and not sent. If you log out now they will only be sent when you log in again with the same account, so wait for the network.';
  }

  @override
  String get homeChainsSheetTitle => 'Your chains and branches';

  @override
  String homeChainBranchesTitle(String chain) {
    return '$chain branches';
  }

  @override
  String get homeChainChipHint => 'Show chains and branches';

  @override
  String get homeSearchChains => 'Search chains';

  @override
  String get homeSearchBranches => 'Search branches';

  @override
  String homeBranchesCount(int count) {
    return '$count branches';
  }

  @override
  String get homeNoBranches => 'No branches are registered for this chain';

  @override
  String get homeBranchesLoadFailed =>
      'Branches did not load. Check your connection and try again';

  @override
  String get homeNoSearchResults => 'No results';

  @override
  String get homeCurrentChain => 'Current chain';

  @override
  String get delegateMsgBadCredentialsTitle => 'The details don\'t match';

  @override
  String get delegateMsgBadCredentialsBody =>
      'Check the mobile number your company registered and your 14-digit national ID. If you don\'t remember the number, your supervisor knows it';

  @override
  String get delegateMsgWrongPhoneTitle => 'This mobile number is wrong';

  @override
  String get delegateMsgWrongPhoneBody =>
      'This mobile number isn\'t registered to you. Call your supervisor to check your number.';

  @override
  String get delegateMsgWrongNationalIdTitle => 'The ID card number is wrong';

  @override
  String get delegateMsgWrongNationalIdBody =>
      'The ID card number you entered is wrong. Call your supervisor to check it.';

  @override
  String get delegateMsgTooManyAttemptsTitle => 'Wait a little';

  @override
  String get delegateMsgTooManyAttemptsBody =>
      'You tried several times with wrong details, so sign-in is paused to protect your account. Try again in 15 minutes';

  @override
  String get delegateMsgNoInternetTitle => 'No internet';

  @override
  String get delegateMsgNoInternetBody =>
      'Signing in needs the internet. Turn on mobile data or Wi-Fi and try again';

  @override
  String get delegateMsgServerDownTitle => 'Something is wrong on our side';

  @override
  String get delegateMsgServerDownBody =>
      'It\'s not you. Try again in a minute';

  @override
  String get delegateMsgSlowNetworkTitle => 'Slow connection';

  @override
  String get delegateMsgSlowNetworkBody => 'Wait a few seconds and try again';

  @override
  String get delegateMsgPendingReviewTitle =>
      'Your account is still under review';

  @override
  String get delegateMsgPendingReviewBody =>
      'Your company added you and the administration is still reviewing your papers. You will get a notification once it is active';

  @override
  String get delegateMsgSuspendedTitle => 'Your account is suspended';

  @override
  String get delegateMsgSuspendedBody =>
      'The administration suspended your account. Ask your supervisor for the reason';

  @override
  String get delegateMsgSubscriptionExpiredTitle =>
      'Your company\'s subscription ended';

  @override
  String get delegateMsgSubscriptionExpiredBody =>
      'Your account is not stopped because of you. The company needs to renew; you can sign in as soon as it pays';

  @override
  String get delegateMsgBillingCycleTitle =>
      'Your account is waiting for renewal';

  @override
  String get delegateMsgBillingCycleBody =>
      'The chain started a new period and your company has to renew you. Talk to your supervisor';

  @override
  String get delegateMsgRejectedTitle => 'Your registration was rejected';

  @override
  String get delegateMsgRejectedBody =>
      'The administration rejected the request. Your supervisor can tell you why and apply again';

  @override
  String get delegateMsgAccountStoppedTitle => 'Your account is on hold';

  @override
  String get delegateMsgAccountStoppedBody =>
      'Your account is not active right now. Ask your supervisor for the reason';

  @override
  String get delegateMsgRemovedTitle => 'You were removed from the company';

  @override
  String get delegateMsgRemovedBody =>
      'The administration removed your account from every chain, so this session ended. If this is a mistake, talk to your supervisor.';

  @override
  String get delegateMsgSignInAgainTitle => 'You need to sign in again';

  @override
  String get delegateMsgSignInAgainBody =>
      'There was a system update. Sign in with the same mobile number and national ID';

  @override
  String get delegateMsgIdCardChangedBody =>
      'Your ID card was changed and is waiting for the administration\'s review. You can sign in once it is reviewed.';

  @override
  String get delegateMsgDeviceUnreadableTitle => 'A problem with this phone';

  @override
  String get delegateMsgDeviceUnreadableBody =>
      'Close the app completely and open it again. If it keeps happening, call support';

  @override
  String get delegateMsgNotAllowedTitle => 'We can\'t open this';

  @override
  String get delegateMsgNotAllowedBody =>
      'Your account may have changed. Sign out and in again; if it keeps happening, call support';

  @override
  String get delegateMsgUnexpectedTitle => 'Something went wrong';

  @override
  String delegateMsgUnexpectedBody(String code) {
    return 'Try again. If it keeps happening, call support and give them the number $code';
  }

  @override
  String get delegateMsgActionRetry => 'Try again';

  @override
  String get delegateMsgActionContactSupervisor => 'Call your supervisor';

  @override
  String get delegateMsgActionContactSupport => 'Call support';

  @override
  String get delegateMsgActionSignInAgain => 'Sign in again';

  @override
  String get delegateMsgActionOk => 'OK';

  @override
  String get delegateMsgPhotoUploadFailedTitle => 'Photos not saved';

  @override
  String delegateMsgPhotoUploadFailedBody(String code) {
    return 'We could not save them on the phone. Make sure there is free space and try again; if it keeps happening, call support and give them the number $code';
  }

  @override
  String photosNotSaved(int count, String code) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos were not saved',
      one: '1 photo was not saved',
    );
    return '$_temp0 and still here. Make sure there is free space and try again; if it keeps happening, call support and give them the number $code';
  }

  @override
  String get delegateMsgLocationOffTitle => 'Location is off';

  @override
  String get delegateMsgLocationOffBody =>
      'Turn on Location on your phone so we know you are at the branch';

  @override
  String get delegateMsgLocationDeniedTitle => 'App location access is off';

  @override
  String get delegateMsgLocationDeniedBody =>
      'Open Settings → Tashil → Location and choose “Always” or “While using the app”';

  @override
  String get delegateMsgFakeLocationTitle => 'An app is changing your location';

  @override
  String get delegateMsgFakeLocationBody =>
      'We found an app that changes your location, so attendance was not saved. Close or remove it and try again. (The attempt was logged for the administration)';

  @override
  String delegateMsgActiveElsewhereTitle(String branch) {
    return 'Still checked in at $branch';
  }

  @override
  String delegateMsgActiveElsewhereBody(String branch) {
    return 'Check out of $branch first, then check in here';
  }

  @override
  String get delegateMsgSameBranchTodayTitle => 'You checked in here today';

  @override
  String get delegateMsgSameBranchTodayBody =>
      'You cannot check in at the same branch twice a day. If this is wrong, call your supervisor';

  @override
  String get delegateMsgAlreadyCheckedInTitle => 'You are already checked in';

  @override
  String get delegateMsgAlreadyCheckedInBody =>
      'Your attendance at this branch is saved and the session is still open';

  @override
  String get delegateMsgNotBranchCodeTitle => 'This is not a branch code';

  @override
  String get delegateMsgNotBranchCodeBody =>
      'Scan the code posted at your branch';

  @override
  String get delegateMsgBranchLocationMissingTitle =>
      'The branch location is missing';

  @override
  String delegateMsgBranchLocationMissingBody(String branch) {
    return 'We do not have the location of $branch, so we cannot save your attendance. Ask your supervisor to record it';
  }

  @override
  String get delegateMsgOfflineBranchUnknownTitle =>
      'Branch location not on this phone';

  @override
  String get delegateMsgOfflineBranchUnknownBody =>
      'There is no network, and this branch’s location is not saved on the phone. Open the attendance screen once while online, or ask your supervisor to record you';

  @override
  String get delegateMsgOfflineOpenSessionTitle => 'A saved check-in is open';

  @override
  String get delegateMsgOfflineOpenSessionBody =>
      'A check-in saved on the phone is still open. Check out first; both will be sent when the network is back';

  @override
  String get delegateMsgAttendanceFailedTitle => 'Attendance was not saved';

  @override
  String delegateMsgAttendanceFailedBody(String code) {
    return 'Something went wrong. Try again; if it keeps happening, ask your supervisor to record it. (Problem number: $code)';
  }

  @override
  String get delegateMsgTaskUpdateFailedTitle => 'The update was not saved';

  @override
  String get delegateMsgTaskUpdateFailedBody =>
      'Check your internet and try again';

  @override
  String get delegateMsgDocUploadFailedTitle => 'The photo did not upload';

  @override
  String get delegateMsgDocUploadFailedBody =>
      'Check your internet and try again';

  @override
  String get delegateMsgDocStorageDeniedTitle => 'We cannot save the photo';

  @override
  String get delegateMsgDocStorageDeniedBody =>
      'The problem is on our side, not yours. Call support';

  @override
  String get delegateMsgActionOpenSettings => 'Open settings';

  @override
  String get staffContactPhoneTaken =>
      'This number is registered to another account.';

  @override
  String get staffContactBadPhone => 'Enter a valid Egyptian mobile number.';

  @override
  String get staffContactStaffOnly => 'Only staff can change the number here.';

  @override
  String get staffContactNoConnection =>
      'No connection to the server, try again.';

  @override
  String get staffContactUpdateFailed =>
      'Something went wrong while updating, try again.';

  @override
  String get staffEmailLinkSentIfFree =>
      'If this email is not used by another account, a confirmation link will reach it. Your email changes after you open the link.';

  @override
  String get staffSignInAgain =>
      'For your account\'s safety, sign out, sign in again, then try again.';

  @override
  String get staffEmailTooManyRequests =>
      'Too many attempts. Wait a little and try again.';

  @override
  String get staffEmailAlreadyInUse => 'This email is used by another account.';

  @override
  String get staffContactRateLimited =>
      'Too many attempts. Try again in an hour.';

  @override
  String get changePasswordWrongCurrent => 'The current password is wrong.';

  @override
  String get changePasswordTooMany =>
      'Too many wrong attempts. Wait a little and try again.';

  @override
  String get changePasswordSignInAgain =>
      'For your account\'s safety, sign out, sign in again, then try again.';

  @override
  String get changePasswordNoEmail =>
      'This account has no email, so its password cannot be changed here. Contact support.';

  @override
  String get changePasswordMfaUnsupported =>
      'Two-step verification on this account uses a method the app does not support. Contact support.';

  @override
  String get attMsgCheckInOffline =>
      'No internet connection, so your check-in was not recorded. Check your connection and try again.';

  @override
  String get attMsgCheckOutOffline =>
      'No internet connection, so your check-out was not recorded. Check your connection and try again.';

  @override
  String get attMsgCheckInUnknown =>
      'The connection is weak and we couldn\'t confirm your check-in. Try again; it won\'t be recorded twice.';

  @override
  String get attMsgCheckOutUnknown =>
      'The connection is weak and we couldn\'t confirm your check-out. Try again; it won\'t be recorded twice.';

  @override
  String get attMsgAlreadyCheckedOut => 'You have already checked out.';

  @override
  String get attMsgOfflineBranchUnknown =>
      'No internet, and this location isn\'t saved on the phone. Open the attendance screen once while online, or ask your supervisor to record you.';

  @override
  String get attMsgOfflineOpenSession =>
      'You have an open check-in saved on the phone. Check out first.';

  @override
  String get attMsgOfflineSyncRetry =>
      'Your saved attendance hasn\'t been sent yet because the connection is weak. We\'ll retry automatically.';

  @override
  String attMsgOfflineCheckInSaved(String time) {
    return 'Check-in saved on the phone: there\'s no internet right now, so we saved your check-in at $time. It will be sent as soon as you\'re back online. Don\'t uninstall the app.';
  }

  @override
  String attMsgOfflineCheckOutSaved(String time) {
    return 'Check-out saved on the phone: there\'s no internet right now, so we saved your check-out at $time. It will be sent as soon as you\'re back online. Don\'t uninstall the app.';
  }

  @override
  String attMsgOfflineRecordRejected(String reason) {
    return 'Attendance saved offline was not recorded: $reason';
  }

  @override
  String get attSrvNotDelegate => 'Only delegates can check in.';

  @override
  String get attSrvBadRequest =>
      'Some data is missing. Update the app and try again.';

  @override
  String get attSrvNoBranch => 'Choose a location first.';

  @override
  String get attSrvBranchNotFound =>
      'This location doesn\'t exist. Check the code or contact your supervisor.';

  @override
  String get attSrvBranchWithoutLocation =>
      'This location has no coordinates in the system. Tell your supervisor.';

  @override
  String get attSrvBranchOtherChain =>
      'This location belongs to an organization you\'re not part of.';

  @override
  String get attSrvNotMember =>
      'You\'re not registered in this company. Contact your supervisor.';

  @override
  String get attSrvNoPosition =>
      'We can\'t determine your location. Turn on GPS and try again.';

  @override
  String get attSrvOutsideBranch => 'You\'re outside the work zone.';

  @override
  String attSrvOutsideBranchDistance(String distance, String allowed) {
    return 'You\'re outside the work zone ($distance m away). Allowed: $allowed m.';
  }

  @override
  String get attSrvOpenSessionSameBranch =>
      'You\'re already checked in at this location and the session is still open.';

  @override
  String get attSrvOpenSessionOtherBranch =>
      'You have an open check-in at another location. Check out first.';

  @override
  String get attSrvSameBranchToday =>
      'You can\'t check in at the same location twice in one day.';

  @override
  String get attSrvRecordNotFound => 'Attendance record not found.';

  @override
  String get attSrvNotOwner => 'This attendance record isn\'t yours.';

  @override
  String get attSrvAlreadyCheckedOut => 'You have already checked out.';

  @override
  String get attSrvQrInvalid =>
      'This isn\'t a valid attendance code for this location. Scan the code posted at the location.';

  @override
  String get attOldQrCode =>
      'This code is old and no longer works. Scan the new code posted at the branch, or contact your supervisor if there is none.';

  @override
  String get attSrvQrOld =>
      'This code is out of date; a new one was issued for this location. Scan the code posted there now.';

  @override
  String get attSrvQrMissing =>
      'This location uses QR check-in. Scan the code posted at the location.';

  @override
  String get attSrvGenericFailure =>
      'Couldn\'t complete the action. Please try again.';

  @override
  String get attCliAlreadyCheckedInHere =>
      'You\'re already checked in at this location and the session is still open.';

  @override
  String attCliActiveSessionAt(String branch) {
    return 'You have an active check-in at $branch. Please check out first.';
  }

  @override
  String attCliOutsideZone(String distance, String allowed, String action) {
    return 'You\'re outside the work zone ($distance m away). Allowed range for $action: $allowed m.';
  }

  @override
  String get attCliActionCheckIn => 'check-in';

  @override
  String get attCliActionCheckOut => 'check-out';

  @override
  String get attCliBranchNotFound =>
      'Location details not found. Please check the code.';

  @override
  String attCliBranchCoordsMissing(String branch) {
    return 'The coordinates for $branch are incomplete in the system. Please tell the admin.';
  }

  @override
  String get attCliSameBranchSameDay =>
      'You can\'t check in at the same location twice in one day';

  @override
  String get attCliCheckInFailed => 'Check-in failed. Please try again.';

  @override
  String get attCliCheckOutFailed => 'Check-out failed. Please try again.';

  @override
  String get attCliCheckInUnexpected =>
      'An unexpected error occurred during check-in.';

  @override
  String get attCliCheckOutUnexpected =>
      'An unexpected error occurred during check-out.';

  @override
  String get attCliRecordNotFound => 'Attendance record not found.';

  @override
  String get attCliTimeout => 'The server took too long to respond.';

  @override
  String get attCliNoInternet => 'No internet connection (offline mode)';

  @override
  String get attCliLoadHistoryFailed => 'Couldn\'t load attendance history.';

  @override
  String get attCliOtherBranch => 'another location';

  @override
  String get hrAttFromYesterdayLine => 'Yesterday';

  @override
  String hrAttFromYesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String get hrAttExcuseAbsence => 'Absence excuse';

  @override
  String get hrAttLeaveApproved => 'Approved leave';

  @override
  String get hrAttCheckOutNotRecorded => 'Check-out not recorded';

  @override
  String hrAttDurationHm(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String hrAttDurationH(int hours) {
    return '${hours}h';
  }

  @override
  String hrAttDurationM(int minutes) {
    return '${minutes}m';
  }

  @override
  String get hrAttNoCheckOut => 'No check-out';

  @override
  String hrAttDurationHours(int hours) {
    return '${hours}h';
  }

  @override
  String hrAttDurationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String hrAttLoadError(String error) {
    return 'Couldn\'t load the data: $error';
  }

  @override
  String get hrAttReasonFakeGpsApp => 'Location spoofing app used (Fake GPS)';

  @override
  String get hrAttReasonMockLocation =>
      'Location spoofing detected (Mock Location / Fake GPS)';

  @override
  String get hrAttReasonVpn => 'Suspicious VPN/Proxy connection detected';

  @override
  String hrAttReasonFarAway(String distance) {
    return 'Checked in very far from the branch ($distance m)';
  }

  @override
  String hrAttReasonOutsideRadius(String distance, int radius) {
    return 'Checked in outside the branch zone ($distance m, allowed: $radius m)';
  }

  @override
  String get hrAttReasonUnauthorizedDevice =>
      'Sign-in attempt from a phone that is not bound';

  @override
  String hrAttReasonGeofenceBreach(String distance) {
    return 'Confirmed exit from the branch zone during the shift ($distance m)';
  }

  @override
  String get hrAttReasonOutsideGeofence =>
      'Checked in outside the branch geofence';

  @override
  String hrAttReasonInsideClean(String distance) {
    return 'Inside the branch geofence ($distance m), no fraud alerts';
  }

  @override
  String get hrAttReasonClean => 'Clean, no fraud alerts';

  @override
  String get hrAttPickCompanyOrChain =>
      'Pick a company or a chain from the admin screen to see attendance.';

  @override
  String get hrAttViewerDenied =>
      'Your account has no permission to see this attendance.';

  @override
  String get hrAttViewerCheckFailed =>
      'Couldn\'t verify your account. Check the internet and try again.';

  @override
  String get hrAttAuditLoadError =>
      'Couldn\'t load the day\'s security alerts, so attendance is not shown. Try again.';

  @override
  String get hrAttLeavesLoadError =>
      'Couldn\'t load the approved leaves, so attendance is not shown. Try again.';

  @override
  String hrAttRefreshError(String error) {
    return 'Couldn\'t refresh attendance data: $error';
  }

  @override
  String get hrAttNoRecordsToExport => 'No records to export.';

  @override
  String get hrAttDailyCsvHeader =>
      'Delegate name,Phone number,Date,Check-in time,Check-out time,Net working hours,Branch,Integrity score (%),Digital integrity status,Fake GPS check,VPN check,Geofence status,Estimated distance (m),Attendance status,Device info,Device UUID';

  @override
  String get hrAttNotRecorded => 'Not recorded';

  @override
  String get hrAttNotCheckedOut => 'Not checked out';

  @override
  String get hrAttIntegrityTrusted => 'Fully trusted';

  @override
  String get hrAttIntegrityWarning => 'Suspicious security alert';

  @override
  String get hrAttIntegrityViolation => 'Serious security violation';

  @override
  String get hrAttFakeGpsDetected => 'Fake GPS detected';

  @override
  String get hrAttClean => 'Clean';

  @override
  String get hrAttVpnDetected => 'VPN detected';

  @override
  String get hrAttNotAvailable => 'Not available';

  @override
  String get hrAttInsideZone => 'Inside zone';

  @override
  String get hrAttOutsideZone => 'Outside zone';

  @override
  String hrAttMetersShort(String distance) {
    return '$distance m';
  }

  @override
  String get hrAttAbsent => 'Absent';

  @override
  String get hrAttPresentNow => 'Present now';

  @override
  String get hrAttDeparted => 'Checked out';

  @override
  String hrAttOnLeaveType(String type) {
    return 'Leave ($type)';
  }

  @override
  String hrAttDailyShareText(String company, String date) {
    return '$company attendance report ($date)';
  }

  @override
  String get hrAttDailyExported => 'Daily attendance sheet exported';

  @override
  String hrAttDailyExportFailed(String error) {
    return 'Couldn\'t export the daily report: $error';
  }

  @override
  String get hrAttMonthlyPreparing =>
      'Preparing the company\'s monthly report...';

  @override
  String get hrAttMonthlyCsvHeader =>
      'Delegate name,Phone number,Job title,Month,Days attended,Approx. days absent,Total working hours,Average daily hours,Approved check-ins inside zone,Out-of-zone violations,Missed check-outs';

  @override
  String get hrAttDelegatePromoter => 'Delegate / Promoter';

  @override
  String hrAttMonthlyShareText(String company, String month) {
    return '$company monthly summary report ($month)';
  }

  @override
  String get hrAttMonthlyExported => 'Monthly summary report exported';

  @override
  String hrAttMonthlyExportFailed(String error) {
    return 'Couldn\'t export the monthly report: $error';
  }

  @override
  String hrAttBadgeViolation(int score) {
    return '$score% violation';
  }

  @override
  String hrAttBadgeViolationTooltip(int score, String reason) {
    return 'Serious security violation ($score%): $reason. Tap for the security check details';
  }

  @override
  String hrAttBadgeWarning(int score) {
    return '$score% alert';
  }

  @override
  String hrAttBadgeWarningTooltip(int score, String reason) {
    return 'Suspicious security alert ($score%): $reason. Tap for the security check details';
  }

  @override
  String get hrAttOutsideSafeZone => 'Outside the safe zone';

  @override
  String get hrAttBadgeTrusted => '100% trusted';

  @override
  String get hrAttBadgeTrustedTooltip =>
      'Fully trusted (100%): no fraud alerts and checked in within 50 m. Tap for the security check details';

  @override
  String get hrAttTrustViolationTitle =>
      'Serious security violation (Fake GPS)';

  @override
  String get hrAttTrustViolationSubtitle =>
      'An attempt to tamper with or spoof the location was detected';

  @override
  String get hrAttTrustWarningTitle => 'Security alert (suspicious record)';

  @override
  String get hrAttTrustWarningSubtitle =>
      'Suspicious signs or a check-in outside the safe zone were detected';

  @override
  String get hrAttTrustTrustedTitle => '100% trusted';

  @override
  String get hrAttTrustTrustedSubtitle =>
      'Clean attendance record, fully inside the approved geofence';

  @override
  String get hrAttTrustDialogTitle => 'Digital integrity and anti-fraud score';

  @override
  String hrAttDelegateName(String name) {
    return 'Delegate: $name';
  }

  @override
  String get hrAttSecurityCheckDetails => 'Security check details at check-in';

  @override
  String get hrAttFakeGpsAppsTitle => 'Location spoofing apps (Fake GPS)';

  @override
  String get hrAttFakeGpsDetectedWarn => 'Fake GPS / Mock Location detected ⚠️';

  @override
  String get hrAttFakeGpsClean => 'Clean: no location spoofing detected ✅';

  @override
  String get hrAttVpnTitle => 'Anonymizers and proxies (VPN)';

  @override
  String get hrAttVpnDetectedWarn => 'VPN / Proxy use detected ⚠️';

  @override
  String get hrAttVpnClean => 'Clean: direct local connection, no VPN ✅';

  @override
  String get hrAttDistanceTitle => 'Distance from the pharmacy / branch';

  @override
  String hrAttDistanceMetersWithZone(String distance, String zone) {
    return '$distance m ($zone)';
  }

  @override
  String get hrAttPreciseZone => 'Precise zone < 50 m';

  @override
  String get hrAttOutsidePreciseZone => 'Outside the precise zone';

  @override
  String get hrAttNotAvailableF => 'Not available';

  @override
  String hrAttTargetBranchSubtitle(String branch) {
    return 'Target branch: $branch';
  }

  @override
  String get hrAttDeviceUuidTitle => 'Device info and UUID';

  @override
  String get hrAttUnknown => 'Unknown';

  @override
  String get hrAttNotRegistered => 'Not registered';

  @override
  String get hrAttNetworkTitle => 'Network and IP address';

  @override
  String get hrAttLocalConnection => 'Approved local connection';

  @override
  String hrAttIsp(String isp) {
    return 'ISP: $isp';
  }

  @override
  String get hrAttExactCheckInTime => 'Exact check-in time';

  @override
  String get hrAttNoCheckIn => 'No check-in';

  @override
  String get hrAttAntiFraudCenter => 'Anti-fraud center';

  @override
  String get hrAttGeoInsideTitle => 'Inside the approved geofence ✅';

  @override
  String hrAttGeoInsideBody(String distance, int radius) {
    return 'The delegate checked in $distance m from the branch point, inside the allowed zone ($radius m).';
  }

  @override
  String get hrAttGeoOutsideTitle => 'Outside the set geofence ⚠️';

  @override
  String hrAttGeoOutsideBody(String distance, int radius) {
    return 'The delegate checked in $distance m from the branch, beyond the set zone ($radius m).';
  }

  @override
  String get hrAttGeoCoordsTitle => 'Location coordinates recorded 📍';

  @override
  String get hrAttGeoCoordsBody =>
      'GPS coordinates were recorded, but no matching branch coordinates were found to compare the distance.';

  @override
  String get hrAttGeoNoCoordsTitle => 'No location coordinates recorded';

  @override
  String get hrAttGeoNoCoordsCheckedIn =>
      'The delegate checked in, but no GPS coordinates were available at check-in.';

  @override
  String get hrAttGeoNotCheckedIn =>
      'The delegate hasn\'t checked in today yet.';

  @override
  String get hrAttGeoDialogTitle => 'Geofence and location check';

  @override
  String get hrAttGeoDetails => 'Location and geofence details';

  @override
  String get hrAttTargetBranch => 'Target branch';

  @override
  String hrAttBranchCoords(String lat, String lng, int radius) {
    return 'Branch coordinates: $lat, $lng\nApproved radius: $radius m';
  }

  @override
  String get hrAttNoBranchCoords => 'No saved coordinates found for the branch';

  @override
  String get hrAttDelegateLocationTitle => 'Delegate location at check-in';

  @override
  String hrAttDistanceFromBranch(String distance) {
    return 'Calculated distance from the branch: $distance m';
  }

  @override
  String get hrAttCheckInTimeTitle => 'Check-in time';

  @override
  String get hrAttDeviceInfo => 'Device info';

  @override
  String hrAttDeviceId(String id) {
    return 'Device ID: $id';
  }

  @override
  String get hrAttWalkingRoute => 'Directions to the branch';

  @override
  String get hrAttViewOnGoogleMaps => 'View on Google Maps';

  @override
  String get hrAttTotal => 'Total';

  @override
  String get hrAttNotAttended => 'Absent';

  @override
  String get hrAttSecurityViolations => 'Security violations';

  @override
  String get hrAttLeaves => 'Leaves';

  @override
  String get hrAttViolations => 'Violations';

  @override
  String get hrAttNoMatchingRecords =>
      'No attendance records match your search on this day';

  @override
  String get hrAttPickAnotherDate => 'Tap to pick another date';

  @override
  String get hrAttSearchHint => 'Search by delegate name, phone or branch...';

  @override
  String get hrAttAllChains => 'All chains';

  @override
  String get hrAttFilterByChain => 'Filter by chain';

  @override
  String get hrAttAllBranches => 'All branches';

  @override
  String get hrAttViewTable => 'Table';

  @override
  String get hrAttViewCards => 'Cards';

  @override
  String get hrAttCheckedOutAuto => 'Checked out (auto)';

  @override
  String get hrAttCheckedOutToday => 'Checked out today';

  @override
  String get hrAttStatusNoCheckIn => 'Not checked in';

  @override
  String get hrAttAutoClosedTooltip =>
      'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded';

  @override
  String hrAttAutoClosedTooltipWithTime(String time) {
    return 'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded ($time)';
  }

  @override
  String get hrAttAutoCloseBadge => 'Auto-closed (11.5h)';

  @override
  String get hrAttNetHoursLabel => 'Net hours: ';

  @override
  String hrAttCardGeoInside(String distance) {
    return 'Geofence OK (inside the branch: $distance m)';
  }

  @override
  String hrAttCardGeoOutside(String distance) {
    return 'Alert: $distance m outside the branch';
  }

  @override
  String get hrAttCheckInCoordsRecorded => 'Check-in coordinates recorded';

  @override
  String get hrAttShowCoordsOnMap => 'Show coordinates on the map';

  @override
  String get hrAttCallDelegate => 'Call delegate';

  @override
  String get hrAttWhatsAppMessage => 'Message on WhatsApp';

  @override
  String get hrAttMonthlyLog => 'Monthly and detailed log';

  @override
  String get hrAttColStatus => 'Status';

  @override
  String get hrAttColTimes => 'Check in • Check out • Hours';

  @override
  String get hrAttColGeofence => 'Geofence';

  @override
  String get hrAttColActions => 'Actions';

  @override
  String get hrAttGeoDetailsTooltip => 'Click for geofence details and the map';

  @override
  String hrAttInsideZoneDist(String distance) {
    return 'Inside zone ($distance m)';
  }

  @override
  String hrAttOutsideZoneDist(String distance) {
    return 'Outside zone ($distance m)';
  }

  @override
  String get hrAttLocationRecorded => 'Location recorded 📍';

  @override
  String get hrAttPhoneCall => 'Phone call';

  @override
  String get hrAttWhatsAppChat => 'WhatsApp chat';

  @override
  String hrAttCheckInTimeTooltip(String time) {
    return 'Check-in time: $time';
  }

  @override
  String hrAttCheckOutTimeTooltip(String time) {
    return 'Check-out time: $time';
  }

  @override
  String get hrAttNoCheckOutYet => 'No check-out yet';

  @override
  String get hrAttAutoBadge => 'Auto (11.5h)';

  @override
  String hrAttNetWorkingHours(String duration) {
    return 'Net working hours: $duration';
  }

  @override
  String hrAttTotalWorkingHours(String duration) {
    return 'Total working hours: $duration';
  }

  @override
  String get hrAttExportOptions => 'Excel export options';

  @override
  String get hrAttDailySheet => 'Daily sheet';

  @override
  String get hrAttMonthlyReport => 'Monthly report';

  @override
  String get hrAttScreenTitle => 'Attendance log';

  @override
  String get hrAttAdjustmentsLogTooltip => 'Attendance adjustments log';

  @override
  String get hrAttManualTitle => 'Add manual attendance';

  @override
  String get hrAttManualSave => 'Add attendance';

  @override
  String get hrAttManualDay => 'Day';

  @override
  String get hrAttManualCheckIn => 'Check-in time';

  @override
  String get hrAttManualCheckOut => 'Check-out time';

  @override
  String get hrAttManualNoBranch => 'No branch';

  @override
  String get hrAttManualNotes => 'Note (optional)';

  @override
  String get hrAttManualPickTime => 'Pick a time';

  @override
  String get hrAttManualHint =>
      'Times are in the company\'s local time. The session counts as normal attendance in payroll and shows a «Manual» tag with the reason. If the delegate already has attendance on this day, edit that session instead of adding a new one. Manual attendance for today stops the delegate from checking in again at the same branch today.';

  @override
  String get hrAttManualNeedDate => 'Pick the day';

  @override
  String get hrAttManualNeedTimes => 'Pick the check-in and check-out times';

  @override
  String get hrAttManualOutBeforeIn =>
      'Check-out time must be after check-in time';

  @override
  String get hrAttManualFuture =>
      'You can\'t add attendance for a time that hasn\'t come yet';

  @override
  String get hrAttManualNeedReason => 'Pick a reason';

  @override
  String get hrAttManualAdded => 'Manual attendance added';

  @override
  String get hrAttManualFailed => 'Couldn\'t add attendance. Try again.';

  @override
  String get hrAttManualLabel => 'Manual';

  @override
  String get hrAttManualReasonNewDevice => 'New device awaiting approval';

  @override
  String get hrAttManualReasonAppProblem => 'App or phone problem';

  @override
  String get hrAttManualReasonOffsite => 'Assigned work outside the branch';

  @override
  String get hrAttManualReasonOther => 'Other reason';

  @override
  String get hrAttManualAddedByHr => 'Attendance added manually by HR';

  @override
  String hrAttManualAddedByHrReason(String reason) {
    return 'Attendance added by HR: $reason';
  }

  @override
  String get hrDetailMissingCheckOut => 'Check-out not recorded';

  @override
  String get hrDetailWorkingNow => 'Working now';

  @override
  String get hrDetailNotRecorded => 'Not recorded';

  @override
  String hrDetailDurationHm(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String hrDetailDurationHours(int hours) {
    return '${hours}h';
  }

  @override
  String hrDetailDurationMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String hrDetailDiffHours(int hours) {
    return '${hours}h ';
  }

  @override
  String get hrDetailDelegateNotFound => 'Delegate not found';

  @override
  String get hrDetailDelegateNotFoundMessage =>
      'There is no delegate with this link in your company.';

  @override
  String get hrDetailIssueDeviceUntrusted =>
      'The phone clock is not trusted (the phone restarted or its clock changed)';

  @override
  String get hrDetailIssueNoCapturedTime =>
      'The phone did not send the record time';

  @override
  String get hrDetailIssueInFuture => 'The phone time was in the future';

  @override
  String get hrDetailIssueTooOld =>
      'The record arrived more than 24 hours later';

  @override
  String get hrDetailIssueBeforeLastSync =>
      'The phone time is older than its last sync';

  @override
  String get hrDetailIssueBeforeLastSession =>
      'The record time is before an earlier record';

  @override
  String get hrDetailBasisAdjusted => 'the time used was';

  @override
  String get hrDetailBasis => 'the time used is';

  @override
  String hrDetailOfflineTrustedLine(String what, String basis) {
    return '$what: recorded on the phone offline and sent later; $basis the time recorded on the phone.';
  }

  @override
  String hrDetailOfflineUntrustedLine(
    String what,
    String reason,
    String basis,
  ) {
    return '$what: recorded on the phone offline and the phone time is not confirmed$reason; $basis the time it reached the server.';
  }

  @override
  String hrDetailOfflineReason(String why) {
    return ' (reason: $why)';
  }

  @override
  String get hrDetailCheckInWord => 'Check-in';

  @override
  String get hrDetailCheckOutWord => 'Check-out';

  @override
  String get hrDetailOfflineAdjusted =>
      'HR then changed the time; the time used now is the HR change.';

  @override
  String get hrDetailOfflineCanEdit => 'You can edit the time.';

  @override
  String get hrDetailQrNoneOnQrBranch =>
      'The record has no QR scan, and the branch has a QR.';

  @override
  String get hrDetailQrNoneOfflineQrMode =>
      'Recorded offline without a QR scan, and this chain checks in by QR.';

  @override
  String get hrDetailQrSignedStale =>
      'Recorded offline with a QR scanned before the branch got a new code.';

  @override
  String get hrDetailQrOldOffline => 'Recorded offline with an old QR code.';

  @override
  String get hrDetailQrInvalidOffline =>
      'Recorded offline with a QR code that is not valid for this branch.';

  @override
  String get hrDetailQrUnknown => 'Unknown QR value.';

  @override
  String get hrDetailOfflineBoth => 'Offline check-in and check-out';

  @override
  String get hrDetailOfflineIn => 'Offline check-in';

  @override
  String get hrDetailOfflineOut => 'Offline check-out';

  @override
  String hrDetailTimeUnconfirmed(String what) {
    return '$what (time not confirmed)';
  }

  @override
  String hrDetailMetersSuffix(int meters) {
    return ' ($meters m)';
  }

  @override
  String hrDetailOutsideCheckOut(String meters) {
    return 'Check-out outside the branch$meters';
  }

  @override
  String get hrDetailOutsideCheckOutTooltip =>
      'The server found the check-out location farther from the branch than its range + 50 m';

  @override
  String get hrDetailQrReview => 'QR to review';

  @override
  String get hrDetailErrPermission =>
      'You do not have permission to view this delegate\'s attendance.';

  @override
  String get hrDetailErrNetwork =>
      'Could not reach the server. Check your internet connection and try again.';

  @override
  String get hrDetailErrGeneric =>
      'Something went wrong while loading the attendance. Please try again.';

  @override
  String hrDetailTotalHours(int hours, int minutes) {
    return '$hours hours $minutes minutes';
  }

  @override
  String hrDetailAvgPerDay(String avg) {
    return '$avg hours/day';
  }

  @override
  String hrDetailTotalHoursShort(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String hrDetailAvgPerDayShort(String avg) {
    return '$avg h/day';
  }

  @override
  String get hrDetailNoRecordsToExport =>
      'No attendance records to export this month';

  @override
  String hrDetailCsvFileName(String name, String month) {
    return 'attendance_report_${name}_$month.csv';
  }

  @override
  String get hrDetailCsvTitle => 'Detailed attendance report';

  @override
  String get hrDetailCsvDelegate => 'Delegate:';

  @override
  String get hrDetailCsvPhone => 'Phone:';

  @override
  String get hrDetailCsvNationalId => 'National ID:';

  @override
  String get hrDetailCsvMonth => 'Month:';

  @override
  String get hrDetailCsvPresentDays => 'Present days:';

  @override
  String get hrDetailCsvTotalHours => 'Total work hours:';

  @override
  String get hrDetailCsvAvgHours => 'Average daily work hours:';

  @override
  String get hrDetailCsvHeader =>
      'Date,Day,Branch,Check-in time,Check-out time,Work hours,Status,Device used,Distance from branch';

  @override
  String hrDetailAutoClosedSuffix(String time) {
    return '$time (auto-closed)';
  }

  @override
  String get hrDetailNoCheckOut => 'No check-out';

  @override
  String get hrDetailStatusCompletedAuto => 'Completed (auto)';

  @override
  String get hrDetailStatusCompleted => 'Completed';

  @override
  String get hrDetailStatusPresentNow => 'Present now';

  @override
  String get hrDetailStatusIncomplete => 'Incomplete';

  @override
  String hrDetailDistance(int meters, String zone) {
    return '$meters m ($zone)';
  }

  @override
  String get hrDetailInsideRange => 'Inside range';

  @override
  String get hrDetailOutsideRange => 'Outside range';

  @override
  String hrDetailCsvShareText(String name, String month) {
    return 'Attendance report for $name, $month';
  }

  @override
  String hrDetailExportSuccess(String fileName) {
    return 'Monthly report exported: $fileName';
  }

  @override
  String get hrDetailAdjustSuccess =>
      'Session time updated and logged in the audit log.';

  @override
  String get hrDetailLoadErrorTitle => 'Could not load the attendance';

  @override
  String get hrDetailTitleWide => 'Detailed attendance history';

  @override
  String get hrDetailTitleNarrow => 'Delegate attendance';

  @override
  String get hrDetailAdminEditsLog => 'Admin edits log';

  @override
  String get hrDetailExportCsvTooltip => 'Export monthly report (CSV)';

  @override
  String get hrDetailAttendanceEdits => 'Attendance edits';

  @override
  String get hrDetailExportMonthly => 'Export monthly report';

  @override
  String get hrDetailCallDelegate => 'Call the delegate';

  @override
  String get hrDetailWhatsApp => 'Message on WhatsApp';

  @override
  String get hrDetailRoleDelegatePromoter => 'Delegate / Promoter';

  @override
  String get hrDetailKpiPresentDays => 'Present days';

  @override
  String hrDetailDaysCount(int count) {
    return '$count days';
  }

  @override
  String get hrDetailKpiThisMonth => 'This month';

  @override
  String get hrDetailKpiCheckOuts => 'Check-outs';

  @override
  String hrDetailTimesCount(int count) {
    return '$count times';
  }

  @override
  String get hrDetailKpiCompletedSessions => 'Completed sessions';

  @override
  String get hrDetailKpiTotalHours => 'Total hours';

  @override
  String get hrDetailKpiActualWork => 'Actual work time';

  @override
  String get hrDetailKpiAvgHours => 'Average hours';

  @override
  String get hrDetailKpiPerWorkDay => 'Per work day';

  @override
  String get hrDetailKpiVisitedBranches => 'Visited branches';

  @override
  String hrDetailBranchesCount(int count) {
    return '$count branches';
  }

  @override
  String get hrDetailNoBranches => 'No branches';

  @override
  String hrDetailVisitedBranchesCount(int count) {
    return 'Visited branches ($count)';
  }

  @override
  String hrDetailAllBranchesCount(int count) {
    return 'All branches ($count)';
  }

  @override
  String hrDetailNoRecordsForMonth(String month) {
    return 'No attendance records for this delegate in $month';
  }

  @override
  String get hrDetailNoRecordsHint =>
      'Use the buttons above to move to earlier or later months.';

  @override
  String get hrDetailEditSessionTime => 'Edit session time';

  @override
  String get hrDetailViewSessionDetails => 'View session details';

  @override
  String get hrDetailCheckOutAuto => 'Check-out (auto)';

  @override
  String get hrDetailWorkDuration => 'Work duration';

  @override
  String get hrDetailColDateDay => 'Date and day';

  @override
  String get hrDetailColStatus => 'Status';

  @override
  String get hrDetailColActions => 'Actions';

  @override
  String get hrDetailAutoClosedTooltip =>
      'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded';

  @override
  String get hrDetailAutoBadge => 'Auto (11.5h)';

  @override
  String get hrDetailStatusMissingZero => 'Check-out not recorded (zero hours)';

  @override
  String get hrDetailStatusCheckedOut => 'Checked out';

  @override
  String get hrDetailStatusIncompleteNoCheckOut => 'Incomplete - no check-out';

  @override
  String get hrDetailAdjustedByAdmin => 'Adjusted by admin';

  @override
  String get hrDetailReasonForgot => 'Delegate forgot to check out';

  @override
  String get hrDetailReasonPhone =>
      'Delegate\'s phone failed or ran out of battery';

  @override
  String get hrDetailReasonTech =>
      'Technical problem in the delegate\'s app or connection';

  @override
  String get hrDetailReasonDirective =>
      'Management directive to extend or change the work period';

  @override
  String get hrDetailReasonPriorPermission =>
      'Prior permission approved by the field supervisor';

  @override
  String get hrDetailReasonCorrection =>
      'Check-in time correction (approved early/late arrival)';

  @override
  String get hrDetailReasonOther => 'Other (please explain in the admin notes)';

  @override
  String get hrDetailAm => 'AM';

  @override
  String get hrDetailPm => 'PM';

  @override
  String get hrDetailNoTimeChange =>
      'You did not change the check-in or check-out time.';

  @override
  String get hrDetailNotesRequiredForOther =>
      'Please write the admin notes when you choose Other.';

  @override
  String hrDetailSaveError(String error) {
    return 'Could not save the change: $error';
  }

  @override
  String get hrDetailNoDurationChange => 'No change in duration';

  @override
  String get hrDetailEditDialogTitle => 'Edit attendance session time';

  @override
  String get hrDetailBranchPrefix => 'Branch: ';

  @override
  String get hrDetailSetTimes => 'Set times';

  @override
  String get hrDetailWithoutCheckOut => 'No check-out';

  @override
  String get hrDetailCheckInTime => 'Check-in time';

  @override
  String get hrDetailCheckOutTime => 'Check-out time';

  @override
  String get hrDetailTapToEdit => 'Tap to edit';

  @override
  String get hrDetailEnableFromSwitch => 'Turn on with the switch';

  @override
  String get hrDetailCheckOutBeforeCheckIn =>
      'Warning: check-out time must be after check-in time!';

  @override
  String get hrDetailNewDuration => 'New duration: ';

  @override
  String hrDetailDiffFromPrevious(String diff, String previous) {
    return 'Difference: $diff (before: $previous)';
  }

  @override
  String get hrDetailReasonLabel =>
      'Admin reason for the change (required for audit):';

  @override
  String get hrDetailSelectReason => 'Choose the reason for the change';

  @override
  String get hrDetailNotesLabel => 'Additional notes (optional):';

  @override
  String get hrDetailNotesHint =>
      'Enter any admin details to record in the audit log...';

  @override
  String get hrDetailSaving => 'Saving...';

  @override
  String get hrDetailSaveEdit => 'Save change';

  @override
  String get hrDetailNoCheckOutRecorded => 'No check-out recorded';

  @override
  String get hrDetailSessionDetailsTitle => 'Attendance session details';

  @override
  String get hrDetailAutoClosedTitle =>
      'Check-out closed automatically (11.5-hour rule)';

  @override
  String get hrDetailAutoClosedBody =>
      'The session was closed automatically when the shift length (11.5 hours) ended without a manual check-out by the delegate.';

  @override
  String get hrDetailAdjustedTitle => 'This session was adjusted by admin';

  @override
  String hrDetailAdjustedBy(String name) {
    return 'By: $name';
  }

  @override
  String get hrDetailHrManagement => 'HR management';

  @override
  String hrDetailAdjustReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String hrDetailAdjustDate(String date) {
    return 'Changed on: $date';
  }

  @override
  String get hrDetailExactCheckInTime => 'Exact check-in time';

  @override
  String get hrDetailCheckInCoords => 'Check-in coordinates';

  @override
  String get hrDetailCheckInDevice => 'Check-in device';

  @override
  String get hrDetailExactCheckOutTime => 'Exact check-out time';

  @override
  String get hrDetailCheckOutCoords => 'Check-out coordinates';

  @override
  String get hrDetailCheckOutDevice => 'Check-out device';

  @override
  String get hrDetailTotalWorkDuration => 'Total work duration';

  @override
  String get hrDetailDistanceFromBranch => 'Distance from branch';

  @override
  String hrDetailDistanceMetersValue(int meters, String zone) {
    return '$meters meters ($zone)';
  }

  @override
  String get hrDetailInsideGeofence => 'Inside the geofence';

  @override
  String get hrDetailOutsideGeofence => 'Outside the geofence';

  @override
  String get hrDetailEditTime => 'Edit time';

  @override
  String get hrLeaveBalanceSheetTitle => 'Delegates\' annual leave balance';

  @override
  String get hrLeaveBalanceSheetSubtitle =>
      'Turn the annual leave balance (21 days) on or off for new delegates and probation';

  @override
  String get hrLeaveNoDelegates => 'No delegates registered in the company';

  @override
  String hrLeaveAnnualEnabled(int days) {
    return 'Annual balance on ($days days)';
  }

  @override
  String get hrLeaveWeeklyOnly => 'Weekly days off only (probation)';

  @override
  String hrLeaveSaveFailed(String error) {
    return 'Couldn\'t save the change: $error';
  }

  @override
  String get hrLeaveManageBalances => 'Manage balances';

  @override
  String get hrLeaveManageTooltip => 'Manage delegates\' leaves and balances';

  @override
  String get hrLeaveTitle => 'Leaves';

  @override
  String get hrLeaveRecord => 'Record';

  @override
  String get hrLeaveKpiTotal => 'Total requests';

  @override
  String get hrLeaveKpiTotalSub => 'Recorded requests';

  @override
  String get hrLeaveKpiPendingSub => 'Need management action';

  @override
  String get hrLeaveKpiApproved => 'Approved leaves';

  @override
  String get hrLeaveKpiApprovedSub => 'Accepted leaves';

  @override
  String get hrLeaveKpiRejected => 'Rejected requests';

  @override
  String get hrLeaveKpiRejectedSub => 'Leave rejected';

  @override
  String get hrLeaveSearchHint => 'Search by delegate name, phone or excuse...';

  @override
  String hrLeaveTabPending(int count) {
    return 'Pending ($count)';
  }

  @override
  String hrLeaveTabApproved(int count) {
    return 'Approved ($count)';
  }

  @override
  String hrLeaveTabRejected(int count) {
    return 'Rejected ($count)';
  }

  @override
  String hrLeaveTabAll(int count) {
    return 'All ($count)';
  }

  @override
  String get hrLeaveRecordLeave => 'Record leave';

  @override
  String get hrLeaveNoSearchResults => 'No results match your search';

  @override
  String get hrLeaveEmptyTab => 'No leave requests in this tab';

  @override
  String hrLeaveTimeRange(String date, String from, String to) {
    return '$date ($from to $to)';
  }

  @override
  String hrLeaveDateHours(String date, String hours) {
    return '$date ($hours h)';
  }

  @override
  String hrLeaveDateRange(String from, String to) {
    return '$from to $to';
  }

  @override
  String get hrLeaveStatusApproved => 'Approved';

  @override
  String get hrLeaveExcuseAbsence => 'Absence excuse';

  @override
  String hrLeaveHours(String hours) {
    return '$hours h';
  }

  @override
  String hrLeaveDays(int days) {
    return '$days days';
  }

  @override
  String hrLeaveReasonLine(String reason) {
    return 'Reason: $reason';
  }

  @override
  String hrLeaveRejectReasonLine(String reason) {
    return 'Rejection reason: $reason';
  }

  @override
  String get hrLeaveViewAttachment => 'View attachment (report / document)';

  @override
  String get hrLeaveApprove => 'Approve leave';

  @override
  String get hrLeaveCreateTitle => 'Record new leave / absence excuse';

  @override
  String get hrLeaveDelegateLabel => 'Delegate:';

  @override
  String get hrLeaveTypeLabel => 'Request type:';

  @override
  String get hrLeavePeriodDays => 'Period (days):';

  @override
  String hrLeaveDurationDay(int days) {
    return 'Duration: $days day';
  }

  @override
  String hrLeaveDurationDays(int days) {
    return 'Duration: $days days';
  }

  @override
  String get hrLeaveFromDate => 'From';

  @override
  String get hrLeaveToDate => 'To';

  @override
  String get hrLeaveReasonLabel => 'Reason:';

  @override
  String get hrLeaveReasonHint => 'Write the reason briefly...';

  @override
  String get hrLeaveRecordedApproved => 'Leave recorded and approved';

  @override
  String get hrLeaveSaveApprove => 'Save and approve';

  @override
  String hrLeaveOverlapBlocked(String label, String from, String to) {
    return 'Can\'t approve: an approved $label already exists for this delegate from $from to $to.';
  }

  @override
  String get hrLeaveOverlapTitle => 'Another request covers the same days';

  @override
  String hrLeaveOverlapPending(String label, String from, String to) {
    return 'A pending $label request exists for this delegate from $from to $to. Approve anyway?';
  }

  @override
  String hrLeaveApprovedSnack(String name) {
    return 'Leave request for \"$name\" approved';
  }

  @override
  String hrLeaveApproveFailed(String error) {
    return 'Couldn\'t approve the leave: $error';
  }

  @override
  String get hrLeaveRejectTitle => 'Reject leave / excuse request';

  @override
  String hrLeaveRejectConfirm(String name) {
    return 'Reject the request of \"$name\"?';
  }

  @override
  String hrLeaveRejectedSnack(String name) {
    return 'Leave request of \"$name\" rejected';
  }

  @override
  String hrLeaveRejectFailed(String error) {
    return 'Couldn\'t reject the request: $error';
  }

  @override
  String get hrLeaveAttachmentTitle => 'Request attachment';

  @override
  String get hrLeaveAttachmentLoadFailed =>
      'Couldn\'t load the attachment image';

  @override
  String get hrLeaveAdjNoChange => 'No change';

  @override
  String hrLeaveAdjDiffHm(String sign, int hours, int minutes) {
    return '$sign${hours}h ${minutes}m';
  }

  @override
  String hrLeaveAdjDiffH(String sign, int hours) {
    return '$sign${hours}h';
  }

  @override
  String hrLeaveAdjDiffM(String sign, int minutes) {
    return '$sign${minutes}m';
  }

  @override
  String get hrLeaveAdjErrPermission =>
      'You don\'t have permission to view the adjustments log.';

  @override
  String get hrLeaveAdjErrNetwork =>
      'Couldn\'t reach the server. Check your internet connection and try again.';

  @override
  String get hrLeaveAdjErrGeneric =>
      'Something went wrong while loading the adjustments log. Please try again.';

  @override
  String get hrLeaveAdjNoExport => 'No adjustment records to export';

  @override
  String hrLeaveAdjCsvFileName(String date) {
    return 'attendance_adjustments_log_$date.csv';
  }

  @override
  String get hrLeaveAdjCsvTitle => 'Administrative attendance adjustments log';

  @override
  String get hrLeaveAdjCsvCompany => 'Company:';

  @override
  String get hrLeaveAdjCsvExportDate => 'Export date:';

  @override
  String get hrLeaveAdjCsvTotal => 'Total exported records:';

  @override
  String get hrLeaveAdjCsvHeader =>
      'Date,Delegate name,Phone,Branch,Original check-in,Adjusted check-in,Original check-out,Adjusted check-out,Hours difference,Adjustment reason,Notes,Performed by,Adjusted at';

  @override
  String get hrLeaveAdjNotRecorded => 'Not recorded';

  @override
  String hrLeaveAdjExported(String fileName) {
    return '$fileName exported';
  }

  @override
  String get hrLeaveAdjTitle => 'Attendance adjustments log';

  @override
  String get hrLeaveAdjSubtitleFallback =>
      'Administrative oversight and compliance';

  @override
  String get hrLeaveAdjLoadFailed => 'Couldn\'t load the adjustments log';

  @override
  String get hrLeaveAdjKpiTotal => 'Total adjustments';

  @override
  String hrLeaveAdjKpiTotalValue(int count) {
    return '$count records';
  }

  @override
  String get hrLeaveAdjKpiTotalSub => 'Recorded in the system';

  @override
  String get hrLeaveAdjKpiMonth => 'This month\'s adjustments';

  @override
  String hrLeaveAdjKpiMonthValue(int count) {
    return '$count adjustments';
  }

  @override
  String get hrLeaveAdjKpiToday => 'Today\'s adjustments';

  @override
  String hrLeaveAdjKpiTodayValue(int count) {
    return '$count today';
  }

  @override
  String get hrLeaveAdjKpiDelegates => 'Adjusted delegates';

  @override
  String hrLeaveAdjKpiDelegatesValue(int count) {
    return '$count delegates';
  }

  @override
  String get hrLeaveAdjKpiDelegatesSub => 'Affected by adjustments';

  @override
  String get hrLeaveAdjPeriodWeek => 'Week';

  @override
  String get hrLeaveAdjPeriodMonth => 'Month';

  @override
  String get hrLeaveAdjSearchHint => 'Search by delegate name or phone...';

  @override
  String get hrLeaveAdjClearSearch => 'Clear search';

  @override
  String hrLeaveAdjDelegateChip(String name) {
    return 'Delegate: $name';
  }

  @override
  String get hrLeaveAdjSelectedDelegate => 'Selected delegate';

  @override
  String get hrLeaveAdjShowAllDelegates => 'Show all delegates';

  @override
  String get hrLeaveAdjAllReasons => 'All reasons';

  @override
  String get hrLeaveAdjFilterByReason => 'Filter by reason';

  @override
  String hrLeaveAdjCount(int count) {
    return 'Count: $count';
  }

  @override
  String get hrLeaveAdjExportCsv => 'Export CSV file';

  @override
  String get hrLeaveAdjColDelegateBranch => 'Delegate & branch';

  @override
  String get hrLeaveAdjColSessionDate => 'Session date';

  @override
  String get hrLeaveAdjCheckInTime => 'Check-in time';

  @override
  String get hrLeaveAdjCheckOutTime => 'Check-out time';

  @override
  String get hrLeaveAdjColHoursDiff => 'Hours difference';

  @override
  String get hrLeaveAdjReason => 'Adjustment reason';

  @override
  String get hrLeaveAdjPerformedBy => 'Performed by';

  @override
  String get hrLeaveAdjViewDetails => 'View full adjustment details';

  @override
  String get hrLeaveAdjNewCheckIn => 'Adjusted check-in';

  @override
  String get hrLeaveAdjNewCheckOut => 'Adjusted check-out';

  @override
  String get hrLeaveAdjEmptyTitle => 'No administrative adjustments recorded';

  @override
  String get hrLeaveAdjEmptyBody =>
      'All attendance sessions were recorded automatically with no manual change, or no results match the selected filters.';

  @override
  String get hrLeaveAdjDetailsTitle => 'Administrative adjustment details';

  @override
  String get hrLeaveAdjSessionDate => 'Attendance session date';

  @override
  String hrLeaveAdjOrigToNew(String original, String updated) {
    return 'Original: $original ➔ New: $updated';
  }

  @override
  String get hrLeaveAdjWorkDiff => 'Work duration difference';

  @override
  String get hrLeaveAdjNotes => 'Administrative notes';

  @override
  String get hrLeaveAdjRecordedAt => 'Recorded at';

  @override
  String hrPayLoadError(String error) {
    return 'Error calculating payroll: $error';
  }

  @override
  String get hrPayCsvHeader =>
      'Delegate name,Phone number,Job title,Attendance days,Paid leave days,Unpaid leave,Absence days,Actual work hours,Target hours,Base salary (EGP),Hourly rate (EGP),Actual earnings (EGP),Absence/shortfall deduction (EGP),Penalty deductions (EGP),Net payout (EGP)';

  @override
  String get hrPayPositionDelegatePromoter => 'Delegate / Promoter';

  @override
  String hrPayExportShareText(String company, String month) {
    return 'Payroll sheet for $company ($month)';
  }

  @override
  String get hrPayExportSuccess => 'Payroll sheet exported successfully';

  @override
  String hrPayExportFailed(String error) {
    return 'Failed to export payroll: $error';
  }

  @override
  String get hrPayPolicySaved =>
      'Payroll policy saved and applied to all delegates';

  @override
  String hrPayPolicySaveFailed(String error) {
    return 'Failed to save payroll policy: $error';
  }

  @override
  String hrPayDelegateSalaryUpdated(String name) {
    return 'Salary settings updated for $name';
  }

  @override
  String hrPaySalarySaveFailed(String error) {
    return 'Failed to save salary changes: $error';
  }

  @override
  String get hrPayTitle => 'Monthly payroll';

  @override
  String get hrPayPolicyTooltip => 'Company payroll rules and policy';

  @override
  String get hrPayExportTooltip => 'Export payroll to Excel';

  @override
  String get hrPayRecalculateTooltip => 'Recalculate and refresh';

  @override
  String get hrPayRulesButton => 'Payroll rules';

  @override
  String get hrPayExportExcel => 'Export Excel';

  @override
  String get hrPayTotalPayroll => 'Total payroll';

  @override
  String hrPayWorkedHoursSubtitle(int hours, int minutes) {
    return '${hours}h ${minutes}m worked';
  }

  @override
  String get hrPayPenaltyDeductions => 'Penalty deductions';

  @override
  String hrPayAbsenceDeductionSubtitle(String amount) {
    return 'Absence deduction: $amount';
  }

  @override
  String get hrPayNetPayable => 'Net payable';

  @override
  String hrPayForDelegatesCount(int count) {
    return 'For $count delegates and promoters';
  }

  @override
  String get hrPaySearchHintEllipsis => 'Search by delegate name or phone...';

  @override
  String get hrPaySearchHint => 'Search by delegate name or phone';

  @override
  String get hrPayColLeaves => 'Leave';

  @override
  String get hrPayColAbsence => 'Absence';

  @override
  String get hrPayColWorkHours => 'Work hours';

  @override
  String get hrPayColBaseHourly => 'Base / hourly';

  @override
  String get hrPayColEarned => 'Earned';

  @override
  String get hrPayColTotalDeductions => 'Total deductions';

  @override
  String get hrPayColNetPayout => 'Net payout';

  @override
  String get hrPayColAction => 'Action';

  @override
  String hrPayDaysCount(int count) {
    return '$count days';
  }

  @override
  String hrPayOfTargetHours(String hours) {
    return 'of ${hours}h required';
  }

  @override
  String hrPayHourlyRateValue(String rate) {
    return '$rate EGP/h';
  }

  @override
  String hrPayAbsenceShort(String amount) {
    return 'Absence: $amount';
  }

  @override
  String hrPayPenaltyShort(String amount) {
    return ' | Penalty: $amount';
  }

  @override
  String hrPayPenaltiesShort(String amount) {
    return ' | Penalties: $amount';
  }

  @override
  String get hrPayEditDelegateSalaryTooltip => 'Edit delegate salary and hours';

  @override
  String get hrPayColBase => 'Base';

  @override
  String get hrPayColDeductions => 'Deductions';

  @override
  String get hrPayColNet => 'Net';

  @override
  String get hrPayClearSearch => 'Clear search';

  @override
  String get hrPayDelegatesCount => 'Delegates';

  @override
  String get hrPayTotalEarned => 'Total earned';

  @override
  String get hrPayActions => 'Actions';

  @override
  String get hrPayEditSalary => 'Edit salary';

  @override
  String get hrPayViewDetails => 'View details';

  @override
  String get hrPayNoDataForMonth => 'No payroll data for this month.';

  @override
  String get hrPayNoSearchResults => 'No results match your search.';

  @override
  String get hrPayDateMonth => 'Date / month';

  @override
  String get hrPayCurrentShort => 'Current';

  @override
  String get hrPayPickMonthTooltip => 'Tap to pick another month';

  @override
  String get hrPayPolicyTitle => 'Payroll rules and policy';

  @override
  String get hrPayPolicySubtitle => 'Set the company\'s shift and hour rules';

  @override
  String get hrPayCalcMethodLabel => 'Payroll calculation method:';

  @override
  String get hrPayModeMonthlyLabel =>
      'Monthly base salary minus absence and hour shortfall';

  @override
  String get hrPayModeMonthlyDesc =>
      'A fixed base salary is set, minus the equivalent of absence hours or the shortfall against each employee\'s set shift hours';

  @override
  String get hrPayModeHourlyOption =>
      'Pay by hours worked (work hours × hourly rate)';

  @override
  String get hrPayModeHourlyLabel =>
      'Dynamic pay by hours worked (work hours × hourly rate)';

  @override
  String get hrPayModeHourlyDesc =>
      'The delegate is paid directly for every hour worked, plus approved official leave';

  @override
  String get hrPayModeMonthlyShort => 'Monthly with deductions';

  @override
  String get hrPayModeHourlyShort => 'By hours worked';

  @override
  String get hrPayDailyShiftHours => 'Daily shift hours';

  @override
  String get hrPayHoursSuffix => 'hours';

  @override
  String get hrPayMonthlyWorkingDays => 'Official working days per month';

  @override
  String get hrPayDaysSuffix => 'days';

  @override
  String get hrPayDefaultBaseSalary => 'Default base salary';

  @override
  String get hrPayCurrencySuffix => 'EGP';

  @override
  String get hrPayCustomHourlyRateOptional => 'Custom hourly rate (optional)';

  @override
  String get hrPayPerHourSuffix => 'EGP/h';

  @override
  String get hrPayEffectiveHourlyRateLabel => 'Effective hourly rate:';

  @override
  String hrPayRatePerHour(String rate) {
    return '$rate EGP / hour';
  }

  @override
  String hrPayFullShiftWage(String hours) {
    return 'Full shift wage ($hours hours):';
  }

  @override
  String hrPayRatePerDay(String rate) {
    return '$rate EGP / day';
  }

  @override
  String get hrPayMonthlyTargetHoursLabel => 'Target hours for the month:';

  @override
  String hrPayWorkHoursValue(String hours) {
    return '$hours work hours';
  }

  @override
  String get hrPayDelegateSalaryTitle =>
      'Edit the delegate\'s salary and shift hours';

  @override
  String get hrPayDelegateBaseSalary => 'Delegate base salary';

  @override
  String get hrPayCustomHourlyRate => 'Custom hourly rate';

  @override
  String get hrPayDelegateModeLabel => 'Calculation method for this delegate:';

  @override
  String get hrPayWeeklyDayOff => 'Weekly day off:';

  @override
  String get hrPayDayOffFixed => 'Fixed day';

  @override
  String get hrPayDayOffFlexible => 'Any day';

  @override
  String get hrPayDayOffWeekday => 'Day off';

  @override
  String get hrPayDayOffFlexibleHint =>
      'The first day missed each week is the day off. Any other missed day that week is an absence. The week runs from Saturday to Friday.';

  @override
  String get hrPayResultingHourlyRate => 'Resulting hourly rate:';

  @override
  String hrPayRatePerHourCompact(String rate) {
    return '$rate EGP/hour';
  }

  @override
  String get hrPayClose => 'Close';

  @override
  String get hrPayCalcRuleSection => 'Calculation rule and shift hours';

  @override
  String get hrPayCalcMethodShort => 'Calculation method:';

  @override
  String get hrPayDailyShiftHoursColon => 'Daily shift hours:';

  @override
  String hrPayHoursPerDay(String hours) {
    return '$hours hours / day';
  }

  @override
  String get hrPayMonthlyBaseSalaryColon => 'Monthly base salary:';

  @override
  String get hrPayApprovedHourlyRateColon => 'Approved hourly rate:';

  @override
  String get hrPayFullDayWageColon => 'Full working day wage:';

  @override
  String get hrPayAttendanceSection => 'Attendance and work hours this month';

  @override
  String get hrPayElapsedWorkingDays => 'Working days elapsed this month:';

  @override
  String get hrPayActualAttendanceDays => 'Actual attendance days:';

  @override
  String get hrPayPaidLeaveColon => 'Approved leave (paid):';

  @override
  String hrPayDaysWithAmount(int days, String amount) {
    return '$days days ($amount EGP)';
  }

  @override
  String get hrPayUnpaidLeaveColon =>
      'Unpaid leave (sick / emergency / unpaid):';

  @override
  String get hrPayAbsenceDaysColon => 'Absence days:';

  @override
  String get hrPayPayableDaysColon => 'Payable days:';

  @override
  String get hrPayTotalWorkHoursColon => 'Total actual work hours:';

  @override
  String hrPayHoursWithAmount(String hours, String amount) {
    return '$hours ($amount EGP)';
  }

  @override
  String hrPayAbsenceDeductionDetail(
    String unpaidPart,
    int days,
    String rate,
    String amount,
  ) {
    return 'Deduction for absence days$unpaidPart ($days days × $rate EGP): $amount';
  }

  @override
  String get hrPayAndUnpaidLeave => ' and unpaid leave';

  @override
  String hrPayPenaltiesSection(int count) {
    return 'Penalties and deductions ($count)';
  }

  @override
  String get hrPayNoPenalties =>
      'No penalties recorded for this delegate this month';

  @override
  String get hrPayPenaltyFallback => 'Penalty';

  @override
  String hrPayPayableForDays(int days) {
    return 'Payable for $days working days (after deductions and penalties)';
  }

  @override
  String hrPayHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String get hrShellOverviewSubtitle => 'Today\'s attendance and chains';

  @override
  String get hrShellProfileSubtitle => 'Account details';

  @override
  String get hrShellSubscriptionsTitle =>
      'Delegate subscription and approval requests';

  @override
  String get hrShellSubscriptionsSubtitle =>
      'Approve delegate sign-ups and subscriptions';

  @override
  String get hrShellSectionStaff => 'Staff and subscriptions';

  @override
  String get hrShellRenewalTitle => 'Delegate renewal';

  @override
  String get hrShellRenewalSubtitle => 'Renew company delegate subscriptions';

  @override
  String get hrShellAttendanceTitle => 'Attendance log';

  @override
  String get hrShellAttendanceWebTitle => 'Attendance';

  @override
  String get hrShellAttendanceSubtitle =>
      'Track company delegates\' check-ins and check-outs';

  @override
  String get hrShellSectionField => 'Attendance and field';

  @override
  String get hrShellDelegatesTitle => 'Company delegates';

  @override
  String get hrShellDelegatesSubtitle => 'Company delegate directory';

  @override
  String get hrShellLiveMap => 'Live map';

  @override
  String get hrShellTrackingSubtitle => 'Real-time field locations';

  @override
  String get hrShellPhotosTitle => 'Photos and field visits';

  @override
  String get hrShellPhotosSubtitle => 'Visit photos and photo permissions';

  @override
  String get hrShellAdjustmentsTitle => 'Attendance edits log';

  @override
  String get hrShellAdjustmentsWebTitle => 'Attendance edits';

  @override
  String get hrShellAdjustmentsSubtitle => 'Manual edits to check-ins';

  @override
  String get hrShellLeavesTitle => 'Leave and excuse requests';

  @override
  String get hrShellLeavesWebTitle => 'Leave requests';

  @override
  String get hrShellLeavesSubtitle => 'Approve leaves and excuses';

  @override
  String get hrShellSectionRequests => 'Requests and finance';

  @override
  String get hrShellPayrollTitle => 'Payroll and commissions';

  @override
  String get hrShellPayrollWebTitle => 'Payroll';

  @override
  String get hrShellPayrollSubtitle => 'Payslips and allowances';

  @override
  String get hrShellFraudTitle => 'Security audit and anti-fraud';

  @override
  String get hrShellFraudWebTitle => 'Security audit';

  @override
  String get hrShellFraudSubtitle => 'Location and device tampering attempts';

  @override
  String get hrShellSectionControl => 'Oversight and tools';

  @override
  String get hrShellDevicesTitle => 'Device unlink and link requests';

  @override
  String get hrShellDevicesWebTitle => 'Device unlinks';

  @override
  String get hrShellDevicesSubtitle => 'Delegate phone change requests';

  @override
  String get hrShellBranchReportsTitle => 'Branch location reports';

  @override
  String get hrShellBranchReportsWebTitle => 'Branch locations';

  @override
  String get hrShellBranchReportsSubtitle =>
      'Delegate reports of a wrong branch location';

  @override
  String get hrShellTasksSubtitle => 'Delegate tasks and follow-up';

  @override
  String get hrShellPenaltyCatalogTitle => 'Penalty and sanction rules';

  @override
  String get hrShellPenaltyCatalogWebTitle => 'Penalty rules';

  @override
  String get hrShellPenaltyCatalogSubtitle => 'Approved sanctions list';

  @override
  String get hrShellPenaltiesTitle => 'Penalties and violations';

  @override
  String get hrShellPenaltiesWebTitle => 'Penalties';

  @override
  String get hrShellPenaltiesSubtitle => 'Issue and track penalties';

  @override
  String get hrShellSettingsSubtitle => 'Account settings';

  @override
  String get hrShellPortalTitle => 'HR Portal';

  @override
  String get hrShellNavMap => 'Map';

  @override
  String get hrShellNavRequests => 'Requests';

  @override
  String get hrShellNavMore => 'More';

  @override
  String get hrShellRefreshData => 'Refresh data';

  @override
  String get hrShellTopAttendanceTitle => 'Attendance dashboard';

  @override
  String get hrShellTopTrackingTitle => 'Live map and tracking';

  @override
  String get hrShellTopDevicesTitle => 'Device unlink requests';

  @override
  String get hrShellTopLeavesTitle => 'Leaves and permissions';

  @override
  String get hrShellTopPayrollTitle => 'Monthly payroll';

  @override
  String get hrShellTopFraudTitle => 'Oversight and anti-fraud';

  @override
  String get hrShellTopPhotosTitle => 'Photos and field coverage';

  @override
  String get hrShellTopDelegatesTitle => 'Company staff and delegate directory';

  @override
  String hrShellTopAttendanceSubtitle(String company) {
    return 'Live, automated attendance tracking for $company delegates';
  }

  @override
  String get hrShellTopTrackingSubtitle =>
      'Real-time field locations and visit routes';

  @override
  String get hrShellTopDevicesSubtitle =>
      'Review smart device unlink and link requests to keep accounts secure';

  @override
  String get hrShellTopLeavesSubtitle =>
      'Manage and approve excuses, leaves and field absences';

  @override
  String get hrShellTopPayrollSubtitle =>
      'Calculate and review monthly hours and payroll';

  @override
  String get hrShellTopFraudSubtitle =>
      'Audit geo check-ins and VPN or Mock GPS use';

  @override
  String get hrShellTopPhotosSubtitle =>
      'Archive and audit of visit photos, shelves and photo permissions';

  @override
  String hrShellTopDelegatesSubtitle(String company) {
    return '$company delegates and promoters registered in the system';
  }

  @override
  String get hrShellTopAdjustmentsSubtitle =>
      'Archive and audit of all admin edits to attendance times and working hours';

  @override
  String get hrShellLive => 'Live';

  @override
  String get hrShellLightMode => 'Light mode';

  @override
  String get hrShellDarkMode => 'Dark mode';

  @override
  String get hrShellSideSectionOperations => 'Operations and field';

  @override
  String get hrShellSidePhotos => 'Photos and field';

  @override
  String get hrShellSideSectionStaff => 'Staff management';

  @override
  String get hrShellSideDevices => 'Device unlink requests';

  @override
  String get hrShellSideSectionFinance => 'Finance and requests';

  @override
  String get hrShellSideLeaves => 'Leaves and excuses';

  @override
  String get hrShellSidePayroll => 'Payroll runs';

  @override
  String get hrShellSideSectionCompliance => 'Oversight and compliance';

  @override
  String get hrShellSideFraud => 'Fraud log';

  @override
  String get hrShellCollapseSidebar => 'Collapse sidebar';

  @override
  String get hrShellExpandSidebar => 'Expand sidebar';

  @override
  String get hrShellHrOfficer => 'HR officer';

  @override
  String get hrShellMoreTitle => 'More sections and services';

  @override
  String get hrShellMoreSubtitle =>
      'Choose a section to continue and manage operations';

  @override
  String get hrShellMorePayrollSubtitle =>
      'Monthly statements, allowances, advances and bonuses';

  @override
  String get hrShellMoreDevicesSubtitle =>
      'Approve and review delegates\' locked phone change requests';

  @override
  String get hrShellMoreFraudSubtitle =>
      'Detect location spoofing, root and emulator attempts';

  @override
  String get hrShellMorePhotosSubtitle =>
      'Gallery of attendance and visit proof photos and branch records';

  @override
  String get hrShellMoreAdjustmentsSubtitle =>
      'Review and audit approved manual edits to check-ins';

  @override
  String hrShellCloseNamed(String title) {
    return 'Close $title';
  }

  @override
  String get hrShellTimeAm => 'AM';

  @override
  String get hrShellTimePm => 'PM';

  @override
  String get hrShellTodayAttendance => 'Today\'s attendance';

  @override
  String get hrShellFullAttendanceLog => 'Full attendance log';

  @override
  String get hrShellAttended => 'Checked in';

  @override
  String hrShellOfTotal(int total) {
    return 'of $total';
  }

  @override
  String get hrShellNotCheckedInYet => 'Not checked in yet';

  @override
  String get hrShellAbsent => 'Absent';

  @override
  String get hrShellStillCheckedIn => 'Not checked out yet';

  @override
  String get hrShellCheckedOut => 'Checked out';

  @override
  String get hrShellFilterByChain => 'Filter by chain';

  @override
  String get hrShellSearchNameOrCode => 'Search by name or code';

  @override
  String get hrShellClearSearch => 'Clear search';

  @override
  String get hrShellChainAndBranch => 'Chain and branch';

  @override
  String get hrShellPreviousPage => 'Previous page';

  @override
  String get hrShellNextPage => 'Next page';

  @override
  String hrShellPageRange(int start, int end, int total) {
    return '$start–$end of $total';
  }

  @override
  String get hrShellShowLess => 'Show less';

  @override
  String hrShellShowAllPresent(int count) {
    return 'Show all checked in ($count)';
  }

  @override
  String get hrShellNoCheckInsToday => 'No one has checked in today yet';

  @override
  String get hrShellViewDelegates => 'View delegates';

  @override
  String get hrShellTodayAttendanceLoadFailed =>
      'Couldn\'t load today\'s attendance';

  @override
  String hrShellErrorCode(String code) {
    return 'Error code: $code';
  }

  @override
  String get hrShellNoFilterMatches => 'No results match the filter or search';

  @override
  String get hrShellChainsTitle => 'Your delegates\' chains';

  @override
  String get hrShellAddChain => 'Add chain';

  @override
  String hrShellPendingRequests(int count) {
    return 'Requests under review ($count)';
  }

  @override
  String hrShellMoreRequests(int count) {
    return '+$count more requests';
  }

  @override
  String get hrShellNoChainsYet => 'No chains linked to your delegates yet';

  @override
  String get hrShellAddFirstChain => 'Add your first chain';

  @override
  String get hrShellExclusiveBadge => 'Exclusive for companies';

  @override
  String hrShellExclusiveFreeUntil(String date) {
    return 'Free until $date';
  }

  @override
  String get hrShellExclusiveTitle =>
      'Track your delegates across all chains from one place';

  @override
  String hrShellExclusiveBodyFree(String date) {
    return 'You can now add delegates to other chains and organizations and track their check-ins, check-outs and photo uploads completely free until $date, with no subscription fees.';
  }

  @override
  String get hrShellExclusiveBody =>
      'Your company can now add and track attendance of its delegates at branches of retail chains and other organizations, with unified, real-time field discipline reports.';

  @override
  String get hrShellHowToLink => 'How linking works';

  @override
  String get hrShellDutiesGuide => 'Tasks and responsibilities guide';

  @override
  String hrShellChainRequestSent(int count) {
    return 'Request sent to add $count chains to the company. Once approved, their branches appear for all active, paid delegates.';
  }

  @override
  String hrShellAbsentToday(int count) {
    return 'Absent today ($count)';
  }

  @override
  String get hrShellCloseNotifications => 'Close notifications';

  @override
  String get hrShellNoUnreadNotifications => 'No unread notifications';

  @override
  String get hrShellShowOlder => 'Show older';

  @override
  String get hrShellUnread => 'Unread';

  @override
  String get hrShellOlder => 'Older';

  @override
  String hrShellMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String hrShellHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String get hrTabsNationalIdCopied => 'National ID copied';

  @override
  String get hrTabsPhoneCopied => 'Phone number copied';

  @override
  String hrTabsLinkedToChains(int count) {
    return 'Linked to $count chains';
  }

  @override
  String hrTabsChainsList(String names) {
    return 'Chains: $names';
  }

  @override
  String get hrTabsListSeparator => ', ';

  @override
  String get hrTabsDelegateActions => 'Delegate actions';

  @override
  String get hrTabsViewProfile => 'View profile';

  @override
  String get hrTabsAttendanceLog => 'Check-in & check-out log';

  @override
  String get hrTabsLeaveSystemAnnual => 'Leave system: Annual';

  @override
  String get hrTabsLeaveSystemWeekly => 'Leave system: Weekly';

  @override
  String get hrTabsManageLeaveSystem => 'Manage leave system';

  @override
  String hrTabsAnnualLeaveEnabledQuota(int quota) {
    return 'Annual leave balance enabled ($quota days)';
  }

  @override
  String get hrTabsWeeklyLeaveOnly => 'Weekly leave only';

  @override
  String get hrTabsAnnualLeaveNote =>
      'The delegate is permanent and can apply for regular leave deducted from their annual balance.';

  @override
  String get hrTabsWeeklyLeaveNote =>
      'The delegate is new or on probation and gets regular weekly leave only (one day a week, 4 days a month). The 21-day annual balance is not shown.';

  @override
  String get hrTabsEnableAnnualLeave => 'Enable annual leave';

  @override
  String get hrTabsAnnualLeaveSubtitleOn =>
      'Annual leave balance and regular requests available';

  @override
  String get hrTabsAnnualLeaveSubtitleOff =>
      'Limit the delegate to weekly leave only';

  @override
  String get hrTabsAnnualLeaveQuotaLabel =>
      'Total annual leave balance (days):';

  @override
  String get hrTabsDaysSuffix => 'days';

  @override
  String get hrTabsSaving => 'Saving...';

  @override
  String get hrTabsSaveChanges => 'Save changes';

  @override
  String hrTabsAnnualLeaveEnabledSnack(int quota) {
    return 'Annual leave balance enabled for the delegate ($quota days)';
  }

  @override
  String get hrTabsWeeklyLeaveSetSnack =>
      'The delegate is now on weekly leave only';

  @override
  String hrTabsSaveSettingsError(String error) {
    return 'Could not save the settings: $error';
  }

  @override
  String get hrTabsSearchHintLong =>
      'Search by name, phone number or national ID...';

  @override
  String hrTabsAllDelegatesCount(int count) {
    return 'All Delegates ($count)';
  }

  @override
  String hrTabsActiveCount(int count) {
    return 'Active ($count)';
  }

  @override
  String hrTabsSuspendedCount(int count) {
    return 'Suspended ($count)';
  }

  @override
  String get hrTabsSuspended => 'Suspended';

  @override
  String get hrTabsTable => 'Table';

  @override
  String get hrTabsCards => 'Cards';

  @override
  String get hrTabsRefreshList => 'Refresh list';

  @override
  String get hrTabsNoDelegatesMatchSearch =>
      'No registered delegates match the search';

  @override
  String get hrTabsSearchHint => 'Search by name, phone number or national ID';

  @override
  String get hrTabsClearSearch => 'Clear search';

  @override
  String get hrTabsNoDelegates => 'No delegates';

  @override
  String get hrTabsNoDelegatesMessage =>
      'Delegates will appear here once they are added.';

  @override
  String get hrTabsNoDelegatesMatchFilter =>
      'No delegates match the current search or filter.';

  @override
  String get hrTabsClearSearchAndFilter => 'Clear search and filter';

  @override
  String get hrTabsColDelegatePromoter => 'Delegate / Promoter';

  @override
  String get hrTabsColNationalIdPhone => 'National ID / Phone';

  @override
  String get hrTabsColStatus => 'Status';

  @override
  String get hrTabsColActions => 'Actions';

  @override
  String hrTabsAnnualQuotaChip(int quota) {
    return 'Annual ($quota days)';
  }

  @override
  String get hrTabsWeeklyOnly => 'Weekly only';

  @override
  String get hrTabsColCityGovernorate => 'City / Governorate';

  @override
  String get hrTabsColActionsProfile => 'Actions & profile';

  @override
  String get hrTabsDelegatePromoter => 'Delegate / Promoter';

  @override
  String get hrTabsCopyNationalId => 'Copy national ID';

  @override
  String get hrTabsCopyPhone => 'Copy phone number';

  @override
  String hrTabsAnnualQuotaShort(int quota) {
    return 'Annual ($quota days)';
  }

  @override
  String get hrTabsWeeklyOnlyTrial => 'Weekly only (probation)';

  @override
  String hrTabsCallPhone(String phone) {
    return 'Call ($phone)';
  }

  @override
  String hrTabsWhatsApp(String phone) {
    return 'Message on WhatsApp ($phone)';
  }

  @override
  String hrTabsAnnualLeaveOnTooltip(int quota) {
    return 'Annual leave: enabled ($quota days) - tap to edit';
  }

  @override
  String get hrTabsAnnualLeaveOffTooltip =>
      'Annual leave: not enabled (weekly only) - tap to enable';

  @override
  String get hrTabsAnnual => 'Annual';

  @override
  String get hrTabsWeekly => 'Weekly';

  @override
  String get hrTabsProfileAndDocuments => 'Profile and official documents';

  @override
  String get hrTabsProfile => 'Profile';

  @override
  String get hrTabsFieldPhotosAndVisits => 'Field Photos & Visits';

  @override
  String get hrTabsRefreshData => 'Refresh';

  @override
  String get hrTabsPhotoPermissionExists =>
      'This company already has an active or pending photo permission. You cannot submit a new request until the current permission ends.';

  @override
  String get hrTabsRequestPhotoPermission => 'Request photo permission';

  @override
  String get hrTabsConfirmDeletePhoto => 'Delete this photo?';

  @override
  String hrTabsDeletePhotoBody(String delegate, String branch) {
    return 'Are you sure you want to delete this photo sent by delegate \"$delegate\" at branch \"$branch\"?\n\nThe photo will be permanently deleted from the database and storage.';
  }

  @override
  String get hrTabsCancelPhotoRequestTitle => 'Cancel photo permission request';

  @override
  String get hrTabsCancelPhotoRequestBody =>
      'Are you sure you want to cancel this pending request?';

  @override
  String get hrTabsGoBack => 'Go back';

  @override
  String get hrTabsConfirmCancel => 'Confirm cancellation';

  @override
  String get hrTabsFieldPhotoPreview => 'Field photo preview';

  @override
  String get hrTabsBranchUnspecified => 'Branch not specified';

  @override
  String hrTabsNotes(String comment) {
    return 'Notes: $comment';
  }

  @override
  String get hrTabsPhotoSavedToPhone => 'Photo saved to the phone';

  @override
  String get hrTabsGrantPhotosAccess =>
      'Please allow photo access in Settings.';

  @override
  String hrTabsPhotoSaveFailed(String error) {
    return 'Could not save the photo: $error';
  }

  @override
  String get hrTabsSavingPhoto => 'Saving photo...';

  @override
  String get hrTabsSavedToPhone => 'Saved to phone';

  @override
  String get hrTabsFieldPhotos => 'Field photos';

  @override
  String get hrTabsPhotoPermissions => 'Photo permissions';

  @override
  String get hrTabsNoFieldPhotos => 'No field photos';

  @override
  String get hrTabsNoPhotosMatchFilter => 'No photos match the filter';

  @override
  String get hrTabsFieldPhotosEmptyMessage =>
      'Photos taken by delegates during visits will appear here.';

  @override
  String get hrTabsShowAll => 'Show all';

  @override
  String get hrTabsNoFieldPhotosYet => 'No field preview photos yet';

  @override
  String get hrTabsNoFieldPhotosMatchFilter =>
      'No field preview photos match the filter';

  @override
  String get hrTabsClearFiltersShowAll => 'Clear filters and show all';

  @override
  String get hrTabsMonthlyReport => 'Monthly report';

  @override
  String hrTabsAllCount(int count) {
    return 'All ($count)';
  }

  @override
  String hrTabsActivePluralCount(int count) {
    return 'Active ($count)';
  }

  @override
  String hrTabsPendingCount(int count) {
    return 'Pending ($count)';
  }

  @override
  String hrTabsExpiredCount(int count) {
    return 'Expired ($count)';
  }

  @override
  String get hrTabsAllBranches => 'All branches';

  @override
  String get hrTabsFilterByBranch => 'Filter by branch';

  @override
  String get hrTabsFilterByDelegate => 'Filter by delegate';

  @override
  String get hrTabsNoPhotoPermissions => 'No photo permissions';

  @override
  String get hrTabsNoPermissionsMatchFilter =>
      'No permissions match the filter';

  @override
  String get hrTabsPermissionsEmptyMessage =>
      'To request a new permission, use the «Request photo permission» button at the top of the page.';

  @override
  String hrTabsResultsShown(int shown, int total) {
    return 'Showing $shown of $total';
  }

  @override
  String get hrTabsClearFilters => 'Clear filters';

  @override
  String get hrTabsNoCompanyPermissions =>
      'The company has no photo permissions yet';

  @override
  String get hrTabsNoPermissionsMatchSelectedFilter =>
      'No permissions match the selected filter';

  @override
  String get hrTabsSendNewPhotoRequest => 'Send a new photo permission request';

  @override
  String get hrTabsPhotoPermission => 'Photo permission';

  @override
  String hrTabsAuthorizedPeriod(int days, String start, String end) {
    return 'Authorized period ($days days): from $start to $end';
  }

  @override
  String get hrTabsActiveAuthorized => 'Active and authorized';

  @override
  String get hrTabsExpired => 'Expired';

  @override
  String hrTabsDepartment(String department) {
    return 'Department: $department';
  }

  @override
  String hrTabsApprovedBranches(int count) {
    return 'Approved branches ($count):';
  }

  @override
  String hrTabsRequestedBranches(int count) {
    return 'Requested branches ($count):';
  }

  @override
  String get hrTabsCancelRequest => 'Cancel request';

  @override
  String get hrTabsViewPermissionPhotos => 'View this permission\'s photos';

  @override
  String get hrTabsAllCompanyBranches => 'All company branches';

  @override
  String get hrTabsShowLess => 'Show less';

  @override
  String hrTabsShowMoreBranches(int count) {
    return 'Show more ($count branches)';
  }

  @override
  String get hrTabsDepartmentToPhotograph => 'Department to photograph:';

  @override
  String get hrTabsPermissionDuration => 'Permission duration:';

  @override
  String get hrTabsOneMonth => 'One month (30 days)';

  @override
  String hrTabsStartDate(String date) {
    return 'Start date: $date';
  }

  @override
  String hrTabsEndDate(String date) {
    return 'End date: $date';
  }

  @override
  String get hrTabsBranchScope => 'Branch scope:';

  @override
  String get hrTabsPermissionAppliesAllBranches =>
      'The photo permission will apply automatically to all approved company branches.';

  @override
  String get hrTabsChainsLoadError =>
      'Could not load the chains right now. Check your connection and try again.';

  @override
  String get hrTabsChainsSubmitError =>
      'Could not send the request right now. Please try again.';

  @override
  String get hrTabsAddCompanyChains => 'Add chains to the company';

  @override
  String get hrTabsChainJoinRequest => 'Chain join request';

  @override
  String get hrTabsLoadingChains => 'Loading chains…';

  @override
  String hrTabsRegisteredInChains(int count) {
    return 'Registered in $count chains';
  }

  @override
  String get hrTabsSearchChainName => 'Search by chain name';

  @override
  String get hrTabsCompanyChains => 'Company chains';

  @override
  String get hrTabsCompanyAlreadyJoined =>
      'The company is already registered in these.';

  @override
  String get hrTabsNoJoinedChains => 'No registered chains yet.';

  @override
  String get hrTabsNoResultsDot => 'No results.';

  @override
  String get hrTabsJoined => 'Registered';

  @override
  String get hrTabsOtherChains => 'Other chains (need approval)';

  @override
  String get hrTabsOtherChainsSubtitle =>
      'The company is registered after the chain admin approves.';

  @override
  String hrTabsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get hrTabsDeselectAll => 'Deselect all';

  @override
  String get hrTabsAllChainsJoined =>
      'The company is registered in all available chains.';

  @override
  String get hrTabsNoChainsMatchSearch => 'No chains match the search';

  @override
  String get hrTabsRequestUnderReview => 'Request under review';

  @override
  String get hrTabsPendingCheckFailed =>
      'Could not check earlier requests right now. You can still send; the admin will review any duplicate request.';

  @override
  String get hrTabsChainApprovalNote =>
      'After approval, the chain\'s branches appear automatically for all the company\'s active, paid-up delegates. No extra fee per chain.';

  @override
  String get hrTabsSendingRequest => 'Sending request...';

  @override
  String hrTabsSendJoinRequest(int count) {
    return 'Send join request ($count)';
  }

  @override
  String get penSelectBranchesToPin =>
      'Select one or more branches in the branch picker to pin them as the default.';

  @override
  String get penBranchPinnedOne =>
      'Selected branch pinned as the default for the penalties log.';

  @override
  String penBranchPinnedMany(int count) {
    return '$count branches pinned as the default for the penalties log.';
  }

  @override
  String get penSelectViolationToPin =>
      'Choose a violation type from the list to pin it as the default.';

  @override
  String get penViolationPinRemoved => 'Default penalty type unpinned.';

  @override
  String penViolationPinned(String title) {
    return '\"$title\" pinned as the default for the penalties log.';
  }

  @override
  String get penSelectPenaltyType => 'Choose penalty type / item';

  @override
  String penShowingAllItems(int count) {
    return 'Showing all items ($count penalties)';
  }

  @override
  String penSelectedItem(String title) {
    return 'Selected item: $title';
  }

  @override
  String get penSearchViolationHint => 'Search by penalty or item name...';

  @override
  String penAllItemsCount(int count) {
    return 'All items ($count)';
  }

  @override
  String get penNoMatchingItems => 'No penalty items match your search';

  @override
  String get penPinned => 'Pinned';

  @override
  String penRecordedCount(int count) {
    return '$count recorded';
  }

  @override
  String get penNotRecorded => 'None recorded';

  @override
  String get penShowingAllBranchesLog => 'Showing all branches';

  @override
  String get penSearchBranchHint => 'Search by branch name...';

  @override
  String get penInDefault => 'In default';

  @override
  String get penConfirmDeleteTitle => 'Delete penalty?';

  @override
  String penConfirmDeleteBody(String title) {
    return 'Permanently delete the penalty \"$title\"?';
  }

  @override
  String get penMyPenalties => 'My penalties';

  @override
  String get penSettingsTooltip => 'Penalty settings';

  @override
  String get penRefreshData => 'Refresh data';

  @override
  String get penNewPenalty => 'New penalty';

  @override
  String get penPinnedDefaultBranches => 'Pinned default branches';

  @override
  String get penPinBranchesTooltip =>
      'Pin the selected branches as the default on open';

  @override
  String get penRefreshPenalties => 'Refresh penalties';

  @override
  String get penTypeAllItems => 'Penalty type: all items';

  @override
  String penItemLabel(String title) {
    return 'Item: $title';
  }

  @override
  String get penPinnedDefaultItem => 'Pinned default item';

  @override
  String get penUnpinDefaultItem => 'Unpin default item';

  @override
  String get penPinItemTooltip =>
      'Pin the selected item as the default when the log opens';

  @override
  String get penSearchHint => 'Search by delegate, company or penalty...';

  @override
  String get penStatusAll => 'Penalty status: all';

  @override
  String get penStatusPending => 'Penalty status: pending approval';

  @override
  String get penStatusIssued => 'Penalty status: approved and issued';

  @override
  String get penStatusDeducted => 'Penalty status: deducted';

  @override
  String get penStatusRejected => 'Penalty status: rejected / cancelled';

  @override
  String get penCount => 'Count';

  @override
  String get penAwaitingAction => 'Awaiting action';

  @override
  String get penNoMatchingPenalties => 'No penalties match the current filters';

  @override
  String get penNoMatchingHint =>
      'Try changing the selected branches or clearing the search to see more records';

  @override
  String get penRepeated => 'Repeated';

  @override
  String get penIncidentDetailsNotes => 'Incident details / notes:';

  @override
  String penAttachmentsCount(int count) {
    return 'Attachments ($count)';
  }

  @override
  String get penNoAttachments =>
      'No documents or photos attached to this penalty';

  @override
  String get penChangeStatus => 'Change penalty status';

  @override
  String penCallIssuer(String name) {
    return 'Call the issuer ($name)';
  }

  @override
  String get penEditPenalty => 'Edit penalty and documents';

  @override
  String get penDeletePenalty => 'Delete penalty';

  @override
  String get penRejectReasonTitle => 'Rejection reason';

  @override
  String get penRejectReasonHint => 'Enter the rejection reason...';

  @override
  String get penAttachReceipt => 'Attach a receipt / penalty document';

  @override
  String get penTakePhoto => 'Take a photo';

  @override
  String get penTakePhotoSubtitle => 'Photograph the receipt or incident now';

  @override
  String get penGallerySubtitle =>
      'Pick a photo or receipt saved on the device';

  @override
  String get penSelectCompanyError => 'Please choose the company';

  @override
  String get penSelectBranchError =>
      'Please choose the branch where the incident happened';

  @override
  String get penSelectViolationError =>
      'Please choose the violation from the official schedule';

  @override
  String get penNewPenaltyTitle => 'Record a new penalty';

  @override
  String get penTargetCompany => 'Company';

  @override
  String get penChooseCompanyHint => 'Choose a company...';

  @override
  String get penTargetDelegate => 'Delegate (optional)';

  @override
  String get penNoDelegateHint => 'No delegate (company only)';

  @override
  String get penNoDelegateOption =>
      'No delegate (the penalty applies to the whole company)';

  @override
  String get penIncidentBranch => 'Branch where the incident happened';

  @override
  String get penYourPinnedBranches => 'Your pinned branches';

  @override
  String get penChooseBranchHint => 'Choose a branch...';

  @override
  String get penChooseBranchError => 'Please choose the branch';

  @override
  String get penChooseViolation => 'Violation from the official schedule';

  @override
  String penChooseViolationHint(int count) {
    return 'Choose a violation from the schedule (1 - $count)...';
  }

  @override
  String get penConfidentialNotice =>
      'This penalty is confidential (visible only to 4 roles: super admin, technical support, company supervisor and the delegate concerned).';

  @override
  String get penRestrictConfidential => 'Mark as confidential (4 roles only)';

  @override
  String get penOccurrence => 'Occurrence';

  @override
  String get penFirstOccurrence => 'First time';

  @override
  String get penRepeatOccurrence => 'Repeated (second time)';

  @override
  String get penFineAmount => 'Penalty amount';

  @override
  String penCurrencyBySchedule(String currency) {
    return '$currency (set by the schedule)';
  }

  @override
  String get penChooseViolationForAmount =>
      'Choose the violation to set the amount';

  @override
  String get penInvalidAmount => 'Invalid amount';

  @override
  String get penIncidentDetails => 'Incident details';

  @override
  String get penEnterIncidentDetails => 'Please enter the incident details';

  @override
  String get penEvidence => 'Documents and evidence';

  @override
  String get penAddFiles => 'Add files';

  @override
  String penExistingDocs(int count) {
    return 'Saved documents ($count):';
  }

  @override
  String get penDocPreview => 'Document preview';

  @override
  String penNewFiles(int count) {
    return 'Newly added files ($count):';
  }

  @override
  String get penNoFilesYet => 'No photos or documents attached yet';

  @override
  String get penSavingChanges => 'Saving changes...';

  @override
  String get penRecording => 'Recording penalty...';

  @override
  String get penSaveChanges => 'Save changes';

  @override
  String get penRecordAndIssue => 'Record and issue penalty';

  @override
  String penChooseCompanyCount(int count) {
    return 'Choose a company ($count)';
  }

  @override
  String get penSearchCompanyHint => 'Search by company name...';

  @override
  String get penNoCompanyFound => 'No company found with this name';

  @override
  String penDisputeMine(String reason) {
    return 'You disputed this penalty: $reason. Waiting for management\'s reply; it won\'t be deducted until they reply.';
  }

  @override
  String penDisputeOther(String reason) {
    return 'The delegate disputed the penalty: $reason';
  }

  @override
  String penDisputeUpheldMine(String reason, String month) {
    return 'Your dispute was rejected. Reason: $reason. It will be deducted from the decision month\'s salary$month.';
  }

  @override
  String penDisputeUpheldOther(String reason, String month) {
    return 'Dispute rejected: $reason. It will be deducted in the decision month$month.';
  }

  @override
  String penDisputeCancelledMine(String reason) {
    return 'Your dispute was accepted and the penalty was cancelled. Reason: $reason';
  }

  @override
  String penDisputeCancelledOther(String reason) {
    return 'Dispute accepted and penalty cancelled: $reason';
  }

  @override
  String penDisputeUntil(String date) {
    return 'If you think this penalty is wrong, you can dispute it until $date.';
  }

  @override
  String get penAcknowledge => 'Acknowledge';

  @override
  String get penDisputeTitle => 'Dispute penalty';

  @override
  String get penDisputeHint => 'Explain why you think this penalty is wrong';

  @override
  String get penSendDispute => 'Send dispute';

  @override
  String get penDispute => 'Dispute';

  @override
  String get penUphold => 'Keep penalty';

  @override
  String get penUpholdHint =>
      'Reason for rejecting the dispute (sent to the delegate)';

  @override
  String get penRejectDispute => 'Reject dispute';

  @override
  String get penCancelPenalty => 'Cancel penalty';

  @override
  String get penCancelHint =>
      'Reason for accepting the dispute (sent to the delegate)';

  @override
  String get penSupFailed => 'Could not record the penalty.';

  @override
  String get penSupSessionExpired =>
      'Your session has expired. Sign out and sign in again.';

  @override
  String get penSupNoInternet =>
      'No internet connection. Check your connection and try again.';

  @override
  String get penSupUnsure =>
      'We\'re not sure the penalty was recorded. Check the delegate\'s penalties before recording it again.';

  @override
  String get penSupRecorded =>
      'Penalty recorded. It will be deducted from this month\'s salary.';

  @override
  String get penSupRetry =>
      'Could not record the penalty. Try again without closing the screen.';

  @override
  String penSupAddTitle(String name) {
    return 'Add penalty: $name';
  }

  @override
  String get penSupInfo =>
      'The penalty is recorded immediately and deducted from the current month\'s salary.';

  @override
  String get penSupCategory => 'Violation type';

  @override
  String get penSupReason => 'Penalty reason';

  @override
  String get penSupReasonRequired => 'Enter the penalty reason';

  @override
  String get penSupReasonTooLong => 'Reason is too long (max 120 characters)';

  @override
  String penSupAmount(String currency) {
    return 'Penalty amount ($currency)';
  }

  @override
  String get penSupAmountPositive => 'Enter an amount greater than zero';

  @override
  String penSupAmountMax(String max, String currency) {
    return 'Maximum amount is $max $currency';
  }

  @override
  String get penSupDetails => 'Details (optional)';

  @override
  String get penSupSubmit => 'Record penalty';

  @override
  String penNoIssuerPhone(String name) {
    return 'No phone number found for the issuer ($name)';
  }

  @override
  String get supervisorPaymentHistoryTitle => 'Payment history';

  @override
  String get payrollCurrencyAed => 'AED';

  @override
  String payrollAmount(String amount, String currency) {
    return '$amount $currency';
  }

  @override
  String payrollPerHour(String currency) {
    return '$currency/h';
  }

  @override
  String payrollHourlyRate(String rate, String currency) {
    return '$rate $currency/h';
  }

  @override
  String get ltJustNow => 'Just now';

  @override
  String ltMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String get ltTimeAm => 'AM';

  @override
  String get ltTimePm => 'PM';

  @override
  String get ltStatusSuspended => 'Suspended';

  @override
  String get ltStatusForgotSignature => 'Missed sign-out';

  @override
  String get ltStatusCheckedOut => 'Checked out';

  @override
  String get ltStatusOffline => 'Offline';

  @override
  String ltStatusGrace(int seconds) {
    return 'Grace (${seconds}s)';
  }

  @override
  String ltStatusOutsideBy(int meters) {
    return 'Outside (+$meters m)';
  }

  @override
  String ltStatusInsideAt(int meters) {
    return 'Inside ($meters m)';
  }

  @override
  String get ltPresent => 'Present';

  @override
  String get ltAvatarFallback => 'D';

  @override
  String get ltTrackingOn => 'Tracking on';

  @override
  String get ltStopped => 'Stopped';

  @override
  String get ltMoving => 'Moving';

  @override
  String get ltCallFailed => 'Couldn\'t start the phone call.';

  @override
  String get ltWhatsAppFailed => 'Couldn\'t open WhatsApp.';

  @override
  String get ltMapsFailed => 'Couldn\'t open the maps app.';

  @override
  String get ltCallFailedShort => 'Couldn\'t start the phone call';

  @override
  String get ltWhatsAppFailedShort => 'Couldn\'t open WhatsApp';

  @override
  String get ltMapsFailedShort => 'Couldn\'t open the maps app';

  @override
  String get ltNoPhone => 'No phone number';

  @override
  String get ltNoCoordinates => 'No location coordinates for this delegate';

  @override
  String ltPingCheckedOut(String name) {
    return '$name has checked out, so there is no tracking now.';
  }

  @override
  String ltPingNoTracking(String name) {
    return '$name hasn\'t started tracking today.';
  }

  @override
  String ltPingNotAllowed(String name) {
    return 'Can\'t request $name\'s location: tracking hasn\'t started today, or the delegate is outside your scope.';
  }

  @override
  String get ltPingNotConfirmed =>
      'The location request hasn\'t reached the server yet. It will be sent when the connection is back.';

  @override
  String get ltPingFailed => 'Couldn\'t send the location request. Try again.';

  @override
  String ltPingSent(String name) {
    return 'Location request sent to $name\'s phone. The location updates when the phone answers.';
  }

  @override
  String ltPingAnswered(String name) {
    return '$name\'s location is updated.';
  }

  @override
  String ltPingNoAnswer(String name) {
    return '$name\'s phone didn\'t answer. The app may be closed, tracking may be off on the phone, or the app version is old. The last real update is shown.';
  }

  @override
  String ltTrackingEnabledFor(String name) {
    return 'Field tracking turned on for $name';
  }

  @override
  String ltTrackingDisabledFor(String name) {
    return 'Field tracking turned off for $name';
  }

  @override
  String get ltToggleFailed =>
      'Couldn\'t update the delegate\'s tracking. Please try later.';

  @override
  String get ltTrackingNotAllowed =>
      'You aren\'t allowed to change tracking for this delegate.';

  @override
  String ltMockFlagCleared(String name) {
    return 'Fake location mark removed from $name';
  }

  @override
  String get ltMockFlagClearFailed => 'Couldn\'t remove the mark. Try again.';

  @override
  String get ltEnableAllTitle => 'Turn on tracking for all';

  @override
  String get ltDisableAllTitle => 'Stop tracking for all';

  @override
  String ltEnableAllConfirm(int count) {
    return 'Turn on live field tracking for all delegates present today ($count)?';
  }

  @override
  String ltDisableAllConfirm(int count) {
    return 'Stop field tracking for all present delegates ($count)?';
  }

  @override
  String get ltConfirmEnable => 'Turn on';

  @override
  String get ltConfirmDisable => 'Stop tracking';

  @override
  String ltBulkEnabled(int count) {
    return 'Field tracking turned on for $count delegates.';
  }

  @override
  String get ltBulkDisabled => 'Field tracking stopped for all delegates.';

  @override
  String get ltBulkFailed =>
      'Something went wrong with the bulk action. Try again.';

  @override
  String get ltShowList => 'Show list';

  @override
  String get ltShowLiveMap => 'Show live map';

  @override
  String get ltRefreshPresent => 'Refresh present delegates';

  @override
  String get ltRefreshPresentData => 'Refresh present delegates\' data';

  @override
  String get ltEmptyNoneTitle =>
      'No delegates checked in at the branches today';

  @override
  String get ltEmptyNoMatchTitle => 'No results match the current filters';

  @override
  String get ltEmptyNoneMessage =>
      'When a delegate checks in at a branch, they appear here so you can turn on live tracking.';

  @override
  String get ltEmptyNoMatchMessage =>
      'Try another name or change the selected filters.';

  @override
  String get ltSearchHint => 'Search by delegate, branch or phone...';

  @override
  String get ltFilterAllStatuses => 'All statuses';

  @override
  String get ltFilterTrackingActive => 'Tracking on';

  @override
  String get ltFilterInside => 'Inside zone';

  @override
  String get ltFilterOutside => 'Outside zone';

  @override
  String get ltFilterOfflineOrNotCheckedIn => 'Offline / not checked in';

  @override
  String ltLabelWithCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String get ltFilterByStatus => 'Filter by status';

  @override
  String get ltFilterByBranch => 'Filter by branch';

  @override
  String ltDisableAllCount(int count) {
    return 'Stop tracking for all ($count)';
  }

  @override
  String ltEnableAllCount(int count) {
    return 'Turn on tracking for all ($count)';
  }

  @override
  String get ltEmptyMapNoneTitle => 'No delegates present now';

  @override
  String get ltEmptyMapNoMatchTitle => 'No results match the current filter';

  @override
  String get ltEmptyMapNoMatchMessage =>
      'Change the search or filter to show delegates on the map.';

  @override
  String get ltEmptyMapNoBranches =>
      'Delegates appear on the map when they check in.';

  @override
  String get ltEmptyMapWithBranches =>
      'The company\'s branches are on the map. Delegates appear when they check in.';

  @override
  String ltDetailedList(int count) {
    return 'Detailed list ($count)';
  }

  @override
  String ltInsideZoneCount(int count) {
    return '$count inside zone';
  }

  @override
  String ltOutsideZoneCount(int count) {
    return '$count outside zone';
  }

  @override
  String ltInsideShortCount(int count) {
    return '$count inside';
  }

  @override
  String ltOutsideShortCount(int count) {
    return '$count outside';
  }

  @override
  String get ltStatTracking => 'Tracking';

  @override
  String get ltStatInside => 'Inside';

  @override
  String get ltLoadErrorTitle => 'Couldn\'t load live tracking';

  @override
  String get ltLoadErrorMessage =>
      'Something went wrong while loading delegates. Check the connection and try again.';

  @override
  String get ltStillLoadingTitle => 'Still loading delegates';

  @override
  String get ltStillLoadingMessage =>
      'The connection looks slow and no data has arrived from the server yet. Check the connection and try again.';

  @override
  String get ltMismatchLabel => 'Location mismatch';

  @override
  String get ltMismatchTooltip =>
      'The location status sent by the delegate\'s phone doesn\'t match the server\'s check against the branch location';

  @override
  String get ltMockDetected => 'Fake location app detected!';

  @override
  String get ltMockClearHint => 'Tap to remove the mark after review';

  @override
  String get ltMockClearTitle => 'Remove the fake location mark?';

  @override
  String ltMockClearBody(String name) {
    return 'Did you review $name\'s case? The mark goes away, and comes back if the app sees a fake location again.';
  }

  @override
  String get ltMockClearAction => 'Remove mark';

  @override
  String ltBatteryTooltip(String level) {
    return 'Battery level: $level';
  }

  @override
  String get ltNotAvailable => 'Not available';

  @override
  String get ltSpeedTooltip => 'Current speed';

  @override
  String ltSpeedKm(String speed) {
    return '$speed km';
  }

  @override
  String get ltMotionMoving => 'Motion: moving';

  @override
  String get ltMotionStopped => 'Motion: stopped';

  @override
  String ltLastSignalTooltip(String time) {
    return 'Last signal: $time';
  }

  @override
  String ltTrackingStale(String time) {
    return 'Tracking stopped • $time';
  }

  @override
  String ltTrackingStaleTooltip(String time) {
    return 'No signal from the delegate\'s phone since $time. If the app is in the background, tracking returns as soon as they open it.';
  }

  @override
  String get ltCall => 'Phone call';

  @override
  String get ltWhatsApp => 'WhatsApp';

  @override
  String get ltCenterRoute => 'Center the route on the map';

  @override
  String get ltShowOnMap => 'Show on map';

  @override
  String get ltRefreshSignal => 'Refresh signal';

  @override
  String get ltSwipeHint => 'Swipe sideways to see all table columns';

  @override
  String get ltColDelegate => 'Delegate';

  @override
  String get ltColBranch => 'Branch';

  @override
  String get ltColAttendance => 'Attendance';

  @override
  String get ltColZone => 'Zone';

  @override
  String get ltColTracking => 'Tracking';

  @override
  String get ltColLive => 'Live readings';

  @override
  String get ltColActions => 'Actions';

  @override
  String get ltShowDelegateOnMap =>
      'Show the delegate\'s live tracking on the map';

  @override
  String get ltUnspecified => 'Not set';

  @override
  String ltSpeedKmh(String speed) {
    return '$speed km/h';
  }

  @override
  String get ltCallPhone => 'Call';

  @override
  String get ltMessageWhatsApp => 'Message on WhatsApp';

  @override
  String get ltShowLiveOnMap => 'Show live tracking on the map';

  @override
  String get ltRequestLocation => 'Request a location update';

  @override
  String get ltRouteToday => 'Today\'s route';

  @override
  String ltPointsCount(int count) {
    return '$count points';
  }

  @override
  String ltDistanceKm(String distance) {
    return '$distance km';
  }

  @override
  String get ltCenterRouteAndDelegate => 'Center the route and delegate';

  @override
  String get ltCloseRoute => 'Close route';

  @override
  String ltDelegatesCount(int count) {
    return 'Delegates ($count)';
  }

  @override
  String ltPresentDelegatesCount(int count) {
    return 'Present delegates ($count)';
  }

  @override
  String ltMarkerBranch(String branch) {
    return 'Branch: $branch';
  }

  @override
  String ltMarkerRadius(int meters) {
    return 'Safe radius: $meters m';
  }

  @override
  String get ltMarkerStart => 'Starting point';

  @override
  String ltMarkerOutside(int meters) {
    return 'Outside the zone by $meters m';
  }

  @override
  String get ltMarkerOffline => 'Offline / not checked in';

  @override
  String ltMarkerInside(int meters) {
    return 'Inside the zone ($meters m)';
  }

  @override
  String get ltCenterLocal => 'Center the local area';

  @override
  String get ltRefreshNow => 'Refresh now';

  @override
  String get ltPresentDelegates => 'Present delegates';

  @override
  String ltCheckedInToday(int count) {
    return '$count delegates checked in today';
  }

  @override
  String get ltPanelSearchHint => 'Search by name or branch...';

  @override
  String ltAllCount(int count) {
    return 'All ($count)';
  }

  @override
  String ltInsideCountShort(int count) {
    return 'Inside ($count)';
  }

  @override
  String ltOutsideCountShort(int count) {
    return 'Outside ($count)';
  }

  @override
  String ltOfflineCount(int count) {
    return 'Offline ($count)';
  }

  @override
  String get ltNoCheckInsYet => 'No delegate has checked in today yet';

  @override
  String get ltNoSearchResults => 'No results match the search';

  @override
  String get ltRefreshList => 'Refresh list';

  @override
  String ltOutsideZoneMeters(int meters) {
    return 'Outside zone ($meters m)';
  }

  @override
  String ltInsideZoneMeters(int meters) {
    return 'Inside zone ($meters m)';
  }

  @override
  String ltCallDelegate(String phone) {
    return 'Call the delegate ($phone)';
  }

  @override
  String get ltLocateOnMap => 'Locate on the map';

  @override
  String get ltColorGuide => 'Color guide';

  @override
  String get sppDeleteTitle => 'Delete photo permission?';

  @override
  String sppDeleteBody(String company) {
    return 'Delete the photo permission for \"$company\" for good?\n\nThis permission and every field photo uploaded under it will be deleted permanently. This can\'t be undone.';
  }

  @override
  String get sppDeleteForever => 'Delete permanently';

  @override
  String get sppMonthlyArchiveTooltip => 'Company\'s monthly photo archive';

  @override
  String get sppHeaderTitle => 'Display photos and reports';

  @override
  String get sppHeaderSubtitle =>
      'Document field displays and follow delegates\' reports';

  @override
  String get sppTakePhoto => 'Take photo';

  @override
  String get sppMonthlyArchive => 'Monthly archive';

  @override
  String sppFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String sppFilterActive(int count) {
    return 'Active ($count)';
  }

  @override
  String sppFilterPending(int count) {
    return 'Pending ($count)';
  }

  @override
  String sppFilterExpired(int count) {
    return 'Expired ($count)';
  }

  @override
  String get sppPullToLoad => 'Tap refresh to load the data.';

  @override
  String get sppRequestPermission => 'Request photo permission';

  @override
  String get sppNoMatch => 'No permissions match this filter';

  @override
  String get sppEmptyTitle => 'No photo permissions yet';

  @override
  String get sppEmptyMessage =>
      'Tap the button below to request a new permission for your company.';

  @override
  String get sppStatusApproved => 'Approved';

  @override
  String get sppStatusRejected => 'Rejected';

  @override
  String get sppStatusPending => 'Pending';

  @override
  String get sppEnabled => 'On';

  @override
  String get sppDisabled => 'Off';

  @override
  String sppAllowedPeriod(int days) {
    return 'Allowed period ($days days):';
  }

  @override
  String sppDateRange(String start, String end) {
    return 'From: $start  -  To: $end';
  }

  @override
  String sppDepartment(String department) {
    return 'Section: $department';
  }

  @override
  String get sppDeleteTooltip => 'Delete permission permanently';

  @override
  String get sppActions => 'Permission actions:';

  @override
  String get sppViewPhotos => 'View photos';

  @override
  String get sppAlreadyActive =>
      'This company already has an active or pending photo permission. You can\'t send a new request until the current one ends.';

  @override
  String sppApprovedBranches(int count) {
    return 'Approved branches ($count)';
  }

  @override
  String sppRequestedBranches(int count) {
    return 'Requested branches ($count)';
  }

  @override
  String get sppNoRequestedBranches => 'No requested branches';

  @override
  String get sppNoApprovedBranches => 'No approved branches';

  @override
  String get sppShowLess => 'Show less';

  @override
  String get sppShowMore => 'Show more';

  @override
  String get listSeparator => ', ';

  @override
  String get reqToTimeAfterFrom => 'The end time must be after the start time';

  @override
  String get hrExcuseApprove => 'Approve request';

  @override
  String hrExcuseApprovedSnack(String name) {
    return 'Request for \"$name\" approved';
  }

  @override
  String hrExcuseApproveFailed(String error) {
    return 'Couldn\'t approve the request: $error';
  }

  @override
  String hrExcuseRejectedSnack(String name) {
    return 'Request of \"$name\" rejected';
  }

  @override
  String get supDelAllStatusesHint => 'All statuses';

  @override
  String supDelAllChainsCount(int count) {
    return 'All chains ($count)';
  }

  @override
  String supDelAllStatusesCount(int count) {
    return 'All statuses ($count)';
  }

  @override
  String get supDelFollowUpRequests =>
      'Follow up approval requests and new delegates (pending / approved)';

  @override
  String get supDelActionsTooltip => 'Delegate actions';

  @override
  String get supDelSuspendTitle => 'Suspend delegate';

  @override
  String get supDelReactivateTitle => 'Reactivate delegate';

  @override
  String supDelSuspendBody(String name) {
    return 'Suspend delegate \"$name\"?\n\nThe delegate\'s account will be suspended and signed out. If there is another suspension on it (such as an expired subscription), it stays suspended until every suspension reason is lifted.';
  }

  @override
  String supDelReactivateBody(String name) {
    return 'Reactivate delegate \"$name\"?\n\nOnly the management suspension will be lifted. If the delegate is suspended for another reason (such as an expired subscription), they stay suspended.';
  }

  @override
  String get supDelConfirmSuspend => 'Confirm suspend';

  @override
  String get supDelConfirmReactivate => 'Confirm reactivation';

  @override
  String get supDelOutOfScope => 'This delegate is outside your scope.';

  @override
  String get supDelHoldNotAllowed => 'You can\'t lift this suspension.';

  @override
  String get supDelHoldSeededNotAllowed =>
      'This is an old suspension with an unknown reason. Only technical support or the system admin can lift it.';

  @override
  String get supDelHoldMissingStillSuspended =>
      'This suspension doesn\'t exist. The delegate is still suspended for another reason.';

  @override
  String get supDelHoldMissing =>
      'This suspension doesn\'t exist on the delegate\'s account.';

  @override
  String get supDelHoldNoPermission =>
      'You don\'t have permission to suspend or reactivate this delegate.';

  @override
  String get supDelHoldCallerInactive => 'Your account is inactive.';

  @override
  String get supDelHoldStatusNotActionable =>
      'This delegate\'s status can\'t be changed right now.';

  @override
  String get supDelHoldFailed => 'Couldn\'t complete the action. Try again.';

  @override
  String get supDelSuspendedDone => 'Delegate suspended.';

  @override
  String get supDelAdminHoldLiftedStillSuspended =>
      'Management suspension lifted. The delegate is still suspended for another reason.';

  @override
  String get supDelReactivatedDone => 'Delegate reactivated.';

  @override
  String get supDelForceLogoutTitle => 'Force sign-out';

  @override
  String supDelForceLogoutBody(String name) {
    return 'Force delegate \"$name\" to sign out?\n\nThey will be taken back to the sign-in screen to enter their phone number and ID number, to verify their current company and update their details.';
  }

  @override
  String get supDelForceLogoutConfirm => 'Confirm force sign-out';

  @override
  String supDelForceLogoutDone(String name) {
    return 'Delegate \"$name\" was signed out.';
  }

  @override
  String get supDelForceLogoutFailed => 'Force sign-out failed';

  @override
  String get supDelForceLogoutNotFound =>
      'This delegate is not in this company.';

  @override
  String get supDelForceLogoutNotAllowed =>
      'You are not allowed to force this delegate to sign out.';

  @override
  String get supDelForceLogoutSignIn => 'Sign in again, then try again.';

  @override
  String get supDelForceLogoutMissingData =>
      'This delegate\'s details are incomplete, so they cannot be signed out.';

  @override
  String get supDelForceLogoutRetry =>
      'Something went wrong on the server. Try again.';

  @override
  String get supDelForceLogoutNetwork =>
      'Could not end the session. Check your internet connection.';

  @override
  String get supDelForceLogoutServiceMissing =>
      'This service is not available yet. Try again later.';

  @override
  String supDelForceLogoutSingleCopy(String name) {
    return '\"$name\" was signed out of this copy only: the national ID is missing or does not match.';
  }

  @override
  String supDelLinkedChainsCount(int count) {
    return 'Linked chains and organizations ($count)';
  }

  @override
  String get supDelPrimaryChip => 'Primary';

  @override
  String get supDelMenuEdit => 'Edit details';

  @override
  String get supDelMenuEditHint => 'Name, mobile or photos';

  @override
  String get supDelMenuPenalty => 'Add penalty';

  @override
  String get supDelMenuPenaltyHint => 'Issued at once and deducted from salary';

  @override
  String get supDelMenuSuspend => 'Suspend delegate';

  @override
  String get supDelMenuSuspendHint => 'Suspends the account and signs it out';

  @override
  String get supDelMenuReactivate => 'Reactivate';

  @override
  String get supDelMenuReactivateHint => 'Lifts the management suspension only';

  @override
  String get supDelMenuForceLogout => 'Force sign-out';

  @override
  String get supDelMenuForceLogoutHint => 'To verify the company';

  @override
  String get supDelMenuDeleteRequest => 'Request deletion';

  @override
  String get supDelMenuDeleteRequestHint =>
      'Ask top management to delete the delegate permanently';

  @override
  String get editDlgTitle => 'Edit delegate details';

  @override
  String get editDlgFallbackName => 'Delegate';

  @override
  String get editDlgNameRequired => 'Name is required';

  @override
  String get editDlgPhoneLabel => 'Mobile number';

  @override
  String get editDlgPhoneHelper =>
      'The number is refused if another delegate already uses it';

  @override
  String get editDlgPhoneRequired => 'Mobile number is required';

  @override
  String get editDlgPhoneIncomplete => 'Mobile number is incomplete';

  @override
  String get editDlgPersonalPhoto => 'Personal photo';

  @override
  String get editDlgPersonalPhotoHint =>
      'Choosing a new photo replaces the current one right away';

  @override
  String get editDlgIdFront => 'ID card, front';

  @override
  String get editDlgIdFrontHint => 'Front side of the ID card';

  @override
  String get editDlgIdBack => 'ID card, back';

  @override
  String get editDlgIdBackHint => 'Back side of the ID card';

  @override
  String get editDlgIdNumber => 'ID number';

  @override
  String get editDlgNotAvailable => 'Not available';

  @override
  String get editDlgIdLockedNote =>
      'The ID number can\'t be changed directly. Send a request to top management or technical support for approval.';

  @override
  String get editDlgRequestIdChange => 'Request ID number change';

  @override
  String get editDlgSaving => 'Saving...';

  @override
  String get editDlgChoose => 'Choose';

  @override
  String get editDlgNoChanges => 'Nothing was changed.';

  @override
  String get editDlgImagesFailed => 'Couldn\'t upload the photos. Try again.';

  @override
  String get editDlgSaved => 'Delegate changes saved in all chains.';

  @override
  String get editDlgSaveFailed => 'Couldn\'t save the changes. Try again.';

  @override
  String get editDlgTextSavedImagesFailed =>
      'Name and mobile number saved, but the photos couldn\'t be uploaded. Try uploading them again.';

  @override
  String get editDlgImageUnreadable => 'Couldn\'t read the photo.';

  @override
  String get editDlgIdRequestSent =>
      'ID number change request sent to top management.';

  @override
  String get delDlgSent =>
      'Delegate deletion request sent to top management (Super Admin) for approval.';

  @override
  String get delDlgTitle => 'Request to delete the delegate';

  @override
  String get delDlgSubtitle =>
      'Send a formal request to top management to approve the permanent deletion';

  @override
  String get delDlgInfo =>
      'Once sent, a Super Admin reviews the request. If it is approved, the delegate and all their data are deleted from every chain.';

  @override
  String get delDlgReasonLabel => 'Reason for deletion (optional)';

  @override
  String get delDlgReasonHint =>
      'Write the reason (for example: end of contract, resignation, violation...)';

  @override
  String get delDlgSubmit => 'Send deletion request';

  @override
  String afContactOfficial(String company) {
    return '$company official';
  }

  @override
  String get afCompanySupervisor => 'Company supervisor';

  @override
  String get afDirectSupervisorOfDelegate =>
      'Direct supervisor of the delegate';

  @override
  String get afDirectSupervisor => 'Direct supervisor';

  @override
  String get afCompanyAdmin => 'Company admin';

  @override
  String get afContactsSheetTitle => 'Company Supervisors & Contacts';

  @override
  String afContactsSheetCompany(String company, int count) {
    return 'Company: $company ($count numbers)';
  }

  @override
  String afContactsSheetCount(int count) {
    return 'Available numbers ($count)';
  }

  @override
  String get afClose => 'Close';

  @override
  String get afContactAvatarFallback => 'S';

  @override
  String get afCall => 'Call';

  @override
  String get afWhatsApp => 'WhatsApp';

  @override
  String get afFetchingContacts => 'Fetching company contacts...';

  @override
  String afNoContactsForCompany(String company) {
    return 'No contact numbers found for supervisors of ($company).';
  }

  @override
  String get afNoContacts => 'No supervisor contacts found for this company.';

  @override
  String get afCallDelegate => 'Call Delegate';

  @override
  String afCallingSupervisor(String name, String phone) {
    return 'Calling supervisor ($name): $phone';
  }

  @override
  String get afNoLogsToExport => 'There are no logs to export right now';

  @override
  String get afCsvIndex => 'No.';

  @override
  String get afCsvDelegateName => 'Delegate name';

  @override
  String get afCsvPhone => 'Phone number';

  @override
  String get afCsvDevice => 'Device used';

  @override
  String get afCsvCompany => 'Company name';

  @override
  String get afCsvBranch => 'Detected branch';

  @override
  String get afCsvAttemptTime => 'Attempt date and time';

  @override
  String get afCsvCoords => 'Detected coordinates (Lat, Lng)';

  @override
  String get afCsvLat => 'Latitude';

  @override
  String get afCsvLng => 'Longitude';

  @override
  String get afCsvMapLink => 'Google Maps link';

  @override
  String get afCsvNetwork =>
      'Actual internet connection location (ISP & Location)';

  @override
  String get afCsvIp => 'IP address';

  @override
  String get afCsvActionType => 'Action type';

  @override
  String get afCsvStatus => 'Detection status';

  @override
  String get afCsvStatusBlocked => 'Blocked (Fake GPS)';

  @override
  String afCsvShareText(String date) {
    return 'Fake GPS Audit Report - $date';
  }

  @override
  String afExportError(String error) {
    return 'An error occurred while exporting the file: $error';
  }

  @override
  String get afUnspecified => 'Not specified';

  @override
  String get afUnknown => 'Unknown';

  @override
  String get afDelegateIdMissing => 'Could not identify the delegate';

  @override
  String get afUnbindDeviceTitle => 'Unbind device';

  @override
  String afUnbindDeviceConfirm(String name) {
    return 'Are you sure you want to unbind the device of delegate \"$name\"?';
  }

  @override
  String get afUnbindDeviceInfo =>
      'The delegate can bind the new device automatically at the next sign-in.';

  @override
  String get afCancel => 'Cancel';

  @override
  String get afConfirmUnbind => 'Confirm unbind';

  @override
  String afUnbindDeviceDone(String name) {
    return 'The device of delegate \"$name\" was unbound. They can now sign in from the new phone.';
  }

  @override
  String afUnbindDeviceError(String error) {
    return 'An error occurred while unbinding: $error';
  }

  @override
  String get afLogIdMissing => 'Could not identify the security log';

  @override
  String get afDeleteLogTitle => 'Delete security log';

  @override
  String afDeleteLogConfirm(String name) {
    return 'Are you sure you want to delete the security violation log of delegate \"$name\"?';
  }

  @override
  String get afConfirmDelete => 'Confirm delete';

  @override
  String get afDeleteLogDone => 'The security log was deleted';

  @override
  String afDeleteLogError(String error) {
    return 'An error occurred while deleting: $error';
  }

  @override
  String get afUnspecifiedDevice => 'Unspecified device';

  @override
  String afDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      two: 'two days (2)',
      one: 'one day (1)',
    );
    return '$_temp0';
  }

  @override
  String afIncidentDetected(String device) {
    return 'A location spoofing attempt (Fake GPS) was detected from device ($device)';
  }

  @override
  String afIncidentDuring(String action) {
    return ' during $action';
  }

  @override
  String afIncidentAtBranch(String branch) {
    return ' at branch $branch';
  }

  @override
  String afIncidentOnDate(String date) {
    return ' on $date';
  }

  @override
  String afIncidentNetwork(String location) {
    return ', with the internet connection detected from ($location)';
  }

  @override
  String afIncidentDays(String days) {
    return ', with location spoofing recorded for the delegate on separate days: $days';
  }

  @override
  String get afIncidentEnd =>
      ', and the coordinates were intercepted and the incident recorded in the security log.';

  @override
  String get afTitle => 'Security & Anti-Fraud Logs';

  @override
  String get afRefresh => 'Refresh';

  @override
  String get afExportExcel => 'Export Excel';

  @override
  String afSearchResults(String query, int count) {
    return 'Results for \"$query\" ($count items)';
  }

  @override
  String get afClear => 'Clear';

  @override
  String afDetectedViolations(int count) {
    return 'Detected Violations ($count)';
  }

  @override
  String get afLogClean => 'Security Log Clean';

  @override
  String get afLogCleanBody =>
      'No Fake Location / mock GPS attempts match your current filter.';

  @override
  String get afMonitorTitle => 'Anti-Fraud & Security Monitor';

  @override
  String get afMonitorSubtitle =>
      'Real-time mock GPS & device fingerprint tracking';

  @override
  String get afStatTotal => 'Total Attempts';

  @override
  String get afStatToday => 'Today';

  @override
  String get afStatDelegates => 'Delegates';

  @override
  String get afStatDevices => 'Devices';

  @override
  String get afColDelegate => 'Delegate / User';

  @override
  String get afColBranch => 'Branch & Company';

  @override
  String get afColDevice => 'Device & Network';

  @override
  String get afColAttempt => 'Attempt & Location';

  @override
  String get afColActions => 'Actions';

  @override
  String get afUnspecifiedDelegate => 'Unspecified delegate';

  @override
  String get afUnknownDevice => 'Unknown device';

  @override
  String get afBlocked => 'Blocked';

  @override
  String afOperation(String action) {
    return 'Action: $action';
  }

  @override
  String get afViewOnMap => 'View on Map';

  @override
  String afCallCompanySupervisor(String company) {
    return 'Call Company Supervisor ($company)';
  }

  @override
  String get afTheCompany => 'Company';

  @override
  String get afWhatsAppDelegate => 'WhatsApp Delegate';

  @override
  String get afIssuePenalty => 'Issue Penalty';

  @override
  String get afUnbindDelegateDevice => 'Unbind Device';

  @override
  String get afDeleteLog => 'Delete Log';

  @override
  String afDeviceUsed(String device) {
    return 'Device used: $device';
  }

  @override
  String afBranchLabel(String branch) {
    return 'Branch: $branch';
  }

  @override
  String afCompanyLabel(String company) {
    return 'Company: $company';
  }

  @override
  String get afAttemptTimeLabel => 'Attempt time: ';

  @override
  String get afCoordsLabel => 'Detected coordinates: ';

  @override
  String get afShowOnMap => 'Show on map';

  @override
  String get afNetworkLabel => 'Actual internet connection: ';

  @override
  String get afActionTypeLabel => 'Action type: ';

  @override
  String get afTabViolations => 'Fraud Violations';

  @override
  String get afTabDevices => 'Device Binding';

  @override
  String get afSectionsTitle => 'Audit Sections';

  @override
  String get afSectionsSubtitle => 'Violations & Devices';

  @override
  String get afSearchHint => 'Search delegate, company, branch, or device...';

  @override
  String get afClearSearch => 'Clear search';

  @override
  String get afRunSearch => 'Search';

  @override
  String get afFilterBranches => 'Filter branches';

  @override
  String get afAllDetectedBranches => 'All Detected Branches';

  @override
  String afAllBranchesCount(int count) {
    return 'All Branches ($count)';
  }

  @override
  String get afBindingTitle => 'Delegate device lock and binding';

  @override
  String get afBindingSubtitle =>
      'Each delegate account is bound to its approved phone to stop account sharing';

  @override
  String get afStatBound => 'Bound';

  @override
  String get afStatAvailable => 'Available';

  @override
  String get afStatUnbindRequests => 'Unbind requests';

  @override
  String get afDeviceSearchHintRequests => 'Search name, phone, or device...';

  @override
  String get afDeviceSearchHintAll =>
      'Search name, phone, company, or device...';

  @override
  String get afSearch => 'Search';

  @override
  String afDeviceSearchResultsRequests(String query, int count) {
    return 'Results for \"$query\" ($count requests)';
  }

  @override
  String afDeviceSearchResultsDelegates(String query, int count) {
    return 'Results for \"$query\" ($count delegates)';
  }

  @override
  String afUnbindRequestsCount(int count) {
    return 'Unbind requests ($count)';
  }

  @override
  String afPendingCount(int count) {
    return '$count pending';
  }

  @override
  String afBoundDevicesCount(int count) {
    return 'Bound devices ($count)';
  }

  @override
  String get afBoundDevices => 'Bound devices';

  @override
  String afAvailableDevicesCount(int count) {
    return 'Devices available to bind ($count)';
  }

  @override
  String get afAvailableDevices => 'Devices available to bind';

  @override
  String afAllDelegatesDevicesCount(int count) {
    return 'All delegates and devices ($count)';
  }

  @override
  String get afAllDelegatesDevices => 'All delegates and devices';

  @override
  String afUnbindRequestsUnderReview(int count) {
    return 'Unbind requests under review ($count)';
  }

  @override
  String get afNeedsAction => 'Action required';

  @override
  String get afNoPendingUnbind => 'There are no pending unbind requests';

  @override
  String get afNoMatchingUnbind => 'No unbind requests match the search';

  @override
  String get afAllDevicesRegular =>
      'All delegate accounts and devices are in order. You can browse and manage the full device list.';

  @override
  String get afBrowseAllDelegates => 'Browse all delegates and devices';

  @override
  String get afLoadingDevices => 'Loading delegate device data...';

  @override
  String get afTapToLoadDevices => 'Tap to load delegate device data';

  @override
  String get afLoadNow => 'Load data now';

  @override
  String afDelegatesListCount(int count) {
    return 'Delegates and device status ($count)';
  }

  @override
  String get afRefreshDelegates => 'Refresh delegate data';

  @override
  String get afNoMatchingDelegates => 'No delegates match the search';

  @override
  String get afDelegate => 'Delegate';

  @override
  String get afBoundNow => 'Currently bound device: ';

  @override
  String get afRequestedDevice => 'Requested new device: ';

  @override
  String afReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String afRequestDate(String date) {
    return 'Request date: $date';
  }

  @override
  String get afTheDelegate => 'the delegate';

  @override
  String afApproveUnbindBody(String name) {
    return 'Approve the device unbind request of \"$name\"?\n\nThe old device lock is removed and the delegate is notified to sign in from the new device, which is approved automatically.';
  }

  @override
  String afApproveUnbindDone(String name) {
    return 'Approved: the device of \"$name\" was unbound';
  }

  @override
  String afApproveUnbindError(String error) {
    return 'An error occurred while unbinding: $error';
  }

  @override
  String afRejectUnbindBody(String name) {
    return 'Are you sure you want to reject the unbind request of delegate \"$name\"?';
  }

  @override
  String get afRejectReasonLabel => 'Rejection reason (optional)';

  @override
  String get afRejectReasonHint => 'Example: management review is needed first';

  @override
  String afRejectUnbindDone(String name) {
    return 'The unbind request of \"$name\" was rejected';
  }

  @override
  String afRejectUnbindError(String error) {
    return 'An error occurred while rejecting the request: $error';
  }

  @override
  String afBoundDevice(String device) {
    return 'Bound device: $device';
  }

  @override
  String afBoundDate(String date) {
    return 'Approved on: $date';
  }

  @override
  String get afAvailableToBind =>
      'Available to bind: the first phone the delegate signs in from is approved automatically.';

  @override
  String get afActionCheckInOut => 'Check-in/out';

  @override
  String get afActionCheckInOutAlt => 'Check-in/check-out';

  @override
  String get afActionCheckIn => 'Check-in';

  @override
  String get afActionCheckOut => 'Check-out';

  @override
  String get afActionGeofenceCheck => 'Geofence check';

  @override
  String get afActionAutoBranch => 'Automatic branch detection';

  @override
  String get afActionUnauthorizedDeviceLogin =>
      'Sign-in attempt from an unauthorized device';

  @override
  String get afActionEndDelegateSession => 'Delegate session ended (single)';

  @override
  String get afActionEndCompanySessions => 'All company sessions ended (bulk)';

  @override
  String get afActionGlobalReset =>
      'Emergency sign-out of all delegates (Global Reset)';

  @override
  String get afBranchDeviceSwitchAttempt => 'Device switch attempt';

  @override
  String get duApprove => 'Unbind';

  @override
  String get duReject => 'Reject';

  @override
  String get duConfirmReject => 'Reject';

  @override
  String get duApproveTitle => 'Unbind the device?';

  @override
  String get duRejectTitle => 'Reject the request?';

  @override
  String get duCancel => 'Cancel';

  @override
  String get duRequestClosed =>
      'This request is already closed and needs no decision.';

  @override
  String get duStatusCancelled => 'Cancelled';

  @override
  String get photoDeptGeneral => 'General';

  @override
  String get photoDeptCanned => 'Canned food';

  @override
  String get photoDeptSpices => 'Spices and herbs';

  @override
  String get photoDeptGroceryFrozen => 'Grocery and frozen';

  @override
  String get photoDeptSweets => 'Sweets';

  @override
  String get photoDeptDetergents => 'Detergents';

  @override
  String get photoDeptBeauty => 'Beauty';

  @override
  String get photoDeptPaper => 'Paper products';

  @override
  String get photoDeptComputers => 'Computers and accessories';

  @override
  String get photoDeptClothingFurnishings => 'Clothing and furnishings';

  @override
  String get photoDeptHomeAppliances => 'Household tools and appliances';

  @override
  String get photoReqDepartmentHint =>
      'Choose the department (photo guidelines)';

  @override
  String photoReqStartDateToday(String date) {
    return 'Start date (today): $date';
  }

  @override
  String photoReqEndDateAuto(String date) {
    return 'End date (automatic): $date';
  }

  @override
  String photoReqAppliesChainBranches(String chain) {
    return 'The photo permission will apply automatically to all branches of ($chain) only.';
  }

  @override
  String photoReqBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count branches',
      one: '1 branch',
    );
    return '$_temp0';
  }

  @override
  String get photoReqSubmitForApproval => 'Submit for approval';

  @override
  String get photoReqBranchesLoadFailed =>
      'Couldn\'t load the chain\'s branches, so the request can\'t be sent. Try again.';

  @override
  String get photoReqNoBranches =>
      'This chain has no branches yet, so a request can\'t be sent.';

  @override
  String get photoReqSent =>
      'Your photo permission request was sent for approval.';

  @override
  String get approverChainAdministration => 'Chain administration';

  @override
  String get branchReportAction => 'Wrong branch location?';

  @override
  String get branchReportSheetTitle => 'Wrong branch location?';

  @override
  String get branchReportSheetIntro =>
      'Choose the branch you\'re standing in now. Your supervisor will review the report, and the branch location won\'t change until it\'s reviewed.';

  @override
  String get branchReportNearest => 'Nearest to you';

  @override
  String get branchReportNoteLabel => 'Note (optional)';

  @override
  String get branchReportNoteHint =>
      'e.g. I\'m standing at the branch entrance';

  @override
  String get branchReportSend => 'Send report';

  @override
  String get branchReportChooseBranch => 'Choose the branch first';

  @override
  String get branchReportSent => 'Report sent to your supervisor';

  @override
  String get branchReportMockedWarning =>
      'Your location comes from a location-changing app, and your supervisor will see that.';

  @override
  String branchReportDistance(Object distance) {
    return '$distance away, per the system';
  }

  @override
  String branchReportKm(Object km) {
    return '$km km';
  }

  @override
  String branchReportMeters(Object meters) {
    return '$meters m';
  }

  @override
  String get branchReportAlreadyOpen =>
      'You already have an open report for this branch. Wait for your supervisor\'s reply.';

  @override
  String get branchReportFailed =>
      'The report wasn\'t sent. Check your internet connection and try again.';

  @override
  String get usageAnalyticsTitle => 'Share usage statistics';

  @override
  String get usageAnalyticsSubtitle =>
      'Statistics about how the app is used, to help us improve it. Never your name, phone number or location.';

  @override
  String get privacyUsageAnalytics => 'Usage statistics';

  @override
  String get privacyUsageAnalyticsDesc =>
      'The store version of the app sends usage statistics with Google Analytics for Firebase: which screens are opened, whether sign-in, check-in, check-out and syncing succeeded, and which kind of notification was opened. With them go your account type (for example delegate or HR) and a coded value of your company, used only to group the numbers. It never sends your name, phone number, national ID, location or branch, and no advertising identifier. You can turn this off at any time in Settings, «Share usage statistics».';

  @override
  String adminHomeChainsRequested(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Request sent to add $count chains to the company.',
      one: 'Request sent to add 1 chain to the company.',
    );
    return '$_temp0 Once approved, their branches show for every active delegate with a paid subscription.';
  }

  @override
  String get adminAttSheetTitle => 'Today\'s check-in and check-out log';

  @override
  String adminAttSheetCheckedIn(int count) {
    return 'Present today ($count)';
  }

  @override
  String adminAttSheetAbsent(int count) {
    return 'Absent today ($count)';
  }

  @override
  String adminAttSheetTotal(int count) {
    return 'All delegates ($count)';
  }

  @override
  String get adminAttSheetSearchHint =>
      'Search by delegate name or phone number...';

  @override
  String get adminAttSheetEmpty => 'No delegates match this search';

  @override
  String adminAttSheetPhone(String phone) {
    return 'Phone: $phone';
  }

  @override
  String get adminAttSheetPresent => 'Present';

  @override
  String adminAttSheetCheckIn(String time) {
    return 'Check-in: $time';
  }

  @override
  String adminAttSheetCheckOut(String time) {
    return 'Check-out: $time';
  }

  @override
  String get adminAttSheetNoCheckOut => 'No check-out yet';

  @override
  String get adminAttSheetBranchPrefix => 'Branch: ';

  @override
  String get penaltyStatusLabelPendingBranchesMarketing =>
      'Awaiting branches marketing manager approval';

  @override
  String get penaltyStatusLabelRejectedByBranchesMarketing =>
      'Rejected by the branches marketing manager';

  @override
  String get penaltyStatusLabelPendingGeneralManager =>
      'Awaiting general manager approval';

  @override
  String get penaltyStatusLabelRejectedByGeneralManager =>
      'Rejected by the general manager';

  @override
  String get penaltyStatusLabelIssued => 'Issued and approved';

  @override
  String get penaltyStatusLabelAcknowledged => 'Notified';

  @override
  String get penaltyStatusLabelDeducted => 'Deducted';

  @override
  String get penaltyStatusLabelDisputed => 'Under dispute';

  @override
  String get penaltyStatusLabelCancelled => 'Cancelled';

  @override
  String get dsrTitleAdmin => 'Delegate approvals and requests';

  @override
  String get dsrTitleStaff => 'Delegate registration and subscription requests';

  @override
  String get dsrFinancialReportTooltip => 'Financial and inventory report';

  @override
  String get dsrCompanyBillingTooltip => 'Company dues';

  @override
  String get dsrLoadError => 'Could not load the requests. Try again.';

  @override
  String dsrFilterAll(String count) {
    return 'All $count';
  }

  @override
  String dsrFilterPending(String count) {
    return 'Pending $count';
  }

  @override
  String dsrFilterApproved(String count) {
    return 'Approved $count';
  }

  @override
  String dsrFilterRejected(String count) {
    return 'Rejected $count';
  }

  @override
  String get dsrSearchHint => 'Search by delegate, company, or phone...';

  @override
  String dsrTotal(String count) {
    return 'Total: $count';
  }

  @override
  String get dsrEmptySearchTitle => 'No matching results';

  @override
  String get dsrEmptySearchSubtitle => 'Try another name or phone number';

  @override
  String get dsrEmptyPendingTitle => 'No pending subscription requests';

  @override
  String get dsrEmptyPendingSubtitle =>
      'All registered delegate requests have been reviewed';

  @override
  String get dsrEmptyApprovedTitle => 'No approved requests';

  @override
  String get dsrEmptyApprovedSubtitle =>
      'No requests have been approved in this cycle yet';

  @override
  String get dsrEmptyRejectedTitle => 'No rejected requests';

  @override
  String get dsrEmptyRejectedSubtitle => 'The rejected requests list is empty';

  @override
  String get dsrEmptyAllTitle => 'No subscription requests';

  @override
  String get dsrEmptyAllSubtitle =>
      'No registration requests have been submitted yet';

  @override
  String get dsrShowAll => 'Show all requests';

  @override
  String get dsrApproveNid => 'Approve national ID change';

  @override
  String get dsrRejectNid => 'Reject national ID change';

  @override
  String dsrNidApproveBody(String name, String from, String to) {
    return 'Change the national ID of delegate \"$name\" from $from to $to? All company records will be updated after a duplicate check.';
  }

  @override
  String dsrNidRejectBody(String name, String proposed) {
    return 'Reject the national ID change request of delegate \"$name\" (proposed: $proposed).';
  }

  @override
  String get dsrRejectReasonHint => 'Write the rejection reason here...';

  @override
  String get dsrRejectReasonLabel => 'Rejection reason';

  @override
  String get dsrRejectReasonRequired => 'Please enter the rejection reason';

  @override
  String get dsrCancel => 'Cancel';

  @override
  String get dsrApproveChange => 'Approve change';

  @override
  String get dsrConfirmReject => 'Confirm rejection';

  @override
  String get dsrApproveDocs => 'Approve documents';

  @override
  String get dsrRejectDocs => 'Reject documents';

  @override
  String dsrDocsApproveBody(String docs, String name) {
    return 'Approve $docs of delegate \"$name\". If the ID card changed, the delegate can sign in again.';
  }

  @override
  String dsrDocsRejectBody(String docs, String name) {
    return 'Reject $docs of delegate \"$name\". The supervisor can upload others.';
  }

  @override
  String get dsrDocsApproved => 'Documents approved.';

  @override
  String get dsrDocsRejected => 'Documents rejected.';

  @override
  String get dsrReviewFailed => 'Could not complete the review. Try again.';

  @override
  String get dsrNidApproved =>
      'The new national ID was approved and updated in all chains.';

  @override
  String get dsrNidRejected => 'The national ID change request was rejected.';

  @override
  String get dsrDeleteConfirmTitle => 'Confirm permanent delegate deletion';

  @override
  String get dsrApproveConfirmTitle => 'Confirm approval';

  @override
  String dsrDeleteConfirmBody(String name, String supervisor) {
    return 'Approve the delete request for delegate \"$name\" sent by supervisor $supervisor?\n\n⚠️ Warning: the delegate and all their data and records will be permanently deleted from the database and the system. This cannot be undone.\n\n';
  }

  @override
  String dsrDeleteReason(String reason) {
    return 'Delete reason: $reason';
  }

  @override
  String dsrSubjectRenewal(String name) {
    return 'the renewal of $name';
  }

  @override
  String dsrSubjectDelegate(String name) {
    return 'delegate \"$name\"';
  }

  @override
  String dsrCompanyDeductionConfirmBody(
    String subject,
    String company,
    String amount,
    String cycle,
  ) {
    return 'Approve $subject by deducting from the account of company $company?\n\nThe approximate amount is $amount for cycle $cycle; the server calculates the final prorated amount and adds it to the company dues. The delegate is activated right after the approval.';
  }

  @override
  String dsrAddOrgConfirmBody(String name, String org) {
    return 'Approve adding delegate \"$name\" to chain \"$org\"? (No fee: one subscription covers every chain)\n\n';
  }

  @override
  String dsrApproveConfirmBody(
    String name,
    String amount,
    String months,
    String payment,
    String cycle,
  ) {
    return 'Approve delegate \"$name\" and activate the subscription of $amount ($months, $payment) until the end of cycle $cycle?\n\n';
  }

  @override
  String dsrPaymentMethodLine(String method) {
    return 'Payment method: $method';
  }

  @override
  String dsrReceiptCodeSuffix(String code) {
    return ' (code: $code)';
  }

  @override
  String get dsrConfirmDelete => 'Confirm permanent deletion';

  @override
  String get dsrApproveCompanyDeduction => 'Approve company deduction';

  @override
  String get dsrApproveActivate => 'Approve and activate';

  @override
  String dsrDeletedSuccess(String name) {
    return 'Delegate $name was permanently deleted from the system.';
  }

  @override
  String dsrApprovedSuccess(String name) {
    return 'Delegate $name was approved and the account activated!';
  }

  @override
  String get dsrFollowUpTitle => 'Finish the delegate approval';

  @override
  String get dsrClose => 'Close';

  @override
  String get dsrRetry => 'Retry';

  @override
  String get dsrFollowUpDone => 'The delegate account details were completed.';

  @override
  String get dsrRejectDeleteTitle => 'Reject the delegate delete request';

  @override
  String get dsrRejectRequestTitle => 'Reject the delegate request';

  @override
  String dsrRejectDeleteBody(String name) {
    return 'Please explain why the delete request for delegate \"$name\" is rejected:';
  }

  @override
  String dsrRejectRequestBody(String name) {
    return 'Please explain why the request of delegate \"$name\" is rejected:';
  }

  @override
  String dsrDeleteRejectedSuccess(String name) {
    return 'The delete request for delegate $name was rejected.';
  }

  @override
  String get dsrRejectedSuccess =>
      'The request was rejected and the supervisor was told the reason.';

  @override
  String get dsrImageLoadFailed => 'Could not load the image';

  @override
  String get dsrDeleteBanner =>
      'Request to permanently delete a delegate from the system';

  @override
  String dsrDocReuploadBanner(String docs) {
    return 'The supervisor replaced $docs; awaiting review';
  }

  @override
  String dsrNidBanner(String from, String to) {
    return 'National ID change request: $from to $to';
  }

  @override
  String dsrAddOrgBanner(String from, String to) {
    return 'Request to join another chain: $from ➔ $to';
  }

  @override
  String get dsrCurrentOrg => 'Current organization';

  @override
  String get dsrDeleteNoReason =>
      'Delete request from the supervisor with no extra reason';

  @override
  String get dsrIdFront => 'ID card front';

  @override
  String get dsrIdBack => 'ID card back';

  @override
  String get dsrProfilePhoto => 'Profile photo';

  @override
  String get dsrPaymentReceipt => 'Payment receipt';

  @override
  String dsrIdFrontOf(String name) {
    return 'National ID card (front) - $name';
  }

  @override
  String dsrIdBackOf(String name) {
    return 'National ID card (back) - $name';
  }

  @override
  String dsrProfilePhotoOf(String name) {
    return 'Profile photo - $name';
  }

  @override
  String dsrPaymentReceiptOf(String name) {
    return 'Payment receipt - $name';
  }

  @override
  String get dsrEditRequest => 'Edit request details';

  @override
  String dsrStatusDeleteDone(String by) {
    return 'The delegate was permanently deleted$by!';
  }

  @override
  String dsrStatusNidApproved(String by) {
    return 'New national ID approved$by';
  }

  @override
  String dsrStatusDocsApproved(String by) {
    return 'Documents approved$by';
  }

  @override
  String dsrStatusActivated(String by) {
    return 'The delegate was approved and activated$by!';
  }

  @override
  String dsrStatusDeleteRejected(String reason, String by) {
    return 'Delete request rejected: $reason$by';
  }

  @override
  String dsrStatusRejected(String reason, String by) {
    return 'Request rejected: $reason$by';
  }

  @override
  String get dsrNoReason => 'No reason';

  @override
  String get dsrPaymentStartFailed =>
      'Could not open the payment page. Try again.';

  @override
  String get dsrChipFreePromo => 'Free (2026 record)';

  @override
  String get dsrChipCompanyDeduction => 'Company deduction';

  @override
  String get dsrChipInstaPay => 'InstaPay';

  @override
  String get dsrInstaPayReceiptTooltip => 'View the InstaPay transfer notice';

  @override
  String dsrInstaPayReceiptOf(String name) {
    return 'InstaPay transfer notice - $name';
  }

  @override
  String get dsrChipPaymob => 'Online payment via Paymob';

  @override
  String dsrAmountEgp(String amount) {
    return 'EGP $amount';
  }

  @override
  String dsrMonthsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '1 month',
    );
    return '$_temp0';
  }

  @override
  String dsrMonthsShort(int count) {
    return '$count mo';
  }

  @override
  String get dsrChipBranchReceipt => 'E-receipt';

  @override
  String dsrReceiptCode(String code) {
    return 'Code: $code';
  }

  @override
  String get dsrViewReceiptTooltip => 'View the e-receipt';

  @override
  String dsrReceiptOf(String code) {
    return 'E-receipt - code $code';
  }

  @override
  String get dsrBadgePendingDelete => 'Pending deletion';

  @override
  String get dsrBadgeDeleted => 'Deleted';

  @override
  String get dsrBadgeRejected => 'Rejected';

  @override
  String get dsrBadgeCancelled => 'Cancelled';

  @override
  String get dsrBadgeExpired => 'Expired';

  @override
  String get dsrBadgeAwaitingPaymob => 'Awaiting online payment';

  @override
  String get dsrBadgePaymentFailed => 'Payment failed';

  @override
  String get dsrBadgePaidAwaitingApproval => 'Paid — awaiting approval';

  @override
  String dsrBadgePaidNeedsReview(String reason) {
    return 'Paid — needs review: $reason';
  }

  @override
  String get dsrBadgePending => 'Pending';

  @override
  String get dsrBadgeApproved => 'Approved';

  @override
  String get dsrWaitPaymob =>
      'Awaiting online payment. It cannot be approved before the payment is confirmed.';

  @override
  String get dsrWaitCompanyDeduction =>
      'Company deduction: awaiting the super admin approval; the amount is added to the company account after the approval.';

  @override
  String get dsrWaitRenewal =>
      'The renewal request is approved automatically after the online payment is confirmed.';

  @override
  String get dsrWaitReview =>
      'The request is pending, awaiting review and approval.';

  @override
  String get dsrApproveDelete => 'Approve permanent deletion';

  @override
  String get dsrRejectDelete => 'Reject delete request';

  @override
  String get dsrRejectRequest => 'Reject request';

  @override
  String get dsrPayNow => 'Pay now';

  @override
  String dsrPayWait(String time) {
    return 'A payment page is already open; you can try again after $time';
  }

  @override
  String get dsrPmCompanyDeduction => 'Deduction from the company account';

  @override
  String get dsrPmInstaPay => 'InstaPay transfer';

  @override
  String get dsrPmBranchReceipt => 'E-receipt from branch marketing';

  @override
  String get dsrPmFreePromotion => 'Free (2026 record)';

  @override
  String get dsrPmPaymob => 'Online payment (Paymob)';

  @override
  String get dsrPmNotRequired =>
      'No fee (included in the delegate subscription)';

  @override
  String get dsrPmFreeChain => 'Free (base chain)';

  @override
  String get dsrPsPending => 'Awaiting payment';

  @override
  String get dsrPsPaid => 'Paid';

  @override
  String get dsrPsFailed => 'Payment failed';

  @override
  String get dsrPsWaived => 'Free (2026 record)';

  @override
  String get dsrPsNotRequired => 'No fee';

  @override
  String get dsrPsExpired => 'Expired';

  @override
  String get dsrPsRefunded => 'Payment refunded';

  @override
  String get dsrPsVoided => 'Payment voided';

  @override
  String get dsrDocIdCard => 'ID card';

  @override
  String get dsrDocPersonalPhoto => 'profile photo';

  @override
  String get dsrDocPaymentReceipt => 'payment receipt';

  @override
  String get dsrDocsGeneric => 'documents';

  @override
  String dsrRenewalHead(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Renewal request ($count delegates)',
      one: 'Renewal request (1 delegate)',
    );
    return '$_temp0';
  }

  @override
  String get dsrRenewalCompanyDeductionTail =>
      'Company deduction • awaiting the super admin approval';

  @override
  String get dsrRenewalAutoTail => 'Approved automatically after the payment';

  @override
  String get dsrFailRenewalAuto =>
      'Renewal requests are approved automatically after the online payment (Paymob) is confirmed; they need no manual approval.';

  @override
  String get dsrFailPaymentNotSettled =>
      'The delegate cannot be approved before the subscription payment (Paymob) is confirmed.';

  @override
  String get dsrFailChainUnavailable =>
      'You cannot request a chain that is not available. Refresh the page and choose another chain.';

  @override
  String get dsrFailAddOrgNeedsSubscription =>
      'Adding another chain can be approved only for a delegate with an active subscription in the company. Coverage is one: renew the subscription once, then add the chain for free.';

  @override
  String get dsrFailRegisterCompanyDenied =>
      'Could not register the company in the new chain: you do not have access to every requested chain.';

  @override
  String get dsrFailApprovalDenied =>
      'Could not approve the request and nothing was saved. Make sure the request is still under review. If the delegate has many documents under review, the super admin approves it.';

  @override
  String get dsrFailAddOrgStaleId =>
      'Could not approve adding the chain because the national ID on the request does not match the delegate\'s current ID. Try again after updating the ID, or approve it from a super admin account.';

  @override
  String get dsrFailFollowUp =>
      'The request was approved and the delegate activated, but the account details could not be completed. Tap \"Retry\".';

  @override
  String get dsrFailFollowUpRetry =>
      'Could not complete the delegate account details. Try again.';

  @override
  String get dsrFailApprove =>
      'Could not approve the delegate request. Try again.';

  @override
  String get dsrFailReject => 'Could not reject the request. Try again.';

  @override
  String get dsrFailCompanyDeduction =>
      'Could not approve the company deduction request.';

  @override
  String get dsrFailDelete => 'Could not delete the delegate. Try again.';

  @override
  String get dsrFailDeleteReject =>
      'Could not reject the delete request. Try again.';

  @override
  String get dsrBadgePaidNeedsReviewNoReason => 'Paid — needs review';

  @override
  String dsrDocsJoinPair(String first, String next) {
    return '$first and $next';
  }

  @override
  String get phoneOtpTitle => 'Confirm your mobile number';

  @override
  String get phoneOtpSentTo => 'Enter the verification code sent to';

  @override
  String get phoneOtpEnterCode => 'Enter the verification code';

  @override
  String get phoneOtpResend => 'Resend code';

  @override
  String phoneOtpResendIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Resend in $seconds seconds',
      one: 'Resend in 1 second',
    );
    return '$_temp0';
  }

  @override
  String get phoneOtpInvalidCode => 'The code is not correct. Try again.';

  @override
  String get phoneOtpExpired =>
      'The code has expired. Resend it, then enter the new code.';

  @override
  String get phoneOtpAlreadyInUse =>
      'This number is linked to another account. It can\'t be linked to this one.';

  @override
  String get phoneOtpRetrySignIn => 'Please sign in again.';

  @override
  String get phoneOtpNotSignedIn => 'Your session has ended. Sign in again.';

  @override
  String get phoneOtpGeneric => 'Couldn\'t verify the number. Try again.';

  @override
  String get phoneOtpSendFailed =>
      'Couldn\'t send the verification code. Try again.';

  @override
  String get otpConfirm => 'Confirm';

  @override
  String get twoStepTitle => 'Two-step verification';

  @override
  String get totpCodeHint =>
      'Enter the 6-digit code from your authenticator app (such as Google Authenticator).';

  @override
  String get totpCodeLengthError => 'Enter the 6-digit code';

  @override
  String get totpInvalidCode =>
      'The verification code is not correct. Check the current code in your authenticator app and try again.';

  @override
  String get totpSessionExpired =>
      'Verification timed out. Go back and enter your password again.';

  @override
  String get totpRecentLogin =>
      'For your account\'s security, sign out and sign in again, then turn on two-step verification.';

  @override
  String get totpGenericError =>
      'Couldn\'t verify the code right now. Check your internet connection and try again.';

  @override
  String get totpEmailUnverified =>
      'Verify your account\'s email before turning on two-step verification. Send the verification link, open it from your inbox, then tap “I\'ve verified it”.';

  @override
  String get totpSendVerificationEmail => 'Send verification link';

  @override
  String get totpVerificationEmailSent =>
      'We sent a verification link to your email. Open it, then tap “I\'ve verified it”.';

  @override
  String get totpEmailVerifiedRetry => 'I\'ve verified it';

  @override
  String get totpVerificationEmailFailed =>
      'Couldn\'t send the verification link. Try again in a little while.';

  @override
  String get mfaUnsupported =>
      'This account uses a two-step verification method the app doesn\'t support. Please contact technical support.';

  @override
  String get totpPasswordChangeSubtitle =>
      'Required to confirm the password change.';

  @override
  String get totpEnrollDone =>
      'Two-step verification is on. From your next sign-in you\'ll be asked for the code from your authenticator app.';

  @override
  String get totpEnrollAlreadyOn =>
      'Two-step verification is on for your account.';

  @override
  String get totpEnrollClose => 'Close';

  @override
  String get totpEnrollScanStep =>
      '1. Scan this code with your authenticator app (such as Google Authenticator), or copy the key and add it manually.';

  @override
  String totpEnrollCodeStep(String hint) {
    return '2. $hint';
  }

  @override
  String get totpCopySecret => 'Copy key';

  @override
  String get totpSecretCopied => 'Key copied';

  @override
  String get totpEnable => 'Turn on';

  @override
  String get marketingPhotoPermissionsTab => 'Photo permissions';

  @override
  String get marketingPhotoPermissionsNavLabel => 'Photos';

  @override
  String get marketingAddBranch => 'Add branch';

  @override
  String marketingPinnedDepartments(int count) {
    return 'Pinned departments ($count)';
  }

  @override
  String get mktFloorStatusTitle => 'Set floor presence';

  @override
  String get mktTheDelegate => 'The delegate';

  @override
  String get mktFloorPresentVerified => 'On the floor (verified)';

  @override
  String get mktFloorPresentHint =>
      'The delegate is present at their spot or stand';

  @override
  String get mktFloorMissing => 'Not on the floor';

  @override
  String get mktFloorMissingHint =>
      'Checked in on the app but not actually on the floor';

  @override
  String get mktFloorReset => 'Reset (not checked yet)';

  @override
  String get mktBranchAttendanceTitle => 'Branch attendance';

  @override
  String get mktExpandAll => 'Expand all';

  @override
  String get mktCollapseAll => 'Collapse all';

  @override
  String get mktChangeDate => 'Change date';

  @override
  String get mktRefresh => 'Refresh';

  @override
  String get mktNoBranchesYet => 'You haven\'t added any branches yet';

  @override
  String get mktAddBranchesHint =>
      'Add your branches to follow daily attendance';

  @override
  String get mktLoadingNamesPhotos => 'Loading names and photos…';

  @override
  String mktLastSyncAt(String time) {
    return 'Last successful sync with the server: $time';
  }

  @override
  String get mktSearchDelegateOrCompany => 'Search by delegate or company name';

  @override
  String get mktClearSearch => 'Clear search';

  @override
  String mktFollowedBranches(int count) {
    return 'Followed branches ($count)';
  }

  @override
  String get mktNoAttendance => 'No attendance';

  @override
  String mktBranchSummary(
    int present,
    int checkedOut,
    int verified,
    int total,
  ) {
    return '$present present • $checkedOut checked out • $verified of $total checked';
  }

  @override
  String get mktExportBranchSheet => 'Export branch sheet (Excel)';

  @override
  String get mktRemoveBranchFromList => 'Remove branch from list';

  @override
  String get mktBranchOptions => 'Branch options';

  @override
  String get mktLoadingBranchData => 'Loading branch data...';

  @override
  String get mktNoDelegateMatchesSearch =>
      'No delegate in this branch matches the search';

  @override
  String get mktNoAttendanceToday => 'No attendance today';

  @override
  String get mktFloorRounds => 'Floor check';

  @override
  String mktCheckedOfTotal(int verified, int total, String percent) {
    return '$verified of $total ($percent)';
  }

  @override
  String get docReplaceErrNotAllowed =>
      'Your account can\'t replace delegates\' documents.';

  @override
  String get docReplaceErrOutOfScope =>
      'This delegate isn\'t in your company\'s scope, so you can\'t replace their documents.';

  @override
  String get docReplaceErrDelegateNotFound =>
      'This delegate doesn\'t exist, or was deleted.';

  @override
  String get docReplaceErrSignInAgain => 'You need to sign in again.';

  @override
  String get docReplaceErrMissingFields =>
      'Some details are missing from the request. Close the screen and try again.';

  @override
  String get docReplaceErrInvalidPath =>
      'The photo was uploaded to the wrong place. Take it again and upload it.';

  @override
  String get docReplaceErrUnknownDocType =>
      'This document type isn\'t known. Update the app and try again.';

  @override
  String get docReplaceErrDelegateNotActive =>
      'This delegate isn\'t active right now (waiting for review or suspended), so you can\'t replace their documents.';

  @override
  String get docReplaceErrSelf =>
      'You can\'t replace your own documents from here.';

  @override
  String get docReplaceErrServerUpdate =>
      'Couldn\'t update the document on the server. Try again.';

  @override
  String get docReplaceErrReviewUpdate =>
      'Couldn\'t update the document status on the server. Try again.';

  @override
  String get docReplaceErrUploadCanceled => 'The document upload was canceled.';

  @override
  String get docReplaceErrUploadNetwork =>
      'The photo wasn\'t uploaded. Check your internet and try again';

  @override
  String get uploadIntentErrFolderRequired =>
      'Couldn\'t find the documents folder.';

  @override
  String get uploadIntentErrCompanyRequired =>
      'Choose the company first, then try again.';

  @override
  String get uploadIntentErrOtherCompany =>
      'You can\'t upload documents to a folder that belongs to another company.';

  @override
  String get uploadIntentErrSignIn => 'You need to sign in first.';

  @override
  String get uploadIntentErrTaskNotAllowed =>
      'You can\'t attach proof to this task.';

  @override
  String get uploadIntentErrNoPermission =>
      'You don\'t have permission to upload documents to this folder.';

  @override
  String get uploadIntentErrFailed =>
      'Couldn\'t prepare the documents folder. Try again.';

  @override
  String get docReplaceErrInvalidInput =>
      'Some details are missing or not valid. Check them and try again.';

  @override
  String docReplaceErrProblem(String code) {
    return 'Something went wrong. Try again, and if it keeps happening call support and give them the number $code';
  }

  @override
  String get mktFilterAll => 'All';

  @override
  String get mktFilterNotCheckedOut => 'Not checked out';

  @override
  String get mktFilterRemaining => 'Left to check';

  @override
  String get mktFilterChecked => 'Checked';

  @override
  String get mktFilterMissing => 'Not on floor';

  @override
  String get mktFilterCheckedOut => 'Checked out';

  @override
  String get mktPresent => 'Present';

  @override
  String get mktAllChecked => 'All delegates in this branch have been checked!';

  @override
  String mktCheckedDelegates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegates checked',
      one: '1 delegate checked',
    );
    return '$_temp0';
  }

  @override
  String mktMissingSuffix(int count) {
    return ' and $count not on the floor';
  }

  @override
  String get mktShowAllDelegates => 'Show all delegates';

  @override
  String get mktEmptyNoMatch => 'No matching items';

  @override
  String get mktEmptyAllCheckedOut =>
      'All delegates in this branch have checked out';

  @override
  String get mktEmptyNoneCheckedOut => 'No delegate has checked out yet';

  @override
  String get mktEmptyNoneChecked => 'No delegate has been checked yet';

  @override
  String get mktEmptyNoneMissing =>
      'No delegate was marked as not on the floor';

  @override
  String get mktShowAll => 'Show all';

  @override
  String get mktDelegateFallback => 'Delegate';

  @override
  String mktCheckedAt(String time) {
    return 'Checked $time';
  }

  @override
  String mktMissingAt(String time) {
    return 'Not on floor $time';
  }

  @override
  String get mktCheckDone => 'Checked';

  @override
  String get mktCheck => 'Check';

  @override
  String get mktTapToUndo => 'Tap to undo, or long-press to change the status';

  @override
  String get mktTapToConfirm =>
      'Tap to confirm floor presence, or long-press for options';

  @override
  String get mktNoDelegateData => 'No delegate data';

  @override
  String get mktCannotOpenAttendance => 'Couldn\'t open the attendance record';

  @override
  String get mktCannotShowImage => 'Couldn\'t show the image';

  @override
  String get mktRemoveBranchTitle => 'Remove branch from list';

  @override
  String get mktRemoveBranchAction => 'Remove';

  @override
  String mktRemoveBranchConfirm(String branch) {
    return 'Remove \"$branch\" from your followed branches?';
  }

  @override
  String get mktNoBranchesToExport => 'No branches to export';

  @override
  String get mktLoadBranchesFailed => 'Couldn\'t load branches';

  @override
  String get mktChooseChain => 'Choose chain / organization';

  @override
  String get mktSearchBranch => 'Search for a branch...';

  @override
  String get mktNoBranchesForChain => 'No branches match this chain';

  @override
  String get mktBranchFallback => 'Branch';

  @override
  String get mktAdded => 'Added';

  @override
  String get docReplaceErrServerDenied =>
      'You can\'t change this delegate\'s documents right now.';

  @override
  String get docReplaceErrNotFound =>
      'Couldn\'t find this delegate or document. Refresh and try again.';

  @override
  String get docReplaceErrStateChanged =>
      'This document can\'t be changed in its current state (it may have been reviewed already). Refresh and try again.';

  @override
  String get docReplaceErrInvalidLink =>
      'The document link isn\'t valid. Upload the photo again.';

  @override
  String get docReplaceErrOtherBucket =>
      'The document link is from outside the app\'s storage. Upload the photo again.';

  @override
  String get docReplaceErrFileMissing =>
      'The file isn\'t in storage. Upload it again, then try again.';

  @override
  String get docReplaceErrStorageCheckFailed =>
      'We couldn\'t check the document file right now. Try again.';

  @override
  String get docReplaceErrDelegateNotEditable =>
      'This delegate was deleted or disabled, so their documents can\'t be changed.';

  @override
  String get docReplaceErrRejectionReasonRequired =>
      'Write the reason for the rejection.';

  @override
  String get docReplaceErrDocNotFound =>
      'This delegate doesn\'t have this document. Refresh and try again.';

  @override
  String get docReplaceErrAlreadyApproved =>
      'This document is already approved.';

  @override
  String get marketingLockedChainFallback => 'Chain';

  @override
  String get adminPenaltiesTitle => 'Penalties';

  @override
  String get adminPenaltiesTab => 'Penalties';

  @override
  String get profileStatusLabel => 'Profile status';

  @override
  String get uploadIntentErrNetwork =>
      'Couldn\'t connect. Check your internet and try again.';

  @override
  String uploadIntentErrProblem(String code) {
    return 'Something went wrong. Try again, and if it keeps happening call support and give them the number $code';
  }

  @override
  String chainReqPanelTitle(int count) {
    return 'Chain join requests ($count)';
  }

  @override
  String chainReqCompanyLine(int count, String supervisor) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Request to join $count chains',
      one: 'Request to join 1 chain',
    );
    return '$_temp0 · $supervisor';
  }

  @override
  String get chainReqApproveAll => 'Approve all';

  @override
  String get chainReqApprove => 'Approve';

  @override
  String get chainReqReject => 'Reject';

  @override
  String get chainReqReasonHint => 'Write the reason (optional)';

  @override
  String chainReqApprovedMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Approved $count join requests. The chain\'s branches will show for the company\'s active delegates with a paid subscription.',
      one:
          'Approved 1 join request. The chain\'s branches will show for the company\'s active delegates with a paid subscription.',
    );
    return '$_temp0';
  }

  @override
  String chainReqRejectedMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rejected $count join requests.',
      one: 'Rejected 1 join request.',
    );
    return '$_temp0';
  }

  @override
  String get chainReqChainUnavailable =>
      'The chain is not available (missing or hidden). Reject the request.';

  @override
  String get chainReqDecisionFailed =>
      'Couldn\'t apply the decision to some requests. Try again.';

  @override
  String get adfFixErrors =>
      'Complete the required details and fix the errors.';

  @override
  String get adfAlreadyInCompany =>
      'This delegate is already registered in the company.';

  @override
  String get adfBlockPendingRequest =>
      'This delegate already has a request under review. A new request can\'t be sent until it is reviewed.';

  @override
  String get adfBlockAlreadyInCompany =>
      'This delegate is already registered in the company and is linked automatically to every company chain. To add a new chain, use «Add chains to the company».';

  @override
  String get adfLookupFailed =>
      'Couldn\'t check the registered delegates. Try again.';

  @override
  String get adfLookupMultipleIdentities =>
      'More than one identity was found for the same delegate in this company. Contact technical support.';

  @override
  String get adfLookupPhoneWithoutNationalId =>
      'This phone number belongs to a delegate without a confirmed national ID. This request can\'t be linked to that identity. Check the national ID and phone number.';

  @override
  String get adfLookupPhoneNationalIdMismatch =>
      'This phone number belongs to a delegate with a different national ID. This request can\'t be linked to that identity. Check the national ID and phone number.';

  @override
  String get adfUploadProfilePhoto => 'Upload the delegate\'s personal photo.';

  @override
  String get adfUploadIdPhotos =>
      'Upload the national ID card photos (front and back).';

  @override
  String get adfReceiptCodeFiveDigits =>
      'The e-receipt code must be exactly 5 digits.';

  @override
  String get adfAttachBranchReceipt =>
      'Attach the e-receipt photo from branch marketing.';

  @override
  String get adfAttachInstaPayReceipt =>
      'Attach the transfer receipt or payment notice from the InstaPay app.';

  @override
  String get adfCheckoutFailedTitle => 'Couldn\'t start the online payment';

  @override
  String adfCheckoutFailedBody(String error) {
    return '$error\n\nThe registration request was saved, but the payment didn\'t start. You can try again from the approvals screen.';
  }

  @override
  String get adfBackToDelegates => 'Back to delegates';

  @override
  String get adfOpenApprovals => 'Open the approvals screen';

  @override
  String get adfSentFreePromotion =>
      'The delegate registration request was sent (free under the promotion)! Waiting for management approval.';

  @override
  String get adfSentFreeChain =>
      'The request was sent for free (base chain) and is waiting for management approval.';

  @override
  String get adfSentByCompany =>
      'The request was sent to management. The delegate is activated after approval, and the amount is added to the company\'s account.';

  @override
  String get adfSentAwaitingPayment =>
      'The registration request was sent. It waits for the online payment, then technical support approval.';

  @override
  String get adfSentTitle => 'Request sent';

  @override
  String get adfSentBody =>
      'The delegate registration request was sent! You can now follow its approval status (pending / approved / rejected) on the approvals screen.';

  @override
  String get adfTitle => 'Add a delegate to a new organization';

  @override
  String get adfPersonalSection => 'Delegate\'s personal details';

  @override
  String get adfDocumentsSection => 'Attached documents and photos';

  @override
  String adfPromoSectionTitle(String date) {
    return 'Subscription and linking (free until $date)';
  }

  @override
  String get adfFreeChainSectionTitle => 'Subscription (free: base chain)';

  @override
  String adfPaidSectionTitle(String months, String fee) {
    return 'Subscription and payment ($months months - $fee EGP)';
  }

  @override
  String get adfBaseChainMissing =>
      'Couldn\'t find the delegate\'s chain. Try again or contact technical support.';

  @override
  String get adfLoadingCompany => 'Loading company details...';

  @override
  String adfBaseChainNote(String chain) {
    return 'The delegate is registered in the company on $chain, and after approval is linked automatically to the company\'s other chains, without Fathalla. To add a new chain, use «Add chains to the company».';
  }

  @override
  String get adfEnterPhone => 'Enter the phone number';

  @override
  String get adfInvalidPhone =>
      'Enter a valid Egyptian phone number (11 digits starting with 01)';

  @override
  String get adfEnterNationalId => 'Enter the national ID';

  @override
  String get adfImpossibleNationalId =>
      'This national ID is not valid. Check it against the card, it may be typed backwards';

  @override
  String get adfInvalidNationalId =>
      'The national ID is 14 digits, or an Emirates ID is 15 digits starting with 784';

  @override
  String get adfProfilePhotoTitle => 'Delegate\'s personal photo *';

  @override
  String get adfProfilePhotoHint =>
      'A clear photo of the face on a bright background';

  @override
  String get adfIdFrontTitle => 'National ID card (front) *';

  @override
  String get adfIdFrontHint => 'A clear photo of the card\'s front';

  @override
  String get adfIdBackTitle => 'National ID card (back) *';

  @override
  String get adfIdBackHint => 'A clear photo of the card\'s back';

  @override
  String get adfSummaryTitle => 'Request summary';

  @override
  String get adfBaseChain => 'Registration chain';

  @override
  String get adfLinkedAfterApproval =>
      'After approval the delegate is linked automatically to the company\'s other chains, without Fathalla.';

  @override
  String get adfSummaryDelegate => 'Delegate';

  @override
  String get adfSummaryPhotos => 'Photos';

  @override
  String adfPhotosCount(int count, int total) {
    return '$count of $total';
  }

  @override
  String get adfSubscriptionCost => 'Subscription cost';

  @override
  String get adfFreeZero => 'Free, 0 EGP';

  @override
  String get subFailDuplicateSameCompany =>
      'A delegate with this national ID or phone number is already registered in this company.';

  @override
  String get subFailDuplicateOtherCompany =>
      'Already registered in another company. Remove them from it first.';

  @override
  String subFailDuplicateOtherNamedCompany(String company) {
    return 'Already registered in the company: $company. Remove them from it first.';
  }

  @override
  String get subFailOrgAdminNoCompany =>
      'A chain admin doesn\'t register delegates directly. Register the delegate from a supervisor or company admin account.';

  @override
  String get subFailDuplicatePhoneSameCompany =>
      'This mobile number is already registered to another delegate in this company.';

  @override
  String get subFailDuplicatePhoneOtherCompany =>
      'This mobile number is already registered in another company.';

  @override
  String subFailDuplicatePhoneOtherNamedCompany(String company) {
    return 'This mobile number is already registered in company: $company.';
  }

  @override
  String get subFailNationalIdFormat =>
      'This national ID is not valid. Check it against the card.';

  @override
  String get subFailNoCompany => 'Choose the company first, then try again.';

  @override
  String get subFailRateLimited =>
      'Too many check attempts. Try again in a little while.';

  @override
  String get subFailDuplicateCheckFailed =>
      'Couldn\'t check the delegate\'s registration. Try again.';

  @override
  String get subFailReceiptCodeLength =>
      'The 5-digit receipt code is required and must be exactly 5 digits.';

  @override
  String get subFailReceiptImageMissing =>
      'Attach the e-receipt photo issued by branch marketing.';

  @override
  String get subFailInstaPayImageMissing =>
      'Attach the transfer receipt or payment notice from the InstaPay app.';

  @override
  String get subFailReceiptCheckFailed =>
      'Couldn\'t check the receipt number. Try again.';

  @override
  String get subFailReceiptCodeUsed =>
      'This number was already used. Please contact management.';

  @override
  String subFailSaveDenied(String code) {
    return 'Couldn\'t send the registration request: no permission to save it. Contact technical support. ($code)';
  }

  @override
  String subFailSaveNetwork(String code) {
    return 'Couldn\'t send the registration request: check your internet connection and try again. ($code)';
  }

  @override
  String subFailSaveFailedCode(String code) {
    return 'Couldn\'t send the registration request. Try again. ($code)';
  }

  @override
  String get subFailSaveFailed =>
      'Couldn\'t send the registration request. Try again.';

  @override
  String get mppActiveTitle => 'Active photo permissions';

  @override
  String get mppManageTitle => 'Manage and approve photo permissions';

  @override
  String get mppRefresh => 'Refresh data';

  @override
  String get mppTabPending => 'Pending requests';

  @override
  String get mppTabOngoing => 'Current permissions';

  @override
  String get mppFilterSheetTitle => 'Filter and pin departments';

  @override
  String get mppAllDepartments => 'All departments';

  @override
  String get mppFilterSheetHint =>
      'You can pick more than one department to show and pin as the default:';

  @override
  String get mppPinOn => 'Filter pinned';

  @override
  String get mppPinAsDefault => 'Pin the filter as default';

  @override
  String get mppPinAllHint => 'The screen will always open on all departments';

  @override
  String mppPinSaveHint(String departments) {
    return '$departments will be saved as the default when the app opens';
  }

  @override
  String get mppShowAllDepartments => 'Show all departments';

  @override
  String mppApply(String departments) {
    return 'Apply ($departments)';
  }

  @override
  String mppPinnedOne(String department) {
    return 'Department ($department) pinned as the default filter';
  }

  @override
  String mppPinnedMany(String departments) {
    return '$departments pinned as the default filter';
  }

  @override
  String mppPinnedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count departments pinned as the default filter',
      one: '1 department pinned as the default filter',
    );
    return '$_temp0';
  }

  @override
  String get mppUnpinned => 'Filter unpinned';

  @override
  String get mppPickDepartmentFirst =>
      'Pick one or more departments first to pin them as the default';

  @override
  String get mppUnpinFilter => 'Unpin filter';

  @override
  String get mppPinFilter => 'Pin filter';

  @override
  String get mppNoScope =>
      'Photo permissions can\'t be shown without an organization or company linked to the account.';

  @override
  String get mppNoPendingInDepartments =>
      'No pending photo requests in the selected departments';

  @override
  String get mppNoPending => 'No pending photo requests right now';

  @override
  String get mppLoadingData => 'Loading data...';

  @override
  String get mppSearchHint => 'Search by company code or company name';

  @override
  String get mppClearSearch => 'Clear search';

  @override
  String mppFilterExpiredRejected(int count) {
    return 'Expired / rejected ($count)';
  }

  @override
  String mppNoSearchResults(String query) {
    return 'No results match \"$query\"';
  }

  @override
  String get mppNoPermissionsInDepartments =>
      'No photo permissions in the selected departments';

  @override
  String get mppNoActivePermissions => 'No active photo permissions right now';

  @override
  String get mppNoPermissions => 'No photo permissions right now';

  @override
  String get mppLoadingOngoing => 'Loading current permissions...';

  @override
  String mppCardDates(String start, String end, String days) {
    return '$start → $end · $days';
  }

  @override
  String mppDaysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String mppBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count branches',
      one: '1 branch',
    );
    return '$_temp0';
  }

  @override
  String get mppSupervisorEnabled => 'On for the supervisor';

  @override
  String get mppReject => 'Reject';

  @override
  String get mppApproveAction => 'Approve';

  @override
  String get mppFieldPhotos => 'Field photos';

  @override
  String get mppContactSupervisor => 'Contact the company supervisor';

  @override
  String get mppEditDuration => 'Edit duration';

  @override
  String get mppDeletePermission => 'Delete permission';

  @override
  String get mppPermissionOptions => 'Permission options';

  @override
  String get mppStatusAwaitingApproval => 'Awaiting approval';

  @override
  String get mppStatusExpired => 'Expired';

  @override
  String get mppStatusPaused => 'Paused';

  @override
  String get mppStatusActive => 'Active';

  @override
  String get mppNoBranches => 'No branches registered';

  @override
  String get mppSupervisorDetails => 'Company supervisor details';

  @override
  String get mppSupervisorLoading => 'Looking up the supervisor\'s details...';

  @override
  String get mppCompanySupervisor => 'Company supervisor';

  @override
  String get mppSupervisorName => 'Supervisor name:';

  @override
  String get mppPhoneNumber => 'Phone number:';

  @override
  String get mppPhoneNotRegistered => 'Not registered in the system';

  @override
  String get mppAllowedDepartment => 'Allowed department:';

  @override
  String get mppPhoneCall => 'Phone call';

  @override
  String get mppNoSupervisorPhone =>
      'This supervisor has no registered phone number right now.';

  @override
  String get mppEditDurationTitle => 'Edit photo permission duration';

  @override
  String mppCompanyLabel(String company) {
    return 'Company: $company';
  }

  @override
  String get mppStartDate => 'Start date:';

  @override
  String get mppEndDate => 'End date:';

  @override
  String get mppQuickDurations => 'Quick durations:';

  @override
  String get mppSixMonths => '6 months';

  @override
  String get mppOneYear => '1 year';

  @override
  String get mppEndBeforeStart => 'The end date is before the start!';

  @override
  String get mppTotalDays => 'Total days:';

  @override
  String get mppSaveDuration => 'Save new duration';

  @override
  String mppDeleteQuestion(String company) {
    return 'Delete the photo permission for \"$company\" for good?';
  }

  @override
  String get mppDeleteWarning =>
      'This permission and every field photo uploaded under it will be deleted permanently. This can\'t be undone.';

  @override
  String mppRequestedBranches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Requested branches for photos ($count)',
      one: 'Requested branch for photos (1)',
    );
    return '$_temp0';
  }

  @override
  String get ppActionApprovedActive =>
      'Photo permission approved and turned on.';

  @override
  String get ppActionApprovedWaiting =>
      'Photo permission approved; waiting for the supervisor to turn it on.';

  @override
  String get ppActionRejected => 'Photo permission request rejected.';

  @override
  String get ppActionEnabled => 'Photo permission turned on for delegates.';

  @override
  String get ppActionPaused => 'Photo permission paused.';

  @override
  String get ppActionPhotoDeleted => 'Photo deleted.';

  @override
  String get ppActionPermissionDeleted => 'Photo permission deleted.';

  @override
  String get ppActionBranchesUpdated => 'Branches updated.';

  @override
  String get ppActionDatesUpdated => 'Photo permission dates updated.';

  @override
  String get mppPauseTitle => 'Pause photo permission?';

  @override
  String mppPauseBody(String company) {
    return 'Delegates of \"$company\" can\'t take photos until the permission is turned on again.';
  }

  @override
  String get mppPauseConfirm => 'Pause';

  @override
  String get sapHubTitle => 'Photos & Permissions Hub';

  @override
  String get sapHubSubtitle => 'Field Visits, Permissions Approvals & Billing';

  @override
  String get sapTabPermissions => 'Permissions';

  @override
  String get sapTabBilling => 'Billing';

  @override
  String get sapFieldPhotoDeleted => 'Field photo deleted.';

  @override
  String get sapNoMatchingPermissions =>
      'No photo permissions match the selected filters.';

  @override
  String get sapKpiTotal => 'Total permissions';

  @override
  String get sapKpiActive => 'Active permissions';

  @override
  String get sapKpiPending => 'Pending approval';

  @override
  String get sapSearchHint => 'Search by company name or code...';

  @override
  String get sapResetFilters => 'Reset all filters';

  @override
  String get sapStatusPaused => 'Paused';

  @override
  String sapDepartmentsSelected(int count) {
    return '$count departments selected';
  }

  @override
  String get sapFilterByDepartment => 'Filter by department';

  @override
  String get sapAllDepartmentsShowAll => 'All departments (show all)';

  @override
  String get sapPickSeveralDepartments => 'Select several departments...';

  @override
  String get sapDepartmentSheetTitle =>
      'Filter photo permissions by department';

  @override
  String get sapApplyFilter => 'Apply filter';

  @override
  String get sapAllCompanies => 'All companies';

  @override
  String get sapFilterByCompany => 'Filter by company';

  @override
  String get sapPendingDecision =>
      'Photo permission request awaiting the super admin\'s decision:';

  @override
  String sapValidity(String start, String end) {
    return 'Valid: $start - $end';
  }

  @override
  String get sapCoveredBranches => 'Branches covered by the permission:';

  @override
  String get sapReactivateApprove => 'Turn on again and approve';

  @override
  String get sapRevokeReject => 'Revoke approval / reject';

  @override
  String get sapEditValidity => 'Edit validity';

  @override
  String get sapApproveTitle => 'Approve photo permission';

  @override
  String sapApproveBody(String company) {
    return 'Approve the photo permission for \"$company\" and turn it on now in the selected branches?';
  }

  @override
  String get sapApproveConfirm => 'Confirm approval';

  @override
  String get sapRejectTitle => 'Reject photo permission request';

  @override
  String sapRejectBody(String company) {
    return 'Reject the photo permission request for \"$company\"?';
  }

  @override
  String get sapDeleteTitle => 'Delete photo permission permanently';

  @override
  String get sapDeleteBody =>
      'This deletes the permission and its records from the database permanently.';

  @override
  String get sapPickNewValidity => 'Pick the new validity period';

  @override
  String get sapBranchesTitle => 'Field visit and photo branches';

  @override
  String get sapBranchesHint =>
      'Pick a branch to see its approved companies and their photos';

  @override
  String sapSearchBranchesHint(int count) {
    return 'Search branches ($count)...';
  }

  @override
  String sapNoBranchesForQuery(String query) {
    return 'No branches match \"$query\"';
  }

  @override
  String sapCompaniesRegistered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count companies registered',
      one: '1 company registered',
    );
    return '$_temp0';
  }

  @override
  String get sapBrowsePhotos => 'Browse photos';

  @override
  String sapBranchCrumb(String branch) {
    return 'Branch $branch';
  }

  @override
  String get sapAllCompaniesInBranch => 'All companies in the branch';

  @override
  String get sapShowAllBranchPhotos =>
      'Show all photos of this branch (all companies)';

  @override
  String sapLatestBranchPhotos(String branch) {
    return 'Browse the latest 20 photos taken in \"$branch\"';
  }

  @override
  String sapSearchCompanyInBranch(String branch) {
    return 'Search for a company in $branch...';
  }

  @override
  String sapBranchCompanies(int count) {
    return 'Companies registered in this branch ($count)';
  }

  @override
  String get sapNoBranchCompanies =>
      'No company has had a photo permission in this branch yet.';

  @override
  String get sapNoCompaniesForQuery => 'No companies match the search.';

  @override
  String get sapOrPickAnyCompany => 'Or pick any company in the system:';

  @override
  String sapNoCompanyPhotos(String company, String branch) {
    return 'No photos taken for \"$company\" in \"$branch\".';
  }

  @override
  String get sapNoPhotosForFilters => 'No photos match the selected filters.';

  @override
  String sapLoadMorePhotos(int count) {
    return 'Load more photos (+20) • Showing: $count';
  }

  @override
  String sapAllPhotosShown(int count) {
    return 'All available photos shown ($count)';
  }

  @override
  String get sapSearchPhotosHint => 'Search by delegate name or note...';

  @override
  String get sapListView => 'List view';

  @override
  String get sapGridView => 'Grid view';

  @override
  String get sapTodayPhotos => 'Today\'s photos';

  @override
  String get sapCoveredBranchesKpi => 'Branches covered';

  @override
  String get sapDateAll => 'All dates';

  @override
  String get sapLast7Days => 'Last 7 days';

  @override
  String get sapThisMonth => 'This month';

  @override
  String get sapPickDate => 'Specific date...';

  @override
  String get sapFilterByDate => 'Filter by date';

  @override
  String sapNotes(String comment) {
    return 'Notes: $comment';
  }

  @override
  String sapLocation(String lat, String lng) {
    return 'Location: $lat, $lng (open map)';
  }

  @override
  String get sapDeletePhotoTooltip => 'Delete photo permanently';

  @override
  String sapShareText(String branch) {
    return 'Field photo - $branch';
  }

  @override
  String get sapSharePhoto => 'Share photo';

  @override
  String get sapDeletePhotoTitle => 'Delete field photo';

  @override
  String sapDeletePhotoBody(String delegate, String branch) {
    return 'Delete this photo taken by \"$delegate\" in \"$branch\" permanently?';
  }

  @override
  String get sapActiveSubscribedCompanies => 'Active subscribed companies';

  @override
  String get sapMonthlySubscriptionActive => 'Active monthly subscription';

  @override
  String get sapTotalMonthlyBills => 'Total monthly bills';

  @override
  String get sapPricePerCompany => 'EGP 500 / company per month';

  @override
  String get sapBillingDetails => 'Active companies billing details';

  @override
  String get sapNoActiveSubscriptions =>
      'No company has an active photo permission subscription now.';

  @override
  String get sapCompanyCode => 'Company code';

  @override
  String get sapDepartmentColumn => 'Department';

  @override
  String get sapMonthlyPrice => 'Monthly permission price';

  @override
  String get sapEndDate => 'End date';

  @override
  String get sapPriceCell => 'EGP 500';

  @override
  String get sapCsvHeader =>
      'Company name,Company code,Department,Monthly subscription (EGP),Start date,End date';

  @override
  String get sapCsvShareText =>
      'Company photo permission billing and subscriptions report';

  @override
  String get firestoreReloadMessage => 'Connection error – reload the page';

  @override
  String get deferredUpdateTitle => 'A new version is available';

  @override
  String get deferredUpdateMessage =>
      'This page was updated. Reload the page to open the new version.';

  @override
  String get deferredOfflineMessage =>
      'This page needs the internet to open the first time. Connect and try again.';

  @override
  String get firestoreReloadButton => 'Reload page';

  @override
  String get mktExportNoRecords => 'No records match the selected options';

  @override
  String mktExportSuccess(String fileName) {
    return 'Excel sheet exported: $fileName';
  }

  @override
  String mktExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get mktExportSheetTitle => 'Export attendance sheet to Excel';

  @override
  String get mktExportTargetBranch => 'Target branch:';

  @override
  String mktExportAllBranches(int count) {
    return 'All followed branches ($count)';
  }

  @override
  String get mktExportScope => 'Export scope:';

  @override
  String get mktExportNotCheckedOutTitle =>
      'Only delegates who have not checked out';

  @override
  String mktExportPresentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count present',
      one: '1 present',
    );
    return '$_temp0';
  }

  @override
  String get mktExportNotCheckedOutBody =>
      'Exports the company name, delegate, day and phone number of those still at the branch';

  @override
  String get mktExportFullTitle => 'Full attendance sheet (all)';

  @override
  String mktExportDelegateCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegates',
      one: '1 delegate',
    );
    return '$_temp0';
  }

  @override
  String get mktExportFullBody =>
      'Includes every delegate who checked in or out during the day';

  @override
  String get mktExportButton => 'Export Excel';

  @override
  String get adfFirstName => 'First name';

  @override
  String get adfFatherName => 'Father\'s name';

  @override
  String get adfFamilyName => 'Family name';

  @override
  String get adfPhoneLabel => 'Phone number';

  @override
  String get adfPhoneSupporting => 'Used to sign in, e.g. 01xxxxxxxxx';

  @override
  String get adfNationalIdLabel => 'ID number';

  @override
  String get adfNationalIdSupporting =>
      'Egyptian national ID (14 digits) or Emirates ID (15 digits). It is also the delegate\'s default sign-in password';

  @override
  String get adfBannerFreeTitle =>
      'Free promotional offer until the end of the year';

  @override
  String adfBannerFreeTitleUntil(String date) {
    return 'Free promotional offer extended until $date';
  }

  @override
  String get adfBannerPaidTitle => 'Current half-year subscription period';

  @override
  String adfBannerFreeBody(String date) {
    return 'The service is completely free for all chains and organizations until $date';
  }

  @override
  String adfCycleTitleH1(String year) {
    return 'First-half period ($year) • 1 January to 30 June';
  }

  @override
  String adfCycleTitleH2(String year) {
    return 'Second-half period ($year) • 1 July to 31 December';
  }

  @override
  String adfCycleShortH1(String year) {
    return 'the first half of $year';
  }

  @override
  String adfCycleShortH2(String year) {
    return 'the second half of $year';
  }

  @override
  String get adfPayOnline => 'Online payment';

  @override
  String get adfPayByCompany => 'Charged to the company';

  @override
  String get adfPayByCompanyTitle => 'Charged to the company account';

  @override
  String get adfPayPaymobTitle => 'Pay online with Paymob';

  @override
  String adfPaidMonthsUntil(int months, String cycle) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: 'A $months-month subscription until the end of $cycle.',
      one: 'A $months-month subscription until the end of $cycle.',
    );
    return '$_temp0';
  }

  @override
  String get adfOneSubscriptionAllChains =>
      'One subscription covers every chain.';

  @override
  String get adfPayByCompanyNote =>
      'The request goes to the administration. The delegate is activated after its approval, and the amount is added to the company account.';

  @override
  String get adfPaymobNote =>
      'The delegate is activated after the payment is confirmed and the documents are approved.';

  @override
  String get adfSubmitBusy =>
      'Uploading the details and sending the request...';

  @override
  String get adfSubmitFree => 'Send the registration request (free)';

  @override
  String get adfSubmit => 'Send the registration request';

  @override
  String adfFreeOfferBadge(String date) {
    return 'Special offer until $date';
  }

  @override
  String adfFreeCardTitle(String date) {
    return 'Subscription and tracking completely free until $date';
  }

  @override
  String adfFreeCardNote(String date) {
    return 'You can now add delegates to other chains and organizations and track their check-ins, check-outs and photo uploads completely free until $date, with no subscription fees.';
  }

  @override
  String get adfBenefitChainsTitle => 'Unlimited adding to all partner chains';

  @override
  String get adfBenefitChainsBody =>
      'Register your delegates at Zahran Market, Gomla Market, Carrefour and Beit El Gomla.';

  @override
  String get adfBenefitAttendanceTitle =>
      'Live check-in and check-out tracking';

  @override
  String get adfBenefitAttendanceBody =>
      'Unified field reports to keep presence and working hours on track.';

  @override
  String get adfBenefitPhotosTitle => 'Field photo reports and permissions';

  @override
  String get adfBenefitPhotosBody =>
      'Manage and activate monthly photo permissions and review the delegate\'s displays.';

  @override
  String get adfBenefitNoPaymentTitle => 'No payment or receipts';

  @override
  String get adfBenefitNoPaymentBody =>
      'No payment and no receipts are needed during the offer.';

  @override
  String get adfFreeCardReassurance =>
      'The delegate\'s account is approved and activated as soon as technical support reviews the documents.';

  @override
  String get adfFreeChainTitle => 'Free (base chain)';

  @override
  String get adfFreeChainBody =>
      'The company is only in free chains, so the new delegate pays nothing. If the company joins a paid chain before approval, the request is rejected and you make a new request with payment.';

  @override
  String get kitRequiredFieldsNote => 'Fields marked * are required';

  @override
  String kitFieldRequiredSemantics(String label) {
    return '$label, required';
  }

  @override
  String get kitFieldError => 'Error';

  @override
  String get kitFieldValid => 'Valid';

  @override
  String get kitFieldClear => 'Clear';

  @override
  String get kitFieldReadOnly => 'Read only, can\'t be changed';

  @override
  String get trackingNotificationTitle => 'Tashil: shift running';

  @override
  String get trackingNotificationText =>
      'Your location is recorded until check-out';

  @override
  String get sadReceiptsIntro =>
      'Live statistics of electronic payment receipts and the system, updated in real time.';

  @override
  String get sadReceiptsStatsTitle => 'Payment receipt statistics';

  @override
  String get sadUploadedWithPhoto => 'Uploaded with a photo';

  @override
  String get sadUploadedWithPhotoSub => 'Stored electronic payment receipt';

  @override
  String get sadEmptyPending => 'Empty / pending files';

  @override
  String get sadEmptyPendingSub => 'No photo, or not uploaded';

  @override
  String get sadApprovedReceipts => 'Approved receipts';

  @override
  String get sadApprovedReceiptsSub => 'Reviewed and approved';

  @override
  String get sadCompanyDeduction => 'Company deduction';

  @override
  String get sadCompanyDeductionSub => 'Delegates on the deduction plan';

  @override
  String get sadQuickActions => 'Quick actions';

  @override
  String get sadDelegateSubscriptionRequests =>
      'Delegate subscription requests';

  @override
  String get sadReceiptsReport => 'Receipts report';

  @override
  String get sadSubscriptionsFinancialReport =>
      'Subscriptions financial report';

  @override
  String get sadPhotosAndPermissions => 'Photos and photo permissions';

  @override
  String get sadAddBranch => 'Add a branch';

  @override
  String get sadCreateAdmin => 'Create a new admin';

  @override
  String get sadFinesSettings => 'Fines settings';

  @override
  String get sadWalletsAndDues => 'Wallets and dues';

  @override
  String get sadManagersAndSupport => 'Managers and technical support';

  @override
  String get sadFeedbackIntro =>
      'Follow suggestions, complaints, and branch and user problem reports.';

  @override
  String get sadFeedbackStatsTitle => 'Suggestions and complaints statistics';

  @override
  String get sadTotalSuggestions => 'Total suggestions';

  @override
  String get sadTotalSuggestionsSub => 'Suggestions and complaints sent';

  @override
  String get sadUnderReview => 'Under review';

  @override
  String get sadUnderReviewSub => 'Waiting for technical support';

  @override
  String get sadInProgress => 'In progress';

  @override
  String get sadInProgressSub => 'Being worked on';

  @override
  String get sadResolved => 'Resolved and called';

  @override
  String get sadResolvedSub => 'Completed suggestions and complaints';

  @override
  String get sadDelegateSessions => 'Delegate sessions';

  @override
  String get sadManageSuggestions => 'Manage suggestions';

  @override
  String get sadFakeDetection => 'Fake location and device detection';

  @override
  String get sadBroadcastNotifications => 'Cloud notification broadcast';

  @override
  String get sadMarketingManagement => 'Marketing management';

  @override
  String get sadFinesLog => 'Fines and violations log';

  @override
  String get sadLatestFeedback => 'Latest suggestions and complaints';

  @override
  String get sadViewAll => 'View all';

  @override
  String get sadNoFeedback => 'No suggestions or complaints yet';

  @override
  String sadWelcome(String name) {
    return 'Welcome, $name';
  }

  @override
  String sadDelegatesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegates',
      one: '1 delegate',
    );
    return '$_temp0';
  }

  @override
  String get sadStatsLoadFailed => 'Couldn\'t load the statistics';

  @override
  String get ppActionRequestCanceled => 'Photo request cancelled.';

  @override
  String get ppActionRequestCancelFailed =>
      'Couldn\'t cancel the photo request. Try again.';

  @override
  String get ppActionPermissionDeleteFailed =>
      'Couldn\'t delete the photo permission. Try again.';

  @override
  String get marketingMenuFieldPhotoReports => 'Field photo reports';

  @override
  String get logoutConfirmSemantics => 'Confirm logout';

  @override
  String get hrShellNavAttendance => 'Check-ins';

  @override
  String get mpHomePulseTitle => 'Live Operations Pulse';

  @override
  String mpHomeWelcome(String name) {
    return 'Welcome, $name';
  }

  @override
  String get mpHomeRoleTitle => 'Marketing Promotion Manager';

  @override
  String get mpHomeResponsibilities => 'Core Responsibilities:';

  @override
  String get mpHomeDutyApproveTitle => 'Approve Photo Permissions';

  @override
  String get mpHomeDutyApproveSubtitle =>
      'Review & approve company photo permission requests with departments & dates.';

  @override
  String get mpHomeDutyTasksSubtitle =>
      'Send & monitor operational tasks to branch marketing specialists for display readiness.';

  @override
  String get mpHomeDutyAuditTitle => 'Audit Field Captured Photos';

  @override
  String get mpHomeDutyAuditSubtitle =>
      'Review uploaded store photos from delegates across approved branches.';

  @override
  String get mpHomePendingRequests => 'Pending Requests';

  @override
  String get mpHomeActivePermissions => 'Active Permissions';

  @override
  String get mpHomeGuidanceTitle => 'Operational Best Practices';

  @override
  String get mpHomeGuidancePin =>
      'Pin your assigned departments to filter relevant photo requests instantly.';

  @override
  String get mpHomeGuidanceContact =>
      'Use the supervisor contact icon next to delete for fast phone & WhatsApp adjustments.';

  @override
  String get mpHomeGuidanceTasks =>
      'Assign precise tasks to branch marketing specialists with store locations & requirements.';

  @override
  String get needsReviewTab => 'Needs review';

  @override
  String get needsReviewEmpty => 'No paid requests need review.';

  @override
  String get needsReviewLoadError =>
      'Could not load the requests that need review.';

  @override
  String get needsReviewRefunded => 'Refunded';

  @override
  String get needsReviewCredit => 'Transfer to balance';

  @override
  String get needsReviewCancel => 'Cancel';

  @override
  String get needsReviewDone => 'Decision recorded.';

  @override
  String get needsReviewFailed => 'Could not record the decision.';

  @override
  String get needsReviewNoAction =>
      'No refund here: this request is handled from the requests screen.';

  @override
  String get needsReviewConfirmRefundTitle => 'Record the refund?';

  @override
  String needsReviewConfirmRefundBody(String amount) {
    return '$amount went back to the payer outside the app. Nothing is paid from here: only the decision is recorded.';
  }

  @override
  String get needsReviewConfirmCreditTitle => 'Keep it as company credit?';

  @override
  String needsReviewConfirmCreditBody(String amount, String company) {
    return '$amount is added to the credit of $company. Nothing is paid from here.';
  }

  @override
  String needsReviewDelegates(int count) {
    return '$count delegates';
  }

  @override
  String get needsReviewMethodPaymob => 'Paymob';

  @override
  String get needsReviewMethodInstaPay => 'InstaPay';

  @override
  String get needsReviewMethodCompanyDeduction => 'Company deduction';

  @override
  String get needsReviewReasonAfterReversal => 'Paid again after a refund';

  @override
  String get needsReviewReasonReversed => 'Refunded by Paymob';

  @override
  String get needsReviewReasonDuplicate => 'Paid twice';

  @override
  String get needsReviewReasonRejected => 'Rejected after payment';

  @override
  String get needsReviewReasonCoverage => 'Already covered by another request';

  @override
  String get needsReviewReasonDelegateDeleted =>
      'Delegate deleted after payment';

  @override
  String get needsReviewReasonLateEvent =>
      'Late Paymob event on a paid request';

  @override
  String get needsReviewReasonApplyFailed => 'Subscription not applied';

  @override
  String get needsReviewReasonAutoApprove => 'Auto-approval stopped';

  @override
  String get needsReviewReasonSuperseded => 'Payment on an old checkout';

  @override
  String get needsReviewReasonUnknown => 'Needs review';

  @override
  String get regTitle => 'Attendance correction';

  @override
  String get regSend => 'Send request';

  @override
  String get regDay => 'Day';

  @override
  String get regDayHelper => 'Within the last 7 days';

  @override
  String get regSession => 'Session';

  @override
  String get regNoSession => 'No attendance recorded on this day';

  @override
  String get regNoCheckOut => 'no check-out';

  @override
  String regRecordedNow(String times) {
    return 'Recorded: $times';
  }

  @override
  String get regCheckIn => 'Check-in time';

  @override
  String get regCheckOut => 'Check-out time';

  @override
  String get regPickTime => 'Pick a time';

  @override
  String get regReason => 'Reason';

  @override
  String get regAttach => 'Attach a photo (optional)';

  @override
  String get regAttachChange => 'Change photo';

  @override
  String get regRecorded => 'Recorded';

  @override
  String get regRequested => 'Requested';

  @override
  String get regNothing => 'No attendance';

  @override
  String get regStatusPending => 'Pending';

  @override
  String get regStatusApproved => 'Approved';

  @override
  String get regStatusRejected => 'Rejected';

  @override
  String get regStatusCancelled => 'Cancelled';

  @override
  String get regSent => 'Correction request sent';

  @override
  String get regFailed => 'Could not complete the request. Try again.';

  @override
  String get regNeedTimes => 'Pick the check-in and check-out times';

  @override
  String get regOutBeforeIn => 'Check-out must be after check-in';

  @override
  String get regFuture => 'You cannot request a time that has not come yet';

  @override
  String get regNeedReason => 'Write the reason';

  @override
  String get regNoChange => 'The requested times are the recorded ones';

  @override
  String get regSection => 'Attendance corrections';

  @override
  String get regCancel => 'Cancel request';

  @override
  String get regCancelConfirm => 'Cancel this correction request?';

  @override
  String get regCancelBody =>
      'You can send a new request for the same day after cancelling.';

  @override
  String get regCancelled => 'Request cancelled';

  @override
  String regReviewedBy(String name) {
    return 'Reviewed by $name';
  }

  @override
  String regRejectNote(String note) {
    return 'Rejection reason: $note';
  }

  @override
  String get regApprove => 'Approve';

  @override
  String get regReject => 'Reject';

  @override
  String get regRejectTitle => 'Reject attendance correction';

  @override
  String get regRejectField => 'Rejection reason';

  @override
  String get regRejectConfirm => 'Reject request';

  @override
  String get regApproveTitle => 'Approve this attendance correction?';

  @override
  String regApproveBody(String name, String day) {
    return '$name\'s attendance on $day will be set to the requested times and recorded in the adjustments log.';
  }

  @override
  String get regApproveConfirm => 'Approve and correct';

  @override
  String get regApproved => 'Request approved and attendance corrected';

  @override
  String get regRejected => 'Request rejected';

  @override
  String get regHrEmpty => 'No requests in this filter';

  @override
  String get regViewAttachment => 'View attachment';

  @override
  String get regAttachmentFailed => 'Could not open the attachment';

  @override
  String get regLoadFailed => 'Could not load attendance correction requests';

  @override
  String get regNewRequest => 'Correct attendance';

  @override
  String get regTabDelegate => 'Attendance corrections';

  @override
  String get regTabLeaves => 'Leaves and excuses';

  @override
  String get regTabHrRequests => 'Correction requests';

  @override
  String get regTabHrLog => 'Adjustments log';

  @override
  String get regEmptyDelegate => 'No attendance correction requests yet';

  @override
  String get taskChecklistTitle => 'Checklist';

  @override
  String taskChecklistCount(int count) {
    return '$count of 20 steps';
  }

  @override
  String get taskChecklistAddStep => 'Add step';

  @override
  String taskChecklistStepLabel(int number) {
    return 'Step $number';
  }

  @override
  String get taskChecklistRemoveStep => 'Remove step';

  @override
  String get taskChecklistReorderStep => 'Drag to reorder';

  @override
  String get taskChecklistRequireAll => 'All steps before «Done»';

  @override
  String get taskChecklistRequireAllHint =>
      'The delegate can finish the task only after checking every step';

  @override
  String taskChecklistDoneAt(String time) {
    return 'Done $time';
  }

  @override
  String taskChecklistStepsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps left. Check every step to finish the task',
      one: '1 step left. Check every step to finish the task',
    );
    return '$_temp0';
  }

  @override
  String get taskChecklistSharedHint =>
      'Steps are for tasks sent to one delegate';

  @override
  String get taskChecklistMaxReached => '20 steps at most';

  @override
  String get taskChecklistSaveFailed => 'The step was not saved. Try again';

  @override
  String taskChecklistProgressLabel(int done, int total) {
    return '$done of $total steps done';
  }

  @override
  String get helpVideosTitle => 'App guide';

  @override
  String get helpVideosNewSection => 'New in the app';

  @override
  String get helpVideosNewLabel => 'New';

  @override
  String get helpVideosForSupervisor => 'For supervisors';

  @override
  String get helpVideosForDelegate => 'For delegates';

  @override
  String helpVideosStepsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String get helpVideosSteps => 'Steps';

  @override
  String get helpVideosRelated => 'More on this topic';

  @override
  String get helpVideosOpenScreen => 'Open the screen';

  @override
  String get helpVideosOther => 'Other topics';

  @override
  String get helpVideosEmpty => 'No guide videos yet';

  @override
  String get helpVideosEmptyBody =>
      'A new video shows here as soon as it is out.';

  @override
  String get helpVideosLoadFailed => 'The videos did not load';

  @override
  String get helpVideosPlaybackFailed => 'The video did not play';

  @override
  String get helpVideosCheckConnection => 'Check the connection and try again.';

  @override
  String get helpVideosNotOnWeb => 'The video plays in the mobile app.';

  @override
  String get helpVideosWatch => 'Watch the video';

  @override
  String get notifKindGuide => 'Guide';

  @override
  String get supervisorTabLeaves => 'Leaves and excuses';

  @override
  String get supervisorTabSubscriptions => 'Delegate subscriptions';

  @override
  String get supervisorTabUnbinds => 'Unlink';

  @override
  String get supervisorStatAttempts => 'Attempts';

  @override
  String get supervisorTabBinding => 'Linked devices';

  @override
  String filterPendingCount(String count) {
    return 'Under review $count';
  }

  @override
  String filterApprovedCount(String count) {
    return 'Approved $count';
  }

  @override
  String filterRejectedCount(String count) {
    return 'Rejected $count';
  }

  @override
  String filterAllCount(String count) {
    return 'All $count';
  }

  @override
  String filterTodayCount(String count) {
    return 'Today $count';
  }

  @override
  String filterBoundCount(String count) {
    return 'Linked $count';
  }

  @override
  String filterUnboundCount(String count) {
    return 'Available $count';
  }

  @override
  String get supervisorPhotosTitle => 'Photo system';

  @override
  String get supervisorTabPhotoPermissions => 'Photo permissions';

  @override
  String get supervisorAttendanceLog => 'Attendance log';

  @override
  String get supervisorSearchDelegate => 'Search by delegate name';

  @override
  String get supervisorFilterTooltip => 'Filter';

  @override
  String get supervisorExportTooltip => 'Export to Excel';

  @override
  String get supervisorPreviousDay => 'Previous day';

  @override
  String get supervisorNextDay => 'Next day';

  @override
  String get supervisorPickDay => 'Pick a day';

  @override
  String get supervisorThisMonth => 'This month';

  @override
  String get supervisorPermissionWaiting => 'Waiting for approval';

  @override
  String get supervisorCheckIn => 'Check-in';

  @override
  String get supervisorCheckOut => 'Check-out';

  @override
  String supervisorAdjustedBy(String name) {
    return 'By $name';
  }

  @override
  String get supervisorApprovedBy => 'Approved by: ';

  @override
  String get supervisorSecurityCheck => 'Security check of the record';

  @override
  String get supervisorGeofenceCheck => 'Check-in location check';

  @override
  String supervisorBranchesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count branches',
      one: '1 branch',
      zero: 'No branches',
    );
    return '$_temp0';
  }

  @override
  String filterPresentCount(String count) {
    return 'Present $count';
  }

  @override
  String filterDepartedCount(String count) {
    return 'Checked out $count';
  }

  @override
  String filterAbsentCount(String count) {
    return 'Absent $count';
  }

  @override
  String filterLeaveCount(String count) {
    return 'On leave $count';
  }

  @override
  String filterViolationCount(String count) {
    return 'Violations $count';
  }

  @override
  String filterActiveCount(String count) {
    return 'Active $count';
  }

  @override
  String filterWaitingCount(String count) {
    return 'Pending $count';
  }

  @override
  String filterExpiredCount(String count) {
    return 'Expired $count';
  }

  @override
  String get supervisorAllDelegates => 'All delegates';

  @override
  String get sppPermissionTitle => 'Photo permission';

  @override
  String get afPeriodToday => 'Today';

  @override
  String get afPeriodLast7 => 'Last 7 days';

  @override
  String get afPeriodLast30 => 'Last 30 days';

  @override
  String get afPeriodCustom => 'Custom period…';

  @override
  String afPeriodRange(String from, String to) {
    return '$from to $to';
  }

  @override
  String get afPeriodTooltip => 'Choose the period';

  @override
  String afPeriodPickerHelp(int days) {
    return 'Choose a period of up to $days days';
  }

  @override
  String afPeriodTooLong(int days) {
    return 'The period is longer than $days days. Choose a shorter one.';
  }

  @override
  String afPeriodNote(String period) {
    return 'List, search, export, delegates and devices cover: $period';
  }

  @override
  String get afLoadError => 'Could not load the fraud log';

  @override
  String afIncidentDaysInPeriod(String days, String period) {
    return ', with location spoofing recorded for the delegate on separate days: $days, in the period: $period';
  }

  @override
  String afFraudDaysInPeriod(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return 'Spoofing detected on $count distinct $_temp0 in the shown period';
  }

  @override
  String get msrCompanyCode => 'Company code';

  @override
  String get msrCompanyCodeHint => 'Example: 4818';

  @override
  String get msrClear => 'Clear';

  @override
  String get msrSearchCompany => 'Find company';

  @override
  String get msrDelegateName => 'Delegate name';

  @override
  String get msrDelegateNameHint => 'Example: Ahmed Mohamed';

  @override
  String get msrPhone => 'Mobile number';

  @override
  String get msrOptional => 'Optional';

  @override
  String get msrSearchDelegate => 'Find delegate';

  @override
  String get msrTitle => 'Search';

  @override
  String get msrResults => 'Results';

  @override
  String get msrNotSearched => 'No search yet';

  @override
  String get msrUseFields => 'Use the search fields above';

  @override
  String get msrSearching => 'Searching...';

  @override
  String get msrNoCompanies => 'No matching companies';

  @override
  String get msrNoDelegates => 'No matching delegates';

  @override
  String get msrError => 'Something went wrong';

  @override
  String get msrEnterCompanyCode => 'Enter the company code';

  @override
  String get msrEnterDelegate => 'Enter the delegate name or mobile number';

  @override
  String get msrNoOrgError => 'Error: the organization was not found';

  @override
  String get msrNoOrg => 'The organization was not found';

  @override
  String get msrSignInAgain => 'Please sign in again';

  @override
  String get msrClearSearch => 'Clear search';

  @override
  String get msrCompany => 'Company';

  @override
  String get msrDelegate => 'Delegate';

  @override
  String get msrDeferredPayment => 'Deferred payment';

  @override
  String msrResultsCount(String count) {
    return 'Results: $count';
  }

  @override
  String msrFoundCompanies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count companies found',
      one: '1 company found',
    );
    return '$_temp0';
  }

  @override
  String msrFoundDelegates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegates found',
      one: '1 delegate found',
    );
    return '$_temp0';
  }

  @override
  String msrQuery(String query) {
    return 'Search: \"$query\"';
  }

  @override
  String msrCode(String code) {
    return 'Code: $code';
  }

  @override
  String msrDelegatesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count delegates',
      one: '1 delegate',
    );
    return '$_temp0';
  }

  @override
  String get tableViolation => 'Violation';

  @override
  String get tableAmount => 'Amount';

  @override
  String get tableRecordedBy => 'Recorded by';

  @override
  String get tableTask => 'Task';

  @override
  String get tableApprovedBy => 'Approved by';

  @override
  String tableDateRange(String start, String end) {
    return '$start → $end';
  }

  @override
  String get bmmPendingPhotos => 'Pending photo requests';

  @override
  String get bmmPendingPenalties => 'Penalties waiting for your approval';

  @override
  String get bmmOpenTasks => 'Open tasks';

  @override
  String get bmmNoPendingPenalties => 'No penalties waiting for you';

  @override
  String get bmmNoOpenTasks => 'No open tasks';

  @override
  String get taskCreatedColumn => 'Created';

  @override
  String bmmRequestsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests',
      one: '1 request',
    );
    return '$_temp0';
  }

  @override
  String bmmPenaltiesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count penalties',
      one: '1 penalty',
    );
    return '$_temp0';
  }

  @override
  String bmmTasksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return '$_temp0';
  }

  @override
  String get permReportTitle => 'Photo permissions billing report';

  @override
  String get permReportActiveCompanies => 'Active companies';

  @override
  String get permReportTotalDeduction => 'Total deduction';

  @override
  String get permReportDetails => 'Active permissions';

  @override
  String get permReportMonthlyValue => 'Monthly permission fee';

  @override
  String get permReportEmpty =>
      'No companies have active photo permissions right now.';

  @override
  String get permReportExport => 'Export to Excel';

  @override
  String get permReportExportFailed =>
      'Could not export the report. Please try again later.';

  @override
  String get permReportShareText => 'Company photo permissions billing report';

  @override
  String get permReportCsvHeader =>
      'Company name,Company code,Monthly subscription';

  @override
  String get penCreatedDone => 'Violation recorded.';

  @override
  String get penUpdatedDone => 'Violation saved.';

  @override
  String get penStatusUpdatedDone => 'Violation status updated.';

  @override
  String get penDeletedDone => 'Violation deleted.';

  @override
  String penSavedUploadsFailed(int count) {
    return 'Violation saved, but some attachments did not upload ($count). Open it and edit it to add them.';
  }

  @override
  String get sndTitle => 'Send notification';

  @override
  String get sndTabNew => 'New notification';

  @override
  String get sndTabSent => 'Sent';

  @override
  String get sndTemplates => 'Quick templates';

  @override
  String get sndTplUpdate => 'Required update';

  @override
  String get sndTplRelease => 'New version';

  @override
  String get sndTplMaintenance => 'Scheduled maintenance';

  @override
  String get sndTplNotice => 'Staff notice';

  @override
  String get sndType => 'Type';

  @override
  String get sndTypeUpdate => 'Update';

  @override
  String get sndTypeAnnouncement => 'Notice';

  @override
  String get sndTypeAlert => 'Alert';

  @override
  String get sndFieldTitle => 'Notification title';

  @override
  String get sndFieldBody => 'Notification text';

  @override
  String get sndTitleRequired => 'Enter the notification title';

  @override
  String get sndBodyRequired => 'Enter the notification text';

  @override
  String get sndAudience => 'Send to';

  @override
  String get sndAllApp => 'All app users';

  @override
  String get sndAllCompany => 'Everyone in your company';

  @override
  String get sndAllOrg => 'Everyone in your organization';

  @override
  String get sndByRole => 'One job role';

  @override
  String get sndByOrg => 'One organization';

  @override
  String get sndByUser => 'One person, by phone number';

  @override
  String get sndRole => 'Job role';

  @override
  String get sndRoleDelegates => 'Delegates and promoters';

  @override
  String get sndRoleSupervisors => 'Supervisors';

  @override
  String get sndRoleMarketing => 'Branch marketing';

  @override
  String get sndRoleAdmins => 'Company admins';

  @override
  String get sndPhoneRequired => 'Enter the phone number';

  @override
  String get sndSendingNow => 'Sending…';

  @override
  String get sndConfirmTitle => 'Send this notification?';

  @override
  String sndConfirmBody(String audience) {
    return 'It goes to: $audience. It cannot be undone.';
  }

  @override
  String get sndNobody => 'No one matches this choice within your scope.';

  @override
  String sndSentTo(String audience) {
    return 'Notification sent to $audience';
  }

  @override
  String get sndPreview => 'Preview';

  @override
  String get sndPreviewHint => 'How it looks on a phone';

  @override
  String get sndPreviewTitle => 'The title shows here';

  @override
  String get sndPreviewBody => 'The text shows here';

  @override
  String get sndAppName => 'Tashil';

  @override
  String get sndNow => 'now';

  @override
  String get sndUpdateNow => 'Update now';

  @override
  String get sndLoadError => 'Couldn\'t load the sent notifications';

  @override
  String get sndEmpty => 'Nothing sent yet';

  @override
  String get sndEmptyHint =>
      'Notifications you send show here, ready to send again.';

  @override
  String get sndUntitled => 'No title';

  @override
  String get sndTo => 'To';

  @override
  String get sndBy => 'Sent by';

  @override
  String get sndDate => 'Sent on';

  @override
  String get sndResend => 'Send again';

  @override
  String get sndDetails => 'Notification details';

  @override
  String get sndErrGlobalOnly =>
      'Only top management and technical support can send to all users.';

  @override
  String get sndErrType =>
      'Only top management and technical support can send app update notifications.';

  @override
  String get sndErrScope =>
      'You can\'t send outside your company or organization.';

  @override
  String get sndErrRole => 'You don\'t have permission to send notifications.';

  @override
  String get sndErrNotFound => 'No user with this number in your scope.';

  @override
  String get sndErrPhone => 'The phone number is not valid.';

  @override
  String get sndErrTooMany =>
      'Too many recipients for one send. Choose a smaller group.';

  @override
  String get sndErrTooLong => 'The title or the text is too long.';

  @override
  String get sndErrDenied => 'You don\'t have permission for this send.';

  @override
  String get sndErrSignIn => 'Please sign in again.';

  @override
  String get sndErrNetwork =>
      'Couldn\'t reach the server. Check your connection and try again.';

  @override
  String get sndErrFailed => 'Couldn\'t send the notification. Try again.';

  @override
  String get ctAssigneeTitle => 'Choose who gets the task';

  @override
  String get ctAssigneeSearch => 'Search by name';

  @override
  String get ctAssigneeEmpty => 'No matching people or teams';

  @override
  String get ctTeams => 'Teams';

  @override
  String get ctBranchMarketing => 'Branch marketing';

  @override
  String get ctPromotionMarketing => 'Promotion marketing';

  @override
  String get ctDelegates => 'Delegates';

  @override
  String get ctTeamBranchMarketing => 'Branch marketing team';

  @override
  String get ctTeamPromotion => 'Promotion marketing team';

  @override
  String get ctAllSupervisors => 'All company supervisors';

  @override
  String get ctAllDelegatesHint => 'Every delegate in the company';

  @override
  String get ctAllStaffHint => 'Everyone in this team';

  @override
  String get ctFieldDelegate => 'Field delegate';

  @override
  String get ctBranchMarketer => 'Branch marketing staff';

  @override
  String get ctPromotionMarketer => 'Promotion marketing staff';

  @override
  String get salaryEstimated => 'Estimate';

  @override
  String get salaryEstimateNote =>
      'This is an estimate. HR sets the final amount at the end of the month';

  @override
  String get salaryPreviousMonthNote =>
      'Estimate, it may differ from what was paid';

  @override
  String get salaryLoadFailedBody => 'It\'s not you. Try again in a minute';

  @override
  String get salaryExpectedNet => 'Expected net pay';

  @override
  String get salaryAttendedDays => 'Days worked';

  @override
  String get salaryWorkHours => 'Hours worked';

  @override
  String get salaryPaidLeave => 'Paid leave';

  @override
  String get salaryUnpaidLeave => 'Unpaid leave';

  @override
  String get salaryAbsence => 'Absence';

  @override
  String get salaryPenalties => 'Penalties to be deducted';

  @override
  String salaryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String salaryForgottenDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count days have no check-out, so their hours are not counted until HR records them. Talk to your supervisor',
      one:
          '1 day has no check-out, so its hours are not counted until HR records them. Talk to your supervisor',
    );
    return '$_temp0';
  }

  @override
  String get addChoiceQuestion => 'Where will the delegate work?';

  @override
  String get addChoiceHint =>
      'Pick the place first, then we open the papers it needs.';

  @override
  String get addChoiceFathallaTitle => 'Fathalla Market';

  @override
  String get addChoiceFathallaSubtitle =>
      'The same papers and steps as the Fathalla website';

  @override
  String get addChoiceFathallaPapers =>
      '7 papers, two of them receipts with a code';

  @override
  String get addChoiceFathallaReview =>
      'The Fathalla admin reviews the request';

  @override
  String get addChoiceFathallaAttendance => 'Attendance by QR code';

  @override
  String get addChoiceFathallaNotRegistered =>
      'Your company is not registered in Fathalla yet. The Fathalla admin has to register it first.';

  @override
  String get addChoiceGeneralTitle => 'Other chains';

  @override
  String get addChoiceGeneralSubtitle =>
      'Your company\'s other chains, without Fathalla';

  @override
  String get addChoiceGeneralPapers =>
      'A personal photo and both sides of the ID card';

  @override
  String get addChoiceGeneralAttendance => 'Attendance by location';

  @override
  String get addChoiceGeneralNoChains =>
      'Your company has no chain other than Fathalla. Add a chain to the company first.';

  @override
  String get addChoiceNote =>
      'A delegate added from «Other chains» is not added to Fathalla.';

  @override
  String get addChoiceLoadFailed => 'Couldn\'t load your company\'s chains';

  @override
  String get addChoiceLoadFailedHint => 'Check your connection and try again.';

  @override
  String get fatTitle => 'Fathalla Market papers';

  @override
  String get fatStepInfo => 'Delegate details';

  @override
  String get fatStepPapers => 'Papers';

  @override
  String get fatStepReview => 'Review';

  @override
  String fatStepOf(int step) {
    return 'Step $step of 3';
  }

  @override
  String get fatFirstName => 'First name';

  @override
  String get fatMiddleName => 'Middle name';

  @override
  String get fatLastName => 'Last name';

  @override
  String get fatMotherName => 'Mother\'s name';

  @override
  String get fatNationalId => 'National ID or Emirates ID';

  @override
  String get fatNationalIdHint =>
      'With an Emirates ID the middle name, mother\'s name and city are optional';

  @override
  String get fatPhone => 'Mobile number';

  @override
  String get fatPhoneHint => 'Used to sign in to the app';

  @override
  String get fatPhoneInvalid =>
      'Enter an 11-digit Egyptian number starting with 01, or a UAE number starting with 05';

  @override
  String get fatGender => 'Gender';

  @override
  String get fatCity => 'City';

  @override
  String get fatCityHint => 'Choose the city';

  @override
  String get fatFieldRequired => 'This field is required';

  @override
  String get fatNameShort => 'At least 2 letters';

  @override
  String get fatDraftNote => 'Your draft is saved on this phone as you go';

  @override
  String get fatDraftRestored => 'We restored your unfinished draft';

  @override
  String get fatDraftDiscard => 'Clear draft';

  @override
  String get fatDraftDiscardTitle => 'Clear the draft?';

  @override
  String get fatDraftDiscardBody =>
      'The details and papers you added will be removed from this phone.';

  @override
  String get fatNextPapers => 'Next: papers';

  @override
  String get fatNextReview => 'Next: review';

  @override
  String get fatPrevious => 'Back';

  @override
  String get fatSend => 'Send request';

  @override
  String fatPapersReady(int ready) {
    return '$ready of 7 papers ready';
  }

  @override
  String get fatPapersTypes => 'Images or PDF';

  @override
  String get fatPaperPhoto => 'Personal photo';

  @override
  String get fatPaperPhotoHint => 'White background, clear face';

  @override
  String get fatPaperId => 'ID card';

  @override
  String get fatPaperIdHint => 'Front and back in one file';

  @override
  String get fatPaperAuth => 'Authorization letter';

  @override
  String get fatPaperAuthHint => 'A signed authorization';

  @override
  String get fatPaperInsurance => 'Insurance';

  @override
  String get fatPaperOneOf => 'Choose one paper';

  @override
  String get fatInsuranceLetter => 'Letter';

  @override
  String get fatInsuranceS1 => 'S1';

  @override
  String get fatPaperHealth => 'Health certificate';

  @override
  String get fatHealthCertificate => 'Certificate';

  @override
  String get fatHealthReceipt => 'Receipt';

  @override
  String get fatPaperReceipt => 'Payment receipt';

  @override
  String get fatPaperReceiptHint => 'Who pays?';

  @override
  String get fatPaysDelegate => 'Delegate';

  @override
  String get fatPaysCompany => 'Company';

  @override
  String get fatPaysCompanyNote =>
      'The amount is deducted from the company\'s account. No receipt or number is needed.';

  @override
  String get fatPaperElectronic => 'Electronic payment receipt';

  @override
  String get fatPaperElectronicHint => 'For every new delegate';

  @override
  String fatAmount(String amount) {
    return 'Amount: $amount';
  }

  @override
  String get fatReceiptNumber => 'Receipt number';

  @override
  String get fatReceiptNumberHint => 'Digits only';

  @override
  String get fatCodeSame => 'The two receipt numbers must be different';

  @override
  String get fatOptional => 'Optional';

  @override
  String get fatAttach => 'Attach file';

  @override
  String fatAttachFor(String paper) {
    return 'Attach $paper';
  }

  @override
  String get fatReplace => 'Replace';

  @override
  String fatRemoveFor(String paper) {
    return 'Remove $paper';
  }

  @override
  String get fatFromCamera => 'Take a photo';

  @override
  String get fatFromGallery => 'Photo from the gallery';

  @override
  String get fatFromFiles => 'PDF or image file';

  @override
  String get fatPaperMissing => 'This paper is required';

  @override
  String get fatFileType =>
      'The file must be an image (JPG, PNG or WEBP) or a PDF';

  @override
  String fatFileSize(int mb) {
    return 'The file is larger than $mb MB';
  }

  @override
  String get fatFileEmpty => 'The file is empty or cannot be read';

  @override
  String get fatPickFailed =>
      'We couldn\'t open the file. Check the camera or photos permission.';

  @override
  String get fatFixPapers => 'Complete the missing papers first';

  @override
  String get fatReviewInfo => 'Details';

  @override
  String get fatReviewName => 'Name';

  @override
  String fatReviewPapers(int count) {
    return 'Papers: $count of 7';
  }

  @override
  String get fatEdit => 'Edit';

  @override
  String get fatNotAttached => 'Not attached';

  @override
  String fatNumber(String code) {
    return 'No. $code';
  }

  @override
  String get fatTotalReceipts => 'Receipts total';

  @override
  String get fatReviewNote =>
      'The request goes to the Fathalla admin for review.';

  @override
  String get fatSending => 'Uploading the papers and sending the request…';

  @override
  String get fatSent => 'The request was sent to the Fathalla admin';

  @override
  String get fatSentEarlier =>
      'The request had already been sent by your earlier try, with the details and papers it had then';

  @override
  String get fatMaintenance =>
      'Fathalla is paused for maintenance. Your draft is saved, try again later.';

  @override
  String get fatCompanyMissing =>
      'Your company is not registered with Fathalla yet. The Fathalla admin must register it first.';

  @override
  String get fatUploadFailed =>
      'The upload did not finish. Check your connection and try again.';

  @override
  String get fatUnconfirmed =>
      'The connection dropped while sending. Press Send request again; it will not be sent twice.';

  @override
  String get fatReviewDeducted => 'Charged to the company';

  @override
  String get fatTab => 'Fathalla';

  @override
  String get fatSearch => 'Search by delegate name or code';

  @override
  String fatFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String fatFilterFix(int count) {
    return 'Changes needed ($count)';
  }

  @override
  String fatFilterPending(int count) {
    return 'In review ($count)';
  }

  @override
  String get fatStatusPending => 'In review';

  @override
  String get fatStatusFix => 'Changes needed';

  @override
  String get fatStatusApproved => 'Approved';

  @override
  String get fatStatusRejected => 'Rejected';

  @override
  String get fatStatusCancelled => 'Cancelled';

  @override
  String get fatStatusOther => 'Other status';

  @override
  String get fatActionCreate => 'New delegate';

  @override
  String get fatActionUpdate => 'Change of details or papers';

  @override
  String get fatActionSuspend => 'Suspend delegate';

  @override
  String get fatActionActivate => 'Reactivate delegate';

  @override
  String get fatActionDelete => 'Remove delegate';

  @override
  String get fatActionNewCard => 'New card';

  @override
  String get fatActionLostCard => 'Replacement card';

  @override
  String get fatActionOther => 'Request';

  @override
  String fatAdminReason(String reason) {
    return 'Admin: $reason';
  }

  @override
  String get fatFixAndResend => 'Fix and resend';

  @override
  String get fatNoRequests => 'No requests at Fathalla';

  @override
  String get fatNoRequestsHint =>
      'Requests you send to the Fathalla admin appear here.';

  @override
  String get fatNoMatches => 'No requests match';

  @override
  String get fatLoadFailed =>
      'Could not load the requests. Check the connection and try again.';

  @override
  String get fatCancelRequest => 'Cancel request';

  @override
  String get fatCancelTitle => 'Cancel this request?';

  @override
  String get fatCancelBody =>
      'The Fathalla admin will no longer see this request.';

  @override
  String get fatCancelCreateBody =>
      'The delegate and the papers are removed from Fathalla. You would have to apply again.';

  @override
  String get fatKeepRequest => 'Keep it';

  @override
  String get fatCancelled => 'Request cancelled';

  @override
  String get fatEditTitle => 'Edit request';

  @override
  String get fatUpdateTitle => 'Change details or papers';

  @override
  String get fatAdminAsked => 'The Fathalla admin asked for changes';

  @override
  String get fatNeedsChange => 'Needs a change';

  @override
  String get fatOtherPapers => 'Other papers';

  @override
  String get fatAllPapers => 'Papers';

  @override
  String get fatEditInfo => 'Edit details';

  @override
  String get fatPaperStored => 'On file at Fathalla';

  @override
  String fatPaperRefused(String reason) {
    return 'Refused: $reason';
  }

  @override
  String get fatPaperRefusedNoReason => 'The admin refused this paper';

  @override
  String get fatPaperNeedsNew => 'Attach a new file for this paper';

  @override
  String fatChangeFor(String paper) {
    return 'Change $paper';
  }

  @override
  String get fatResend => 'Send again';

  @override
  String get fatNothingChanged => 'Nothing has changed yet';

  @override
  String get fatAlreadyChanged => 'This change is already at Fathalla.';

  @override
  String get fatResent => 'The request is back with the Fathalla admin';

  @override
  String get fatLostTitle => 'Replacement card';

  @override
  String get fatLostReceipt => 'Replacement card receipt';

  @override
  String get fatDelegateSection => 'Requests to the Fathalla admin';

  @override
  String get fatDelegateSectionHint =>
      'They take effect after the Fathalla admin approves';

  @override
  String get fatDoUpdate => 'Change details or papers';

  @override
  String get fatDoNewCard => 'New card';

  @override
  String get fatDoLostCard => 'Replacement card';

  @override
  String get fatDoSuspend => 'Suspend delegate';

  @override
  String get fatDoActivate => 'Reactivate delegate';

  @override
  String get fatDoDelete => 'Remove delegate';

  @override
  String get fatAskNewCard => 'Ask for a new card?';

  @override
  String get fatAskSuspend => 'Ask to suspend the delegate?';

  @override
  String get fatAskActivate => 'Ask to reactivate the delegate?';

  @override
  String get fatAskDelete => 'Ask to remove the delegate?';

  @override
  String get fatAskBody =>
      'The request goes to the Fathalla admin and takes effect only after approval.';

  @override
  String get fatAskDeleteBody =>
      'After the Fathalla admin approves, the delegate is removed from Fathalla only and stays in any other chain.';

  @override
  String get fatReasonOptional => 'Reason (optional)';

  @override
  String fatOpenRequestNote(String action, String status) {
    return 'Open request: $action · $status';
  }

  @override
  String get fatOpenRequest =>
      'This delegate already has an open request. Follow it in Requests, on the Fathalla tab.';

  @override
  String get fatRequestClosed =>
      'This request was already decided or cancelled.';

  @override
  String get fatNoAccess =>
      'Your account has no access to the company\'s Fathalla requests. Ask the Fathalla admin to check it.';

  @override
  String get fatFollowupUnconfirmed =>
      'The connection dropped while sending. Check the request on the Fathalla tab before sending again.';

  @override
  String get fatFollowupMaintenance =>
      'Fathalla is closed for maintenance. Try again later.';

  @override
  String get fatSendPapers => 'Send Fathalla papers';

  @override
  String get fatSendPapersHint =>
      'This delegate is not at Fathalla. Send the papers to the Fathalla admin; work in the other chains goes on.';

  @override
  String get fatAlreadyThere => 'This delegate is already at Fathalla.';

  @override
  String get fatNotActive =>
      'The delegate must be active in one of the company\'s chains first.';

  @override
  String get fatBadNationalId =>
      'The delegate\'s stored national ID is not valid. Ask technical support to correct it first.';

  @override
  String get fatBadPhone =>
      'The delegate\'s stored mobile number is not valid. Correct it in the delegate\'s details first.';

  @override
  String get fatJustRemoved =>
      'This delegate was just removed from Fathalla. Try again in 10 minutes.';

  @override
  String get fatOldAccount =>
      'This delegate has another account in your company. Ask technical support to check it first.';

  @override
  String get fatSentByOther =>
      'Another supervisor in your company already sent this delegate\'s papers to Fathalla. Your draft is kept.';

  @override
  String get fatIdentityLocked =>
      'As stored for the delegate; it is not changed here';

  @override
  String get fatWhereEdit => 'Edit what?';

  @override
  String get fatWhereDelete => 'Remove from where?';

  @override
  String get fatWhereBase => 'Fathalla only';

  @override
  String get fatWhereBaseEdit =>
      'Details or papers, after the Fathalla admin approves';

  @override
  String get fatWhereBaseDelete => 'The delegate stays in the other chains';

  @override
  String get fatWhereAll => 'All chains';

  @override
  String get fatWhereAllEdit => 'Name, mobile and photos in every chain';

  @override
  String get fatWhereAllDelete =>
      'Removed from the company for good, Fathalla included';

  @override
  String get inviteSignupTitle => 'New supervisor account';

  @override
  String inviteSignupIntro(String company) {
    return '$company invited you to be a supervisor on Tashil.';
  }

  @override
  String get invitePhone => 'Your mobile number';

  @override
  String get inviteSendCode => 'Send me the code';

  @override
  String get inviteResendCode => 'Send another code';

  @override
  String get inviteCodeSentWhatsApp =>
      'We sent a 6-digit code on WhatsApp. It works for 10 minutes.';

  @override
  String get inviteCodeSentSms =>
      'We sent a 6-digit code by SMS. It works for 10 minutes.';

  @override
  String get inviteCode => 'Confirmation code';

  @override
  String get inviteCodeRequired => 'Enter the 6-digit code.';

  @override
  String get inviteNameRequired => 'Enter your name.';

  @override
  String get invitePasswordMismatch => 'The passwords do not match.';

  @override
  String get inviteSave => 'Create the account';

  @override
  String get inviteSaving => 'Creating the account…';

  @override
  String get inviteSignupDoneTitle => 'Your account is ready';

  @override
  String inviteSignupDone(String phone) {
    return 'Sign in with $phone and the password you chose.';
  }

  @override
  String get inviteSignupWeb => 'Opening the sign-up page.';

  @override
  String get inviteSignupOpenWeb => 'Open the sign-up page';

  @override
  String get inviteErrorUsed => 'This invitation was already used.';

  @override
  String get inviteErrorExpired =>
      'This invitation no longer works. Ask for a new one.';

  @override
  String get inviteErrorNotFound => 'This invitation does not exist.';

  @override
  String get inviteErrorCodeWrong => 'The code is wrong.';

  @override
  String get inviteErrorCodeExpired => 'The code expired. Ask for a new one.';

  @override
  String get inviteErrorCodeLocked =>
      'Too many wrong tries. Ask for a new code.';

  @override
  String get inviteErrorRateLimited => 'Too many tries. Try again in an hour.';

  @override
  String get inviteErrorPhoneTaken => 'This number already has an account.';

  @override
  String get inviteErrorWeakPassword =>
      'Use a password of at least 8 characters.';

  @override
  String get inviteErrorSendFailed =>
      'We could not send the code. Try again in a while.';

  @override
  String get inviteErrorSignIn =>
      'We could not finish with this password. Try again or contact support.';

  @override
  String get inviteErrorNetwork =>
      'The connection is weak or offline. Try again.';

  @override
  String get inviteErrorGeneric =>
      'We could not finish the sign-up. Try again.';

  @override
  String get resetSentLinkOrCode =>
      'If this number is registered, you will get a link by email, or a code on your phone if your account has no email.';

  @override
  String get resetHaveCode => 'I have a code';

  @override
  String get inviteBackToApp => 'Open the app';
}
