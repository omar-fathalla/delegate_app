// TAS-899: the profile hides the birth date row when the delegate has no
// birth date (delegates added from the company web after TAS-898), instead
// of showing today's date. A real birth date is still shown.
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

const _companyUid = 'seed-fake-co-alpha';

Delegate _person({
  required String uid,
  required UserRole role,
  DelegateStatus status = DelegateStatus.active,
  String? statusReason,
  List<DelegateDocument> documents = const [],
  DateTime? birthDate,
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
  birthDate: birthDate,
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


Future<void> _pump(
  WidgetTester tester,
  DateTime? birthDate, {
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final me = _person(
    uid: 'seed-fake-tas899-d1',
    role: UserRole.delegate,
    birthDate: birthDate,
  );
  final auth = _MockAuthBloc();
  when(() => auth.state).thenReturn(AuthAuthenticated(delegate: me));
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
        home: ProfileScreen(delegate: me),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const LoadProfile(uid: '', organizationUID: '', companyUID: ''),
    );
  });

  testWidgets('no birth date: the row is hidden, not today', (tester) async {
    await _pump(tester, null);
    expect(find.text('Phone Number'), findsOneWidget);
    expect(find.text('Date of Birth'), findsNothing);
    expect(find.byIcon(Icons.cake_outlined), findsNothing);
  });

  testWidgets('real birth date: the row shows it', (tester) async {
    await _pump(tester, DateTime(1993, 7, 30));
    expect(find.text('Date of Birth'), findsOneWidget);
    expect(find.byIcon(Icons.cake_outlined), findsOneWidget);
    expect(find.textContaining('1993'), findsWidgets);
  });

  // TAS-907: the profile status row label follows the app language.
  testWidgets('profile status label is localized', (tester) async {
    await _pump(tester, null);
    expect(find.text('Profile status'), findsOneWidget);
    expect(find.text('Profile Status'), findsNothing);

    await _pump(tester, null, locale: const Locale('ar'));
    expect(find.text('حالة الملف'), findsOneWidget);
    expect(find.text('Profile Status'), findsNothing);
  });
}
