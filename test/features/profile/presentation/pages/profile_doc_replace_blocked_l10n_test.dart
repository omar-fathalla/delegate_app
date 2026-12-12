import 'package:delegate_app/core/security/delegate_status_policy.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:delegate_app/features/profile/presentation/pages/profile_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends Mock implements AuthBloc {}

class _MockProfileBloc extends Mock implements ProfileBloc {}

/// TAS-864: a company supervisor who tries to change the photo of a delegate
/// waiting for review of a new ID card gets the block message in the app
/// language (it was hard-coded Arabic), and no source sheet opens.
const _companyUid = 'seed-fake-co-alpha';

Delegate _person({
  required String uid,
  required UserRole role,
  DelegateStatus status = DelegateStatus.active,
  String? statusReason,
  List<DelegateDocument> documents = const [],
}) => Delegate(
  uid: uid,
  firstName: 'Fake',
  middleName: '',
  lastName: 'Person',
  fullName: 'Fake Person',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: _companyUid,
  companyName: 'Fake Company Alpha',
  status: status,
  statusReason: statusReason,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: documents.length,
  version: 1,
  documents: documents,
  role: role,
);

Future<void> _pumpAndTapEdit(
  WidgetTester tester,
  Locale locale, {
  bool pendingIdReview = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final supervisor = _person(uid: 'seed-fake-sup1', role: UserRole.admin);
  final target = _person(
    uid: 'seed-fake-d1',
    role: UserRole.delegate,
    status: pendingIdReview ? DelegateStatus.pending : DelegateStatus.active,
    statusReason: pendingIdReview ? kSupervisorIdReuploadReason : null,
    documents: const [
      DelegateDocument(
        documentKey: DocumentKey.personalPhoto,
        documentStatus: DocumentStatus.approved,
        documentURL: '',
      ),
    ],
  );

  // The policy itself says "blocked" for this pair (TAS-771).
  expect(
    supervisorDocReplaceBlockedDuringIdReview(
      target: target,
      viewerRole: supervisor.role,
      viewerUid: supervisor.uid,
      viewerCompanyUID: supervisor.companyUID,
      viewerIsDocApprover: false,
      docType: 'personalPhoto',
    ),
    pendingIdReview,
  );

  final auth = _MockAuthBloc();
  when(() => auth.state).thenReturn(AuthAuthenticated(delegate: supervisor));
  when(() => auth.stream).thenAnswer((_) => const Stream.empty());
  when(() => auth.close()).thenAnswer((_) async {});

  final profile = _MockProfileBloc();
  when(() => profile.state).thenReturn(ProfileInitial());
  when(() => profile.stream).thenAnswer((_) => const Stream.empty());
  when(() => profile.close()).thenAnswer((_) async {});
  when(() => profile.add(any())).thenAnswer((_) {});

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: auth),
        BlocProvider<ProfileBloc>.value(value: profile),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfileScreen(delegate: target, initialTabIndex: 1),
      ),
    ),
  );
  await tester.pump();

  final edit = find.byIcon(Icons.edit_rounded);
  expect(edit, findsOneWidget);
  // The card button that opens the flow follows the language too.
  expect(
    find.text(
      locale.languageCode == 'en' ? 'Edit / Replace' : 'تعديل / استبدال',
    ),
    findsOneWidget,
  );
  await tester.tap(edit);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const LoadProfile(uid: '', organizationUID: '', companyUID: ''),
    );
  });

  final arabicLetter = RegExp(r'[؀-ۿ]');

  testWidgets('English: the block message is English, no sheet opens', (
    tester,
  ) async {
    await _pumpAndTapEdit(tester, const Locale('en'));

    expect(
      find.text(
        'The delegate is waiting for the new ID card to be reviewed. '
        'You can change the photo or receipt after it is approved.',
      ),
      findsOneWidget,
    );
    final snackTexts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data ?? '')
        .join(' ');
    expect(snackTexts, isNotEmpty);
    expect(arabicLetter.hasMatch(snackTexts), isFalse, reason: snackTexts);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('Arabic: the block message stays Arabic, no sheet opens', (
    tester,
  ) async {
    await _pumpAndTapEdit(tester, const Locale('ar'));

    expect(
      find.text(
        'المندوب مستني مراجعة البطاقة الجديدة. '
        'تقدر تغيّر الصورة أو الإيصال بعد ما الإدارة توافق.',
      ),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('English: the replace sheet of an active delegate is English', (
    tester,
  ) async {
    await _pumpAndTapEdit(tester, const Locale('en'), pendingIdReview: false);

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Update Personal Photo'), findsOneWidget);
    expect(find.text('Take a photo with the camera'), findsOneWidget);
    expect(find.text('Choose a photo from the gallery'), findsOneWidget);
    final sheetTexts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data ?? '')
        .join(' ');
    expect(arabicLetter.hasMatch(sheetTexts), isFalse, reason: sheetTexts);
  });

  test('every message of the replace and review path is English in en', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    final enTexts = [
      en.profileDocReplaceBlockedDuringIdReview,
      en.profileDocEditSheetTitle('Personal Photo'),
      en.profileDocEditTakePhoto,
      en.profileDocEditPickFromGallery,
      en.profileDocEditUploading,
      en.profileDocEditSupervisorIdSent('Personal Photo'),
      en.profileDocEditSupervisorDocSent('Personal Photo'),
      en.profileDocEditUpdated('Personal Photo'),
      en.profileDocEditSentForReview('Personal Photo'),
      en.profileDocNationalIdFront,
      en.profileDocNationalIdBack,
      en.profileDocEditReplace,
      en.profileDocApprove,
      en.profileDocReject,
      en.profileDocApproved('Personal Photo'),
      en.profileDocRejected('Personal Photo'),
    ];
    for (final t in enTexts) {
      expect(arabicLetter.hasMatch(t), isFalse, reason: t);
    }
    // The supervisor ID / other-document messages are not swapped.
    expect(en.profileDocEditSupervisorIdSent('X'), contains('ID card'));
    expect(en.profileDocEditSupervisorDocSent('X'), contains('keeps working'));
    // Arabic stays exactly as it was before the keys.
    expect(
      ar.profileDocEditSupervisorIdSent('الصورة الشخصية'),
      'تم تحديث الصورة الشخصية. المندوب هيقف لحد ما الإدارة تراجع البطاقة.',
    );
    expect(
      ar.profileDocEditSupervisorDocSent('الصورة الشخصية'),
      'تم تحديث الصورة الشخصية وهيتراجع من الإدارة، والمندوب يفضل شغال.',
    );
    expect(ar.profileDocEditUpdated('X'), 'تم تحديث X بنجاح!');
    expect(
      ar.profileDocEditSentForReview('X'),
      'اترفع X، ومستني مراجعة. تقدر تشتغل عادي لحد ما يتراجع',
    );
    expect(ar.profileDocNationalIdFront, 'بطاقة الرقم القومي (الوجه)');
    expect(ar.profileDocNationalIdBack, 'بطاقة الرقم القومي (الظهر)');
    expect(ar.profileDocApproved('X'), 'تم اعتماد X');
    expect(ar.profileDocRejected('X'), 'تم رفض X');
  });
}
