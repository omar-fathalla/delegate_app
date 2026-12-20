import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_photos_and_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-981: the super admin «Photos and photo permissions» screen follows
/// the app language. Data (company and branch names) is shown as stored;
/// stored departments are shown through their label.
/// TAS-990: action results reach the screen as a kind and are translated.
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

final _arabic = RegExp(r'[؀-ۿ]');

Delegate _superAdmin() => Delegate(
  uid: 'seed-fake-sa',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Admin',
  fullName: 'Fake Admin',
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
  role: UserRole.superAdmin,
);

final _start = DateTime(2026, 12, 14);

PhotoPermission _p(
  String id,
  String company, {
  String status = 'approved',
  String? department,
  bool supervisorEnabled = true,
}) {
  return PhotoPermission(
    uid: id,
    organizationUID: 'org',
    companyUID: 'co-$id',
    companyName: company,
    companyCode: 7,
    branchIds: const ['br0', 'br1'],
    branchNames: const ['Fake Branch A', 'Fake Branch B'],
    startDate: _start,
    endDate: DateTime.now().add(const Duration(days: 30)),
    status: status,
    requestedBy: 'seed-fake-d',
    createdAt: _start,
    updatedAt: _start,
    isSupervisorEnabled: supervisorEnabled,
    department: department,
  );
}

