// TAS-900: the HR web «chain join requests» panel follows the app language.
// English shows no Arabic letter (the chain and company names are English
// here); Arabic keeps today's texts. The data layer's Arabic «chain
// unavailable» message is mapped to a key, every other failure to the
// generic one.
import 'package:delegate_app/features/admin/data/company_chains.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/web/hr_system/company_chain_requests_panel.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _co = 'seed-fake-tas900-co';
final _arabic = RegExp(r'[؀-ۿ]');

final _reviewer = Delegate(
  uid: 'seed-fake-tas900-sa',
  firstName: 'Fake',
  middleName: '',
  lastName: '',
  fullName: 'Fake Reviewer',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1995),
  organizationUID: '',
  organizationName: '',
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
  role: UserRole.superAdmin,
);

List<CompanyChainRequest> _requests(int n) => [
  for (var i = 0; i < n; i++)
    CompanyChainRequest(
      id: 'seed-fake-tas900-r$i',
      status: 'pending',
      companyUID: _co,
      companyName: 'Fake Co',
      organizationUID: 'seed-fake-tas900-o$i',
      organizationName: ['Carrefour', 'Zahran Market', 'Gomla Market'][i % 3],
      supervisorUid: 'seed-fake-tas900-sup',
      supervisorName: 'Fake Supervisor',
      batchId: 'b1',
    ),
];

Future<void> _pump(
  WidgetTester t,
  Locale locale,
  List<CompanyChainRequest> reqs, {
  FakeFirebaseFirestore? db,
}) async {
  t.view.physicalSize = const Size(900, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CompanyChainRequestsPanel(
          reviewer: _reviewer,
          requestsOverride: reqs,
          firestore: db ?? FakeFirebaseFirestore(),
        ),
      ),
    ),
  );
  await t.pump();
}

List<String> _texts(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
];

void main() {
  group('English', () {
    for (final n in [1, 2, 3]) {
      testWidgets('$n request(s): header, company line, no Arabic', (t) async {
        await _pump(t, const Locale('en'), _requests(n));
        expect(find.text('Chain join requests ($n)'), findsOneWidget);
        expect(
          find.text(
            n == 1
                ? 'Request to join 1 chain · Fake Supervisor'
                : 'Request to join $n chains · Fake Supervisor',
          ),
          findsOneWidget,
        );
        expect(find.text('Approve all'), n > 1 ? findsOneWidget : findsNothing);
        for (final s in _texts(t)) {
          expect(_arabic.hasMatch(s), isFalse, reason: s);
        }
      });
    }

    testWidgets('tooltips and the rejection dialog are English', (t) async {
      await _pump(t, const Locale('en'), _requests(1));
      final reject = find.byKey(
        CompanyChainRequestsPanel.rejectKey('seed-fake-tas900-r0'),
      );
      expect(t.widget<IconButton>(reject).tooltip, 'Reject');
      expect(
        t
            .widget<IconButton>(
              find.byKey(
                CompanyChainRequestsPanel.approveKey('seed-fake-tas900-r0'),
              ),
            )
            .tooltip,
        'Approve',
      );
      await t.tap(reject);
      await t.pumpAndSettle();
      expect(find.text('Rejection reason'), findsOneWidget);
      expect(find.text('Write the reason (optional)'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Reject'), findsOneWidget);
      for (final s in _texts(t)) {
        expect(_arabic.hasMatch(s), isFalse, reason: s);
      }
    });

    testWidgets('a successful reject shows the English count', (t) async {
      final db = FakeFirebaseFirestore();
      await db
          .collection(kCompanyChainRequestsCollection)
          .doc('seed-fake-tas900-r0')
          .set({'status': 'pending'});
      await _pump(t, const Locale('en'), _requests(1), db: db);
      await t.tap(
        find.byKey(CompanyChainRequestsPanel.rejectKey('seed-fake-tas900-r0')),
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Reject'));
      await t.pumpAndSettle();
      expect(find.text('Rejected 1 join request.'), findsOneWidget);
    });

    testWidgets('a missing chain shows the English «unavailable» message', (
      t,
    ) async {
      await _pump(t, const Locale('en'), _requests(1));
      await t.tap(
        find.byKey(CompanyChainRequestsPanel.approveKey('seed-fake-tas900-r0')),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'The chain is not available (missing or hidden). Reject the request.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('any other failure shows the generic English message', (
      t,
    ) async {
      // No request doc: update() fails with a non-StateError.
      await _pump(t, const Locale('en'), _requests(1));
      await t.tap(
        find.byKey(CompanyChainRequestsPanel.rejectKey('seed-fake-tas900-r0')),
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Reject'));
      await t.pumpAndSettle();
      expect(
        find.text("Couldn't apply the decision to some requests. Try again."),
        findsOneWidget,
      );
    });
  });

  group('Arabic keeps today\'s texts', () {
    for (final n in [1, 2, 3]) {
      testWidgets('$n request(s)', (t) async {
        await _pump(t, const Locale('ar'), _requests(n));
        expect(find.text('طلبات ضم سلاسل ($n)'), findsOneWidget);
        expect(find.text('طلب ضم $n سلسلة · Fake Supervisor'), findsOneWidget);
        expect(
          find.text('موافقة على الكل'),
          n > 1 ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('dialog and the «unavailable» message', (t) async {
      await _pump(t, const Locale('ar'), _requests(1));
      await t.tap(
        find.byKey(CompanyChainRequestsPanel.rejectKey('seed-fake-tas900-r0')),
      );
      await t.pumpAndSettle();
      expect(find.text('سبب الرفض'), findsOneWidget);
      expect(find.text('اكتب السبب (اختياري)'), findsOneWidget);
      expect(find.text('إلغاء'), findsOneWidget);
      await t.tap(find.text('إلغاء'));
      await t.pumpAndSettle();
      await t.tap(
        find.byKey(CompanyChainRequestsPanel.approveKey('seed-fake-tas900-r0')),
      );
      await t.pumpAndSettle();
      expect(find.text(kCompanyChainUnavailableMessage), findsOneWidget);
    });
  });

  test('success messages for 1, 2 and 3 in both languages', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(en.chainReqRejectedMessage(1), 'Rejected 1 join request.');
    expect(en.chainReqRejectedMessage(2), 'Rejected 2 join requests.');
    expect(
      en.chainReqApprovedMessage(1),
      startsWith('Approved 1 join request.'),
    );
    expect(
      en.chainReqApprovedMessage(3),
      startsWith('Approved 3 join requests.'),
    );
    for (final n in [1, 2, 3]) {
      expect(ar.chainReqRejectedMessage(n), 'تم رفض $n طلب ضم.');
      expect(
        ar.chainReqApprovedMessage(n),
        'تمت الموافقة على $n طلب ضم. فروع السلسلة ستظهر لمناديب الشركة النشطين المدفوع اشتراكهم.',
      );
    }
  });
}
