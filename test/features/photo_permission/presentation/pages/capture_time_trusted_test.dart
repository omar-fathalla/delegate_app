import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/services/trusted_time_anchor.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-556: each photo keeps the capture time and whether it was trusted
/// from the one reading made when it was taken. Changing the branch
/// re-stamps the photo but makes no new reading; a new photo makes one.
/// Fake data only.
class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

Delegate _user({
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: 'seed-fake-u',
  firstName: 'مستخدم',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مستخدم تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  // Empty: the header's company-code lookup skips Firestore in tests.
  companyUID: 'seed-fake-co',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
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

PhotoPermission _perm(Map<String, String> branches, {String? department}) =>
    PhotoPermission(
      uid: 'seed-fake-pp',
      organizationUID: 'seed-fake-org',
      companyUID: 'seed-fake-co',
      companyName: 'شركة تجريبية',
      branchIds: branches.keys.toList(),
      branchNames: branches.values.toList(),
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      status: 'approved',
      requestedBy: 'seed',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
      isSupervisorEnabled: false,
      department: department,
    );

Branch _b(String id, String name) => Branch(
  id: id,
  branchName: name,
  latitude: 0,
  longitude: 0,
  geofenceRadius: 300,
  organizationUID: 'seed-fake-org',
);

void main() {
  setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

  testWidgets('branch change keeps takenAt and timeTrusted; a new photo reads '
      'the clock again', (t) async {
    final t1 = DateTime.utc(2026, 12, 10, 7, 30);
    final t2 = DateTime.utc(2026, 12, 10, 7, 45);
    final readings = [
      TrustedNow(at: t1, trusted: false),
      TrustedNow(at: t2, trusted: true),
    ];
    var clockReads = 0;
    final stamps = <(String, DateTime)>[];

    final bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: OngoingPermissionsLoaded(
        permissions: [
          _perm({'b1': 'Fake Branch One', 'b2': 'Fake Branch Two'}),
        ],
      ),
    );
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: DelegateCameraCaptureScreen(
            delegate: _user(),
            loadBranches: (_) async => ChainBranches([
              _b('b1', 'Fake Branch One'),
              _b('b2', 'Fake Branch Two'),
            ]),
            photoClock: () => readings[clockReads++],
            pickPhoto: () async => XFile('seed-fake-shot.jpg'),
            stampPhoto:
                (
                  original, {
                  required branchName,
                  required capturedAt,
                  geo,
                  place,
                }) async {
                  stamps.add((branchName, capturedAt));
                  return File('seed-fake-shot_${stamps.length}.jpg');
                },
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();

    Future<void> pickBranch(String name) async {
      await t.tap(find.byType(DropdownMenu<String>).last);
      await t.pumpAndSettle();
      await t.tap(find.text(name).last);
      await t.pumpAndSettle();
    }

    await pickBranch('Fake Branch One');
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(clockReads, 1);
    expect(stamps.last.$1, 'Fake Branch One');

    // Another branch: the photo is stamped again with the same time, and
    // no new clock reading is made.
    await pickBranch('Fake Branch Two');
    expect(stamps.last.$1, 'Fake Branch Two');
    expect(stamps.last.$2, SubscriptionCycleHelper.cairoTime(t1));
    expect(clockReads, 1, reason: 're-stamping makes no new reading');

    // A new photo makes its own reading.
    await t.tap(find.byKey(const Key('capture_add_photo')));
    await t.pumpAndSettle();
    expect(clockReads, 2);

    await t.tap(find.byKey(const Key('photo_submit_button')));
    await t.pumpAndSettle();
    final sent = verify(
      () => bloc.add(captureAny()),
    ).captured.whereType<UploadBatchPhotosRequested>().single;
    expect(sent.branchId, 'b2');
    expect(sent.shots.map((s) => s.capturedAt), [t1, t2]);
    expect(sent.shots.map((s) => s.timeTrusted), [false, true]);
  });
}
