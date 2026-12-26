import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/supervisor_penalty_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _d({
  String uid = 'd1',
  DelegatePosition position = DelegatePosition.promoter,
  String companyUID = 'c1',
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: 'a',
  middleName: 'b',
  lastName: 'c',
  fullName: 'مندوب $uid',
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '010',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: 'o1',
  organizationName: 'O',
  companyUID: companyUID,
  companyName: 'C',
  status: DelegateStatus.active,
  delegatePublicId: 'p',
  allReceiptCodes: const [],
  createdAt: DateTime(2020),
  createdBy: 'x',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
  allOrganizationNames: const [],
);

void main() {
  // The company supervisor is a staff account (UserRole.admin); the app
  // also gives staff position supervisor (auth_remote_data_source.dart).
  final sup = _d(
    uid: 's1',
    position: DelegatePosition.supervisor,
    role: UserRole.admin,
  );

  group('SupervisorPenaltySheet.canAdd (TAS-424)', () {
    test('company supervisor and HR on a delegate of their company', () {
      expect(SupervisorPenaltySheet.canAdd(viewer: sup, target: _d()), isTrue);
      expect(
        SupervisorPenaltySheet.canAdd(
          viewer: _d(uid: 'h1', role: UserRole.hr),
          target: _d(),
        ),
        isTrue,
      );
    });
    test('never a delegate, even with position supervisor', () {
      expect(
        SupervisorPenaltySheet.canAdd(
          viewer: _d(uid: 'sd', position: DelegatePosition.supervisor),
          target: _d(),
        ),
        isFalse,
      );
      expect(
        SupervisorPenaltySheet.canAdd(
          viewer: _d(uid: 'p1'),
          target: _d(),
        ),
        isFalse,
      );
    });
    test('not on itself, not on another company, not other staff', () {
      expect(SupervisorPenaltySheet.canAdd(viewer: sup, target: sup), isFalse);
      expect(
        SupervisorPenaltySheet.canAdd(
          viewer: sup,
          target: _d(companyUID: 'c2'),
        ),
        isFalse,
      );
      expect(
        SupervisorPenaltySheet.canAdd(
          viewer: _d(uid: 'm1', role: UserRole.marketing),
          target: _d(),
        ),
        isFalse,
      );
      expect(
        SupervisorPenaltySheet.canAdd(viewer: null, target: _d()),
        isFalse,
      );
    });
  });

  // TAS-432 (Grok review, point 1): open the sheet through the real
  // show() path, so it sits in a modal route above a page Scaffold. A
  // SnackBar from the sheet would land in that page Scaffold, behind the
  // modal barrier, and a plain find.text would still find it. So the error
  // must be a descendant of the sheet, and no SnackBar may exist.
  for (final desktop in [false, true]) {
    testWidgets(
      'a refusal shows inside the ${desktop ? 'dialog' : 'modal sheet'} '
      'opened by show() (TAS-432)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1200, 900)
            : const Size(400, 900);
        addTearDown(tester.view.reset);
        const refusal = 'المندوب مش موجود في شركتك.';
        bool? result = false;
        var resolved = false;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('ar'),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    key: const Key('open_penalty_sheet'),
                    onPressed: () async {
                      result = await SupervisorPenaltySheet.show(
                        context,
                        delegate: _d(),
                        supervisor: sup,
                        submitOverride: (_) async =>
                            throw FirebaseFunctionsException(
                              code: 'not-found',
                              message: refusal,
                            ),
                      );
                      resolved = true;
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_penalty_sheet')));
        await tester.pumpAndSettle();

        // The real modal route: bottom sheet on a phone, Dialog on desktop.
        expect(find.byType(desktop ? Dialog : BottomSheet), findsOneWidget);
        final sheet = find.byType(SupervisorPenaltySheet);
        expect(
          find.ancestor(
            of: sheet,
            matching: find.byType(desktop ? Dialog : BottomSheet),
          ),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('supervisor_penalty_title')),
          'تأخير',
        );
        await tester.enterText(
          find.byKey(const Key('supervisor_penalty_amount')),
          '25',
        );
        await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
        await tester.pumpAndSettle();

        // The error is inside the sheet, not anywhere in the tree.
        final error = find.descendant(
          of: sheet,
          matching: find.byKey(const Key('supervisor_penalty_error')),
        );
        expect(error, findsOneWidget);
        expect(tester.widget<Text>(error).data, refusal);
        expect(
          find.descendant(of: sheet, matching: find.text(refusal)),
          findsOneWidget,
        );
        // Nothing behind the barrier: one copy of the text, no SnackBar.
        expect(find.text(refusal), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);

        // The sheet stays open, the data is kept, the button works again.
        expect(resolved, isFalse);
        expect(result, isFalse);
        expect(sheet, findsOneWidget);
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(const Key('supervisor_penalty_title')),
              )
              .controller!
              .text,
          'تأخير',
        );
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(const Key('supervisor_penalty_amount')),
              )
              .controller!
              .text,
          '25',
        );
        expect(
          tester
              .widget<ButtonStyleButton>(
                find.byKey(const Key('supervisor_penalty_submit')),
              )
              .onPressed,
          isNotNull,
        );
      },
    );
  }

  testWidgets('validates, then sends the penalty to the callable', (
    tester,
  ) async {
    Map<String, dynamic>? sent;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Scaffold(
          body: SupervisorPenaltySheet(
            delegate: _d(),
            supervisor: sup,
            submitOverride: (p) async => sent = p,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(sent, isNull);
    expect(find.text('اكتب سبب الجزاء'), findsOneWidget);
    expect(find.text('اكتب قيمة أكبر من صفر'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_title')),
      'تأخير عن الوردية',
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '50000',
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(sent, isNull);

    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '75',
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(sent, isNotNull);
    expect(sent!['targetDelegateId'], 'd1');
    expect(sent!['companyUID'], 'c1');
    expect(sent!['fineAmount'], 75);
    expect(sent!['category'], 'PROTOCOL_BREACH');
    expect(sent!['title'], 'تأخير عن الوردية');
  });

  // TAS-580: a retry after a slow reply sends the same requestId (one
  // penalty on the server); an edit after a failed try is a new request.
  testWidgets('retry keeps the requestId, an edit makes a new one', (
    tester,
  ) async {
    final sent = <Map<String, dynamic>>[];
    var fail = true;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Scaffold(
          body: SupervisorPenaltySheet(
            delegate: _d(),
            supervisor: sup,
            submitOverride: (p) async {
              sent.add(Map.of(p));
              if (fail) {
                throw FirebaseFunctionsException(
                  code: 'deadline-exceeded',
                  message: 'DEADLINE_EXCEEDED',
                );
              }
            },
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_title')),
      'تأخير',
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '100',
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(sent, hasLength(2));
    final id = sent[0]['requestId'] as String;
    expect(id, matches(RegExp(r'^[A-Za-z0-9_-]{6,128}$')));
    expect(sent[1]['requestId'], id);

    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '50',
    );
    fail = false;
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(sent, hasLength(3));
    expect(sent[2]['requestId'], isNot(id));
    expect(sent[2]['fineAmount'], 50);
  });

  testWidgets('any other failure says retry without closing (TAS-580)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Scaffold(
          body: SupervisorPenaltySheet(
            delegate: _d(),
            supervisor: sup,
            submitOverride: (_) async => throw StateError('boom'),
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_title')),
      'تأخير',
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '1',
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(
      find.text('تعذر تسجيل الجزاء. حاول تاني من غير ما تقفل الشاشة.'),
      findsOneWidget,
    );
  });

  test('error text per callable code (TAS-567)', () {
    String msg(String code, [String message = '']) =>
        supervisorPenaltyErrorMessage(
          FirebaseFunctionsException(code: code, message: message),
          lookupAppLocalizations(const Locale('ar')),
        );
    expect(
      msg('permission-denied', 'إضافة الجزاء لمشرف الشركة بس.'),
      'إضافة الجزاء لمشرف الشركة بس.',
    );
    expect(
      msg('invalid-argument', 'ماينفعش تضيف جزاء على نفسك.'),
      'ماينفعش تضيف جزاء على نفسك.',
    );
    expect(
      msg('not-found', 'المندوب مش موجود في شركتك.'),
      'المندوب مش موجود في شركتك.',
    );
    expect(
      msg('unauthenticated', 'Sign in required.'),
      'جلستك انتهت. سجّل الخروج وادخل تاني.',
    );
    expect(
      msg('unavailable', 'UNAVAILABLE'),
      'مفيش اتصال بالإنترنت. اتأكد من النت وحاول تاني.',
    );
    const unsure =
        'مش متأكدين إن الجزاء اتسجل. راجع جزاءات المندوب قبل ما تسجله تاني.';
    expect(msg('deadline-exceeded', 'DEADLINE_EXCEEDED'), unsure);
    expect(msg('internal', 'INTERNAL'), unsure);
    expect(msg('unknown'), unsure);
    expect(msg('permission-denied'), 'تعذر تسجيل الجزاء.');
    // TAS-580: same request with other data, Arabic text from the server.
    expect(
      msg(
        'failed-precondition',
        'الجزاء ده اتسجل قبل كده ببيانات تانية. راجع جزاءات المندوب قبل ما تسجل جزاء جديد.',
      ),
      'الجزاء ده اتسجل قبل كده ببيانات تانية. راجع جزاءات المندوب قبل ما تسجل جزاء جديد.',
    );
    for (final code in [
      'unavailable',
      'deadline-exceeded',
      'internal',
      'unauthenticated',
    ]) {
      expect(
        msg(code, 'UNAVAILABLE'),
        isNot(contains('UNAVAILABLE')),
        reason: code,
      );
      expect(
        msg(code, 'Sign in required.'),
        isNot(contains('Sign in')),
        reason: code,
      );
    }
  });

  testWidgets('offline shows Arabic, never the raw code (TAS-567)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Scaffold(
          body: SupervisorPenaltySheet(
            delegate: _d(),
            supervisor: sup,
            submitOverride: (_) async => throw FirebaseFunctionsException(
              code: 'unavailable',
              message: 'UNAVAILABLE',
            ),
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_title')),
      'تأخير',
    );
    await tester.enterText(
      find.byKey(const Key('supervisor_penalty_amount')),
      '1',
    );
    await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
    await tester.pump();
    expect(find.byKey(const Key('supervisor_penalty_error')), findsOneWidget);
    expect(
      find.text('مفيش اتصال بالإنترنت. اتأكد من النت وحاول تاني.'),
      findsOneWidget,
    );
    expect(find.textContaining('UNAVAILABLE'), findsNothing);
  });
}
