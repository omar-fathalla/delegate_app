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

/// TAS-906: the marketing photo permissions screen follows the app
/// language for every role that opens it. Stored values do not change: the
/// department filter keeps the Arabic value, and `approvedBy` is sent the
/// same in both languages.
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

final _arabic = RegExp(r'[؀-ۿ]');

Delegate _viewer(UserRole role, {String fullName = 'Fake Viewer'}) => Delegate(
  uid: 'seed-fake-viewer',
  firstName: fullName.isEmpty ? '' : 'Fake',
  middleName: '',
  lastName: fullName.isEmpty ? '' : 'Viewer',
  fullName: fullName,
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
  role: role,
);

PhotoPermission _p(
  String id,
  String company, {
  String status = 'approved',
  String? department,
  String? approvedBy,
  List<String> branches = const ['Fake Branch A', 'Fake Branch B'],
}) {
  final now = DateTime.now();
  return PhotoPermission(
    uid: id,
    organizationUID: 'org',
    companyUID: 'co-$id',
    companyName: company,
    companyCode: 7,
    branchIds: [for (var i = 0; i < branches.length; i++) 'br$i'],
    branchNames: branches,
    startDate: now.subtract(const Duration(days: 1)),
    endDate: now.add(const Duration(days: 13)),
    status: status,
    requestedBy: 'seed-fake-d',
    createdAt: now,
    updatedAt: now,
    isSupervisorEnabled: true,
    department: department,
    approvedBy: approvedBy,
  );
}

final _perms = [
  // Approved by a tech-support account with no name (stored Arabic).
  _p('a', 'Fake Canned Co', department: 'معلبات', approvedBy: 'الدعم الفني'),
  _p('b', 'Fake General Co', department: 'عام'),
  _p('c', 'Fake Pending Co', status: 'pending', department: 'معلبات'),
];

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_MockBloc> pump(
    WidgetTester t, {
    required Locale locale,
    required Delegate viewer,
    List<PhotoPermission>? permissions,
  }) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final bloc = _MockBloc();
    when(
      () => bloc.state,
    ).thenReturn(PhotoPermissionsLoaded(permissions: permissions ?? _perms));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: MarketingPermissionsScreen(marketingDelegate: viewer),
        ),
      ),
    );
    await t.pumpAndSettle();
    return bloc;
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
    return out;
  }

  const roles = [
    UserRole.organizationAdmin,
    UserRole.branchesMarketingManager,
    UserRole.marketing,
    UserRole.marketingPromotion,
    UserRole.superAdmin,
    UserRole.technicalSupport,
  ];

  for (final role in roles) {
    testWidgets('English: no Arabic on the screen for ${role.name}', (t) async {
      await pump(t, locale: const Locale('en'), viewer: _viewer(role));
      expect(arabicTexts(t), isEmpty);
      // Promotion roles also have the pending tab.
      if (find.byType(TabBar).evaluate().isNotEmpty) {
        await t.tap(find.text('Pending requests'));
        await t.pumpAndSettle();
        expect(arabicTexts(t), isEmpty);
      }
    });
  }

  testWidgets('English: card facts, status and department are translated', (
    t,
  ) async {
    await pump(
      t,
      locale: const Locale('en'),
      viewer: _viewer(UserRole.organizationAdmin),
    );
    expect(find.text('Active photo permissions'), findsOneWidget);
    expect(find.text('All departments'), findsOneWidget);
    expect(find.text('Department: Canned food'), findsOneWidget);
    expect(find.text('2 branches'), findsWidgets);
    expect(find.text('Active'), findsWidgets);
    expect(find.textContaining('14 days'), findsWidgets);
    expect(find.byTooltip('Pin filter'), findsOneWidget);
    expect(find.byTooltip('Refresh data'), findsOneWidget);
    expect(find.text('Technical support'), findsOneWidget);
  });

  testWidgets('Arabic: the texts stay exactly as before', (t) async {
    await pump(
      t,
      locale: const Locale('ar'),
      viewer: _viewer(UserRole.organizationAdmin),
    );
    expect(find.text('أذونات التصوير النشطة'), findsOneWidget);
    expect(find.text('كل الأقسام'), findsOneWidget);
    expect(find.text('القسم: معلبات'), findsOneWidget);
    expect(find.text('2 فروع'), findsWidgets);
    expect(find.text('نشط'), findsWidgets);
    expect(find.textContaining('14 يوم'), findsWidgets);
    expect(find.byTooltip('تثبيت الفلتر'), findsOneWidget);
    expect(find.byTooltip('تحديث البيانات'), findsOneWidget);
    expect(find.text('الدعم الفني'), findsOneWidget);
  });

  testWidgets('Arabic: review roles keep the status chips and search hint', (
    t,
  ) async {
    await pump(
      t,
      locale: const Locale('ar'),
      viewer: _viewer(UserRole.technicalSupport),
    );
    expect(find.text('إدارة واعتماد أذونات التصوير'), findsOneWidget);
    expect(find.text('الكل (3)'), findsOneWidget);
    expect(find.text('النشطة (2)'), findsOneWidget);
    expect(find.text('المعلقة (1)'), findsOneWidget);
    expect(find.text('المنتهية / المرفوضة (0)'), findsOneWidget);
    expect(find.text('البحث بكود الشركة أو اسم الشركة'), findsOneWidget);
  });

  testWidgets('a pinned Arabic department still filters in English', (t) async {
    SharedPreferences.setMockInitialValues({
      'pinned_photo_departments_seed-fake-viewer': ['معلبات'],
    });
    await pump(
      t,
      locale: const Locale('en'),
      viewer: _viewer(UserRole.organizationAdmin),
    );
    // The chip shows the label; the stored value still filters the list.
    expect(find.text('Canned food'), findsOneWidget);
    expect(find.textContaining('Fake Canned Co'), findsWidgets);
    expect(find.textContaining('Fake General Co'), findsNothing);
    expect(find.byTooltip('Unpin filter'), findsOneWidget);
  });

  testWidgets('English search finds a department by its English label', (
    t,
  ) async {
    await pump(
      t,
      locale: const Locale('en'),
      viewer: _viewer(UserRole.technicalSupport),
    );
    await t.tap(find.text('All (3)'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(SearchBar), 'canned');
    await t.pumpAndSettle();
    expect(find.textContaining('Fake Canned Co'), findsWidgets);
    expect(find.textContaining('Fake Pending Co'), findsWidgets);
    expect(find.textContaining('Fake General Co'), findsNothing);
  });

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('approvedBy is sent unchanged in ${locale.languageCode}', (
      t,
    ) async {
      final bloc = await pump(
        t,
        locale: locale,
        viewer: _viewer(UserRole.technicalSupport, fullName: ''),
        permissions: [_p('c', 'Fake Pending Co', status: 'pending')],
      );
      await t.tap(
        find.text(locale.languageCode == 'ar' ? 'المعلقة (1)' : 'Pending (1)'),
      );
      await t.pumpAndSettle();
      await t.tap(
        find.text(locale.languageCode == 'ar' ? 'موافقة' : 'Approve'),
      );
      await t.pump();
      final event = verify(
        () => bloc.add(captureAny()),
      ).captured.whereType<ApprovePermissionRequested>().single;
      expect(event.approvedBy, 'الدعم الفني');
      expect(event.status, 'approved');
    });
  }
}
