// TAS-1190: the three steps of «ورق فتح الله ماركت» on a small phone: what
// blocks «التالي», the draft, and what happens after a send. Fake data only.
import 'dart:io';
import 'dart:typed_data';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_draft_store.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_form_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fathalla_test_data.dart';

final _supervisor = Delegate(
  uid: 'sup',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'other',
  organizationName: 'Fake Org',
  companyUID: 'co1',
  companyName: 'Fake Co',
  status: DelegateStatus.approved,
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
  role: UserRole.admin,
);

const _next = ValueKey('fathalla_next');

/// In memory; the real one is tested below.
class _MemoryDraft extends FathallaDraftStore {
  _MemoryDraft([this.saved]) : super(userUid: 'sup', companyUID: 'co1');

  FathallaSavedDraft? saved;

  @override
  Future<FathallaSavedDraft?> load() async => saved;
  @override
  Future<FathallaPaperFile> keep(FathallaPaper p, FathallaPaperFile f) async =>
      f;
  @override
  Future<void> save(FathallaSavedDraft d) async => saved = d;
  @override
  Future<void> clear() async => saved = null;
}

void main() {
  late FakeFirebaseFirestore db;
  Map<String, dynamic> duplicate = const {'duplicate': false};
  bool? popped;

  setUp(() async {
    WebRuntimePolicy.debugIsWebOverride = false;
    db = FakeFirebaseFirestore();
    duplicate = const {'duplicate': false};
    popped = null;
    await db.doc('organizations/base/companies/co1').set({
      'name': 'Fake Co',
      'type': 'Product',
    });
  });
  tearDown(WebRuntimePolicy.debugReset);

  Future<void> pump(
    WidgetTester t,
    _MemoryDraft draft, {
    FakeFileStore? files,
    FathallaPaperPicker? picker,
    Locale locale = const Locale('ar'),
    double textScale = 1,
  }) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => popped = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => FathallaRequestFormScreen(
                    supervisor: _supervisor,
                    chain: const BaseChain(uid: 'base', name: 'Fathalla Fake'),
                    draftStore: draft,
                    picker: picker,
                    repository: FathallaRequestRepository(
                      firestore: db,
                      files: files ?? FakeFileStore(),
                      duplicateCheck: (_) async => duplicate,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<void> next(WidgetTester t) async {
    await t.tap(find.byKey(_next));
    await t.pumpAndSettle();
  }

  _MemoryDraft full() => _MemoryDraft(
    FathallaSavedDraft(info: fakeInfo, papers: fakePapers(), ids: fakeIds),
  );

  testWidgets('an empty first step does not move on', (t) async {
    await pump(t, _MemoryDraft());
    await next(t);
    expect(find.text('خطوة 1 من 3'), findsOneWidget);
    // Four names, the ID, the mobile and the city.
    expect(find.text('الخانة دي مطلوبة'), findsNWidgets(7));
  });

  testWidgets('an Emirates ID makes the middle, mother and city optional', (
    t,
  ) async {
    await pump(t, _MemoryDraft());
    await t.enterText(
      find.byKey(const ValueKey('fathalla_national_id')),
      '784199012345678',
    );
    await t.pump();
    await next(t);
    expect(find.text('الخانة دي مطلوبة'), findsNWidgets(3));
  });

  testWidgets('a duplicate ID stays on the first step and says so', (t) async {
    duplicate = const {'duplicate': true, 'reason': 'same_company'};
    await pump(t, full());
    await next(t);
    expect(find.text('خطوة 1 من 3'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('missing papers are marked and block the review', (t) async {
    await pump(
      t,
      _MemoryDraft(
        const FathallaSavedDraft(
          info: fakeInfo,
          papers: FathallaPapers(),
          ids: fakeIds,
        ),
      ),
    );
    await next(t);
    expect(find.text('0 من 7 أوراق جاهزة'), findsOneWidget);
    await next(t);
    expect(find.text('خطوة 2 من 3'), findsOneWidget);
    expect(find.text('الورقة دي مطلوبة'), findsNWidgets(4));
    expect(find.text('كمّل الورق الناقص الأول'), findsOneWidget);
    // The message opens above the button, not over it.
    expect(
      t.getRect(find.byType(SnackBar)).bottom,
      lessThanOrEqualTo(t.getRect(find.byKey(_next)).top),
    );
  });

  testWidgets('the receipt shows the company price; the company can pay', (
    t,
  ) async {
    await pump(t, full());
    await next(t);
    expect(find.textContaining('1,000.00'), findsOneWidget);
    expect(find.textContaining('500.00'), findsOneWidget);
    await t.ensureVisible(find.text('الشركة'));
    await t.tap(find.text('الشركة'));
    await t.pumpAndSettle();
    expect(find.textContaining('1,000.00'), findsNothing);
    expect(find.textContaining('المبلغ يتخصم من حساب الشركة'), findsOneWidget);
  });

  testWidgets('a wrong file is refused with the reason, a right one stays', (
    t,
  ) async {
    var file = fakeFile('contract.docx');
    final draft = _MemoryDraft(
      const FathallaSavedDraft(
        info: fakeInfo,
        papers: FathallaPapers(),
        ids: fakeIds,
      ),
    );
    FathallaPaperSource? asked;
    await pump(
      t,
      draft,
      picker: (source) async {
        asked = source;
        return file;
      },
    );
    await next(t);
    final pick = find.byKey(const ValueKey('fathalla_pick_personalPhoto'));
    Future<void> choose() async {
      await t.ensureVisible(pick);
      await t.tap(pick);
      await t.pumpAndSettle();
      await t.tap(find.text('ملف PDF أو صورة'));
      await t.pumpAndSettle();
    }

    await choose();
    expect(asked, FathallaPaperSource.files);
    expect(find.textContaining('الملف لازم يكون صورة'), findsOneWidget);
    expect(draft.saved!.papers.files, isEmpty);

    file = fakeFile('photo.pdf');
    await choose();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('photo.pdf'), findsOneWidget);
    expect(find.text('1 من 7 أوراق جاهزة'), findsOneWidget);
    expect(
      draft.saved!.papers.files.keys,
      contains(FathallaPaper.personalPhoto),
    );
  });

  testWidgets('a used code blocks the review', (t) async {
    await db.doc('used_receipt_codes/11901').set({'requestId': 'other'});
    await pump(t, full());
    await next(t);
    await next(t);
    expect(find.text('خطوة 2 من 3'), findsOneWidget);
    expect(find.textContaining('الرقم ده مستخدم قبل كده'), findsOneWidget);
  });

  testWidgets('review, send, then the draft is gone and it pops true', (
    t,
  ) async {
    final draft = full();
    await pump(t, draft);
    expect(find.text('رجّعنا لك المسودة اللي ماكملتش'), findsOneWidget);
    await next(t);
    await next(t);
    expect(find.text('خطوة 3 من 3'), findsOneWidget);
    expect(find.text('أحمد fake علي'), findsOneWidget);
    expect(find.text('س 1'), findsOneWidget);
    expect(find.text('مش مرفق'), findsOneWidget);
    expect(find.textContaining('1,500.00'), findsOneWidget);
    await next(t);
    expect(popped, isTrue);
    expect(draft.saved, isNull);
    expect(find.text('الطلب اتبعت لأدمن فتح الله'), findsOneWidget);
    final requests = await db
        .collection('organizations/base/companies/co1/requests')
        .get();
    expect(requests.docs.single.id, fakeIds.request);
  });

  testWidgets('a failed send keeps the form and the draft', (t) async {
    final draft = full();
    await pump(t, draft, files: FakeFileStore(failOn: '/personalPhoto/'));
    await next(t);
    await next(t);
    await next(t);
    expect(popped, isNull);
    expect(find.textContaining('رفع الملفات ماكملش'), findsOneWidget);
    expect(draft.saved!.ids.request, fakeIds.request);
    expect(find.text('إرسال الطلب'), findsOneWidget);
  });

  testWidgets('system back goes to the previous step first', (t) async {
    await pump(t, full());
    await next(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('خطوة 1 من 3'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('clearing the draft empties the form after a question', (
    t,
  ) async {
    final draft = full();
    await pump(t, draft);
    await t.tap(find.byKey(const ValueKey('fathalla_discard_draft')));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('مسح المسودة'),
      ),
    );
    await t.pumpAndSettle();
    // Past the delayed save: nothing is written back.
    await t.pump(const Duration(seconds: 1));
    expect(draft.saved, isNull);
    expect(
      t
          .widgetList<EditableText>(find.byType(EditableText))
          .map((f) => f.controller.text)
          .toSet(),
      {''},
    );
  });

  for (final step in [0, 1, 2]) {
    testWidgets('English at 200% text, step ${step + 1}: no overflow', (
      t,
    ) async {
      await pump(t, full(), locale: const Locale('en'), textScale: 2);
      for (var i = 0; i < step; i++) {
        await next(t);
      }
      expect(find.text('Step ${step + 1} of 3'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  group('draft on the device', () {
    late Directory dir;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      dir = Directory.systemTemp.createTempSync('tas1190');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    FathallaDraftStore store([String uid = 'sup']) => FathallaDraftStore(
      userUid: uid,
      companyUID: 'co1',
      debugDirectory: dir,
    );

    test(
      'text, files, choices and ids come back, for that user only',
      () async {
        final picked = File('${dir.path}/picker.jpg')..writeAsBytesSync([7, 8]);
        final kept = await store().keep(
          FathallaPaper.insurance,
          FathallaPaperFile(
            file: XFile(picked.path),
            name: 'س1.jpg',
            secondOption: true,
          ),
        );
        picked.deleteSync();
        await store().save(
          FathallaSavedDraft(
            info: fakeInfo,
            papers: FathallaPapers(
              files: {FathallaPaper.insurance: kept},
              receiptCode: '11901',
              deductedFromCompany: true,
            ),
            ids: fakeIds,
          ),
        );
        final back = (await store().load())!;
        expect(back.info.toJson(), fakeInfo.toJson());
        expect(back.ids.request, fakeIds.request);
        expect(back.papers.receiptCode, '11901');
        expect(back.papers.deductedFromCompany, isTrue);
        final file = back.papers.files[FathallaPaper.insurance]!;
        expect(file.name, 'س1.jpg');
        expect(file.secondOption, isTrue);
        expect(await file.file.readAsBytes(), Uint8List.fromList([7, 8]));
        expect(await store('someone-else').load(), isNull);

        await store().clear();
        expect(await store().load(), isNull);
        expect(File(kept.file.path).existsSync(), isFalse);
      },
    );
  });
}
