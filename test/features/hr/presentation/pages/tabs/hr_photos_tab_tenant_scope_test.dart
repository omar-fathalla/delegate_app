// TAS-1062: the «الصور» tab asks for photos scoped to the caller's tenant.
//
// A chain admin (organizationAdmin, no companyUID) used to ask for the
// whole `captured_photos` collection group with no filter. The rules only
// allow an org-scoped list whose query pins `organizationUID` to the
// caller's own chain, so Firestore refused the list (permission-denied).
// Company staff keep the company filter; global staff list across chains.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _MockBranchBloc extends MockBloc<BranchEvent, BranchState>
    implements BranchBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

class _FakeBranchEvent extends Fake implements BranchEvent {}

Delegate _staff({required UserRole role, required String companyUID}) =>
    Delegate(
      uid: 'seed-fake-staff',
      firstName: 'موظف',
      middleName: '',
      lastName: 'تجريبي',
      fullName: 'موظف تجريبي',
      nationalityID: '29501010101234',
      motherName: '',
      city: 'القاهرة',
      phoneNumber: '01000000000',
      gender: DelegateGender.male,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1995, 1, 1),
      organizationUID: 'seed-fake-org',
      organizationName: 'منظمة تجريبية',
      companyUID: companyUID,
      companyName: companyUID.isEmpty ? '' : 'شركة تجريبية',
      status: DelegateStatus.active,
      delegatePublicId: 'seed-fake-staff-pub',
      allReceiptCodes: const [],
      createdAt: DateTime(2024, 1, 1),
      createdBy: 'seed',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: role,
    );

void main() {
  late _MockPhotoBloc photoBloc;

  setUpAll(() {
    registerFallbackValue(_FakePhotoEvent());
    registerFallbackValue(_FakeBranchEvent());
  });

  setUp(() {
    photoBloc = _MockPhotoBloc();
    whenListen(
      photoBloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: PhotoPermissionInitial(),
    );
    when(() => photoBloc.close()).thenAnswer((_) async {});

    final branchBloc = _MockBranchBloc();
    when(() => branchBloc.state).thenReturn(const BranchLoaded(branches: []));
    when(() => branchBloc.stream).thenAnswer((_) => const Stream.empty());
    when(() => branchBloc.close()).thenAnswer((_) async {});

    if (di.sl.isRegistered<PhotoPermissionBloc>()) {
      di.sl.unregister<PhotoPermissionBloc>();
    }
    if (di.sl.isRegistered<BranchBloc>()) di.sl.unregister<BranchBloc>();
    di.sl.registerFactory<PhotoPermissionBloc>(() => photoBloc);
    di.sl.registerFactory<BranchBloc>(() => branchBloc);
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    if (di.sl.isRegistered<PhotoPermissionBloc>()) {
      di.sl.unregister<PhotoPermissionBloc>();
    }
    if (di.sl.isRegistered<BranchBloc>()) di.sl.unregister<BranchBloc>();
  });

  Future<LoadCompanyCapturedPhotosRequested> firstPhotosRequest(
    WidgetTester tester,
    Delegate staff,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: HRPhotosTab(hrDelegate: staff)),
      ),
    );
    await tester.pump();
    final sent = verify(
      () => photoBloc.add(
        captureAny(that: isA<LoadCompanyCapturedPhotosRequested>()),
      ),
    ).captured;
    expect(sent, isNotEmpty);
    return sent.first as LoadCompanyCapturedPhotosRequested;
  }

  testWidgets('chain admin lists its own chain, capped at 200', (tester) async {
    final request = await firstPhotosRequest(
      tester,
      _staff(role: UserRole.organizationAdmin, companyUID: ''),
    );
    expect(request.companyUID, isEmpty);
    expect(request.organizationUID, 'seed-fake-org');
    expect(request.limit, 200);
  });

  testWidgets('company HR keeps the company filter', (tester) async {
    final request = await firstPhotosRequest(
      tester,
      _staff(role: UserRole.hr, companyUID: 'seed-fake-co-alpha'),
    );
    expect(request.companyUID, 'seed-fake-co-alpha');
    expect(request.limit, isNull);
  });

  testWidgets('super admin with no company lists across chains', (
    tester,
  ) async {
    final request = await firstPhotosRequest(
      tester,
      _staff(role: UserRole.superAdmin, companyUID: ''),
    );
    expect(request.companyUID, isEmpty);
    expect(request.organizationUID ?? '', isEmpty);
    expect(request.limit, 200);
  });
}
