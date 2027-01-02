// ignore_for_file: text_direction_code_point_in_literal
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'HR System'**
  String get adminMenuHrSystem;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Photos and photo permissions'**
  String get adminMenuPhotosAndPermissions;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Delegate sessions and forced logout'**
  String get adminMenuSessionControl;

  /// TAS-1011 app bar title of the super admin session control screen
  ///
  /// In en, this message translates to:
  /// **'Sessions and forced logout'**
  String get adminSessionControlTitle;

  /// TAS-1011 app bar subtitle of the super admin session control screen
  ///
  /// In en, this message translates to:
  /// **'Direct admin control to make delegates verify again'**
  String get adminSessionControlSubtitle;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Delegates — edit and suspend'**
  String get adminMenuManageDelegates;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Manage suggestions'**
  String get adminMenuFeedbacks;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Send a new notification'**
  String get adminMenuSendNotification;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Photo permissions report'**
  String get adminMenuPermissionsReport;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Collections and invoices'**
  String get adminMenuCollections;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Wallets and dues'**
  String get adminMenuWallets;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Tasks management'**
  String get adminMenuTasksManagement;

  /// TAS-953 admin header menu item
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get adminMenuSearch;

  /// App title
  ///
  /// In en, this message translates to:
  /// **'Tashil'**
  String get appTitle;

  /// Employees app subtitle
  ///
  /// In en, this message translates to:
  /// **'Employees App'**
  String get delegateApp;

  /// Login label
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// Logout label
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// Login subtitle
  ///
  /// In en, this message translates to:
  /// **'Welcome back, please enter your details'**
  String get loginToContinue;

  /// Login success snackbar
  ///
  /// In en, this message translates to:
  /// **'Login Successful!'**
  String get loginSuccessful;

  /// Login button text
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginButton;

  /// Mobile number field label
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get mobileNumber;

  /// Password field label
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// Mother name field label
  ///
  /// In en, this message translates to:
  /// **'Mother\'s Name'**
  String get motherName;

  /// Mobile validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter mobile number'**
  String get enterMobileNumber;

  /// Password validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter password'**
  String get enterPassword;

  /// Delegate login national ID field label
  ///
  /// In en, this message translates to:
  /// **'National ID / Emirates ID'**
  String get nationalIdNumber;

  /// Empty national ID validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter the national ID number'**
  String get enterNationalId;

  /// National ID format validation error
  ///
  /// In en, this message translates to:
  /// **'Enter a 14-digit national ID or a 15-digit Emirates ID starting with 784'**
  String get invalidNationalId;

  /// Mobile number format validation error
  ///
  /// In en, this message translates to:
  /// **'Enter a valid mobile number'**
  String get invalidMobileNumber;

  /// Helper under the delegate login secret field
  ///
  /// In en, this message translates to:
  /// **'Delegates sign in with their national ID. Other roles use their password.'**
  String get loginNationalIdHelp;

  /// Delegate credential mismatch
  ///
  /// In en, this message translates to:
  /// **'The phone number, national ID, or password is incorrect.'**
  String get invalidLoginCredentials;

  /// Pending or blocked delegate login error
  ///
  /// In en, this message translates to:
  /// **'This account is pending or suspended. Please contact Tashil management.'**
  String get delegateAccountInactive;

  /// Delegate login lockout message
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please try again later.'**
  String get tooManyLoginAttempts;

  /// TAS-896: the delegate's phone sits on another Auth account (staff or another delegate)
  ///
  /// In en, this message translates to:
  /// **'This mobile number belongs to another account, so we can\'t send the verification code. Contact support.'**
  String get loginOtpPhoneLinkedElsewhere;

  /// TAS-896: the server could not prepare the phone step of the delegate login
  ///
  /// In en, this message translates to:
  /// **'Mobile verification is temporarily unavailable. Please try again.'**
  String get loginOtpPhoneUnavailable;

  /// Delegate login service unavailable
  ///
  /// In en, this message translates to:
  /// **'Sign-in is temporarily unavailable. Please try again.'**
  String get loginTemporarilyUnavailable;

  /// TAS-1035: App Check rejected a sign-in, staff lookup or password reset call (not wrong data, not an expired session).
  ///
  /// In en, this message translates to:
  /// **'This app version or device could not be verified. Update the app from the store, and contact support if the problem continues.'**
  String get appCheckRejected;

  /// Remember me checkbox label
  ///
  /// In en, this message translates to:
  /// **'Remember Me'**
  String get rememberMe;

  /// Home nav label
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// Profile nav label
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// Attendance nav label
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get attendance;

  /// Profile screen title
  ///
  /// In en, this message translates to:
  /// **'My Profile'**
  String get myProfile;

  /// Personal info section title
  ///
  /// In en, this message translates to:
  /// **'Personal Information'**
  String get personalInformation;

  /// Delegate ID label
  ///
  /// In en, this message translates to:
  /// **'Delegate ID'**
  String get delegateId;

  /// Delegate role label
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get delegateRole;

  /// Check in action
  ///
  /// In en, this message translates to:
  /// **'Check In'**
  String get checkIn;

  /// Check out action
  ///
  /// In en, this message translates to:
  /// **'Check Out'**
  String get checkOut;

  /// Check in success message
  ///
  /// In en, this message translates to:
  /// **'Checked In Successfully'**
  String get checkedInSuccessfully;

  /// Check out success message
  ///
  /// In en, this message translates to:
  /// **'Checked Out Successfully'**
  String get checkedOutSuccessfully;

  /// FAB label for check in
  ///
  /// In en, this message translates to:
  /// **'Scan to Check In'**
  String get scanToCheckIn;

  /// FAB label for check out
  ///
  /// In en, this message translates to:
  /// **'Scan to Check Out'**
  String get scanToCheckOut;

  /// Instruction to scan QR on empty history screen
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code in the marketing office.'**
  String get scanQrInstruction;

  /// QR scanner title
  ///
  /// In en, this message translates to:
  /// **'Scan to {action}'**
  String scanForAction(String action);

  /// QR scanner instruction
  ///
  /// In en, this message translates to:
  /// **'Point camera at QR Code for {action}'**
  String pointCameraToQR(String action);

  /// Check in at branch snackbar
  ///
  /// In en, this message translates to:
  /// **'Checking in at {branch}...'**
  String checkingInAt(String branch);

  /// Invalid QR error
  ///
  /// In en, this message translates to:
  /// **'Invalid QR Code. Please scan a valid branch code.'**
  String get invalidQRCode;

  /// Status card title
  ///
  /// In en, this message translates to:
  /// **'Current Status'**
  String get currentStatus;

  /// Online status
  ///
  /// In en, this message translates to:
  /// **'ONLINE'**
  String get online;

  /// Offline status
  ///
  /// In en, this message translates to:
  /// **'OFFLINE'**
  String get offline;

  /// Active check-in indicator
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// Check in time label
  ///
  /// In en, this message translates to:
  /// **'In: {time}'**
  String inLabel(String time);

  /// Check out time label
  ///
  /// In en, this message translates to:
  /// **'Out: {time}'**
  String outLabel(String time);

  /// Empty month message
  ///
  /// In en, this message translates to:
  /// **'No attendance records for {month}'**
  String noRecordsForMonth(String month);

  /// History section title
  ///
  /// In en, this message translates to:
  /// **'Recent History'**
  String get recentHistory;

  /// Empty history message
  ///
  /// In en, this message translates to:
  /// **'No attendance records'**
  String get noHistoryAvailable;

  /// Generic error message
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get somethingWentWrong;

  /// Fallback branch name
  ///
  /// In en, this message translates to:
  /// **'Unspecified'**
  String get unspecifiedBranch;

  /// Greeting with user name
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String helloUser(String name);

  /// History row in/out label
  ///
  /// In en, this message translates to:
  /// **'In: {inTime} - Out: {outTime}'**
  String historyInOut(String inTime, String outTime);

  /// General error
  ///
  /// In en, this message translates to:
  /// **'An error occurred. Please try again.'**
  String get errorGeneral;

  /// Network error
  ///
  /// In en, this message translates to:
  /// **'No internet connection.'**
  String get errorNetwork;

  /// TAS-978: Firestore/callable not reached (unavailable, network-request-failed)
  ///
  /// In en, this message translates to:
  /// **'No internet connection, or the server is temporarily unavailable. Check your network.'**
  String get serverUnreachableNetwork;

  /// TAS-978: Firestore/callable deadline-exceeded
  ///
  /// In en, this message translates to:
  /// **'The server took longer than usual to respond. Check your network and try again.'**
  String get serverUnreachableDeadline;

  /// TAS-978: client timeout (throwTimeoutFailure)
  ///
  /// In en, this message translates to:
  /// **'The connection to the server timed out. Check your internet.'**
  String get serverUnreachableTimeout;

  /// Location error
  ///
  /// In en, this message translates to:
  /// **'Could not determine your location.'**
  String get errorLocation;

  /// Out of range error
  ///
  /// In en, this message translates to:
  /// **'You are outside the worksite range.'**
  String get errorOutOfRange;

  /// Mock location error
  ///
  /// In en, this message translates to:
  /// **'Mock location detected. Cannot check in.'**
  String get errorMockLocation;

  /// Auth error
  ///
  /// In en, this message translates to:
  /// **'Invalid credentials.'**
  String get errorAuth;

  /// Success message
  ///
  /// In en, this message translates to:
  /// **'Operation completed successfully'**
  String get success;

  /// Loading indicator
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// Pending sync indicator
  ///
  /// In en, this message translates to:
  /// **'Pending sync'**
  String get pendingSync;

  /// Settings menu title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Companies tab label
  ///
  /// In en, this message translates to:
  /// **'Companies'**
  String get companies;

  /// Search tab label
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// Language menu item
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Change language menu item
  ///
  /// In en, this message translates to:
  /// **'Change Language'**
  String get changeLanguage;

  /// Arabic language name
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get arabic;

  /// English language name
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// Language changed confirmation
  ///
  /// In en, this message translates to:
  /// **'Language changed to {language}'**
  String languageChangedTo(String language);

  /// Duration in hours and minutes
  ///
  /// In en, this message translates to:
  /// **'Duration: {hours}h {minutes}m'**
  String duration(String hours, String minutes);

  /// No description provided for @missingCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Check-out not recorded'**
  String get missingCheckOut;

  /// Full name label
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullName;

  /// Phone number label
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get phoneNumber;

  /// Birth date label
  ///
  /// In en, this message translates to:
  /// **'Date of Birth'**
  String get birthDate;

  /// City label
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get cityLabel;

  /// Organization and company section title
  ///
  /// In en, this message translates to:
  /// **'Organization & Company'**
  String get organizationAndCompany;

  /// Organization label
  ///
  /// In en, this message translates to:
  /// **'Organization'**
  String get organizationLabel;

  /// Company label
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get companyLabel;

  /// Position label
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get positionLabel;

  /// Documents tab label
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documents;

  /// Request history tab label
  ///
  /// In en, this message translates to:
  /// **'Request History'**
  String get requestHistory;

  /// Personal photo document
  ///
  /// In en, this message translates to:
  /// **'Personal Photo'**
  String get personalPhoto;

  /// TAS-864 supervisor tries to change a pending delegate's photo or receipt while the new ID card waits for review
  ///
  /// In en, this message translates to:
  /// **'The delegate is waiting for the new ID card to be reviewed. You can change the photo or receipt after it is approved.'**
  String get profileDocReplaceBlockedDuringIdReview;

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Update {title}'**
  String profileDocEditSheetTitle(String title);

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Take a photo with the camera'**
  String get profileDocEditTakePhoto;

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Choose a photo from the gallery'**
  String get profileDocEditPickFromGallery;

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Uploading and updating the document...'**
  String get profileDocEditUploading;

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} updated. The delegate is on hold until the admin reviews the ID card.'**
  String profileDocEditSupervisorIdSent(String title);

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} updated and will be reviewed by the admin. The delegate keeps working.'**
  String profileDocEditSupervisorDocSent(String title);

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} updated successfully!'**
  String profileDocEditUpdated(String title);

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} uploaded and waiting for review. You can keep working until it is reviewed.'**
  String profileDocEditSentForReview(String title);

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'National ID card (front)'**
  String get profileDocNationalIdFront;

  /// TAS-864 document replace flow on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'National ID card (back)'**
  String get profileDocNationalIdBack;

  /// TAS-864 document card and review on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Edit / Replace'**
  String get profileDocEditReplace;

  /// TAS-864 document card and review on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get profileDocApprove;

  /// TAS-864 document card and review on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get profileDocReject;

  /// TAS-864 document card and review on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} approved'**
  String profileDocApproved(String title);

  /// TAS-864 document card and review on the delegate profile
  ///
  /// In en, this message translates to:
  /// **'{title} rejected'**
  String profileDocRejected(String title);

  /// National ID document
  ///
  /// In en, this message translates to:
  /// **'National ID'**
  String get nationalId;

  /// Authorization letter document
  ///
  /// In en, this message translates to:
  /// **'Authorization Letter'**
  String get authorizationLetter;

  /// Insurance letter document
  ///
  /// In en, this message translates to:
  /// **'Insurance Letter'**
  String get insuranceLetter;

  /// Health certificate document
  ///
  /// In en, this message translates to:
  /// **'Health Certificate'**
  String get healthCertificate;

  /// Payment receipt document
  ///
  /// In en, this message translates to:
  /// **'Payment Receipt'**
  String get paymentReceipt;

  /// Electronic payment receipt document
  ///
  /// In en, this message translates to:
  /// **'Electronic Payment Receipt'**
  String get electronicPaymentReceipt;

  /// Pending status label
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pendingStatus;

  /// Upload date label
  ///
  /// In en, this message translates to:
  /// **'Uploaded: {date}'**
  String uploadedOn(String date);

  /// Click to view link
  ///
  /// In en, this message translates to:
  /// **'Click to View'**
  String get clickToView;

  /// Receipt code label
  ///
  /// In en, this message translates to:
  /// **'Receipt Code: {code}'**
  String receiptCode(String code);

  /// Empty request history message
  ///
  /// In en, this message translates to:
  /// **'No requests yet'**
  String get noRequestsYet;

  /// Approved status label
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get approvedStatus;

  /// Rejected status label
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get rejectedStatus;

  /// Empty documents message
  ///
  /// In en, this message translates to:
  /// **'No documents uploaded'**
  String get noDocumentsUploaded;

  /// Retry button text
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Gender label
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get gender;

  /// Male gender
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get male;

  /// Female gender
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get female;

  /// Join date label
  ///
  /// In en, this message translates to:
  /// **'Join Date'**
  String get joinDate;

  /// Employment details section title
  ///
  /// In en, this message translates to:
  /// **'Employment Details'**
  String get employmentDetails;

  /// Status reason label
  ///
  /// In en, this message translates to:
  /// **'Status Reason'**
  String get statusReason;

  /// Profile complete status
  ///
  /// In en, this message translates to:
  /// **'Profile Complete'**
  String get profileComplete;

  /// Profile incomplete status
  ///
  /// In en, this message translates to:
  /// **'Profile Incomplete'**
  String get profileIncomplete;

  /// Reviewer name label
  ///
  /// In en, this message translates to:
  /// **'Reviewed By: {name}'**
  String reviewedBy(String name);

  /// Not provided document status
  ///
  /// In en, this message translates to:
  /// **'Not Provided'**
  String get notProvidedStatus;

  /// Admin dashboard title
  ///
  /// In en, this message translates to:
  /// **'Admin Dashboard'**
  String get adminDashboard;

  /// Add new branch title
  ///
  /// In en, this message translates to:
  /// **'Add New Branch'**
  String get addBranch;

  /// Branch name label
  ///
  /// In en, this message translates to:
  /// **'Branch Name'**
  String get branchName;

  /// Branch location label
  ///
  /// In en, this message translates to:
  /// **'Branch Location'**
  String get branchLocation;

  /// Geofence radius label
  ///
  /// In en, this message translates to:
  /// **'Attendance Radius (Meters)'**
  String get geofenceRadius;

  /// Save branch button
  ///
  /// In en, this message translates to:
  /// **'Save Branch'**
  String get saveBranch;

  /// Branch added success message
  ///
  /// In en, this message translates to:
  /// **'Branch Added Successfully'**
  String get branchAddedSuccessfully;

  /// Branch name required validation
  ///
  /// In en, this message translates to:
  /// **'Please enter branch name'**
  String get pleaseEnterBranchName;

  /// Location required validation
  ///
  /// In en, this message translates to:
  /// **'Please select a location on the map'**
  String get pleaseSelectLocation;

  /// Search bar hint
  ///
  /// In en, this message translates to:
  /// **'Search city or region...'**
  String get searchCityOrRegion;

  /// Add branch: banner when the organizations list fails to load
  ///
  /// In en, this message translates to:
  /// **'Failed to load organizations. Please try again.'**
  String get addBranchOrgsLoadFailed;

  /// Add branch: organization picker title and field placeholder
  ///
  /// In en, this message translates to:
  /// **'Choose the branch\'s organization'**
  String get addBranchSelectOrgTitle;

  /// Add branch: organization picker search hint
  ///
  /// In en, this message translates to:
  /// **'Search organizations...'**
  String get addBranchSearchOrgHint;

  /// Add branch: organizations are loading
  ///
  /// In en, this message translates to:
  /// **'Loading organizations...'**
  String get addBranchLoadingOrgs;

  /// Add branch: organization search has no results
  ///
  /// In en, this message translates to:
  /// **'No organizations match your search'**
  String get addBranchNoMatchingOrgs;

  /// Add branch: save pressed without an organization
  ///
  /// In en, this message translates to:
  /// **'Please select an organization first'**
  String get addBranchSelectOrgFirst;

  /// Add branch: organization field validation
  ///
  /// In en, this message translates to:
  /// **'Please select an organization'**
  String get addBranchSelectOrgRequired;

  /// Add branch: map search found nothing
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find location: {query}'**
  String addBranchLocationNotFound(String query);

  /// Add branch: geofence radius slider label
  ///
  /// In en, this message translates to:
  /// **'Geofence Radius: {radius}m'**
  String addBranchGeofenceRadius(int radius);

  /// Add branch: map section title
  ///
  /// In en, this message translates to:
  /// **'Select Location on Map'**
  String get addBranchSelectLocationOnMap;

  /// Add branch: open the map full screen
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get addBranchFullscreen;

  /// Add branch: map zoom in tooltip
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get addBranchZoomIn;

  /// Add branch: map zoom out tooltip
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get addBranchZoomOut;

  /// Add branch: map center on pin tooltip
  ///
  /// In en, this message translates to:
  /// **'Center on pin'**
  String get addBranchCenterPin;

  /// Label for the branches tab in the admin dashboard navigation.
  ///
  /// In en, this message translates to:
  /// **'Branches'**
  String get branches;

  /// Role title for branch marketing staff
  ///
  /// In en, this message translates to:
  /// **'Branch Marketing'**
  String get roleBranchMarketing;

  /// Role title for branches marketing manager
  ///
  /// In en, this message translates to:
  /// **'Branches Marketing Manager'**
  String get roleBranchesMarketingManager;

  /// Short label for branches marketing manager
  ///
  /// In en, this message translates to:
  /// **'Branches Marketing Mgr'**
  String get roleBranchesMarketingMgrShort;

  /// Role title for marketing promotion staff
  ///
  /// In en, this message translates to:
  /// **'Marketing Promotion'**
  String get roleMarketingPromotion;

  /// Subtitle for branch marketing follow-up
  ///
  /// In en, this message translates to:
  /// **'Branch Marketing Follow-up'**
  String get branchMarketingFollowUp;

  /// Subtitle for branch marketing coordination
  ///
  /// In en, this message translates to:
  /// **'Branch Marketing Coordination'**
  String get branchMarketingCoordination;

  /// Label for the admin dashboard title.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get admin;

  /// Label for the fetch current location button.
  ///
  /// In en, this message translates to:
  /// **'My Location'**
  String get myLocation;

  /// Error when GPS is disabled.
  ///
  /// In en, this message translates to:
  /// **'Location services are disabled.'**
  String get locationServicesDisabled;

  /// Error when location permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Location access denied'**
  String get locationPermissionDenied;

  /// Generic error when fetching location fails.
  ///
  /// In en, this message translates to:
  /// **'Error fetching location.'**
  String get errorFetchingLocation;

  /// Title for the branch details screen.
  ///
  /// In en, this message translates to:
  /// **'Branch Details'**
  String get branchDetails;

  /// Button to download the QR code.
  ///
  /// In en, this message translates to:
  /// **'Download QR'**
  String get downloadQR;

  /// TAS-372 branch QR status
  ///
  /// In en, this message translates to:
  /// **'Signed code, version {version}'**
  String branchQrSigned(int version);

  /// TAS-372 branch QR status
  ///
  /// In en, this message translates to:
  /// **'Old unsigned code. Create a new one and print it.'**
  String get branchQrLegacy;

  /// TAS-372 regenerate the branch QR
  ///
  /// In en, this message translates to:
  /// **'Create new code'**
  String get branchQrRegenerate;

  /// TAS-372 confirm dialog title
  ///
  /// In en, this message translates to:
  /// **'Create a new attendance code?'**
  String get branchQrRegenerateTitle;

  /// TAS-372 confirm dialog body
  ///
  /// In en, this message translates to:
  /// **'The code printed at the branch now will stop working. Print the new code and put it up at the branch.'**
  String get branchQrRegenerateBody;

  /// TAS-372 confirm action
  ///
  /// In en, this message translates to:
  /// **'Create new code'**
  String get branchQrRegenerateConfirm;

  /// TAS-372 snackbar
  ///
  /// In en, this message translates to:
  /// **'New code created. Print it and put it up at the branch.'**
  String get branchQrRegenerated;

  /// TAS-372 snackbar
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load the signed code. Try again.'**
  String get branchQrLoadFailed;

  /// Message shown when QR is saved to gallery
  ///
  /// In en, this message translates to:
  /// **'QR Code saved to gallery successfully!'**
  String get qrSavedToGallery;

  /// Button to edit the branch name.
  ///
  /// In en, this message translates to:
  /// **'Edit Name'**
  String get editName;

  /// Button to edit the branch details.
  ///
  /// In en, this message translates to:
  /// **'Edit Branch'**
  String get editBranch;

  /// Success message after updating a branch.
  ///
  /// In en, this message translates to:
  /// **'Branch updated successfully.'**
  String get branchUpdatedSuccessfully;

  /// Button to delete the branch.
  ///
  /// In en, this message translates to:
  /// **'Delete Branch'**
  String get deleteBranch;

  /// Confirmation message before deleting a branch.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this branch?'**
  String get deleteBranchConfirmation;

  /// Success message after deleting a branch.
  ///
  /// In en, this message translates to:
  /// **'Branch deleted successfully.'**
  String get branchDeletedSuccessfully;

  /// Button to save edited branch name.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// Offline network status indicator
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get networkStatusOffline;

  /// Online network status indicator
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get networkStatusOnline;

  /// No account contact text on login screen
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Contact the following number'**
  String get noAccountContact;

  /// No account title text on login screen
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccountTitle;

  /// No account subtitle text on login screen
  ///
  /// In en, this message translates to:
  /// **'Contact the following number'**
  String get noAccountSubtitle;

  /// Contact phone number
  ///
  /// In en, this message translates to:
  /// **'01211857725'**
  String get contactNumber;

  /// Dark mode setting label
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get darkMode;

  /// Privacy policy setting label
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// TAS-850 consent screen title (Document 03 part b)
  ///
  /// In en, this message translates to:
  /// **'Your privacy at work'**
  String get employeeConsentTitle;

  /// TAS-850 consent text, verbatim from Document 03 part (b). Changing it needs kEmployeeConsentVersion raised.
  ///
  /// In en, this message translates to:
  /// **'Tashil Employee records your GPS position when you check in or out. If your company turns it on, it also shows your location to your supervisor only while you are on shift, and a notice appears while it runs. We also check for fake GPS and bind your account to your phone. Field photos you take are saved with the branch, your GPS location, date and time. Your data is stored on Google Cloud servers, possibly outside your country. You can read the full Privacy Policy, ask to see or delete your data, or withdraw consent in Settings.'**
  String get employeeConsentBody;

  /// TAS-850 checkbox 1
  ///
  /// In en, this message translates to:
  /// **'I have read the Privacy Policy and understand how my location and photos are used.'**
  String get employeeConsentBox1;

  /// TAS-850 checkbox 2
  ///
  /// In en, this message translates to:
  /// **'I consent to location use during my work sessions only.'**
  String get employeeConsentBox2;

  /// TAS-850 checkbox 3
  ///
  /// In en, this message translates to:
  /// **'I explicitly consent to my data being stored and processed outside my country of work.'**
  String get employeeConsentBox3;

  /// TAS-850 note under checkbox 1
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get employeeConsentRequired;

  /// TAS-850 note under checkbox 2
  ///
  /// In en, this message translates to:
  /// **'Required to use GPS attendance'**
  String get employeeConsentRequiredGps;

  /// TAS-850 note under checkbox 3
  ///
  /// In en, this message translates to:
  /// **'Required to use the app'**
  String get employeeConsentRequiredApp;

  /// TAS-850 accept button
  ///
  /// In en, this message translates to:
  /// **'Accept and continue'**
  String get employeeConsentAccept;

  /// TAS-850 not now button
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get employeeConsentNotNow;

  /// TAS-850 read policy button
  ///
  /// In en, this message translates to:
  /// **'Read the Privacy Policy'**
  String get employeeConsentReadPolicy;

  /// TAS-850 limited screen title
  ///
  /// In en, this message translates to:
  /// **'Consent not given yet'**
  String get employeeConsentLimitedTitle;

  /// TAS-850 limited screen text after Not now
  ///
  /// In en, this message translates to:
  /// **'You can\'t use the app before you consent to how your data is stored and processed. You can review the consent at any time, read the Privacy Policy, or log out.'**
  String get employeeConsentLimitedBody;

  /// TAS-850 limited screen button
  ///
  /// In en, this message translates to:
  /// **'Review consent'**
  String get employeeConsentReview;

  /// TAS-850 card when box 2 is not given
  ///
  /// In en, this message translates to:
  /// **'GPS attendance is paused until you consent to location use. You can consent in Settings, or ask HR to record your attendance manually.'**
  String get employeeConsentGpsPaused;

  /// TAS-850 settings tile and page title
  ///
  /// In en, this message translates to:
  /// **'Privacy and consent'**
  String get employeeConsentSettingsTitle;

  /// TAS-850 status line
  ///
  /// In en, this message translates to:
  /// **'You consented to location use during work (version {version}).'**
  String employeeConsentStatusGiven(String version);

  /// TAS-850 status line, box 2 not given
  ///
  /// In en, this message translates to:
  /// **'You consented to use the app without location use.'**
  String get employeeConsentStatusNoGps;

  /// TAS-850 status line, no consent
  ///
  /// In en, this message translates to:
  /// **'You have not consented yet.'**
  String get employeeConsentStatusNone;

  /// TAS-850 withdraw button
  ///
  /// In en, this message translates to:
  /// **'Withdraw consent'**
  String get employeeConsentWithdraw;

  /// TAS-850 withdraw dialog text
  ///
  /// In en, this message translates to:
  /// **'Tracking stops at once, and you can\'t use the app until you consent again.'**
  String get employeeConsentWithdrawConfirm;

  /// TAS-850 request data button
  ///
  /// In en, this message translates to:
  /// **'Request my data'**
  String get employeeConsentRequestData;

  /// TAS-850 prefilled feedback text
  ///
  /// In en, this message translates to:
  /// **'I request to see my personal data stored in Tashil Employee (or to delete it).'**
  String get employeeConsentRequestDataMessage;

  /// TAS-850 tracking status banner, on
  ///
  /// In en, this message translates to:
  /// **'Live tracking is ON. Your location is shared with your supervisor during this work session.'**
  String get liveTrackingOnBanner;

  /// TAS-850 tracking status banner, off
  ///
  /// In en, this message translates to:
  /// **'Live tracking is OFF.'**
  String get liveTrackingOffBanner;

  /// TAS-850 snackbar when supervisor enables tracking
  ///
  /// In en, this message translates to:
  /// **'Your supervisor turned live tracking on. It stops when you check out.'**
  String get liveTrackingSupervisorOn;

  /// Help center setting label
  ///
  /// In en, this message translates to:
  /// **'Help center'**
  String get helpCenter;

  /// App version label in settings
  ///
  /// In en, this message translates to:
  /// **'Tashil Representative - Version {version}'**
  String version(String version);

  /// Version label in web settings (no mobile app name)
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String webVersion(String version);

  /// Account section header
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// Main privacy policy description
  ///
  /// In en, this message translates to:
  /// **'Tashil Employee is a workforce and field-team management app operated by Switch Point (https://www.sw-point.com). Your employer is the controller of your work data, while Switch Point operates the app and hosts data securely. For privacy or data requests, contact support@sw-point.com.'**
  String get privacyPolicyDesc;

  /// Location data section title
  ///
  /// In en, this message translates to:
  /// **'LOCATION DATA'**
  String get locationData;

  /// Location data section description
  ///
  /// In en, this message translates to:
  /// **'The app reads your GPS location at check-in and check-out to verify branch attendance. If enabled by your company, live location tracking runs only during an active shift until check-out, logout, or supervisor disable. Location is never collected when you are checked out or logged out.'**
  String get locationDataDesc;

  /// Camera access section title
  ///
  /// In en, this message translates to:
  /// **'CAMERA ACCESS'**
  String get cameraAccess;

  /// Camera access section description
  ///
  /// In en, this message translates to:
  /// **'Camera and photo access are used only when you take or upload field work photos (such as shelf, offer, and merchandising photos) or your profile picture.'**
  String get cameraAccessDesc;

  /// Data security section title
  ///
  /// In en, this message translates to:
  /// **'DATA SECURITY'**
  String get dataSecurity;

  /// Data security section description
  ///
  /// In en, this message translates to:
  /// **'Data is encrypted in transit and at rest and hosted on Firebase / Google Cloud (Cloud Firestore US multi-region nam5). When mock or fake GPS is detected, the app checks your device\'s public IP via ipapi.co (with ipify.org as backup) for anti-fraud verification. We do not sell your personal data. Send access, correction, or deletion requests to support@sw-point.com.'**
  String get dataSecurityDesc;

  /// Label for the clickable link to the full online privacy policy
  ///
  /// In en, this message translates to:
  /// **'Full Privacy Policy'**
  String get fullPrivacyPolicy;

  /// Full online privacy policy URL
  ///
  /// In en, this message translates to:
  /// **'https://www.sw-point.com/privacy'**
  String get swPointPrivacyUrl;

  /// Contact Us section title
  ///
  /// In en, this message translates to:
  /// **'Contact Us'**
  String get contactUs;

  /// Website label
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// Email address label
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get emailAddress;

  /// Egypt office label
  ///
  /// In en, this message translates to:
  /// **'Egypt Office'**
  String get egyptOffice;

  /// UAE office label
  ///
  /// In en, this message translates to:
  /// **'UAE Office'**
  String get uaeOffice;

  /// SwitchPoint website value
  ///
  /// In en, this message translates to:
  /// **'https://www.sw-point.com'**
  String get swPointWebsite;

  /// SwitchPoint support email value
  ///
  /// In en, this message translates to:
  /// **'support@sw-point.com'**
  String get swPointEmail;

  /// SwitchPoint Egypt phone value
  ///
  /// In en, this message translates to:
  /// **'Alexandria, Egypt +20 121 185 7725'**
  String get swPointEgyptPhone;

  /// SwitchPoint UAE phone value
  ///
  /// In en, this message translates to:
  /// **'United Arab Emirates WhatsApp: +971 55 871 5615'**
  String get swPointUaePhone;

  /// Create admin screen title and button
  ///
  /// In en, this message translates to:
  /// **'Create Admin'**
  String get createAdmin;

  /// Admin name field label
  ///
  /// In en, this message translates to:
  /// **'Admin Name'**
  String get adminName;

  /// Admin phone field label
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get adminPhone;

  /// Admin email field label
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get adminEmail;

  /// Admin name validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter admin name'**
  String get pleaseEnterAdminName;

  /// Admin phone validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter phone number'**
  String get pleaseEnterAdminPhone;

  /// Admin email validation error
  ///
  /// In en, this message translates to:
  /// **'Please enter email address'**
  String get pleaseEnterAdminEmail;

  /// Invalid phone number validation error
  ///
  /// In en, this message translates to:
  /// **'Invalid phone number'**
  String get invalidPhoneNumber;

  /// Invalid email validation error
  ///
  /// In en, this message translates to:
  /// **'Invalid email address'**
  String get invalidEmail;

  /// Admin created success message
  ///
  /// In en, this message translates to:
  /// **'Admin account created successfully! Activation email sent.'**
  String get adminCreatedSuccessfully;

  /// Manage admins menu item
  ///
  /// In en, this message translates to:
  /// **'Manage Admins'**
  String get manageAdmins;

  /// Empty admins list message
  ///
  /// In en, this message translates to:
  /// **'No admins found'**
  String get noAdminsFound;

  /// Suspended status badge
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get suspended;

  /// Edit admin action
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editAdmin;

  /// Delete admin action
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAdmin;

  /// Suspend admin action
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get suspendAdmin;

  /// Activate admin action
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get activateAdmin;

  /// Delete admin confirmation message
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this admin? This action cannot be undone.'**
  String get deleteAdminConfirmation;

  /// Cancel button text
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Company delegates screen title
  ///
  /// In en, this message translates to:
  /// **'Delegates'**
  String get companyDelegates;

  /// View attendance button
  ///
  /// In en, this message translates to:
  /// **'View Attendance'**
  String get viewAttendance;

  /// Empty delegates list message
  ///
  /// In en, this message translates to:
  /// **'No delegates found'**
  String get noDelegatesFound;

  /// View profile data button text
  ///
  /// In en, this message translates to:
  /// **'View Profile'**
  String get viewProfileData;

  /// Add delegate button text
  ///
  /// In en, this message translates to:
  /// **'Add Delegate'**
  String get addDelegate;

  /// Add delegate via web title
  ///
  /// In en, this message translates to:
  /// **'Add via Web'**
  String get addDelegateViaWeb;

  /// Tasks tab or screen title
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tasks;

  /// Dashboard section title
  ///
  /// In en, this message translates to:
  /// **'Today\'s Overview'**
  String get todayOverview;

  /// Total delegates card title
  ///
  /// In en, this message translates to:
  /// **'Total Delegates'**
  String get totalDelegates;

  /// Checked in today card title
  ///
  /// In en, this message translates to:
  /// **'Checked In Today'**
  String get checkedInToday;

  /// Absent today card title
  ///
  /// In en, this message translates to:
  /// **'Absent Today'**
  String get absentToday;

  /// TAS-739: delegates on an approved full-day leave today (not absent)
  ///
  /// In en, this message translates to:
  /// **'On Leave'**
  String get onLeaveToday;

  /// Button text to add a new task
  ///
  /// In en, this message translates to:
  /// **'Add Task'**
  String get addTask;

  /// Label for task title input
  ///
  /// In en, this message translates to:
  /// **'Task Title'**
  String get taskTitle;

  /// Label for task description input
  ///
  /// In en, this message translates to:
  /// **'Task Description'**
  String get taskDescription;

  /// Label for task priority selection
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get taskPriority;

  /// High priority label
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get high;

  /// Medium priority label
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get medium;

  /// Low priority label
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get low;

  /// Label for task due date input
  ///
  /// In en, this message translates to:
  /// **'Due Date'**
  String get taskDueDate;

  /// Label for assigning task to a delegate
  ///
  /// In en, this message translates to:
  /// **'Assign To'**
  String get assignTo;

  /// Option for assigning task to all delegates
  ///
  /// In en, this message translates to:
  /// **'All Delegates'**
  String get allDelegates;

  /// Button text to create a task
  ///
  /// In en, this message translates to:
  /// **'Create Task'**
  String get createTask;

  /// Success message after creating a task
  ///
  /// In en, this message translates to:
  /// **'Task created successfully'**
  String get taskCreatedSuccessfully;

  /// Success message after updating a task
  ///
  /// In en, this message translates to:
  /// **'Task updated successfully'**
  String get taskUpdatedSuccessfully;

  /// Message shown when no tasks match the filter
  ///
  /// In en, this message translates to:
  /// **'No tasks found'**
  String get noTasksFound;

  /// Label for task status selection
  ///
  /// In en, this message translates to:
  /// **'Task Status'**
  String get taskStatus;

  /// Pending task status label
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get taskPending;

  /// In Progress task status label
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get taskInProgress;

  /// Completed task status label
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get taskCompleted;

  /// Filter option for all items
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// Today label
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// Yesterday label
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// Cancelled task status label
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get taskCancelled;

  /// Task details title
  ///
  /// In en, this message translates to:
  /// **'Task Details'**
  String get taskDetails;

  /// Task schedule title
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get taskSchedule;

  /// Select delegate label
  ///
  /// In en, this message translates to:
  /// **'Select Delegate'**
  String get selectDelegate;

  /// Validation error for required field
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get errorFieldRequired;

  /// Message when no tasks are found and user is prompted to add one
  ///
  /// In en, this message translates to:
  /// **'Add a task to get started'**
  String get addTaskToGetStarted;

  /// Title for the delegate's tasks screen
  ///
  /// In en, this message translates to:
  /// **'My Tasks'**
  String get myTasks;

  /// Message when no tasks are assigned to the delegate
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get noTasksYet;

  /// Button text to complete a task
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get complete;

  /// General delete button text
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Title for delete task dialog/button
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get deleteTask;

  /// Confirmation message for deleting a task
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this task? This action cannot be undone.'**
  String get deleteTaskConfirmation;

  /// No description provided for @notesHint.
  ///
  /// In en, this message translates to:
  /// **'Add notes here...'**
  String get notesHint;

  /// Label for task notes
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// Title for the task summary card on home screen
  ///
  /// In en, this message translates to:
  /// **'Tasks Summary'**
  String get tasksSummary;

  /// Label for total count
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// Placeholder for searching delegates
  ///
  /// In en, this message translates to:
  /// **'Search delegates...'**
  String get searchDelegates;

  /// Label for status filter
  ///
  /// In en, this message translates to:
  /// **'Filter by status'**
  String get filterByStatus;

  /// Message shown when no delegates match search or filter
  ///
  /// In en, this message translates to:
  /// **'No delegates match your search'**
  String get noDelegateSearchResults;

  /// Notifications page title
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// Message when there are no notifications
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get noNotifications;

  /// Button to mark all notifications as read
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get markAllRead;

  /// New notification label
  ///
  /// In en, this message translates to:
  /// **'New notification'**
  String get newNotification;

  /// Search companies screen title
  ///
  /// In en, this message translates to:
  /// **'Search Companies'**
  String get searchCompanies;

  /// Hint text for company search
  ///
  /// In en, this message translates to:
  /// **'Search for companies using company code'**
  String get searchCompaniesHint;

  /// Placeholder for company code search input
  ///
  /// In en, this message translates to:
  /// **'Enter company code'**
  String get enterCompanyCode;

  /// Clear button text
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// Message when no companies are found
  ///
  /// In en, this message translates to:
  /// **'No companies found'**
  String get noCompaniesFound;

  /// Search query label
  ///
  /// In en, this message translates to:
  /// **'Search Query'**
  String get searchQuery;

  /// Error occurred message
  ///
  /// In en, this message translates to:
  /// **'Error Occurred'**
  String get errorOccurred;

  /// Try again button text
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgain;

  /// Manage marketing employees menu item
  ///
  /// In en, this message translates to:
  /// **'Manage Marketing Employees'**
  String get manageMarketing;

  /// Empty marketing employees list message
  ///
  /// In en, this message translates to:
  /// **'No marketing employees found'**
  String get noMarketingEmployeesFound;

  /// Search by phone number placeholder
  ///
  /// In en, this message translates to:
  /// **'Search by phone number...'**
  String get searchByPhone;

  /// Filter by organization label
  ///
  /// In en, this message translates to:
  /// **'Filter by organization'**
  String get filterByOrganization;

  /// All organizations filter option
  ///
  /// In en, this message translates to:
  /// **'All Organizations'**
  String get allOrganizations;

  /// Marketing employee label
  ///
  /// In en, this message translates to:
  /// **'Marketing Employee'**
  String get marketingEmployee;

  /// Edit marketing employee action
  ///
  /// In en, this message translates to:
  /// **'Edit Employee'**
  String get editMarketingEmployee;

  /// Delete marketing employee action
  ///
  /// In en, this message translates to:
  /// **'Delete Employee'**
  String get deleteMarketingEmployee;

  /// Delete marketing employee confirmation
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this employee? This action cannot be undone.'**
  String get deleteMarketingEmployeeConfirmation;

  /// Suspend marketing employee action
  ///
  /// In en, this message translates to:
  /// **'Suspend Employee'**
  String get suspendMarketingEmployee;

  /// Activate marketing employee action
  ///
  /// In en, this message translates to:
  /// **'Activate Employee'**
  String get activateMarketingEmployee;

  /// Employee suspended success message
  ///
  /// In en, this message translates to:
  /// **'Employee suspended'**
  String get employeeSuspended;

  /// Employee activated success message
  ///
  /// In en, this message translates to:
  /// **'Employee activated'**
  String get employeeActivated;

  /// Employee deleted success message
  ///
  /// In en, this message translates to:
  /// **'Employee deleted successfully'**
  String get employeeDeleted;

  /// Employee updated success message
  ///
  /// In en, this message translates to:
  /// **'Employee updated successfully'**
  String get employeeUpdated;

  /// Employee name field label
  ///
  /// In en, this message translates to:
  /// **'Employee Name'**
  String get employeeName;

  /// Employee phone field label
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get employeePhone;

  /// Employee email field label
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get employeeEmail;

  /// Organization label
  ///
  /// In en, this message translates to:
  /// **'Organization'**
  String get organization;

  /// Title for forgot checkout dialog
  ///
  /// In en, this message translates to:
  /// **'Pending Check-in Alert'**
  String get forgotCheckoutTitle;

  /// Message for forgot checkout in a different branch
  ///
  /// In en, this message translates to:
  /// **'You have a pending check-in at {oldBranch}. Do you want to check out from it and check in to {newBranch}?'**
  String forgotCheckoutMessage(String oldBranch, String newBranch);

  /// Message for forgot checkout from a previous day
  ///
  /// In en, this message translates to:
  /// **'You have a pending check-in from a previous day at {oldBranch}. The system will check you out from it and check you in today at {newBranch}.'**
  String previousDayCheckoutMessage(String oldBranch, String newBranch);

  /// Confirm button text
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirmAction;

  /// Photo permissions section or screen title
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photoPermissions;

  /// Description of photo permissions feature
  ///
  /// In en, this message translates to:
  /// **'Manage photo permissions and view photo reports'**
  String get photoPermissionsDesc;

  /// Supervisor role label
  ///
  /// In en, this message translates to:
  /// **'Supervisor'**
  String get supervisor;

  /// Supervisor greeting label
  ///
  /// In en, this message translates to:
  /// **'Supervisor: {name}'**
  String supervisorUser(String name);

  /// Admin greeting label
  ///
  /// In en, this message translates to:
  /// **'Admin: {name}'**
  String adminUser(String name);

  /// Payment receipts upload report screen title
  ///
  /// In en, this message translates to:
  /// **'Payment Receipts Billing Report'**
  String get paymentReceiptsReport;

  /// Uploaded receipts count label
  ///
  /// In en, this message translates to:
  /// **'Uploads Count'**
  String get uploadsCount;

  /// Total uploaded receipts summary label
  ///
  /// In en, this message translates to:
  /// **'Total Uploaded Receipts'**
  String get totalUploadedReceipts;

  /// Companies with uploaded receipts summary label
  ///
  /// In en, this message translates to:
  /// **'Billed Companies'**
  String get companiesWithUploads;

  /// Receipts report menu item text
  ///
  /// In en, this message translates to:
  /// **'Receipts Report'**
  String get receiptsReport;

  /// Accountant role title
  ///
  /// In en, this message translates to:
  /// **'Financial Accountant'**
  String get accountant;

  /// Accountant dashboard title
  ///
  /// In en, this message translates to:
  /// **'Financial Management Dashboard'**
  String get accountantDashboard;

  /// Financial reports label
  ///
  /// In en, this message translates to:
  /// **'Financial Reports'**
  String get financialReports;

  /// Payment receipts label
  ///
  /// In en, this message translates to:
  /// **'Payment Receipts'**
  String get paymentReceipts;

  /// Subscription requests label
  ///
  /// In en, this message translates to:
  /// **'Subscription Requests'**
  String get subscriptionRequests;

  /// Wallets management label
  ///
  /// In en, this message translates to:
  /// **'Wallets Management'**
  String get walletsManagement;

  /// No description provided for @violationsPolicy.
  ///
  /// In en, this message translates to:
  /// **'Violations policy'**
  String get violationsPolicy;

  /// No description provided for @mySalary.
  ///
  /// In en, this message translates to:
  /// **'My salary'**
  String get mySalary;

  /// No description provided for @myViolations.
  ///
  /// In en, this message translates to:
  /// **'My violations'**
  String get myViolations;

  /// No description provided for @switchOrganization.
  ///
  /// In en, this message translates to:
  /// **'Switch organization'**
  String get switchOrganization;

  /// No description provided for @manageOrganizationsChains.
  ///
  /// In en, this message translates to:
  /// **'Manage organizations and chains'**
  String get manageOrganizationsChains;

  /// No description provided for @delegateSubscriptionsMenu.
  ///
  /// In en, this message translates to:
  /// **'Delegate subscriptions'**
  String get delegateSubscriptionsMenu;

  /// No description provided for @mainMenu.
  ///
  /// In en, this message translates to:
  /// **'Main menu'**
  String get mainMenu;

  /// No description provided for @navRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get navRequests;

  /// No description provided for @navPhotoReports.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get navPhotoReports;

  /// No description provided for @roleDelegate.
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get roleDelegate;

  /// No description provided for @roleSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Supervisor'**
  String get roleSupervisor;

  /// TAS-433 title of the live delegate tracking screen and its menu items
  ///
  /// In en, this message translates to:
  /// **'Live Tracking'**
  String get liveTrackingTitle;

  /// TAS-404 count of selected departments in the photo permissions filter
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No departments} =1{1 department} other{{count} departments}}'**
  String departmentsCount(int count);

  /// No description provided for @dutiesGuideOrgAdmin.
  ///
  /// In en, this message translates to:
  /// **'Your core responsibilities:'**
  String get dutiesGuideOrgAdmin;

  /// No description provided for @dutiesGuideCompanySupervisor.
  ///
  /// In en, this message translates to:
  /// **'Your core responsibilities:'**
  String get dutiesGuideCompanySupervisor;

  /// TAS-359 GoRouter errorBuilder page
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get routeNotFoundTitle;

  /// No description provided for @routeNotFoundBody.
  ///
  /// In en, this message translates to:
  /// **'This link is old or wrong. Go back to the home page and continue from there.'**
  String get routeNotFoundBody;

  /// No description provided for @backToHome.
  ///
  /// In en, this message translates to:
  /// **'Back to home'**
  String get backToHome;

  /// TAS-359 task opened from a notification is missing
  ///
  /// In en, this message translates to:
  /// **'This task does not exist or is no longer available to you.'**
  String get taskNotFound;

  /// TAS-532 task opened from a notification belongs to another chain of the same phone
  ///
  /// In en, this message translates to:
  /// **'This task is in the {chain} chain.'**
  String taskInOtherChain(String chain);

  /// TAS-532 button: switch chain, then open the task
  ///
  /// In en, this message translates to:
  /// **'Switch to this chain and open the task'**
  String get taskSwitchChainAndOpen;

  /// TAS-532 task of another chain the account has no copy in
  ///
  /// In en, this message translates to:
  /// **'This task is in a chain that is not available on your account.'**
  String get taskChainUnavailable;

  /// TAS-404 read-only action of the selected violation
  ///
  /// In en, this message translates to:
  /// **'Action in the schedule'**
  String get prescribedActionLabel;

  /// No description provided for @incidentDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'Describe what happened. The delegate receives this text as the reason for the penalty.'**
  String get incidentDetailsHint;

  /// No description provided for @roleCompanyAdmin.
  ///
  /// In en, this message translates to:
  /// **'Company admin'**
  String get roleCompanyAdmin;

  /// No description provided for @roleSuperAdmin.
  ///
  /// In en, this message translates to:
  /// **'Super admin'**
  String get roleSuperAdmin;

  /// No description provided for @roleOrgAdmin.
  ///
  /// In en, this message translates to:
  /// **'Organization admin'**
  String get roleOrgAdmin;

  /// No description provided for @roleTechSupport.
  ///
  /// In en, this message translates to:
  /// **'Technical support'**
  String get roleTechSupport;

  /// No description provided for @roleMarketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing'**
  String get roleMarketing;

  /// No description provided for @roleHr.
  ///
  /// In en, this message translates to:
  /// **'HR'**
  String get roleHr;

  /// No description provided for @defaultUserName.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get defaultUserName;

  /// No description provided for @offlineBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get offlineBannerTitle;

  /// No description provided for @offlineLastSync.
  ///
  /// In en, this message translates to:
  /// **'Last updated {time}'**
  String offlineLastSync(Object time);

  /// No description provided for @offlineNoSyncYet.
  ///
  /// In en, this message translates to:
  /// **'We\'ll update when you\'re back online'**
  String get offlineNoSyncYet;

  /// No description provided for @offlineNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications can\'t load while you\'re offline. Connect and try again.'**
  String get offlineNotifications;

  /// No description provided for @refreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t refresh. Check your connection and try again.'**
  String get refreshFailed;

  /// No description provided for @startPhotosCta.
  ///
  /// In en, this message translates to:
  /// **'Start photos'**
  String get startPhotosCta;

  /// No description provided for @switchOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get switchOn;

  /// No description provided for @switchOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get switchOff;

  /// No description provided for @releaseVersionDate.
  ///
  /// In en, this message translates to:
  /// **'Version {version} – {date}'**
  String releaseVersionDate(Object version, Object date);

  /// No description provided for @feedbackTypeFeature.
  ///
  /// In en, this message translates to:
  /// **'Feature request'**
  String get feedbackTypeFeature;

  /// No description provided for @feedbackTypeBug.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get feedbackTypeBug;

  /// No description provided for @feedbackTypeQuestion.
  ///
  /// In en, this message translates to:
  /// **'General question'**
  String get feedbackTypeQuestion;

  /// No description provided for @feedbackTypeImprovement.
  ///
  /// In en, this message translates to:
  /// **'Improvement'**
  String get feedbackTypeImprovement;

  /// No description provided for @feedbackTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get feedbackTypeOther;

  /// No description provided for @reqTitle.
  ///
  /// In en, this message translates to:
  /// **'My requests'**
  String get reqTitle;

  /// No description provided for @refreshAction.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refreshAction;

  /// No description provided for @newRequest.
  ///
  /// In en, this message translates to:
  /// **'New request'**
  String get newRequest;

  /// No description provided for @reqEmptyAll.
  ///
  /// In en, this message translates to:
  /// **'No requests yet'**
  String get reqEmptyAll;

  /// No description provided for @reqEmptyFilter.
  ///
  /// In en, this message translates to:
  /// **'No requests with this status'**
  String get reqEmptyFilter;

  /// No description provided for @reqEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Tap “New request” to send one to your supervisor'**
  String get reqEmptyHint;

  /// No description provided for @annualLeaveBalance.
  ///
  /// In en, this message translates to:
  /// **'Annual leave balance'**
  String get annualLeaveBalance;

  /// No description provided for @weeklyOffPlan.
  ///
  /// In en, this message translates to:
  /// **'Weekly day-off plan'**
  String get weeklyOffPlan;

  /// No description provided for @daysOffPerMonth.
  ///
  /// In en, this message translates to:
  /// **'4 days off/month'**
  String get daysOffPerMonth;

  /// No description provided for @weeklyDayOff.
  ///
  /// In en, this message translates to:
  /// **'Weekly day off'**
  String get weeklyDayOff;

  /// No description provided for @oneDayEvery7.
  ///
  /// In en, this message translates to:
  /// **'1 day every 7 days'**
  String get oneDayEvery7;

  /// No description provided for @hourlyPermission.
  ///
  /// In en, this message translates to:
  /// **'Hourly permission'**
  String get hourlyPermission;

  /// No description provided for @availableLabel.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get availableLabel;

  /// No description provided for @annualBalance21.
  ///
  /// In en, this message translates to:
  /// **'Annual: 21 days'**
  String get annualBalance21;

  /// No description provided for @onceActivated.
  ///
  /// In en, this message translates to:
  /// **'Once activated'**
  String get onceActivated;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @statusPendingReview.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get statusPendingReview;

  /// No description provided for @statusApprovedPl.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get statusApprovedPl;

  /// No description provided for @statusRejectedPl.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get statusRejectedPl;

  /// No description provided for @leaveSick.
  ///
  /// In en, this message translates to:
  /// **'Sick leave'**
  String get leaveSick;

  /// No description provided for @leaveEmergency.
  ///
  /// In en, this message translates to:
  /// **'Emergency leave'**
  String get leaveEmergency;

  /// No description provided for @excuseLate.
  ///
  /// In en, this message translates to:
  /// **'Late arrival'**
  String get excuseLate;

  /// No description provided for @excuseEarlyLeave.
  ///
  /// In en, this message translates to:
  /// **'Early leave'**
  String get excuseEarlyLeave;

  /// No description provided for @excuseAbsence.
  ///
  /// In en, this message translates to:
  /// **'Excused absence'**
  String get excuseAbsence;

  /// No description provided for @leaveUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid leave'**
  String get leaveUnpaid;

  /// No description provided for @leaveAnnual.
  ///
  /// In en, this message translates to:
  /// **'Annual leave'**
  String get leaveAnnual;

  /// No description provided for @statusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get statusApproved;

  /// No description provided for @statusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get statusRejected;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get statusPending;

  /// No description provided for @previewAttachment.
  ///
  /// In en, this message translates to:
  /// **'Preview attachment'**
  String get previewAttachment;

  /// No description provided for @cancelRequest.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get cancelRequest;

  /// No description provided for @cancelRequestConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this request?'**
  String get cancelRequestConfirm;

  /// No description provided for @keepRequest.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get keepRequest;

  /// No description provided for @yesCancel.
  ///
  /// In en, this message translates to:
  /// **'Yes, cancel'**
  String get yesCancel;

  /// No description provided for @requestCancelled.
  ///
  /// In en, this message translates to:
  /// **'Request cancelled'**
  String get requestCancelled;

  /// No description provided for @requestType.
  ///
  /// In en, this message translates to:
  /// **'Request type'**
  String get requestType;

  /// No description provided for @weeklyPlanAvailableInfo.
  ///
  /// In en, this message translates to:
  /// **'You can request: hourly permission, an excused absence, or unpaid leave.'**
  String get weeklyPlanAvailableInfo;

  /// No description provided for @remainingDays.
  ///
  /// In en, this message translates to:
  /// **'Remaining: {count} days'**
  String remainingDays(int count);

  /// No description provided for @usedDays.
  ///
  /// In en, this message translates to:
  /// **'Used: {count} days'**
  String usedDays(int count);

  /// No description provided for @totalQuotaDays.
  ///
  /// In en, this message translates to:
  /// **'Total: {count} days'**
  String totalQuotaDays(int count);

  /// No description provided for @forYear.
  ///
  /// In en, this message translates to:
  /// **'For {year}'**
  String forYear(int year);

  /// No description provided for @reasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String reasonLabel(Object reason);

  /// No description provided for @rejectReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Rejection reason: {reason}'**
  String rejectReasonLabel(Object reason);

  /// No description provided for @approvedBy.
  ///
  /// In en, this message translates to:
  /// **'Approved by {name}'**
  String approvedBy(Object name);

  /// No description provided for @homeSupervisorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Your supervisors'**
  String get homeSupervisorsTitle;

  /// No description provided for @homeGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hi, {firstName}'**
  String homeGreeting(Object firstName);

  /// No description provided for @roleFieldSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Field supervisor'**
  String get roleFieldSupervisor;

  /// No description provided for @homeCoreDuties.
  ///
  /// In en, this message translates to:
  /// **'Your core duties'**
  String get homeCoreDuties;

  /// No description provided for @homeDutyAttendance.
  ///
  /// In en, this message translates to:
  /// **'Check in and out from the branch location'**
  String get homeDutyAttendance;

  /// No description provided for @homeDutyTasks.
  ///
  /// In en, this message translates to:
  /// **'Complete and track your daily tasks'**
  String get homeDutyTasks;

  /// No description provided for @homeDutyPhotos.
  ///
  /// In en, this message translates to:
  /// **'Take proof-of-work photos at your zone'**
  String get homeDutyPhotos;

  /// No description provided for @whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get whatsapp;

  /// No description provided for @companySupervisor.
  ///
  /// In en, this message translates to:
  /// **'Company supervisor'**
  String get companySupervisor;

  /// No description provided for @supervisorOfCompany.
  ///
  /// In en, this message translates to:
  /// **'Supervisor · {companyName}'**
  String supervisorOfCompany(Object companyName);

  /// No description provided for @assignedCompanySupervisor.
  ///
  /// In en, this message translates to:
  /// **'Assigned company supervisor'**
  String get assignedCompanySupervisor;

  /// No description provided for @callAction.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get callAction;

  /// Shown on the supervisor card on the delegate home when the supervisor has no phone number (TAS-524).
  ///
  /// In en, this message translates to:
  /// **'No phone number'**
  String get supervisorNoPhone;

  /// No description provided for @offerPhotosTitle.
  ///
  /// In en, this message translates to:
  /// **'Offer photos'**
  String get offerPhotosTitle;

  /// No description provided for @offerPhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Take and send photos from your zone'**
  String get offerPhotosSubtitle;

  /// No description provided for @homeAttendanceSummary.
  ///
  /// In en, this message translates to:
  /// **'Attendance – {monthName}'**
  String homeAttendanceSummary(Object monthName);

  /// No description provided for @detailsAction.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get detailsAction;

  /// No description provided for @statAttended.
  ///
  /// In en, this message translates to:
  /// **'Attended'**
  String get statAttended;

  /// No description provided for @daysCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String daysCount(int count);

  /// No description provided for @statAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get statAbsent;

  /// No description provided for @statDaysOff.
  ///
  /// In en, this message translates to:
  /// **'Days off'**
  String get statDaysOff;

  /// No description provided for @leavesOfFour.
  ///
  /// In en, this message translates to:
  /// **'{count} of 4 days'**
  String leavesOfFour(int count);

  /// No description provided for @workPolicyNote.
  ///
  /// In en, this message translates to:
  /// **'26 workdays/month • 4 days off not counted as absence'**
  String get workPolicyNote;

  /// No description provided for @chainGomlaMarket.
  ///
  /// In en, this message translates to:
  /// **'Gomla Market'**
  String get chainGomlaMarket;

  /// No description provided for @chainFathallaMarket.
  ///
  /// In en, this message translates to:
  /// **'Fathalla Market'**
  String get chainFathallaMarket;

  /// No description provided for @chainZahranMarket.
  ///
  /// In en, this message translates to:
  /// **'Zahran Market'**
  String get chainZahranMarket;

  /// No description provided for @recentBranchActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get recentBranchActivity;

  /// No description provided for @viewLog.
  ///
  /// In en, this message translates to:
  /// **'View history'**
  String get viewLog;

  /// No description provided for @unknownBranch.
  ///
  /// In en, this message translates to:
  /// **'Unknown branch'**
  String get unknownBranch;

  /// No description provided for @durationHm.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String durationHm(Object hours, Object minutes);

  /// No description provided for @branchLabel.
  ///
  /// In en, this message translates to:
  /// **'Branch: {cleanBranchName}'**
  String branchLabel(Object cleanBranchName);

  /// No description provided for @homeRequestsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Submit and track leave and excuse requests'**
  String get homeRequestsSubtitle;

  /// No description provided for @companySupervisorWithName.
  ///
  /// In en, this message translates to:
  /// **'Company supervisor ({companyName})'**
  String companySupervisorWithName(Object companyName);

  /// No description provided for @errorWithMessage.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String errorWithMessage(Object error);

  /// No description provided for @noSupervisorForCompany.
  ///
  /// In en, this message translates to:
  /// **'No supervisor registered for this company yet'**
  String get noSupervisorForCompany;

  /// No description provided for @pendingCountBadge.
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String pendingCountBadge(Object count);

  /// No description provided for @orgMarketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing'**
  String get orgMarketing;

  /// No description provided for @orgAdminPanel.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get orgAdminPanel;

  /// No description provided for @orgAccounting.
  ///
  /// In en, this message translates to:
  /// **'Finance & accounting'**
  String get orgAccounting;

  /// No description provided for @switchedToOrg.
  ///
  /// In en, this message translates to:
  /// **'Switched to {orgLabel}'**
  String switchedToOrg(Object orgLabel);

  /// No description provided for @unknownOrganization.
  ///
  /// In en, this message translates to:
  /// **'Unknown organization'**
  String get unknownOrganization;

  /// No description provided for @alreadyInOrg.
  ///
  /// In en, this message translates to:
  /// **'You\'re already in this organization.'**
  String get alreadyInOrg;

  /// No description provided for @logoutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Log out?\nYour local data will be saved first.'**
  String get logoutConfirm;

  /// No description provided for @logoutDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out?'**
  String get logoutDialogTitle;

  /// No description provided for @logoutDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Your local data is saved first'**
  String get logoutDialogBody;

  /// No description provided for @logoutPendingPhotosWarning.
  ///
  /// In en, this message translates to:
  /// **'Wait! {count} photos are still on this phone. If you sign out now they will not upload until you sign in again with this account.'**
  String logoutPendingPhotosWarning(int count);

  /// No description provided for @logoutWaitForPhotos.
  ///
  /// In en, this message translates to:
  /// **'Wait'**
  String get logoutWaitForPhotos;

  /// No description provided for @logoutAnyway.
  ///
  /// In en, this message translates to:
  /// **'Sign out anyway'**
  String get logoutAnyway;

  /// No description provided for @photoSyncFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'{count} photos failed to upload, tap to retry'**
  String photoSyncFailedRetry(int count);

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t log out. If it keeps happening, call support and give them the number {code}'**
  String logoutFailed(String code);

  /// No description provided for @backAction.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backAction;

  /// No description provided for @sendFeedback.
  ///
  /// In en, this message translates to:
  /// **'Send feedback'**
  String get sendFeedback;

  /// No description provided for @rateTheApp.
  ///
  /// In en, this message translates to:
  /// **'Rate the app'**
  String get rateTheApp;

  /// No description provided for @manageFeedback.
  ///
  /// In en, this message translates to:
  /// **'Manage feedback'**
  String get manageFeedback;

  /// No description provided for @myFeedback.
  ///
  /// In en, this message translates to:
  /// **'My feedback'**
  String get myFeedback;

  /// No description provided for @photoPermissions2.
  ///
  /// In en, this message translates to:
  /// **'Photo permissions'**
  String get photoPermissions2;

  /// No description provided for @appColor.
  ///
  /// In en, this message translates to:
  /// **'App color'**
  String get appColor;

  /// No description provided for @attCheckingZone.
  ///
  /// In en, this message translates to:
  /// **'Checking location…'**
  String get attCheckingZone;

  /// No description provided for @attVerifyingCoords.
  ///
  /// In en, this message translates to:
  /// **'Checking your location…'**
  String get attVerifyingCoords;

  /// No description provided for @attInsideZone.
  ///
  /// In en, this message translates to:
  /// **'You\'re in the work zone'**
  String get attInsideZone;

  /// No description provided for @attWithinBranchRange.
  ///
  /// In en, this message translates to:
  /// **'Within range of {branch}'**
  String attWithinBranchRange(Object branch);

  /// No description provided for @attOutsideZone.
  ///
  /// In en, this message translates to:
  /// **'You\'re outside the work zone'**
  String get attOutsideZone;

  /// No description provided for @attMoveCloserTo.
  ///
  /// In en, this message translates to:
  /// **'Move closer to {branch} to check in'**
  String attMoveCloserTo(Object branch);

  /// No description provided for @attOutsideApprovedBranches.
  ///
  /// In en, this message translates to:
  /// **'You\'re not at an approved branch'**
  String get attOutsideApprovedBranches;

  /// No description provided for @distanceKmM.
  ///
  /// In en, this message translates to:
  /// **'{km} km ({meters} m)'**
  String distanceKmM(Object km, Object meters);

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @currentMonth.
  ///
  /// In en, this message translates to:
  /// **'Current month'**
  String get currentMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @attWorkPolicyNote.
  ///
  /// In en, this message translates to:
  /// **'26 workdays • 4 days off not counted as absence'**
  String get attWorkPolicyNote;

  /// No description provided for @distanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance: {formattedDistance}'**
  String distanceLabel(Object formattedDistance);

  /// No description provided for @radiusLabel.
  ///
  /// In en, this message translates to:
  /// **'Allowed radius: {allowedRadius} m'**
  String radiusLabel(Object allowedRadius);

  /// No description provided for @recheckLocation.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get recheckLocation;

  /// No description provided for @activeChain.
  ///
  /// In en, this message translates to:
  /// **'Current chain'**
  String get activeChain;

  /// No description provided for @attChainLabel.
  ///
  /// In en, this message translates to:
  /// **'Chain'**
  String get attChainLabel;

  /// No description provided for @attBranchLabel.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get attBranchLabel;

  /// No description provided for @attAllBranches.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get attAllBranches;

  /// No description provided for @attMonthProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Days attended of work days'**
  String get attMonthProgressTitle;

  /// No description provided for @attMonthProgress.
  ///
  /// In en, this message translates to:
  /// **'Attended {count} of {total} work days'**
  String attMonthProgress(int count, int total);

  /// No description provided for @attDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get attDurationLabel;

  /// No description provided for @attCheckInLabel.
  ///
  /// In en, this message translates to:
  /// **'Check-in'**
  String get attCheckInLabel;

  /// No description provided for @attCheckOutLabel.
  ///
  /// In en, this message translates to:
  /// **'Check-out'**
  String get attCheckOutLabel;

  /// No description provided for @notifKindAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get notifKindAttention;

  /// No description provided for @notifKindDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get notifKindDone;

  /// No description provided for @notifKindChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get notifKindChange;

  /// No description provided for @notifKindWork.
  ///
  /// In en, this message translates to:
  /// **'To do'**
  String get notifKindWork;

  /// No description provided for @notifKindAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get notifKindAttendance;

  /// No description provided for @notifKindInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get notifKindInfo;

  /// No description provided for @reqRejectReasonTitle.
  ///
  /// In en, this message translates to:
  /// **'Reason for rejection'**
  String get reqRejectReasonTitle;

  /// No description provided for @reqDecidedBy.
  ///
  /// In en, this message translates to:
  /// **'Decided by'**
  String get reqDecidedBy;

  /// No description provided for @reqHoursWord.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{hour} other{hours}}'**
  String reqHoursWord(int count);

  /// No description provided for @reqDaysWord.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{day} other{days}}'**
  String reqDaysWord(int count);

  /// No description provided for @reqDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get reqDurationLabel;

  /// No description provided for @reqFilterPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get reqFilterPending;

  /// No description provided for @photosCaptureAction.
  ///
  /// In en, this message translates to:
  /// **'Photograph a display'**
  String get photosCaptureAction;

  /// No description provided for @photoLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the photo'**
  String get photoLoadFailed;

  /// No description provided for @photoPendingBanner.
  ///
  /// In en, this message translates to:
  /// **'This photo is still on the phone. It uploads when you are back online.'**
  String get photoPendingBanner;

  /// No description provided for @photoBannerOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get photoBannerOk;

  /// No description provided for @photoShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get photoShare;

  /// No description provided for @photoShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share the photo'**
  String get photoShareFailed;

  /// No description provided for @photoOpenMap.
  ///
  /// In en, this message translates to:
  /// **'Open on the map'**
  String get photoOpenMap;

  /// No description provided for @photoMapFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the map'**
  String get photoMapFailed;

  /// No description provided for @photoPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous photo'**
  String get photoPrevious;

  /// No description provided for @photoNext.
  ///
  /// In en, this message translates to:
  /// **'Next photo'**
  String get photoNext;

  /// No description provided for @photoCounter.
  ///
  /// In en, this message translates to:
  /// **'{index} of {total}'**
  String photoCounter(int index, int total);

  /// No description provided for @photoSemantic.
  ///
  /// In en, this message translates to:
  /// **'Photo at {branch}, {time}'**
  String photoSemantic(String branch, String time);

  /// No description provided for @profileWorkInfo.
  ///
  /// In en, this message translates to:
  /// **'Work details'**
  String get profileWorkInfo;

  /// No description provided for @profileDelegateCode.
  ///
  /// In en, this message translates to:
  /// **'Delegate code'**
  String get profileDelegateCode;

  /// No description provided for @profileChains.
  ///
  /// In en, this message translates to:
  /// **'Chains'**
  String get profileChains;

  /// No description provided for @profileCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get profileCopy;

  /// No description provided for @profileCopied.
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get profileCopied;

  /// No description provided for @profileShowId.
  ///
  /// In en, this message translates to:
  /// **'Show number'**
  String get profileShowId;

  /// No description provided for @profileHideId.
  ///
  /// In en, this message translates to:
  /// **'Hide number'**
  String get profileHideId;

  /// No description provided for @taskStart.
  ///
  /// In en, this message translates to:
  /// **'Start task'**
  String get taskStart;

  /// No description provided for @taskFinish.
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get taskFinish;

  /// No description provided for @taskOverdueLabel.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get taskOverdueLabel;

  /// No description provided for @taskOverdueBanner.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{This task is 1 day overdue} other{This task is {count} days overdue}}'**
  String taskOverdueBanner(int count);

  /// No description provided for @taskDueInDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Tomorrow} other{In {count} days}}'**
  String taskDueInDays(int count);

  /// No description provided for @taskProofSection.
  ///
  /// In en, this message translates to:
  /// **'Proof of work'**
  String get taskProofSection;

  /// No description provided for @taskFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get taskFrom;

  /// No description provided for @taskAssignedToLabel.
  ///
  /// In en, this message translates to:
  /// **'For'**
  String get taskAssignedToLabel;

  /// No description provided for @taskAssignedAll.
  ///
  /// In en, this message translates to:
  /// **'All delegates'**
  String get taskAssignedAll;

  /// No description provided for @taskSentAt.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get taskSentAt;

  /// No description provided for @taskDoneAt.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get taskDoneAt;

  /// No description provided for @taskSharedForYouOnly.
  ///
  /// In en, this message translates to:
  /// **'A task for everyone: marking it done marks it for you only'**
  String get taskSharedForYouOnly;

  /// No description provided for @taskProofRequiredMessage.
  ///
  /// In en, this message translates to:
  /// **'Photo needed: this task needs a photo proving you did it'**
  String get taskProofRequiredMessage;

  /// No description provided for @taskProofRequiredOption.
  ///
  /// In en, this message translates to:
  /// **'Require a proof photo before «Done»'**
  String get taskProofRequiredOption;

  /// No description provided for @taskCompletedByCount.
  ///
  /// In en, this message translates to:
  /// **'Done by: {count}'**
  String taskCompletedByCount(int count);

  /// No description provided for @tasksFilterOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get tasksFilterOpen;

  /// No description provided for @tasksFilterDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get tasksFilterDone;

  /// No description provided for @tasksGroupOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get tasksGroupOverdue;

  /// No description provided for @tasksGroupOpen.
  ///
  /// In en, this message translates to:
  /// **'Coming up'**
  String get tasksGroupOpen;

  /// No description provided for @tasksGroupDone.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get tasksGroupDone;

  /// No description provided for @taskLateBy.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day late} other{{count} days late}}'**
  String taskLateBy(int count);

  /// No description provided for @captureStepPlace.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get captureStepPlace;

  /// No description provided for @captureStepPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get captureStepPhotos;

  /// No description provided for @capturePermissionUntil.
  ///
  /// In en, this message translates to:
  /// **'Permission valid until {date}'**
  String capturePermissionUntil(String date);

  /// No description provided for @photoStampLocating.
  ///
  /// In en, this message translates to:
  /// **'Finding your location…'**
  String get photoStampLocating;

  /// No description provided for @photoStampReady.
  ///
  /// In en, this message translates to:
  /// **'This location goes on the photo'**
  String get photoStampReady;

  /// No description provided for @photoStampNoLocation.
  ///
  /// In en, this message translates to:
  /// **'Location not available'**
  String get photoStampNoLocation;

  /// No description provided for @photoStampNoLocationHint.
  ///
  /// In en, this message translates to:
  /// **'The photo is saved without a location. Check that GPS and the location permission are on.'**
  String get photoStampNoLocationHint;

  /// No description provided for @photoStampMocked.
  ///
  /// In en, this message translates to:
  /// **'Location not trusted (mock location). The photo will say so'**
  String get photoStampMocked;

  /// No description provided for @photoStampRetry.
  ///
  /// In en, this message translates to:
  /// **'Find location again'**
  String get photoStampRetry;

  /// No description provided for @captureTapToReview.
  ///
  /// In en, this message translates to:
  /// **'Tap a photo to view it large, retake or remove it.'**
  String get captureTapToReview;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsAuto;

  /// No description provided for @settingsContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get settingsContrast;

  /// No description provided for @settingsContrastHint.
  ///
  /// In en, this message translates to:
  /// **'For text and borders. «High» reads better in sunlight.'**
  String get settingsContrastHint;

  /// No description provided for @settingsContrastStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get settingsContrastStandard;

  /// No description provided for @settingsContrastMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get settingsContrastMedium;

  /// No description provided for @settingsContrastHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get settingsContrastHigh;

  /// No description provided for @settingsColorHint.
  ///
  /// In en, this message translates to:
  /// **'Every app colour is generated from this one.'**
  String get settingsColorHint;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @feedbackOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get feedbackOpen;

  /// No description provided for @feedbackAnswered.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get feedbackAnswered;

  /// No description provided for @feedbackSentAt.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get feedbackSentAt;

  /// No description provided for @feedbackHasAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get feedbackHasAnswer;

  /// No description provided for @feedbackNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get feedbackNoAnswer;

  /// No description provided for @feedbackYourMessage.
  ///
  /// In en, this message translates to:
  /// **'Your message'**
  String get feedbackYourMessage;

  /// No description provided for @feedbackScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Attached screenshot'**
  String get feedbackScreenshot;

  /// No description provided for @feedbackNoAnswerYet.
  ///
  /// In en, this message translates to:
  /// **'No answer yet. You will get a notification when the team replies.'**
  String get feedbackNoAnswerYet;

  /// No description provided for @allChains.
  ///
  /// In en, this message translates to:
  /// **'All chains'**
  String get allChains;

  /// No description provided for @attNoSessionsInChain.
  ///
  /// In en, this message translates to:
  /// **'No attendance records for {chain} this month'**
  String attNoSessionsInChain(Object chain);

  /// No description provided for @attDaysInOtherChains.
  ///
  /// In en, this message translates to:
  /// **'You have {count} attended days in other chains.'**
  String attDaysInOtherChains(Object count);

  /// No description provided for @attAutoClosedNote.
  ///
  /// In en, this message translates to:
  /// **'Checked out automatically 11.5 hours after the shift started, since no check-out was recorded'**
  String get attAutoClosedNote;

  /// No description provided for @autoClosedAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto-closed (11.5h)'**
  String get autoClosedAuto;

  /// No description provided for @checkOut2.
  ///
  /// In en, this message translates to:
  /// **'Check out'**
  String get checkOut2;

  /// No description provided for @attCheckingLocation.
  ///
  /// In en, this message translates to:
  /// **'Checking location…'**
  String get attCheckingLocation;

  /// No description provided for @checkIn2.
  ///
  /// In en, this message translates to:
  /// **'Check in'**
  String get checkIn2;

  /// No description provided for @noBranchesForOrg.
  ///
  /// In en, this message translates to:
  /// **'No branches for this organization yet'**
  String get noBranchesForOrg;

  /// No description provided for @attYouAreWithinBranch.
  ///
  /// In en, this message translates to:
  /// **'You are within range of {branch}'**
  String attYouAreWithinBranch(Object branch);

  /// No description provided for @attMoveCloser.
  ///
  /// In en, this message translates to:
  /// **'Move closer to the branch to check in'**
  String get attMoveCloser;

  /// No description provided for @attCheckInSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Check-in saved on this device. It will sync when you are back online.'**
  String get attCheckInSavedOffline;

  /// No description provided for @attCheckOutSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Check-out saved on this device. It will sync when you are back online.'**
  String get attCheckOutSavedOffline;

  /// No description provided for @syncDone.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get syncDone;

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sync'**
  String get syncFailed;

  /// No description provided for @attDelegateOfCompany.
  ///
  /// In en, this message translates to:
  /// **'Delegate · {companyName}'**
  String attDelegateOfCompany(Object companyName);

  /// No description provided for @attendanceLog.
  ///
  /// In en, this message translates to:
  /// **'Attendance history'**
  String get attendanceLog;

  /// No description provided for @distanceMeters.
  ///
  /// In en, this message translates to:
  /// **'{meters} m'**
  String distanceMeters(Object meters);

  /// No description provided for @attLocatingYou.
  ///
  /// In en, this message translates to:
  /// **'Finding your location and checking branches…'**
  String get attLocatingYou;

  /// No description provided for @attLocatingShort.
  ///
  /// In en, this message translates to:
  /// **'Finding your location…'**
  String get attLocatingShort;

  /// No description provided for @attEarlyCheckOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Check out already?'**
  String get attEarlyCheckOutTitle;

  /// No description provided for @attEarlyCheckOutBody.
  ///
  /// In en, this message translates to:
  /// **'You checked in {minutes} min ago. Checking out now will close this attendance.'**
  String attEarlyCheckOutBody(int minutes);

  /// No description provided for @attEarlyCheckOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Yes, check out'**
  String get attEarlyCheckOutConfirm;

  /// No description provided for @attEarlyCheckOutCancel.
  ///
  /// In en, this message translates to:
  /// **'Stay checked in'**
  String get attEarlyCheckOutCancel;

  /// No description provided for @attOutsideCheckOutTitle.
  ///
  /// In en, this message translates to:
  /// **'You are away from the branch'**
  String get attOutsideCheckOutTitle;

  /// No description provided for @attOutsideCheckOutBody.
  ///
  /// In en, this message translates to:
  /// **'Your check-out will be saved, but your supervisor will see it was outside the branch ({meters} m).'**
  String attOutsideCheckOutBody(int meters);

  /// No description provided for @attOutsideCheckOutBodyNoDistance.
  ///
  /// In en, this message translates to:
  /// **'Your check-out will be saved, but your supervisor will see it was outside the branch.'**
  String get attOutsideCheckOutBodyNoDistance;

  /// No description provided for @attOutsideCheckOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Check out'**
  String get attOutsideCheckOutConfirm;

  /// No description provided for @attOutsideCheckOutCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get attOutsideCheckOutCancel;

  /// No description provided for @attLocationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get your location. Turn on GPS.'**
  String get attLocationUnavailable;

  /// No description provided for @attLocationUnknown.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get your location.'**
  String get attLocationUnknown;

  /// No description provided for @attInsideBranchWithDistance.
  ///
  /// In en, this message translates to:
  /// **'You are within range of {branch} ({meters} m)'**
  String attInsideBranchWithDistance(Object branch, Object meters);

  /// No description provided for @attPickBranchTitle.
  ///
  /// In en, this message translates to:
  /// **'You are within range of more than one branch. Pick the branch you work at'**
  String get attPickBranchTitle;

  /// No description provided for @attOutsideBranchWithRadius.
  ///
  /// In en, this message translates to:
  /// **'You are outside the branch range ({meters} m). Allowed range: {radius} m.'**
  String attOutsideBranchWithRadius(Object meters, Object radius);

  /// No description provided for @attEnsureGps.
  ///
  /// In en, this message translates to:
  /// **'Make sure GPS is on and wait for your location.'**
  String get attEnsureGps;

  /// No description provided for @attCannotActOutside.
  ///
  /// In en, this message translates to:
  /// **'You can\'t {action} while outside the branch ({distance}). Please be inside the branch.'**
  String attCannotActOutside(Object action, Object distance);

  /// No description provided for @attCannotActOutsideNoDistance.
  ///
  /// In en, this message translates to:
  /// **'You can\'t {action} while outside the branch. Please be inside the branch.'**
  String attCannotActOutsideNoDistance(Object action);

  /// No description provided for @attCannotActOutsideAtBranch.
  ///
  /// In en, this message translates to:
  /// **'You can\'t {action} while outside {branch} ({distance}). Please be inside the branch.'**
  String attCannotActOutsideAtBranch(
    Object action,
    Object branch,
    Object distance,
  );

  /// No description provided for @attCannotActOutsideBranchOnly.
  ///
  /// In en, this message translates to:
  /// **'You can\'t {action} while outside {branch}. Please be inside the branch.'**
  String attCannotActOutsideBranchOnly(Object action, Object branch);

  /// No description provided for @attCheckingInAt.
  ///
  /// In en, this message translates to:
  /// **'Checking in at {branchName}…'**
  String attCheckingInAt(Object branchName);

  /// No description provided for @locationServicesOff.
  ///
  /// In en, this message translates to:
  /// **'Location services are off. Turn them on.'**
  String get locationServicesOff;

  /// No description provided for @locationPermissionDenied2.
  ///
  /// In en, this message translates to:
  /// **'Location permission denied'**
  String get locationPermissionDenied2;

  /// No description provided for @locationPermissionDeniedForever.
  ///
  /// In en, this message translates to:
  /// **'Location access is off. Turn it on in Settings.'**
  String get locationPermissionDeniedForever;

  /// No description provided for @fakeGpsDetected.
  ///
  /// In en, this message translates to:
  /// **'A fake GPS app was detected. Turn it off to check in or out.'**
  String get fakeGpsDetected;

  /// No description provided for @locationTimeout.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t get your location. Stand in an open area, open Google Maps until the blue dot settles, turn on Google Location Accuracy, then try again.'**
  String get locationTimeout;

  /// No description provided for @locationError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get your location. Try again.'**
  String get locationError;

  /// No description provided for @trustedTime.
  ///
  /// In en, this message translates to:
  /// **'Trusted time'**
  String get trustedTime;

  /// No description provided for @attActionCheckIn.
  ///
  /// In en, this message translates to:
  /// **'check in'**
  String get attActionCheckIn;

  /// No description provided for @attActionCheckOut.
  ///
  /// In en, this message translates to:
  /// **'check out'**
  String get attActionCheckOut;

  /// No description provided for @userNotFound.
  ///
  /// In en, this message translates to:
  /// **'User not found'**
  String get userNotFound;

  /// No description provided for @accountNotIdentified.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t identify the account'**
  String get accountNotIdentified;

  /// No description provided for @profilePhotoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Profile photo updated'**
  String get profilePhotoUpdated;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload the photo. If it keeps happening, call support and give them the number {code}'**
  String photoUploadFailed(String code);

  /// No description provided for @profilePhotoDeleted.
  ///
  /// In en, this message translates to:
  /// **'Profile photo deleted'**
  String get profilePhotoDeleted;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove the photo. If it keeps happening, call support and give them the number {code}'**
  String photoDeleteFailed(String code);

  /// No description provided for @profilePhoto.
  ///
  /// In en, this message translates to:
  /// **'Profile photo'**
  String get profilePhoto;

  /// No description provided for @takePhotoCamera.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhotoCamera;

  /// No description provided for @chooseFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseFromGallery;

  /// No description provided for @removeCurrentPhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get removeCurrentPhoto;

  /// No description provided for @roleSuperAdmin2.
  ///
  /// In en, this message translates to:
  /// **'Super admin'**
  String get roleSuperAdmin2;

  /// No description provided for @roleTechSupport2.
  ///
  /// In en, this message translates to:
  /// **'Technical support'**
  String get roleTechSupport2;

  /// No description provided for @roleOrgAdmin2.
  ///
  /// In en, this message translates to:
  /// **'Organization admin'**
  String get roleOrgAdmin2;

  /// No description provided for @roleCompanyAdmin2.
  ///
  /// In en, this message translates to:
  /// **'Company supervisor'**
  String get roleCompanyAdmin2;

  /// No description provided for @roleHrOfficer.
  ///
  /// In en, this message translates to:
  /// **'HR officer'**
  String get roleHrOfficer;

  /// No description provided for @roleAccountant.
  ///
  /// In en, this message translates to:
  /// **'Accounting'**
  String get roleAccountant;

  /// No description provided for @roleMarketing2.
  ///
  /// In en, this message translates to:
  /// **'Marketing'**
  String get roleMarketing2;

  /// No description provided for @personalInfo.
  ///
  /// In en, this message translates to:
  /// **'Personal information'**
  String get personalInfo;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @phoneNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get phoneNumberLabel;

  /// No description provided for @securitySection.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securitySection;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @editField.
  ///
  /// In en, this message translates to:
  /// **'Edit {label}'**
  String editField(Object label);

  /// No description provided for @nameUpdated.
  ///
  /// In en, this message translates to:
  /// **'Name updated'**
  String get nameUpdated;

  /// No description provided for @emailUpdated.
  ///
  /// In en, this message translates to:
  /// **'Email updated'**
  String get emailUpdated;

  /// No description provided for @phoneUpdated.
  ///
  /// In en, this message translates to:
  /// **'Phone number updated'**
  String get phoneUpdated;

  /// No description provided for @editName2.
  ///
  /// In en, this message translates to:
  /// **'Edit name'**
  String get editName2;

  /// No description provided for @editEmail.
  ///
  /// In en, this message translates to:
  /// **'Edit email'**
  String get editEmail;

  /// No description provided for @editPhone.
  ///
  /// In en, this message translates to:
  /// **'Edit phone number'**
  String get editPhone;

  /// No description provided for @fullName2.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullName2;

  /// No description provided for @newEmail.
  ///
  /// In en, this message translates to:
  /// **'New email'**
  String get newEmail;

  /// No description provided for @newPhone.
  ///
  /// In en, this message translates to:
  /// **'New phone number'**
  String get newPhone;

  /// No description provided for @enterName.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get enterName;

  /// No description provided for @enterEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get enterEmail;

  /// No description provided for @enterPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number'**
  String get enterPhone;

  /// No description provided for @nameMin3.
  ///
  /// In en, this message translates to:
  /// **'Name must be at least 3 characters'**
  String get nameMin3;

  /// No description provided for @invalidEmail2.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email'**
  String get invalidEmail2;

  /// No description provided for @invalidPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number'**
  String get invalidPhone;

  /// No description provided for @saveAction.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveAction;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed'**
  String get passwordChanged;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @enterCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your current password'**
  String get enterCurrentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @enterNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter a new password'**
  String get enterNewPassword;

  /// No description provided for @passwordMin6.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordMin6;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @enterConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm your password'**
  String get enterConfirmPassword;

  /// No description provided for @passwordsDontMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match'**
  String get passwordsDontMatch;

  /// No description provided for @refreshPolicy.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refreshPolicy;

  /// No description provided for @allPolicyItems.
  ///
  /// In en, this message translates to:
  /// **'All items ({count})'**
  String allPolicyItems(Object count);

  /// No description provided for @penPolicyCardBody.
  ///
  /// In en, this message translates to:
  /// **'The deduction for each violation, first time and when repeated.'**
  String get penPolicyCardBody;

  /// No description provided for @searchPolicy.
  ///
  /// In en, this message translates to:
  /// **'Search the policy'**
  String get searchPolicy;

  /// No description provided for @allWithCount.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String allWithCount(Object count);

  /// No description provided for @adminRestricted.
  ///
  /// In en, this message translates to:
  /// **'Admin only'**
  String get adminRestricted;

  /// No description provided for @firstTime.
  ///
  /// In en, this message translates to:
  /// **'First time'**
  String get firstTime;

  /// No description provided for @amountEgp.
  ///
  /// In en, this message translates to:
  /// **'{amount} EGP'**
  String amountEgp(Object amount);

  /// No description provided for @whenRepeated.
  ///
  /// In en, this message translates to:
  /// **'When repeated'**
  String get whenRepeated;

  /// No description provided for @perManagementDecision.
  ///
  /// In en, this message translates to:
  /// **'Per management decision'**
  String get perManagementDecision;

  /// No description provided for @plannedAction.
  ///
  /// In en, this message translates to:
  /// **'Action: {action}'**
  String plannedAction(Object action);

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get noResults;

  /// No description provided for @tryOtherSearch.
  ///
  /// In en, this message translates to:
  /// **'Try other words or a different category.'**
  String get tryOtherSearch;

  /// No description provided for @noViolationDocs.
  ///
  /// In en, this message translates to:
  /// **'No attachments'**
  String get noViolationDocs;

  /// No description provided for @violationReceipt.
  ///
  /// In en, this message translates to:
  /// **'Violation document'**
  String get violationReceipt;

  /// No description provided for @closeAction.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeAction;

  /// No description provided for @imageLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load image'**
  String get imageLoadFailed;

  /// No description provided for @openInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get openInBrowser;

  /// No description provided for @attachedDocuments.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get attachedDocuments;

  /// No description provided for @receiptNumber.
  ///
  /// In en, this message translates to:
  /// **'Document {number}'**
  String receiptNumber(Object number);

  /// No description provided for @photoReceipt.
  ///
  /// In en, this message translates to:
  /// **'Document photo'**
  String get photoReceipt;

  /// No description provided for @tapToPreview.
  ///
  /// In en, this message translates to:
  /// **'Tap to preview'**
  String get tapToPreview;

  /// No description provided for @tapToOpen.
  ///
  /// In en, this message translates to:
  /// **'Tap to open'**
  String get tapToOpen;

  /// No description provided for @deleteAllNotifications.
  ///
  /// In en, this message translates to:
  /// **'Delete all notifications'**
  String get deleteAllNotifications;

  /// No description provided for @deleteAllNotificationsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete all notifications from your list?\n(They won\'t appear in your account again but stay in the system log.)'**
  String get deleteAllNotificationsConfirm;

  /// No description provided for @allNotificationsDeleted.
  ///
  /// In en, this message translates to:
  /// **'All notifications deleted from your list'**
  String get allNotificationsDeleted;

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAll;

  /// No description provided for @sendNewNotification.
  ///
  /// In en, this message translates to:
  /// **'Send notification'**
  String get sendNewNotification;

  /// No description provided for @deleteNotification.
  ///
  /// In en, this message translates to:
  /// **'Delete notification'**
  String get deleteNotification;

  /// No description provided for @deleteNotificationConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this notification from your list?\n(It stays in the system log.)'**
  String get deleteNotificationConfirm;

  /// No description provided for @notificationDeleted.
  ///
  /// In en, this message translates to:
  /// **'Notification deleted'**
  String get notificationDeleted;

  /// No description provided for @notificationDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the notification. Try again.'**
  String get notificationDeleteFailed;

  /// No description provided for @allNotificationsDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the notifications. Try again.'**
  String get allNotificationsDeleteFailed;

  /// No description provided for @markAllReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t mark the notifications as read. Try again.'**
  String get markAllReadFailed;

  /// No description provided for @systemAdministration.
  ///
  /// In en, this message translates to:
  /// **'System administration'**
  String get systemAdministration;

  /// No description provided for @senderLine.
  ///
  /// In en, this message translates to:
  /// **'From: {name} ({role})'**
  String senderLine(Object name, Object role);

  /// No description provided for @markAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get markAsRead;

  /// No description provided for @viewTask.
  ///
  /// In en, this message translates to:
  /// **'View task'**
  String get viewTask;

  /// Notification list button that opens the photo-permission request (TAS-584)
  ///
  /// In en, this message translates to:
  /// **'View request'**
  String get viewPhotoRequest;

  /// No description provided for @photoRequestNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Could not load the request now. Pick it from the list.'**
  String get photoRequestNotLoaded;

  /// No description provided for @photoRequestNotOpen.
  ///
  /// In en, this message translates to:
  /// **'This request cannot be opened for photos now.'**
  String get photoRequestNotOpen;

  /// No description provided for @updateAppNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateAppNow;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @taskCompletedConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Task marked as completed'**
  String get taskCompletedConfirmed;

  /// No description provided for @taskStarted.
  ///
  /// In en, this message translates to:
  /// **'Task started'**
  String get taskStarted;

  /// No description provided for @noTasksNow.
  ///
  /// In en, this message translates to:
  /// **'No tasks right now'**
  String get noTasksNow;

  /// No description provided for @tasksAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Tasks will appear here as soon as they are assigned to you.'**
  String get tasksAppearHere;

  /// No description provided for @taskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Task deleted'**
  String get taskDeleted;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the task. If it keeps happening, call support and give them the number {code}'**
  String taskDeleteFailed(String code);

  /// No description provided for @timeAgoDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String timeAgoDays(int count);

  /// No description provided for @timeAgoHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String timeAgoHours(int count);

  /// No description provided for @timeAgoMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String timeAgoMinutes(int count);

  /// No description provided for @confirmDeletePhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete photo?'**
  String get confirmDeletePhoto;

  /// No description provided for @deletePhotoFromConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this photo sent by \"{delegateName}\" at \"{branch}\"?'**
  String deletePhotoFromConfirm(Object delegateName, Object branch);

  /// No description provided for @photoDeletePermanentNote.
  ///
  /// In en, this message translates to:
  /// **'The photo will be permanently deleted from the database and storage.'**
  String get photoDeletePermanentNote;

  /// No description provided for @deletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deletePermanently;

  /// No description provided for @chooseMonth.
  ///
  /// In en, this message translates to:
  /// **'Choose month'**
  String get chooseMonth;

  /// No description provided for @photosCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No photos} =1{1 photo} other{{count} photos}}'**
  String photosCount(int count);

  /// No description provided for @photoReportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo reports'**
  String get photoReportsTitle;

  /// No description provided for @refreshPhotos.
  ///
  /// In en, this message translates to:
  /// **'Refresh photos'**
  String get refreshPhotos;

  /// No description provided for @photosArchiveNote.
  ///
  /// In en, this message translates to:
  /// **'Photos are stored in the company archive, separate from delegate accounts'**
  String get photosArchiveNote;

  /// No description provided for @totalPhotos.
  ///
  /// In en, this message translates to:
  /// **'Total photos'**
  String get totalPhotos;

  /// No description provided for @branchesVisited.
  ///
  /// In en, this message translates to:
  /// **'Branches visited'**
  String get branchesVisited;

  /// No description provided for @activeDelegates.
  ///
  /// In en, this message translates to:
  /// **'Active delegates'**
  String get activeDelegates;

  /// No description provided for @byDate.
  ///
  /// In en, this message translates to:
  /// **'By date'**
  String get byDate;

  /// No description provided for @byBranch.
  ///
  /// In en, this message translates to:
  /// **'By branch'**
  String get byBranch;

  /// No description provided for @byDelegate.
  ///
  /// In en, this message translates to:
  /// **'By delegate'**
  String get byDelegate;

  /// No description provided for @photoReportsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load photo reports'**
  String get photoReportsLoadFailed;

  /// No description provided for @unknownDelegate.
  ///
  /// In en, this message translates to:
  /// **'Unknown delegate'**
  String get unknownDelegate;

  /// No description provided for @pendingOnPhone.
  ///
  /// In en, this message translates to:
  /// **'On phone'**
  String get pendingOnPhone;

  /// No description provided for @uploadedToServer.
  ///
  /// In en, this message translates to:
  /// **'Uploaded'**
  String get uploadedToServer;

  /// No description provided for @noPhotosInMonth.
  ///
  /// In en, this message translates to:
  /// **'No photos in {month}'**
  String noPhotosInMonth(Object month);

  /// No description provided for @useArrowsForMonths.
  ///
  /// In en, this message translates to:
  /// **'Use the arrows above to view earlier months.'**
  String get useArrowsForMonths;

  /// No description provided for @photoDetails.
  ///
  /// In en, this message translates to:
  /// **'Photo details'**
  String get photoDetails;

  /// No description provided for @deletePhotoPermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete photo permanently'**
  String get deletePhotoPermanently;

  /// No description provided for @pinchToZoom.
  ///
  /// In en, this message translates to:
  /// **'Pinch to zoom in'**
  String get pinchToZoom;

  /// No description provided for @deletePhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get deletePhoto;

  /// No description provided for @photoSavedToGallery.
  ///
  /// In en, this message translates to:
  /// **'Photo saved to your gallery.'**
  String get photoSavedToGallery;

  /// No description provided for @grantPhotosPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow photo access in your phone settings.'**
  String get grantPhotosPermission;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the photo. If it keeps happening, call support and give them the number {code}'**
  String photoSaveFailed(String code);

  /// No description provided for @savingPhoto.
  ///
  /// In en, this message translates to:
  /// **'Saving photo…'**
  String get savingPhoto;

  /// No description provided for @savedToPhone.
  ///
  /// In en, this message translates to:
  /// **'Saved to phone'**
  String get savedToPhone;

  /// No description provided for @savePhoto.
  ///
  /// In en, this message translates to:
  /// **'Save photo'**
  String get savePhoto;

  /// No description provided for @branchField.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get branchField;

  /// No description provided for @capturedAtField.
  ///
  /// In en, this message translates to:
  /// **'Captured at'**
  String get capturedAtField;

  /// No description provided for @delegateField.
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get delegateField;

  /// No description provided for @delegateCommentField.
  ///
  /// In en, this message translates to:
  /// **'Delegate\'s comment'**
  String get delegateCommentField;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the camera. If it keeps happening, call support and give them the number {code}'**
  String cameraOpenFailed(String code);

  /// No description provided for @photoRemovedFromSession.
  ///
  /// In en, this message translates to:
  /// **'Photo deleted'**
  String get photoRemovedFromSession;

  /// No description provided for @photoStampFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add the date and branch to the photo. It will be uploaded without them.'**
  String get photoStampFailed;

  /// No description provided for @offerPhotosSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Offer photos (supervisor)'**
  String get offerPhotosSupervisor;

  /// No description provided for @photosSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'{count} photos saved on this device. They will upload automatically when you are back online.'**
  String photosSavedOffline(Object count);

  /// No description provided for @photosUploaded.
  ///
  /// In en, this message translates to:
  /// **'{count} photos uploaded and the report saved.'**
  String photosUploaded(Object count);

  /// No description provided for @photoSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Photo saved on this device. It will upload automatically when you are back online.'**
  String get photoSavedOffline;

  /// No description provided for @photoUploaded.
  ///
  /// In en, this message translates to:
  /// **'Photo uploaded and the report saved.'**
  String get photoUploaded;

  /// No description provided for @loadingPhotoPermissions.
  ///
  /// In en, this message translates to:
  /// **'Loading photo permissions…'**
  String get loadingPhotoPermissions;

  /// No description provided for @choosePhotoPermission.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo permission *'**
  String get choosePhotoPermission;

  /// No description provided for @permissionOption.
  ///
  /// In en, this message translates to:
  /// **'{companyName}{dept} - {length} branches'**
  String permissionOption(Object companyName, Object dept, Object length);

  /// No description provided for @branchWithId.
  ///
  /// In en, this message translates to:
  /// **'Branch {id}'**
  String branchWithId(Object id);

  /// No description provided for @offerPhotoPermissionOf.
  ///
  /// In en, this message translates to:
  /// **'Photo permission: {companyName}'**
  String offerPhotoPermissionOf(Object companyName);

  /// No description provided for @companyLabel2.
  ///
  /// In en, this message translates to:
  /// **'Company: {companyName}'**
  String companyLabel2(Object companyName);

  /// No description provided for @departmentLabel.
  ///
  /// In en, this message translates to:
  /// **'Department: {department}'**
  String departmentLabel(Object department);

  /// No description provided for @noBranchesInPermissionFor.
  ///
  /// In en, this message translates to:
  /// **'No branches are registered for ({organizationName}) in this permission.'**
  String noBranchesInPermissionFor(Object organizationName);

  /// No description provided for @noBranchesInPermission.
  ///
  /// In en, this message translates to:
  /// **'No branches are set for this permission yet. Ask your supervisor to add them.'**
  String get noBranchesInPermission;

  /// No description provided for @chooseBranchOf.
  ///
  /// In en, this message translates to:
  /// **'Select branch ({organizationName}) *'**
  String chooseBranchOf(Object organizationName);

  /// No description provided for @chooseBranchRequired.
  ///
  /// In en, this message translates to:
  /// **'Select branch *'**
  String get chooseBranchRequired;

  /// No description provided for @takeOfferPhotos.
  ///
  /// In en, this message translates to:
  /// **'Take offer photos'**
  String get takeOfferPhotos;

  /// No description provided for @multiPhotoHint.
  ///
  /// In en, this message translates to:
  /// **'You can take several photos of this branch\'s products and stands at once'**
  String get multiPhotoHint;

  /// No description provided for @takeFirstPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take first photo'**
  String get takeFirstPhoto;

  /// No description provided for @visitGallery.
  ///
  /// In en, this message translates to:
  /// **'Visit photos'**
  String get visitGallery;

  /// No description provided for @addPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get addPhoto;

  /// No description provided for @photoNumber.
  ///
  /// In en, this message translates to:
  /// **'Photo {number}'**
  String photoNumber(Object number);

  /// No description provided for @retakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
  String get retakePhoto;

  /// No description provided for @viewPhotoFullScreen.
  ///
  /// In en, this message translates to:
  /// **'View full screen'**
  String get viewPhotoFullScreen;

  /// No description provided for @addAction.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addAction;

  /// No description provided for @visitNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Visit notes ({count} photos) (optional)'**
  String visitNotesLabel(Object count);

  /// No description provided for @visitNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Products displayed, shelf arranged and prices clearly visible…'**
  String get visitNotesHint;

  /// No description provided for @uploadingPhotoXofY.
  ///
  /// In en, this message translates to:
  /// **'Uploading photo {current} of {total}…'**
  String uploadingPhotoXofY(Object current, Object total);

  /// No description provided for @uploadingPhotosReport.
  ///
  /// In en, this message translates to:
  /// **'Uploading photos and saving the report…'**
  String get uploadingPhotosReport;

  /// No description provided for @nameCompanySupervisor.
  ///
  /// In en, this message translates to:
  /// **'{fullName} (company supervisor)'**
  String nameCompanySupervisor(Object fullName);

  /// No description provided for @chooseBranchFirst.
  ///
  /// In en, this message translates to:
  /// **'Choose a branch first.'**
  String get chooseBranchFirst;

  /// No description provided for @takeAtLeastOnePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take at least one photo before saving.'**
  String get takeAtLeastOnePhoto;

  /// No description provided for @submitReportCount.
  ///
  /// In en, this message translates to:
  /// **'Submit report ({count} photos)'**
  String submitReportCount(Object count);

  /// No description provided for @chooseBranchToStart.
  ///
  /// In en, this message translates to:
  /// **'Choose a branch to start taking photos'**
  String get chooseBranchToStart;

  /// No description provided for @chooseBranchHint.
  ///
  /// In en, this message translates to:
  /// **'Select the branch you are in from the list above to enable the camera button.'**
  String get chooseBranchHint;

  /// No description provided for @noPhotoPermissions.
  ///
  /// In en, this message translates to:
  /// **'No photo permissions right now'**
  String get noPhotoPermissions;

  /// No description provided for @askSupervisorForPermission.
  ///
  /// In en, this message translates to:
  /// **'Ask your supervisor for a photo permission.'**
  String get askSupervisorForPermission;

  /// No description provided for @photoReportsOf.
  ///
  /// In en, this message translates to:
  /// **'Photo reports: {companyName}'**
  String photoReportsOf(Object companyName);

  /// No description provided for @loadingPhotoReports.
  ///
  /// In en, this message translates to:
  /// **'Loading photo reports…'**
  String get loadingPhotoReports;

  /// No description provided for @noUploadedPhotos.
  ///
  /// In en, this message translates to:
  /// **'No uploaded photos yet'**
  String get noUploadedPhotos;

  /// No description provided for @filterByBranch.
  ///
  /// In en, this message translates to:
  /// **'Filter by branch'**
  String get filterByBranch;

  /// No description provided for @allBranches.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get allBranches;

  /// No description provided for @filterByDelegate.
  ///
  /// In en, this message translates to:
  /// **'Filter by delegate'**
  String get filterByDelegate;

  /// No description provided for @allDelegates2.
  ///
  /// In en, this message translates to:
  /// **'All delegates'**
  String get allDelegates2;

  /// No description provided for @shownResults.
  ///
  /// In en, this message translates to:
  /// **'Showing {shown} of {total}'**
  String shownResults(Object shown, Object total);

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @noComment.
  ///
  /// In en, this message translates to:
  /// **'No comment'**
  String get noComment;

  /// No description provided for @showMorePhotos.
  ///
  /// In en, this message translates to:
  /// **'Show more ({count} more photos)'**
  String showMorePhotos(Object count);

  /// No description provided for @loadingPhotosReports.
  ///
  /// In en, this message translates to:
  /// **'Loading photos and reports…'**
  String get loadingPhotosReports;

  /// No description provided for @syncingPhotosXofY.
  ///
  /// In en, this message translates to:
  /// **'Uploading photos ({synced} of {total})…'**
  String syncingPhotosXofY(Object synced, Object total);

  /// No description provided for @syncingRemainingPhotos.
  ///
  /// In en, this message translates to:
  /// **'Uploading remaining photos…'**
  String get syncingRemainingPhotos;

  /// No description provided for @photosSavedOnPhone.
  ///
  /// In en, this message translates to:
  /// **'{count} photos saved on the phone'**
  String photosSavedOnPhone(Object count);

  /// No description provided for @waitingToUpload.
  ///
  /// In en, this message translates to:
  /// **'Will upload when you are online'**
  String get waitingToUpload;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @noFeedbackYet.
  ///
  /// In en, this message translates to:
  /// **'No feedback yet'**
  String get noFeedbackYet;

  /// No description provided for @sendFirstFeedback.
  ///
  /// In en, this message translates to:
  /// **'Send your first feedback'**
  String get sendFirstFeedback;

  /// No description provided for @adminResponse.
  ///
  /// In en, this message translates to:
  /// **'Admin response'**
  String get adminResponse;

  /// No description provided for @feedbackIntro.
  ///
  /// In en, this message translates to:
  /// **'Your opinion matters. Help us improve the app'**
  String get feedbackIntro;

  /// No description provided for @feedbackType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get feedbackType;

  /// No description provided for @yourMessage.
  ///
  /// In en, this message translates to:
  /// **'Your message'**
  String get yourMessage;

  /// No description provided for @feedbackHint.
  ///
  /// In en, this message translates to:
  /// **'Write your feedback'**
  String get feedbackHint;

  /// No description provided for @enterMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter your message'**
  String get enterMessage;

  /// No description provided for @messageTooShort.
  ///
  /// In en, this message translates to:
  /// **'Message is too short (at least 10 characters)'**
  String get messageTooShort;

  /// No description provided for @screenshotOptional.
  ///
  /// In en, this message translates to:
  /// **'Screenshot (optional)'**
  String get screenshotOptional;

  /// No description provided for @chooseImage.
  ///
  /// In en, this message translates to:
  /// **'Choose photo'**
  String get chooseImage;

  /// No description provided for @sendRequestAction.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get sendRequestAction;

  /// No description provided for @sendAction.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendAction;

  /// No description provided for @thankYou.
  ///
  /// In en, this message translates to:
  /// **'Thank you!'**
  String get thankYou;

  /// No description provided for @feedbackReceived.
  ///
  /// In en, this message translates to:
  /// **'We\'ve received your feedback and will review it soon.'**
  String get feedbackReceived;

  /// No description provided for @okAction.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get okAction;

  /// No description provided for @loginSubtitleStaff.
  ///
  /// In en, this message translates to:
  /// **'Choose your account type and sign in'**
  String get loginSubtitleStaff;

  /// No description provided for @loginSubtitleDelegate.
  ///
  /// In en, this message translates to:
  /// **'Choose your account type and enter your details'**
  String get loginSubtitleDelegate;

  /// No description provided for @staffLabel.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get staffLabel;

  /// No description provided for @forgotPasswordQ.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordQ;

  /// No description provided for @phoneHelper.
  ///
  /// In en, this message translates to:
  /// **'The phone number registered with your company'**
  String get phoneHelper;

  /// No description provided for @nationalIdHelper.
  ///
  /// In en, this message translates to:
  /// **'National ID (14 digits) or Emirates ID (15 digits)'**
  String get nationalIdHelper;

  /// No description provided for @showAction.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showAction;

  /// No description provided for @hideAction.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideAction;

  /// No description provided for @enterPassword2.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterPassword2;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @contactSupport.
  ///
  /// In en, this message translates to:
  /// **'Contact support'**
  String get contactSupport;

  /// No description provided for @checkHighlightedFields.
  ///
  /// In en, this message translates to:
  /// **'Check the highlighted fields'**
  String get checkHighlightedFields;

  /// No description provided for @resetLinkSentIfRegistered.
  ///
  /// In en, this message translates to:
  /// **'If this email is registered, a reset link is on its way.'**
  String get resetLinkSentIfRegistered;

  /// No description provided for @resetLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the reset link. Try again.'**
  String get resetLinkFailed;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get forgotPassword;

  /// No description provided for @sendLink.
  ///
  /// In en, this message translates to:
  /// **'Send link'**
  String get sendLink;

  /// No description provided for @selectOrganization.
  ///
  /// In en, this message translates to:
  /// **'Select organization'**
  String get selectOrganization;

  /// No description provided for @multipleOrgsChoose.
  ///
  /// In en, this message translates to:
  /// **'You\'re registered in more than one organization. Choose one to continue.'**
  String get multipleOrgsChoose;

  /// No description provided for @weeklyPlanNote.
  ///
  /// In en, this message translates to:
  /// **'You get one day off a week (4 a month). Annual leave becomes available once your supervisor approves it.'**
  String get weeklyPlanNote;

  /// No description provided for @dateWithHours.
  ///
  /// In en, this message translates to:
  /// **'{date} • ({hours}h)'**
  String dateWithHours(Object date, Object hours);

  /// No description provided for @hoursCount.
  ///
  /// In en, this message translates to:
  /// **'{count} h'**
  String hoursCount(Object count);

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t cancel the request. If it keeps happening, call support and give them the number {code}'**
  String cancelRequestFailed(String code);

  /// No description provided for @requestAttachment.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get requestAttachment;

  /// No description provided for @attachmentLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the attachment image'**
  String get attachmentLoadFailed;

  /// No description provided for @annualLeaveFromBalance.
  ///
  /// In en, this message translates to:
  /// **'Annual leave (from annual balance)'**
  String get annualLeaveFromBalance;

  /// No description provided for @annualLeaveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Annual leave (not available yet)'**
  String get annualLeaveUnavailable;

  /// No description provided for @lateArrivalHourly.
  ///
  /// In en, this message translates to:
  /// **'Late arrival (hourly)'**
  String get lateArrivalHourly;

  /// No description provided for @earlyLeaveHourly.
  ///
  /// In en, this message translates to:
  /// **'Early leave (hourly)'**
  String get earlyLeaveHourly;

  /// No description provided for @excusedAbsenceFullDay.
  ///
  /// In en, this message translates to:
  /// **'Excused absence (full day)'**
  String get excusedAbsenceFullDay;

  /// No description provided for @dateField.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dateField;

  /// No description provided for @timeField.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get timeField;

  /// No description provided for @fromField.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get fromField;

  /// No description provided for @toField.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get toField;

  /// No description provided for @periodField.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get periodField;

  /// No description provided for @daysExceedBalance.
  ///
  /// In en, this message translates to:
  /// **'Requested days ({requested}) exceed your remaining balance ({remaining})'**
  String daysExceedBalance(Object requested, Object remaining);

  /// No description provided for @reasonField.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reasonField;

  /// No description provided for @reasonHint.
  ///
  /// In en, this message translates to:
  /// **'Briefly describe the reason'**
  String get reasonHint;

  /// No description provided for @attachmentOptional.
  ///
  /// In en, this message translates to:
  /// **'Attachment (optional)'**
  String get attachmentOptional;

  /// No description provided for @cameraLabel.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get cameraLabel;

  /// No description provided for @galleryLabel.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get galleryLabel;

  /// No description provided for @sendingRequest.
  ///
  /// In en, this message translates to:
  /// **'Uploading the attachment and sending your request…'**
  String get sendingRequest;

  /// No description provided for @enterLeaveReason.
  ///
  /// In en, this message translates to:
  /// **'Enter the reason for the leave or excuse'**
  String get enterLeaveReason;

  /// No description provided for @annualNotActive.
  ///
  /// In en, this message translates to:
  /// **'Annual leave isn\'t active on your account yet. Choose another type.'**
  String get annualNotActive;

  /// No description provided for @requestSent.
  ///
  /// In en, this message translates to:
  /// **'Your request was sent to your supervisor and is pending review.'**
  String get requestSent;

  /// TAS-467: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the request. If it keeps happening, call support and give them the number {code}'**
  String sendRequestFailed(String code);

  /// No description provided for @sendingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get sendingEllipsis;

  /// No description provided for @durationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration: {duration}'**
  String durationLabel(Object duration);

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @senderRoleSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get senderRoleSystem;

  /// No description provided for @senderRoleCompanySupervisor.
  ///
  /// In en, this message translates to:
  /// **'Company supervisor'**
  String get senderRoleCompanySupervisor;

  /// No description provided for @senderRoleOrgAdmin.
  ///
  /// In en, this message translates to:
  /// **'Organization admin'**
  String get senderRoleOrgAdmin;

  /// No description provided for @senderRoleBranchesMarketing.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing'**
  String get senderRoleBranchesMarketing;

  /// No description provided for @senderRolePromotionMarketing.
  ///
  /// In en, this message translates to:
  /// **'Promotion marketing'**
  String get senderRolePromotionMarketing;

  /// No description provided for @senderRoleMarketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing'**
  String get senderRoleMarketing;

  /// No description provided for @senderRoleTechSupport.
  ///
  /// In en, this message translates to:
  /// **'Tech support'**
  String get senderRoleTechSupport;

  /// No description provided for @codeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String codeLabel(Object code);

  /// No description provided for @policyOfficialSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Official list of violations and fines'**
  String get policyOfficialSubtitle;

  /// No description provided for @catBranchRules.
  ///
  /// In en, this message translates to:
  /// **'Branch rule violation'**
  String get catBranchRules;

  /// No description provided for @catTheftDamage.
  ///
  /// In en, this message translates to:
  /// **'Theft / damage'**
  String get catTheftDamage;

  /// No description provided for @chainCarrefour.
  ///
  /// In en, this message translates to:
  /// **'Carrefour'**
  String get chainCarrefour;

  /// No description provided for @chainBeitElGomla.
  ///
  /// In en, this message translates to:
  /// **'Beit El Gomla'**
  String get chainBeitElGomla;

  /// No description provided for @penSelectBranchesFirst.
  ///
  /// In en, this message translates to:
  /// **'Select one or more branches to pin as the default'**
  String get penSelectBranchesFirst;

  /// No description provided for @penDefaultUnpinned.
  ///
  /// In en, this message translates to:
  /// **'Default branch group unpinned'**
  String get penDefaultUnpinned;

  /// No description provided for @penBranchPinned.
  ///
  /// In en, this message translates to:
  /// **'Branch pinned as the default for fines'**
  String get penBranchPinned;

  /// No description provided for @penBranchesPinned.
  ///
  /// In en, this message translates to:
  /// **'{count} branches pinned as the default for fines'**
  String penBranchesPinned(Object count);

  /// No description provided for @penSelectDisplayBranches.
  ///
  /// In en, this message translates to:
  /// **'Select branches to show'**
  String get penSelectDisplayBranches;

  /// No description provided for @penShowingAllBranches.
  ///
  /// In en, this message translates to:
  /// **'Showing all branches'**
  String get penShowingAllBranches;

  /// No description provided for @penBranchesSelected.
  ///
  /// In en, this message translates to:
  /// **'{count} branches selected'**
  String penBranchesSelected(Object count);

  /// No description provided for @clearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get clearSelection;

  /// No description provided for @searchBranchName.
  ///
  /// In en, this message translates to:
  /// **'Search by branch name…'**
  String get searchBranchName;

  /// No description provided for @allBranchesAll.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get allBranchesAll;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @noMatchingBranches.
  ///
  /// In en, this message translates to:
  /// **'No matching branches'**
  String get noMatchingBranches;

  /// No description provided for @inDefault.
  ///
  /// In en, this message translates to:
  /// **'In default'**
  String get inDefault;

  /// No description provided for @confirmShowAllBranches.
  ///
  /// In en, this message translates to:
  /// **'Confirm (all branches)'**
  String get confirmShowAllBranches;

  /// No description provided for @confirmFilterCount.
  ///
  /// In en, this message translates to:
  /// **'Confirm filter ({count} branches)'**
  String confirmFilterCount(Object count);

  /// No description provided for @finesSection.
  ///
  /// In en, this message translates to:
  /// **'Fines and violations'**
  String get finesSection;

  /// No description provided for @promoNoFinesAccess.
  ///
  /// In en, this message translates to:
  /// **'Promotion marketing accounts can\'t access fines and violations'**
  String get promoNoFinesAccess;

  /// No description provided for @myViolationsTitle.
  ///
  /// In en, this message translates to:
  /// **'My violations'**
  String get myViolationsTitle;

  /// No description provided for @violationsRecord.
  ///
  /// In en, this message translates to:
  /// **'Violations and fines'**
  String get violationsRecord;

  /// No description provided for @finesSettings.
  ///
  /// In en, this message translates to:
  /// **'Fines settings and policy'**
  String get finesSettings;

  /// No description provided for @recordViolation.
  ///
  /// In en, this message translates to:
  /// **'Record violation'**
  String get recordViolation;

  /// No description provided for @unknownCompany.
  ///
  /// In en, this message translates to:
  /// **'Unknown company'**
  String get unknownCompany;

  /// No description provided for @allBranchesOverview.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get allBranchesOverview;

  /// No description provided for @selectedGroupCount.
  ///
  /// In en, this message translates to:
  /// **'Selected group ({count} branches)'**
  String selectedGroupCount(Object count);

  /// No description provided for @finesPolicyCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The deduction for each violation, first time and when repeated'**
  String get finesPolicyCardSubtitle;

  /// No description provided for @showViolationsFor.
  ///
  /// In en, this message translates to:
  /// **'Show violations for branch / group:'**
  String get showViolationsFor;

  /// No description provided for @unpinDefaultGroup.
  ///
  /// In en, this message translates to:
  /// **'Unpin default group'**
  String get unpinDefaultGroup;

  /// No description provided for @pinSelectedAsDefault.
  ///
  /// In en, this message translates to:
  /// **'Pin selected branches as default'**
  String get pinSelectedAsDefault;

  /// No description provided for @refreshFinesData.
  ///
  /// In en, this message translates to:
  /// **'Refresh fines data'**
  String get refreshFinesData;

  /// No description provided for @pinnedDefaultGroup.
  ///
  /// In en, this message translates to:
  /// **'Pinned default group'**
  String get pinnedDefaultGroup;

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @mySummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get mySummary;

  /// No description provided for @finesSummaryOf.
  ///
  /// In en, this message translates to:
  /// **'Fines summary ({branch})'**
  String finesSummaryOf(Object branch);

  /// No description provided for @companiesFinesSummary.
  ///
  /// In en, this message translates to:
  /// **'Fines summary by company'**
  String get companiesFinesSummary;

  /// No description provided for @finesSummary.
  ///
  /// In en, this message translates to:
  /// **'Fines summary'**
  String get finesSummary;

  /// No description provided for @myTotalFines.
  ///
  /// In en, this message translates to:
  /// **'Total fines'**
  String get myTotalFines;

  /// No description provided for @totalFines.
  ///
  /// In en, this message translates to:
  /// **'Total fines'**
  String get totalFines;

  /// No description provided for @deductedFromMe.
  ///
  /// In en, this message translates to:
  /// **'Deducted'**
  String get deductedFromMe;

  /// No description provided for @deducted.
  ///
  /// In en, this message translates to:
  /// **'Deducted'**
  String get deducted;

  /// No description provided for @violationsCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Violations'**
  String get violationsCountLabel;

  /// No description provided for @companiesCount.
  ///
  /// In en, this message translates to:
  /// **'Companies'**
  String get companiesCount;

  /// No description provided for @filterByCompany.
  ///
  /// In en, this message translates to:
  /// **'Filter by company:'**
  String get filterByCompany;

  /// No description provided for @allCompaniesCount.
  ///
  /// In en, this message translates to:
  /// **'All companies ({count})'**
  String allCompaniesCount(Object count);

  /// No description provided for @recordClean.
  ///
  /// In en, this message translates to:
  /// **'Your record is clean!'**
  String get recordClean;

  /// No description provided for @noViolationsAnyCompany.
  ///
  /// In en, this message translates to:
  /// **'No violations recorded for any company yet'**
  String get noViolationsAnyCompany;

  /// No description provided for @noViolationsThisCompany.
  ///
  /// In en, this message translates to:
  /// **'No violations recorded for this company'**
  String get noViolationsThisCompany;

  /// No description provided for @noViolationsRecorded.
  ///
  /// In en, this message translates to:
  /// **'No violations recorded.'**
  String get noViolationsRecorded;

  /// No description provided for @rejectionReason.
  ///
  /// In en, this message translates to:
  /// **'Rejection reason'**
  String get rejectionReason;

  /// No description provided for @rejectionReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Write the reason for rejecting this violation…'**
  String get rejectionReasonHint;

  /// No description provided for @confirmRejection.
  ///
  /// In en, this message translates to:
  /// **'Confirm rejection'**
  String get confirmRejection;

  /// No description provided for @repeatedViolation.
  ///
  /// In en, this message translates to:
  /// **'Repeated violation'**
  String get repeatedViolation;

  /// No description provided for @confidential.
  ///
  /// In en, this message translates to:
  /// **'Confidential'**
  String get confidential;

  /// No description provided for @targetDelegate.
  ///
  /// In en, this message translates to:
  /// **'Delegate: {name}'**
  String targetDelegate(Object name);

  /// No description provided for @violationDetails.
  ///
  /// In en, this message translates to:
  /// **'Violation details:'**
  String get violationDetails;

  /// No description provided for @branchesMarketingApproval.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing manager approval: {name}'**
  String branchesMarketingApproval(Object name);

  /// No description provided for @generalManagerApproval.
  ///
  /// In en, this message translates to:
  /// **'General manager approval: {name}'**
  String generalManagerApproval(Object name);

  /// No description provided for @attachmentsCount.
  ///
  /// In en, this message translates to:
  /// **'Attachments ({count})'**
  String attachmentsCount(Object count);

  /// No description provided for @tapToPreview2.
  ///
  /// In en, this message translates to:
  /// **'Tap to preview'**
  String get tapToPreview2;

  /// No description provided for @editorName.
  ///
  /// In en, this message translates to:
  /// **'Recorded by: {name}'**
  String editorName(Object name);

  /// No description provided for @documentsCount.
  ///
  /// In en, this message translates to:
  /// **'Documents ({count})'**
  String documentsCount(Object count);

  /// No description provided for @approveAction.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approveAction;

  /// No description provided for @rejectAction.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get rejectAction;

  /// No description provided for @violationsWithCount.
  ///
  /// In en, this message translates to:
  /// **'Violations: {count}'**
  String violationsWithCount(Object count);

  /// No description provided for @totalWithValue.
  ///
  /// In en, this message translates to:
  /// **'Total: {value}'**
  String totalWithValue(Object value);

  /// No description provided for @deductedWithValue.
  ///
  /// In en, this message translates to:
  /// **'Deducted: {value}'**
  String deductedWithValue(Object value);

  /// No description provided for @catUnauthorizedPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photography without permission'**
  String get catUnauthorizedPhoto;

  /// No description provided for @catDataMissing.
  ///
  /// In en, this message translates to:
  /// **'Missing data / features not enabled'**
  String get catDataMissing;

  /// No description provided for @catOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get catOther;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Fine rules and settings'**
  String get prsPageTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Manage violation items, confidentiality and visibility'**
  String get prsPageSubtitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Sync the official schedule'**
  String get prsSyncTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Any items missing from the approved official schedule ({count} violations) will be imported. Items already there will not change. Continue?'**
  String prsSyncBody(int count);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get prsSyncAction;

  /// TAS-880 sync result: how many official items were added
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 missing item was added from the official schedule.} other{{count} missing items were added from the official schedule.}}'**
  String prsSyncAddedSnack(int count);

  /// TAS-880 sync result when no item was missing
  ///
  /// In en, this message translates to:
  /// **'All official schedule items are already there. Nothing was changed.'**
  String get prsSyncNothingMissingSnack;

  /// TAS-880 sync failed
  ///
  /// In en, this message translates to:
  /// **'Could not sync the official schedule: {error}'**
  String prsSyncError(String error);

  /// TAS-880 empty penalty_rules and the first import failed
  ///
  /// In en, this message translates to:
  /// **'Could not load the official schedule'**
  String get prsSeedErrorTitle;

  /// TAS-880 empty penalty_rules and the first import failed
  ///
  /// In en, this message translates to:
  /// **'There are no fine items yet and adding the official schedule failed. Check the connection and try again.'**
  String get prsSeedErrorBody;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Add fine'**
  String get prsAddFab;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Total items'**
  String get prsStatTotal;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Confidential'**
  String get prsConfidentialShort;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get prsPublicShort;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Search fine items or categories...'**
  String get prsSearchHint;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Confidential (4 roles only)'**
  String get prsFilterConfidential;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Confidential fine'**
  String get prsConfidentialRule;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Public fine'**
  String get prsPublicRule;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'This fine is confidential and visible only to:\n• Super Admin\n• Technical Support\n• The company admin / supervisor\n• The delegate who committed the violation.'**
  String get prsConfidentialExplain;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'This fine is public and visible to all the supervisors and branches marketing managers involved.'**
  String get prsPublicExplain;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get prsGotIt;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Confidential fine (tap for details)'**
  String get prsConfidentialTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Public fine (tap for details)'**
  String get prsPublicTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Remove restriction (make public)'**
  String get prsMakePublicTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Restrict the fine (make confidential)'**
  String get prsMakeConfidentialTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get prsEditTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'First fine'**
  String get prsFirstFineTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'If repeated'**
  String get prsRepeatFineTooltip;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'No fine items match your search'**
  String get prsEmptyTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Add a new fine with the button below, or sync the official schedule.'**
  String get prsEmptyBody;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'The fine ({title}) is now confidential and limited to 4 roles only.'**
  String prsRestrictedSnack(String title);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'The fine ({title}) is now public.'**
  String prsUnrestrictedSnack(String title);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Could not change the fine\'s confidentiality: {error}'**
  String prsToggleError(String error);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Edit fine item'**
  String get prsEditRuleTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Add a new fine'**
  String get prsAddRuleTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Fine and violation details'**
  String get prsFormSection;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Fine / violation name *'**
  String get prsNameLabel;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'e.g. late for work, no ID card...'**
  String get prsNameHint;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Enter the fine name'**
  String get prsNameRequired;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'First fine amount *'**
  String get prsFirstFineLabel;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get prsRequired;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get prsInvalidAmount;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Repeat amount (optional)'**
  String get prsRepeatFineLabel;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Violation category'**
  String get prsCategoryLabel;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'When on: shown only to Super Admin, Technical Support, the company supervisor and the delegate involved.'**
  String get prsConfidentialSwitchHint;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'The fine was updated.'**
  String get prsUpdatedSnack;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'The new fine item was added.'**
  String get prsAddedSnack;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Could not save the fine item: {error}'**
  String prsSaveError(String error);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get prsSaveChanges;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Add fine'**
  String get prsAddRuleButton;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Confirm delete'**
  String get prsDeleteConfirmTitle;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete the fine item:\n\"{title}\" from the schedule?'**
  String prsDeleteConfirmBody(String title);

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'The fine item was deleted.'**
  String get prsDeletedSnack;

  /// TAS-866 penalty rules settings page
  ///
  /// In en, this message translates to:
  /// **'Could not delete the item: {error}'**
  String prsDeleteError(String error);

  /// No description provided for @catLateArrival.
  ///
  /// In en, this message translates to:
  /// **'Late arrival'**
  String get catLateArrival;

  /// No description provided for @themeModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get themeModeTitle;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get themeModeSystem;

  /// No description provided for @themeModeSystemHint.
  ///
  /// In en, this message translates to:
  /// **'Follows your phone\'s dark theme setting'**
  String get themeModeSystemHint;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @taskImageAttach.
  ///
  /// In en, this message translates to:
  /// **'Attach image'**
  String get taskImageAttach;

  /// No description provided for @taskImageFromCamera.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get taskImageFromCamera;

  /// No description provided for @taskImageFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get taskImageFromGallery;

  /// No description provided for @taskImageReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace image'**
  String get taskImageReplace;

  /// No description provided for @taskImageRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove image'**
  String get taskImageRemove;

  /// No description provided for @taskImageUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading image…'**
  String get taskImageUploading;

  /// No description provided for @taskImageUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload the image. Try again.'**
  String get taskImageUploadFailed;

  /// No description provided for @taskImageRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get taskImageRetry;

  /// No description provided for @taskImageLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the image'**
  String get taskImageLoadFailed;

  /// No description provided for @taskImageAttached.
  ///
  /// In en, this message translates to:
  /// **'Attached image'**
  String get taskImageAttached;

  /// No description provided for @taskImageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The image is too large. Choose a smaller one.'**
  String get taskImageTooLarge;

  /// No description provided for @taskImageAttachAnother.
  ///
  /// In en, this message translates to:
  /// **'Attach another image'**
  String get taskImageAttachAnother;

  /// No description provided for @taskImageMaxReached.
  ///
  /// In en, this message translates to:
  /// **'You can attach up to 3 images'**
  String get taskImageMaxReached;

  /// No description provided for @taskProofTitle.
  ///
  /// In en, this message translates to:
  /// **'Proof of work'**
  String get taskProofTitle;

  /// No description provided for @taskProofAttach.
  ///
  /// In en, this message translates to:
  /// **'Attach proof'**
  String get taskProofAttach;

  /// No description provided for @taskProofBy.
  ///
  /// In en, this message translates to:
  /// **'Proof of work — {name}'**
  String taskProofBy(String name);

  /// No description provided for @taskProofSave.
  ///
  /// In en, this message translates to:
  /// **'Save proof photos'**
  String get taskProofSave;

  /// No description provided for @taskEditedLabel.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get taskEditedLabel;

  /// No description provided for @taskEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get taskEditAction;

  /// No description provided for @taskDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get taskDeleteAction;

  /// No description provided for @taskMoreActions.
  ///
  /// In en, this message translates to:
  /// **'Task options'**
  String get taskMoreActions;

  /// No description provided for @taskCloseImage.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get taskCloseImage;

  /// Splash stall message
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect'**
  String get splashConnectionFailed;

  /// Splash retry button
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get splashRetry;

  /// Splash go-to-login button
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get splashSignIn;

  /// Map gate timeout message
  ///
  /// In en, this message translates to:
  /// **'Map unavailable'**
  String get mapUnavailable;

  /// Map gate retry button
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get mapRetry;

  /// Title of the device-binding security dialog
  ///
  /// In en, this message translates to:
  /// **'Security alert: this account is bound to another device'**
  String get deviceLockTitle;

  /// No description provided for @deviceLockSupervisorName.
  ///
  /// In en, this message translates to:
  /// **'Supervisor: {name}'**
  String deviceLockSupervisorName(String name);

  /// No description provided for @deviceLockSupervisorPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone: {phone}'**
  String deviceLockSupervisorPhone(String phone);

  /// No description provided for @deviceLockWaitingHours.
  ///
  /// In en, this message translates to:
  /// **'The request has waited {hours} hours'**
  String deviceLockWaitingHours(int hours);

  /// No description provided for @deviceLockCallSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Call the supervisor'**
  String get deviceLockCallSupervisor;

  /// No description provided for @deviceLockCallSupport.
  ///
  /// In en, this message translates to:
  /// **'Call technical support'**
  String get deviceLockCallSupport;

  /// Mandatory button when an unbind request is already pending
  ///
  /// In en, this message translates to:
  /// **'Unbind request pending review'**
  String get deviceLockPendingUnbindButton;

  /// Mandatory button to submit a device unbind request
  ///
  /// In en, this message translates to:
  /// **'Send an unbind request'**
  String get deviceLockSendUnbindButton;

  /// TAS-736: closes the device dialog and sends the same login again
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get deviceLockRetryButton;

  /// TAS-736: tells the delegate how to sign in once the unbind request is approved
  ///
  /// In en, this message translates to:
  /// **'Once your supervisor approves the request, tap «Try again» to sign in on this device.'**
  String get deviceLockRetryHint;

  /// TAS-736 review: device dialog shown signed out (splash)
  ///
  /// In en, this message translates to:
  /// **'Sign in with your number and password on the next screen so the device-change request reaches your supervisor. Once approved, tap «Try again».'**
  String get deviceLockSignInHint;

  /// TAS-736 review: closes the signed-out device dialog to the login form
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get deviceLockGoToLoginButton;

  /// TAS-736 review: the unbind request could not be filed
  ///
  /// In en, this message translates to:
  /// **'The request did not reach your supervisor. Try again in a little while or call your supervisor.'**
  String get deviceLockNotSent;

  /// Busy label while the unbind request is being sent
  ///
  /// In en, this message translates to:
  /// **'Sending request...'**
  String get deviceLockSubmitting;

  /// Confirmation after the unbind request is sent or already pending
  ///
  /// In en, this message translates to:
  /// **'The request was sent to the supervisor'**
  String get deviceLockRequestSent;

  /// Error when the dialog has no delegate to attach the unbind request to
  ///
  /// In en, this message translates to:
  /// **'Could not identify the delegate to send the request'**
  String get deviceLockCannotIdentifyDelegate;

  /// TAS-467: {code} is the short problem number, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Could not send the request. If it keeps happening, call support and give them the number {code}'**
  String deviceLockSendError(String code);

  /// Label for the multi-select chain picker on the add-delegate form
  ///
  /// In en, this message translates to:
  /// **'Target organization / retail chain'**
  String get chainPickerTitle;

  /// Select or deselect every chain in the add-delegate picker
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get chainPickerSelectAll;

  /// Explains that multi-chain registration is one subscription with no per-chain fee
  ///
  /// In en, this message translates to:
  /// **'One request, one approval, and one subscription. There is no per-chain fee.'**
  String get chainPickerOneSubscriptionNote;

  /// Error when the supervisor submits without selecting a chain
  ///
  /// In en, this message translates to:
  /// **'Please select at least one chain.'**
  String get chainPickerRequired;

  /// Title of the forced-update page shown when the installed build is below the minimum version (TAS-66)
  ///
  /// In en, this message translates to:
  /// **'Update required'**
  String get updateRequiredTitle;

  /// Body of the forced-update page
  ///
  /// In en, this message translates to:
  /// **'This version of Tashil is no longer supported. Please install the latest update to continue.'**
  String get updateRequiredBody;

  /// Small line showing the installed and the minimum version
  ///
  /// In en, this message translates to:
  /// **'Installed version {current} · minimum {minimum}'**
  String updateRequiredVersions(String current, String minimum);

  /// Button that opens the app store page
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateRequiredButton;

  /// Shown instead of the button when no store link is configured for this platform
  ///
  /// In en, this message translates to:
  /// **'Open the App Store and update Tashil, then open the app again.'**
  String get updateRequiredNoStoreLink;

  /// Snackbar when the store link could not be launched
  ///
  /// In en, this message translates to:
  /// **'Could not open the store. Please open it yourself and update Tashil.'**
  String get updateRequiredOpenFailed;

  /// Hint under the delegate's personal info: delegates cannot edit identity fields themselves (TAS-72)
  ///
  /// In en, this message translates to:
  /// **'To change your name or email, please contact your supervisor.'**
  String get profileIdentityEditViaSupervisor;

  /// No description provided for @attOutsideChainBranches.
  ///
  /// In en, this message translates to:
  /// **'You\'re not at a branch of {chain}'**
  String attOutsideChainBranches(String chain);

  /// No description provided for @attMoveCloserInChain.
  ///
  /// In en, this message translates to:
  /// **'Move closer to a branch of {chain} to check in'**
  String attMoveCloserInChain(String chain);

  /// No description provided for @attSwitchChain.
  ///
  /// In en, this message translates to:
  /// **'Change chain'**
  String get attSwitchChain;

  /// No description provided for @attYouAreAtChainBranch.
  ///
  /// In en, this message translates to:
  /// **'You are at {chain} - {branch}'**
  String attYouAreAtChainBranch(String chain, String branch);

  /// No description provided for @autoSwitchedToChainBranch.
  ///
  /// In en, this message translates to:
  /// **'You are at {branch} — switched to {chain} automatically'**
  String autoSwitchedToChainBranch(String branch, String chain);

  /// No description provided for @autoSwitchUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get autoSwitchUndo;

  /// No description provided for @autoSwitchPickCompany.
  ///
  /// In en, this message translates to:
  /// **'You are at {branch} ({chain}). Choose the company'**
  String autoSwitchPickCompany(String branch, String chain);

  /// No description provided for @autoSwitchBlockedActiveSession.
  ///
  /// In en, this message translates to:
  /// **'You are at {branch} ({chain}), but you have an open check-in. Check out first.'**
  String autoSwitchBlockedActiveSession(String branch, String chain);

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Change phone number'**
  String get phoneChangeTitle;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Enter the new number and your national ID. A confirmation code will be sent to the new number.'**
  String get phoneChangeIntro;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'New mobile number'**
  String get phoneChangeNewPhone;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'National ID'**
  String get phoneChangeNationalId;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get phoneChangeSendCode;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Enter the code sent to {phone}'**
  String phoneChangeCodeSent(String phone);

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Confirmation code'**
  String get phoneChangeCodeLabel;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get phoneChangeConfirm;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get phoneChangeResend;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Your phone number was changed. Use the new number to sign in from now on.'**
  String get phoneChangeDone;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian or UAE mobile number.'**
  String get phoneChangeErrBadPhone;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'The national ID does not match your profile.'**
  String get phoneChangeErrNationalId;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'This is already your number.'**
  String get phoneChangeErrSamePhone;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'This number belongs to another account.'**
  String get phoneChangeErrTaken;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Too many attempts today. Try again tomorrow.'**
  String get phoneChangeErrTooMany;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'The request expired. Start again.'**
  String get phoneChangeErrExpired;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Wrong code. Check it and try again.'**
  String get phoneChangeErrWrongCode;

  /// TAS-112 delegate phone change
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again in a moment.'**
  String get phoneChangeErrGeneric;

  /// TAS-1036: old sessions were revoked and the new session could not start.
  ///
  /// In en, this message translates to:
  /// **'Your number changed. You will be signed out now; sign in again with the new number.'**
  String get phoneChangeSignInAgain;

  /// TAS-1024: phone change refused because the session number found no profile.
  ///
  /// In en, this message translates to:
  /// **'We could not find your profile for this number. Sign out and sign in again with your new number.'**
  String get phoneChangeErrNoProfile;

  /// TAS-112 phone country picker
  ///
  /// In en, this message translates to:
  /// **'Egypt'**
  String get countryEgypt;

  /// TAS-112 phone country picker
  ///
  /// In en, this message translates to:
  /// **'United Arab Emirates'**
  String get countryUae;

  /// TAS-112 phone country picker
  ///
  /// In en, this message translates to:
  /// **'Country code'**
  String get phoneCountryLabel;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Location not working? Try these steps'**
  String get locHelpTitle;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Open location settings'**
  String get locHelpOpenLocationSettings;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Open app settings'**
  String get locHelpOpenAppSettings;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Check location again'**
  String get locHelpRetry;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Turn on “Google Location Accuracy” in location settings.'**
  String get locHelpStepGoogleAccuracy;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Give the app location permission “While using the app” with “Precise location”.'**
  String get locHelpStepPermission;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Take Tashil out of battery saving and set it to “Unrestricted” (important on OPPO, Realme and Xiaomi).'**
  String get locHelpStepBattery;

  /// No description provided for @attFetchingLocation.
  ///
  /// In en, this message translates to:
  /// **'Fetching location...'**
  String get attFetchingLocation;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Still no location: open Google Maps, wait for the blue dot to settle, then come back and tap “Check location again”.'**
  String get locHelpStepMapsRetry;

  /// TAS-283 location help card
  ///
  /// In en, this message translates to:
  /// **'Still no location: open Google Maps, wait for the blue dot to settle, then come back and try again.'**
  String get locHelpStepMapsTryAgain;

  /// TAS-396 snackbar when the last known fix is too imprecise
  ///
  /// In en, this message translates to:
  /// **'Your location isn\'t clear: the signal is weak inside. Stand by a door or window for a minute and try again.'**
  String get locationWeakSignal;

  /// TAS-396 location help card reason, weak signal
  ///
  /// In en, this message translates to:
  /// **'Your location isn\'t clear: the signal is weak inside. Stand by a door or window for a minute and try again.'**
  String get locHelpReasonWeakSignal;

  /// TAS-396 location help card reason, no fix
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find your location. Stand in an open area for a minute and try again.'**
  String get locHelpReasonNoFix;

  /// TAS-396 outside the geofence only because the fix is imprecise
  ///
  /// In en, this message translates to:
  /// **'Your location isn\'t clear, so we can\'t tell if you\'re inside the branch. Stand by a door or window for a minute and try again.'**
  String get attWeakSignalNearBranch;

  /// TAS-333 QR/branch of another chain of the delegate
  ///
  /// In en, this message translates to:
  /// **'This branch belongs to {chain}. Switch to that chain first, then try again.'**
  String attBranchOtherChain(String chain);

  /// TAS-333 QR/branch of a chain the delegate is not a member of
  ///
  /// In en, this message translates to:
  /// **'This branch is not in any of your chains. Scan your own branch\'s code.'**
  String get attBranchNotYourChain;

  /// No description provided for @leaveOverlapExists.
  ///
  /// In en, this message translates to:
  /// **'You already have leave on these days: a {type} request from {from} to {to}. Change the dates or delete the old one'**
  String leaveOverlapExists(String type, String from, String to);

  /// No description provided for @leaveTooOld.
  ///
  /// In en, this message translates to:
  /// **'You can only request up to {days} days back; for older dates contact HR'**
  String leaveTooOld(int days);

  /// No description provided for @leaveMustStartToday.
  ///
  /// In en, this message translates to:
  /// **'This request must start today or later; for older dates contact HR'**
  String get leaveMustStartToday;

  /// No description provided for @attPendingOfflineCount.
  ///
  /// In en, this message translates to:
  /// **'{count} attendance records waiting to send'**
  String attPendingOfflineCount(int count);

  /// No description provided for @logoutPendingAttendanceWarning.
  ///
  /// In en, this message translates to:
  /// **'Wait! {count} attendance records are still on this phone and not sent. If you log out now they will only be sent when you log in again with the same account, so wait for the network.'**
  String logoutPendingAttendanceWarning(int count);

  /// No description provided for @homeChainsSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Your chains and branches'**
  String get homeChainsSheetTitle;

  /// No description provided for @homeChainBranchesTitle.
  ///
  /// In en, this message translates to:
  /// **'{chain} branches'**
  String homeChainBranchesTitle(String chain);

  /// No description provided for @homeChainChipHint.
  ///
  /// In en, this message translates to:
  /// **'Show chains and branches'**
  String get homeChainChipHint;

  /// No description provided for @homeSearchChains.
  ///
  /// In en, this message translates to:
  /// **'Search chains'**
  String get homeSearchChains;

  /// No description provided for @homeSearchBranches.
  ///
  /// In en, this message translates to:
  /// **'Search branches'**
  String get homeSearchBranches;

  /// No description provided for @homeBranchesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} branches'**
  String homeBranchesCount(int count);

  /// No description provided for @homeNoBranches.
  ///
  /// In en, this message translates to:
  /// **'No branches are registered for this chain'**
  String get homeNoBranches;

  /// No description provided for @homeBranchesLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Branches did not load. Check your connection and try again'**
  String get homeBranchesLoadFailed;

  /// No description provided for @homeNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get homeNoSearchResults;

  /// No description provided for @homeCurrentChain.
  ///
  /// In en, this message translates to:
  /// **'Current chain'**
  String get homeCurrentChain;

  /// No description provided for @delegateMsgBadCredentialsTitle.
  ///
  /// In en, this message translates to:
  /// **'The details don\'t match'**
  String get delegateMsgBadCredentialsTitle;

  /// No description provided for @delegateMsgBadCredentialsBody.
  ///
  /// In en, this message translates to:
  /// **'Check the mobile number your company registered and your 14-digit national ID. If you don\'t remember the number, your supervisor knows it'**
  String get delegateMsgBadCredentialsBody;

  /// No description provided for @delegateMsgWrongPhoneTitle.
  ///
  /// In en, this message translates to:
  /// **'This mobile number is wrong'**
  String get delegateMsgWrongPhoneTitle;

  /// No description provided for @delegateMsgWrongPhoneBody.
  ///
  /// In en, this message translates to:
  /// **'This mobile number isn\'t registered to you. Call your supervisor to check your number.'**
  String get delegateMsgWrongPhoneBody;

  /// No description provided for @delegateMsgWrongNationalIdTitle.
  ///
  /// In en, this message translates to:
  /// **'The ID card number is wrong'**
  String get delegateMsgWrongNationalIdTitle;

  /// No description provided for @delegateMsgWrongNationalIdBody.
  ///
  /// In en, this message translates to:
  /// **'The ID card number you entered is wrong. Call your supervisor to check it.'**
  String get delegateMsgWrongNationalIdBody;

  /// No description provided for @delegateMsgTooManyAttemptsTitle.
  ///
  /// In en, this message translates to:
  /// **'Wait a little'**
  String get delegateMsgTooManyAttemptsTitle;

  /// No description provided for @delegateMsgTooManyAttemptsBody.
  ///
  /// In en, this message translates to:
  /// **'You tried several times with wrong details, so sign-in is paused to protect your account. Try again in 15 minutes'**
  String get delegateMsgTooManyAttemptsBody;

  /// No description provided for @delegateMsgNoInternetTitle.
  ///
  /// In en, this message translates to:
  /// **'No internet'**
  String get delegateMsgNoInternetTitle;

  /// No description provided for @delegateMsgNoInternetBody.
  ///
  /// In en, this message translates to:
  /// **'Signing in needs the internet. Turn on mobile data or Wi-Fi and try again'**
  String get delegateMsgNoInternetBody;

  /// No description provided for @delegateMsgServerDownTitle.
  ///
  /// In en, this message translates to:
  /// **'Something is wrong on our side'**
  String get delegateMsgServerDownTitle;

  /// No description provided for @delegateMsgServerDownBody.
  ///
  /// In en, this message translates to:
  /// **'It\'s not you. Try again in a minute'**
  String get delegateMsgServerDownBody;

  /// No description provided for @delegateMsgSlowNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'Slow connection'**
  String get delegateMsgSlowNetworkTitle;

  /// No description provided for @delegateMsgSlowNetworkBody.
  ///
  /// In en, this message translates to:
  /// **'Wait a few seconds and try again'**
  String get delegateMsgSlowNetworkBody;

  /// No description provided for @delegateMsgPendingReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is still under review'**
  String get delegateMsgPendingReviewTitle;

  /// No description provided for @delegateMsgPendingReviewBody.
  ///
  /// In en, this message translates to:
  /// **'Your company added you and the administration is still reviewing your papers. You will get a notification once it is active'**
  String get delegateMsgPendingReviewBody;

  /// No description provided for @delegateMsgSuspendedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is suspended'**
  String get delegateMsgSuspendedTitle;

  /// No description provided for @delegateMsgSuspendedBody.
  ///
  /// In en, this message translates to:
  /// **'The administration suspended your account. Ask your supervisor for the reason'**
  String get delegateMsgSuspendedBody;

  /// No description provided for @delegateMsgSubscriptionExpiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Your company\'s subscription ended'**
  String get delegateMsgSubscriptionExpiredTitle;

  /// No description provided for @delegateMsgSubscriptionExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'Your account is not stopped because of you. The company needs to renew; you can sign in as soon as it pays'**
  String get delegateMsgSubscriptionExpiredBody;

  /// No description provided for @delegateMsgBillingCycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is waiting for renewal'**
  String get delegateMsgBillingCycleTitle;

  /// No description provided for @delegateMsgBillingCycleBody.
  ///
  /// In en, this message translates to:
  /// **'The chain started a new period and your company has to renew you. Talk to your supervisor'**
  String get delegateMsgBillingCycleBody;

  /// No description provided for @delegateMsgRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your registration was rejected'**
  String get delegateMsgRejectedTitle;

  /// No description provided for @delegateMsgRejectedBody.
  ///
  /// In en, this message translates to:
  /// **'The administration rejected the request. Your supervisor can tell you why and apply again'**
  String get delegateMsgRejectedBody;

  /// No description provided for @delegateMsgAccountStoppedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is on hold'**
  String get delegateMsgAccountStoppedTitle;

  /// No description provided for @delegateMsgAccountStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'Your account is not active right now. Ask your supervisor for the reason'**
  String get delegateMsgAccountStoppedBody;

  /// TAS-1037: the delegate was deleted from every chain while signed in.
  ///
  /// In en, this message translates to:
  /// **'You were removed from the company'**
  String get delegateMsgRemovedTitle;

  /// No description provided for @delegateMsgRemovedBody.
  ///
  /// In en, this message translates to:
  /// **'The administration removed your account from every chain, so this session ended. If this is a mistake, talk to your supervisor.'**
  String get delegateMsgRemovedBody;

  /// No description provided for @delegateMsgSignInAgainTitle.
  ///
  /// In en, this message translates to:
  /// **'You need to sign in again'**
  String get delegateMsgSignInAgainTitle;

  /// No description provided for @delegateMsgSignInAgainBody.
  ///
  /// In en, this message translates to:
  /// **'There was a system update. Sign in with the same mobile number and national ID'**
  String get delegateMsgSignInAgainBody;

  /// No description provided for @delegateMsgIdCardChangedBody.
  ///
  /// In en, this message translates to:
  /// **'Your ID card was changed and is waiting for the administration\'s review. You can sign in once it is reviewed.'**
  String get delegateMsgIdCardChangedBody;

  /// No description provided for @delegateMsgDeviceUnreadableTitle.
  ///
  /// In en, this message translates to:
  /// **'A problem with this phone'**
  String get delegateMsgDeviceUnreadableTitle;

  /// No description provided for @delegateMsgDeviceUnreadableBody.
  ///
  /// In en, this message translates to:
  /// **'Close the app completely and open it again. If it keeps happening, call support'**
  String get delegateMsgDeviceUnreadableBody;

  /// No description provided for @delegateMsgNotAllowedTitle.
  ///
  /// In en, this message translates to:
  /// **'We can\'t open this'**
  String get delegateMsgNotAllowedTitle;

  /// No description provided for @delegateMsgNotAllowedBody.
  ///
  /// In en, this message translates to:
  /// **'Your account may have changed. Sign out and in again; if it keeps happening, call support'**
  String get delegateMsgNotAllowedBody;

  /// No description provided for @delegateMsgUnexpectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get delegateMsgUnexpectedTitle;

  /// No description provided for @delegateMsgUnexpectedBody.
  ///
  /// In en, this message translates to:
  /// **'Try again. If it keeps happening, call support and give them the number {code}'**
  String delegateMsgUnexpectedBody(String code);

  /// No description provided for @delegateMsgActionRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get delegateMsgActionRetry;

  /// No description provided for @delegateMsgActionContactSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Call your supervisor'**
  String get delegateMsgActionContactSupervisor;

  /// No description provided for @delegateMsgActionContactSupport.
  ///
  /// In en, this message translates to:
  /// **'Call support'**
  String get delegateMsgActionContactSupport;

  /// No description provided for @delegateMsgActionSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get delegateMsgActionSignInAgain;

  /// No description provided for @delegateMsgActionOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get delegateMsgActionOk;

  /// No description provided for @delegateMsgPhotoUploadFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos not saved'**
  String get delegateMsgPhotoUploadFailedTitle;

  /// No description provided for @delegateMsgPhotoUploadFailedBody.
  ///
  /// In en, this message translates to:
  /// **'We could not save them on the phone. Make sure there is free space and try again; if it keeps happening, call support and give them the number {code}'**
  String delegateMsgPhotoUploadFailedBody(String code);

  /// No description provided for @photosNotSaved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo was not saved} other{{count} photos were not saved}} and still here. Make sure there is free space and try again; if it keeps happening, call support and give them the number {code}'**
  String photosNotSaved(int count, String code);

  /// No description provided for @delegateMsgLocationOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Location is off'**
  String get delegateMsgLocationOffTitle;

  /// No description provided for @delegateMsgLocationOffBody.
  ///
  /// In en, this message translates to:
  /// **'Turn on Location on your phone so we know you are at the branch'**
  String get delegateMsgLocationOffBody;

  /// No description provided for @delegateMsgLocationDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'App location access is off'**
  String get delegateMsgLocationDeniedTitle;

  /// No description provided for @delegateMsgLocationDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'Open Settings → Tashil → Location and choose “Always” or “While using the app”'**
  String get delegateMsgLocationDeniedBody;

  /// No description provided for @delegateMsgFakeLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'An app is changing your location'**
  String get delegateMsgFakeLocationTitle;

  /// No description provided for @delegateMsgFakeLocationBody.
  ///
  /// In en, this message translates to:
  /// **'We found an app that changes your location, so attendance was not saved. Close or remove it and try again. (The attempt was logged for the administration)'**
  String get delegateMsgFakeLocationBody;

  /// No description provided for @delegateMsgActiveElsewhereTitle.
  ///
  /// In en, this message translates to:
  /// **'Still checked in at {branch}'**
  String delegateMsgActiveElsewhereTitle(String branch);

  /// No description provided for @delegateMsgActiveElsewhereBody.
  ///
  /// In en, this message translates to:
  /// **'Check out of {branch} first, then check in here'**
  String delegateMsgActiveElsewhereBody(String branch);

  /// No description provided for @delegateMsgSameBranchTodayTitle.
  ///
  /// In en, this message translates to:
  /// **'You checked in here today'**
  String get delegateMsgSameBranchTodayTitle;

  /// No description provided for @delegateMsgSameBranchTodayBody.
  ///
  /// In en, this message translates to:
  /// **'You cannot check in at the same branch twice a day. If this is wrong, call your supervisor'**
  String get delegateMsgSameBranchTodayBody;

  /// No description provided for @delegateMsgAlreadyCheckedInTitle.
  ///
  /// In en, this message translates to:
  /// **'You are already checked in'**
  String get delegateMsgAlreadyCheckedInTitle;

  /// No description provided for @delegateMsgAlreadyCheckedInBody.
  ///
  /// In en, this message translates to:
  /// **'Your attendance at this branch is saved and the session is still open'**
  String get delegateMsgAlreadyCheckedInBody;

  /// No description provided for @delegateMsgNotBranchCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'This is not a branch code'**
  String get delegateMsgNotBranchCodeTitle;

  /// No description provided for @delegateMsgNotBranchCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Scan the code posted at your branch'**
  String get delegateMsgNotBranchCodeBody;

  /// No description provided for @delegateMsgBranchLocationMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'The branch location is missing'**
  String get delegateMsgBranchLocationMissingTitle;

  /// No description provided for @delegateMsgBranchLocationMissingBody.
  ///
  /// In en, this message translates to:
  /// **'We do not have the location of {branch}, so we cannot save your attendance. Ask your supervisor to record it'**
  String delegateMsgBranchLocationMissingBody(String branch);

  /// No description provided for @delegateMsgOfflineBranchUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Branch location not on this phone'**
  String get delegateMsgOfflineBranchUnknownTitle;

  /// No description provided for @delegateMsgOfflineBranchUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'There is no network, and this branch’s location is not saved on the phone. Open the attendance screen once while online, or ask your supervisor to record you'**
  String get delegateMsgOfflineBranchUnknownBody;

  /// No description provided for @delegateMsgOfflineOpenSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'A saved check-in is open'**
  String get delegateMsgOfflineOpenSessionTitle;

  /// No description provided for @delegateMsgOfflineOpenSessionBody.
  ///
  /// In en, this message translates to:
  /// **'A check-in saved on the phone is still open. Check out first; both will be sent when the network is back'**
  String get delegateMsgOfflineOpenSessionBody;

  /// No description provided for @delegateMsgAttendanceFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance was not saved'**
  String get delegateMsgAttendanceFailedTitle;

  /// No description provided for @delegateMsgAttendanceFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again; if it keeps happening, ask your supervisor to record it. (Problem number: {code})'**
  String delegateMsgAttendanceFailedBody(String code);

  /// No description provided for @delegateMsgTaskUpdateFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'The update was not saved'**
  String get delegateMsgTaskUpdateFailedTitle;

  /// No description provided for @delegateMsgTaskUpdateFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Check your internet and try again'**
  String get delegateMsgTaskUpdateFailedBody;

  /// No description provided for @delegateMsgDocUploadFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'The photo did not upload'**
  String get delegateMsgDocUploadFailedTitle;

  /// No description provided for @delegateMsgDocUploadFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Check your internet and try again'**
  String get delegateMsgDocUploadFailedBody;

  /// No description provided for @delegateMsgDocStorageDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'We cannot save the photo'**
  String get delegateMsgDocStorageDeniedTitle;

  /// No description provided for @delegateMsgDocStorageDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'The problem is on our side, not yours. Call support'**
  String get delegateMsgDocStorageDeniedBody;

  /// No description provided for @delegateMsgActionOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get delegateMsgActionOpenSettings;

  /// No description provided for @staffContactPhoneTaken.
  ///
  /// In en, this message translates to:
  /// **'This number is registered to another account.'**
  String get staffContactPhoneTaken;

  /// No description provided for @staffContactBadPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian mobile number.'**
  String get staffContactBadPhone;

  /// No description provided for @staffContactStaffOnly.
  ///
  /// In en, this message translates to:
  /// **'Only staff can change the number here.'**
  String get staffContactStaffOnly;

  /// No description provided for @staffContactNoConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server, try again.'**
  String get staffContactNoConnection;

  /// No description provided for @staffContactUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while updating, try again.'**
  String get staffContactUpdateFailed;

  /// No description provided for @staffEmailLinkSentIfFree.
  ///
  /// In en, this message translates to:
  /// **'If this email is not used by another account, a confirmation link will reach it. Your email changes after you open the link.'**
  String get staffEmailLinkSentIfFree;

  /// No description provided for @staffSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'For your account\'s safety, sign out, sign in again, then try again.'**
  String get staffSignInAgain;

  /// No description provided for @staffEmailTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a little and try again.'**
  String get staffEmailTooManyRequests;

  /// No description provided for @staffEmailAlreadyInUse.
  ///
  /// In en, this message translates to:
  /// **'This email is used by another account.'**
  String get staffEmailAlreadyInUse;

  /// No description provided for @staffContactRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in an hour.'**
  String get staffContactRateLimited;

  /// No description provided for @changePasswordWrongCurrent.
  ///
  /// In en, this message translates to:
  /// **'The current password is wrong.'**
  String get changePasswordWrongCurrent;

  /// No description provided for @changePasswordTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong attempts. Wait a little and try again.'**
  String get changePasswordTooMany;

  /// No description provided for @changePasswordSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'For your account\'s safety, sign out, sign in again, then try again.'**
  String get changePasswordSignInAgain;

  /// No description provided for @changePasswordNoEmail.
  ///
  /// In en, this message translates to:
  /// **'This account has no email, so its password cannot be changed here. Contact support.'**
  String get changePasswordNoEmail;

  /// No description provided for @changePasswordMfaUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Two-step verification on this account uses a method the app does not support. Contact support.'**
  String get changePasswordMfaUnsupported;

  /// No description provided for @attMsgCheckInOffline.
  ///
  /// In en, this message translates to:
  /// **'No internet connection, so your check-in was not recorded. Check your connection and try again.'**
  String get attMsgCheckInOffline;

  /// No description provided for @attMsgCheckOutOffline.
  ///
  /// In en, this message translates to:
  /// **'No internet connection, so your check-out was not recorded. Check your connection and try again.'**
  String get attMsgCheckOutOffline;

  /// No description provided for @attMsgCheckInUnknown.
  ///
  /// In en, this message translates to:
  /// **'The connection is weak and we couldn\'t confirm your check-in. Try again; it won\'t be recorded twice.'**
  String get attMsgCheckInUnknown;

  /// No description provided for @attMsgCheckOutUnknown.
  ///
  /// In en, this message translates to:
  /// **'The connection is weak and we couldn\'t confirm your check-out. Try again; it won\'t be recorded twice.'**
  String get attMsgCheckOutUnknown;

  /// No description provided for @attMsgAlreadyCheckedOut.
  ///
  /// In en, this message translates to:
  /// **'You have already checked out.'**
  String get attMsgAlreadyCheckedOut;

  /// No description provided for @attMsgOfflineBranchUnknown.
  ///
  /// In en, this message translates to:
  /// **'No internet, and this location isn\'t saved on the phone. Open the attendance screen once while online, or ask your supervisor to record you.'**
  String get attMsgOfflineBranchUnknown;

  /// No description provided for @attMsgOfflineOpenSession.
  ///
  /// In en, this message translates to:
  /// **'You have an open check-in saved on the phone. Check out first.'**
  String get attMsgOfflineOpenSession;

  /// No description provided for @attMsgOfflineSyncRetry.
  ///
  /// In en, this message translates to:
  /// **'Your saved attendance hasn\'t been sent yet because the connection is weak. We\'ll retry automatically.'**
  String get attMsgOfflineSyncRetry;

  /// No description provided for @attMsgOfflineCheckInSaved.
  ///
  /// In en, this message translates to:
  /// **'Check-in saved on the phone: there\'s no internet right now, so we saved your check-in at {time}. It will be sent as soon as you\'re back online. Don\'t uninstall the app.'**
  String attMsgOfflineCheckInSaved(String time);

  /// No description provided for @attMsgOfflineCheckOutSaved.
  ///
  /// In en, this message translates to:
  /// **'Check-out saved on the phone: there\'s no internet right now, so we saved your check-out at {time}. It will be sent as soon as you\'re back online. Don\'t uninstall the app.'**
  String attMsgOfflineCheckOutSaved(String time);

  /// No description provided for @attMsgOfflineRecordRejected.
  ///
  /// In en, this message translates to:
  /// **'Attendance saved offline was not recorded: {reason}'**
  String attMsgOfflineRecordRejected(String reason);

  /// No description provided for @attSrvNotDelegate.
  ///
  /// In en, this message translates to:
  /// **'Only delegates can check in.'**
  String get attSrvNotDelegate;

  /// No description provided for @attSrvBadRequest.
  ///
  /// In en, this message translates to:
  /// **'Some data is missing. Update the app and try again.'**
  String get attSrvBadRequest;

  /// No description provided for @attSrvNoBranch.
  ///
  /// In en, this message translates to:
  /// **'Choose a location first.'**
  String get attSrvNoBranch;

  /// No description provided for @attSrvBranchNotFound.
  ///
  /// In en, this message translates to:
  /// **'This location doesn\'t exist. Check the code or contact your supervisor.'**
  String get attSrvBranchNotFound;

  /// No description provided for @attSrvBranchWithoutLocation.
  ///
  /// In en, this message translates to:
  /// **'This location has no coordinates in the system. Tell your supervisor.'**
  String get attSrvBranchWithoutLocation;

  /// No description provided for @attSrvBranchOtherChain.
  ///
  /// In en, this message translates to:
  /// **'This location belongs to an organization you\'re not part of.'**
  String get attSrvBranchOtherChain;

  /// No description provided for @attSrvNotMember.
  ///
  /// In en, this message translates to:
  /// **'You\'re not registered in this company. Contact your supervisor.'**
  String get attSrvNotMember;

  /// No description provided for @attSrvNoPosition.
  ///
  /// In en, this message translates to:
  /// **'We can\'t determine your location. Turn on GPS and try again.'**
  String get attSrvNoPosition;

  /// No description provided for @attSrvOutsideBranch.
  ///
  /// In en, this message translates to:
  /// **'You\'re outside the work zone.'**
  String get attSrvOutsideBranch;

  /// No description provided for @attSrvOutsideBranchDistance.
  ///
  /// In en, this message translates to:
  /// **'You\'re outside the work zone ({distance} m away). Allowed: {allowed} m.'**
  String attSrvOutsideBranchDistance(String distance, String allowed);

  /// No description provided for @attSrvOpenSessionSameBranch.
  ///
  /// In en, this message translates to:
  /// **'You\'re already checked in at this location and the session is still open.'**
  String get attSrvOpenSessionSameBranch;

  /// No description provided for @attSrvOpenSessionOtherBranch.
  ///
  /// In en, this message translates to:
  /// **'You have an open check-in at another location. Check out first.'**
  String get attSrvOpenSessionOtherBranch;

  /// No description provided for @attSrvSameBranchToday.
  ///
  /// In en, this message translates to:
  /// **'You can\'t check in at the same location twice in one day.'**
  String get attSrvSameBranchToday;

  /// No description provided for @attSrvRecordNotFound.
  ///
  /// In en, this message translates to:
  /// **'Attendance record not found.'**
  String get attSrvRecordNotFound;

  /// No description provided for @attSrvNotOwner.
  ///
  /// In en, this message translates to:
  /// **'This attendance record isn\'t yours.'**
  String get attSrvNotOwner;

  /// No description provided for @attSrvAlreadyCheckedOut.
  ///
  /// In en, this message translates to:
  /// **'You have already checked out.'**
  String get attSrvAlreadyCheckedOut;

  /// No description provided for @attSrvQrInvalid.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t a valid attendance code for this location. Scan the code posted at the location.'**
  String get attSrvQrInvalid;

  /// No description provided for @attOldQrCode.
  ///
  /// In en, this message translates to:
  /// **'This code is old and no longer works. Scan the new code posted at the branch, or contact your supervisor if there is none.'**
  String get attOldQrCode;

  /// No description provided for @attSrvQrOld.
  ///
  /// In en, this message translates to:
  /// **'This code is out of date; a new one was issued for this location. Scan the code posted there now.'**
  String get attSrvQrOld;

  /// No description provided for @attSrvQrMissing.
  ///
  /// In en, this message translates to:
  /// **'This location uses QR check-in. Scan the code posted at the location.'**
  String get attSrvQrMissing;

  /// No description provided for @attSrvGenericFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t complete the action. Please try again.'**
  String get attSrvGenericFailure;

  /// No description provided for @attCliAlreadyCheckedInHere.
  ///
  /// In en, this message translates to:
  /// **'You\'re already checked in at this location and the session is still open.'**
  String get attCliAlreadyCheckedInHere;

  /// No description provided for @attCliActiveSessionAt.
  ///
  /// In en, this message translates to:
  /// **'You have an active check-in at {branch}. Please check out first.'**
  String attCliActiveSessionAt(String branch);

  /// No description provided for @attCliOutsideZone.
  ///
  /// In en, this message translates to:
  /// **'You\'re outside the work zone ({distance} m away). Allowed range for {action}: {allowed} m.'**
  String attCliOutsideZone(String distance, String allowed, String action);

  /// No description provided for @attCliActionCheckIn.
  ///
  /// In en, this message translates to:
  /// **'check-in'**
  String get attCliActionCheckIn;

  /// No description provided for @attCliActionCheckOut.
  ///
  /// In en, this message translates to:
  /// **'check-out'**
  String get attCliActionCheckOut;

  /// No description provided for @attCliBranchNotFound.
  ///
  /// In en, this message translates to:
  /// **'Location details not found. Please check the code.'**
  String get attCliBranchNotFound;

  /// No description provided for @attCliBranchCoordsMissing.
  ///
  /// In en, this message translates to:
  /// **'The coordinates for {branch} are incomplete in the system. Please tell the admin.'**
  String attCliBranchCoordsMissing(String branch);

  /// No description provided for @attCliSameBranchSameDay.
  ///
  /// In en, this message translates to:
  /// **'You can\'t check in at the same location twice in one day'**
  String get attCliSameBranchSameDay;

  /// No description provided for @attCliCheckInFailed.
  ///
  /// In en, this message translates to:
  /// **'Check-in failed. Please try again.'**
  String get attCliCheckInFailed;

  /// No description provided for @attCliCheckOutFailed.
  ///
  /// In en, this message translates to:
  /// **'Check-out failed. Please try again.'**
  String get attCliCheckOutFailed;

  /// No description provided for @attCliCheckInUnexpected.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred during check-in.'**
  String get attCliCheckInUnexpected;

  /// No description provided for @attCliCheckOutUnexpected.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred during check-out.'**
  String get attCliCheckOutUnexpected;

  /// No description provided for @attCliRecordNotFound.
  ///
  /// In en, this message translates to:
  /// **'Attendance record not found.'**
  String get attCliRecordNotFound;

  /// No description provided for @attCliTimeout.
  ///
  /// In en, this message translates to:
  /// **'The server took too long to respond.'**
  String get attCliTimeout;

  /// No description provided for @attCliNoInternet.
  ///
  /// In en, this message translates to:
  /// **'No internet connection (offline mode)'**
  String get attCliNoInternet;

  /// No description provided for @attCliLoadHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load attendance history.'**
  String get attCliLoadHistoryFailed;

  /// No description provided for @attCliOtherBranch.
  ///
  /// In en, this message translates to:
  /// **'another location'**
  String get attCliOtherBranch;

  /// TAS-1098: first line of a check-in cell when the check-in was yesterday; the time is on the line under it.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get hrAttFromYesterdayLine;

  /// No description provided for @hrAttFromYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday {time}'**
  String hrAttFromYesterday(String time);

  /// No description provided for @hrAttExcuseAbsence.
  ///
  /// In en, this message translates to:
  /// **'Absence excuse'**
  String get hrAttExcuseAbsence;

  /// No description provided for @hrAttLeaveApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved leave'**
  String get hrAttLeaveApproved;

  /// No description provided for @hrAttCheckOutNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Check-out not recorded'**
  String get hrAttCheckOutNotRecorded;

  /// No description provided for @hrAttDurationHm.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String hrAttDurationHm(int hours, int minutes);

  /// No description provided for @hrAttDurationH.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String hrAttDurationH(int hours);

  /// No description provided for @hrAttDurationM.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String hrAttDurationM(int minutes);

  /// No description provided for @hrAttNoCheckOut.
  ///
  /// In en, this message translates to:
  /// **'No check-out'**
  String get hrAttNoCheckOut;

  /// No description provided for @hrAttDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String hrAttDurationHours(int hours);

  /// No description provided for @hrAttDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String hrAttDurationMinutes(int minutes);

  /// No description provided for @hrAttLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the data: {error}'**
  String hrAttLoadError(String error);

  /// No description provided for @hrAttReasonFakeGpsApp.
  ///
  /// In en, this message translates to:
  /// **'Location spoofing app used (Fake GPS)'**
  String get hrAttReasonFakeGpsApp;

  /// No description provided for @hrAttReasonMockLocation.
  ///
  /// In en, this message translates to:
  /// **'Location spoofing detected (Mock Location / Fake GPS)'**
  String get hrAttReasonMockLocation;

  /// No description provided for @hrAttReasonVpn.
  ///
  /// In en, this message translates to:
  /// **'Suspicious VPN/Proxy connection detected'**
  String get hrAttReasonVpn;

  /// No description provided for @hrAttReasonFarAway.
  ///
  /// In en, this message translates to:
  /// **'Checked in very far from the branch ({distance} m)'**
  String hrAttReasonFarAway(String distance);

  /// No description provided for @hrAttReasonOutsideRadius.
  ///
  /// In en, this message translates to:
  /// **'Checked in outside the branch zone ({distance} m, allowed: {radius} m)'**
  String hrAttReasonOutsideRadius(String distance, int radius);

  /// No description provided for @hrAttReasonUnauthorizedDevice.
  ///
  /// In en, this message translates to:
  /// **'Sign-in attempt from a phone that is not bound'**
  String get hrAttReasonUnauthorizedDevice;

  /// No description provided for @hrAttReasonGeofenceBreach.
  ///
  /// In en, this message translates to:
  /// **'Confirmed exit from the branch zone during the shift ({distance} m)'**
  String hrAttReasonGeofenceBreach(String distance);

  /// No description provided for @hrAttReasonOutsideGeofence.
  ///
  /// In en, this message translates to:
  /// **'Checked in outside the branch geofence'**
  String get hrAttReasonOutsideGeofence;

  /// No description provided for @hrAttReasonInsideClean.
  ///
  /// In en, this message translates to:
  /// **'Inside the branch geofence ({distance} m), no fraud alerts'**
  String hrAttReasonInsideClean(String distance);

  /// No description provided for @hrAttReasonClean.
  ///
  /// In en, this message translates to:
  /// **'Clean, no fraud alerts'**
  String get hrAttReasonClean;

  /// No description provided for @hrAttPickCompanyOrChain.
  ///
  /// In en, this message translates to:
  /// **'Pick a company or a chain from the admin screen to see attendance.'**
  String get hrAttPickCompanyOrChain;

  /// No description provided for @hrAttViewerDenied.
  ///
  /// In en, this message translates to:
  /// **'Your account has no permission to see this attendance.'**
  String get hrAttViewerDenied;

  /// No description provided for @hrAttViewerCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t verify your account. Check the internet and try again.'**
  String get hrAttViewerCheckFailed;

  /// No description provided for @hrAttAuditLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the day\'s security alerts, so attendance is not shown. Try again.'**
  String get hrAttAuditLoadError;

  /// No description provided for @hrAttLeavesLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the approved leaves, so attendance is not shown. Try again.'**
  String get hrAttLeavesLoadError;

  /// No description provided for @hrAttRefreshError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t refresh attendance data: {error}'**
  String hrAttRefreshError(String error);

  /// No description provided for @hrAttNoRecordsToExport.
  ///
  /// In en, this message translates to:
  /// **'No records to export.'**
  String get hrAttNoRecordsToExport;

  /// No description provided for @hrAttDailyCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Delegate name,Phone number,Date,Check-in time,Check-out time,Net working hours,Branch,Integrity score (%),Digital integrity status,Fake GPS check,VPN check,Geofence status,Estimated distance (m),Attendance status,Device info,Device UUID'**
  String get hrAttDailyCsvHeader;

  /// No description provided for @hrAttNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Not recorded'**
  String get hrAttNotRecorded;

  /// No description provided for @hrAttNotCheckedOut.
  ///
  /// In en, this message translates to:
  /// **'Not checked out'**
  String get hrAttNotCheckedOut;

  /// No description provided for @hrAttIntegrityTrusted.
  ///
  /// In en, this message translates to:
  /// **'Fully trusted'**
  String get hrAttIntegrityTrusted;

  /// No description provided for @hrAttIntegrityWarning.
  ///
  /// In en, this message translates to:
  /// **'Suspicious security alert'**
  String get hrAttIntegrityWarning;

  /// No description provided for @hrAttIntegrityViolation.
  ///
  /// In en, this message translates to:
  /// **'Serious security violation'**
  String get hrAttIntegrityViolation;

  /// No description provided for @hrAttFakeGpsDetected.
  ///
  /// In en, this message translates to:
  /// **'Fake GPS detected'**
  String get hrAttFakeGpsDetected;

  /// No description provided for @hrAttClean.
  ///
  /// In en, this message translates to:
  /// **'Clean'**
  String get hrAttClean;

  /// No description provided for @hrAttVpnDetected.
  ///
  /// In en, this message translates to:
  /// **'VPN detected'**
  String get hrAttVpnDetected;

  /// No description provided for @hrAttNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get hrAttNotAvailable;

  /// No description provided for @hrAttInsideZone.
  ///
  /// In en, this message translates to:
  /// **'Inside zone'**
  String get hrAttInsideZone;

  /// No description provided for @hrAttOutsideZone.
  ///
  /// In en, this message translates to:
  /// **'Outside zone'**
  String get hrAttOutsideZone;

  /// No description provided for @hrAttMetersShort.
  ///
  /// In en, this message translates to:
  /// **'{distance} m'**
  String hrAttMetersShort(String distance);

  /// No description provided for @hrAttAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get hrAttAbsent;

  /// No description provided for @hrAttPresentNow.
  ///
  /// In en, this message translates to:
  /// **'Present now'**
  String get hrAttPresentNow;

  /// No description provided for @hrAttDeparted.
  ///
  /// In en, this message translates to:
  /// **'Checked out'**
  String get hrAttDeparted;

  /// No description provided for @hrAttOnLeaveType.
  ///
  /// In en, this message translates to:
  /// **'Leave ({type})'**
  String hrAttOnLeaveType(String type);

  /// No description provided for @hrAttDailyShareText.
  ///
  /// In en, this message translates to:
  /// **'{company} attendance report ({date})'**
  String hrAttDailyShareText(String company, String date);

  /// No description provided for @hrAttDailyExported.
  ///
  /// In en, this message translates to:
  /// **'Daily attendance sheet exported'**
  String get hrAttDailyExported;

  /// No description provided for @hrAttDailyExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the daily report: {error}'**
  String hrAttDailyExportFailed(String error);

  /// No description provided for @hrAttMonthlyPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the company\'s monthly report...'**
  String get hrAttMonthlyPreparing;

  /// No description provided for @hrAttMonthlyCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Delegate name,Phone number,Job title,Month,Days attended,Approx. days absent,Total working hours,Average daily hours,Approved check-ins inside zone,Out-of-zone violations,Missed check-outs'**
  String get hrAttMonthlyCsvHeader;

  /// No description provided for @hrAttDelegatePromoter.
  ///
  /// In en, this message translates to:
  /// **'Delegate / Promoter'**
  String get hrAttDelegatePromoter;

  /// No description provided for @hrAttMonthlyShareText.
  ///
  /// In en, this message translates to:
  /// **'{company} monthly summary report ({month})'**
  String hrAttMonthlyShareText(String company, String month);

  /// No description provided for @hrAttMonthlyExported.
  ///
  /// In en, this message translates to:
  /// **'Monthly summary report exported'**
  String get hrAttMonthlyExported;

  /// No description provided for @hrAttMonthlyExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the monthly report: {error}'**
  String hrAttMonthlyExportFailed(String error);

  /// No description provided for @hrAttBadgeViolation.
  ///
  /// In en, this message translates to:
  /// **'{score}% violation'**
  String hrAttBadgeViolation(int score);

  /// No description provided for @hrAttBadgeViolationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Serious security violation ({score}%): {reason}. Tap for the security check details'**
  String hrAttBadgeViolationTooltip(int score, String reason);

  /// No description provided for @hrAttBadgeWarning.
  ///
  /// In en, this message translates to:
  /// **'{score}% alert'**
  String hrAttBadgeWarning(int score);

  /// No description provided for @hrAttBadgeWarningTooltip.
  ///
  /// In en, this message translates to:
  /// **'Suspicious security alert ({score}%): {reason}. Tap for the security check details'**
  String hrAttBadgeWarningTooltip(int score, String reason);

  /// No description provided for @hrAttOutsideSafeZone.
  ///
  /// In en, this message translates to:
  /// **'Outside the safe zone'**
  String get hrAttOutsideSafeZone;

  /// No description provided for @hrAttBadgeTrusted.
  ///
  /// In en, this message translates to:
  /// **'100% trusted'**
  String get hrAttBadgeTrusted;

  /// No description provided for @hrAttBadgeTrustedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Fully trusted (100%): no fraud alerts and checked in within 50 m. Tap for the security check details'**
  String get hrAttBadgeTrustedTooltip;

  /// No description provided for @hrAttTrustViolationTitle.
  ///
  /// In en, this message translates to:
  /// **'Serious security violation (Fake GPS)'**
  String get hrAttTrustViolationTitle;

  /// No description provided for @hrAttTrustViolationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'An attempt to tamper with or spoof the location was detected'**
  String get hrAttTrustViolationSubtitle;

  /// No description provided for @hrAttTrustWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Security alert (suspicious record)'**
  String get hrAttTrustWarningTitle;

  /// No description provided for @hrAttTrustWarningSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Suspicious signs or a check-in outside the safe zone were detected'**
  String get hrAttTrustWarningSubtitle;

  /// No description provided for @hrAttTrustTrustedTitle.
  ///
  /// In en, this message translates to:
  /// **'100% trusted'**
  String get hrAttTrustTrustedTitle;

  /// No description provided for @hrAttTrustTrustedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Clean attendance record, fully inside the approved geofence'**
  String get hrAttTrustTrustedSubtitle;

  /// No description provided for @hrAttTrustDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Digital integrity and anti-fraud score'**
  String get hrAttTrustDialogTitle;

  /// No description provided for @hrAttDelegateName.
  ///
  /// In en, this message translates to:
  /// **'Delegate: {name}'**
  String hrAttDelegateName(String name);

  /// No description provided for @hrAttSecurityCheckDetails.
  ///
  /// In en, this message translates to:
  /// **'Security check details at check-in'**
  String get hrAttSecurityCheckDetails;

  /// No description provided for @hrAttFakeGpsAppsTitle.
  ///
  /// In en, this message translates to:
  /// **'Location spoofing apps (Fake GPS)'**
  String get hrAttFakeGpsAppsTitle;

  /// No description provided for @hrAttFakeGpsDetectedWarn.
  ///
  /// In en, this message translates to:
  /// **'Fake GPS / Mock Location detected ⚠️'**
  String get hrAttFakeGpsDetectedWarn;

  /// No description provided for @hrAttFakeGpsClean.
  ///
  /// In en, this message translates to:
  /// **'Clean: no location spoofing detected ✅'**
  String get hrAttFakeGpsClean;

  /// No description provided for @hrAttVpnTitle.
  ///
  /// In en, this message translates to:
  /// **'Anonymizers and proxies (VPN)'**
  String get hrAttVpnTitle;

  /// No description provided for @hrAttVpnDetectedWarn.
  ///
  /// In en, this message translates to:
  /// **'VPN / Proxy use detected ⚠️'**
  String get hrAttVpnDetectedWarn;

  /// No description provided for @hrAttVpnClean.
  ///
  /// In en, this message translates to:
  /// **'Clean: direct local connection, no VPN ✅'**
  String get hrAttVpnClean;

  /// No description provided for @hrAttDistanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Distance from the pharmacy / branch'**
  String get hrAttDistanceTitle;

  /// No description provided for @hrAttDistanceMetersWithZone.
  ///
  /// In en, this message translates to:
  /// **'{distance} m ({zone})'**
  String hrAttDistanceMetersWithZone(String distance, String zone);

  /// No description provided for @hrAttPreciseZone.
  ///
  /// In en, this message translates to:
  /// **'Precise zone < 50 m'**
  String get hrAttPreciseZone;

  /// No description provided for @hrAttOutsidePreciseZone.
  ///
  /// In en, this message translates to:
  /// **'Outside the precise zone'**
  String get hrAttOutsidePreciseZone;

  /// No description provided for @hrAttNotAvailableF.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get hrAttNotAvailableF;

  /// No description provided for @hrAttTargetBranchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Target branch: {branch}'**
  String hrAttTargetBranchSubtitle(String branch);

  /// No description provided for @hrAttDeviceUuidTitle.
  ///
  /// In en, this message translates to:
  /// **'Device info and UUID'**
  String get hrAttDeviceUuidTitle;

  /// No description provided for @hrAttUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get hrAttUnknown;

  /// No description provided for @hrAttNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'Not registered'**
  String get hrAttNotRegistered;

  /// No description provided for @hrAttNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'Network and IP address'**
  String get hrAttNetworkTitle;

  /// No description provided for @hrAttLocalConnection.
  ///
  /// In en, this message translates to:
  /// **'Approved local connection'**
  String get hrAttLocalConnection;

  /// No description provided for @hrAttIsp.
  ///
  /// In en, this message translates to:
  /// **'ISP: {isp}'**
  String hrAttIsp(String isp);

  /// No description provided for @hrAttExactCheckInTime.
  ///
  /// In en, this message translates to:
  /// **'Exact check-in time'**
  String get hrAttExactCheckInTime;

  /// No description provided for @hrAttNoCheckIn.
  ///
  /// In en, this message translates to:
  /// **'No check-in'**
  String get hrAttNoCheckIn;

  /// No description provided for @hrAttAntiFraudCenter.
  ///
  /// In en, this message translates to:
  /// **'Anti-fraud center'**
  String get hrAttAntiFraudCenter;

  /// No description provided for @hrAttGeoInsideTitle.
  ///
  /// In en, this message translates to:
  /// **'Inside the approved geofence ✅'**
  String get hrAttGeoInsideTitle;

  /// No description provided for @hrAttGeoInsideBody.
  ///
  /// In en, this message translates to:
  /// **'The delegate checked in {distance} m from the branch point, inside the allowed zone ({radius} m).'**
  String hrAttGeoInsideBody(String distance, int radius);

  /// No description provided for @hrAttGeoOutsideTitle.
  ///
  /// In en, this message translates to:
  /// **'Outside the set geofence ⚠️'**
  String get hrAttGeoOutsideTitle;

  /// No description provided for @hrAttGeoOutsideBody.
  ///
  /// In en, this message translates to:
  /// **'The delegate checked in {distance} m from the branch, beyond the set zone ({radius} m).'**
  String hrAttGeoOutsideBody(String distance, int radius);

  /// No description provided for @hrAttGeoCoordsTitle.
  ///
  /// In en, this message translates to:
  /// **'Location coordinates recorded 📍'**
  String get hrAttGeoCoordsTitle;

  /// No description provided for @hrAttGeoCoordsBody.
  ///
  /// In en, this message translates to:
  /// **'GPS coordinates were recorded, but no matching branch coordinates were found to compare the distance.'**
  String get hrAttGeoCoordsBody;

  /// No description provided for @hrAttGeoNoCoordsTitle.
  ///
  /// In en, this message translates to:
  /// **'No location coordinates recorded'**
  String get hrAttGeoNoCoordsTitle;

  /// No description provided for @hrAttGeoNoCoordsCheckedIn.
  ///
  /// In en, this message translates to:
  /// **'The delegate checked in, but no GPS coordinates were available at check-in.'**
  String get hrAttGeoNoCoordsCheckedIn;

  /// No description provided for @hrAttGeoNotCheckedIn.
  ///
  /// In en, this message translates to:
  /// **'The delegate hasn\'t checked in today yet.'**
  String get hrAttGeoNotCheckedIn;

  /// No description provided for @hrAttGeoDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Geofence and location check'**
  String get hrAttGeoDialogTitle;

  /// No description provided for @hrAttGeoDetails.
  ///
  /// In en, this message translates to:
  /// **'Location and geofence details'**
  String get hrAttGeoDetails;

  /// No description provided for @hrAttTargetBranch.
  ///
  /// In en, this message translates to:
  /// **'Target branch'**
  String get hrAttTargetBranch;

  /// No description provided for @hrAttBranchCoords.
  ///
  /// In en, this message translates to:
  /// **'Branch coordinates: {lat}, {lng}\nApproved radius: {radius} m'**
  String hrAttBranchCoords(String lat, String lng, int radius);

  /// No description provided for @hrAttNoBranchCoords.
  ///
  /// In en, this message translates to:
  /// **'No saved coordinates found for the branch'**
  String get hrAttNoBranchCoords;

  /// No description provided for @hrAttDelegateLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate location at check-in'**
  String get hrAttDelegateLocationTitle;

  /// No description provided for @hrAttDistanceFromBranch.
  ///
  /// In en, this message translates to:
  /// **'Calculated distance from the branch: {distance} m'**
  String hrAttDistanceFromBranch(String distance);

  /// No description provided for @hrAttCheckInTimeTitle.
  ///
  /// In en, this message translates to:
  /// **'Check-in time'**
  String get hrAttCheckInTimeTitle;

  /// No description provided for @hrAttDeviceInfo.
  ///
  /// In en, this message translates to:
  /// **'Device info'**
  String get hrAttDeviceInfo;

  /// No description provided for @hrAttDeviceId.
  ///
  /// In en, this message translates to:
  /// **'Device ID: {id}'**
  String hrAttDeviceId(String id);

  /// No description provided for @hrAttWalkingRoute.
  ///
  /// In en, this message translates to:
  /// **'Directions to the branch'**
  String get hrAttWalkingRoute;

  /// No description provided for @hrAttViewOnGoogleMaps.
  ///
  /// In en, this message translates to:
  /// **'View on Google Maps'**
  String get hrAttViewOnGoogleMaps;

  /// No description provided for @hrAttTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get hrAttTotal;

  /// No description provided for @hrAttNotAttended.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get hrAttNotAttended;

  /// No description provided for @hrAttSecurityViolations.
  ///
  /// In en, this message translates to:
  /// **'Security violations'**
  String get hrAttSecurityViolations;

  /// No description provided for @hrAttLeaves.
  ///
  /// In en, this message translates to:
  /// **'Leaves'**
  String get hrAttLeaves;

  /// No description provided for @hrAttViolations.
  ///
  /// In en, this message translates to:
  /// **'Violations'**
  String get hrAttViolations;

  /// No description provided for @hrAttNoMatchingRecords.
  ///
  /// In en, this message translates to:
  /// **'No attendance records match your search on this day'**
  String get hrAttNoMatchingRecords;

  /// No description provided for @hrAttPickAnotherDate.
  ///
  /// In en, this message translates to:
  /// **'Tap to pick another date'**
  String get hrAttPickAnotherDate;

  /// No description provided for @hrAttSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name, phone or branch...'**
  String get hrAttSearchHint;

  /// No description provided for @hrAttAllChains.
  ///
  /// In en, this message translates to:
  /// **'All chains'**
  String get hrAttAllChains;

  /// No description provided for @hrAttFilterByChain.
  ///
  /// In en, this message translates to:
  /// **'Filter by chain'**
  String get hrAttFilterByChain;

  /// No description provided for @hrAttAllBranches.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get hrAttAllBranches;

  /// No description provided for @hrAttViewTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get hrAttViewTable;

  /// No description provided for @hrAttViewCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get hrAttViewCards;

  /// No description provided for @hrAttCheckedOutAuto.
  ///
  /// In en, this message translates to:
  /// **'Checked out (auto)'**
  String get hrAttCheckedOutAuto;

  /// No description provided for @hrAttCheckedOutToday.
  ///
  /// In en, this message translates to:
  /// **'Checked out today'**
  String get hrAttCheckedOutToday;

  /// No description provided for @hrAttStatusNoCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Not checked in'**
  String get hrAttStatusNoCheckIn;

  /// No description provided for @hrAttAutoClosedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded'**
  String get hrAttAutoClosedTooltip;

  /// No description provided for @hrAttAutoClosedTooltipWithTime.
  ///
  /// In en, this message translates to:
  /// **'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded ({time})'**
  String hrAttAutoClosedTooltipWithTime(String time);

  /// No description provided for @hrAttAutoCloseBadge.
  ///
  /// In en, this message translates to:
  /// **'Auto-closed (11.5h)'**
  String get hrAttAutoCloseBadge;

  /// No description provided for @hrAttNetHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Net hours: '**
  String get hrAttNetHoursLabel;

  /// No description provided for @hrAttCardGeoInside.
  ///
  /// In en, this message translates to:
  /// **'Geofence OK (inside the branch: {distance} m)'**
  String hrAttCardGeoInside(String distance);

  /// No description provided for @hrAttCardGeoOutside.
  ///
  /// In en, this message translates to:
  /// **'Alert: {distance} m outside the branch'**
  String hrAttCardGeoOutside(String distance);

  /// No description provided for @hrAttCheckInCoordsRecorded.
  ///
  /// In en, this message translates to:
  /// **'Check-in coordinates recorded'**
  String get hrAttCheckInCoordsRecorded;

  /// No description provided for @hrAttShowCoordsOnMap.
  ///
  /// In en, this message translates to:
  /// **'Show coordinates on the map'**
  String get hrAttShowCoordsOnMap;

  /// No description provided for @hrAttCallDelegate.
  ///
  /// In en, this message translates to:
  /// **'Call delegate'**
  String get hrAttCallDelegate;

  /// No description provided for @hrAttWhatsAppMessage.
  ///
  /// In en, this message translates to:
  /// **'Message on WhatsApp'**
  String get hrAttWhatsAppMessage;

  /// No description provided for @hrAttMonthlyLog.
  ///
  /// In en, this message translates to:
  /// **'Monthly and detailed log'**
  String get hrAttMonthlyLog;

  /// No description provided for @hrAttColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get hrAttColStatus;

  /// No description provided for @hrAttColTimes.
  ///
  /// In en, this message translates to:
  /// **'Check in • Check out • Hours'**
  String get hrAttColTimes;

  /// No description provided for @hrAttColGeofence.
  ///
  /// In en, this message translates to:
  /// **'Geofence'**
  String get hrAttColGeofence;

  /// No description provided for @hrAttColActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get hrAttColActions;

  /// No description provided for @hrAttGeoDetailsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Click for geofence details and the map'**
  String get hrAttGeoDetailsTooltip;

  /// No description provided for @hrAttInsideZoneDist.
  ///
  /// In en, this message translates to:
  /// **'Inside zone ({distance} m)'**
  String hrAttInsideZoneDist(String distance);

  /// No description provided for @hrAttOutsideZoneDist.
  ///
  /// In en, this message translates to:
  /// **'Outside zone ({distance} m)'**
  String hrAttOutsideZoneDist(String distance);

  /// No description provided for @hrAttLocationRecorded.
  ///
  /// In en, this message translates to:
  /// **'Location recorded 📍'**
  String get hrAttLocationRecorded;

  /// No description provided for @hrAttPhoneCall.
  ///
  /// In en, this message translates to:
  /// **'Phone call'**
  String get hrAttPhoneCall;

  /// No description provided for @hrAttWhatsAppChat.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp chat'**
  String get hrAttWhatsAppChat;

  /// No description provided for @hrAttCheckInTimeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Check-in time: {time}'**
  String hrAttCheckInTimeTooltip(String time);

  /// No description provided for @hrAttCheckOutTimeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Check-out time: {time}'**
  String hrAttCheckOutTimeTooltip(String time);

  /// No description provided for @hrAttNoCheckOutYet.
  ///
  /// In en, this message translates to:
  /// **'No check-out yet'**
  String get hrAttNoCheckOutYet;

  /// No description provided for @hrAttAutoBadge.
  ///
  /// In en, this message translates to:
  /// **'Auto (11.5h)'**
  String get hrAttAutoBadge;

  /// No description provided for @hrAttNetWorkingHours.
  ///
  /// In en, this message translates to:
  /// **'Net working hours: {duration}'**
  String hrAttNetWorkingHours(String duration);

  /// No description provided for @hrAttTotalWorkingHours.
  ///
  /// In en, this message translates to:
  /// **'Total working hours: {duration}'**
  String hrAttTotalWorkingHours(String duration);

  /// No description provided for @hrAttExportOptions.
  ///
  /// In en, this message translates to:
  /// **'Excel export options'**
  String get hrAttExportOptions;

  /// No description provided for @hrAttDailySheet.
  ///
  /// In en, this message translates to:
  /// **'Daily sheet'**
  String get hrAttDailySheet;

  /// No description provided for @hrAttMonthlyReport.
  ///
  /// In en, this message translates to:
  /// **'Monthly report'**
  String get hrAttMonthlyReport;

  /// No description provided for @hrAttScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance log'**
  String get hrAttScreenTitle;

  /// No description provided for @hrAttAdjustmentsLogTooltip.
  ///
  /// In en, this message translates to:
  /// **'Attendance adjustments log'**
  String get hrAttAdjustmentsLogTooltip;

  /// No description provided for @hrAttManualTitle.
  ///
  /// In en, this message translates to:
  /// **'Add manual attendance'**
  String get hrAttManualTitle;

  /// No description provided for @hrAttManualSave.
  ///
  /// In en, this message translates to:
  /// **'Add attendance'**
  String get hrAttManualSave;

  /// No description provided for @hrAttManualDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get hrAttManualDay;

  /// No description provided for @hrAttManualCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Check-in time'**
  String get hrAttManualCheckIn;

  /// No description provided for @hrAttManualCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Check-out time'**
  String get hrAttManualCheckOut;

  /// No description provided for @hrAttManualNoBranch.
  ///
  /// In en, this message translates to:
  /// **'No branch'**
  String get hrAttManualNoBranch;

  /// No description provided for @hrAttManualNotes.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get hrAttManualNotes;

  /// No description provided for @hrAttManualPickTime.
  ///
  /// In en, this message translates to:
  /// **'Pick a time'**
  String get hrAttManualPickTime;

  /// No description provided for @hrAttManualHint.
  ///
  /// In en, this message translates to:
  /// **'Times are in the company\'s local time. The session counts as normal attendance in payroll and shows a «Manual» tag with the reason. If the delegate already has attendance on this day, edit that session instead of adding a new one. Manual attendance for today stops the delegate from checking in again at the same branch today.'**
  String get hrAttManualHint;

  /// No description provided for @hrAttManualNeedDate.
  ///
  /// In en, this message translates to:
  /// **'Pick the day'**
  String get hrAttManualNeedDate;

  /// No description provided for @hrAttManualNeedTimes.
  ///
  /// In en, this message translates to:
  /// **'Pick the check-in and check-out times'**
  String get hrAttManualNeedTimes;

  /// No description provided for @hrAttManualOutBeforeIn.
  ///
  /// In en, this message translates to:
  /// **'Check-out time must be after check-in time'**
  String get hrAttManualOutBeforeIn;

  /// No description provided for @hrAttManualFuture.
  ///
  /// In en, this message translates to:
  /// **'You can\'t add attendance for a time that hasn\'t come yet'**
  String get hrAttManualFuture;

  /// No description provided for @hrAttManualNeedReason.
  ///
  /// In en, this message translates to:
  /// **'Pick a reason'**
  String get hrAttManualNeedReason;

  /// No description provided for @hrAttManualAdded.
  ///
  /// In en, this message translates to:
  /// **'Manual attendance added'**
  String get hrAttManualAdded;

  /// No description provided for @hrAttManualFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add attendance. Try again.'**
  String get hrAttManualFailed;

  /// No description provided for @hrAttManualLabel.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get hrAttManualLabel;

  /// No description provided for @hrAttManualReasonNewDevice.
  ///
  /// In en, this message translates to:
  /// **'New device awaiting approval'**
  String get hrAttManualReasonNewDevice;

  /// No description provided for @hrAttManualReasonAppProblem.
  ///
  /// In en, this message translates to:
  /// **'App or phone problem'**
  String get hrAttManualReasonAppProblem;

  /// No description provided for @hrAttManualReasonOffsite.
  ///
  /// In en, this message translates to:
  /// **'Assigned work outside the branch'**
  String get hrAttManualReasonOffsite;

  /// No description provided for @hrAttManualReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other reason'**
  String get hrAttManualReasonOther;

  /// No description provided for @hrAttManualAddedByHr.
  ///
  /// In en, this message translates to:
  /// **'Attendance added manually by HR'**
  String get hrAttManualAddedByHr;

  /// No description provided for @hrAttManualAddedByHrReason.
  ///
  /// In en, this message translates to:
  /// **'Attendance added by HR: {reason}'**
  String hrAttManualAddedByHrReason(String reason);

  /// No description provided for @hrDetailMissingCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Check-out not recorded'**
  String get hrDetailMissingCheckOut;

  /// No description provided for @hrDetailWorkingNow.
  ///
  /// In en, this message translates to:
  /// **'Working now'**
  String get hrDetailWorkingNow;

  /// No description provided for @hrDetailNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Not recorded'**
  String get hrDetailNotRecorded;

  /// No description provided for @hrDetailDurationHm.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String hrDetailDurationHm(int hours, int minutes);

  /// No description provided for @hrDetailDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String hrDetailDurationHours(int hours);

  /// No description provided for @hrDetailDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String hrDetailDurationMinutes(int minutes);

  /// No description provided for @hrDetailDiffHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h '**
  String hrDetailDiffHours(int hours);

  /// No description provided for @hrDetailDelegateNotFound.
  ///
  /// In en, this message translates to:
  /// **'Delegate not found'**
  String get hrDetailDelegateNotFound;

  /// No description provided for @hrDetailDelegateNotFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'There is no delegate with this link in your company.'**
  String get hrDetailDelegateNotFoundMessage;

  /// No description provided for @hrDetailIssueDeviceUntrusted.
  ///
  /// In en, this message translates to:
  /// **'The phone clock is not trusted (the phone restarted or its clock changed)'**
  String get hrDetailIssueDeviceUntrusted;

  /// No description provided for @hrDetailIssueNoCapturedTime.
  ///
  /// In en, this message translates to:
  /// **'The phone did not send the record time'**
  String get hrDetailIssueNoCapturedTime;

  /// No description provided for @hrDetailIssueInFuture.
  ///
  /// In en, this message translates to:
  /// **'The phone time was in the future'**
  String get hrDetailIssueInFuture;

  /// No description provided for @hrDetailIssueTooOld.
  ///
  /// In en, this message translates to:
  /// **'The record arrived more than 24 hours later'**
  String get hrDetailIssueTooOld;

  /// No description provided for @hrDetailIssueBeforeLastSync.
  ///
  /// In en, this message translates to:
  /// **'The phone time is older than its last sync'**
  String get hrDetailIssueBeforeLastSync;

  /// No description provided for @hrDetailIssueBeforeLastSession.
  ///
  /// In en, this message translates to:
  /// **'The record time is before an earlier record'**
  String get hrDetailIssueBeforeLastSession;

  /// No description provided for @hrDetailBasisAdjusted.
  ///
  /// In en, this message translates to:
  /// **'the time used was'**
  String get hrDetailBasisAdjusted;

  /// No description provided for @hrDetailBasis.
  ///
  /// In en, this message translates to:
  /// **'the time used is'**
  String get hrDetailBasis;

  /// No description provided for @hrDetailOfflineTrustedLine.
  ///
  /// In en, this message translates to:
  /// **'{what}: recorded on the phone offline and sent later; {basis} the time recorded on the phone.'**
  String hrDetailOfflineTrustedLine(String what, String basis);

  /// No description provided for @hrDetailOfflineUntrustedLine.
  ///
  /// In en, this message translates to:
  /// **'{what}: recorded on the phone offline and the phone time is not confirmed{reason}; {basis} the time it reached the server.'**
  String hrDetailOfflineUntrustedLine(String what, String reason, String basis);

  /// No description provided for @hrDetailOfflineReason.
  ///
  /// In en, this message translates to:
  /// **' (reason: {why})'**
  String hrDetailOfflineReason(String why);

  /// No description provided for @hrDetailCheckInWord.
  ///
  /// In en, this message translates to:
  /// **'Check-in'**
  String get hrDetailCheckInWord;

  /// No description provided for @hrDetailCheckOutWord.
  ///
  /// In en, this message translates to:
  /// **'Check-out'**
  String get hrDetailCheckOutWord;

  /// No description provided for @hrDetailOfflineAdjusted.
  ///
  /// In en, this message translates to:
  /// **'HR then changed the time; the time used now is the HR change.'**
  String get hrDetailOfflineAdjusted;

  /// No description provided for @hrDetailOfflineCanEdit.
  ///
  /// In en, this message translates to:
  /// **'You can edit the time.'**
  String get hrDetailOfflineCanEdit;

  /// No description provided for @hrDetailQrNoneOnQrBranch.
  ///
  /// In en, this message translates to:
  /// **'The record has no QR scan, and the branch has a QR.'**
  String get hrDetailQrNoneOnQrBranch;

  /// No description provided for @hrDetailQrNoneOfflineQrMode.
  ///
  /// In en, this message translates to:
  /// **'Recorded offline without a QR scan, and this chain checks in by QR.'**
  String get hrDetailQrNoneOfflineQrMode;

  /// No description provided for @hrDetailQrSignedStale.
  ///
  /// In en, this message translates to:
  /// **'Recorded offline with a QR scanned before the branch got a new code.'**
  String get hrDetailQrSignedStale;

  /// No description provided for @hrDetailQrOldOffline.
  ///
  /// In en, this message translates to:
  /// **'Recorded offline with an old QR code.'**
  String get hrDetailQrOldOffline;

  /// No description provided for @hrDetailQrInvalidOffline.
  ///
  /// In en, this message translates to:
  /// **'Recorded offline with a QR code that is not valid for this branch.'**
  String get hrDetailQrInvalidOffline;

  /// No description provided for @hrDetailQrUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown QR value.'**
  String get hrDetailQrUnknown;

  /// No description provided for @hrDetailOfflineBoth.
  ///
  /// In en, this message translates to:
  /// **'Offline check-in and check-out'**
  String get hrDetailOfflineBoth;

  /// No description provided for @hrDetailOfflineIn.
  ///
  /// In en, this message translates to:
  /// **'Offline check-in'**
  String get hrDetailOfflineIn;

  /// No description provided for @hrDetailOfflineOut.
  ///
  /// In en, this message translates to:
  /// **'Offline check-out'**
  String get hrDetailOfflineOut;

  /// No description provided for @hrDetailTimeUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'{what} (time not confirmed)'**
  String hrDetailTimeUnconfirmed(String what);

  /// No description provided for @hrDetailMetersSuffix.
  ///
  /// In en, this message translates to:
  /// **' ({meters} m)'**
  String hrDetailMetersSuffix(int meters);

  /// No description provided for @hrDetailOutsideCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Check-out outside the branch{meters}'**
  String hrDetailOutsideCheckOut(String meters);

  /// No description provided for @hrDetailOutsideCheckOutTooltip.
  ///
  /// In en, this message translates to:
  /// **'The server found the check-out location farther from the branch than its range + 50 m'**
  String get hrDetailOutsideCheckOutTooltip;

  /// No description provided for @hrDetailQrReview.
  ///
  /// In en, this message translates to:
  /// **'QR to review'**
  String get hrDetailQrReview;

  /// No description provided for @hrDetailErrPermission.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to view this delegate\'s attendance.'**
  String get hrDetailErrPermission;

  /// No description provided for @hrDetailErrNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check your internet connection and try again.'**
  String get hrDetailErrNetwork;

  /// No description provided for @hrDetailErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while loading the attendance. Please try again.'**
  String get hrDetailErrGeneric;

  /// No description provided for @hrDetailTotalHours.
  ///
  /// In en, this message translates to:
  /// **'{hours} hours {minutes} minutes'**
  String hrDetailTotalHours(int hours, int minutes);

  /// No description provided for @hrDetailAvgPerDay.
  ///
  /// In en, this message translates to:
  /// **'{avg} hours/day'**
  String hrDetailAvgPerDay(String avg);

  /// No description provided for @hrDetailTotalHoursShort.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String hrDetailTotalHoursShort(int hours, int minutes);

  /// No description provided for @hrDetailAvgPerDayShort.
  ///
  /// In en, this message translates to:
  /// **'{avg} h/day'**
  String hrDetailAvgPerDayShort(String avg);

  /// No description provided for @hrDetailNoRecordsToExport.
  ///
  /// In en, this message translates to:
  /// **'No attendance records to export this month'**
  String get hrDetailNoRecordsToExport;

  /// No description provided for @hrDetailCsvFileName.
  ///
  /// In en, this message translates to:
  /// **'attendance_report_{name}_{month}.csv'**
  String hrDetailCsvFileName(String name, String month);

  /// No description provided for @hrDetailCsvTitle.
  ///
  /// In en, this message translates to:
  /// **'Detailed attendance report'**
  String get hrDetailCsvTitle;

  /// No description provided for @hrDetailCsvDelegate.
  ///
  /// In en, this message translates to:
  /// **'Delegate:'**
  String get hrDetailCsvDelegate;

  /// No description provided for @hrDetailCsvPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone:'**
  String get hrDetailCsvPhone;

  /// No description provided for @hrDetailCsvNationalId.
  ///
  /// In en, this message translates to:
  /// **'National ID:'**
  String get hrDetailCsvNationalId;

  /// No description provided for @hrDetailCsvMonth.
  ///
  /// In en, this message translates to:
  /// **'Month:'**
  String get hrDetailCsvMonth;

  /// No description provided for @hrDetailCsvPresentDays.
  ///
  /// In en, this message translates to:
  /// **'Present days:'**
  String get hrDetailCsvPresentDays;

  /// No description provided for @hrDetailCsvTotalHours.
  ///
  /// In en, this message translates to:
  /// **'Total work hours:'**
  String get hrDetailCsvTotalHours;

  /// No description provided for @hrDetailCsvAvgHours.
  ///
  /// In en, this message translates to:
  /// **'Average daily work hours:'**
  String get hrDetailCsvAvgHours;

  /// No description provided for @hrDetailCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Date,Day,Branch,Check-in time,Check-out time,Work hours,Status,Device used,Distance from branch'**
  String get hrDetailCsvHeader;

  /// No description provided for @hrDetailAutoClosedSuffix.
  ///
  /// In en, this message translates to:
  /// **'{time} (auto-closed)'**
  String hrDetailAutoClosedSuffix(String time);

  /// No description provided for @hrDetailNoCheckOut.
  ///
  /// In en, this message translates to:
  /// **'No check-out'**
  String get hrDetailNoCheckOut;

  /// No description provided for @hrDetailStatusCompletedAuto.
  ///
  /// In en, this message translates to:
  /// **'Completed (auto)'**
  String get hrDetailStatusCompletedAuto;

  /// No description provided for @hrDetailStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get hrDetailStatusCompleted;

  /// No description provided for @hrDetailStatusPresentNow.
  ///
  /// In en, this message translates to:
  /// **'Present now'**
  String get hrDetailStatusPresentNow;

  /// No description provided for @hrDetailStatusIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Incomplete'**
  String get hrDetailStatusIncomplete;

  /// No description provided for @hrDetailDistance.
  ///
  /// In en, this message translates to:
  /// **'{meters} m ({zone})'**
  String hrDetailDistance(int meters, String zone);

  /// No description provided for @hrDetailInsideRange.
  ///
  /// In en, this message translates to:
  /// **'Inside range'**
  String get hrDetailInsideRange;

  /// No description provided for @hrDetailOutsideRange.
  ///
  /// In en, this message translates to:
  /// **'Outside range'**
  String get hrDetailOutsideRange;

  /// No description provided for @hrDetailCsvShareText.
  ///
  /// In en, this message translates to:
  /// **'Attendance report for {name}, {month}'**
  String hrDetailCsvShareText(String name, String month);

  /// No description provided for @hrDetailExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Monthly report exported: {fileName}'**
  String hrDetailExportSuccess(String fileName);

  /// No description provided for @hrDetailAdjustSuccess.
  ///
  /// In en, this message translates to:
  /// **'Session time updated and logged in the audit log.'**
  String get hrDetailAdjustSuccess;

  /// No description provided for @hrDetailLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not load the attendance'**
  String get hrDetailLoadErrorTitle;

  /// No description provided for @hrDetailTitleWide.
  ///
  /// In en, this message translates to:
  /// **'Detailed attendance history'**
  String get hrDetailTitleWide;

  /// No description provided for @hrDetailTitleNarrow.
  ///
  /// In en, this message translates to:
  /// **'Delegate attendance'**
  String get hrDetailTitleNarrow;

  /// No description provided for @hrDetailAdminEditsLog.
  ///
  /// In en, this message translates to:
  /// **'Admin edits log'**
  String get hrDetailAdminEditsLog;

  /// No description provided for @hrDetailExportCsvTooltip.
  ///
  /// In en, this message translates to:
  /// **'Export monthly report (CSV)'**
  String get hrDetailExportCsvTooltip;

  /// No description provided for @hrDetailAttendanceEdits.
  ///
  /// In en, this message translates to:
  /// **'Attendance edits'**
  String get hrDetailAttendanceEdits;

  /// No description provided for @hrDetailExportMonthly.
  ///
  /// In en, this message translates to:
  /// **'Export monthly report'**
  String get hrDetailExportMonthly;

  /// No description provided for @hrDetailCallDelegate.
  ///
  /// In en, this message translates to:
  /// **'Call the delegate'**
  String get hrDetailCallDelegate;

  /// No description provided for @hrDetailWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Message on WhatsApp'**
  String get hrDetailWhatsApp;

  /// No description provided for @hrDetailRoleDelegatePromoter.
  ///
  /// In en, this message translates to:
  /// **'Delegate / Promoter'**
  String get hrDetailRoleDelegatePromoter;

  /// No description provided for @hrDetailKpiPresentDays.
  ///
  /// In en, this message translates to:
  /// **'Present days'**
  String get hrDetailKpiPresentDays;

  /// No description provided for @hrDetailDaysCount.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String hrDetailDaysCount(int count);

  /// No description provided for @hrDetailKpiThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get hrDetailKpiThisMonth;

  /// No description provided for @hrDetailKpiCheckOuts.
  ///
  /// In en, this message translates to:
  /// **'Check-outs'**
  String get hrDetailKpiCheckOuts;

  /// No description provided for @hrDetailTimesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} times'**
  String hrDetailTimesCount(int count);

  /// No description provided for @hrDetailKpiCompletedSessions.
  ///
  /// In en, this message translates to:
  /// **'Completed sessions'**
  String get hrDetailKpiCompletedSessions;

  /// No description provided for @hrDetailKpiTotalHours.
  ///
  /// In en, this message translates to:
  /// **'Total hours'**
  String get hrDetailKpiTotalHours;

  /// No description provided for @hrDetailKpiActualWork.
  ///
  /// In en, this message translates to:
  /// **'Actual work time'**
  String get hrDetailKpiActualWork;

  /// No description provided for @hrDetailKpiAvgHours.
  ///
  /// In en, this message translates to:
  /// **'Average hours'**
  String get hrDetailKpiAvgHours;

  /// No description provided for @hrDetailKpiPerWorkDay.
  ///
  /// In en, this message translates to:
  /// **'Per work day'**
  String get hrDetailKpiPerWorkDay;

  /// No description provided for @hrDetailKpiVisitedBranches.
  ///
  /// In en, this message translates to:
  /// **'Visited branches'**
  String get hrDetailKpiVisitedBranches;

  /// No description provided for @hrDetailBranchesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} branches'**
  String hrDetailBranchesCount(int count);

  /// No description provided for @hrDetailNoBranches.
  ///
  /// In en, this message translates to:
  /// **'No branches'**
  String get hrDetailNoBranches;

  /// No description provided for @hrDetailVisitedBranchesCount.
  ///
  /// In en, this message translates to:
  /// **'Visited branches ({count})'**
  String hrDetailVisitedBranchesCount(int count);

  /// No description provided for @hrDetailAllBranchesCount.
  ///
  /// In en, this message translates to:
  /// **'All branches ({count})'**
  String hrDetailAllBranchesCount(int count);

  /// No description provided for @hrDetailNoRecordsForMonth.
  ///
  /// In en, this message translates to:
  /// **'No attendance records for this delegate in {month}'**
  String hrDetailNoRecordsForMonth(String month);

  /// No description provided for @hrDetailNoRecordsHint.
  ///
  /// In en, this message translates to:
  /// **'Use the buttons above to move to earlier or later months.'**
  String get hrDetailNoRecordsHint;

  /// No description provided for @hrDetailEditSessionTime.
  ///
  /// In en, this message translates to:
  /// **'Edit session time'**
  String get hrDetailEditSessionTime;

  /// No description provided for @hrDetailViewSessionDetails.
  ///
  /// In en, this message translates to:
  /// **'View session details'**
  String get hrDetailViewSessionDetails;

  /// No description provided for @hrDetailCheckOutAuto.
  ///
  /// In en, this message translates to:
  /// **'Check-out (auto)'**
  String get hrDetailCheckOutAuto;

  /// No description provided for @hrDetailWorkDuration.
  ///
  /// In en, this message translates to:
  /// **'Work duration'**
  String get hrDetailWorkDuration;

  /// No description provided for @hrDetailColDateDay.
  ///
  /// In en, this message translates to:
  /// **'Date and day'**
  String get hrDetailColDateDay;

  /// No description provided for @hrDetailColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get hrDetailColStatus;

  /// No description provided for @hrDetailColActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get hrDetailColActions;

  /// No description provided for @hrDetailAutoClosedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Check-out was closed automatically 11.5 hours after the shift started because no check-out was recorded'**
  String get hrDetailAutoClosedTooltip;

  /// No description provided for @hrDetailAutoBadge.
  ///
  /// In en, this message translates to:
  /// **'Auto (11.5h)'**
  String get hrDetailAutoBadge;

  /// No description provided for @hrDetailStatusMissingZero.
  ///
  /// In en, this message translates to:
  /// **'Check-out not recorded (zero hours)'**
  String get hrDetailStatusMissingZero;

  /// No description provided for @hrDetailStatusCheckedOut.
  ///
  /// In en, this message translates to:
  /// **'Checked out'**
  String get hrDetailStatusCheckedOut;

  /// No description provided for @hrDetailStatusIncompleteNoCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Incomplete - no check-out'**
  String get hrDetailStatusIncompleteNoCheckOut;

  /// No description provided for @hrDetailAdjustedByAdmin.
  ///
  /// In en, this message translates to:
  /// **'Adjusted by admin'**
  String get hrDetailAdjustedByAdmin;

  /// No description provided for @hrDetailReasonForgot.
  ///
  /// In en, this message translates to:
  /// **'Delegate forgot to check out'**
  String get hrDetailReasonForgot;

  /// No description provided for @hrDetailReasonPhone.
  ///
  /// In en, this message translates to:
  /// **'Delegate\'s phone failed or ran out of battery'**
  String get hrDetailReasonPhone;

  /// No description provided for @hrDetailReasonTech.
  ///
  /// In en, this message translates to:
  /// **'Technical problem in the delegate\'s app or connection'**
  String get hrDetailReasonTech;

  /// No description provided for @hrDetailReasonDirective.
  ///
  /// In en, this message translates to:
  /// **'Management directive to extend or change the work period'**
  String get hrDetailReasonDirective;

  /// No description provided for @hrDetailReasonPriorPermission.
  ///
  /// In en, this message translates to:
  /// **'Prior permission approved by the field supervisor'**
  String get hrDetailReasonPriorPermission;

  /// No description provided for @hrDetailReasonCorrection.
  ///
  /// In en, this message translates to:
  /// **'Check-in time correction (approved early/late arrival)'**
  String get hrDetailReasonCorrection;

  /// No description provided for @hrDetailReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other (please explain in the admin notes)'**
  String get hrDetailReasonOther;

  /// No description provided for @hrDetailAm.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get hrDetailAm;

  /// No description provided for @hrDetailPm.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get hrDetailPm;

  /// No description provided for @hrDetailNoTimeChange.
  ///
  /// In en, this message translates to:
  /// **'You did not change the check-in or check-out time.'**
  String get hrDetailNoTimeChange;

  /// No description provided for @hrDetailNotesRequiredForOther.
  ///
  /// In en, this message translates to:
  /// **'Please write the admin notes when you choose Other.'**
  String get hrDetailNotesRequiredForOther;

  /// No description provided for @hrDetailSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the change: {error}'**
  String hrDetailSaveError(String error);

  /// No description provided for @hrDetailNoDurationChange.
  ///
  /// In en, this message translates to:
  /// **'No change in duration'**
  String get hrDetailNoDurationChange;

  /// No description provided for @hrDetailEditDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit attendance session time'**
  String get hrDetailEditDialogTitle;

  /// No description provided for @hrDetailBranchPrefix.
  ///
  /// In en, this message translates to:
  /// **'Branch: '**
  String get hrDetailBranchPrefix;

  /// No description provided for @hrDetailSetTimes.
  ///
  /// In en, this message translates to:
  /// **'Set times'**
  String get hrDetailSetTimes;

  /// No description provided for @hrDetailWithoutCheckOut.
  ///
  /// In en, this message translates to:
  /// **'No check-out'**
  String get hrDetailWithoutCheckOut;

  /// No description provided for @hrDetailCheckInTime.
  ///
  /// In en, this message translates to:
  /// **'Check-in time'**
  String get hrDetailCheckInTime;

  /// No description provided for @hrDetailCheckOutTime.
  ///
  /// In en, this message translates to:
  /// **'Check-out time'**
  String get hrDetailCheckOutTime;

  /// No description provided for @hrDetailTapToEdit.
  ///
  /// In en, this message translates to:
  /// **'Tap to edit'**
  String get hrDetailTapToEdit;

  /// No description provided for @hrDetailEnableFromSwitch.
  ///
  /// In en, this message translates to:
  /// **'Turn on with the switch'**
  String get hrDetailEnableFromSwitch;

  /// No description provided for @hrDetailCheckOutBeforeCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Warning: check-out time must be after check-in time!'**
  String get hrDetailCheckOutBeforeCheckIn;

  /// No description provided for @hrDetailNewDuration.
  ///
  /// In en, this message translates to:
  /// **'New duration: '**
  String get hrDetailNewDuration;

  /// No description provided for @hrDetailDiffFromPrevious.
  ///
  /// In en, this message translates to:
  /// **'Difference: {diff} (before: {previous})'**
  String hrDetailDiffFromPrevious(String diff, String previous);

  /// No description provided for @hrDetailReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Admin reason for the change (required for audit):'**
  String get hrDetailReasonLabel;

  /// No description provided for @hrDetailSelectReason.
  ///
  /// In en, this message translates to:
  /// **'Choose the reason for the change'**
  String get hrDetailSelectReason;

  /// No description provided for @hrDetailNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Additional notes (optional):'**
  String get hrDetailNotesLabel;

  /// No description provided for @hrDetailNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Enter any admin details to record in the audit log...'**
  String get hrDetailNotesHint;

  /// No description provided for @hrDetailSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get hrDetailSaving;

  /// No description provided for @hrDetailSaveEdit.
  ///
  /// In en, this message translates to:
  /// **'Save change'**
  String get hrDetailSaveEdit;

  /// No description provided for @hrDetailNoCheckOutRecorded.
  ///
  /// In en, this message translates to:
  /// **'No check-out recorded'**
  String get hrDetailNoCheckOutRecorded;

  /// No description provided for @hrDetailSessionDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance session details'**
  String get hrDetailSessionDetailsTitle;

  /// No description provided for @hrDetailAutoClosedTitle.
  ///
  /// In en, this message translates to:
  /// **'Check-out closed automatically (11.5-hour rule)'**
  String get hrDetailAutoClosedTitle;

  /// No description provided for @hrDetailAutoClosedBody.
  ///
  /// In en, this message translates to:
  /// **'The session was closed automatically when the shift length (11.5 hours) ended without a manual check-out by the delegate.'**
  String get hrDetailAutoClosedBody;

  /// No description provided for @hrDetailAdjustedTitle.
  ///
  /// In en, this message translates to:
  /// **'This session was adjusted by admin'**
  String get hrDetailAdjustedTitle;

  /// No description provided for @hrDetailAdjustedBy.
  ///
  /// In en, this message translates to:
  /// **'By: {name}'**
  String hrDetailAdjustedBy(String name);

  /// No description provided for @hrDetailHrManagement.
  ///
  /// In en, this message translates to:
  /// **'HR management'**
  String get hrDetailHrManagement;

  /// No description provided for @hrDetailAdjustReason.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String hrDetailAdjustReason(String reason);

  /// No description provided for @hrDetailAdjustDate.
  ///
  /// In en, this message translates to:
  /// **'Changed on: {date}'**
  String hrDetailAdjustDate(String date);

  /// No description provided for @hrDetailExactCheckInTime.
  ///
  /// In en, this message translates to:
  /// **'Exact check-in time'**
  String get hrDetailExactCheckInTime;

  /// No description provided for @hrDetailCheckInCoords.
  ///
  /// In en, this message translates to:
  /// **'Check-in coordinates'**
  String get hrDetailCheckInCoords;

  /// No description provided for @hrDetailCheckInDevice.
  ///
  /// In en, this message translates to:
  /// **'Check-in device'**
  String get hrDetailCheckInDevice;

  /// No description provided for @hrDetailExactCheckOutTime.
  ///
  /// In en, this message translates to:
  /// **'Exact check-out time'**
  String get hrDetailExactCheckOutTime;

  /// No description provided for @hrDetailCheckOutCoords.
  ///
  /// In en, this message translates to:
  /// **'Check-out coordinates'**
  String get hrDetailCheckOutCoords;

  /// No description provided for @hrDetailCheckOutDevice.
  ///
  /// In en, this message translates to:
  /// **'Check-out device'**
  String get hrDetailCheckOutDevice;

  /// No description provided for @hrDetailTotalWorkDuration.
  ///
  /// In en, this message translates to:
  /// **'Total work duration'**
  String get hrDetailTotalWorkDuration;

  /// No description provided for @hrDetailDistanceFromBranch.
  ///
  /// In en, this message translates to:
  /// **'Distance from branch'**
  String get hrDetailDistanceFromBranch;

  /// No description provided for @hrDetailDistanceMetersValue.
  ///
  /// In en, this message translates to:
  /// **'{meters} meters ({zone})'**
  String hrDetailDistanceMetersValue(int meters, String zone);

  /// No description provided for @hrDetailInsideGeofence.
  ///
  /// In en, this message translates to:
  /// **'Inside the geofence'**
  String get hrDetailInsideGeofence;

  /// No description provided for @hrDetailOutsideGeofence.
  ///
  /// In en, this message translates to:
  /// **'Outside the geofence'**
  String get hrDetailOutsideGeofence;

  /// No description provided for @hrDetailEditTime.
  ///
  /// In en, this message translates to:
  /// **'Edit time'**
  String get hrDetailEditTime;

  /// No description provided for @hrLeaveBalanceSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Delegates\' annual leave balance'**
  String get hrLeaveBalanceSheetTitle;

  /// No description provided for @hrLeaveBalanceSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Turn the annual leave balance (21 days) on or off for new delegates and probation'**
  String get hrLeaveBalanceSheetSubtitle;

  /// No description provided for @hrLeaveNoDelegates.
  ///
  /// In en, this message translates to:
  /// **'No delegates registered in the company'**
  String get hrLeaveNoDelegates;

  /// No description provided for @hrLeaveAnnualEnabled.
  ///
  /// In en, this message translates to:
  /// **'Annual balance on ({days} days)'**
  String hrLeaveAnnualEnabled(int days);

  /// No description provided for @hrLeaveWeeklyOnly.
  ///
  /// In en, this message translates to:
  /// **'Weekly days off only (probation)'**
  String get hrLeaveWeeklyOnly;

  /// No description provided for @hrLeaveSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the change: {error}'**
  String hrLeaveSaveFailed(String error);

  /// No description provided for @hrLeaveManageBalances.
  ///
  /// In en, this message translates to:
  /// **'Manage balances'**
  String get hrLeaveManageBalances;

  /// No description provided for @hrLeaveManageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Manage delegates\' leaves and balances'**
  String get hrLeaveManageTooltip;

  /// No description provided for @hrLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Leaves'**
  String get hrLeaveTitle;

  /// No description provided for @hrLeaveRecord.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get hrLeaveRecord;

  /// No description provided for @hrLeaveKpiTotal.
  ///
  /// In en, this message translates to:
  /// **'Total requests'**
  String get hrLeaveKpiTotal;

  /// No description provided for @hrLeaveKpiTotalSub.
  ///
  /// In en, this message translates to:
  /// **'Recorded requests'**
  String get hrLeaveKpiTotalSub;

  /// No description provided for @hrLeaveKpiPendingSub.
  ///
  /// In en, this message translates to:
  /// **'Need management action'**
  String get hrLeaveKpiPendingSub;

  /// No description provided for @hrLeaveKpiApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved leaves'**
  String get hrLeaveKpiApproved;

  /// No description provided for @hrLeaveKpiApprovedSub.
  ///
  /// In en, this message translates to:
  /// **'Accepted leaves'**
  String get hrLeaveKpiApprovedSub;

  /// No description provided for @hrLeaveKpiRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected requests'**
  String get hrLeaveKpiRejected;

  /// No description provided for @hrLeaveKpiRejectedSub.
  ///
  /// In en, this message translates to:
  /// **'Leave rejected'**
  String get hrLeaveKpiRejectedSub;

  /// No description provided for @hrLeaveSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name, phone or excuse...'**
  String get hrLeaveSearchHint;

  /// No description provided for @hrLeaveTabPending.
  ///
  /// In en, this message translates to:
  /// **'Pending ({count})'**
  String hrLeaveTabPending(int count);

  /// No description provided for @hrLeaveTabApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved ({count})'**
  String hrLeaveTabApproved(int count);

  /// No description provided for @hrLeaveTabRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected ({count})'**
  String hrLeaveTabRejected(int count);

  /// No description provided for @hrLeaveTabAll.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String hrLeaveTabAll(int count);

  /// No description provided for @hrLeaveRecordLeave.
  ///
  /// In en, this message translates to:
  /// **'Record leave'**
  String get hrLeaveRecordLeave;

  /// No description provided for @hrLeaveNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results match your search'**
  String get hrLeaveNoSearchResults;

  /// No description provided for @hrLeaveEmptyTab.
  ///
  /// In en, this message translates to:
  /// **'No leave requests in this tab'**
  String get hrLeaveEmptyTab;

  /// No description provided for @hrLeaveTimeRange.
  ///
  /// In en, this message translates to:
  /// **'{date} ({from} to {to})'**
  String hrLeaveTimeRange(String date, String from, String to);

  /// No description provided for @hrLeaveDateHours.
  ///
  /// In en, this message translates to:
  /// **'{date} ({hours} h)'**
  String hrLeaveDateHours(String date, String hours);

  /// No description provided for @hrLeaveDateRange.
  ///
  /// In en, this message translates to:
  /// **'{from} to {to}'**
  String hrLeaveDateRange(String from, String to);

  /// No description provided for @hrLeaveStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get hrLeaveStatusApproved;

  /// No description provided for @hrLeaveExcuseAbsence.
  ///
  /// In en, this message translates to:
  /// **'Absence excuse'**
  String get hrLeaveExcuseAbsence;

  /// No description provided for @hrLeaveHours.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String hrLeaveHours(String hours);

  /// No description provided for @hrLeaveDays.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String hrLeaveDays(int days);

  /// No description provided for @hrLeaveReasonLine.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String hrLeaveReasonLine(String reason);

  /// No description provided for @hrLeaveRejectReasonLine.
  ///
  /// In en, this message translates to:
  /// **'Rejection reason: {reason}'**
  String hrLeaveRejectReasonLine(String reason);

  /// No description provided for @hrLeaveViewAttachment.
  ///
  /// In en, this message translates to:
  /// **'View attachment (report / document)'**
  String get hrLeaveViewAttachment;

  /// No description provided for @hrLeaveApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve leave'**
  String get hrLeaveApprove;

  /// No description provided for @hrLeaveCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Record new leave / absence excuse'**
  String get hrLeaveCreateTitle;

  /// No description provided for @hrLeaveDelegateLabel.
  ///
  /// In en, this message translates to:
  /// **'Delegate:'**
  String get hrLeaveDelegateLabel;

  /// No description provided for @hrLeaveTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Request type:'**
  String get hrLeaveTypeLabel;

  /// No description provided for @hrLeavePeriodDays.
  ///
  /// In en, this message translates to:
  /// **'Period (days):'**
  String get hrLeavePeriodDays;

  /// No description provided for @hrLeaveDurationDay.
  ///
  /// In en, this message translates to:
  /// **'Duration: {days} day'**
  String hrLeaveDurationDay(int days);

  /// No description provided for @hrLeaveDurationDays.
  ///
  /// In en, this message translates to:
  /// **'Duration: {days} days'**
  String hrLeaveDurationDays(int days);

  /// No description provided for @hrLeaveFromDate.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get hrLeaveFromDate;

  /// No description provided for @hrLeaveToDate.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get hrLeaveToDate;

  /// No description provided for @hrLeaveReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason:'**
  String get hrLeaveReasonLabel;

  /// No description provided for @hrLeaveReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Write the reason briefly...'**
  String get hrLeaveReasonHint;

  /// No description provided for @hrLeaveRecordedApproved.
  ///
  /// In en, this message translates to:
  /// **'Leave recorded and approved'**
  String get hrLeaveRecordedApproved;

  /// No description provided for @hrLeaveSaveApprove.
  ///
  /// In en, this message translates to:
  /// **'Save and approve'**
  String get hrLeaveSaveApprove;

  /// No description provided for @hrLeaveOverlapBlocked.
  ///
  /// In en, this message translates to:
  /// **'Can\'t approve: an approved {label} already exists for this delegate from {from} to {to}.'**
  String hrLeaveOverlapBlocked(String label, String from, String to);

  /// No description provided for @hrLeaveOverlapTitle.
  ///
  /// In en, this message translates to:
  /// **'Another request covers the same days'**
  String get hrLeaveOverlapTitle;

  /// No description provided for @hrLeaveOverlapPending.
  ///
  /// In en, this message translates to:
  /// **'A pending {label} request exists for this delegate from {from} to {to}. Approve anyway?'**
  String hrLeaveOverlapPending(String label, String from, String to);

  /// No description provided for @hrLeaveApprovedSnack.
  ///
  /// In en, this message translates to:
  /// **'Leave request for \"{name}\" approved'**
  String hrLeaveApprovedSnack(String name);

  /// No description provided for @hrLeaveApproveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t approve the leave: {error}'**
  String hrLeaveApproveFailed(String error);

  /// No description provided for @hrLeaveRejectTitle.
  ///
  /// In en, this message translates to:
  /// **'Reject leave / excuse request'**
  String get hrLeaveRejectTitle;

  /// No description provided for @hrLeaveRejectConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reject the request of \"{name}\"?'**
  String hrLeaveRejectConfirm(String name);

  /// No description provided for @hrLeaveRejectedSnack.
  ///
  /// In en, this message translates to:
  /// **'Leave request of \"{name}\" rejected'**
  String hrLeaveRejectedSnack(String name);

  /// No description provided for @hrLeaveRejectFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reject the request: {error}'**
  String hrLeaveRejectFailed(String error);

  /// No description provided for @hrLeaveAttachmentTitle.
  ///
  /// In en, this message translates to:
  /// **'Request attachment'**
  String get hrLeaveAttachmentTitle;

  /// No description provided for @hrLeaveAttachmentLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the attachment image'**
  String get hrLeaveAttachmentLoadFailed;

  /// No description provided for @hrLeaveAdjNoChange.
  ///
  /// In en, this message translates to:
  /// **'No change'**
  String get hrLeaveAdjNoChange;

  /// No description provided for @hrLeaveAdjDiffHm.
  ///
  /// In en, this message translates to:
  /// **'{sign}{hours}h {minutes}m'**
  String hrLeaveAdjDiffHm(String sign, int hours, int minutes);

  /// No description provided for @hrLeaveAdjDiffH.
  ///
  /// In en, this message translates to:
  /// **'{sign}{hours}h'**
  String hrLeaveAdjDiffH(String sign, int hours);

  /// No description provided for @hrLeaveAdjDiffM.
  ///
  /// In en, this message translates to:
  /// **'{sign}{minutes}m'**
  String hrLeaveAdjDiffM(String sign, int minutes);

  /// No description provided for @hrLeaveAdjErrPermission.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to view the adjustments log.'**
  String get hrLeaveAdjErrPermission;

  /// No description provided for @hrLeaveAdjErrNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your internet connection and try again.'**
  String get hrLeaveAdjErrNetwork;

  /// No description provided for @hrLeaveAdjErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while loading the adjustments log. Please try again.'**
  String get hrLeaveAdjErrGeneric;

  /// No description provided for @hrLeaveAdjNoExport.
  ///
  /// In en, this message translates to:
  /// **'No adjustment records to export'**
  String get hrLeaveAdjNoExport;

  /// No description provided for @hrLeaveAdjCsvFileName.
  ///
  /// In en, this message translates to:
  /// **'attendance_adjustments_log_{date}.csv'**
  String hrLeaveAdjCsvFileName(String date);

  /// No description provided for @hrLeaveAdjCsvTitle.
  ///
  /// In en, this message translates to:
  /// **'Administrative attendance adjustments log'**
  String get hrLeaveAdjCsvTitle;

  /// No description provided for @hrLeaveAdjCsvCompany.
  ///
  /// In en, this message translates to:
  /// **'Company:'**
  String get hrLeaveAdjCsvCompany;

  /// No description provided for @hrLeaveAdjCsvExportDate.
  ///
  /// In en, this message translates to:
  /// **'Export date:'**
  String get hrLeaveAdjCsvExportDate;

  /// No description provided for @hrLeaveAdjCsvTotal.
  ///
  /// In en, this message translates to:
  /// **'Total exported records:'**
  String get hrLeaveAdjCsvTotal;

  /// No description provided for @hrLeaveAdjCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Date,Delegate name,Phone,Branch,Original check-in,Adjusted check-in,Original check-out,Adjusted check-out,Hours difference,Adjustment reason,Notes,Performed by,Adjusted at'**
  String get hrLeaveAdjCsvHeader;

  /// No description provided for @hrLeaveAdjNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Not recorded'**
  String get hrLeaveAdjNotRecorded;

  /// No description provided for @hrLeaveAdjExported.
  ///
  /// In en, this message translates to:
  /// **'{fileName} exported'**
  String hrLeaveAdjExported(String fileName);

  /// No description provided for @hrLeaveAdjTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance adjustments log'**
  String get hrLeaveAdjTitle;

  /// No description provided for @hrLeaveAdjSubtitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Administrative oversight and compliance'**
  String get hrLeaveAdjSubtitleFallback;

  /// No description provided for @hrLeaveAdjLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the adjustments log'**
  String get hrLeaveAdjLoadFailed;

  /// No description provided for @hrLeaveAdjKpiTotal.
  ///
  /// In en, this message translates to:
  /// **'Total adjustments'**
  String get hrLeaveAdjKpiTotal;

  /// No description provided for @hrLeaveAdjKpiTotalValue.
  ///
  /// In en, this message translates to:
  /// **'{count} records'**
  String hrLeaveAdjKpiTotalValue(int count);

  /// No description provided for @hrLeaveAdjKpiTotalSub.
  ///
  /// In en, this message translates to:
  /// **'Recorded in the system'**
  String get hrLeaveAdjKpiTotalSub;

  /// No description provided for @hrLeaveAdjKpiMonth.
  ///
  /// In en, this message translates to:
  /// **'This month\'s adjustments'**
  String get hrLeaveAdjKpiMonth;

  /// No description provided for @hrLeaveAdjKpiMonthValue.
  ///
  /// In en, this message translates to:
  /// **'{count} adjustments'**
  String hrLeaveAdjKpiMonthValue(int count);

  /// No description provided for @hrLeaveAdjKpiToday.
  ///
  /// In en, this message translates to:
  /// **'Today\'s adjustments'**
  String get hrLeaveAdjKpiToday;

  /// No description provided for @hrLeaveAdjKpiTodayValue.
  ///
  /// In en, this message translates to:
  /// **'{count} today'**
  String hrLeaveAdjKpiTodayValue(int count);

  /// No description provided for @hrLeaveAdjKpiDelegates.
  ///
  /// In en, this message translates to:
  /// **'Adjusted delegates'**
  String get hrLeaveAdjKpiDelegates;

  /// No description provided for @hrLeaveAdjKpiDelegatesValue.
  ///
  /// In en, this message translates to:
  /// **'{count} delegates'**
  String hrLeaveAdjKpiDelegatesValue(int count);

  /// No description provided for @hrLeaveAdjKpiDelegatesSub.
  ///
  /// In en, this message translates to:
  /// **'Affected by adjustments'**
  String get hrLeaveAdjKpiDelegatesSub;

  /// No description provided for @hrLeaveAdjPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get hrLeaveAdjPeriodWeek;

  /// No description provided for @hrLeaveAdjPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get hrLeaveAdjPeriodMonth;

  /// No description provided for @hrLeaveAdjSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or phone...'**
  String get hrLeaveAdjSearchHint;

  /// No description provided for @hrLeaveAdjClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get hrLeaveAdjClearSearch;

  /// No description provided for @hrLeaveAdjDelegateChip.
  ///
  /// In en, this message translates to:
  /// **'Delegate: {name}'**
  String hrLeaveAdjDelegateChip(String name);

  /// No description provided for @hrLeaveAdjSelectedDelegate.
  ///
  /// In en, this message translates to:
  /// **'Selected delegate'**
  String get hrLeaveAdjSelectedDelegate;

  /// No description provided for @hrLeaveAdjShowAllDelegates.
  ///
  /// In en, this message translates to:
  /// **'Show all delegates'**
  String get hrLeaveAdjShowAllDelegates;

  /// No description provided for @hrLeaveAdjAllReasons.
  ///
  /// In en, this message translates to:
  /// **'All reasons'**
  String get hrLeaveAdjAllReasons;

  /// No description provided for @hrLeaveAdjFilterByReason.
  ///
  /// In en, this message translates to:
  /// **'Filter by reason'**
  String get hrLeaveAdjFilterByReason;

  /// No description provided for @hrLeaveAdjCount.
  ///
  /// In en, this message translates to:
  /// **'Count: {count}'**
  String hrLeaveAdjCount(int count);

  /// No description provided for @hrLeaveAdjExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV file'**
  String get hrLeaveAdjExportCsv;

  /// No description provided for @hrLeaveAdjColDelegateBranch.
  ///
  /// In en, this message translates to:
  /// **'Delegate & branch'**
  String get hrLeaveAdjColDelegateBranch;

  /// No description provided for @hrLeaveAdjColSessionDate.
  ///
  /// In en, this message translates to:
  /// **'Session date'**
  String get hrLeaveAdjColSessionDate;

  /// No description provided for @hrLeaveAdjCheckInTime.
  ///
  /// In en, this message translates to:
  /// **'Check-in time'**
  String get hrLeaveAdjCheckInTime;

  /// No description provided for @hrLeaveAdjCheckOutTime.
  ///
  /// In en, this message translates to:
  /// **'Check-out time'**
  String get hrLeaveAdjCheckOutTime;

  /// No description provided for @hrLeaveAdjColHoursDiff.
  ///
  /// In en, this message translates to:
  /// **'Hours difference'**
  String get hrLeaveAdjColHoursDiff;

  /// No description provided for @hrLeaveAdjReason.
  ///
  /// In en, this message translates to:
  /// **'Adjustment reason'**
  String get hrLeaveAdjReason;

  /// No description provided for @hrLeaveAdjPerformedBy.
  ///
  /// In en, this message translates to:
  /// **'Performed by'**
  String get hrLeaveAdjPerformedBy;

  /// No description provided for @hrLeaveAdjViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View full adjustment details'**
  String get hrLeaveAdjViewDetails;

  /// No description provided for @hrLeaveAdjNewCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Adjusted check-in'**
  String get hrLeaveAdjNewCheckIn;

  /// No description provided for @hrLeaveAdjNewCheckOut.
  ///
  /// In en, this message translates to:
  /// **'Adjusted check-out'**
  String get hrLeaveAdjNewCheckOut;

  /// No description provided for @hrLeaveAdjEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No administrative adjustments recorded'**
  String get hrLeaveAdjEmptyTitle;

  /// No description provided for @hrLeaveAdjEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'All attendance sessions were recorded automatically with no manual change, or no results match the selected filters.'**
  String get hrLeaveAdjEmptyBody;

  /// No description provided for @hrLeaveAdjDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Administrative adjustment details'**
  String get hrLeaveAdjDetailsTitle;

  /// No description provided for @hrLeaveAdjSessionDate.
  ///
  /// In en, this message translates to:
  /// **'Attendance session date'**
  String get hrLeaveAdjSessionDate;

  /// No description provided for @hrLeaveAdjOrigToNew.
  ///
  /// In en, this message translates to:
  /// **'Original: {original} ➔ New: {updated}'**
  String hrLeaveAdjOrigToNew(String original, String updated);

  /// No description provided for @hrLeaveAdjWorkDiff.
  ///
  /// In en, this message translates to:
  /// **'Work duration difference'**
  String get hrLeaveAdjWorkDiff;

  /// No description provided for @hrLeaveAdjNotes.
  ///
  /// In en, this message translates to:
  /// **'Administrative notes'**
  String get hrLeaveAdjNotes;

  /// No description provided for @hrLeaveAdjRecordedAt.
  ///
  /// In en, this message translates to:
  /// **'Recorded at'**
  String get hrLeaveAdjRecordedAt;

  /// No description provided for @hrPayLoadError.
  ///
  /// In en, this message translates to:
  /// **'Error calculating payroll: {error}'**
  String hrPayLoadError(String error);

  /// No description provided for @hrPayCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Delegate name,Phone number,Job title,Attendance days,Paid leave days,Unpaid leave,Absence days,Actual work hours,Target hours,Base salary (EGP),Hourly rate (EGP),Actual earnings (EGP),Absence/shortfall deduction (EGP),Penalty deductions (EGP),Net payout (EGP)'**
  String get hrPayCsvHeader;

  /// No description provided for @hrPayPositionDelegatePromoter.
  ///
  /// In en, this message translates to:
  /// **'Delegate / Promoter'**
  String get hrPayPositionDelegatePromoter;

  /// No description provided for @hrPayExportShareText.
  ///
  /// In en, this message translates to:
  /// **'Payroll sheet for {company} ({month})'**
  String hrPayExportShareText(String company, String month);

  /// No description provided for @hrPayExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Payroll sheet exported successfully'**
  String get hrPayExportSuccess;

  /// No description provided for @hrPayExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export payroll: {error}'**
  String hrPayExportFailed(String error);

  /// No description provided for @hrPayPolicySaved.
  ///
  /// In en, this message translates to:
  /// **'Payroll policy saved and applied to all delegates'**
  String get hrPayPolicySaved;

  /// No description provided for @hrPayPolicySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save payroll policy: {error}'**
  String hrPayPolicySaveFailed(String error);

  /// No description provided for @hrPayDelegateSalaryUpdated.
  ///
  /// In en, this message translates to:
  /// **'Salary settings updated for {name}'**
  String hrPayDelegateSalaryUpdated(String name);

  /// No description provided for @hrPaySalarySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save salary changes: {error}'**
  String hrPaySalarySaveFailed(String error);

  /// No description provided for @hrPayTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly payroll'**
  String get hrPayTitle;

  /// No description provided for @hrPayPolicyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Company payroll rules and policy'**
  String get hrPayPolicyTooltip;

  /// No description provided for @hrPayExportTooltip.
  ///
  /// In en, this message translates to:
  /// **'Export payroll to Excel'**
  String get hrPayExportTooltip;

  /// No description provided for @hrPayRecalculateTooltip.
  ///
  /// In en, this message translates to:
  /// **'Recalculate and refresh'**
  String get hrPayRecalculateTooltip;

  /// No description provided for @hrPayRulesButton.
  ///
  /// In en, this message translates to:
  /// **'Payroll rules'**
  String get hrPayRulesButton;

  /// No description provided for @hrPayExportExcel.
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get hrPayExportExcel;

  /// No description provided for @hrPayTotalPayroll.
  ///
  /// In en, this message translates to:
  /// **'Total payroll'**
  String get hrPayTotalPayroll;

  /// No description provided for @hrPayWorkedHoursSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m worked'**
  String hrPayWorkedHoursSubtitle(int hours, int minutes);

  /// No description provided for @hrPayPenaltyDeductions.
  ///
  /// In en, this message translates to:
  /// **'Penalty deductions'**
  String get hrPayPenaltyDeductions;

  /// No description provided for @hrPayAbsenceDeductionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Absence deduction: {amount}'**
  String hrPayAbsenceDeductionSubtitle(String amount);

  /// No description provided for @hrPayNetPayable.
  ///
  /// In en, this message translates to:
  /// **'Net payable'**
  String get hrPayNetPayable;

  /// No description provided for @hrPayForDelegatesCount.
  ///
  /// In en, this message translates to:
  /// **'For {count} delegates and promoters'**
  String hrPayForDelegatesCount(int count);

  /// No description provided for @hrPaySearchHintEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or phone...'**
  String get hrPaySearchHintEllipsis;

  /// No description provided for @hrPaySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or phone'**
  String get hrPaySearchHint;

  /// No description provided for @hrPayColLeaves.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get hrPayColLeaves;

  /// No description provided for @hrPayColAbsence.
  ///
  /// In en, this message translates to:
  /// **'Absence'**
  String get hrPayColAbsence;

  /// No description provided for @hrPayColWorkHours.
  ///
  /// In en, this message translates to:
  /// **'Work hours'**
  String get hrPayColWorkHours;

  /// No description provided for @hrPayColBaseHourly.
  ///
  /// In en, this message translates to:
  /// **'Base / hourly'**
  String get hrPayColBaseHourly;

  /// No description provided for @hrPayColEarned.
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get hrPayColEarned;

  /// No description provided for @hrPayColTotalDeductions.
  ///
  /// In en, this message translates to:
  /// **'Total deductions'**
  String get hrPayColTotalDeductions;

  /// No description provided for @hrPayColNetPayout.
  ///
  /// In en, this message translates to:
  /// **'Net payout'**
  String get hrPayColNetPayout;

  /// No description provided for @hrPayColAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get hrPayColAction;

  /// No description provided for @hrPayDaysCount.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String hrPayDaysCount(int count);

  /// No description provided for @hrPayOfTargetHours.
  ///
  /// In en, this message translates to:
  /// **'of {hours}h required'**
  String hrPayOfTargetHours(String hours);

  /// No description provided for @hrPayHourlyRateValue.
  ///
  /// In en, this message translates to:
  /// **'{rate} EGP/h'**
  String hrPayHourlyRateValue(String rate);

  /// No description provided for @hrPayAbsenceShort.
  ///
  /// In en, this message translates to:
  /// **'Absence: {amount}'**
  String hrPayAbsenceShort(String amount);

  /// No description provided for @hrPayPenaltyShort.
  ///
  /// In en, this message translates to:
  /// **' | Penalty: {amount}'**
  String hrPayPenaltyShort(String amount);

  /// No description provided for @hrPayPenaltiesShort.
  ///
  /// In en, this message translates to:
  /// **' | Penalties: {amount}'**
  String hrPayPenaltiesShort(String amount);

  /// No description provided for @hrPayEditDelegateSalaryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit delegate salary and hours'**
  String get hrPayEditDelegateSalaryTooltip;

  /// No description provided for @hrPayColBase.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get hrPayColBase;

  /// No description provided for @hrPayColDeductions.
  ///
  /// In en, this message translates to:
  /// **'Deductions'**
  String get hrPayColDeductions;

  /// No description provided for @hrPayColNet.
  ///
  /// In en, this message translates to:
  /// **'Net'**
  String get hrPayColNet;

  /// No description provided for @hrPayClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get hrPayClearSearch;

  /// No description provided for @hrPayDelegatesCount.
  ///
  /// In en, this message translates to:
  /// **'Delegates'**
  String get hrPayDelegatesCount;

  /// No description provided for @hrPayTotalEarned.
  ///
  /// In en, this message translates to:
  /// **'Total earned'**
  String get hrPayTotalEarned;

  /// No description provided for @hrPayActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get hrPayActions;

  /// No description provided for @hrPayEditSalary.
  ///
  /// In en, this message translates to:
  /// **'Edit salary'**
  String get hrPayEditSalary;

  /// No description provided for @hrPayViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get hrPayViewDetails;

  /// No description provided for @hrPayNoDataForMonth.
  ///
  /// In en, this message translates to:
  /// **'No payroll data for this month.'**
  String get hrPayNoDataForMonth;

  /// No description provided for @hrPayNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results match your search.'**
  String get hrPayNoSearchResults;

  /// No description provided for @hrPayDateMonth.
  ///
  /// In en, this message translates to:
  /// **'Date / month'**
  String get hrPayDateMonth;

  /// No description provided for @hrPayCurrentShort.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get hrPayCurrentShort;

  /// No description provided for @hrPayPickMonthTooltip.
  ///
  /// In en, this message translates to:
  /// **'Tap to pick another month'**
  String get hrPayPickMonthTooltip;

  /// No description provided for @hrPayPolicyTitle.
  ///
  /// In en, this message translates to:
  /// **'Payroll rules and policy'**
  String get hrPayPolicyTitle;

  /// No description provided for @hrPayPolicySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set the company\'s shift and hour rules'**
  String get hrPayPolicySubtitle;

  /// No description provided for @hrPayCalcMethodLabel.
  ///
  /// In en, this message translates to:
  /// **'Payroll calculation method:'**
  String get hrPayCalcMethodLabel;

  /// No description provided for @hrPayModeMonthlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Monthly base salary minus absence and hour shortfall'**
  String get hrPayModeMonthlyLabel;

  /// No description provided for @hrPayModeMonthlyDesc.
  ///
  /// In en, this message translates to:
  /// **'A fixed base salary is set, minus the equivalent of absence hours or the shortfall against each employee\'s set shift hours'**
  String get hrPayModeMonthlyDesc;

  /// No description provided for @hrPayModeHourlyOption.
  ///
  /// In en, this message translates to:
  /// **'Pay by hours worked (work hours × hourly rate)'**
  String get hrPayModeHourlyOption;

  /// No description provided for @hrPayModeHourlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Dynamic pay by hours worked (work hours × hourly rate)'**
  String get hrPayModeHourlyLabel;

  /// No description provided for @hrPayModeHourlyDesc.
  ///
  /// In en, this message translates to:
  /// **'The delegate is paid directly for every hour worked, plus approved official leave'**
  String get hrPayModeHourlyDesc;

  /// No description provided for @hrPayModeMonthlyShort.
  ///
  /// In en, this message translates to:
  /// **'Monthly with deductions'**
  String get hrPayModeMonthlyShort;

  /// No description provided for @hrPayModeHourlyShort.
  ///
  /// In en, this message translates to:
  /// **'By hours worked'**
  String get hrPayModeHourlyShort;

  /// No description provided for @hrPayDailyShiftHours.
  ///
  /// In en, this message translates to:
  /// **'Daily shift hours'**
  String get hrPayDailyShiftHours;

  /// No description provided for @hrPayHoursSuffix.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get hrPayHoursSuffix;

  /// No description provided for @hrPayMonthlyWorkingDays.
  ///
  /// In en, this message translates to:
  /// **'Official working days per month'**
  String get hrPayMonthlyWorkingDays;

  /// No description provided for @hrPayDaysSuffix.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get hrPayDaysSuffix;

  /// No description provided for @hrPayDefaultBaseSalary.
  ///
  /// In en, this message translates to:
  /// **'Default base salary'**
  String get hrPayDefaultBaseSalary;

  /// No description provided for @hrPayCurrencySuffix.
  ///
  /// In en, this message translates to:
  /// **'EGP'**
  String get hrPayCurrencySuffix;

  /// No description provided for @hrPayCustomHourlyRateOptional.
  ///
  /// In en, this message translates to:
  /// **'Custom hourly rate (optional)'**
  String get hrPayCustomHourlyRateOptional;

  /// No description provided for @hrPayPerHourSuffix.
  ///
  /// In en, this message translates to:
  /// **'EGP/h'**
  String get hrPayPerHourSuffix;

  /// No description provided for @hrPayEffectiveHourlyRateLabel.
  ///
  /// In en, this message translates to:
  /// **'Effective hourly rate:'**
  String get hrPayEffectiveHourlyRateLabel;

  /// No description provided for @hrPayRatePerHour.
  ///
  /// In en, this message translates to:
  /// **'{rate} EGP / hour'**
  String hrPayRatePerHour(String rate);

  /// No description provided for @hrPayFullShiftWage.
  ///
  /// In en, this message translates to:
  /// **'Full shift wage ({hours} hours):'**
  String hrPayFullShiftWage(String hours);

  /// No description provided for @hrPayRatePerDay.
  ///
  /// In en, this message translates to:
  /// **'{rate} EGP / day'**
  String hrPayRatePerDay(String rate);

  /// No description provided for @hrPayMonthlyTargetHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Target hours for the month:'**
  String get hrPayMonthlyTargetHoursLabel;

  /// No description provided for @hrPayWorkHoursValue.
  ///
  /// In en, this message translates to:
  /// **'{hours} work hours'**
  String hrPayWorkHoursValue(String hours);

  /// No description provided for @hrPayDelegateSalaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit the delegate\'s salary and shift hours'**
  String get hrPayDelegateSalaryTitle;

  /// No description provided for @hrPayDelegateBaseSalary.
  ///
  /// In en, this message translates to:
  /// **'Delegate base salary'**
  String get hrPayDelegateBaseSalary;

  /// No description provided for @hrPayCustomHourlyRate.
  ///
  /// In en, this message translates to:
  /// **'Custom hourly rate'**
  String get hrPayCustomHourlyRate;

  /// No description provided for @hrPayDelegateModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Calculation method for this delegate:'**
  String get hrPayDelegateModeLabel;

  /// No description provided for @hrPayWeeklyDayOff.
  ///
  /// In en, this message translates to:
  /// **'Weekly day off:'**
  String get hrPayWeeklyDayOff;

  /// No description provided for @hrPayDayOffFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed day'**
  String get hrPayDayOffFixed;

  /// No description provided for @hrPayDayOffFlexible.
  ///
  /// In en, this message translates to:
  /// **'Any day'**
  String get hrPayDayOffFlexible;

  /// No description provided for @hrPayDayOffWeekday.
  ///
  /// In en, this message translates to:
  /// **'Day off'**
  String get hrPayDayOffWeekday;

  /// No description provided for @hrPayDayOffFlexibleHint.
  ///
  /// In en, this message translates to:
  /// **'The first day missed each week is the day off. Any other missed day that week is an absence. The week runs from Saturday to Friday.'**
  String get hrPayDayOffFlexibleHint;

  /// No description provided for @hrPayResultingHourlyRate.
  ///
  /// In en, this message translates to:
  /// **'Resulting hourly rate:'**
  String get hrPayResultingHourlyRate;

  /// No description provided for @hrPayRatePerHourCompact.
  ///
  /// In en, this message translates to:
  /// **'{rate} EGP/hour'**
  String hrPayRatePerHourCompact(String rate);

  /// No description provided for @hrPayClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get hrPayClose;

  /// No description provided for @hrPayCalcRuleSection.
  ///
  /// In en, this message translates to:
  /// **'Calculation rule and shift hours'**
  String get hrPayCalcRuleSection;

  /// No description provided for @hrPayCalcMethodShort.
  ///
  /// In en, this message translates to:
  /// **'Calculation method:'**
  String get hrPayCalcMethodShort;

  /// No description provided for @hrPayDailyShiftHoursColon.
  ///
  /// In en, this message translates to:
  /// **'Daily shift hours:'**
  String get hrPayDailyShiftHoursColon;

  /// No description provided for @hrPayHoursPerDay.
  ///
  /// In en, this message translates to:
  /// **'{hours} hours / day'**
  String hrPayHoursPerDay(String hours);

  /// No description provided for @hrPayMonthlyBaseSalaryColon.
  ///
  /// In en, this message translates to:
  /// **'Monthly base salary:'**
  String get hrPayMonthlyBaseSalaryColon;

  /// No description provided for @hrPayApprovedHourlyRateColon.
  ///
  /// In en, this message translates to:
  /// **'Approved hourly rate:'**
  String get hrPayApprovedHourlyRateColon;

  /// No description provided for @hrPayFullDayWageColon.
  ///
  /// In en, this message translates to:
  /// **'Full working day wage:'**
  String get hrPayFullDayWageColon;

  /// No description provided for @hrPayAttendanceSection.
  ///
  /// In en, this message translates to:
  /// **'Attendance and work hours this month'**
  String get hrPayAttendanceSection;

  /// No description provided for @hrPayElapsedWorkingDays.
  ///
  /// In en, this message translates to:
  /// **'Working days elapsed this month:'**
  String get hrPayElapsedWorkingDays;

  /// No description provided for @hrPayActualAttendanceDays.
  ///
  /// In en, this message translates to:
  /// **'Actual attendance days:'**
  String get hrPayActualAttendanceDays;

  /// No description provided for @hrPayPaidLeaveColon.
  ///
  /// In en, this message translates to:
  /// **'Approved leave (paid):'**
  String get hrPayPaidLeaveColon;

  /// No description provided for @hrPayDaysWithAmount.
  ///
  /// In en, this message translates to:
  /// **'{days} days ({amount} EGP)'**
  String hrPayDaysWithAmount(int days, String amount);

  /// No description provided for @hrPayUnpaidLeaveColon.
  ///
  /// In en, this message translates to:
  /// **'Unpaid leave (sick / emergency / unpaid):'**
  String get hrPayUnpaidLeaveColon;

  /// No description provided for @hrPayAbsenceDaysColon.
  ///
  /// In en, this message translates to:
  /// **'Absence days:'**
  String get hrPayAbsenceDaysColon;

  /// No description provided for @hrPayPayableDaysColon.
  ///
  /// In en, this message translates to:
  /// **'Payable days:'**
  String get hrPayPayableDaysColon;

  /// No description provided for @hrPayTotalWorkHoursColon.
  ///
  /// In en, this message translates to:
  /// **'Total actual work hours:'**
  String get hrPayTotalWorkHoursColon;

  /// No description provided for @hrPayHoursWithAmount.
  ///
  /// In en, this message translates to:
  /// **'{hours} ({amount} EGP)'**
  String hrPayHoursWithAmount(String hours, String amount);

  /// No description provided for @hrPayAbsenceDeductionDetail.
  ///
  /// In en, this message translates to:
  /// **'Deduction for absence days{unpaidPart} ({days} days × {rate} EGP): {amount}'**
  String hrPayAbsenceDeductionDetail(
    String unpaidPart,
    int days,
    String rate,
    String amount,
  );

  /// No description provided for @hrPayAndUnpaidLeave.
  ///
  /// In en, this message translates to:
  /// **' and unpaid leave'**
  String get hrPayAndUnpaidLeave;

  /// No description provided for @hrPayPenaltiesSection.
  ///
  /// In en, this message translates to:
  /// **'Penalties and deductions ({count})'**
  String hrPayPenaltiesSection(int count);

  /// No description provided for @hrPayNoPenalties.
  ///
  /// In en, this message translates to:
  /// **'No penalties recorded for this delegate this month'**
  String get hrPayNoPenalties;

  /// No description provided for @hrPayPenaltyFallback.
  ///
  /// In en, this message translates to:
  /// **'Penalty'**
  String get hrPayPenaltyFallback;

  /// No description provided for @hrPayPayableForDays.
  ///
  /// In en, this message translates to:
  /// **'Payable for {days} working days (after deductions and penalties)'**
  String hrPayPayableForDays(int days);

  /// No description provided for @hrPayHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String hrPayHoursMinutes(int hours, int minutes);

  /// No description provided for @hrShellOverviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s attendance and chains'**
  String get hrShellOverviewSubtitle;

  /// No description provided for @hrShellProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Account details'**
  String get hrShellProfileSubtitle;

  /// No description provided for @hrShellSubscriptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate subscription and approval requests'**
  String get hrShellSubscriptionsTitle;

  /// No description provided for @hrShellSubscriptionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approve delegate sign-ups and subscriptions'**
  String get hrShellSubscriptionsSubtitle;

  /// No description provided for @hrShellSectionStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff and subscriptions'**
  String get hrShellSectionStaff;

  /// No description provided for @hrShellRenewalTitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate renewal'**
  String get hrShellRenewalTitle;

  /// No description provided for @hrShellRenewalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Renew company delegate subscriptions'**
  String get hrShellRenewalSubtitle;

  /// No description provided for @hrShellAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance log'**
  String get hrShellAttendanceTitle;

  /// No description provided for @hrShellAttendanceWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get hrShellAttendanceWebTitle;

  /// No description provided for @hrShellAttendanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track company delegates\' check-ins and check-outs'**
  String get hrShellAttendanceSubtitle;

  /// No description provided for @hrShellSectionField.
  ///
  /// In en, this message translates to:
  /// **'Attendance and field'**
  String get hrShellSectionField;

  /// No description provided for @hrShellDelegatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Company delegates'**
  String get hrShellDelegatesTitle;

  /// No description provided for @hrShellDelegatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Company delegate directory'**
  String get hrShellDelegatesSubtitle;

  /// No description provided for @hrShellLiveMap.
  ///
  /// In en, this message translates to:
  /// **'Live map'**
  String get hrShellLiveMap;

  /// No description provided for @hrShellTrackingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Real-time field locations'**
  String get hrShellTrackingSubtitle;

  /// No description provided for @hrShellPhotosTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos and field visits'**
  String get hrShellPhotosTitle;

  /// No description provided for @hrShellPhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Visit photos and photo permissions'**
  String get hrShellPhotosSubtitle;

  /// No description provided for @hrShellAdjustmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance edits log'**
  String get hrShellAdjustmentsTitle;

  /// No description provided for @hrShellAdjustmentsWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance edits'**
  String get hrShellAdjustmentsWebTitle;

  /// No description provided for @hrShellAdjustmentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manual edits to check-ins'**
  String get hrShellAdjustmentsSubtitle;

  /// No description provided for @hrShellLeavesTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave and excuse requests'**
  String get hrShellLeavesTitle;

  /// No description provided for @hrShellLeavesWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave requests'**
  String get hrShellLeavesWebTitle;

  /// No description provided for @hrShellLeavesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approve leaves and excuses'**
  String get hrShellLeavesSubtitle;

  /// No description provided for @hrShellSectionRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests and finance'**
  String get hrShellSectionRequests;

  /// No description provided for @hrShellPayrollTitle.
  ///
  /// In en, this message translates to:
  /// **'Payroll and commissions'**
  String get hrShellPayrollTitle;

  /// No description provided for @hrShellPayrollWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Payroll'**
  String get hrShellPayrollWebTitle;

  /// No description provided for @hrShellPayrollSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Payslips and allowances'**
  String get hrShellPayrollSubtitle;

  /// No description provided for @hrShellFraudTitle.
  ///
  /// In en, this message translates to:
  /// **'Security audit and anti-fraud'**
  String get hrShellFraudTitle;

  /// No description provided for @hrShellFraudWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Security audit'**
  String get hrShellFraudWebTitle;

  /// No description provided for @hrShellFraudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Location and device tampering attempts'**
  String get hrShellFraudSubtitle;

  /// No description provided for @hrShellSectionControl.
  ///
  /// In en, this message translates to:
  /// **'Oversight and tools'**
  String get hrShellSectionControl;

  /// No description provided for @hrShellDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Device unlink and link requests'**
  String get hrShellDevicesTitle;

  /// No description provided for @hrShellDevicesWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Device unlinks'**
  String get hrShellDevicesWebTitle;

  /// No description provided for @hrShellDevicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate phone change requests'**
  String get hrShellDevicesSubtitle;

  /// No description provided for @hrShellBranchReportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Branch location reports'**
  String get hrShellBranchReportsTitle;

  /// No description provided for @hrShellBranchReportsWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Branch locations'**
  String get hrShellBranchReportsWebTitle;

  /// No description provided for @hrShellBranchReportsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate reports of a wrong branch location'**
  String get hrShellBranchReportsSubtitle;

  /// No description provided for @hrShellTasksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Delegate tasks and follow-up'**
  String get hrShellTasksSubtitle;

  /// No description provided for @hrShellPenaltyCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Penalty and sanction rules'**
  String get hrShellPenaltyCatalogTitle;

  /// No description provided for @hrShellPenaltyCatalogWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Penalty rules'**
  String get hrShellPenaltyCatalogWebTitle;

  /// No description provided for @hrShellPenaltyCatalogSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approved sanctions list'**
  String get hrShellPenaltyCatalogSubtitle;

  /// No description provided for @hrShellPenaltiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Penalties and violations'**
  String get hrShellPenaltiesTitle;

  /// No description provided for @hrShellPenaltiesWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Penalties'**
  String get hrShellPenaltiesWebTitle;

  /// No description provided for @hrShellPenaltiesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Issue and track penalties'**
  String get hrShellPenaltiesSubtitle;

  /// No description provided for @hrShellSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Account settings'**
  String get hrShellSettingsSubtitle;

  /// No description provided for @hrShellPortalTitle.
  ///
  /// In en, this message translates to:
  /// **'HR Portal'**
  String get hrShellPortalTitle;

  /// No description provided for @hrShellNavMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get hrShellNavMap;

  /// No description provided for @hrShellNavRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get hrShellNavRequests;

  /// No description provided for @hrShellNavMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get hrShellNavMore;

  /// No description provided for @hrShellRefreshData.
  ///
  /// In en, this message translates to:
  /// **'Refresh data'**
  String get hrShellRefreshData;

  /// No description provided for @hrShellTopAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance dashboard'**
  String get hrShellTopAttendanceTitle;

  /// No description provided for @hrShellTopTrackingTitle.
  ///
  /// In en, this message translates to:
  /// **'Live map and tracking'**
  String get hrShellTopTrackingTitle;

  /// No description provided for @hrShellTopDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Device unlink requests'**
  String get hrShellTopDevicesTitle;

  /// No description provided for @hrShellTopLeavesTitle.
  ///
  /// In en, this message translates to:
  /// **'Leaves and permissions'**
  String get hrShellTopLeavesTitle;

  /// No description provided for @hrShellTopPayrollTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly payroll'**
  String get hrShellTopPayrollTitle;

  /// No description provided for @hrShellTopFraudTitle.
  ///
  /// In en, this message translates to:
  /// **'Oversight and anti-fraud'**
  String get hrShellTopFraudTitle;

  /// No description provided for @hrShellTopPhotosTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos and field coverage'**
  String get hrShellTopPhotosTitle;

  /// No description provided for @hrShellTopDelegatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Company staff and delegate directory'**
  String get hrShellTopDelegatesTitle;

  /// No description provided for @hrShellTopAttendanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Live, automated attendance tracking for {company} delegates'**
  String hrShellTopAttendanceSubtitle(String company);

  /// No description provided for @hrShellTopTrackingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Real-time field locations and visit routes'**
  String get hrShellTopTrackingSubtitle;

  /// No description provided for @hrShellTopDevicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Review smart device unlink and link requests to keep accounts secure'**
  String get hrShellTopDevicesSubtitle;

  /// No description provided for @hrShellTopLeavesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage and approve excuses, leaves and field absences'**
  String get hrShellTopLeavesSubtitle;

  /// No description provided for @hrShellTopPayrollSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Calculate and review monthly hours and payroll'**
  String get hrShellTopPayrollSubtitle;

  /// No description provided for @hrShellTopFraudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Audit geo check-ins and VPN or Mock GPS use'**
  String get hrShellTopFraudSubtitle;

  /// No description provided for @hrShellTopPhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Archive and audit of visit photos, shelves and photo permissions'**
  String get hrShellTopPhotosSubtitle;

  /// No description provided for @hrShellTopDelegatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{company} delegates and promoters registered in the system'**
  String hrShellTopDelegatesSubtitle(String company);

  /// No description provided for @hrShellTopAdjustmentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Archive and audit of all admin edits to attendance times and working hours'**
  String get hrShellTopAdjustmentsSubtitle;

  /// No description provided for @hrShellLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get hrShellLive;

  /// No description provided for @hrShellLightMode.
  ///
  /// In en, this message translates to:
  /// **'Light mode'**
  String get hrShellLightMode;

  /// No description provided for @hrShellDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get hrShellDarkMode;

  /// No description provided for @hrShellSideSectionOperations.
  ///
  /// In en, this message translates to:
  /// **'Operations and field'**
  String get hrShellSideSectionOperations;

  /// No description provided for @hrShellSidePhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos and field'**
  String get hrShellSidePhotos;

  /// No description provided for @hrShellSideSectionStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff management'**
  String get hrShellSideSectionStaff;

  /// No description provided for @hrShellSideDevices.
  ///
  /// In en, this message translates to:
  /// **'Device unlink requests'**
  String get hrShellSideDevices;

  /// No description provided for @hrShellSideSectionFinance.
  ///
  /// In en, this message translates to:
  /// **'Finance and requests'**
  String get hrShellSideSectionFinance;

  /// No description provided for @hrShellSideLeaves.
  ///
  /// In en, this message translates to:
  /// **'Leaves and excuses'**
  String get hrShellSideLeaves;

  /// No description provided for @hrShellSidePayroll.
  ///
  /// In en, this message translates to:
  /// **'Payroll runs'**
  String get hrShellSidePayroll;

  /// No description provided for @hrShellSideSectionCompliance.
  ///
  /// In en, this message translates to:
  /// **'Oversight and compliance'**
  String get hrShellSideSectionCompliance;

  /// No description provided for @hrShellSideFraud.
  ///
  /// In en, this message translates to:
  /// **'Fraud log'**
  String get hrShellSideFraud;

  /// No description provided for @hrShellCollapseSidebar.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get hrShellCollapseSidebar;

  /// No description provided for @hrShellExpandSidebar.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar'**
  String get hrShellExpandSidebar;

  /// No description provided for @hrShellHrOfficer.
  ///
  /// In en, this message translates to:
  /// **'HR officer'**
  String get hrShellHrOfficer;

  /// No description provided for @hrShellMoreTitle.
  ///
  /// In en, this message translates to:
  /// **'More sections and services'**
  String get hrShellMoreTitle;

  /// No description provided for @hrShellMoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a section to continue and manage operations'**
  String get hrShellMoreSubtitle;

  /// No description provided for @hrShellMorePayrollSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly statements, allowances, advances and bonuses'**
  String get hrShellMorePayrollSubtitle;

  /// No description provided for @hrShellMoreDevicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approve and review delegates\' locked phone change requests'**
  String get hrShellMoreDevicesSubtitle;

  /// No description provided for @hrShellMoreFraudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Detect location spoofing, root and emulator attempts'**
  String get hrShellMoreFraudSubtitle;

  /// No description provided for @hrShellMorePhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Gallery of attendance and visit proof photos and branch records'**
  String get hrShellMorePhotosSubtitle;

  /// No description provided for @hrShellMoreAdjustmentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Review and audit approved manual edits to check-ins'**
  String get hrShellMoreAdjustmentsSubtitle;

  /// No description provided for @hrShellCloseNamed.
  ///
  /// In en, this message translates to:
  /// **'Close {title}'**
  String hrShellCloseNamed(String title);

  /// No description provided for @hrShellTimeAm.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get hrShellTimeAm;

  /// No description provided for @hrShellTimePm.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get hrShellTimePm;

  /// No description provided for @hrShellTodayAttendance.
  ///
  /// In en, this message translates to:
  /// **'Today\'s attendance'**
  String get hrShellTodayAttendance;

  /// No description provided for @hrShellFullAttendanceLog.
  ///
  /// In en, this message translates to:
  /// **'Full attendance log'**
  String get hrShellFullAttendanceLog;

  /// No description provided for @hrShellAttended.
  ///
  /// In en, this message translates to:
  /// **'Checked in'**
  String get hrShellAttended;

  /// No description provided for @hrShellOfTotal.
  ///
  /// In en, this message translates to:
  /// **'of {total}'**
  String hrShellOfTotal(int total);

  /// No description provided for @hrShellNotCheckedInYet.
  ///
  /// In en, this message translates to:
  /// **'Not checked in yet'**
  String get hrShellNotCheckedInYet;

  /// No description provided for @hrShellAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get hrShellAbsent;

  /// No description provided for @hrShellStillCheckedIn.
  ///
  /// In en, this message translates to:
  /// **'Not checked out yet'**
  String get hrShellStillCheckedIn;

  /// No description provided for @hrShellCheckedOut.
  ///
  /// In en, this message translates to:
  /// **'Checked out'**
  String get hrShellCheckedOut;

  /// No description provided for @hrShellFilterByChain.
  ///
  /// In en, this message translates to:
  /// **'Filter by chain'**
  String get hrShellFilterByChain;

  /// No description provided for @hrShellSearchNameOrCode.
  ///
  /// In en, this message translates to:
  /// **'Search by name or code'**
  String get hrShellSearchNameOrCode;

  /// No description provided for @hrShellClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get hrShellClearSearch;

  /// No description provided for @hrShellChainAndBranch.
  ///
  /// In en, this message translates to:
  /// **'Chain and branch'**
  String get hrShellChainAndBranch;

  /// No description provided for @hrShellPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get hrShellPreviousPage;

  /// No description provided for @hrShellNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get hrShellNextPage;

  /// No description provided for @hrShellPageRange.
  ///
  /// In en, this message translates to:
  /// **'{start}–{end} of {total}'**
  String hrShellPageRange(int start, int end, int total);

  /// No description provided for @hrShellShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get hrShellShowLess;

  /// No description provided for @hrShellShowAllPresent.
  ///
  /// In en, this message translates to:
  /// **'Show all checked in ({count})'**
  String hrShellShowAllPresent(int count);

  /// No description provided for @hrShellNoCheckInsToday.
  ///
  /// In en, this message translates to:
  /// **'No one has checked in today yet'**
  String get hrShellNoCheckInsToday;

  /// No description provided for @hrShellViewDelegates.
  ///
  /// In en, this message translates to:
  /// **'View delegates'**
  String get hrShellViewDelegates;

  /// No description provided for @hrShellTodayAttendanceLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load today\'s attendance'**
  String get hrShellTodayAttendanceLoadFailed;

  /// No description provided for @hrShellErrorCode.
  ///
  /// In en, this message translates to:
  /// **'Error code: {code}'**
  String hrShellErrorCode(String code);

  /// No description provided for @hrShellNoFilterMatches.
  ///
  /// In en, this message translates to:
  /// **'No results match the filter or search'**
  String get hrShellNoFilterMatches;

  /// No description provided for @hrShellChainsTitle.
  ///
  /// In en, this message translates to:
  /// **'Your delegates\' chains'**
  String get hrShellChainsTitle;

  /// No description provided for @hrShellAddChain.
  ///
  /// In en, this message translates to:
  /// **'Add chain'**
  String get hrShellAddChain;

  /// No description provided for @hrShellPendingRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests under review ({count})'**
  String hrShellPendingRequests(int count);

  /// No description provided for @hrShellMoreRequests.
  ///
  /// In en, this message translates to:
  /// **'+{count} more requests'**
  String hrShellMoreRequests(int count);

  /// No description provided for @hrShellNoChainsYet.
  ///
  /// In en, this message translates to:
  /// **'No chains linked to your delegates yet'**
  String get hrShellNoChainsYet;

  /// No description provided for @hrShellAddFirstChain.
  ///
  /// In en, this message translates to:
  /// **'Add your first chain'**
  String get hrShellAddFirstChain;

  /// No description provided for @hrShellExclusiveBadge.
  ///
  /// In en, this message translates to:
  /// **'Exclusive for companies'**
  String get hrShellExclusiveBadge;

  /// TAS-939: date = SubscriptionCycleHelper.freePromotionLastDayShort
  ///
  /// In en, this message translates to:
  /// **'Free until {date}'**
  String hrShellExclusiveFreeUntil(String date);

  /// No description provided for @hrShellExclusiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Track your delegates across all chains from one place'**
  String get hrShellExclusiveTitle;

  /// TAS-939: date = SubscriptionCycleHelper.freePromotionLastDayShort
  ///
  /// In en, this message translates to:
  /// **'You can now add delegates to other chains and organizations and track their check-ins, check-outs and photo uploads completely free until {date}, with no subscription fees.'**
  String hrShellExclusiveBodyFree(String date);

  /// No description provided for @hrShellExclusiveBody.
  ///
  /// In en, this message translates to:
  /// **'Your company can now add and track attendance of its delegates at branches of retail chains and other organizations, with unified, real-time field discipline reports.'**
  String get hrShellExclusiveBody;

  /// No description provided for @hrShellHowToLink.
  ///
  /// In en, this message translates to:
  /// **'How linking works'**
  String get hrShellHowToLink;

  /// No description provided for @hrShellDutiesGuide.
  ///
  /// In en, this message translates to:
  /// **'Tasks and responsibilities guide'**
  String get hrShellDutiesGuide;

  /// No description provided for @hrShellChainRequestSent.
  ///
  /// In en, this message translates to:
  /// **'Request sent to add {count} chains to the company. Once approved, their branches appear for all active, paid delegates.'**
  String hrShellChainRequestSent(int count);

  /// No description provided for @hrShellAbsentToday.
  ///
  /// In en, this message translates to:
  /// **'Absent today ({count})'**
  String hrShellAbsentToday(int count);

  /// No description provided for @hrShellCloseNotifications.
  ///
  /// In en, this message translates to:
  /// **'Close notifications'**
  String get hrShellCloseNotifications;

  /// No description provided for @hrShellNoUnreadNotifications.
  ///
  /// In en, this message translates to:
  /// **'No unread notifications'**
  String get hrShellNoUnreadNotifications;

  /// No description provided for @hrShellShowOlder.
  ///
  /// In en, this message translates to:
  /// **'Show older'**
  String get hrShellShowOlder;

  /// No description provided for @hrShellUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get hrShellUnread;

  /// No description provided for @hrShellOlder.
  ///
  /// In en, this message translates to:
  /// **'Older'**
  String get hrShellOlder;

  /// No description provided for @hrShellMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String hrShellMinutesAgo(int count);

  /// No description provided for @hrShellHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String hrShellHoursAgo(int count);

  /// No description provided for @hrTabsNationalIdCopied.
  ///
  /// In en, this message translates to:
  /// **'National ID copied'**
  String get hrTabsNationalIdCopied;

  /// No description provided for @hrTabsPhoneCopied.
  ///
  /// In en, this message translates to:
  /// **'Phone number copied'**
  String get hrTabsPhoneCopied;

  /// No description provided for @hrTabsLinkedToChains.
  ///
  /// In en, this message translates to:
  /// **'Linked to {count} chains'**
  String hrTabsLinkedToChains(int count);

  /// No description provided for @hrTabsChainsList.
  ///
  /// In en, this message translates to:
  /// **'Chains: {names}'**
  String hrTabsChainsList(String names);

  /// No description provided for @hrTabsListSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get hrTabsListSeparator;

  /// No description provided for @hrTabsDelegateActions.
  ///
  /// In en, this message translates to:
  /// **'Delegate actions'**
  String get hrTabsDelegateActions;

  /// No description provided for @hrTabsViewProfile.
  ///
  /// In en, this message translates to:
  /// **'View profile'**
  String get hrTabsViewProfile;

  /// No description provided for @hrTabsAttendanceLog.
  ///
  /// In en, this message translates to:
  /// **'Check-in & check-out log'**
  String get hrTabsAttendanceLog;

  /// No description provided for @hrTabsLeaveSystemAnnual.
  ///
  /// In en, this message translates to:
  /// **'Leave system: Annual'**
  String get hrTabsLeaveSystemAnnual;

  /// No description provided for @hrTabsLeaveSystemWeekly.
  ///
  /// In en, this message translates to:
  /// **'Leave system: Weekly'**
  String get hrTabsLeaveSystemWeekly;

  /// No description provided for @hrTabsManageLeaveSystem.
  ///
  /// In en, this message translates to:
  /// **'Manage leave system'**
  String get hrTabsManageLeaveSystem;

  /// No description provided for @hrTabsAnnualLeaveEnabledQuota.
  ///
  /// In en, this message translates to:
  /// **'Annual leave balance enabled ({quota} days)'**
  String hrTabsAnnualLeaveEnabledQuota(int quota);

  /// No description provided for @hrTabsWeeklyLeaveOnly.
  ///
  /// In en, this message translates to:
  /// **'Weekly leave only'**
  String get hrTabsWeeklyLeaveOnly;

  /// No description provided for @hrTabsAnnualLeaveNote.
  ///
  /// In en, this message translates to:
  /// **'The delegate is permanent and can apply for regular leave deducted from their annual balance.'**
  String get hrTabsAnnualLeaveNote;

  /// No description provided for @hrTabsWeeklyLeaveNote.
  ///
  /// In en, this message translates to:
  /// **'The delegate is new or on probation and gets regular weekly leave only (one day a week, 4 days a month). The 21-day annual balance is not shown.'**
  String get hrTabsWeeklyLeaveNote;

  /// No description provided for @hrTabsEnableAnnualLeave.
  ///
  /// In en, this message translates to:
  /// **'Enable annual leave'**
  String get hrTabsEnableAnnualLeave;

  /// No description provided for @hrTabsAnnualLeaveSubtitleOn.
  ///
  /// In en, this message translates to:
  /// **'Annual leave balance and regular requests available'**
  String get hrTabsAnnualLeaveSubtitleOn;

  /// No description provided for @hrTabsAnnualLeaveSubtitleOff.
  ///
  /// In en, this message translates to:
  /// **'Limit the delegate to weekly leave only'**
  String get hrTabsAnnualLeaveSubtitleOff;

  /// No description provided for @hrTabsAnnualLeaveQuotaLabel.
  ///
  /// In en, this message translates to:
  /// **'Total annual leave balance (days):'**
  String get hrTabsAnnualLeaveQuotaLabel;

  /// No description provided for @hrTabsDaysSuffix.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get hrTabsDaysSuffix;

  /// No description provided for @hrTabsSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get hrTabsSaving;

  /// No description provided for @hrTabsSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get hrTabsSaveChanges;

  /// No description provided for @hrTabsAnnualLeaveEnabledSnack.
  ///
  /// In en, this message translates to:
  /// **'Annual leave balance enabled for the delegate ({quota} days)'**
  String hrTabsAnnualLeaveEnabledSnack(int quota);

  /// No description provided for @hrTabsWeeklyLeaveSetSnack.
  ///
  /// In en, this message translates to:
  /// **'The delegate is now on weekly leave only'**
  String get hrTabsWeeklyLeaveSetSnack;

  /// No description provided for @hrTabsSaveSettingsError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the settings: {error}'**
  String hrTabsSaveSettingsError(String error);

  /// No description provided for @hrTabsSearchHintLong.
  ///
  /// In en, this message translates to:
  /// **'Search by name, phone number or national ID...'**
  String get hrTabsSearchHintLong;

  /// No description provided for @hrTabsAllDelegatesCount.
  ///
  /// In en, this message translates to:
  /// **'All Delegates ({count})'**
  String hrTabsAllDelegatesCount(int count);

  /// No description provided for @hrTabsActiveCount.
  ///
  /// In en, this message translates to:
  /// **'Active ({count})'**
  String hrTabsActiveCount(int count);

  /// No description provided for @hrTabsSuspendedCount.
  ///
  /// In en, this message translates to:
  /// **'Suspended ({count})'**
  String hrTabsSuspendedCount(int count);

  /// No description provided for @hrTabsSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get hrTabsSuspended;

  /// No description provided for @hrTabsTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get hrTabsTable;

  /// No description provided for @hrTabsCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get hrTabsCards;

  /// No description provided for @hrTabsRefreshList.
  ///
  /// In en, this message translates to:
  /// **'Refresh list'**
  String get hrTabsRefreshList;

  /// No description provided for @hrTabsNoDelegatesMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No registered delegates match the search'**
  String get hrTabsNoDelegatesMatchSearch;

  /// No description provided for @hrTabsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name, phone number or national ID'**
  String get hrTabsSearchHint;

  /// No description provided for @hrTabsClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get hrTabsClearSearch;

  /// No description provided for @hrTabsNoDelegates.
  ///
  /// In en, this message translates to:
  /// **'No delegates'**
  String get hrTabsNoDelegates;

  /// No description provided for @hrTabsNoDelegatesMessage.
  ///
  /// In en, this message translates to:
  /// **'Delegates will appear here once they are added.'**
  String get hrTabsNoDelegatesMessage;

  /// No description provided for @hrTabsNoDelegatesMatchFilter.
  ///
  /// In en, this message translates to:
  /// **'No delegates match the current search or filter.'**
  String get hrTabsNoDelegatesMatchFilter;

  /// No description provided for @hrTabsClearSearchAndFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear search and filter'**
  String get hrTabsClearSearchAndFilter;

  /// No description provided for @hrTabsColDelegatePromoter.
  ///
  /// In en, this message translates to:
  /// **'Delegate / Promoter'**
  String get hrTabsColDelegatePromoter;

  /// No description provided for @hrTabsColNationalIdPhone.
  ///
  /// In en, this message translates to:
  /// **'National ID / Phone'**
  String get hrTabsColNationalIdPhone;

  /// No description provided for @hrTabsColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get hrTabsColStatus;

  /// No description provided for @hrTabsColActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get hrTabsColActions;

  /// No description provided for @hrTabsAnnualQuotaChip.
  ///
  /// In en, this message translates to:
  /// **'Annual ({quota} days)'**
  String hrTabsAnnualQuotaChip(int quota);

  /// No description provided for @hrTabsWeeklyOnly.
  ///
  /// In en, this message translates to:
  /// **'Weekly only'**
  String get hrTabsWeeklyOnly;

  /// No description provided for @hrTabsColCityGovernorate.
  ///
  /// In en, this message translates to:
  /// **'City / Governorate'**
  String get hrTabsColCityGovernorate;

  /// No description provided for @hrTabsColActionsProfile.
  ///
  /// In en, this message translates to:
  /// **'Actions & profile'**
  String get hrTabsColActionsProfile;

  /// No description provided for @hrTabsDelegatePromoter.
  ///
  /// In en, this message translates to:
  /// **'Delegate / Promoter'**
  String get hrTabsDelegatePromoter;

  /// No description provided for @hrTabsCopyNationalId.
  ///
  /// In en, this message translates to:
  /// **'Copy national ID'**
  String get hrTabsCopyNationalId;

  /// No description provided for @hrTabsCopyPhone.
  ///
  /// In en, this message translates to:
  /// **'Copy phone number'**
  String get hrTabsCopyPhone;

  /// No description provided for @hrTabsAnnualQuotaShort.
  ///
  /// In en, this message translates to:
  /// **'Annual ({quota} days)'**
  String hrTabsAnnualQuotaShort(int quota);

  /// No description provided for @hrTabsWeeklyOnlyTrial.
  ///
  /// In en, this message translates to:
  /// **'Weekly only (probation)'**
  String get hrTabsWeeklyOnlyTrial;

  /// No description provided for @hrTabsCallPhone.
  ///
  /// In en, this message translates to:
  /// **'Call ({phone})'**
  String hrTabsCallPhone(String phone);

  /// No description provided for @hrTabsWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Message on WhatsApp ({phone})'**
  String hrTabsWhatsApp(String phone);

  /// No description provided for @hrTabsAnnualLeaveOnTooltip.
  ///
  /// In en, this message translates to:
  /// **'Annual leave: enabled ({quota} days) - tap to edit'**
  String hrTabsAnnualLeaveOnTooltip(int quota);

  /// No description provided for @hrTabsAnnualLeaveOffTooltip.
  ///
  /// In en, this message translates to:
  /// **'Annual leave: not enabled (weekly only) - tap to enable'**
  String get hrTabsAnnualLeaveOffTooltip;

  /// No description provided for @hrTabsAnnual.
  ///
  /// In en, this message translates to:
  /// **'Annual'**
  String get hrTabsAnnual;

  /// No description provided for @hrTabsWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get hrTabsWeekly;

  /// No description provided for @hrTabsProfileAndDocuments.
  ///
  /// In en, this message translates to:
  /// **'Profile and official documents'**
  String get hrTabsProfileAndDocuments;

  /// No description provided for @hrTabsProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get hrTabsProfile;

  /// No description provided for @hrTabsFieldPhotosAndVisits.
  ///
  /// In en, this message translates to:
  /// **'Field Photos & Visits'**
  String get hrTabsFieldPhotosAndVisits;

  /// No description provided for @hrTabsRefreshData.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get hrTabsRefreshData;

  /// No description provided for @hrTabsPhotoPermissionExists.
  ///
  /// In en, this message translates to:
  /// **'This company already has an active or pending photo permission. You cannot submit a new request until the current permission ends.'**
  String get hrTabsPhotoPermissionExists;

  /// No description provided for @hrTabsRequestPhotoPermission.
  ///
  /// In en, this message translates to:
  /// **'Request photo permission'**
  String get hrTabsRequestPhotoPermission;

  /// No description provided for @hrTabsConfirmDeletePhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete this photo?'**
  String get hrTabsConfirmDeletePhoto;

  /// No description provided for @hrTabsDeletePhotoBody.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this photo sent by delegate \"{delegate}\" at branch \"{branch}\"?\n\nThe photo will be permanently deleted from the database and storage.'**
  String hrTabsDeletePhotoBody(String delegate, String branch);

  /// No description provided for @hrTabsCancelPhotoRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel photo permission request'**
  String get hrTabsCancelPhotoRequestTitle;

  /// No description provided for @hrTabsCancelPhotoRequestBody.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to cancel this pending request?'**
  String get hrTabsCancelPhotoRequestBody;

  /// No description provided for @hrTabsGoBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get hrTabsGoBack;

  /// No description provided for @hrTabsConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Confirm cancellation'**
  String get hrTabsConfirmCancel;

  /// No description provided for @hrTabsFieldPhotoPreview.
  ///
  /// In en, this message translates to:
  /// **'Field photo preview'**
  String get hrTabsFieldPhotoPreview;

  /// No description provided for @hrTabsBranchUnspecified.
  ///
  /// In en, this message translates to:
  /// **'Branch not specified'**
  String get hrTabsBranchUnspecified;

  /// No description provided for @hrTabsNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes: {comment}'**
  String hrTabsNotes(String comment);

  /// No description provided for @hrTabsPhotoSavedToPhone.
  ///
  /// In en, this message translates to:
  /// **'Photo saved to the phone'**
  String get hrTabsPhotoSavedToPhone;

  /// No description provided for @hrTabsGrantPhotosAccess.
  ///
  /// In en, this message translates to:
  /// **'Please allow photo access in Settings.'**
  String get hrTabsGrantPhotosAccess;

  /// No description provided for @hrTabsPhotoSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the photo: {error}'**
  String hrTabsPhotoSaveFailed(String error);

  /// No description provided for @hrTabsSavingPhoto.
  ///
  /// In en, this message translates to:
  /// **'Saving photo...'**
  String get hrTabsSavingPhoto;

  /// No description provided for @hrTabsSavedToPhone.
  ///
  /// In en, this message translates to:
  /// **'Saved to phone'**
  String get hrTabsSavedToPhone;

  /// No description provided for @hrTabsFieldPhotos.
  ///
  /// In en, this message translates to:
  /// **'Field photos'**
  String get hrTabsFieldPhotos;

  /// No description provided for @hrTabsPhotoPermissions.
  ///
  /// In en, this message translates to:
  /// **'Photo permissions'**
  String get hrTabsPhotoPermissions;

  /// No description provided for @hrTabsNoFieldPhotos.
  ///
  /// In en, this message translates to:
  /// **'No field photos'**
  String get hrTabsNoFieldPhotos;

  /// No description provided for @hrTabsNoPhotosMatchFilter.
  ///
  /// In en, this message translates to:
  /// **'No photos match the filter'**
  String get hrTabsNoPhotosMatchFilter;

  /// No description provided for @hrTabsFieldPhotosEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Photos taken by delegates during visits will appear here.'**
  String get hrTabsFieldPhotosEmptyMessage;

  /// No description provided for @hrTabsShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get hrTabsShowAll;

  /// No description provided for @hrTabsNoFieldPhotosYet.
  ///
  /// In en, this message translates to:
  /// **'No field preview photos yet'**
  String get hrTabsNoFieldPhotosYet;

  /// No description provided for @hrTabsNoFieldPhotosMatchFilter.
  ///
  /// In en, this message translates to:
  /// **'No field preview photos match the filter'**
  String get hrTabsNoFieldPhotosMatchFilter;

  /// No description provided for @hrTabsClearFiltersShowAll.
  ///
  /// In en, this message translates to:
  /// **'Clear filters and show all'**
  String get hrTabsClearFiltersShowAll;

  /// No description provided for @hrTabsMonthlyReport.
  ///
  /// In en, this message translates to:
  /// **'Monthly report'**
  String get hrTabsMonthlyReport;

  /// No description provided for @hrTabsAllCount.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String hrTabsAllCount(int count);

  /// No description provided for @hrTabsActivePluralCount.
  ///
  /// In en, this message translates to:
  /// **'Active ({count})'**
  String hrTabsActivePluralCount(int count);

  /// No description provided for @hrTabsPendingCount.
  ///
  /// In en, this message translates to:
  /// **'Pending ({count})'**
  String hrTabsPendingCount(int count);

  /// No description provided for @hrTabsExpiredCount.
  ///
  /// In en, this message translates to:
  /// **'Expired ({count})'**
  String hrTabsExpiredCount(int count);

  /// No description provided for @hrTabsAllBranches.
  ///
  /// In en, this message translates to:
  /// **'All branches'**
  String get hrTabsAllBranches;

  /// No description provided for @hrTabsFilterByBranch.
  ///
  /// In en, this message translates to:
  /// **'Filter by branch'**
  String get hrTabsFilterByBranch;

  /// No description provided for @hrTabsFilterByDelegate.
  ///
  /// In en, this message translates to:
  /// **'Filter by delegate'**
  String get hrTabsFilterByDelegate;

  /// No description provided for @hrTabsNoPhotoPermissions.
  ///
  /// In en, this message translates to:
  /// **'No photo permissions'**
  String get hrTabsNoPhotoPermissions;

  /// No description provided for @hrTabsNoPermissionsMatchFilter.
  ///
  /// In en, this message translates to:
  /// **'No permissions match the filter'**
  String get hrTabsNoPermissionsMatchFilter;

  /// No description provided for @hrTabsPermissionsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'To request a new permission, use the «Request photo permission» button at the top of the page.'**
  String get hrTabsPermissionsEmptyMessage;

  /// No description provided for @hrTabsResultsShown.
  ///
  /// In en, this message translates to:
  /// **'Showing {shown} of {total}'**
  String hrTabsResultsShown(int shown, int total);

  /// No description provided for @hrTabsClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get hrTabsClearFilters;

  /// No description provided for @hrTabsNoCompanyPermissions.
  ///
  /// In en, this message translates to:
  /// **'The company has no photo permissions yet'**
  String get hrTabsNoCompanyPermissions;

  /// No description provided for @hrTabsNoPermissionsMatchSelectedFilter.
  ///
  /// In en, this message translates to:
  /// **'No permissions match the selected filter'**
  String get hrTabsNoPermissionsMatchSelectedFilter;

  /// No description provided for @hrTabsSendNewPhotoRequest.
  ///
  /// In en, this message translates to:
  /// **'Send a new photo permission request'**
  String get hrTabsSendNewPhotoRequest;

  /// No description provided for @hrTabsPhotoPermission.
  ///
  /// In en, this message translates to:
  /// **'Photo permission'**
  String get hrTabsPhotoPermission;

  /// No description provided for @hrTabsAuthorizedPeriod.
  ///
  /// In en, this message translates to:
  /// **'Authorized period ({days} days): from {start} to {end}'**
  String hrTabsAuthorizedPeriod(int days, String start, String end);

  /// No description provided for @hrTabsActiveAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Active and authorized'**
  String get hrTabsActiveAuthorized;

  /// No description provided for @hrTabsExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get hrTabsExpired;

  /// No description provided for @hrTabsDepartment.
  ///
  /// In en, this message translates to:
  /// **'Department: {department}'**
  String hrTabsDepartment(String department);

  /// No description provided for @hrTabsApprovedBranches.
  ///
  /// In en, this message translates to:
  /// **'Approved branches ({count}):'**
  String hrTabsApprovedBranches(int count);

  /// TAS-856: branch label on a pending or rejected photo permission card in HR.
  ///
  /// In en, this message translates to:
  /// **'Requested branches ({count}):'**
  String hrTabsRequestedBranches(int count);

  /// No description provided for @hrTabsCancelRequest.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get hrTabsCancelRequest;

  /// No description provided for @hrTabsViewPermissionPhotos.
  ///
  /// In en, this message translates to:
  /// **'View this permission\'s photos'**
  String get hrTabsViewPermissionPhotos;

  /// No description provided for @hrTabsAllCompanyBranches.
  ///
  /// In en, this message translates to:
  /// **'All company branches'**
  String get hrTabsAllCompanyBranches;

  /// No description provided for @hrTabsShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get hrTabsShowLess;

  /// No description provided for @hrTabsShowMoreBranches.
  ///
  /// In en, this message translates to:
  /// **'Show more ({count} branches)'**
  String hrTabsShowMoreBranches(int count);

  /// No description provided for @hrTabsDepartmentToPhotograph.
  ///
  /// In en, this message translates to:
  /// **'Department to photograph:'**
  String get hrTabsDepartmentToPhotograph;

  /// No description provided for @hrTabsPermissionDuration.
  ///
  /// In en, this message translates to:
  /// **'Permission duration:'**
  String get hrTabsPermissionDuration;

  /// No description provided for @hrTabsOneMonth.
  ///
  /// In en, this message translates to:
  /// **'One month (30 days)'**
  String get hrTabsOneMonth;

  /// No description provided for @hrTabsStartDate.
  ///
  /// In en, this message translates to:
  /// **'Start date: {date}'**
  String hrTabsStartDate(String date);

  /// No description provided for @hrTabsEndDate.
  ///
  /// In en, this message translates to:
  /// **'End date: {date}'**
  String hrTabsEndDate(String date);

  /// No description provided for @hrTabsBranchScope.
  ///
  /// In en, this message translates to:
  /// **'Branch scope:'**
  String get hrTabsBranchScope;

  /// No description provided for @hrTabsPermissionAppliesAllBranches.
  ///
  /// In en, this message translates to:
  /// **'The photo permission will apply automatically to all approved company branches.'**
  String get hrTabsPermissionAppliesAllBranches;

  /// No description provided for @hrTabsChainsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load the chains right now. Check your connection and try again.'**
  String get hrTabsChainsLoadError;

  /// No description provided for @hrTabsChainsSubmitError.
  ///
  /// In en, this message translates to:
  /// **'Could not send the request right now. Please try again.'**
  String get hrTabsChainsSubmitError;

  /// No description provided for @hrTabsAddCompanyChains.
  ///
  /// In en, this message translates to:
  /// **'Add chains to the company'**
  String get hrTabsAddCompanyChains;

  /// No description provided for @hrTabsChainJoinRequest.
  ///
  /// In en, this message translates to:
  /// **'Chain join request'**
  String get hrTabsChainJoinRequest;

  /// No description provided for @hrTabsLoadingChains.
  ///
  /// In en, this message translates to:
  /// **'Loading chains…'**
  String get hrTabsLoadingChains;

  /// No description provided for @hrTabsRegisteredInChains.
  ///
  /// In en, this message translates to:
  /// **'Registered in {count} chains'**
  String hrTabsRegisteredInChains(int count);

  /// No description provided for @hrTabsSearchChainName.
  ///
  /// In en, this message translates to:
  /// **'Search by chain name'**
  String get hrTabsSearchChainName;

  /// No description provided for @hrTabsCompanyChains.
  ///
  /// In en, this message translates to:
  /// **'Company chains'**
  String get hrTabsCompanyChains;

  /// No description provided for @hrTabsCompanyAlreadyJoined.
  ///
  /// In en, this message translates to:
  /// **'The company is already registered in these.'**
  String get hrTabsCompanyAlreadyJoined;

  /// No description provided for @hrTabsNoJoinedChains.
  ///
  /// In en, this message translates to:
  /// **'No registered chains yet.'**
  String get hrTabsNoJoinedChains;

  /// No description provided for @hrTabsNoResultsDot.
  ///
  /// In en, this message translates to:
  /// **'No results.'**
  String get hrTabsNoResultsDot;

  /// No description provided for @hrTabsJoined.
  ///
  /// In en, this message translates to:
  /// **'Registered'**
  String get hrTabsJoined;

  /// No description provided for @hrTabsOtherChains.
  ///
  /// In en, this message translates to:
  /// **'Other chains (need approval)'**
  String get hrTabsOtherChains;

  /// No description provided for @hrTabsOtherChainsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The company is registered after the chain admin approves.'**
  String get hrTabsOtherChainsSubtitle;

  /// No description provided for @hrTabsSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String hrTabsSelectedCount(int count);

  /// No description provided for @hrTabsDeselectAll.
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get hrTabsDeselectAll;

  /// No description provided for @hrTabsAllChainsJoined.
  ///
  /// In en, this message translates to:
  /// **'The company is registered in all available chains.'**
  String get hrTabsAllChainsJoined;

  /// No description provided for @hrTabsNoChainsMatchSearch.
  ///
  /// In en, this message translates to:
  /// **'No chains match the search'**
  String get hrTabsNoChainsMatchSearch;

  /// No description provided for @hrTabsRequestUnderReview.
  ///
  /// In en, this message translates to:
  /// **'Request under review'**
  String get hrTabsRequestUnderReview;

  /// No description provided for @hrTabsPendingCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check earlier requests right now. You can still send; the admin will review any duplicate request.'**
  String get hrTabsPendingCheckFailed;

  /// No description provided for @hrTabsChainApprovalNote.
  ///
  /// In en, this message translates to:
  /// **'After approval, the chain\'s branches appear automatically for all the company\'s active, paid-up delegates. No extra fee per chain.'**
  String get hrTabsChainApprovalNote;

  /// No description provided for @hrTabsSendingRequest.
  ///
  /// In en, this message translates to:
  /// **'Sending request...'**
  String get hrTabsSendingRequest;

  /// No description provided for @hrTabsSendJoinRequest.
  ///
  /// In en, this message translates to:
  /// **'Send join request ({count})'**
  String hrTabsSendJoinRequest(int count);

  /// No description provided for @penSelectBranchesToPin.
  ///
  /// In en, this message translates to:
  /// **'Select one or more branches in the branch picker to pin them as the default.'**
  String get penSelectBranchesToPin;

  /// No description provided for @penBranchPinnedOne.
  ///
  /// In en, this message translates to:
  /// **'Selected branch pinned as the default for the penalties log.'**
  String get penBranchPinnedOne;

  /// No description provided for @penBranchPinnedMany.
  ///
  /// In en, this message translates to:
  /// **'{count} branches pinned as the default for the penalties log.'**
  String penBranchPinnedMany(int count);

  /// No description provided for @penSelectViolationToPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a violation type from the list to pin it as the default.'**
  String get penSelectViolationToPin;

  /// No description provided for @penViolationPinRemoved.
  ///
  /// In en, this message translates to:
  /// **'Default penalty type unpinned.'**
  String get penViolationPinRemoved;

  /// No description provided for @penViolationPinned.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" pinned as the default for the penalties log.'**
  String penViolationPinned(String title);

  /// No description provided for @penSelectPenaltyType.
  ///
  /// In en, this message translates to:
  /// **'Choose penalty type / item'**
  String get penSelectPenaltyType;

  /// No description provided for @penShowingAllItems.
  ///
  /// In en, this message translates to:
  /// **'Showing all items ({count} penalties)'**
  String penShowingAllItems(int count);

  /// No description provided for @penSelectedItem.
  ///
  /// In en, this message translates to:
  /// **'Selected item: {title}'**
  String penSelectedItem(String title);

  /// No description provided for @penSearchViolationHint.
  ///
  /// In en, this message translates to:
  /// **'Search by penalty or item name...'**
  String get penSearchViolationHint;

  /// No description provided for @penAllItemsCount.
  ///
  /// In en, this message translates to:
  /// **'All items ({count})'**
  String penAllItemsCount(int count);

  /// No description provided for @penNoMatchingItems.
  ///
  /// In en, this message translates to:
  /// **'No penalty items match your search'**
  String get penNoMatchingItems;

  /// No description provided for @penPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get penPinned;

  /// No description provided for @penRecordedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} recorded'**
  String penRecordedCount(int count);

  /// No description provided for @penNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'None recorded'**
  String get penNotRecorded;

  /// No description provided for @penShowingAllBranchesLog.
  ///
  /// In en, this message translates to:
  /// **'Showing all branches'**
  String get penShowingAllBranchesLog;

  /// No description provided for @penSearchBranchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by branch name...'**
  String get penSearchBranchHint;

  /// No description provided for @penInDefault.
  ///
  /// In en, this message translates to:
  /// **'In default'**
  String get penInDefault;

  /// No description provided for @penConfirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete penalty?'**
  String get penConfirmDeleteTitle;

  /// No description provided for @penConfirmDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete the penalty \"{title}\"?'**
  String penConfirmDeleteBody(String title);

  /// No description provided for @penMyPenalties.
  ///
  /// In en, this message translates to:
  /// **'My penalties'**
  String get penMyPenalties;

  /// No description provided for @penSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Penalty settings'**
  String get penSettingsTooltip;

  /// No description provided for @penRefreshData.
  ///
  /// In en, this message translates to:
  /// **'Refresh data'**
  String get penRefreshData;

  /// No description provided for @penNewPenalty.
  ///
  /// In en, this message translates to:
  /// **'New penalty'**
  String get penNewPenalty;

  /// No description provided for @penPinnedDefaultBranches.
  ///
  /// In en, this message translates to:
  /// **'Pinned default branches'**
  String get penPinnedDefaultBranches;

  /// No description provided for @penPinBranchesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pin the selected branches as the default on open'**
  String get penPinBranchesTooltip;

  /// No description provided for @penRefreshPenalties.
  ///
  /// In en, this message translates to:
  /// **'Refresh penalties'**
  String get penRefreshPenalties;

  /// No description provided for @penTypeAllItems.
  ///
  /// In en, this message translates to:
  /// **'Penalty type: all items'**
  String get penTypeAllItems;

  /// No description provided for @penItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Item: {title}'**
  String penItemLabel(String title);

  /// No description provided for @penPinnedDefaultItem.
  ///
  /// In en, this message translates to:
  /// **'Pinned default item'**
  String get penPinnedDefaultItem;

  /// No description provided for @penUnpinDefaultItem.
  ///
  /// In en, this message translates to:
  /// **'Unpin default item'**
  String get penUnpinDefaultItem;

  /// No description provided for @penPinItemTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pin the selected item as the default when the log opens'**
  String get penPinItemTooltip;

  /// No description provided for @penSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate, company or penalty...'**
  String get penSearchHint;

  /// No description provided for @penStatusAll.
  ///
  /// In en, this message translates to:
  /// **'Penalty status: all'**
  String get penStatusAll;

  /// No description provided for @penStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Penalty status: pending approval'**
  String get penStatusPending;

  /// No description provided for @penStatusIssued.
  ///
  /// In en, this message translates to:
  /// **'Penalty status: approved and issued'**
  String get penStatusIssued;

  /// No description provided for @penStatusDeducted.
  ///
  /// In en, this message translates to:
  /// **'Penalty status: deducted'**
  String get penStatusDeducted;

  /// No description provided for @penStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Penalty status: rejected / cancelled'**
  String get penStatusRejected;

  /// No description provided for @penCount.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get penCount;

  /// No description provided for @penAwaitingAction.
  ///
  /// In en, this message translates to:
  /// **'Awaiting action'**
  String get penAwaitingAction;

  /// No description provided for @penNoMatchingPenalties.
  ///
  /// In en, this message translates to:
  /// **'No penalties match the current filters'**
  String get penNoMatchingPenalties;

  /// No description provided for @penNoMatchingHint.
  ///
  /// In en, this message translates to:
  /// **'Try changing the selected branches or clearing the search to see more records'**
  String get penNoMatchingHint;

  /// No description provided for @penRepeated.
  ///
  /// In en, this message translates to:
  /// **'Repeated'**
  String get penRepeated;

  /// No description provided for @penIncidentDetailsNotes.
  ///
  /// In en, this message translates to:
  /// **'Incident details / notes:'**
  String get penIncidentDetailsNotes;

  /// No description provided for @penAttachmentsCount.
  ///
  /// In en, this message translates to:
  /// **'Attachments ({count})'**
  String penAttachmentsCount(int count);

  /// No description provided for @penNoAttachments.
  ///
  /// In en, this message translates to:
  /// **'No documents or photos attached to this penalty'**
  String get penNoAttachments;

  /// No description provided for @penChangeStatus.
  ///
  /// In en, this message translates to:
  /// **'Change penalty status'**
  String get penChangeStatus;

  /// No description provided for @penCallIssuer.
  ///
  /// In en, this message translates to:
  /// **'Call the issuer ({name})'**
  String penCallIssuer(String name);

  /// No description provided for @penEditPenalty.
  ///
  /// In en, this message translates to:
  /// **'Edit penalty and documents'**
  String get penEditPenalty;

  /// No description provided for @penDeletePenalty.
  ///
  /// In en, this message translates to:
  /// **'Delete penalty'**
  String get penDeletePenalty;

  /// No description provided for @penRejectReasonTitle.
  ///
  /// In en, this message translates to:
  /// **'Rejection reason'**
  String get penRejectReasonTitle;

  /// No description provided for @penRejectReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the rejection reason...'**
  String get penRejectReasonHint;

  /// No description provided for @penAttachReceipt.
  ///
  /// In en, this message translates to:
  /// **'Attach a receipt / penalty document'**
  String get penAttachReceipt;

  /// No description provided for @penTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get penTakePhoto;

  /// No description provided for @penTakePhotoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Photograph the receipt or incident now'**
  String get penTakePhotoSubtitle;

  /// No description provided for @penGallerySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick a photo or receipt saved on the device'**
  String get penGallerySubtitle;

  /// No description provided for @penSelectCompanyError.
  ///
  /// In en, this message translates to:
  /// **'Please choose the company'**
  String get penSelectCompanyError;

  /// No description provided for @penSelectBranchError.
  ///
  /// In en, this message translates to:
  /// **'Please choose the branch where the incident happened'**
  String get penSelectBranchError;

  /// No description provided for @penSelectViolationError.
  ///
  /// In en, this message translates to:
  /// **'Please choose the violation from the official schedule'**
  String get penSelectViolationError;

  /// No description provided for @penNewPenaltyTitle.
  ///
  /// In en, this message translates to:
  /// **'Record a new penalty'**
  String get penNewPenaltyTitle;

  /// No description provided for @penTargetCompany.
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get penTargetCompany;

  /// No description provided for @penChooseCompanyHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a company...'**
  String get penChooseCompanyHint;

  /// No description provided for @penTargetDelegate.
  ///
  /// In en, this message translates to:
  /// **'Delegate (optional)'**
  String get penTargetDelegate;

  /// No description provided for @penNoDelegateHint.
  ///
  /// In en, this message translates to:
  /// **'No delegate (company only)'**
  String get penNoDelegateHint;

  /// No description provided for @penNoDelegateOption.
  ///
  /// In en, this message translates to:
  /// **'No delegate (the penalty applies to the whole company)'**
  String get penNoDelegateOption;

  /// No description provided for @penIncidentBranch.
  ///
  /// In en, this message translates to:
  /// **'Branch where the incident happened'**
  String get penIncidentBranch;

  /// No description provided for @penYourPinnedBranches.
  ///
  /// In en, this message translates to:
  /// **'Your pinned branches'**
  String get penYourPinnedBranches;

  /// No description provided for @penChooseBranchHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a branch...'**
  String get penChooseBranchHint;

  /// No description provided for @penChooseBranchError.
  ///
  /// In en, this message translates to:
  /// **'Please choose the branch'**
  String get penChooseBranchError;

  /// No description provided for @penChooseViolation.
  ///
  /// In en, this message translates to:
  /// **'Violation from the official schedule'**
  String get penChooseViolation;

  /// No description provided for @penChooseViolationHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a violation from the schedule (1 - {count})...'**
  String penChooseViolationHint(int count);

  /// No description provided for @penConfidentialNotice.
  ///
  /// In en, this message translates to:
  /// **'This penalty is confidential (visible only to 4 roles: super admin, technical support, company supervisor and the delegate concerned).'**
  String get penConfidentialNotice;

  /// No description provided for @penRestrictConfidential.
  ///
  /// In en, this message translates to:
  /// **'Mark as confidential (4 roles only)'**
  String get penRestrictConfidential;

  /// No description provided for @penOccurrence.
  ///
  /// In en, this message translates to:
  /// **'Occurrence'**
  String get penOccurrence;

  /// No description provided for @penFirstOccurrence.
  ///
  /// In en, this message translates to:
  /// **'First time'**
  String get penFirstOccurrence;

  /// No description provided for @penRepeatOccurrence.
  ///
  /// In en, this message translates to:
  /// **'Repeated (second time)'**
  String get penRepeatOccurrence;

  /// No description provided for @penFineAmount.
  ///
  /// In en, this message translates to:
  /// **'Penalty amount'**
  String get penFineAmount;

  /// TAS-767: suffix of the locked fine field on the admin create-penalty page, in the selected company's currency (EGP / AED)
  ///
  /// In en, this message translates to:
  /// **'{currency} (set by the schedule)'**
  String penCurrencyBySchedule(String currency);

  /// No description provided for @penChooseViolationForAmount.
  ///
  /// In en, this message translates to:
  /// **'Choose the violation to set the amount'**
  String get penChooseViolationForAmount;

  /// No description provided for @penInvalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Invalid amount'**
  String get penInvalidAmount;

  /// No description provided for @penIncidentDetails.
  ///
  /// In en, this message translates to:
  /// **'Incident details'**
  String get penIncidentDetails;

  /// No description provided for @penEnterIncidentDetails.
  ///
  /// In en, this message translates to:
  /// **'Please enter the incident details'**
  String get penEnterIncidentDetails;

  /// No description provided for @penEvidence.
  ///
  /// In en, this message translates to:
  /// **'Documents and evidence'**
  String get penEvidence;

  /// No description provided for @penAddFiles.
  ///
  /// In en, this message translates to:
  /// **'Add files'**
  String get penAddFiles;

  /// No description provided for @penExistingDocs.
  ///
  /// In en, this message translates to:
  /// **'Saved documents ({count}):'**
  String penExistingDocs(int count);

  /// No description provided for @penDocPreview.
  ///
  /// In en, this message translates to:
  /// **'Document preview'**
  String get penDocPreview;

  /// No description provided for @penNewFiles.
  ///
  /// In en, this message translates to:
  /// **'Newly added files ({count}):'**
  String penNewFiles(int count);

  /// No description provided for @penNoFilesYet.
  ///
  /// In en, this message translates to:
  /// **'No photos or documents attached yet'**
  String get penNoFilesYet;

  /// No description provided for @penSavingChanges.
  ///
  /// In en, this message translates to:
  /// **'Saving changes...'**
  String get penSavingChanges;

  /// No description provided for @penRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording penalty...'**
  String get penRecording;

  /// No description provided for @penSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get penSaveChanges;

  /// No description provided for @penRecordAndIssue.
  ///
  /// In en, this message translates to:
  /// **'Record and issue penalty'**
  String get penRecordAndIssue;

  /// No description provided for @penChooseCompanyCount.
  ///
  /// In en, this message translates to:
  /// **'Choose a company ({count})'**
  String penChooseCompanyCount(int count);

  /// No description provided for @penSearchCompanyHint.
  ///
  /// In en, this message translates to:
  /// **'Search by company name...'**
  String get penSearchCompanyHint;

  /// No description provided for @penNoCompanyFound.
  ///
  /// In en, this message translates to:
  /// **'No company found with this name'**
  String get penNoCompanyFound;

  /// No description provided for @penDisputeMine.
  ///
  /// In en, this message translates to:
  /// **'You disputed this penalty: {reason}. Waiting for management\'s reply; it won\'t be deducted until they reply.'**
  String penDisputeMine(String reason);

  /// No description provided for @penDisputeOther.
  ///
  /// In en, this message translates to:
  /// **'The delegate disputed the penalty: {reason}'**
  String penDisputeOther(String reason);

  /// No description provided for @penDisputeUpheldMine.
  ///
  /// In en, this message translates to:
  /// **'Your dispute was rejected. Reason: {reason}. It will be deducted from the decision month\'s salary{month}.'**
  String penDisputeUpheldMine(String reason, String month);

  /// No description provided for @penDisputeUpheldOther.
  ///
  /// In en, this message translates to:
  /// **'Dispute rejected: {reason}. It will be deducted in the decision month{month}.'**
  String penDisputeUpheldOther(String reason, String month);

  /// No description provided for @penDisputeCancelledMine.
  ///
  /// In en, this message translates to:
  /// **'Your dispute was accepted and the penalty was cancelled. Reason: {reason}'**
  String penDisputeCancelledMine(String reason);

  /// No description provided for @penDisputeCancelledOther.
  ///
  /// In en, this message translates to:
  /// **'Dispute accepted and penalty cancelled: {reason}'**
  String penDisputeCancelledOther(String reason);

  /// No description provided for @penDisputeUntil.
  ///
  /// In en, this message translates to:
  /// **'If you think this penalty is wrong, you can dispute it until {date}.'**
  String penDisputeUntil(String date);

  /// No description provided for @penAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge'**
  String get penAcknowledge;

  /// No description provided for @penDisputeTitle.
  ///
  /// In en, this message translates to:
  /// **'Dispute penalty'**
  String get penDisputeTitle;

  /// No description provided for @penDisputeHint.
  ///
  /// In en, this message translates to:
  /// **'Explain why you think this penalty is wrong'**
  String get penDisputeHint;

  /// No description provided for @penSendDispute.
  ///
  /// In en, this message translates to:
  /// **'Send dispute'**
  String get penSendDispute;

  /// No description provided for @penDispute.
  ///
  /// In en, this message translates to:
  /// **'Dispute'**
  String get penDispute;

  /// No description provided for @penUphold.
  ///
  /// In en, this message translates to:
  /// **'Keep penalty'**
  String get penUphold;

  /// No description provided for @penUpholdHint.
  ///
  /// In en, this message translates to:
  /// **'Reason for rejecting the dispute (sent to the delegate)'**
  String get penUpholdHint;

  /// No description provided for @penRejectDispute.
  ///
  /// In en, this message translates to:
  /// **'Reject dispute'**
  String get penRejectDispute;

  /// No description provided for @penCancelPenalty.
  ///
  /// In en, this message translates to:
  /// **'Cancel penalty'**
  String get penCancelPenalty;

  /// No description provided for @penCancelHint.
  ///
  /// In en, this message translates to:
  /// **'Reason for accepting the dispute (sent to the delegate)'**
  String get penCancelHint;

  /// No description provided for @penSupFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not record the penalty.'**
  String get penSupFailed;

  /// No description provided for @penSupSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Sign out and sign in again.'**
  String get penSupSessionExpired;

  /// No description provided for @penSupNoInternet.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check your connection and try again.'**
  String get penSupNoInternet;

  /// No description provided for @penSupUnsure.
  ///
  /// In en, this message translates to:
  /// **'We\'re not sure the penalty was recorded. Check the delegate\'s penalties before recording it again.'**
  String get penSupUnsure;

  /// No description provided for @penSupRecorded.
  ///
  /// In en, this message translates to:
  /// **'Penalty recorded. It will be deducted from this month\'s salary.'**
  String get penSupRecorded;

  /// No description provided for @penSupRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not record the penalty. Try again without closing the screen.'**
  String get penSupRetry;

  /// No description provided for @penSupAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add penalty: {name}'**
  String penSupAddTitle(String name);

  /// No description provided for @penSupInfo.
  ///
  /// In en, this message translates to:
  /// **'The penalty is recorded immediately and deducted from the current month\'s salary.'**
  String get penSupInfo;

  /// No description provided for @penSupCategory.
  ///
  /// In en, this message translates to:
  /// **'Violation type'**
  String get penSupCategory;

  /// No description provided for @penSupReason.
  ///
  /// In en, this message translates to:
  /// **'Penalty reason'**
  String get penSupReason;

  /// No description provided for @penSupReasonRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the penalty reason'**
  String get penSupReasonRequired;

  /// No description provided for @penSupReasonTooLong.
  ///
  /// In en, this message translates to:
  /// **'Reason is too long (max 120 characters)'**
  String get penSupReasonTooLong;

  /// TAS-755: the amount field of the supervisor penalty sheet, in the company's currency (EGP / AED)
  ///
  /// In en, this message translates to:
  /// **'Penalty amount ({currency})'**
  String penSupAmount(String currency);

  /// No description provided for @penSupAmountPositive.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount greater than zero'**
  String get penSupAmountPositive;

  /// TAS-767: in the company's currency (EGP / AED)
  ///
  /// In en, this message translates to:
  /// **'Maximum amount is {max} {currency}'**
  String penSupAmountMax(String max, String currency);

  /// No description provided for @penSupDetails.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get penSupDetails;

  /// No description provided for @penSupSubmit.
  ///
  /// In en, this message translates to:
  /// **'Record penalty'**
  String get penSupSubmit;

  /// No description provided for @penNoIssuerPhone.
  ///
  /// In en, this message translates to:
  /// **'No phone number found for the issuer ({name})'**
  String penNoIssuerPhone(String name);

  /// Company supervisor menu: company payment history (TAS-731)
  ///
  /// In en, this message translates to:
  /// **'Payment history'**
  String get supervisorPaymentHistoryTitle;

  /// TAS-733: UAE dirham label in payroll
  ///
  /// In en, this message translates to:
  /// **'AED'**
  String get payrollCurrencyAed;

  /// TAS-733 payroll currency
  ///
  /// In en, this message translates to:
  /// **'{amount} {currency}'**
  String payrollAmount(String amount, String currency);

  /// TAS-733 payroll currency
  ///
  /// In en, this message translates to:
  /// **'{currency}/h'**
  String payrollPerHour(String currency);

  /// TAS-733 payroll currency
  ///
  /// In en, this message translates to:
  /// **'{rate} {currency}/h'**
  String payrollHourlyRate(String rate, String currency);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get ltJustNow;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String ltMinutesAgo(int minutes);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get ltTimeAm;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get ltTimePm;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get ltStatusSuspended;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Missed sign-out'**
  String get ltStatusForgotSignature;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Checked out'**
  String get ltStatusCheckedOut;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get ltStatusOffline;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Grace ({seconds}s)'**
  String ltStatusGrace(int seconds);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Outside (+{meters} m)'**
  String ltStatusOutsideBy(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside ({meters} m)'**
  String ltStatusInsideAt(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get ltPresent;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'D'**
  String get ltAvatarFallback;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tracking on'**
  String get ltTrackingOn;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get ltStopped;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Moving'**
  String get ltMoving;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the phone call.'**
  String get ltCallFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open WhatsApp.'**
  String get ltWhatsAppFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the maps app.'**
  String get ltMapsFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the phone call'**
  String get ltCallFailedShort;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open WhatsApp'**
  String get ltWhatsAppFailedShort;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the maps app'**
  String get ltMapsFailedShort;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No phone number'**
  String get ltNoPhone;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No location coordinates for this delegate'**
  String get ltNoCoordinates;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{name} has checked out, so there is no tracking now.'**
  String ltPingCheckedOut(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{name} hasn\'t started tracking today.'**
  String ltPingNoTracking(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Can\'t request {name}\'s location: tracking hasn\'t started today, or the delegate is outside your scope.'**
  String ltPingNotAllowed(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'The location request hasn\'t reached the server yet. It will be sent when the connection is back.'**
  String get ltPingNotConfirmed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the location request. Try again.'**
  String get ltPingFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Location request sent to {name}\'s phone. The location updates when the phone answers.'**
  String ltPingSent(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{name}\'s location is updated.'**
  String ltPingAnswered(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{name}\'s phone didn\'t answer. The app may be closed, tracking may be off on the phone, or the app version is old. The last real update is shown.'**
  String ltPingNoAnswer(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Field tracking turned on for {name}'**
  String ltTrackingEnabledFor(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Field tracking turned off for {name}'**
  String ltTrackingDisabledFor(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update the delegate\'s tracking. Please try later.'**
  String get ltToggleFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'You aren\'t allowed to change tracking for this delegate.'**
  String get ltTrackingNotAllowed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Fake location mark removed from {name}'**
  String ltMockFlagCleared(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove the mark. Try again.'**
  String get ltMockFlagClearFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Turn on tracking for all'**
  String get ltEnableAllTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Stop tracking for all'**
  String get ltDisableAllTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Turn on live field tracking for all delegates present today ({count})?'**
  String ltEnableAllConfirm(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Stop field tracking for all present delegates ({count})?'**
  String ltDisableAllConfirm(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get ltConfirmEnable;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Stop tracking'**
  String get ltConfirmDisable;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Field tracking turned on for {count} delegates.'**
  String ltBulkEnabled(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Field tracking stopped for all delegates.'**
  String get ltBulkDisabled;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Something went wrong with the bulk action. Try again.'**
  String get ltBulkFailed;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show list'**
  String get ltShowList;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show live map'**
  String get ltShowLiveMap;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Refresh present delegates'**
  String get ltRefreshPresent;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Refresh present delegates\' data'**
  String get ltRefreshPresentData;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No delegates checked in at the branches today'**
  String get ltEmptyNoneTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No results match the current filters'**
  String get ltEmptyNoMatchTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'When a delegate checks in at a branch, they appear here so you can turn on live tracking.'**
  String get ltEmptyNoneMessage;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Try another name or change the selected filters.'**
  String get ltEmptyNoMatchMessage;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Search by delegate, branch or phone...'**
  String get ltSearchHint;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get ltFilterAllStatuses;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tracking on'**
  String get ltFilterTrackingActive;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside zone'**
  String get ltFilterInside;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Outside zone'**
  String get ltFilterOutside;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Offline / not checked in'**
  String get ltFilterOfflineOrNotCheckedIn;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{label} ({count})'**
  String ltLabelWithCount(String label, int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Filter by status'**
  String get ltFilterByStatus;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Filter by branch'**
  String get ltFilterByBranch;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Stop tracking for all ({count})'**
  String ltDisableAllCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Turn on tracking for all ({count})'**
  String ltEnableAllCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No delegates present now'**
  String get ltEmptyMapNoneTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No results match the current filter'**
  String get ltEmptyMapNoMatchTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Change the search or filter to show delegates on the map.'**
  String get ltEmptyMapNoMatchMessage;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delegates appear on the map when they check in.'**
  String get ltEmptyMapNoBranches;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'The company\'s branches are on the map. Delegates appear when they check in.'**
  String get ltEmptyMapWithBranches;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Detailed list ({count})'**
  String ltDetailedList(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} inside zone'**
  String ltInsideZoneCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} outside zone'**
  String ltOutsideZoneCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} inside'**
  String ltInsideShortCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} outside'**
  String ltOutsideShortCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get ltStatTracking;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside'**
  String get ltStatInside;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load live tracking'**
  String get ltLoadErrorTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while loading delegates. Check the connection and try again.'**
  String get ltLoadErrorMessage;

  /// TAS-752 live tracking: empty cache-only snapshot, server not answered yet
  ///
  /// In en, this message translates to:
  /// **'Still loading delegates'**
  String get ltStillLoadingTitle;

  /// TAS-752 live tracking: empty cache-only snapshot, server not answered yet
  ///
  /// In en, this message translates to:
  /// **'The connection looks slow and no data has arrived from the server yet. Check the connection and try again.'**
  String get ltStillLoadingMessage;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Location mismatch'**
  String get ltMismatchLabel;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'The location status sent by the delegate\'s phone doesn\'t match the server\'s check against the branch location'**
  String get ltMismatchTooltip;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Fake location app detected!'**
  String get ltMockDetected;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tap to remove the mark after review'**
  String get ltMockClearHint;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Remove the fake location mark?'**
  String get ltMockClearTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Did you review {name}\'s case? The mark goes away, and comes back if the app sees a fake location again.'**
  String ltMockClearBody(String name);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Remove mark'**
  String get ltMockClearAction;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Battery level: {level}'**
  String ltBatteryTooltip(String level);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get ltNotAvailable;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Current speed'**
  String get ltSpeedTooltip;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{speed} km'**
  String ltSpeedKm(String speed);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Motion: moving'**
  String get ltMotionMoving;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Motion: stopped'**
  String get ltMotionStopped;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Last signal: {time}'**
  String ltLastSignalTooltip(String time);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tracking stopped • {time}'**
  String ltTrackingStale(String time);

  /// TAS-707 tooltip on the stale tracking label
  ///
  /// In en, this message translates to:
  /// **'No signal from the delegate\'s phone since {time}. If the app is in the background, tracking returns as soon as they open it.'**
  String ltTrackingStaleTooltip(String time);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Phone call'**
  String get ltCall;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get ltWhatsApp;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Center the route on the map'**
  String get ltCenterRoute;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show on map'**
  String get ltShowOnMap;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Refresh signal'**
  String get ltRefreshSignal;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Swipe sideways to see all table columns'**
  String get ltSwipeHint;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get ltColDelegate;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get ltColBranch;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get ltColAttendance;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Zone'**
  String get ltColZone;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get ltColTracking;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Live readings'**
  String get ltColLive;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get ltColActions;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show the delegate\'s live tracking on the map'**
  String get ltShowDelegateOnMap;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get ltUnspecified;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{speed} km/h'**
  String ltSpeedKmh(String speed);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get ltCallPhone;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Message on WhatsApp'**
  String get ltMessageWhatsApp;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show live tracking on the map'**
  String get ltShowLiveOnMap;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Request a location update'**
  String get ltRequestLocation;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Today\'s route'**
  String get ltRouteToday;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} points'**
  String ltPointsCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{distance} km'**
  String ltDistanceKm(String distance);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Center the route and delegate'**
  String get ltCenterRouteAndDelegate;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Close route'**
  String get ltCloseRoute;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delegates ({count})'**
  String ltDelegatesCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Present delegates ({count})'**
  String ltPresentDelegatesCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Branch: {branch}'**
  String ltMarkerBranch(String branch);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Safe radius: {meters} m'**
  String ltMarkerRadius(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Starting point'**
  String get ltMarkerStart;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Outside the zone by {meters} m'**
  String ltMarkerOutside(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Offline / not checked in'**
  String get ltMarkerOffline;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside the zone ({meters} m)'**
  String ltMarkerInside(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Center the local area'**
  String get ltCenterLocal;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Refresh now'**
  String get ltRefreshNow;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Present delegates'**
  String get ltPresentDelegates;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'{count} delegates checked in today'**
  String ltCheckedInToday(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Search by name or branch...'**
  String get ltPanelSearchHint;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String ltAllCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside ({count})'**
  String ltInsideCountShort(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Outside ({count})'**
  String ltOutsideCountShort(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Offline ({count})'**
  String ltOfflineCount(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No delegate has checked in today yet'**
  String get ltNoCheckInsYet;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No results match the search'**
  String get ltNoSearchResults;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Refresh list'**
  String get ltRefreshList;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Outside zone ({meters} m)'**
  String ltOutsideZoneMeters(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Inside zone ({meters} m)'**
  String ltInsideZoneMeters(int meters);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Call the delegate ({phone})'**
  String ltCallDelegate(String phone);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Locate on the map'**
  String get ltLocateOnMap;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Color guide'**
  String get ltColorGuide;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delete photo permission?'**
  String get sppDeleteTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delete the photo permission for \"{company}\" for good?\n\nThis permission and every field photo uploaded under it will be deleted permanently. This can\'t be undone.'**
  String sppDeleteBody(String company);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get sppDeleteForever;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Company\'s monthly photo archive'**
  String get sppMonthlyArchiveTooltip;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Display photos and reports'**
  String get sppHeaderTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Document field displays and follow delegates\' reports'**
  String get sppHeaderSubtitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get sppTakePhoto;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Monthly archive'**
  String get sppMonthlyArchive;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String sppFilterAll(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Active ({count})'**
  String sppFilterActive(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Pending ({count})'**
  String sppFilterPending(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Expired ({count})'**
  String sppFilterExpired(int count);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tap refresh to load the data.'**
  String get sppPullToLoad;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Request photo permission'**
  String get sppRequestPermission;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No permissions match this filter'**
  String get sppNoMatch;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No photo permissions yet'**
  String get sppEmptyTitle;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Tap the button below to request a new permission for your company.'**
  String get sppEmptyMessage;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get sppStatusApproved;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get sppStatusRejected;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get sppStatusPending;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get sppEnabled;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get sppDisabled;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Allowed period ({days} days):'**
  String sppAllowedPeriod(int days);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'From: {start}  -  To: {end}'**
  String sppDateRange(String start, String end);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Section: {department}'**
  String sppDepartment(String department);

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Delete permission permanently'**
  String get sppDeleteTooltip;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Permission actions:'**
  String get sppActions;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'View photos'**
  String get sppViewPhotos;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'This company already has an active or pending photo permission. You can\'t send a new request until the current one ends.'**
  String get sppAlreadyActive;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Approved branches ({count})'**
  String sppApprovedBranches(int count);

  /// TAS-856: branch label on a pending or rejected photo permission card.
  ///
  /// In en, this message translates to:
  /// **'Requested branches ({count})'**
  String sppRequestedBranches(int count);

  /// No description provided for @sppNoRequestedBranches.
  ///
  /// In en, this message translates to:
  /// **'No requested branches'**
  String get sppNoRequestedBranches;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'No approved branches'**
  String get sppNoApprovedBranches;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get sppShowLess;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get sppShowMore;

  /// TAS-730 live tracking / photo permissions
  ///
  /// In en, this message translates to:
  /// **', '**
  String get listSeparator;

  /// No description provided for @reqToTimeAfterFrom.
  ///
  /// In en, this message translates to:
  /// **'The end time must be after the start time'**
  String get reqToTimeAfterFrom;

  /// No description provided for @hrExcuseApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve request'**
  String get hrExcuseApprove;

  /// TAS-756: an excuse (late arrival, early leave, absence) approved
  ///
  /// In en, this message translates to:
  /// **'Request for \"{name}\" approved'**
  String hrExcuseApprovedSnack(String name);

  /// No description provided for @hrExcuseApproveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t approve the request: {error}'**
  String hrExcuseApproveFailed(String error);

  /// No description provided for @hrExcuseRejectedSnack.
  ///
  /// In en, this message translates to:
  /// **'Request of \"{name}\" rejected'**
  String hrExcuseRejectedSnack(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get supDelAllStatusesHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'All chains ({count})'**
  String supDelAllChainsCount(int count);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'All statuses ({count})'**
  String supDelAllStatusesCount(int count);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Follow up approval requests and new delegates (pending / approved)'**
  String get supDelFollowUpRequests;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate actions'**
  String get supDelActionsTooltip;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Suspend delegate'**
  String get supDelSuspendTitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Reactivate delegate'**
  String get supDelReactivateTitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Suspend delegate \"{name}\"?\n\nThe delegate\'s account will be suspended and signed out. If there is another suspension on it (such as an expired subscription), it stays suspended until every suspension reason is lifted.'**
  String supDelSuspendBody(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Reactivate delegate \"{name}\"?\n\nOnly the management suspension will be lifted. If the delegate is suspended for another reason (such as an expired subscription), they stay suspended.'**
  String supDelReactivateBody(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Confirm suspend'**
  String get supDelConfirmSuspend;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Confirm reactivation'**
  String get supDelConfirmReactivate;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'This delegate is outside your scope.'**
  String get supDelOutOfScope;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'You can\'t lift this suspension.'**
  String get supDelHoldNotAllowed;

  /// TAS-721 setDelegateHold rejected: legacy admin_suspend with an unknown reason
  ///
  /// In en, this message translates to:
  /// **'This is an old suspension with an unknown reason. Only technical support or the system admin can lift it.'**
  String get supDelHoldSeededNotAllowed;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'This suspension doesn\'t exist. The delegate is still suspended for another reason.'**
  String get supDelHoldMissingStillSuspended;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'This suspension doesn\'t exist on the delegate\'s account.'**
  String get supDelHoldMissing;

  /// TAS-826 setDelegateHold rejected: caller not allowed
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to suspend or reactivate this delegate.'**
  String get supDelHoldNoPermission;

  /// TAS-826 setDelegateHold rejected: caller_inactive
  ///
  /// In en, this message translates to:
  /// **'Your account is inactive.'**
  String get supDelHoldCallerInactive;

  /// TAS-826 setDelegateHold rejected: status_not_actionable
  ///
  /// In en, this message translates to:
  /// **'This delegate\'s status can\'t be changed right now.'**
  String get supDelHoldStatusNotActionable;

  /// TAS-826 setDelegateHold failed for any other reason
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t complete the action. Try again.'**
  String get supDelHoldFailed;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate suspended.'**
  String get supDelSuspendedDone;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Management suspension lifted. The delegate is still suspended for another reason.'**
  String get supDelAdminHoldLiftedStillSuspended;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate reactivated.'**
  String get supDelReactivatedDone;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Force sign-out'**
  String get supDelForceLogoutTitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Force delegate \"{name}\" to sign out?\n\nThey will be taken back to the sign-in screen to enter their phone number and ID number, to verify their current company and update their details.'**
  String supDelForceLogoutBody(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Confirm force sign-out'**
  String get supDelForceLogoutConfirm;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate \"{name}\" was signed out.'**
  String supDelForceLogoutDone(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Force sign-out failed'**
  String get supDelForceLogoutFailed;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'This delegate is not in this company.'**
  String get supDelForceLogoutNotFound;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'You are not allowed to force this delegate to sign out.'**
  String get supDelForceLogoutNotAllowed;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'Sign in again, then try again.'**
  String get supDelForceLogoutSignIn;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'This delegate\'s details are incomplete, so they cannot be signed out.'**
  String get supDelForceLogoutMissingData;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'Something went wrong on the server. Try again.'**
  String get supDelForceLogoutRetry;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'Could not end the session. Check your internet connection.'**
  String get supDelForceLogoutNetwork;

  /// TAS-871: force sign-out failure
  ///
  /// In en, this message translates to:
  /// **'This service is not available yet. Try again later.'**
  String get supDelForceLogoutServiceMissing;

  /// TAS-807: the forced sign-out reached only the admin's copy (the person match did not run)
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" was signed out of this copy only: the national ID is missing or does not match.'**
  String supDelForceLogoutSingleCopy(String name);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Linked chains and organizations ({count})'**
  String supDelLinkedChainsCount(int count);

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get supDelPrimaryChip;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get supDelMenuEdit;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Name, mobile or photos'**
  String get supDelMenuEditHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Add penalty'**
  String get supDelMenuPenalty;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Issued at once and deducted from salary'**
  String get supDelMenuPenaltyHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Suspend delegate'**
  String get supDelMenuSuspend;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Suspends the account and signs it out'**
  String get supDelMenuSuspendHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Reactivate'**
  String get supDelMenuReactivate;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Lifts the management suspension only'**
  String get supDelMenuReactivateHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Force sign-out'**
  String get supDelMenuForceLogout;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'To verify the company'**
  String get supDelMenuForceLogoutHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Request deletion'**
  String get supDelMenuDeleteRequest;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Ask top management to delete the delegate permanently'**
  String get supDelMenuDeleteRequestHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Edit delegate details'**
  String get editDlgTitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get editDlgFallbackName;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get editDlgNameRequired;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get editDlgPhoneLabel;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'The number is refused if another delegate already uses it'**
  String get editDlgPhoneHelper;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Mobile number is required'**
  String get editDlgPhoneRequired;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Mobile number is incomplete'**
  String get editDlgPhoneIncomplete;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Personal photo'**
  String get editDlgPersonalPhoto;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Choosing a new photo replaces the current one right away'**
  String get editDlgPersonalPhotoHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'ID card, front'**
  String get editDlgIdFront;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Front side of the ID card'**
  String get editDlgIdFrontHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'ID card, back'**
  String get editDlgIdBack;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Back side of the ID card'**
  String get editDlgIdBackHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'ID number'**
  String get editDlgIdNumber;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get editDlgNotAvailable;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'The ID number can\'t be changed directly. Send a request to top management or technical support for approval.'**
  String get editDlgIdLockedNote;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Request ID number change'**
  String get editDlgRequestIdChange;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get editDlgSaving;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get editDlgChoose;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed.'**
  String get editDlgNoChanges;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload the photos. Try again.'**
  String get editDlgImagesFailed;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate changes saved in all chains.'**
  String get editDlgSaved;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the changes. Try again.'**
  String get editDlgSaveFailed;

  /// TAS-754 supervisor Delegates tab: text fields saved, photo upload failed
  ///
  /// In en, this message translates to:
  /// **'Name and mobile number saved, but the photos couldn\'t be uploaded. Try uploading them again.'**
  String get editDlgTextSavedImagesFailed;

  /// TAS-754 supervisor Delegates tab: picked photo is empty
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the photo.'**
  String get editDlgImageUnreadable;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'ID number change request sent to top management.'**
  String get editDlgIdRequestSent;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Delegate deletion request sent to top management (Super Admin) for approval.'**
  String get delDlgSent;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Request to delete the delegate'**
  String get delDlgTitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Send a formal request to top management to approve the permanent deletion'**
  String get delDlgSubtitle;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Once sent, a Super Admin reviews the request. If it is approved, the delegate and all their data are deleted from every chain.'**
  String get delDlgInfo;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Reason for deletion (optional)'**
  String get delDlgReasonLabel;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Write the reason (for example: end of contract, resignation, violation...)'**
  String get delDlgReasonHint;

  /// TAS-754 supervisor Delegates tab
  ///
  /// In en, this message translates to:
  /// **'Send deletion request'**
  String get delDlgSubmit;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'{company} official'**
  String afContactOfficial(String company);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company supervisor'**
  String get afCompanySupervisor;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Direct supervisor of the delegate'**
  String get afDirectSupervisorOfDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Direct supervisor'**
  String get afDirectSupervisor;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company admin'**
  String get afCompanyAdmin;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company Supervisors & Contacts'**
  String get afContactsSheetTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company: {company} ({count} numbers)'**
  String afContactsSheetCompany(String company, int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Available numbers ({count})'**
  String afContactsSheetCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get afClose;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get afContactAvatarFallback;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get afCall;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get afWhatsApp;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Fetching company contacts...'**
  String get afFetchingContacts;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No contact numbers found for supervisors of ({company}).'**
  String afNoContactsForCompany(String company);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No supervisor contacts found for this company.'**
  String get afNoContacts;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Call Delegate'**
  String get afCallDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Calling supervisor ({name}): {phone}'**
  String afCallingSupervisor(String name, String phone);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'There are no logs to export right now'**
  String get afNoLogsToExport;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No.'**
  String get afCsvIndex;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegate name'**
  String get afCsvDelegateName;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get afCsvPhone;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Device used'**
  String get afCsvDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company name'**
  String get afCsvCompany;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Detected branch'**
  String get afCsvBranch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Attempt date and time'**
  String get afCsvAttemptTime;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Detected coordinates (Lat, Lng)'**
  String get afCsvCoords;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get afCsvLat;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get afCsvLng;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Google Maps link'**
  String get afCsvMapLink;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Actual internet connection location (ISP & Location)'**
  String get afCsvNetwork;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get afCsvIp;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Action type'**
  String get afCsvActionType;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Detection status'**
  String get afCsvStatus;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Blocked (Fake GPS)'**
  String get afCsvStatusBlocked;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Fake GPS Audit Report - {date}'**
  String afCsvShareText(String date);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'An error occurred while exporting the file: {error}'**
  String afExportError(String error);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Not specified'**
  String get afUnspecified;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get afUnknown;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Could not identify the delegate'**
  String get afDelegateIdMissing;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unbind device'**
  String get afUnbindDeviceTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to unbind the device of delegate \"{name}\"?'**
  String afUnbindDeviceConfirm(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'The delegate can bind the new device automatically at the next sign-in.'**
  String get afUnbindDeviceInfo;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get afCancel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Confirm unbind'**
  String get afConfirmUnbind;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'The device of delegate \"{name}\" was unbound. They can now sign in from the new phone.'**
  String afUnbindDeviceDone(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'An error occurred while unbinding: {error}'**
  String afUnbindDeviceError(String error);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Could not identify the security log'**
  String get afLogIdMissing;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delete security log'**
  String get afDeleteLogTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete the security violation log of delegate \"{name}\"?'**
  String afDeleteLogConfirm(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Confirm delete'**
  String get afConfirmDelete;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'The security log was deleted'**
  String get afDeleteLogDone;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'An error occurred while deleting: {error}'**
  String afDeleteLogError(String error);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unspecified device'**
  String get afUnspecifiedDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{one day (1)} =2{two days (2)} other{{count} days}}'**
  String afDaysCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'A location spoofing attempt (Fake GPS) was detected from device ({device})'**
  String afIncidentDetected(String device);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **' during {action}'**
  String afIncidentDuring(String action);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **' at branch {branch}'**
  String afIncidentAtBranch(String branch);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **' on {date}'**
  String afIncidentOnDate(String date);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **', with the internet connection detected from ({location})'**
  String afIncidentNetwork(String location);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **', with location spoofing recorded for the delegate on separate days: {days}'**
  String afIncidentDays(String days);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **', and the coordinates were intercepted and the incident recorded in the security log.'**
  String get afIncidentEnd;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Security & Anti-Fraud Logs'**
  String get afTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get afRefresh;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get afExportExcel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Results for \"{query}\" ({count} items)'**
  String afSearchResults(String query, int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get afClear;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Detected Violations ({count})'**
  String afDetectedViolations(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Security Log Clean'**
  String get afLogClean;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No Fake Location / mock GPS attempts match your current filter.'**
  String get afLogCleanBody;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Anti-Fraud & Security Monitor'**
  String get afMonitorTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Real-time mock GPS & device fingerprint tracking'**
  String get afMonitorSubtitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Total Attempts'**
  String get afStatTotal;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get afStatToday;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegates'**
  String get afStatDelegates;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get afStatDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegate / User'**
  String get afColDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Branch & Company'**
  String get afColBranch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Device & Network'**
  String get afColDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Attempt & Location'**
  String get afColAttempt;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get afColActions;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unspecified delegate'**
  String get afUnspecifiedDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get afUnknownDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get afBlocked;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Action: {action}'**
  String afOperation(String action);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'View on Map'**
  String get afViewOnMap;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Call Company Supervisor ({company})'**
  String afCallCompanySupervisor(String company);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get afTheCompany;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'WhatsApp Delegate'**
  String get afWhatsAppDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Issue Penalty'**
  String get afIssuePenalty;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unbind Device'**
  String get afUnbindDelegateDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delete Log'**
  String get afDeleteLog;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Device used: {device}'**
  String afDeviceUsed(String device);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Branch: {branch}'**
  String afBranchLabel(String branch);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Company: {company}'**
  String afCompanyLabel(String company);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Attempt time: '**
  String get afAttemptTimeLabel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Detected coordinates: '**
  String get afCoordsLabel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Show on map'**
  String get afShowOnMap;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Actual internet connection: '**
  String get afNetworkLabel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Action type: '**
  String get afActionTypeLabel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Fraud Violations'**
  String get afTabViolations;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Device Binding'**
  String get afTabDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Audit Sections'**
  String get afSectionsTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Violations & Devices'**
  String get afSectionsSubtitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Search delegate, company, branch, or device...'**
  String get afSearchHint;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get afClearSearch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get afRunSearch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Filter branches'**
  String get afFilterBranches;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All Detected Branches'**
  String get afAllDetectedBranches;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All Branches ({count})'**
  String afAllBranchesCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegate device lock and binding'**
  String get afBindingTitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Each delegate account is bound to its approved phone to stop account sharing'**
  String get afBindingSubtitle;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Bound'**
  String get afStatBound;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get afStatAvailable;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unbind requests'**
  String get afStatUnbindRequests;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Search name, phone, or device...'**
  String get afDeviceSearchHintRequests;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Search name, phone, company, or device...'**
  String get afDeviceSearchHintAll;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get afSearch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Results for \"{query}\" ({count} requests)'**
  String afDeviceSearchResultsRequests(String query, int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Results for \"{query}\" ({count} delegates)'**
  String afDeviceSearchResultsDelegates(String query, int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unbind requests ({count})'**
  String afUnbindRequestsCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String afPendingCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Bound devices ({count})'**
  String afBoundDevicesCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Bound devices'**
  String get afBoundDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Devices available to bind ({count})'**
  String afAvailableDevicesCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Devices available to bind'**
  String get afAvailableDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All delegates and devices ({count})'**
  String afAllDelegatesDevicesCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All delegates and devices'**
  String get afAllDelegatesDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Unbind requests under review ({count})'**
  String afUnbindRequestsUnderReview(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Action required'**
  String get afNeedsAction;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'There are no pending unbind requests'**
  String get afNoPendingUnbind;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No unbind requests match the search'**
  String get afNoMatchingUnbind;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All delegate accounts and devices are in order. You can browse and manage the full device list.'**
  String get afAllDevicesRegular;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Browse all delegates and devices'**
  String get afBrowseAllDelegates;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Loading delegate device data...'**
  String get afLoadingDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Tap to load delegate device data'**
  String get afTapToLoadDevices;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Load data now'**
  String get afLoadNow;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegates and device status ({count})'**
  String afDelegatesListCount(int count);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Refresh delegate data'**
  String get afRefreshDelegates;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'No delegates match the search'**
  String get afNoMatchingDelegates;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get afDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Currently bound device: '**
  String get afBoundNow;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Requested new device: '**
  String get afRequestedDevice;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String afReason(String reason);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Request date: {date}'**
  String afRequestDate(String date);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'the delegate'**
  String get afTheDelegate;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Approve the device unbind request of \"{name}\"?\n\nThe old device lock is removed and the delegate is notified to sign in from the new device, which is approved automatically.'**
  String afApproveUnbindBody(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Approved: the device of \"{name}\" was unbound'**
  String afApproveUnbindDone(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'An error occurred while unbinding: {error}'**
  String afApproveUnbindError(String error);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reject the unbind request of delegate \"{name}\"?'**
  String afRejectUnbindBody(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Rejection reason (optional)'**
  String get afRejectReasonLabel;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Example: management review is needed first'**
  String get afRejectReasonHint;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'The unbind request of \"{name}\" was rejected'**
  String afRejectUnbindDone(String name);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'An error occurred while rejecting the request: {error}'**
  String afRejectUnbindError(String error);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Bound device: {device}'**
  String afBoundDevice(String device);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Approved on: {date}'**
  String afBoundDate(String date);

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Available to bind: the first phone the delegate signs in from is approved automatically.'**
  String get afAvailableToBind;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Check-in/out'**
  String get afActionCheckInOut;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Check-in/check-out'**
  String get afActionCheckInOutAlt;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Check-in'**
  String get afActionCheckIn;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Check-out'**
  String get afActionCheckOut;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Geofence check'**
  String get afActionGeofenceCheck;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Automatic branch detection'**
  String get afActionAutoBranch;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Sign-in attempt from an unauthorized device'**
  String get afActionUnauthorizedDeviceLogin;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Delegate session ended (single)'**
  String get afActionEndDelegateSession;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'All company sessions ended (bulk)'**
  String get afActionEndCompanySessions;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Emergency sign-out of all delegates (Global Reset)'**
  String get afActionGlobalReset;

  /// TAS-775 anti-fraud audit screen
  ///
  /// In en, this message translates to:
  /// **'Device switch attempt'**
  String get afBranchDeviceSwitchAttempt;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Unbind'**
  String get duApprove;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get duReject;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get duConfirmReject;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Unbind the device?'**
  String get duApproveTitle;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Reject the request?'**
  String get duRejectTitle;

  /// TAS-775 device unbind buttons (DeviceUnbindLabels)
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get duCancel;

  /// TAS-545 approve/reject on an unbind request that is no longer pending
  ///
  /// In en, this message translates to:
  /// **'This request is already closed and needs no decision.'**
  String get duRequestClosed;

  /// TAS-545 status label of an unbind request closed by the server
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get duStatusCancelled;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get photoDeptGeneral;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Canned food'**
  String get photoDeptCanned;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Spices and herbs'**
  String get photoDeptSpices;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Grocery and frozen'**
  String get photoDeptGroceryFrozen;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Sweets'**
  String get photoDeptSweets;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Detergents'**
  String get photoDeptDetergents;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Beauty'**
  String get photoDeptBeauty;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Paper products'**
  String get photoDeptPaper;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Computers and accessories'**
  String get photoDeptComputers;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Clothing and furnishings'**
  String get photoDeptClothingFurnishings;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Household tools and appliances'**
  String get photoDeptHomeAppliances;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Choose the department (photo guidelines)'**
  String get photoReqDepartmentHint;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Start date (today): {date}'**
  String photoReqStartDateToday(String date);

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'End date (automatic): {date}'**
  String photoReqEndDateAuto(String date);

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'The photo permission will apply automatically to all branches of ({chain}) only.'**
  String photoReqAppliesChainBranches(String chain);

  /// TAS-856: the branch scope chip on the photo permission request sheets (count only; the chain name is in the line under it).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 branch} other{{count} branches}}'**
  String photoReqBranchesCount(int count);

  /// TAS-856: submit button of the photo permission request sheets (supervisor and HR); the chain is named in the scope card above.
  ///
  /// In en, this message translates to:
  /// **'Submit for approval'**
  String get photoReqSubmitForApproval;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the chain\'s branches, so the request can\'t be sent. Try again.'**
  String get photoReqBranchesLoadFailed;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'This chain has no branches yet, so a request can\'t be sent.'**
  String get photoReqNoBranches;

  /// TAS-758 photo permission request
  ///
  /// In en, this message translates to:
  /// **'Your photo permission request was sent for approval.'**
  String get photoReqSent;

  /// No description provided for @approverChainAdministration.
  ///
  /// In en, this message translates to:
  /// **'Chain administration'**
  String get approverChainAdministration;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Wrong branch location?'**
  String get branchReportAction;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Wrong branch location?'**
  String get branchReportSheetTitle;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Choose the branch you\'re standing in now. Your supervisor will review the report, and the branch location won\'t change until it\'s reviewed.'**
  String get branchReportSheetIntro;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Nearest to you'**
  String get branchReportNearest;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get branchReportNoteLabel;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'e.g. I\'m standing at the branch entrance'**
  String get branchReportNoteHint;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get branchReportSend;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Choose the branch first'**
  String get branchReportChooseBranch;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Report sent to your supervisor'**
  String get branchReportSent;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'Your location comes from a location-changing app, and your supervisor will see that.'**
  String get branchReportMockedWarning;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'{distance} away, per the system'**
  String branchReportDistance(Object distance);

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'{km} km'**
  String branchReportKm(Object km);

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'{meters} m'**
  String branchReportMeters(Object meters);

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'You already have an open report for this branch. Wait for your supervisor\'s reply.'**
  String get branchReportAlreadyOpen;

  /// TAS-769 branch location report sheet
  ///
  /// In en, this message translates to:
  /// **'The report wasn\'t sent. Check your internet connection and try again.'**
  String get branchReportFailed;

  /// TAS-683 settings switch: share usage statistics (Firebase Analytics)
  ///
  /// In en, this message translates to:
  /// **'Share usage statistics'**
  String get usageAnalyticsTitle;

  /// TAS-683 settings switch hint
  ///
  /// In en, this message translates to:
  /// **'Statistics about how the app is used, to help us improve it. Never your name, phone number or location.'**
  String get usageAnalyticsSubtitle;

  /// TAS-683 privacy policy section title: usage statistics
  ///
  /// In en, this message translates to:
  /// **'Usage statistics'**
  String get privacyUsageAnalytics;

  /// TAS-683 privacy policy section: what Firebase Analytics collects
  ///
  /// In en, this message translates to:
  /// **'The store version of the app sends usage statistics with Google Analytics for Firebase: which screens are opened, whether sign-in, check-in, check-out and syncing succeeded, and which kind of notification was opened. With them go your account type (for example delegate or HR) and a coded value of your company, used only to group the numbers. It never sends your name, phone number, national ID, location or branch, and no advertising identifier. You can turn this off at any time in Settings, «Share usage statistics».'**
  String get privacyUsageAnalyticsDesc;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Request sent to add 1 chain to the company.} other{Request sent to add {count} chains to the company.}} Once approved, their branches show for every active delegate with a paid subscription.'**
  String adminHomeChainsRequested(int count);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Today\'s check-in and check-out log'**
  String get adminAttSheetTitle;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Present today ({count})'**
  String adminAttSheetCheckedIn(int count);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Absent today ({count})'**
  String adminAttSheetAbsent(int count);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'All delegates ({count})'**
  String adminAttSheetTotal(int count);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or phone number...'**
  String get adminAttSheetSearchHint;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'No delegates match this search'**
  String get adminAttSheetEmpty;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Phone: {phone}'**
  String adminAttSheetPhone(String phone);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get adminAttSheetPresent;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Check-in: {time}'**
  String adminAttSheetCheckIn(String time);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Check-out: {time}'**
  String adminAttSheetCheckOut(String time);

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'No check-out yet'**
  String get adminAttSheetNoCheckOut;

  /// TAS-840 supervisor home attendance sheet
  ///
  /// In en, this message translates to:
  /// **'Branch: '**
  String get adminAttSheetBranchPrefix;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Awaiting branches marketing manager approval'**
  String get penaltyStatusLabelPendingBranchesMarketing;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Rejected by the branches marketing manager'**
  String get penaltyStatusLabelRejectedByBranchesMarketing;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Awaiting general manager approval'**
  String get penaltyStatusLabelPendingGeneralManager;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Rejected by the general manager'**
  String get penaltyStatusLabelRejectedByGeneralManager;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Issued and approved'**
  String get penaltyStatusLabelIssued;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Notified'**
  String get penaltyStatusLabelAcknowledged;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Deducted'**
  String get penaltyStatusLabelDeducted;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Under dispute'**
  String get penaltyStatusLabelDisputed;

  /// TAS-836 penalty status label on cards
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get penaltyStatusLabelCancelled;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delegate approvals and requests'**
  String get dsrTitleAdmin;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delegate registration and subscription requests'**
  String get dsrTitleStaff;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Financial and inventory report'**
  String get dsrFinancialReportTooltip;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Company dues'**
  String get dsrCompanyBillingTooltip;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not load the requests. Try again.'**
  String get dsrLoadError;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String dsrFilterAll(String count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Pending {count}'**
  String dsrFilterPending(String count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approved {count}'**
  String dsrFilterApproved(String count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Rejected {count}'**
  String dsrFilterRejected(String count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Search by delegate, company, or phone...'**
  String get dsrSearchHint;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Total: {count}'**
  String dsrTotal(String count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No matching results'**
  String get dsrEmptySearchTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Try another name or phone number'**
  String get dsrEmptySearchSubtitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No pending subscription requests'**
  String get dsrEmptyPendingTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'All registered delegate requests have been reviewed'**
  String get dsrEmptyPendingSubtitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No approved requests'**
  String get dsrEmptyApprovedTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No requests have been approved in this cycle yet'**
  String get dsrEmptyApprovedSubtitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No rejected requests'**
  String get dsrEmptyRejectedTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The rejected requests list is empty'**
  String get dsrEmptyRejectedSubtitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No subscription requests'**
  String get dsrEmptyAllTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No registration requests have been submitted yet'**
  String get dsrEmptyAllSubtitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Show all requests'**
  String get dsrShowAll;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve national ID change'**
  String get dsrApproveNid;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject national ID change'**
  String get dsrRejectNid;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Change the national ID of delegate \"{name}\" from {from} to {to}? All company records will be updated after a duplicate check.'**
  String dsrNidApproveBody(String name, String from, String to);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject the national ID change request of delegate \"{name}\" (proposed: {proposed}).'**
  String dsrNidRejectBody(String name, String proposed);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Write the rejection reason here...'**
  String get dsrRejectReasonHint;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Rejection reason'**
  String get dsrRejectReasonLabel;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Please enter the rejection reason'**
  String get dsrRejectReasonRequired;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get dsrCancel;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve change'**
  String get dsrApproveChange;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Confirm rejection'**
  String get dsrConfirmReject;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve documents'**
  String get dsrApproveDocs;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject documents'**
  String get dsrRejectDocs;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve {docs} of delegate \"{name}\". If the ID card changed, the delegate can sign in again.'**
  String dsrDocsApproveBody(String docs, String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject {docs} of delegate \"{name}\". The supervisor can upload others.'**
  String dsrDocsRejectBody(String docs, String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Documents approved.'**
  String get dsrDocsApproved;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Documents rejected.'**
  String get dsrDocsRejected;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not complete the review. Try again.'**
  String get dsrReviewFailed;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The new national ID was approved and updated in all chains.'**
  String get dsrNidApproved;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The national ID change request was rejected.'**
  String get dsrNidRejected;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Confirm permanent delegate deletion'**
  String get dsrDeleteConfirmTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Confirm approval'**
  String get dsrApproveConfirmTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve the delete request for delegate \"{name}\" sent by supervisor {supervisor}?\n\n⚠️ Warning: the delegate and all their data and records will be permanently deleted from the database and the system. This cannot be undone.\n\n'**
  String dsrDeleteConfirmBody(String name, String supervisor);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delete reason: {reason}'**
  String dsrDeleteReason(String reason);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'the renewal of {name}'**
  String dsrSubjectRenewal(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'delegate \"{name}\"'**
  String dsrSubjectDelegate(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve {subject} by deducting from the account of company {company}?\n\nThe approximate amount is {amount} for cycle {cycle}; the server calculates the final prorated amount and adds it to the company dues. The delegate is activated right after the approval.'**
  String dsrCompanyDeductionConfirmBody(
    String subject,
    String company,
    String amount,
    String cycle,
  );

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve adding delegate \"{name}\" to chain \"{org}\"? (No fee: one subscription covers every chain)\n\n'**
  String dsrAddOrgConfirmBody(String name, String org);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve delegate \"{name}\" and activate the subscription of {amount} ({months}, {payment}) until the end of cycle {cycle}?\n\n'**
  String dsrApproveConfirmBody(
    String name,
    String amount,
    String months,
    String payment,
    String cycle,
  );

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment method: {method}'**
  String dsrPaymentMethodLine(String method);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **' (code: {code})'**
  String dsrReceiptCodeSuffix(String code);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Confirm permanent deletion'**
  String get dsrConfirmDelete;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve company deduction'**
  String get dsrApproveCompanyDeduction;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve and activate'**
  String get dsrApproveActivate;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delegate {name} was permanently deleted from the system.'**
  String dsrDeletedSuccess(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delegate {name} was approved and the account activated!'**
  String dsrApprovedSuccess(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Finish the delegate approval'**
  String get dsrFollowUpTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get dsrClose;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get dsrRetry;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The delegate account details were completed.'**
  String get dsrFollowUpDone;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject the delegate delete request'**
  String get dsrRejectDeleteTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject the delegate request'**
  String get dsrRejectRequestTitle;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Please explain why the delete request for delegate \"{name}\" is rejected:'**
  String dsrRejectDeleteBody(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Please explain why the request of delegate \"{name}\" is rejected:'**
  String dsrRejectRequestBody(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The delete request for delegate {name} was rejected.'**
  String dsrDeleteRejectedSuccess(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The request was rejected and the supervisor was told the reason.'**
  String get dsrRejectedSuccess;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not load the image'**
  String get dsrImageLoadFailed;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Request to permanently delete a delegate from the system'**
  String get dsrDeleteBanner;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The supervisor replaced {docs}; awaiting review'**
  String dsrDocReuploadBanner(String docs);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'National ID change request: {from} to {to}'**
  String dsrNidBanner(String from, String to);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Request to join another chain: {from} ➔ {to}'**
  String dsrAddOrgBanner(String from, String to);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Current organization'**
  String get dsrCurrentOrg;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delete request from the supervisor with no extra reason'**
  String get dsrDeleteNoReason;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'ID card front'**
  String get dsrIdFront;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'ID card back'**
  String get dsrIdBack;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Profile photo'**
  String get dsrProfilePhoto;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment receipt'**
  String get dsrPaymentReceipt;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'National ID card (front) - {name}'**
  String dsrIdFrontOf(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'National ID card (back) - {name}'**
  String dsrIdBackOf(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Profile photo - {name}'**
  String dsrProfilePhotoOf(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment receipt - {name}'**
  String dsrPaymentReceiptOf(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Edit request details'**
  String get dsrEditRequest;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The delegate was permanently deleted{by}!'**
  String dsrStatusDeleteDone(String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'New national ID approved{by}'**
  String dsrStatusNidApproved(String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Documents approved{by}'**
  String dsrStatusDocsApproved(String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The delegate was approved and activated{by}!'**
  String dsrStatusActivated(String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Delete request rejected: {reason}{by}'**
  String dsrStatusDeleteRejected(String reason, String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Request rejected: {reason}{by}'**
  String dsrStatusRejected(String reason, String by);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No reason'**
  String get dsrNoReason;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not open the payment page. Try again.'**
  String get dsrPaymentStartFailed;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Free (2026 record)'**
  String get dsrChipFreePromo;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Company deduction'**
  String get dsrChipCompanyDeduction;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'InstaPay'**
  String get dsrChipInstaPay;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'View the InstaPay transfer notice'**
  String get dsrInstaPayReceiptTooltip;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'InstaPay transfer notice - {name}'**
  String dsrInstaPayReceiptOf(String name);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Online payment via Paymob'**
  String get dsrChipPaymob;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'EGP {amount}'**
  String dsrAmountEgp(String amount);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month} other{{count} months}}'**
  String dsrMonthsCount(int count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'{count} mo'**
  String dsrMonthsShort(int count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'E-receipt'**
  String get dsrChipBranchReceipt;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String dsrReceiptCode(String code);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'View the e-receipt'**
  String get dsrViewReceiptTooltip;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'E-receipt - code {code}'**
  String dsrReceiptOf(String code);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Pending deletion'**
  String get dsrBadgePendingDelete;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get dsrBadgeDeleted;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get dsrBadgeRejected;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get dsrBadgeCancelled;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get dsrBadgeExpired;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Awaiting online payment'**
  String get dsrBadgeAwaitingPaymob;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment failed'**
  String get dsrBadgePaymentFailed;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Paid — awaiting approval'**
  String get dsrBadgePaidAwaitingApproval;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Paid — needs review: {reason}'**
  String dsrBadgePaidNeedsReview(String reason);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get dsrBadgePending;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get dsrBadgeApproved;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Awaiting online payment. It cannot be approved before the payment is confirmed.'**
  String get dsrWaitPaymob;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Company deduction: awaiting the super admin approval; the amount is added to the company account after the approval.'**
  String get dsrWaitCompanyDeduction;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The renewal request is approved automatically after the online payment is confirmed.'**
  String get dsrWaitRenewal;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The request is pending, awaiting review and approval.'**
  String get dsrWaitReview;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approve permanent deletion'**
  String get dsrApproveDelete;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject delete request'**
  String get dsrRejectDelete;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Reject request'**
  String get dsrRejectRequest;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Pay now'**
  String get dsrPayNow;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'A payment page is already open; you can try again after {time}'**
  String dsrPayWait(String time);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Deduction from the company account'**
  String get dsrPmCompanyDeduction;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'InstaPay transfer'**
  String get dsrPmInstaPay;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'E-receipt from branch marketing'**
  String get dsrPmBranchReceipt;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Free (2026 record)'**
  String get dsrPmFreePromotion;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Online payment (Paymob)'**
  String get dsrPmPaymob;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No fee (included in the delegate subscription)'**
  String get dsrPmNotRequired;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Free (base chain)'**
  String get dsrPmFreeChain;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Awaiting payment'**
  String get dsrPsPending;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get dsrPsPaid;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment failed'**
  String get dsrPsFailed;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Free (2026 record)'**
  String get dsrPsWaived;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'No fee'**
  String get dsrPsNotRequired;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get dsrPsExpired;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment refunded'**
  String get dsrPsRefunded;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Payment voided'**
  String get dsrPsVoided;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'ID card'**
  String get dsrDocIdCard;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'profile photo'**
  String get dsrDocPersonalPhoto;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'payment receipt'**
  String get dsrDocPaymentReceipt;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'documents'**
  String get dsrDocsGeneric;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Renewal request (1 delegate)} other{Renewal request ({count} delegates)}}'**
  String dsrRenewalHead(int count);

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Company deduction • awaiting the super admin approval'**
  String get dsrRenewalCompanyDeductionTail;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Approved automatically after the payment'**
  String get dsrRenewalAutoTail;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Renewal requests are approved automatically after the online payment (Paymob) is confirmed; they need no manual approval.'**
  String get dsrFailRenewalAuto;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The delegate cannot be approved before the subscription payment (Paymob) is confirmed.'**
  String get dsrFailPaymentNotSettled;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'You cannot request a chain that is not available. Refresh the page and choose another chain.'**
  String get dsrFailChainUnavailable;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Adding another chain can be approved only for a delegate with an active subscription in the company. Coverage is one: renew the subscription once, then add the chain for free.'**
  String get dsrFailAddOrgNeedsSubscription;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not register the company in the new chain: you do not have access to every requested chain.'**
  String get dsrFailRegisterCompanyDenied;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not approve the request and nothing was saved. Make sure the request is still under review. If the delegate has many documents under review, the super admin approves it.'**
  String get dsrFailApprovalDenied;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not approve adding the chain because the national ID on the request does not match the delegate\'s current ID. Try again after updating the ID, or approve it from a super admin account.'**
  String get dsrFailAddOrgStaleId;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'The request was approved and the delegate activated, but the account details could not be completed. Tap \"Retry\".'**
  String get dsrFailFollowUp;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not complete the delegate account details. Try again.'**
  String get dsrFailFollowUpRetry;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not approve the delegate request. Try again.'**
  String get dsrFailApprove;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not reject the request. Try again.'**
  String get dsrFailReject;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not approve the company deduction request.'**
  String get dsrFailCompanyDeduction;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not delete the delegate. Try again.'**
  String get dsrFailDelete;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Could not reject the delete request. Try again.'**
  String get dsrFailDeleteReject;

  /// TAS-838 delegate subscription requests screen
  ///
  /// In en, this message translates to:
  /// **'Paid — needs review'**
  String get dsrBadgePaidNeedsReviewNoReason;

  /// TAS-838 delegate subscription requests screen: joins two document names
  ///
  /// In en, this message translates to:
  /// **'{first} and {next}'**
  String dsrDocsJoinPair(String first, String next);

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Confirm your mobile number'**
  String get phoneOtpTitle;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code sent to'**
  String get phoneOtpSentTo;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get phoneOtpEnterCode;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get phoneOtpResend;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{Resend in 1 second} other{Resend in {seconds} seconds}}'**
  String phoneOtpResendIn(int seconds);

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'The code is not correct. Try again.'**
  String get phoneOtpInvalidCode;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'The code has expired. Resend it, then enter the new code.'**
  String get phoneOtpExpired;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'This number is linked to another account. It can\'t be linked to this one.'**
  String get phoneOtpAlreadyInUse;

  /// TAS-541: the login phone was not moved to this account yet; a new sign-in fixes it.
  ///
  /// In en, this message translates to:
  /// **'Please sign in again.'**
  String get phoneOtpRetrySignIn;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Your session has ended. Sign in again.'**
  String get phoneOtpNotSignedIn;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t verify the number. Try again.'**
  String get phoneOtpGeneric;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the verification code. Try again.'**
  String get phoneOtpSendFailed;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get otpConfirm;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Two-step verification'**
  String get twoStepTitle;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app (such as Google Authenticator).'**
  String get totpCodeHint;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code'**
  String get totpCodeLengthError;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'The verification code is not correct. Check the current code in your authenticator app and try again.'**
  String get totpInvalidCode;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Verification timed out. Go back and enter your password again.'**
  String get totpSessionExpired;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'For your account\'s security, sign out and sign in again, then turn on two-step verification.'**
  String get totpRecentLogin;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t verify the code right now. Check your internet connection and try again.'**
  String get totpGenericError;

  /// TAS-1054 two-step verification: account email not verified
  ///
  /// In en, this message translates to:
  /// **'Verify your account\'s email before turning on two-step verification. Send the verification link, open it from your inbox, then tap “I\'ve verified it”.'**
  String get totpEmailUnverified;

  /// TAS-1054 two-step verification: account email not verified
  ///
  /// In en, this message translates to:
  /// **'Send verification link'**
  String get totpSendVerificationEmail;

  /// TAS-1054 two-step verification: account email not verified
  ///
  /// In en, this message translates to:
  /// **'We sent a verification link to your email. Open it, then tap “I\'ve verified it”.'**
  String get totpVerificationEmailSent;

  /// TAS-1054 two-step verification: account email not verified
  ///
  /// In en, this message translates to:
  /// **'I\'ve verified it'**
  String get totpEmailVerifiedRetry;

  /// TAS-1054 two-step verification: account email not verified
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the verification link. Try again in a little while.'**
  String get totpVerificationEmailFailed;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'This account uses a two-step verification method the app doesn\'t support. Please contact technical support.'**
  String get mfaUnsupported;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Required to confirm the password change.'**
  String get totpPasswordChangeSubtitle;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Two-step verification is on. From your next sign-in you\'ll be asked for the code from your authenticator app.'**
  String get totpEnrollDone;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Two-step verification is on for your account.'**
  String get totpEnrollAlreadyOn;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get totpEnrollClose;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'1. Scan this code with your authenticator app (such as Google Authenticator), or copy the key and add it manually.'**
  String get totpEnrollScanStep;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'2. {hint}'**
  String totpEnrollCodeStep(String hint);

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Copy key'**
  String get totpCopySecret;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Key copied'**
  String get totpSecretCopied;

  /// TAS-746 OTP / two-step verification screens
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get totpEnable;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Photo permissions'**
  String get marketingPhotoPermissionsTab;

  /// TAS-936 short bottom bar label for the photo permissions tab; the full name stays in the tooltip
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get marketingPhotoPermissionsNavLabel;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Add branch'**
  String get marketingAddBranch;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Pinned departments ({count})'**
  String marketingPinnedDepartments(int count);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Set floor presence'**
  String get mktFloorStatusTitle;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'The delegate'**
  String get mktTheDelegate;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'On the floor (verified)'**
  String get mktFloorPresentVerified;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'The delegate is present at their spot or stand'**
  String get mktFloorPresentHint;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Not on the floor'**
  String get mktFloorMissing;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Checked in on the app but not actually on the floor'**
  String get mktFloorMissingHint;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Reset (not checked yet)'**
  String get mktFloorReset;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Branch attendance'**
  String get mktBranchAttendanceTitle;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get mktExpandAll;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get mktCollapseAll;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Change date'**
  String get mktChangeDate;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get mktRefresh;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'You haven\'t added any branches yet'**
  String get mktNoBranchesYet;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Add your branches to follow daily attendance'**
  String get mktAddBranchesHint;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Loading names and photos…'**
  String get mktLoadingNamesPhotos;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Last successful sync with the server: {time}'**
  String mktLastSyncAt(String time);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Search by delegate or company name'**
  String get mktSearchDelegateOrCompany;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get mktClearSearch;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Followed branches ({count})'**
  String mktFollowedBranches(int count);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No attendance'**
  String get mktNoAttendance;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'{present} present • {checkedOut} checked out • {verified} of {total} checked'**
  String mktBranchSummary(int present, int checkedOut, int verified, int total);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Export branch sheet (Excel)'**
  String get mktExportBranchSheet;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Remove branch from list'**
  String get mktRemoveBranchFromList;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Branch options'**
  String get mktBranchOptions;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Loading branch data...'**
  String get mktLoadingBranchData;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No delegate in this branch matches the search'**
  String get mktNoDelegateMatchesSearch;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No attendance today'**
  String get mktNoAttendanceToday;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Floor check'**
  String get mktFloorRounds;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'{verified} of {total} ({percent})'**
  String mktCheckedOfTotal(int verified, int total, String percent);

  /// TAS-882: document replace / review failure on the delegate profile (supervisor, super admin, technical support). One key per server or client reason.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t replace delegates\' documents.'**
  String get docReplaceErrNotAllowed;

  /// No description provided for @docReplaceErrOutOfScope.
  ///
  /// In en, this message translates to:
  /// **'This delegate isn\'t in your company\'s scope, so you can\'t replace their documents.'**
  String get docReplaceErrOutOfScope;

  /// No description provided for @docReplaceErrDelegateNotFound.
  ///
  /// In en, this message translates to:
  /// **'This delegate doesn\'t exist, or was deleted.'**
  String get docReplaceErrDelegateNotFound;

  /// No description provided for @docReplaceErrSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'You need to sign in again.'**
  String get docReplaceErrSignInAgain;

  /// No description provided for @docReplaceErrMissingFields.
  ///
  /// In en, this message translates to:
  /// **'Some details are missing from the request. Close the screen and try again.'**
  String get docReplaceErrMissingFields;

  /// No description provided for @docReplaceErrInvalidPath.
  ///
  /// In en, this message translates to:
  /// **'The photo was uploaded to the wrong place. Take it again and upload it.'**
  String get docReplaceErrInvalidPath;

  /// No description provided for @docReplaceErrUnknownDocType.
  ///
  /// In en, this message translates to:
  /// **'This document type isn\'t known. Update the app and try again.'**
  String get docReplaceErrUnknownDocType;

  /// No description provided for @docReplaceErrDelegateNotActive.
  ///
  /// In en, this message translates to:
  /// **'This delegate isn\'t active right now (waiting for review or suspended), so you can\'t replace their documents.'**
  String get docReplaceErrDelegateNotActive;

  /// No description provided for @docReplaceErrSelf.
  ///
  /// In en, this message translates to:
  /// **'You can\'t replace your own documents from here.'**
  String get docReplaceErrSelf;

  /// No description provided for @docReplaceErrServerUpdate.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update the document on the server. Try again.'**
  String get docReplaceErrServerUpdate;

  /// No description provided for @docReplaceErrReviewUpdate.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update the document status on the server. Try again.'**
  String get docReplaceErrReviewUpdate;

  /// No description provided for @docReplaceErrUploadCanceled.
  ///
  /// In en, this message translates to:
  /// **'The document upload was canceled.'**
  String get docReplaceErrUploadCanceled;

  /// No description provided for @docReplaceErrUploadNetwork.
  ///
  /// In en, this message translates to:
  /// **'The photo wasn\'t uploaded. Check your internet and try again'**
  String get docReplaceErrUploadNetwork;

  /// No description provided for @uploadIntentErrFolderRequired.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find the documents folder.'**
  String get uploadIntentErrFolderRequired;

  /// No description provided for @uploadIntentErrCompanyRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose the company first, then try again.'**
  String get uploadIntentErrCompanyRequired;

  /// No description provided for @uploadIntentErrOtherCompany.
  ///
  /// In en, this message translates to:
  /// **'You can\'t upload documents to a folder that belongs to another company.'**
  String get uploadIntentErrOtherCompany;

  /// No description provided for @uploadIntentErrSignIn.
  ///
  /// In en, this message translates to:
  /// **'You need to sign in first.'**
  String get uploadIntentErrSignIn;

  /// No description provided for @uploadIntentErrTaskNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'You can\'t attach proof to this task.'**
  String get uploadIntentErrTaskNotAllowed;

  /// No description provided for @uploadIntentErrNoPermission.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to upload documents to this folder.'**
  String get uploadIntentErrNoPermission;

  /// No description provided for @uploadIntentErrFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t prepare the documents folder. Try again.'**
  String get uploadIntentErrFailed;

  /// No description provided for @docReplaceErrInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Some details are missing or not valid. Check them and try again.'**
  String get docReplaceErrInvalidInput;

  /// TAS-882: {code} is the short problem number also sent to Crashlytics, never the raw error.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again, and if it keeps happening call support and give them the number {code}'**
  String docReplaceErrProblem(String code);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get mktFilterAll;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Not checked out'**
  String get mktFilterNotCheckedOut;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Left to check'**
  String get mktFilterRemaining;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Checked'**
  String get mktFilterChecked;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Not on floor'**
  String get mktFilterMissing;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Checked out'**
  String get mktFilterCheckedOut;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get mktPresent;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'All delegates in this branch have been checked!'**
  String get mktAllChecked;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delegate checked} other{{count} delegates checked}}'**
  String mktCheckedDelegates(int count);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **' and {count} not on the floor'**
  String mktMissingSuffix(int count);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Show all delegates'**
  String get mktShowAllDelegates;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No matching items'**
  String get mktEmptyNoMatch;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'All delegates in this branch have checked out'**
  String get mktEmptyAllCheckedOut;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No delegate has checked out yet'**
  String get mktEmptyNoneCheckedOut;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No delegate has been checked yet'**
  String get mktEmptyNoneChecked;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No delegate was marked as not on the floor'**
  String get mktEmptyNoneMissing;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get mktShowAll;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get mktDelegateFallback;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Checked {time}'**
  String mktCheckedAt(String time);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Not on floor {time}'**
  String mktMissingAt(String time);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Checked'**
  String get mktCheckDone;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get mktCheck;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Tap to undo, or long-press to change the status'**
  String get mktTapToUndo;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Tap to confirm floor presence, or long-press for options'**
  String get mktTapToConfirm;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No delegate data'**
  String get mktNoDelegateData;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the attendance record'**
  String get mktCannotOpenAttendance;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t show the image'**
  String get mktCannotShowImage;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Remove branch from list'**
  String get mktRemoveBranchTitle;

  /// TAS-1038: confirm button that takes a branch off the followed list (the branch itself is not deleted)
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get mktRemoveBranchAction;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Remove \"{branch}\" from your followed branches?'**
  String mktRemoveBranchConfirm(String branch);

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No branches to export'**
  String get mktNoBranchesToExport;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load branches'**
  String get mktLoadBranchesFailed;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Choose chain / organization'**
  String get mktChooseChain;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Search for a branch...'**
  String get mktSearchBranch;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'No branches match this chain'**
  String get mktNoBranchesForChain;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get mktBranchFallback;

  /// TAS-854 marketing screens (English UI)
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get mktAdded;

  /// No description provided for @docReplaceErrServerDenied.
  ///
  /// In en, this message translates to:
  /// **'You can\'t change this delegate\'s documents right now.'**
  String get docReplaceErrServerDenied;

  /// No description provided for @docReplaceErrNotFound.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find this delegate or document. Refresh and try again.'**
  String get docReplaceErrNotFound;

  /// No description provided for @docReplaceErrStateChanged.
  ///
  /// In en, this message translates to:
  /// **'This document can\'t be changed in its current state (it may have been reviewed already). Refresh and try again.'**
  String get docReplaceErrStateChanged;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'The document link isn\'t valid. Upload the photo again.'**
  String get docReplaceErrInvalidLink;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'The document link is from outside the app\'s storage. Upload the photo again.'**
  String get docReplaceErrOtherBucket;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'The file isn\'t in storage. Upload it again, then try again.'**
  String get docReplaceErrFileMissing;

  /// TAS-913 document replace: Storage check failed (temporary), details.reason storage_check_failed
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t check the document file right now. Try again.'**
  String get docReplaceErrStorageCheckFailed;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'This delegate was deleted or disabled, so their documents can\'t be changed.'**
  String get docReplaceErrDelegateNotEditable;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'Write the reason for the rejection.'**
  String get docReplaceErrRejectionReasonRequired;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'This delegate doesn\'t have this document. Refresh and try again.'**
  String get docReplaceErrDocNotFound;

  /// TAS-902 document replace/review refusal (details.reason)
  ///
  /// In en, this message translates to:
  /// **'This document is already approved.'**
  String get docReplaceErrAlreadyApproved;

  /// TAS-881 marketing home: shown for the locked chain when its name is empty
  ///
  /// In en, this message translates to:
  /// **'Chain'**
  String get marketingLockedChainFallback;

  /// AppBar title of the penalties tab for organization admins and branches marketing managers (TAS-904)
  ///
  /// In en, this message translates to:
  /// **'Penalties'**
  String get adminPenaltiesTitle;

  /// NavigationBar label of the penalties tab for organization admins and branches marketing managers (TAS-904)
  ///
  /// In en, this message translates to:
  /// **'Penalties'**
  String get adminPenaltiesTab;

  /// Label of the profile completeness row in the delegate profile (TAS-907)
  ///
  /// In en, this message translates to:
  /// **'Profile status'**
  String get profileStatusLabel;

  /// TAS-903 storage upload intent failure (profile edit, subscription request, task images, document replace)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect. Check your internet and try again.'**
  String get uploadIntentErrNetwork;

  /// TAS-903 storage upload intent failure (profile edit, subscription request, task images, document replace)
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again, and if it keeps happening call support and give them the number {code}'**
  String uploadIntentErrProblem(String code);

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Chain join requests ({count})'**
  String chainReqPanelTitle(int count);

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Request to join 1 chain} other{Request to join {count} chains}} · {supervisor}'**
  String chainReqCompanyLine(int count, String supervisor);

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Approve all'**
  String get chainReqApproveAll;

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get chainReqApprove;

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get chainReqReject;

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Write the reason (optional)'**
  String get chainReqReasonHint;

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Approved 1 join request. The chain\'s branches will show for the company\'s active delegates with a paid subscription.} other{Approved {count} join requests. The chain\'s branches will show for the company\'s active delegates with a paid subscription.}}'**
  String chainReqApprovedMessage(int count);

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Rejected 1 join request.} other{Rejected {count} join requests.}}'**
  String chainReqRejectedMessage(int count);

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'The chain is not available (missing or hidden). Reject the request.'**
  String get chainReqChainUnavailable;

  /// TAS-900 company chain join requests panel (HR web)
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t apply the decision to some requests. Try again.'**
  String get chainReqDecisionFailed;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Complete the required details and fix the errors.'**
  String get adfFixErrors;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'This delegate is already registered in the company.'**
  String get adfAlreadyInCompany;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'This delegate already has a request under review. A new request can\'t be sent until it is reviewed.'**
  String get adfBlockPendingRequest;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'This delegate is already registered in the company and is linked automatically to every company chain. To add a new chain, use «Add chains to the company».'**
  String get adfBlockAlreadyInCompany;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check the registered delegates. Try again.'**
  String get adfLookupFailed;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'More than one identity was found for the same delegate in this company. Contact technical support.'**
  String get adfLookupMultipleIdentities;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'This phone number belongs to a delegate without a confirmed national ID. This request can\'t be linked to that identity. Check the national ID and phone number.'**
  String get adfLookupPhoneWithoutNationalId;

  /// TAS-963 add delegate duplicate check
  ///
  /// In en, this message translates to:
  /// **'This phone number belongs to a delegate with a different national ID. This request can\'t be linked to that identity. Check the national ID and phone number.'**
  String get adfLookupPhoneNationalIdMismatch;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Upload the delegate\'s personal photo.'**
  String get adfUploadProfilePhoto;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Upload the national ID card photos (front and back).'**
  String get adfUploadIdPhotos;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The e-receipt code must be exactly 5 digits.'**
  String get adfReceiptCodeFiveDigits;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Attach the e-receipt photo from branch marketing.'**
  String get adfAttachBranchReceipt;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Attach the transfer receipt or payment notice from the InstaPay app.'**
  String get adfAttachInstaPayReceipt;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the online payment'**
  String get adfCheckoutFailedTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'{error}\n\nThe registration request was saved, but the payment didn\'t start. You can try again from the approvals screen.'**
  String adfCheckoutFailedBody(String error);

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Back to delegates'**
  String get adfBackToDelegates;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Open the approvals screen'**
  String get adfOpenApprovals;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The delegate registration request was sent (free under the promotion)! Waiting for management approval.'**
  String get adfSentFreePromotion;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The request was sent for free (base chain) and is waiting for management approval.'**
  String get adfSentFreeChain;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The request was sent to management. The delegate is activated after approval, and the amount is added to the company\'s account.'**
  String get adfSentByCompany;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The registration request was sent. It waits for the online payment, then technical support approval.'**
  String get adfSentAwaitingPayment;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Request sent'**
  String get adfSentTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The delegate registration request was sent! You can now follow its approval status (pending / approved / rejected) on the approvals screen.'**
  String get adfSentBody;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Add a delegate to a new organization'**
  String get adfTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Delegate\'s personal details'**
  String get adfPersonalSection;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Attached documents and photos'**
  String get adfDocumentsSection;

  /// TAS-925 add delegate form; TAS-939: date = SubscriptionCycleHelper.freePromotionLastDayShort
  ///
  /// In en, this message translates to:
  /// **'Subscription and linking (free until {date})'**
  String adfPromoSectionTitle(String date);

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Subscription (free: base chain)'**
  String get adfFreeChainSectionTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Subscription and payment ({months} months - {fee} EGP)'**
  String adfPaidSectionTitle(String months, String fee);

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find the delegate\'s chain. Try again or contact technical support.'**
  String get adfBaseChainMissing;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Loading company details...'**
  String get adfLoadingCompany;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The delegate is registered in the company on {chain}, and after approval is linked automatically to the company\'s other chains, without Fathalla. To add a new chain, use «Add chains to the company».'**
  String adfBaseChainNote(String chain);

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Enter the phone number'**
  String get adfEnterPhone;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian phone number (11 digits starting with 01)'**
  String get adfInvalidPhone;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Enter the national ID'**
  String get adfEnterNationalId;

  /// TAS-1143 a new national ID with no real birth date
  ///
  /// In en, this message translates to:
  /// **'This national ID is not valid. Check it against the card, it may be typed backwards'**
  String get adfImpossibleNationalId;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The national ID is 14 digits, or an Emirates ID is 15 digits starting with 784'**
  String get adfInvalidNationalId;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Delegate\'s personal photo *'**
  String get adfProfilePhotoTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'A clear photo of the face on a bright background'**
  String get adfProfilePhotoHint;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'National ID card (front) *'**
  String get adfIdFrontTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'A clear photo of the card\'s front'**
  String get adfIdFrontHint;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'National ID card (back) *'**
  String get adfIdBackTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'A clear photo of the card\'s back'**
  String get adfIdBackHint;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Request summary'**
  String get adfSummaryTitle;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Registration chain'**
  String get adfBaseChain;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'After approval the delegate is linked automatically to the company\'s other chains, without Fathalla.'**
  String get adfLinkedAfterApproval;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get adfSummaryDelegate;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get adfSummaryPhotos;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'{count} of {total}'**
  String adfPhotosCount(int count, int total);

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Subscription cost'**
  String get adfSubscriptionCost;

  /// TAS-925 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Free, 0 EGP'**
  String get adfFreeZero;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'A delegate with this national ID or phone number is already registered in this company.'**
  String get subFailDuplicateSameCompany;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Already registered in another company. Remove them from it first.'**
  String get subFailDuplicateOtherCompany;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Already registered in the company: {company}. Remove them from it first.'**
  String subFailDuplicateOtherNamedCompany(String company);

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'A chain admin doesn\'t register delegates directly. Register the delegate from a supervisor or company admin account.'**
  String get subFailOrgAdminNoCompany;

  /// TAS-1143 the mobile is taken
  ///
  /// In en, this message translates to:
  /// **'This mobile number is already registered to another delegate in this company.'**
  String get subFailDuplicatePhoneSameCompany;

  /// TAS-1143 the mobile is taken
  ///
  /// In en, this message translates to:
  /// **'This mobile number is already registered in another company.'**
  String get subFailDuplicatePhoneOtherCompany;

  /// TAS-1143 the mobile is taken
  ///
  /// In en, this message translates to:
  /// **'This mobile number is already registered in company: {company}.'**
  String subFailDuplicatePhoneOtherNamedCompany(String company);

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'This national ID is not valid. Check it against the card.'**
  String get subFailNationalIdFormat;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Choose the company first, then try again.'**
  String get subFailNoCompany;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Too many check attempts. Try again in a little while.'**
  String get subFailRateLimited;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check the delegate\'s registration. Try again.'**
  String get subFailDuplicateCheckFailed;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'The 5-digit receipt code is required and must be exactly 5 digits.'**
  String get subFailReceiptCodeLength;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Attach the e-receipt photo issued by branch marketing.'**
  String get subFailReceiptImageMissing;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Attach the transfer receipt or payment notice from the InstaPay app.'**
  String get subFailInstaPayImageMissing;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check the receipt number. Try again.'**
  String get subFailReceiptCheckFailed;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'This number was already used. Please contact management.'**
  String get subFailReceiptCodeUsed;

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the registration request: no permission to save it. Contact technical support. ({code})'**
  String subFailSaveDenied(String code);

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the registration request: check your internet connection and try again. ({code})'**
  String subFailSaveNetwork(String code);

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the registration request. Try again. ({code})'**
  String subFailSaveFailedCode(String code);

  /// TAS-917 subscription request failure reasons
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the registration request. Try again.'**
  String get subFailSaveFailed;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active photo permissions'**
  String get mppActiveTitle;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Manage and approve photo permissions'**
  String get mppManageTitle;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Refresh data'**
  String get mppRefresh;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pending requests'**
  String get mppTabPending;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Current permissions'**
  String get mppTabOngoing;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter and pin departments'**
  String get mppFilterSheetTitle;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'All departments'**
  String get mppAllDepartments;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'You can pick more than one department to show and pin as the default:'**
  String get mppFilterSheetHint;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter pinned'**
  String get mppPinOn;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pin the filter as default'**
  String get mppPinAsDefault;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'The screen will always open on all departments'**
  String get mppPinAllHint;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{departments} will be saved as the default when the app opens'**
  String mppPinSaveHint(String departments);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Show all departments'**
  String get mppShowAllDepartments;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Apply ({departments})'**
  String mppApply(String departments);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Department ({department}) pinned as the default filter'**
  String mppPinnedOne(String department);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{departments} pinned as the default filter'**
  String mppPinnedMany(String departments);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 department pinned as the default filter} other{{count} departments pinned as the default filter}}'**
  String mppPinnedCount(int count);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter unpinned'**
  String get mppUnpinned;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pick one or more departments first to pin them as the default'**
  String get mppPickDepartmentFirst;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Unpin filter'**
  String get mppUnpinFilter;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pin filter'**
  String get mppPinFilter;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Photo permissions can\'t be shown without an organization or company linked to the account.'**
  String get mppNoScope;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No pending photo requests in the selected departments'**
  String get mppNoPendingInDepartments;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No pending photo requests right now'**
  String get mppNoPending;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Loading data...'**
  String get mppLoadingData;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Search by company code or company name'**
  String get mppSearchHint;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get mppClearSearch;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Expired / rejected ({count})'**
  String mppFilterExpiredRejected(int count);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No results match \"{query}\"'**
  String mppNoSearchResults(String query);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No photo permissions in the selected departments'**
  String get mppNoPermissionsInDepartments;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No active photo permissions right now'**
  String get mppNoActivePermissions;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No photo permissions right now'**
  String get mppNoPermissions;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Loading current permissions...'**
  String get mppLoadingOngoing;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{start} → {end} · {days}'**
  String mppCardDates(String start, String end, String days);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String mppDaysCount(int count);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 branch} other{{count} branches}}'**
  String mppBranchesCount(int count);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'On for the supervisor'**
  String get mppSupervisorEnabled;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get mppReject;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get mppApproveAction;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Field photos'**
  String get mppFieldPhotos;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Contact the company supervisor'**
  String get mppContactSupervisor;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Edit duration'**
  String get mppEditDuration;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete permission'**
  String get mppDeletePermission;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Permission options'**
  String get mppPermissionOptions;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get mppStatusAwaitingApproval;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get mppStatusExpired;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get mppStatusPaused;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get mppStatusActive;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'No branches registered'**
  String get mppNoBranches;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company supervisor details'**
  String get mppSupervisorDetails;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Looking up the supervisor\'s details...'**
  String get mppSupervisorLoading;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company supervisor'**
  String get mppCompanySupervisor;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Supervisor name:'**
  String get mppSupervisorName;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Phone number:'**
  String get mppPhoneNumber;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Not registered in the system'**
  String get mppPhoneNotRegistered;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Allowed department:'**
  String get mppAllowedDepartment;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Phone call'**
  String get mppPhoneCall;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'This supervisor has no registered phone number right now.'**
  String get mppNoSupervisorPhone;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Edit photo permission duration'**
  String get mppEditDurationTitle;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company: {company}'**
  String mppCompanyLabel(String company);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Start date:'**
  String get mppStartDate;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'End date:'**
  String get mppEndDate;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Quick durations:'**
  String get mppQuickDurations;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'6 months'**
  String get mppSixMonths;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get mppOneYear;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'The end date is before the start!'**
  String get mppEndBeforeStart;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Total days:'**
  String get mppTotalDays;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Save new duration'**
  String get mppSaveDuration;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete the photo permission for \"{company}\" for good?'**
  String mppDeleteQuestion(String company);

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'This permission and every field photo uploaded under it will be deleted permanently. This can\'t be undone.'**
  String get mppDeleteWarning;

  /// TAS-906 marketing photo permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Requested branch for photos (1)} other{Requested branches for photos ({count})}}'**
  String mppRequestedBranches(int count);

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission approved and turned on.'**
  String get ppActionApprovedActive;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission approved; waiting for the supervisor to turn it on.'**
  String get ppActionApprovedWaiting;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission request rejected.'**
  String get ppActionRejected;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission turned on for delegates.'**
  String get ppActionEnabled;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission paused.'**
  String get ppActionPaused;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo deleted.'**
  String get ppActionPhotoDeleted;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission deleted.'**
  String get ppActionPermissionDeleted;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Branches updated.'**
  String get ppActionBranchesUpdated;

  /// TAS-990 photo permission action result
  ///
  /// In en, this message translates to:
  /// **'Photo permission dates updated.'**
  String get ppActionDatesUpdated;

  /// TAS-990 confirm before the supervisor switch turns a permission off
  ///
  /// In en, this message translates to:
  /// **'Pause photo permission?'**
  String get mppPauseTitle;

  /// TAS-990 confirm before the supervisor switch turns a permission off
  ///
  /// In en, this message translates to:
  /// **'Delegates of \"{company}\" can\'t take photos until the permission is turned on again.'**
  String mppPauseBody(String company);

  /// TAS-990 confirm before the supervisor switch turns a permission off
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get mppPauseConfirm;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Photos & Permissions Hub'**
  String get sapHubTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Field Visits, Permissions Approvals & Billing'**
  String get sapHubSubtitle;

  /// TAS-981 super admin photos and permissions screen (short tab label)
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get sapTabPermissions;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get sapTabBilling;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Field photo deleted.'**
  String get sapFieldPhotoDeleted;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No photo permissions match the selected filters.'**
  String get sapNoMatchingPermissions;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Total permissions'**
  String get sapKpiTotal;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active permissions'**
  String get sapKpiActive;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pending approval'**
  String get sapKpiPending;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Search by company name or code...'**
  String get sapSearchHint;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Reset all filters'**
  String get sapResetFilters;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get sapStatusPaused;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count} departments selected'**
  String sapDepartmentsSelected(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter by department'**
  String get sapFilterByDepartment;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'All departments (show all)'**
  String get sapAllDepartmentsShowAll;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Select several departments...'**
  String get sapPickSeveralDepartments;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter photo permissions by department'**
  String get sapDepartmentSheetTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Apply filter'**
  String get sapApplyFilter;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'All companies'**
  String get sapAllCompanies;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter by company'**
  String get sapFilterByCompany;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Photo permission request awaiting the super admin\'s decision:'**
  String get sapPendingDecision;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Valid: {start} - {end}'**
  String sapValidity(String start, String end);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Branches covered by the permission:'**
  String get sapCoveredBranches;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Turn on again and approve'**
  String get sapReactivateApprove;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Revoke approval / reject'**
  String get sapRevokeReject;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Edit validity'**
  String get sapEditValidity;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Approve photo permission'**
  String get sapApproveTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Approve the photo permission for \"{company}\" and turn it on now in the selected branches?'**
  String sapApproveBody(String company);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Confirm approval'**
  String get sapApproveConfirm;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Reject photo permission request'**
  String get sapRejectTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Reject the photo permission request for \"{company}\"?'**
  String sapRejectBody(String company);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete photo permission permanently'**
  String get sapDeleteTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'This deletes the permission and its records from the database permanently.'**
  String get sapDeleteBody;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pick the new validity period'**
  String get sapPickNewValidity;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Field visit and photo branches'**
  String get sapBranchesTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Pick a branch to see its approved companies and their photos'**
  String get sapBranchesHint;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Search branches ({count})...'**
  String sapSearchBranchesHint(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No branches match \"{query}\"'**
  String sapNoBranchesForQuery(String query);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 company registered} other{{count} companies registered}}'**
  String sapCompaniesRegistered(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Browse photos'**
  String get sapBrowsePhotos;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Branch {branch}'**
  String sapBranchCrumb(String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'All companies in the branch'**
  String get sapAllCompaniesInBranch;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Show all photos of this branch (all companies)'**
  String get sapShowAllBranchPhotos;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Browse the latest 20 photos taken in \"{branch}\"'**
  String sapLatestBranchPhotos(String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Search for a company in {branch}...'**
  String sapSearchCompanyInBranch(String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Companies registered in this branch ({count})'**
  String sapBranchCompanies(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No company has had a photo permission in this branch yet.'**
  String get sapNoBranchCompanies;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No companies match the search.'**
  String get sapNoCompaniesForQuery;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Or pick any company in the system:'**
  String get sapOrPickAnyCompany;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No photos taken for \"{company}\" in \"{branch}\".'**
  String sapNoCompanyPhotos(String company, String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No photos match the selected filters.'**
  String get sapNoPhotosForFilters;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Load more photos (+20) • Showing: {count}'**
  String sapLoadMorePhotos(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'All available photos shown ({count})'**
  String sapAllPhotosShown(int count);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or note...'**
  String get sapSearchPhotosHint;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get sapListView;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get sapGridView;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Today\'s photos'**
  String get sapTodayPhotos;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Branches covered'**
  String get sapCoveredBranchesKpi;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'All dates'**
  String get sapDateAll;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get sapLast7Days;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get sapThisMonth;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Specific date...'**
  String get sapPickDate;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Filter by date'**
  String get sapFilterByDate;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Notes: {comment}'**
  String sapNotes(String comment);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Location: {lat}, {lng} (open map)'**
  String sapLocation(String lat, String lng);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete photo permanently'**
  String get sapDeletePhotoTooltip;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Field photo - {branch}'**
  String sapShareText(String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Share photo'**
  String get sapSharePhoto;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete field photo'**
  String get sapDeletePhotoTitle;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Delete this photo taken by \"{delegate}\" in \"{branch}\" permanently?'**
  String sapDeletePhotoBody(String delegate, String branch);

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active subscribed companies'**
  String get sapActiveSubscribedCompanies;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active monthly subscription'**
  String get sapMonthlySubscriptionActive;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Total monthly bills'**
  String get sapTotalMonthlyBills;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'EGP 500 / company per month'**
  String get sapPricePerCompany;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Active companies billing details'**
  String get sapBillingDetails;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'No company has an active photo permission subscription now.'**
  String get sapNoActiveSubscriptions;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company code'**
  String get sapCompanyCode;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Department'**
  String get sapDepartmentColumn;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Monthly permission price'**
  String get sapMonthlyPrice;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'End date'**
  String get sapEndDate;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'EGP 500'**
  String get sapPriceCell;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company name,Company code,Department,Monthly subscription (EGP),Start date,End date'**
  String get sapCsvHeader;

  /// TAS-981 super admin photos and permissions screen
  ///
  /// In en, this message translates to:
  /// **'Company photo permission billing and subscriptions report'**
  String get sapCsvShareText;

  /// TAS-916 Firestore web client reload banner and add-branch sheet
  ///
  /// In en, this message translates to:
  /// **'Connection error – reload the page'**
  String get firestoreReloadMessage;

  /// TAS-528 a deferred web screen failed to load after a new deploy
  ///
  /// In en, this message translates to:
  /// **'A new version is available'**
  String get deferredUpdateTitle;

  /// TAS-528 a deferred web screen failed to load after a new deploy
  ///
  /// In en, this message translates to:
  /// **'This page was updated. Reload the page to open the new version.'**
  String get deferredUpdateMessage;

  /// TAS-528 a deferred web screen could not load while offline
  ///
  /// In en, this message translates to:
  /// **'This page needs the internet to open the first time. Connect and try again.'**
  String get deferredOfflineMessage;

  /// TAS-916 Firestore web client reload banner and add-branch sheet
  ///
  /// In en, this message translates to:
  /// **'Reload page'**
  String get firestoreReloadButton;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'No records match the selected options'**
  String get mktExportNoRecords;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Excel sheet exported: {fileName}'**
  String mktExportSuccess(String fileName);

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String mktExportFailed(String error);

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Export attendance sheet to Excel'**
  String get mktExportSheetTitle;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Target branch:'**
  String get mktExportTargetBranch;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'All followed branches ({count})'**
  String mktExportAllBranches(int count);

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Export scope:'**
  String get mktExportScope;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Only delegates who have not checked out'**
  String get mktExportNotCheckedOutTitle;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 present} other{{count} present}}'**
  String mktExportPresentCount(int count);

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Exports the company name, delegate, day and phone number of those still at the branch'**
  String get mktExportNotCheckedOutBody;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Full attendance sheet (all)'**
  String get mktExportFullTitle;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delegate} other{{count} delegates}}'**
  String mktExportDelegateCount(int count);

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Includes every delegate who checked in or out during the day'**
  String get mktExportFullBody;

  /// TAS-912 marketing Excel export sheet (English UI)
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get mktExportButton;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get adfFirstName;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Father\'s name'**
  String get adfFatherName;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Family name'**
  String get adfFamilyName;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get adfPhoneLabel;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Used to sign in, e.g. 01xxxxxxxxx'**
  String get adfPhoneSupporting;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'ID number'**
  String get adfNationalIdLabel;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Egyptian national ID (14 digits) or Emirates ID (15 digits). It is also the delegate\'s default sign-in password'**
  String get adfNationalIdSupporting;

  /// TAS-962 add delegate form; TAS-939: only when the promo ends on 31/12 of the current year
  ///
  /// In en, this message translates to:
  /// **'Free promotional offer until the end of the year'**
  String get adfBannerFreeTitle;

  /// TAS-939 add delegate form banner when the promo does not end with the current year
  ///
  /// In en, this message translates to:
  /// **'Free promotional offer extended until {date}'**
  String adfBannerFreeTitleUntil(String date);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Current half-year subscription period'**
  String get adfBannerPaidTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The service is completely free for all chains and organizations until {date}'**
  String adfBannerFreeBody(String date);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'First-half period ({year}) • 1 January to 30 June'**
  String adfCycleTitleH1(String year);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Second-half period ({year}) • 1 July to 31 December'**
  String adfCycleTitleH2(String year);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'the first half of {year}'**
  String adfCycleShortH1(String year);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'the second half of {year}'**
  String adfCycleShortH2(String year);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Online payment'**
  String get adfPayOnline;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Charged to the company'**
  String get adfPayByCompany;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Charged to the company account'**
  String get adfPayByCompanyTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Pay online with Paymob'**
  String get adfPayPaymobTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'{months, plural, =1{A {months}-month subscription until the end of {cycle}.} other{A {months}-month subscription until the end of {cycle}.}}'**
  String adfPaidMonthsUntil(int months, String cycle);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'One subscription covers every chain.'**
  String get adfOneSubscriptionAllChains;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The request goes to the administration. The delegate is activated after its approval, and the amount is added to the company account.'**
  String get adfPayByCompanyNote;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The delegate is activated after the payment is confirmed and the documents are approved.'**
  String get adfPaymobNote;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Uploading the details and sending the request...'**
  String get adfSubmitBusy;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Send the registration request (free)'**
  String get adfSubmitFree;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Send the registration request'**
  String get adfSubmit;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Special offer until {date}'**
  String adfFreeOfferBadge(String date);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Subscription and tracking completely free until {date}'**
  String adfFreeCardTitle(String date);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'You can now add delegates to other chains and organizations and track their check-ins, check-outs and photo uploads completely free until {date}, with no subscription fees.'**
  String adfFreeCardNote(String date);

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Unlimited adding to all partner chains'**
  String get adfBenefitChainsTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Register your delegates at Zahran Market, Gomla Market, Carrefour and Beit El Gomla.'**
  String get adfBenefitChainsBody;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Live check-in and check-out tracking'**
  String get adfBenefitAttendanceTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Unified field reports to keep presence and working hours on track.'**
  String get adfBenefitAttendanceBody;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Field photo reports and permissions'**
  String get adfBenefitPhotosTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Manage and activate monthly photo permissions and review the delegate\'s displays.'**
  String get adfBenefitPhotosBody;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'No payment or receipts'**
  String get adfBenefitNoPaymentTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'No payment and no receipts are needed during the offer.'**
  String get adfBenefitNoPaymentBody;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The delegate\'s account is approved and activated as soon as technical support reviews the documents.'**
  String get adfFreeCardReassurance;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'Free (base chain)'**
  String get adfFreeChainTitle;

  /// TAS-962 add delegate form
  ///
  /// In en, this message translates to:
  /// **'The company is only in free chains, so the new delegate pays nothing. If the company joins a paid chain before approval, the request is rejected and you make a new request with payment.'**
  String get adfFreeChainBody;

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'Fields marked * are required'**
  String get kitRequiredFieldsNote;

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'{label}, required'**
  String kitFieldRequiredSemantics(String label);

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get kitFieldError;

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get kitFieldValid;

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get kitFieldClear;

  /// TAS-962 design kit text field (every form)
  ///
  /// In en, this message translates to:
  /// **'Read only, can\'t be changed'**
  String get kitFieldReadOnly;

  /// TAS-1049 title of the fixed Android notification shown while shift tracking runs
  ///
  /// In en, this message translates to:
  /// **'Tashil: shift running'**
  String get trackingNotificationTitle;

  /// TAS-1049 body of the fixed Android notification shown while shift tracking runs
  ///
  /// In en, this message translates to:
  /// **'Your location is recorded until check-out'**
  String get trackingNotificationText;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Live statistics of electronic payment receipts and the system, updated in real time.'**
  String get sadReceiptsIntro;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Payment receipt statistics'**
  String get sadReceiptsStatsTitle;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Uploaded with a photo'**
  String get sadUploadedWithPhoto;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Stored electronic payment receipt'**
  String get sadUploadedWithPhotoSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Empty / pending files'**
  String get sadEmptyPending;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'No photo, or not uploaded'**
  String get sadEmptyPendingSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Approved receipts'**
  String get sadApprovedReceipts;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Reviewed and approved'**
  String get sadApprovedReceiptsSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Company deduction'**
  String get sadCompanyDeduction;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Delegates on the deduction plan'**
  String get sadCompanyDeductionSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get sadQuickActions;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Delegate subscription requests'**
  String get sadDelegateSubscriptionRequests;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Receipts report'**
  String get sadReceiptsReport;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Subscriptions financial report'**
  String get sadSubscriptionsFinancialReport;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Photos and photo permissions'**
  String get sadPhotosAndPermissions;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Add a branch'**
  String get sadAddBranch;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Create a new admin'**
  String get sadCreateAdmin;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Fines settings'**
  String get sadFinesSettings;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Wallets and dues'**
  String get sadWalletsAndDues;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Managers and technical support'**
  String get sadManagersAndSupport;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Follow suggestions, complaints, and branch and user problem reports.'**
  String get sadFeedbackIntro;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Suggestions and complaints statistics'**
  String get sadFeedbackStatsTitle;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Total suggestions'**
  String get sadTotalSuggestions;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Suggestions and complaints sent'**
  String get sadTotalSuggestionsSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Under review'**
  String get sadUnderReview;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Waiting for technical support'**
  String get sadUnderReviewSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get sadInProgress;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Being worked on'**
  String get sadInProgressSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Resolved and called'**
  String get sadResolved;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Completed suggestions and complaints'**
  String get sadResolvedSub;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Delegate sessions'**
  String get sadDelegateSessions;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Manage suggestions'**
  String get sadManageSuggestions;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Fake location and device detection'**
  String get sadFakeDetection;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Cloud notification broadcast'**
  String get sadBroadcastNotifications;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Marketing management'**
  String get sadMarketingManagement;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Fines and violations log'**
  String get sadFinesLog;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Latest suggestions and complaints'**
  String get sadLatestFeedback;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get sadViewAll;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'No suggestions or complaints yet'**
  String get sadNoFeedback;

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}'**
  String sadWelcome(String name);

  /// TAS-1077 super admin dashboard (English text)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delegate} other{{count} delegates}}'**
  String sadDelegatesCount(int count);

  /// TAS-994 super admin dashboard: stats load error, without the raw exception
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the statistics'**
  String get sadStatsLoadFailed;

  /// TAS-1065 HR snackbar after cancelling a photo request
  ///
  /// In en, this message translates to:
  /// **'Photo request cancelled.'**
  String get ppActionRequestCanceled;

  /// TAS-1065 HR snackbar when cancelling a photo request fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t cancel the photo request. Try again.'**
  String get ppActionRequestCancelFailed;

  /// TAS-1065 snackbar when deleting a photo permission fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the photo permission. Try again.'**
  String get ppActionPermissionDeleteFailed;

  /// TAS-1077 promotion header menu item
  ///
  /// In en, this message translates to:
  /// **'Field photo reports'**
  String get marketingMenuFieldPhotoReports;

  /// TAS-1077 screen reader label of the logout confirm button
  ///
  /// In en, this message translates to:
  /// **'Confirm logout'**
  String get logoutConfirmSemantics;

  /// TAS-1075 HR phone NavigationBar attendance tab: short enough for 72dp at the bar's 1.3 text scale cap
  ///
  /// In en, this message translates to:
  /// **'Check-ins'**
  String get hrShellNavAttendance;

  /// TAS-1059: promotion home (mpHomePulseTitle).
  ///
  /// In en, this message translates to:
  /// **'Live Operations Pulse'**
  String get mpHomePulseTitle;

  /// TAS-1059: promotion home (mpHomeWelcome).
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}'**
  String mpHomeWelcome(String name);

  /// TAS-1059: promotion home (mpHomeRoleTitle).
  ///
  /// In en, this message translates to:
  /// **'Marketing Promotion Manager'**
  String get mpHomeRoleTitle;

  /// TAS-1059: promotion home (mpHomeResponsibilities).
  ///
  /// In en, this message translates to:
  /// **'Core Responsibilities:'**
  String get mpHomeResponsibilities;

  /// TAS-1059: promotion home (mpHomeDutyApproveTitle).
  ///
  /// In en, this message translates to:
  /// **'Approve Photo Permissions'**
  String get mpHomeDutyApproveTitle;

  /// TAS-1059: promotion home (mpHomeDutyApproveSubtitle).
  ///
  /// In en, this message translates to:
  /// **'Review & approve company photo permission requests with departments & dates.'**
  String get mpHomeDutyApproveSubtitle;

  /// TAS-1059: promotion home (mpHomeDutyTasksSubtitle).
  ///
  /// In en, this message translates to:
  /// **'Send & monitor operational tasks to branch marketing specialists for display readiness.'**
  String get mpHomeDutyTasksSubtitle;

  /// TAS-1059: promotion home (mpHomeDutyAuditTitle).
  ///
  /// In en, this message translates to:
  /// **'Audit Field Captured Photos'**
  String get mpHomeDutyAuditTitle;

  /// TAS-1059: promotion home (mpHomeDutyAuditSubtitle).
  ///
  /// In en, this message translates to:
  /// **'Review uploaded store photos from delegates across approved branches.'**
  String get mpHomeDutyAuditSubtitle;

  /// TAS-1059: promotion home (mpHomePendingRequests).
  ///
  /// In en, this message translates to:
  /// **'Pending Requests'**
  String get mpHomePendingRequests;

  /// TAS-1059: promotion home (mpHomeActivePermissions).
  ///
  /// In en, this message translates to:
  /// **'Active Permissions'**
  String get mpHomeActivePermissions;

  /// TAS-1059: promotion home (mpHomeGuidanceTitle).
  ///
  /// In en, this message translates to:
  /// **'Operational Best Practices'**
  String get mpHomeGuidanceTitle;

  /// TAS-1059: promotion home (mpHomeGuidancePin).
  ///
  /// In en, this message translates to:
  /// **'Pin your assigned departments to filter relevant photo requests instantly.'**
  String get mpHomeGuidancePin;

  /// TAS-1059: promotion home (mpHomeGuidanceContact).
  ///
  /// In en, this message translates to:
  /// **'Use the supervisor contact icon next to delete for fast phone & WhatsApp adjustments.'**
  String get mpHomeGuidanceContact;

  /// TAS-1059: promotion home (mpHomeGuidanceTasks).
  ///
  /// In en, this message translates to:
  /// **'Assign precise tasks to branch marketing specialists with store locations & requirements.'**
  String get mpHomeGuidanceTasks;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewTab).
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get needsReviewTab;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewEmpty).
  ///
  /// In en, this message translates to:
  /// **'No paid requests need review.'**
  String get needsReviewEmpty;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewLoadError).
  ///
  /// In en, this message translates to:
  /// **'Could not load the requests that need review.'**
  String get needsReviewLoadError;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewRefunded).
  ///
  /// In en, this message translates to:
  /// **'Refunded'**
  String get needsReviewRefunded;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewCredit).
  ///
  /// In en, this message translates to:
  /// **'Transfer to balance'**
  String get needsReviewCredit;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewCancel).
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get needsReviewCancel;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewDone).
  ///
  /// In en, this message translates to:
  /// **'Decision recorded.'**
  String get needsReviewDone;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewFailed).
  ///
  /// In en, this message translates to:
  /// **'Could not record the decision.'**
  String get needsReviewFailed;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewNoAction).
  ///
  /// In en, this message translates to:
  /// **'No refund here: this request is handled from the requests screen.'**
  String get needsReviewNoAction;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewConfirmRefundTitle).
  ///
  /// In en, this message translates to:
  /// **'Record the refund?'**
  String get needsReviewConfirmRefundTitle;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewConfirmRefundBody).
  ///
  /// In en, this message translates to:
  /// **'{amount} went back to the payer outside the app. Nothing is paid from here: only the decision is recorded.'**
  String needsReviewConfirmRefundBody(String amount);

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewConfirmCreditTitle).
  ///
  /// In en, this message translates to:
  /// **'Keep it as company credit?'**
  String get needsReviewConfirmCreditTitle;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewConfirmCreditBody).
  ///
  /// In en, this message translates to:
  /// **'{amount} is added to the credit of {company}. Nothing is paid from here.'**
  String needsReviewConfirmCreditBody(String amount, String company);

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewDelegates).
  ///
  /// In en, this message translates to:
  /// **'{count} delegates'**
  String needsReviewDelegates(int count);

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewMethodPaymob).
  ///
  /// In en, this message translates to:
  /// **'Paymob'**
  String get needsReviewMethodPaymob;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewMethodInstaPay).
  ///
  /// In en, this message translates to:
  /// **'InstaPay'**
  String get needsReviewMethodInstaPay;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewMethodCompanyDeduction).
  ///
  /// In en, this message translates to:
  /// **'Company deduction'**
  String get needsReviewMethodCompanyDeduction;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonAfterReversal).
  ///
  /// In en, this message translates to:
  /// **'Paid again after a refund'**
  String get needsReviewReasonAfterReversal;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonReversed).
  ///
  /// In en, this message translates to:
  /// **'Refunded by Paymob'**
  String get needsReviewReasonReversed;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonDuplicate).
  ///
  /// In en, this message translates to:
  /// **'Paid twice'**
  String get needsReviewReasonDuplicate;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonRejected).
  ///
  /// In en, this message translates to:
  /// **'Rejected after payment'**
  String get needsReviewReasonRejected;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonCoverage).
  ///
  /// In en, this message translates to:
  /// **'Already covered by another request'**
  String get needsReviewReasonCoverage;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonDelegateDeleted).
  ///
  /// In en, this message translates to:
  /// **'Delegate deleted after payment'**
  String get needsReviewReasonDelegateDeleted;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonLateEvent).
  ///
  /// In en, this message translates to:
  /// **'Late Paymob event on a paid request'**
  String get needsReviewReasonLateEvent;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonApplyFailed).
  ///
  /// In en, this message translates to:
  /// **'Subscription not applied'**
  String get needsReviewReasonApplyFailed;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonAutoApprove).
  ///
  /// In en, this message translates to:
  /// **'Auto-approval stopped'**
  String get needsReviewReasonAutoApprove;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonSuperseded).
  ///
  /// In en, this message translates to:
  /// **'Payment on an old checkout'**
  String get needsReviewReasonSuperseded;

  /// TAS-984: needs-review tab in the super admin subscription report (needsReviewReasonUnknown).
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get needsReviewReasonUnknown;

  /// TAS-1104: attendance correction request (regTitle).
  ///
  /// In en, this message translates to:
  /// **'Attendance correction'**
  String get regTitle;

  /// TAS-1104: attendance correction request (regSend).
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get regSend;

  /// TAS-1104: attendance correction request (regDay).
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get regDay;

  /// TAS-1104: attendance correction request (regDayHelper).
  ///
  /// In en, this message translates to:
  /// **'Within the last 7 days'**
  String get regDayHelper;

  /// TAS-1104: attendance correction request (regSession).
  ///
  /// In en, this message translates to:
  /// **'Session'**
  String get regSession;

  /// TAS-1104: attendance correction request (regNoSession).
  ///
  /// In en, this message translates to:
  /// **'No attendance recorded on this day'**
  String get regNoSession;

  /// TAS-1104: attendance correction request (regNoCheckOut).
  ///
  /// In en, this message translates to:
  /// **'no check-out'**
  String get regNoCheckOut;

  /// TAS-1104: attendance correction request (regRecordedNow).
  ///
  /// In en, this message translates to:
  /// **'Recorded: {times}'**
  String regRecordedNow(String times);

  /// TAS-1104: attendance correction request (regCheckIn).
  ///
  /// In en, this message translates to:
  /// **'Check-in time'**
  String get regCheckIn;

  /// TAS-1104: attendance correction request (regCheckOut).
  ///
  /// In en, this message translates to:
  /// **'Check-out time'**
  String get regCheckOut;

  /// TAS-1104: attendance correction request (regPickTime).
  ///
  /// In en, this message translates to:
  /// **'Pick a time'**
  String get regPickTime;

  /// TAS-1104: attendance correction request (regReason).
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get regReason;

  /// TAS-1104: attendance correction request (regAttach).
  ///
  /// In en, this message translates to:
  /// **'Attach a photo (optional)'**
  String get regAttach;

  /// TAS-1104: attendance correction request (regAttachChange).
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get regAttachChange;

  /// TAS-1104: attendance correction request (regRecorded).
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get regRecorded;

  /// TAS-1104: attendance correction request (regRequested).
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get regRequested;

  /// TAS-1104: attendance correction request (regNothing).
  ///
  /// In en, this message translates to:
  /// **'No attendance'**
  String get regNothing;

  /// TAS-1104: attendance correction request (regStatusPending).
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get regStatusPending;

  /// TAS-1104: attendance correction request (regStatusApproved).
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get regStatusApproved;

  /// TAS-1104: attendance correction request (regStatusRejected).
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get regStatusRejected;

  /// TAS-1104: attendance correction request (regStatusCancelled).
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get regStatusCancelled;

  /// TAS-1104: attendance correction request (regSent).
  ///
  /// In en, this message translates to:
  /// **'Correction request sent'**
  String get regSent;

  /// TAS-1104: attendance correction request (regFailed).
  ///
  /// In en, this message translates to:
  /// **'Could not complete the request. Try again.'**
  String get regFailed;

  /// TAS-1104: attendance correction request (regNeedTimes).
  ///
  /// In en, this message translates to:
  /// **'Pick the check-in and check-out times'**
  String get regNeedTimes;

  /// TAS-1104: attendance correction request (regOutBeforeIn).
  ///
  /// In en, this message translates to:
  /// **'Check-out must be after check-in'**
  String get regOutBeforeIn;

  /// TAS-1104: attendance correction request (regFuture).
  ///
  /// In en, this message translates to:
  /// **'You cannot request a time that has not come yet'**
  String get regFuture;

  /// TAS-1104: attendance correction request (regNeedReason).
  ///
  /// In en, this message translates to:
  /// **'Write the reason'**
  String get regNeedReason;

  /// TAS-1104: attendance correction request (regNoChange).
  ///
  /// In en, this message translates to:
  /// **'The requested times are the recorded ones'**
  String get regNoChange;

  /// TAS-1104: attendance correction request (regSection).
  ///
  /// In en, this message translates to:
  /// **'Attendance corrections'**
  String get regSection;

  /// TAS-1104: attendance correction request (regCancel).
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get regCancel;

  /// TAS-1104: attendance correction request (regCancelConfirm).
  ///
  /// In en, this message translates to:
  /// **'Cancel this correction request?'**
  String get regCancelConfirm;

  /// TAS-1104: attendance correction request (regCancelBody).
  ///
  /// In en, this message translates to:
  /// **'You can send a new request for the same day after cancelling.'**
  String get regCancelBody;

  /// TAS-1104: attendance correction request (regCancelled).
  ///
  /// In en, this message translates to:
  /// **'Request cancelled'**
  String get regCancelled;

  /// TAS-1104: attendance correction request (regReviewedBy).
  ///
  /// In en, this message translates to:
  /// **'Reviewed by {name}'**
  String regReviewedBy(String name);

  /// TAS-1104: attendance correction request (regRejectNote).
  ///
  /// In en, this message translates to:
  /// **'Rejection reason: {note}'**
  String regRejectNote(String note);

  /// TAS-1104: attendance correction request (regApprove).
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get regApprove;

  /// TAS-1104: attendance correction request (regReject).
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get regReject;

  /// TAS-1104: attendance correction request (regRejectTitle).
  ///
  /// In en, this message translates to:
  /// **'Reject attendance correction'**
  String get regRejectTitle;

  /// TAS-1104: attendance correction request (regRejectField).
  ///
  /// In en, this message translates to:
  /// **'Rejection reason'**
  String get regRejectField;

  /// TAS-1104: attendance correction request (regRejectConfirm).
  ///
  /// In en, this message translates to:
  /// **'Reject request'**
  String get regRejectConfirm;

  /// TAS-1104: attendance correction request (regApproveTitle).
  ///
  /// In en, this message translates to:
  /// **'Approve this attendance correction?'**
  String get regApproveTitle;

  /// TAS-1104: attendance correction request (regApproveBody).
  ///
  /// In en, this message translates to:
  /// **'{name}\'s attendance on {day} will be set to the requested times and recorded in the adjustments log.'**
  String regApproveBody(String name, String day);

  /// TAS-1104: attendance correction request (regApproveConfirm).
  ///
  /// In en, this message translates to:
  /// **'Approve and correct'**
  String get regApproveConfirm;

  /// TAS-1104: attendance correction request (regApproved).
  ///
  /// In en, this message translates to:
  /// **'Request approved and attendance corrected'**
  String get regApproved;

  /// TAS-1104: attendance correction request (regRejected).
  ///
  /// In en, this message translates to:
  /// **'Request rejected'**
  String get regRejected;

  /// TAS-1104: attendance correction request (regHrEmpty).
  ///
  /// In en, this message translates to:
  /// **'No requests in this filter'**
  String get regHrEmpty;

  /// TAS-1104: attendance correction request (regViewAttachment).
  ///
  /// In en, this message translates to:
  /// **'View attachment'**
  String get regViewAttachment;

  /// TAS-1104: attendance correction request (regAttachmentFailed).
  ///
  /// In en, this message translates to:
  /// **'Could not open the attachment'**
  String get regAttachmentFailed;

  /// TAS-1104: attendance correction request (regLoadFailed).
  ///
  /// In en, this message translates to:
  /// **'Could not load attendance correction requests'**
  String get regLoadFailed;

  /// TAS-1104: attendance correction request (regNewRequest).
  ///
  /// In en, this message translates to:
  /// **'Correct attendance'**
  String get regNewRequest;

  /// TAS-1104: attendance correction request (regTabDelegate).
  ///
  /// In en, this message translates to:
  /// **'Attendance corrections'**
  String get regTabDelegate;

  /// TAS-1104: attendance correction request (regTabLeaves).
  ///
  /// In en, this message translates to:
  /// **'Leaves and excuses'**
  String get regTabLeaves;

  /// TAS-1104: attendance correction request (regTabHrRequests).
  ///
  /// In en, this message translates to:
  /// **'Correction requests'**
  String get regTabHrRequests;

  /// TAS-1104: attendance correction request (regTabHrLog).
  ///
  /// In en, this message translates to:
  /// **'Adjustments log'**
  String get regTabHrLog;

  /// TAS-1104: attendance correction request (regEmptyDelegate).
  ///
  /// In en, this message translates to:
  /// **'No attendance correction requests yet'**
  String get regEmptyDelegate;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get taskChecklistTitle;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'{count} of 20 steps'**
  String taskChecklistCount(int count);

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Add step'**
  String get taskChecklistAddStep;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Step {number}'**
  String taskChecklistStepLabel(int number);

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Remove step'**
  String get taskChecklistRemoveStep;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get taskChecklistReorderStep;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'All steps before «Done»'**
  String get taskChecklistRequireAll;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'The delegate can finish the task only after checking every step'**
  String get taskChecklistRequireAllHint;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Done {time}'**
  String taskChecklistDoneAt(String time);

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step left. Check every step to finish the task} other{{count} steps left. Check every step to finish the task}}'**
  String taskChecklistStepsLeft(int count);

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'Steps are for tasks sent to one delegate'**
  String get taskChecklistSharedHint;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'20 steps at most'**
  String get taskChecklistMaxReached;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'The step was not saved. Try again'**
  String get taskChecklistSaveFailed;

  /// TAS-1105: task checklist.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} steps done'**
  String taskChecklistProgressLabel(int done, int total);

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'App guide'**
  String get helpVideosTitle;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'New in the app'**
  String get helpVideosNewSection;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get helpVideosNewLabel;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'For supervisors'**
  String get helpVideosForSupervisor;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'For delegates'**
  String get helpVideosForDelegate;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String helpVideosStepsCount(int count);

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get helpVideosSteps;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'More on this topic'**
  String get helpVideosRelated;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Open the screen'**
  String get helpVideosOpenScreen;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Other topics'**
  String get helpVideosOther;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'No guide videos yet'**
  String get helpVideosEmpty;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'A new video shows here as soon as it is out.'**
  String get helpVideosEmptyBody;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'The videos did not load'**
  String get helpVideosLoadFailed;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'The video did not play'**
  String get helpVideosPlaybackFailed;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Check the connection and try again.'**
  String get helpVideosCheckConnection;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'The video plays in the mobile app.'**
  String get helpVideosNotOnWeb;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Watch the video'**
  String get helpVideosWatch;

  /// TAS-1106: app guide videos.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get notifKindGuide;

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Leaves and excuses'**
  String get supervisorTabLeaves;

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Delegate subscriptions'**
  String get supervisorTabSubscriptions;

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get supervisorTabUnbinds;

  /// TAS-1129: short label of the total attempts number.
  ///
  /// In en, this message translates to:
  /// **'Attempts'**
  String get supervisorStatAttempts;

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Linked devices'**
  String get supervisorTabBinding;

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Under review {count}'**
  String filterPendingCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Approved {count}'**
  String filterApprovedCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Rejected {count}'**
  String filterRejectedCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String filterAllCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Today {count}'**
  String filterTodayCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Linked {count}'**
  String filterBoundCount(String count);

  /// TAS-1129: the supervisor's merged requests and devices screens.
  ///
  /// In en, this message translates to:
  /// **'Available {count}'**
  String filterUnboundCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Photo system'**
  String get supervisorPhotosTitle;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Photo permissions'**
  String get supervisorTabPhotoPermissions;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Attendance log'**
  String get supervisorAttendanceLog;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name'**
  String get supervisorSearchDelegate;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get supervisorFilterTooltip;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Export to Excel'**
  String get supervisorExportTooltip;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get supervisorPreviousDay;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get supervisorNextDay;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Pick a day'**
  String get supervisorPickDay;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get supervisorThisMonth;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get supervisorPermissionWaiting;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Check-in'**
  String get supervisorCheckIn;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Check-out'**
  String get supervisorCheckOut;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'By {name}'**
  String supervisorAdjustedBy(String name);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Approved by: '**
  String get supervisorApprovedBy;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Security check of the record'**
  String get supervisorSecurityCheck;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Check-in location check'**
  String get supervisorGeofenceCheck;

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No branches} =1{1 branch} other{{count} branches}}'**
  String supervisorBranchesCount(int count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Present {count}'**
  String filterPresentCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Checked out {count}'**
  String filterDepartedCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Absent {count}'**
  String filterAbsentCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'On leave {count}'**
  String filterLeaveCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Violations {count}'**
  String filterViolationCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Active {count}'**
  String filterActiveCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Pending {count}'**
  String filterWaitingCount(String count);

  /// TAS-1130: the supervisor's photo system and attendance log screens.
  ///
  /// In en, this message translates to:
  /// **'Expired {count}'**
  String filterExpiredCount(String count);

  /// TAS-1130: the supervisor's photo system screen.
  ///
  /// In en, this message translates to:
  /// **'All delegates'**
  String get supervisorAllDelegates;

  /// TAS-1130: the supervisor's photo system screen.
  ///
  /// In en, this message translates to:
  /// **'Photo permission'**
  String get sppPermissionTitle;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get afPeriodToday;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get afPeriodLast7;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get afPeriodLast30;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Custom period…'**
  String get afPeriodCustom;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'{from} to {to}'**
  String afPeriodRange(String from, String to);

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Choose the period'**
  String get afPeriodTooltip;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Choose a period of up to {days} days'**
  String afPeriodPickerHelp(int days);

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'The period is longer than {days} days. Choose a shorter one.'**
  String afPeriodTooLong(int days);

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'List, search, export, delegates and devices cover: {period}'**
  String afPeriodNote(String period);

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Could not load the fraud log'**
  String get afLoadError;

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **', with location spoofing recorded for the delegate on separate days: {days}, in the period: {period}'**
  String afIncidentDaysInPeriod(String days, String period);

  /// TAS-1144 fraud log period
  ///
  /// In en, this message translates to:
  /// **'Spoofing detected on {count} distinct {count, plural, =1{day} other{days}} in the shown period'**
  String afFraudDaysInPeriod(int count);

  /// No description provided for @msrCompanyCode.
  ///
  /// In en, this message translates to:
  /// **'Company code'**
  String get msrCompanyCode;

  /// No description provided for @msrCompanyCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Example: 4818'**
  String get msrCompanyCodeHint;

  /// No description provided for @msrClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get msrClear;

  /// No description provided for @msrSearchCompany.
  ///
  /// In en, this message translates to:
  /// **'Find company'**
  String get msrSearchCompany;

  /// No description provided for @msrDelegateName.
  ///
  /// In en, this message translates to:
  /// **'Delegate name'**
  String get msrDelegateName;

  /// No description provided for @msrDelegateNameHint.
  ///
  /// In en, this message translates to:
  /// **'Example: Ahmed Mohamed'**
  String get msrDelegateNameHint;

  /// No description provided for @msrPhone.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get msrPhone;

  /// No description provided for @msrOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get msrOptional;

  /// No description provided for @msrSearchDelegate.
  ///
  /// In en, this message translates to:
  /// **'Find delegate'**
  String get msrSearchDelegate;

  /// No description provided for @msrTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get msrTitle;

  /// No description provided for @msrResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get msrResults;

  /// No description provided for @msrNotSearched.
  ///
  /// In en, this message translates to:
  /// **'No search yet'**
  String get msrNotSearched;

  /// No description provided for @msrUseFields.
  ///
  /// In en, this message translates to:
  /// **'Use the search fields above'**
  String get msrUseFields;

  /// No description provided for @msrSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching...'**
  String get msrSearching;

  /// No description provided for @msrNoCompanies.
  ///
  /// In en, this message translates to:
  /// **'No matching companies'**
  String get msrNoCompanies;

  /// No description provided for @msrNoDelegates.
  ///
  /// In en, this message translates to:
  /// **'No matching delegates'**
  String get msrNoDelegates;

  /// No description provided for @msrError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get msrError;

  /// No description provided for @msrEnterCompanyCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the company code'**
  String get msrEnterCompanyCode;

  /// No description provided for @msrEnterDelegate.
  ///
  /// In en, this message translates to:
  /// **'Enter the delegate name or mobile number'**
  String get msrEnterDelegate;

  /// No description provided for @msrNoOrgError.
  ///
  /// In en, this message translates to:
  /// **'Error: the organization was not found'**
  String get msrNoOrgError;

  /// No description provided for @msrNoOrg.
  ///
  /// In en, this message translates to:
  /// **'The organization was not found'**
  String get msrNoOrg;

  /// No description provided for @msrSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Please sign in again'**
  String get msrSignInAgain;

  /// No description provided for @msrClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get msrClearSearch;

  /// No description provided for @msrCompany.
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get msrCompany;

  /// No description provided for @msrDelegate.
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get msrDelegate;

  /// No description provided for @msrDeferredPayment.
  ///
  /// In en, this message translates to:
  /// **'Deferred payment'**
  String get msrDeferredPayment;

  /// No description provided for @msrResultsCount.
  ///
  /// In en, this message translates to:
  /// **'Results: {count}'**
  String msrResultsCount(String count);

  /// No description provided for @msrFoundCompanies.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 company found} other{{count} companies found}}'**
  String msrFoundCompanies(int count);

  /// No description provided for @msrFoundDelegates.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delegate found} other{{count} delegates found}}'**
  String msrFoundDelegates(int count);

  /// No description provided for @msrQuery.
  ///
  /// In en, this message translates to:
  /// **'Search: \"{query}\"'**
  String msrQuery(String query);

  /// No description provided for @msrCode.
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String msrCode(String code);

  /// No description provided for @msrDelegatesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delegate} other{{count} delegates}}'**
  String msrDelegatesCount(int count);

  /// No description provided for @tableViolation.
  ///
  /// In en, this message translates to:
  /// **'Violation'**
  String get tableViolation;

  /// No description provided for @tableAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get tableAmount;

  /// No description provided for @tableRecordedBy.
  ///
  /// In en, this message translates to:
  /// **'Recorded by'**
  String get tableRecordedBy;

  /// No description provided for @tableTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get tableTask;

  /// No description provided for @tableApprovedBy.
  ///
  /// In en, this message translates to:
  /// **'Approved by'**
  String get tableApprovedBy;

  /// No description provided for @tableDateRange.
  ///
  /// In en, this message translates to:
  /// **'{start} → {end}'**
  String tableDateRange(String start, String end);

  /// No description provided for @bmmPendingPhotos.
  ///
  /// In en, this message translates to:
  /// **'Pending photo requests'**
  String get bmmPendingPhotos;

  /// No description provided for @bmmPendingPenalties.
  ///
  /// In en, this message translates to:
  /// **'Penalties waiting for your approval'**
  String get bmmPendingPenalties;

  /// No description provided for @bmmOpenTasks.
  ///
  /// In en, this message translates to:
  /// **'Open tasks'**
  String get bmmOpenTasks;

  /// No description provided for @bmmNoPendingPenalties.
  ///
  /// In en, this message translates to:
  /// **'No penalties waiting for you'**
  String get bmmNoPendingPenalties;

  /// No description provided for @bmmNoOpenTasks.
  ///
  /// In en, this message translates to:
  /// **'No open tasks'**
  String get bmmNoOpenTasks;

  /// No description provided for @taskCreatedColumn.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get taskCreatedColumn;

  /// No description provided for @bmmRequestsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request} other{{count} requests}}'**
  String bmmRequestsCount(int count);

  /// No description provided for @bmmPenaltiesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 penalty} other{{count} penalties}}'**
  String bmmPenaltiesCount(int count);

  /// No description provided for @bmmTasksCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 task} other{{count} tasks}}'**
  String bmmTasksCount(int count);

  /// No description provided for @permReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo permissions billing report'**
  String get permReportTitle;

  /// No description provided for @permReportActiveCompanies.
  ///
  /// In en, this message translates to:
  /// **'Active companies'**
  String get permReportActiveCompanies;

  /// No description provided for @permReportTotalDeduction.
  ///
  /// In en, this message translates to:
  /// **'Total deduction'**
  String get permReportTotalDeduction;

  /// No description provided for @permReportDetails.
  ///
  /// In en, this message translates to:
  /// **'Active permissions'**
  String get permReportDetails;

  /// No description provided for @permReportMonthlyValue.
  ///
  /// In en, this message translates to:
  /// **'Monthly permission fee'**
  String get permReportMonthlyValue;

  /// No description provided for @permReportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No companies have active photo permissions right now.'**
  String get permReportEmpty;

  /// No description provided for @permReportExport.
  ///
  /// In en, this message translates to:
  /// **'Export to Excel'**
  String get permReportExport;

  /// No description provided for @permReportExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the report. Please try again later.'**
  String get permReportExportFailed;

  /// No description provided for @permReportShareText.
  ///
  /// In en, this message translates to:
  /// **'Company photo permissions billing report'**
  String get permReportShareText;

  /// No description provided for @permReportCsvHeader.
  ///
  /// In en, this message translates to:
  /// **'Company name,Company code,Monthly subscription'**
  String get permReportCsvHeader;

  /// No description provided for @penCreatedDone.
  ///
  /// In en, this message translates to:
  /// **'Violation recorded.'**
  String get penCreatedDone;

  /// No description provided for @penUpdatedDone.
  ///
  /// In en, this message translates to:
  /// **'Violation saved.'**
  String get penUpdatedDone;

  /// No description provided for @penStatusUpdatedDone.
  ///
  /// In en, this message translates to:
  /// **'Violation status updated.'**
  String get penStatusUpdatedDone;

  /// No description provided for @penDeletedDone.
  ///
  /// In en, this message translates to:
  /// **'Violation deleted.'**
  String get penDeletedDone;

  /// No description provided for @penSavedUploadsFailed.
  ///
  /// In en, this message translates to:
  /// **'Violation saved, but some attachments did not upload ({count}). Open it and edit it to add them.'**
  String penSavedUploadsFailed(int count);

  /// No description provided for @sndTitle.
  ///
  /// In en, this message translates to:
  /// **'Send notification'**
  String get sndTitle;

  /// No description provided for @sndTabNew.
  ///
  /// In en, this message translates to:
  /// **'New notification'**
  String get sndTabNew;

  /// No description provided for @sndTabSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get sndTabSent;

  /// No description provided for @sndTemplates.
  ///
  /// In en, this message translates to:
  /// **'Quick templates'**
  String get sndTemplates;

  /// No description provided for @sndTplUpdate.
  ///
  /// In en, this message translates to:
  /// **'Required update'**
  String get sndTplUpdate;

  /// No description provided for @sndTplRelease.
  ///
  /// In en, this message translates to:
  /// **'New version'**
  String get sndTplRelease;

  /// No description provided for @sndTplMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Scheduled maintenance'**
  String get sndTplMaintenance;

  /// No description provided for @sndTplNotice.
  ///
  /// In en, this message translates to:
  /// **'Staff notice'**
  String get sndTplNotice;

  /// No description provided for @sndType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get sndType;

  /// No description provided for @sndTypeUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get sndTypeUpdate;

  /// No description provided for @sndTypeAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Notice'**
  String get sndTypeAnnouncement;

  /// No description provided for @sndTypeAlert.
  ///
  /// In en, this message translates to:
  /// **'Alert'**
  String get sndTypeAlert;

  /// No description provided for @sndFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Notification title'**
  String get sndFieldTitle;

  /// No description provided for @sndFieldBody.
  ///
  /// In en, this message translates to:
  /// **'Notification text'**
  String get sndFieldBody;

  /// No description provided for @sndTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the notification title'**
  String get sndTitleRequired;

  /// No description provided for @sndBodyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the notification text'**
  String get sndBodyRequired;

  /// No description provided for @sndAudience.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get sndAudience;

  /// No description provided for @sndAllApp.
  ///
  /// In en, this message translates to:
  /// **'All app users'**
  String get sndAllApp;

  /// No description provided for @sndAllCompany.
  ///
  /// In en, this message translates to:
  /// **'Everyone in your company'**
  String get sndAllCompany;

  /// No description provided for @sndAllOrg.
  ///
  /// In en, this message translates to:
  /// **'Everyone in your organization'**
  String get sndAllOrg;

  /// No description provided for @sndByRole.
  ///
  /// In en, this message translates to:
  /// **'One job role'**
  String get sndByRole;

  /// No description provided for @sndByOrg.
  ///
  /// In en, this message translates to:
  /// **'One organization'**
  String get sndByOrg;

  /// No description provided for @sndByUser.
  ///
  /// In en, this message translates to:
  /// **'One person, by phone number'**
  String get sndByUser;

  /// No description provided for @sndRole.
  ///
  /// In en, this message translates to:
  /// **'Job role'**
  String get sndRole;

  /// No description provided for @sndRoleDelegates.
  ///
  /// In en, this message translates to:
  /// **'Delegates and promoters'**
  String get sndRoleDelegates;

  /// No description provided for @sndRoleSupervisors.
  ///
  /// In en, this message translates to:
  /// **'Supervisors'**
  String get sndRoleSupervisors;

  /// No description provided for @sndRoleMarketing.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing'**
  String get sndRoleMarketing;

  /// No description provided for @sndRoleAdmins.
  ///
  /// In en, this message translates to:
  /// **'Company admins'**
  String get sndRoleAdmins;

  /// No description provided for @sndPhoneRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the phone number'**
  String get sndPhoneRequired;

  /// No description provided for @sndSendingNow.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get sndSendingNow;

  /// No description provided for @sndConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Send this notification?'**
  String get sndConfirmTitle;

  /// No description provided for @sndConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'It goes to: {audience}. It cannot be undone.'**
  String sndConfirmBody(String audience);

  /// No description provided for @sndNobody.
  ///
  /// In en, this message translates to:
  /// **'No one matches this choice within your scope.'**
  String get sndNobody;

  /// No description provided for @sndSentTo.
  ///
  /// In en, this message translates to:
  /// **'Notification sent to {audience}'**
  String sndSentTo(String audience);

  /// No description provided for @sndPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get sndPreview;

  /// No description provided for @sndPreviewHint.
  ///
  /// In en, this message translates to:
  /// **'How it looks on a phone'**
  String get sndPreviewHint;

  /// No description provided for @sndPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'The title shows here'**
  String get sndPreviewTitle;

  /// No description provided for @sndPreviewBody.
  ///
  /// In en, this message translates to:
  /// **'The text shows here'**
  String get sndPreviewBody;

  /// No description provided for @sndAppName.
  ///
  /// In en, this message translates to:
  /// **'Tashil'**
  String get sndAppName;

  /// No description provided for @sndNow.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get sndNow;

  /// No description provided for @sndUpdateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get sndUpdateNow;

  /// No description provided for @sndLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the sent notifications'**
  String get sndLoadError;

  /// No description provided for @sndEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing sent yet'**
  String get sndEmpty;

  /// No description provided for @sndEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Notifications you send show here, ready to send again.'**
  String get sndEmptyHint;

  /// No description provided for @sndUntitled.
  ///
  /// In en, this message translates to:
  /// **'No title'**
  String get sndUntitled;

  /// No description provided for @sndTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get sndTo;

  /// No description provided for @sndBy.
  ///
  /// In en, this message translates to:
  /// **'Sent by'**
  String get sndBy;

  /// No description provided for @sndDate.
  ///
  /// In en, this message translates to:
  /// **'Sent on'**
  String get sndDate;

  /// No description provided for @sndResend.
  ///
  /// In en, this message translates to:
  /// **'Send again'**
  String get sndResend;

  /// No description provided for @sndDetails.
  ///
  /// In en, this message translates to:
  /// **'Notification details'**
  String get sndDetails;

  /// No description provided for @sndErrGlobalOnly.
  ///
  /// In en, this message translates to:
  /// **'Only top management and technical support can send to all users.'**
  String get sndErrGlobalOnly;

  /// No description provided for @sndErrType.
  ///
  /// In en, this message translates to:
  /// **'Only top management and technical support can send app update notifications.'**
  String get sndErrType;

  /// No description provided for @sndErrScope.
  ///
  /// In en, this message translates to:
  /// **'You can\'t send outside your company or organization.'**
  String get sndErrScope;

  /// No description provided for @sndErrRole.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to send notifications.'**
  String get sndErrRole;

  /// No description provided for @sndErrNotFound.
  ///
  /// In en, this message translates to:
  /// **'No user with this number in your scope.'**
  String get sndErrNotFound;

  /// No description provided for @sndErrPhone.
  ///
  /// In en, this message translates to:
  /// **'The phone number is not valid.'**
  String get sndErrPhone;

  /// No description provided for @sndErrTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many recipients for one send. Choose a smaller group.'**
  String get sndErrTooMany;

  /// No description provided for @sndErrTooLong.
  ///
  /// In en, this message translates to:
  /// **'The title or the text is too long.'**
  String get sndErrTooLong;

  /// No description provided for @sndErrDenied.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission for this send.'**
  String get sndErrDenied;

  /// No description provided for @sndErrSignIn.
  ///
  /// In en, this message translates to:
  /// **'Please sign in again.'**
  String get sndErrSignIn;

  /// No description provided for @sndErrNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection and try again.'**
  String get sndErrNetwork;

  /// No description provided for @sndErrFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the notification. Try again.'**
  String get sndErrFailed;

  /// No description provided for @ctAssigneeTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose who gets the task'**
  String get ctAssigneeTitle;

  /// No description provided for @ctAssigneeSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by name'**
  String get ctAssigneeSearch;

  /// No description provided for @ctAssigneeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching people or teams'**
  String get ctAssigneeEmpty;

  /// No description provided for @ctTeams.
  ///
  /// In en, this message translates to:
  /// **'Teams'**
  String get ctTeams;

  /// No description provided for @ctBranchMarketing.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing'**
  String get ctBranchMarketing;

  /// No description provided for @ctPromotionMarketing.
  ///
  /// In en, this message translates to:
  /// **'Promotion marketing'**
  String get ctPromotionMarketing;

  /// No description provided for @ctDelegates.
  ///
  /// In en, this message translates to:
  /// **'Delegates'**
  String get ctDelegates;

  /// No description provided for @ctTeamBranchMarketing.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing team'**
  String get ctTeamBranchMarketing;

  /// No description provided for @ctTeamPromotion.
  ///
  /// In en, this message translates to:
  /// **'Promotion marketing team'**
  String get ctTeamPromotion;

  /// No description provided for @ctAllSupervisors.
  ///
  /// In en, this message translates to:
  /// **'All company supervisors'**
  String get ctAllSupervisors;

  /// No description provided for @ctAllDelegatesHint.
  ///
  /// In en, this message translates to:
  /// **'Every delegate in the company'**
  String get ctAllDelegatesHint;

  /// No description provided for @ctAllStaffHint.
  ///
  /// In en, this message translates to:
  /// **'Everyone in this team'**
  String get ctAllStaffHint;

  /// No description provided for @ctFieldDelegate.
  ///
  /// In en, this message translates to:
  /// **'Field delegate'**
  String get ctFieldDelegate;

  /// No description provided for @ctBranchMarketer.
  ///
  /// In en, this message translates to:
  /// **'Branch marketing staff'**
  String get ctBranchMarketer;

  /// No description provided for @ctPromotionMarketer.
  ///
  /// In en, this message translates to:
  /// **'Promotion marketing staff'**
  String get ctPromotionMarketer;

  /// No description provided for @salaryEstimated.
  ///
  /// In en, this message translates to:
  /// **'Estimate'**
  String get salaryEstimated;

  /// No description provided for @salaryEstimateNote.
  ///
  /// In en, this message translates to:
  /// **'This is an estimate. HR sets the final amount at the end of the month'**
  String get salaryEstimateNote;

  /// No description provided for @salaryPreviousMonthNote.
  ///
  /// In en, this message translates to:
  /// **'Estimate, it may differ from what was paid'**
  String get salaryPreviousMonthNote;

  /// No description provided for @salaryLoadFailedBody.
  ///
  /// In en, this message translates to:
  /// **'It\'s not you. Try again in a minute'**
  String get salaryLoadFailedBody;

  /// No description provided for @salaryExpectedNet.
  ///
  /// In en, this message translates to:
  /// **'Expected net pay'**
  String get salaryExpectedNet;

  /// No description provided for @salaryAttendedDays.
  ///
  /// In en, this message translates to:
  /// **'Days worked'**
  String get salaryAttendedDays;

  /// No description provided for @salaryWorkHours.
  ///
  /// In en, this message translates to:
  /// **'Hours worked'**
  String get salaryWorkHours;

  /// No description provided for @salaryPaidLeave.
  ///
  /// In en, this message translates to:
  /// **'Paid leave'**
  String get salaryPaidLeave;

  /// No description provided for @salaryUnpaidLeave.
  ///
  /// In en, this message translates to:
  /// **'Unpaid leave'**
  String get salaryUnpaidLeave;

  /// No description provided for @salaryAbsence.
  ///
  /// In en, this message translates to:
  /// **'Absence'**
  String get salaryAbsence;

  /// No description provided for @salaryPenalties.
  ///
  /// In en, this message translates to:
  /// **'Penalties to be deducted'**
  String get salaryPenalties;

  /// TAS-1147: «مرتبي» screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String salaryDays(int count);

  /// TAS-1147: «مرتبي» screen
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day has no check-out, so its hours are not counted until HR records them. Talk to your supervisor} other{{count} days have no check-out, so their hours are not counted until HR records them. Talk to your supervisor}}'**
  String salaryForgottenDays(int count);

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Where will the delegate work?'**
  String get addChoiceQuestion;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Pick the place first, then we open the papers it needs.'**
  String get addChoiceHint;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Fathalla Market'**
  String get addChoiceFathallaTitle;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'The same papers and steps as the Fathalla website'**
  String get addChoiceFathallaSubtitle;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'7 papers, two of them receipts with a code'**
  String get addChoiceFathallaPapers;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'The Fathalla admin reviews the request'**
  String get addChoiceFathallaReview;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Attendance by QR code'**
  String get addChoiceFathallaAttendance;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Your company is not registered in Fathalla yet. The Fathalla admin has to register it first.'**
  String get addChoiceFathallaNotRegistered;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Other chains'**
  String get addChoiceGeneralTitle;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Your company\'s other chains, without Fathalla'**
  String get addChoiceGeneralSubtitle;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'A personal photo and both sides of the ID card'**
  String get addChoiceGeneralPapers;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Attendance by location'**
  String get addChoiceGeneralAttendance;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Your company has no chain other than Fathalla. Add a chain to the company first.'**
  String get addChoiceGeneralNoChains;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'A delegate added from «Other chains» is not added to Fathalla.'**
  String get addChoiceNote;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your company\'s chains'**
  String get addChoiceLoadFailed;

  /// TAS-1189 add delegate choice
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get addChoiceLoadFailedHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Fathalla Market papers'**
  String get fatTitle;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Delegate details'**
  String get fatStepInfo;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Papers'**
  String get fatStepPapers;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get fatStepReview;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Step {step} of 3'**
  String fatStepOf(int step);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get fatFirstName;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Middle name'**
  String get fatMiddleName;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get fatLastName;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Mother\'s name'**
  String get fatMotherName;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'National ID or Emirates ID'**
  String get fatNationalId;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'With an Emirates ID the middle name, mother\'s name and city are optional'**
  String get fatNationalIdHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get fatPhone;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Used to sign in to the app'**
  String get fatPhoneHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Enter an 11-digit Egyptian number starting with 01, or a UAE number starting with 05'**
  String get fatPhoneInvalid;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get fatGender;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get fatCity;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Choose the city'**
  String get fatCityHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get fatFieldRequired;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'At least 2 letters'**
  String get fatNameShort;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Your draft is saved on this phone as you go'**
  String get fatDraftNote;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'We restored your unfinished draft'**
  String get fatDraftRestored;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Clear draft'**
  String get fatDraftDiscard;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Clear the draft?'**
  String get fatDraftDiscardTitle;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The details and papers you added will be removed from this phone.'**
  String get fatDraftDiscardBody;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Next: papers'**
  String get fatNextPapers;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Next: review'**
  String get fatNextReview;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get fatPrevious;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get fatSend;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'{ready} of 7 papers ready'**
  String fatPapersReady(int ready);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Images or PDF'**
  String get fatPapersTypes;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Personal photo'**
  String get fatPaperPhoto;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'White background, clear face'**
  String get fatPaperPhotoHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'ID card'**
  String get fatPaperId;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Front and back in one file'**
  String get fatPaperIdHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Authorization letter'**
  String get fatPaperAuth;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'A signed authorization'**
  String get fatPaperAuthHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Insurance'**
  String get fatPaperInsurance;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Choose one paper'**
  String get fatPaperOneOf;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Letter'**
  String get fatInsuranceLetter;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'S1'**
  String get fatInsuranceS1;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Health certificate'**
  String get fatPaperHealth;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Certificate'**
  String get fatHealthCertificate;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get fatHealthReceipt;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Payment receipt'**
  String get fatPaperReceipt;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Who pays?'**
  String get fatPaperReceiptHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Delegate'**
  String get fatPaysDelegate;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get fatPaysCompany;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The amount is deducted from the company\'s account. No receipt or number is needed.'**
  String get fatPaysCompanyNote;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Electronic payment receipt'**
  String get fatPaperElectronic;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'For every new delegate'**
  String get fatPaperElectronicHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Amount: {amount}'**
  String fatAmount(String amount);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Receipt number'**
  String get fatReceiptNumber;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Digits only'**
  String get fatReceiptNumberHint;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The two receipt numbers must be different'**
  String get fatCodeSame;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get fatOptional;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get fatAttach;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Attach {paper}'**
  String fatAttachFor(String paper);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get fatReplace;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Remove {paper}'**
  String fatRemoveFor(String paper);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get fatFromCamera;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Photo from the gallery'**
  String get fatFromGallery;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'PDF or image file'**
  String get fatFromFiles;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'This paper is required'**
  String get fatPaperMissing;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The file must be an image (JPG, PNG or WEBP) or a PDF'**
  String get fatFileType;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The file is larger than {mb} MB'**
  String fatFileSize(int mb);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The file is empty or cannot be read'**
  String get fatFileEmpty;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t open the file. Check the camera or photos permission.'**
  String get fatPickFailed;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Complete the missing papers first'**
  String get fatFixPapers;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get fatReviewInfo;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get fatReviewName;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Papers: {count} of 7'**
  String fatReviewPapers(int count);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get fatEdit;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Not attached'**
  String get fatNotAttached;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'No. {code}'**
  String fatNumber(String code);

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Receipts total'**
  String get fatTotalReceipts;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The request goes to the Fathalla admin for review.'**
  String get fatReviewNote;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Uploading the papers and sending the request…'**
  String get fatSending;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The request was sent to the Fathalla admin'**
  String get fatSent;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The request had already been sent by your earlier try, with the details and papers it had then'**
  String get fatSentEarlier;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Fathalla is paused for maintenance. Your draft is saved, try again later.'**
  String get fatMaintenance;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Your company is not registered with Fathalla yet. The Fathalla admin must register it first.'**
  String get fatCompanyMissing;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The upload did not finish. Check your connection and try again.'**
  String get fatUploadFailed;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'The connection dropped while sending. Press Send request again; it will not be sent twice.'**
  String get fatUnconfirmed;

  /// TAS-1190 base chain papers form
  ///
  /// In en, this message translates to:
  /// **'Charged to the company'**
  String get fatReviewDeducted;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Fathalla'**
  String get fatTab;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Search by delegate name or code'**
  String get fatSearch;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String fatFilterAll(int count);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Changes needed ({count})'**
  String fatFilterFix(int count);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'In review ({count})'**
  String fatFilterPending(int count);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'In review'**
  String get fatStatusPending;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Changes needed'**
  String get fatStatusFix;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get fatStatusApproved;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get fatStatusRejected;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get fatStatusCancelled;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Other status'**
  String get fatStatusOther;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'New delegate'**
  String get fatActionCreate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Change of details or papers'**
  String get fatActionUpdate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Suspend delegate'**
  String get fatActionSuspend;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Reactivate delegate'**
  String get fatActionActivate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Remove delegate'**
  String get fatActionDelete;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'New card'**
  String get fatActionNewCard;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Replacement card'**
  String get fatActionLostCard;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get fatActionOther;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Admin: {reason}'**
  String fatAdminReason(String reason);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Fix and resend'**
  String get fatFixAndResend;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'No requests at Fathalla'**
  String get fatNoRequests;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Requests you send to the Fathalla admin appear here.'**
  String get fatNoRequestsHint;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'No requests match'**
  String get fatNoMatches;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Could not load the requests. Check the connection and try again.'**
  String get fatLoadFailed;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get fatCancelRequest;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Cancel this request?'**
  String get fatCancelTitle;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The Fathalla admin will no longer see this request.'**
  String get fatCancelBody;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The delegate and the papers are removed from Fathalla. You would have to apply again.'**
  String get fatCancelCreateBody;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get fatKeepRequest;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Request cancelled'**
  String get fatCancelled;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Edit request'**
  String get fatEditTitle;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Change details or papers'**
  String get fatUpdateTitle;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The Fathalla admin asked for changes'**
  String get fatAdminAsked;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Needs a change'**
  String get fatNeedsChange;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Other papers'**
  String get fatOtherPapers;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Papers'**
  String get fatAllPapers;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get fatEditInfo;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'On file at Fathalla'**
  String get fatPaperStored;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Refused: {reason}'**
  String fatPaperRefused(String reason);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The admin refused this paper'**
  String get fatPaperRefusedNoReason;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Attach a new file for this paper'**
  String get fatPaperNeedsNew;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Change {paper}'**
  String fatChangeFor(String paper);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Send again'**
  String get fatResend;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Nothing has changed yet'**
  String get fatNothingChanged;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'This change is already at Fathalla.'**
  String get fatAlreadyChanged;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The request is back with the Fathalla admin'**
  String get fatResent;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Replacement card'**
  String get fatLostTitle;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Replacement card receipt'**
  String get fatLostReceipt;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Requests to the Fathalla admin'**
  String get fatDelegateSection;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'They take effect after the Fathalla admin approves'**
  String get fatDelegateSectionHint;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Change details or papers'**
  String get fatDoUpdate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'New card'**
  String get fatDoNewCard;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Replacement card'**
  String get fatDoLostCard;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Suspend delegate'**
  String get fatDoSuspend;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Reactivate delegate'**
  String get fatDoActivate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Remove delegate'**
  String get fatDoDelete;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Ask for a new card?'**
  String get fatAskNewCard;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Ask to suspend the delegate?'**
  String get fatAskSuspend;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Ask to reactivate the delegate?'**
  String get fatAskActivate;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Ask to remove the delegate?'**
  String get fatAskDelete;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The request goes to the Fathalla admin and takes effect only after approval.'**
  String get fatAskBody;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'After the Fathalla admin approves, the delegate is removed from Fathalla only and stays in any other chain.'**
  String get fatAskDeleteBody;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get fatReasonOptional;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Open request: {action} · {status}'**
  String fatOpenRequestNote(String action, String status);

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'This delegate already has an open request. Follow it in Requests, on the Fathalla tab.'**
  String get fatOpenRequest;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'This request was already decided or cancelled.'**
  String get fatRequestClosed;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Your account has no access to the company\'s Fathalla requests. Ask the Fathalla admin to check it.'**
  String get fatNoAccess;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'The connection dropped while sending. Check the request on the Fathalla tab before sending again.'**
  String get fatFollowupUnconfirmed;

  /// TAS-1191 requests at the base chain
  ///
  /// In en, this message translates to:
  /// **'Fathalla is closed for maintenance. Try again later.'**
  String get fatFollowupMaintenance;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Send Fathalla papers'**
  String get fatSendPapers;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'This delegate is not at Fathalla. Send the papers to the Fathalla admin; work in the other chains goes on.'**
  String get fatSendPapersHint;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'This delegate is already at Fathalla.'**
  String get fatAlreadyThere;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'The delegate must be active in one of the company\'s chains first.'**
  String get fatNotActive;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'The delegate\'s stored national ID is not valid. Ask technical support to correct it first.'**
  String get fatBadNationalId;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'The delegate\'s stored mobile number is not valid. Correct it in the delegate\'s details first.'**
  String get fatBadPhone;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'This delegate was just removed from Fathalla. Try again in 10 minutes.'**
  String get fatJustRemoved;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'This delegate has another account in your company. Ask technical support to check it first.'**
  String get fatOldAccount;

  /// TAS-1202 two supervisors sent the same delegate
  ///
  /// In en, this message translates to:
  /// **'Another supervisor in your company already sent this delegate\'s papers to Fathalla. Your draft is kept.'**
  String get fatSentByOther;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'As stored for the delegate; it is not changed here'**
  String get fatIdentityLocked;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Edit what?'**
  String get fatWhereEdit;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Remove from where?'**
  String get fatWhereDelete;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Fathalla only'**
  String get fatWhereBase;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Details or papers, after the Fathalla admin approves'**
  String get fatWhereBaseEdit;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'The delegate stays in the other chains'**
  String get fatWhereBaseDelete;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'All chains'**
  String get fatWhereAll;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Name, mobile and photos in every chain'**
  String get fatWhereAllEdit;

  /// TAS-1193 papers of a delegate who already works in the company
  ///
  /// In en, this message translates to:
  /// **'Removed from the company for good, Fathalla included'**
  String get fatWhereAllDelete;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'New supervisor account'**
  String get inviteSignupTitle;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'{company} invited you to be a supervisor on Tashil.'**
  String inviteSignupIntro(String company);

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Your mobile number'**
  String get invitePhone;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Send me the code'**
  String get inviteSendCode;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Send another code'**
  String get inviteResendCode;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code on WhatsApp. It works for 10 minutes.'**
  String get inviteCodeSentWhatsApp;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code by SMS. It works for 10 minutes.'**
  String get inviteCodeSentSms;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Confirmation code'**
  String get inviteCode;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get inviteCodeRequired;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Enter your name.'**
  String get inviteNameRequired;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match.'**
  String get invitePasswordMismatch;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Create the account'**
  String get inviteSave;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Creating the account…'**
  String get inviteSaving;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Your account is ready'**
  String get inviteSignupDoneTitle;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Sign in with {phone} and the password you chose.'**
  String inviteSignupDone(String phone);

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Opening the sign-up page.'**
  String get inviteSignupWeb;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Open the sign-up page'**
  String get inviteSignupOpenWeb;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'This invitation was already used.'**
  String get inviteErrorUsed;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'This invitation no longer works. Ask for a new one.'**
  String get inviteErrorExpired;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'This invitation does not exist.'**
  String get inviteErrorNotFound;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'The code is wrong.'**
  String get inviteErrorCodeWrong;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'The code expired. Ask for a new one.'**
  String get inviteErrorCodeExpired;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Too many wrong tries. Ask for a new code.'**
  String get inviteErrorCodeLocked;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Try again in an hour.'**
  String get inviteErrorRateLimited;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'This number already has an account.'**
  String get inviteErrorPhoneTaken;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Use a password of at least 8 characters.'**
  String get inviteErrorWeakPassword;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'We could not send the code. Try again in a while.'**
  String get inviteErrorSendFailed;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'We could not finish with this password. Try again or contact support.'**
  String get inviteErrorSignIn;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'The connection is weak or offline. Try again.'**
  String get inviteErrorNetwork;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'We could not finish the sign-up. Try again.'**
  String get inviteErrorGeneric;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'If this number is registered, you will get a link by email, or a code on your phone if your account has no email.'**
  String get resetSentLinkOrCode;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'I have a code'**
  String get resetHaveCode;

  /// TAS-1207 supervisor sign-up by invite
  ///
  /// In en, this message translates to:
  /// **'Open the app'**
  String get inviteBackToApp;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
