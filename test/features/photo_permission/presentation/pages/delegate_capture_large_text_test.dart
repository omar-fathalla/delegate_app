import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-815: on the M31 (360dp, text 200%) «تصوير العروض» showed
/// «ـة تجريبية DEV» and «ـرع تجريبي DEV»: the one-line field scrolled the
/// start of the chain and branch names (the right in Arabic) out of view.
/// A long name now wraps to a second line. Fake data only.
class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

const _branch = 'فرع تجريبي DEV بالمنطقة الصناعية الجديدة';

Delegate _user() => Delegate(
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
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية DEV',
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
  role: UserRole.delegate,
);

PhotoPermission _perm() => PhotoPermission(
  uid: 'seed-fake-pp',
  organizationUID: 'seed-fake-org',
  companyUID: 'seed-fake-co',
  companyName: 'شركة تجريبية',
  branchIds: const ['b0'],
  branchNames: const [_branch],
  startDate: DateTime(2026, 11, 1),
  endDate: DateTime(2026, 12, 30),
  status: 'approved',
  requestedBy: 'seed',
  createdAt: DateTime(2026, 11, 1),
  updatedAt: DateTime(2026, 11, 1),
  isSupervisorEnabled: false,
);

void main() {
  setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

  Future<RenderEditable> branchField(WidgetTester t, double scale) async {
    final bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: OngoingPermissionsLoaded(permissions: [_perm()]),
    );
    t.view.physicalSize = const Size(360, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: DelegateCameraCaptureScreen(delegate: _user()),
        ),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
    final field = find.descendant(
      of: find.byWidgetPredicate(
        (w) => '${w.key}'.contains('branch_dropdown_'),
      ),
      matching: find.byType(EditableText),
    );
    expect(t.widget<EditableText>(field).controller.text, _branch);
    return t.state<EditableTextState>(field).renderEditable;
  }

  testWidgets('normal text: at most two lines, never more', (t) async {
    final r = await branchField(t, 1);
    expect(r.maxLines, 2);
    expect(r.size.height, lessThan(r.preferredLineHeight * 2.5));
  });

  testWidgets('200% on 360dp: a long branch name wraps, not scrolls', (
    t,
  ) async {
    final r = await branchField(t, 2);
    expect(r.maxLines, 2);
    // Two lines tall: the whole start of the name is laid out, nothing is
    // scrolled away.
    expect(r.size.height, greaterThan(r.preferredLineHeight * 1.5));
  });
}
