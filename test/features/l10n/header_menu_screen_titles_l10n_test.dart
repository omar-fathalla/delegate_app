// TAS-1011: screens opened from the admin / HR header menu show their app
// bar title in the app language. English has no Arabic letters in the title;
// Arabic keeps the exact text Maestro flows match. Fake data only.
import 'package:delegate_app/features/admin/presentation/pages/super_admin_session_control_screen.dart';
import 'package:delegate_app/features/branch_reports/data/branch_location_report_repository.dart';
import 'package:delegate_app/features/branch_reports/presentation/branch_location_reports_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_device_unbind_requests_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/wallet/data/datasources/wallet_remote_data_source.dart';
import 'package:delegate_app/features/wallet/presentation/pages/super_admin_wallets_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp(r'[\u0600-\u06FF]');

Delegate _staff(UserRole role) => Delegate(
  uid: 'fake-tas1011-${role.name}',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Admin',
  fullName: 'Fake Admin',
  nationalityID: '29000000001011',
  motherName: '',
  city: 'Cairo',
  phoneNumber: '01000001011',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'o-fake',
  organizationName: 'Fake Chain',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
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

Future<void> _pump(WidgetTester t, Locale locale, Widget screen) async {
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: screen,
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

/// Every Text inside the AppBar.
List<String> _appBarTexts(WidgetTester t) => t
    .widgetList<Text>(
      find.descendant(of: find.byType(AppBar), matching: find.byType(Text)),
    )
    .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
    .toList();

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  final oa = _staff(UserRole.organizationAdmin);
  final sa = _staff(UserRole.superAdmin);

  final cases =
      <
        ({
          String name,
          Widget Function() build,
          List<String> en,
          List<String> ar,
        })
      >[
        (
          name: 'device unbind requests',
          build: () => HRDeviceUnbindRequestsScreen(
            hrDelegate: oa,
            firestore: FakeFirebaseFirestore(),
          ),
          en: ['Device unlink and link requests'],
          ar: ['طلبات فك وربط الأجهزة'],
        ),
        (
          name: 'branch location reports',
          build: () => BranchLocationReportsScreen(
            viewer: oa,
            repository: BranchLocationReportRepository(
              firestore: FakeFirebaseFirestore(),
            ),
          ),
          en: ['Branch location reports'],
          ar: ['بلاغات أماكن الفروع'],
        ),
        (
          name: 'session control',
          build: () => SuperAdminSessionControlScreen(
            adminDelegate: sa,
            firestore: FakeFirebaseFirestore(),
          ),
          en: [
            'Sessions and forced logout',
            'Direct admin control to make delegates verify again',
          ],
          ar: [
            'إدارة الجلسات والخروج الإجباري',
            'تحكم إداري مباشر لإجبار المناديب على إعادة التحقق',
          ],
        ),
        (
          name: 'wallets',
          build: () => SuperAdminWalletsScreen(
            adminDelegate: sa,
            dataSource: WalletRemoteDataSourceImpl(
              firestore: FakeFirebaseFirestore(),
            ),
          ),
          en: ['Wallets and dues'],
          ar: ['إدارة المحافظ والمستحقات'],
        ),
      ];

  for (final c in cases) {
    testWidgets('English: ${c.name} app bar title has no Arabic', (t) async {
      await _pump(t, const Locale('en'), c.build());
      final texts = _appBarTexts(t);
      for (final title in c.en) {
        expect(texts, contains(title), reason: c.name);
      }
      for (final title in c.en) {
        expect(_arabic.hasMatch(title), isFalse);
      }
      // The old Arabic title / subtitle is gone.
      for (final title in c.ar) {
        expect(find.text(title), findsNothing, reason: c.name);
      }
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('Arabic: ${c.name} app bar title is unchanged', (t) async {
      await _pump(t, const Locale('ar'), c.build());
      final texts = _appBarTexts(t);
      for (final title in c.ar) {
        expect(texts, contains(title), reason: c.name);
      }
      await t.pumpWidget(const SizedBox());
    });
  }
}