final _perms = [
  _p('a', 'Fake Pending Co', status: 'pending', department: 'عام'),
  _p('b', 'Fake Canned Co', department: 'معلبات'),
  _p('c', 'Fake Paused Co', department: 'عام', supervisorEnabled: false),
  _p('d', 'Fake Rejected Co', status: 'rejected'),
];

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));

  late _MockBloc permissionsBloc;
  late _MockBloc photosBloc;
  late StreamController<PhotoPermissionState> permissionsStates;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    permissionsBloc = _MockBloc();
    photosBloc = _MockBloc();
    permissionsStates = StreamController<PhotoPermissionState>.broadcast();
    whenListen(
      permissionsBloc,
      permissionsStates.stream,
      initialState: PhotoPermissionsLoaded(permissions: _perms),
    );
    when(() => photosBloc.state).thenReturn(PhotoPermissionInitial());
    var n = 0;
    final getIt = GetIt.instance;
    if (getIt.isRegistered<PhotoPermissionBloc>()) {
      getIt.unregister<PhotoPermissionBloc>();
    }
    // The screen takes the permissions bloc first, then the photos bloc.
    getIt.registerFactory<PhotoPermissionBloc>(
      () => n++ == 0 ? permissionsBloc : photosBloc,
    );
  });

  tearDown(() async {
    await permissionsStates.close();
    final getIt = GetIt.instance;
    if (getIt.isRegistered<PhotoPermissionBloc>()) {
      getIt.unregister<PhotoPermissionBloc>();
    }
  });

  Future<void> pump(WidgetTester t, Locale locale, {bool tall = false}) async {
    // 360dp wide (the smallest phones), tall enough to build every card.
    t.view.physicalSize = Size(1080, tall ? 9000 : 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: SuperAdminPhotosAndPermissionsScreen(delegate: _superAdmin()),
      ),
    );
    await t.pumpAndSettle();
  }

  /// Every visible string (texts, tooltips, hints) that has Arabic letters.
  List<String> arabicTexts(WidgetTester t) {
    final out = <String>[];
    for (final e in find.byType(Text).evaluate()) {
      final w = e.widget as Text;
      final s = w.data ?? w.textSpan?.toPlainText() ?? '';
      if (_arabic.hasMatch(s)) out.add(s);
    }
    for (final e in find.byType(RichText).evaluate()) {
      final s = (e.widget as RichText).text.toPlainText();
      if (_arabic.hasMatch(s)) out.add(s);
    }
    for (final e in find.byType(Tooltip).evaluate()) {
      final s = (e.widget as Tooltip).message ?? '';
      if (_arabic.hasMatch(s)) out.add(s);
    }
    for (final e in find.byType(TextField).evaluate()) {
      final s = (e.widget as TextField).decoration?.hintText ?? '';
      if (_arabic.hasMatch(s)) out.add(s);
    }
    return out;
  }

  Future<void> expandAllCards(WidgetTester t) async {
    final toggles = find.ancestor(
      of: find.byType(AnimatedRotation),
      matching: find.byType(IconButton),
    );
    final count = toggles.evaluate().length;
    for (var i = 0; i < count; i++) {
      await t.ensureVisible(toggles.at(i));
      await t.tap(toggles.at(i), warnIfMissed: false);
      await t.pumpAndSettle();
    }
  }

  testWidgets('English: no Arabic on any tab (TAS-981)', (t) async {
    await pump(t, const Locale('en'), tall: true);
    expect(arabicTexts(t), isEmpty, reason: 'pending view');

    // Every permission, expanded.
    await t.tap(find.text('Total permissions'));
    await t.pumpAndSettle();
    await expandAllCards(t);
    expect(find.text('Edit validity'), findsNWidgets(_perms.length));
    expect(arabicTexts(t), isEmpty, reason: 'all permissions, expanded');

    // Field photos: branches, then one branch.
    await t.tap(find.text('Field photos'));
    await t.pumpAndSettle();
    expect(arabicTexts(t), isEmpty, reason: 'branches');
    await t.tap(find.text('Fake Branch A').first);
    await t.pumpAndSettle();
    expect(arabicTexts(t), isEmpty, reason: 'one branch');

    // Financial report.
    await t.tap(find.text('Billing'));
    await t.pumpAndSettle();
    expect(arabicTexts(t), isEmpty, reason: 'billing');
  });

  testWidgets('English: header, filters and card facts are translated', (
    t,
  ) async {
    await pump(t, const Locale('en'));
    expect(find.text('Photos & Permissions Hub'), findsOneWidget);
    expect(find.text('Super admin'), findsOneWidget);
    expect(find.byTooltip('Refresh data'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.text('Pending approval'), findsOneWidget);
    expect(find.text('All companies'), findsOneWidget);
    expect(find.text('All departments'), findsOneWidget);
    expect(find.text('Awaiting approval'), findsWidgets);
    expect(find.text('Department: General'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('2 branches'), findsOneWidget);
    expect(find.textContaining('Valid: 2026/12/14 - '), findsOneWidget);
  });

  testWidgets('Arabic: the texts stay exactly as before', (t) async {
    await pump(t, const Locale('ar'));
    expect(find.text('الصور وأذونات التصوير'), findsOneWidget);
    expect(find.text('سوبر أدمن'), findsOneWidget);
    expect(find.byTooltip('تحديث البيانات'), findsOneWidget);
    expect(find.text('أذونات التصوير'), findsOneWidget);
    expect(find.text('الصور الميدانية'), findsOneWidget);
    expect(find.text('التقرير المالي'), findsOneWidget);
    expect(find.text('إجمالي الأذونات'), findsOneWidget);
    expect(find.text('قيد الاعتماد'), findsOneWidget);
    expect(find.text('كل الشركات'), findsOneWidget);
    expect(find.text('كل الأقسام'), findsOneWidget);
    expect(find.text('القسم: عام'), findsOneWidget);
    expect(find.text('اعتماد'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
    expect(find.text('2 فروع'), findsOneWidget);
    expect(find.textContaining('الصلاحية: 2026/12/14 - '), findsOneWidget);
    expect(find.text('طلب إذن تصوير ينتظر قرار السوبر أدمن:'), findsOneWidget);
  });

  for (final (locale, text) in [
    (const Locale('en'), 'Photo permission paused.'),
    (const Locale('ar'), 'تم إيقاف/تجميد إذن التصوير مؤقتاً.'),
  ]) {
    testWidgets('TAS-990: action result snackbar in ${locale.languageCode}', (
      t,
    ) async {
      await pump(t, locale);
      permissionsStates.add(
        PermissionActionSuccess(
          permission: _perms[1],
          result: PhotoPermissionActionResult.paused,
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(text), findsOneWidget);
    });
  }


  testWidgets('Arabic: every card expanded fits at 360dp', (t) async {
    await pump(t, const Locale('ar'), tall: true);
    await t.tap(find.text('إجمالي الأذونات'));
    await t.pumpAndSettle();
    await expandAllCards(t);
    expect(find.text('الفروع المشمولة بالإذن:'), findsNWidgets(_perms.length));
    expect(find.text('تعديل الصلاحية'), findsNWidgets(_perms.length));
  });
}
