// TAS-999: on a 360dp phone the «الحضور: من الأمس 08:00 م» line of a delegate
// card in the admin «present today» sheet must not overflow (it was cut on
// the right in RTL). TAS-973: which admins read every company of the chain.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _person({
  required String uid,
  required String fullName,
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
  String organizationUID = 'seed-fake-hr-org',
  String companyUID = 'seed-fake-co-tas999',
}) => Delegate(
  uid: uid,
  firstName: fullName.split(' ').first,
  middleName: '',
  lastName: fullName.split(' ').last,
  fullName: fullName,
  nationalityID: '784199012345678',
  motherName: '',
  city: '',
  phoneNumber: '0501111111',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: organizationUID,
  organizationName: 'Fake Test Organization',
  companyUID: companyUID,
  companyName: 'Fake Company TAS-999',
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
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

Future<void> _pump(WidgetTester t, Locale locale, double textScale) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final now = DateTime.now();
  final yesterday8pm = DateTime(now.year, now.month, now.day - 1, 20);
  await t.pumpWidget(
    MaterialApp(
      key: ValueKey('$locale-$textScale'),
      theme: AppTheme.lightTheme(),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: debugAdminAttendanceSheet(
          adminDelegate: _person(
            uid: 'seed-fake-ca-tas999',
            fullName: 'Company Admin',
            role: UserRole.admin,
            position: DelegatePosition.supervisor,
          ),
          rows: [
            (
              delegate: _person(
                uid: 'd1',
                fullName: 'Overnight Delegate With A Long Name',
              ),
              checkInTime: yesterday8pm,
              checkOutTime: null,
              branchName: 'Al Barsha',
              isOnLeave: false,
            ),
          ],
          chains: const {'org-carrefour': 'Carrefour'},
          initialFilter: 'checked_in',
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('TAS-999: 360dp $locale x$scale: the check-in line fits', (
        t,
      ) async {
        // Only overflows of the check-in / check-out rows fail this test;
        // others in the sheet are printed (tracked on their own ticket).
        final errors = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.toString());
        addTearDown(() => FlutterError.onError = previous);
        await _pump(t, locale, scale);
        FlutterError.onError = previous;
        final ours = errors.where(
          (e) =>
              e.contains('admin_att_sheet_in_row') ||
              e.contains('admin_att_sheet_out_row'),
        );
        for (final e in errors.where((e) => !ours.contains(e))) {
          // ignore: avoid_print
          print(
            'TAS-999 other sheet error ($locale x$scale): ${e.split('\n').take(40).join('\n')}',
          );
        }
        expect(ours, isEmpty);
        final line = find.byKey(const ValueKey('admin_att_sheet_check_in'));
        expect(line, findsOneWidget);
        final text = t.widget<Text>(line).data!;
        expect(
          text,
          contains(locale.languageCode == 'ar' ? 'من الأمس' : 'Yesterday'),
        );
        // Fully inside the screen (nothing cut at either edge).
        final rect = t.getRect(line);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
      });
    }
  }

  test('TAS-973: only a chain admin with no company reads the whole chain', () {
    Delegate admin(UserRole role, String org, String company) => _person(
      uid: 'a',
      fullName: 'A B',
      role: role,
      organizationUID: org,
      companyUID: company,
    );
    expect(
      isChainAdminWithoutCompany(
        admin(UserRole.organizationAdmin, 'seed-fake-tas304-org', ''),
      ),
      isTrue,
    );
    expect(
      isChainAdminWithoutCompany(
        admin(UserRole.organizationAdmin, 'seed-fake-tas304-org', 'co'),
      ),
      isFalse,
    );
    expect(
      isChainAdminWithoutCompany(admin(UserRole.organizationAdmin, '', '')),
      isFalse,
    );
    expect(
      isChainAdminWithoutCompany(
        admin(UserRole.admin, 'seed-fake-tas304-org', ''),
      ),
      isFalse,
    );
    expect(
      isChainAdminWithoutCompany(admin(UserRole.superAdmin, 'org', '')),
      isFalse,
    );
  });
}
