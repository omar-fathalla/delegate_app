import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-956: the status filters on «أذونات التصوير» are four FilterChips
/// (one selected at a time) with the theme's default colours, and picking
/// one filters the list.
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

Delegate _viewer() => Delegate(
  uid: 'seed-fake-tas956-viewer',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Viewer',
  fullName: 'Fake Viewer',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  // technicalSupport: can approve (status filters shown), no tabs.
  role: UserRole.technicalSupport,
);

PhotoPermission _p(
  String id,
  String company, {
  String status = 'approved',
  int startOffset = -1,
  int endOffset = 13,
}) {
  final now = DateTime.now();
  return PhotoPermission(
    uid: id,
    organizationUID: 'org',
    companyUID: 'co-$id',
    companyName: company,
    companyCode: 7,
    branchIds: const ['br0'],
    branchNames: const ['Fake Branch A'],
    startDate: now.add(Duration(days: startOffset)),
    endDate: now.add(Duration(days: endOffset)),
    status: status,
    requestedBy: 'seed-fake-d',
    createdAt: now,
    updatedAt: now,
    isSupervisorEnabled: true,
    department: 'عام',
  );
}

final _perms = [
  _p('a1', 'Fake Active Co'),
  _p('p1', 'Fake Pending Co', status: 'pending'),
  _p('r1', 'Fake Rejected Co', status: 'rejected'),
  _p('e1', 'Fake Expired Co', startOffset: -20, endOffset: -5),
];

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final bloc = _MockBloc();
    when(
      () => bloc.state,
    ).thenReturn(PhotoPermissionsLoaded(permissions: _perms));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: MarketingPermissionsScreen(marketingDelegate: _viewer()),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder chip(String label) => find.widgetWithText(FilterChip, label);

  // The filter row scrolls sideways; bring the chip in view first.
  Future<void> tapChip(WidgetTester t, String label) async {
    await t.ensureVisible(chip(label));
    await t.pumpAndSettle();
    await t.tap(chip(label));
    await t.pumpAndSettle();
  }

  FilterChip chipWidget(WidgetTester t, String label) =>
      t.widget<FilterChip>(chip(label));

  const all = 'All (4)';
  const active = 'Active (1)';
  const pending = 'Pending (1)';
  const expired = 'Expired / rejected (2)';

  testWidgets('four status FilterChips, theme defaults, no ChoiceChip', (
    t,
  ) async {
    await pump(t);
    expect(find.byType(ChoiceChip), findsNothing);
    for (final label in [all, active, pending, expired]) {
      expect(chip(label), findsOneWidget, reason: label);
      final w = chipWidget(t, label);
      expect(w.selectedColor, isNull, reason: label);
      expect(w.labelStyle, isNull, reason: label);
      expect(w.checkmarkColor, isNull, reason: label);
    }
    // The screen opens on the active permissions.
    expect(chipWidget(t, active).selected, isTrue);
    expect(chipWidget(t, all).selected, isFalse);
  });

  testWidgets('picking a status filter shows only those permissions', (
    t,
  ) async {
    await pump(t);
    // Default: active only.
    expect(find.text('Fake Active Co'), findsWidgets);
    expect(find.text('Fake Expired Co'), findsNothing);
    expect(find.text('Fake Rejected Co'), findsNothing);

    await tapChip(t, all);
    expect(chipWidget(t, all).selected, isTrue);
    expect(chipWidget(t, active).selected, isFalse);
    // The list is lazy: the first cards (active, pending) are built.
    expect(find.text('Fake Active Co'), findsWidgets);
    expect(find.text('Fake Pending Co'), findsWidgets);

    await tapChip(t, pending);
    expect(chipWidget(t, pending).selected, isTrue);
    expect(find.text('Fake Pending Co'), findsWidgets);
    expect(find.text('Fake Active Co'), findsNothing);

    await tapChip(t, expired);
    expect(chipWidget(t, expired).selected, isTrue);
    expect(chipWidget(t, pending).selected, isFalse);
    expect(find.text('Fake Expired Co'), findsWidgets);
    expect(find.text('Fake Rejected Co'), findsWidgets);
    expect(find.text('Fake Active Co'), findsNothing);

    // Tapping the selected chip keeps it selected (single choice).
    await tapChip(t, expired);
    expect(chipWidget(t, expired).selected, isTrue);
  });
}
