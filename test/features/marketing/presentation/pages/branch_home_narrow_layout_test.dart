// TAS-848: rows on the marketing branch screen must not overflow on a narrow
// phone (360dp, Android density 480) or with large text. Patrol caught
// "A RenderFlex overflowed by 8.7 pixels" in the two Excel export cards.
//
// The app theme uses the Cairo font, preloaded for every test file by
// test/flutter_test_config.dart, so widths here match the device (TAS-765).
import 'package:bloc_test/bloc_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/marketing/data/models/floor_verification_model.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockFloorVerificationService extends Mock
    implements FloorVerificationService {}

class _MockBranchPreferenceService extends Mock
    implements BranchPreferenceService {}

class _MockMarketingBloc extends MockBloc<MarketingEvent, MarketingState>
    implements MarketingBloc {}

const _notCheckedOutTitle = 'المناديب الذين لم ينصرفوا فقط';
const _fullTitle = 'كشف الحضور الكامل (الكل)';
const _longBranch =
    'فرع سوبر ماركت فتح الله الرئيسي - شارع جمال عبد الناصر - سيدي بشر قبلي';

Widget _app(
  Widget home, {
  double textScale = 1.0,
  Locale locale = const Locale('ar'),
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: locale,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  );
}

void _setScreen(WidgetTester tester, double width, {double height = 800}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Collects every RenderFlex overflow reported while it listens.
///
/// Call [stop] before any `expect`: a failing expect with a replaced
/// [FlutterError.onError] makes flutter_test hang instead of failing. A
/// tear-down puts the handler back too, in case the test throws earlier.
class _OverflowCatcher {
  _OverflowCatcher() {
    _original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('overflowed')) {
        overflows.add(text);
        return;
      }
      _original?.call(details);
    };
    addTearDown(stop);
  }

  final overflows = <String>[];
  FlutterExceptionHandler? _original;
  bool _stopped = false;

  List<String> stop() {
    if (!_stopped) {
      _stopped = true;
      FlutterError.onError = _original;
    }
    return overflows;
  }
}

List<Map<String, dynamic>> _records(int count, {String branch = 'فرع'}) => [
  for (var i = 0; i < count; i++)
    {'delegateId': 'd$i', 'fullName': 'مندوب تجريبي $i', 'branchName': branch},
];

/// Number of lines [text] takes on screen, from its laid-out paragraph.
int _lineCount(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  );
  return boxes.map((box) => box.top.round()).toSet().length;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    registerFallbackValue(DateTime(2026));
  });

  group('Excel export sheet (TAS-848)', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      required double width,
      required double textScale,
      required bool onlyNotCheckedOut,
      Locale locale = const Locale('ar'),
    }) async {
      _setScreen(tester, width, height: 1400);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: exportExcelSheetForTest(
                selectedDate: DateTime(2026, 12, 10),
                // 3 digits in both chips: the widest counts in practice.
                branchRecords: {'فرع': _records(999)},
                preselectedBranch: 'فرع',
                onlyNotCheckedOut: onlyNotCheckedOut,
              ),
            ),
          ),
          textScale: textScale,
          locale: locale,
        ),
      );
      await tester.pumpAndSettle();
    }

    // TAS-912: the English texts are longer; same widths, plus x2.0.
    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final selected in [true, false]) {
          testWidgets('English: no overflow at ${width.toInt()}dp, text '
              'x$scale, ${selected ? 'first' : 'second'} card selected', (
            tester,
          ) async {
            final catcher = _OverflowCatcher();
            await pumpSheet(
              tester,
              width: width,
              textScale: scale,
              onlyNotCheckedOut: selected,
              locale: const Locale('en'),
            );

            expect(catcher.stop(), isEmpty);
            expect(find.text('999 present'), findsOneWidget);
            expect(find.text('999 delegates'), findsOneWidget);
          });
        }
      }
    }

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final selected in [true, false]) {
          testWidgets('no overflow at ${width.toInt()}dp, text x$scale, '
              '${selected ? 'first' : 'second'} card selected', (tester) async {
            final catcher = _OverflowCatcher();
            await pumpSheet(
              tester,
              width: width,
              textScale: scale,
              onlyNotCheckedOut: selected,
            );

            expect(catcher.stop(), isEmpty);
            expect(find.text(_notCheckedOutTitle), findsOneWidget);
            expect(find.text(_fullTitle), findsOneWidget);
            expect(find.text('999 حاضر'), findsOneWidget);
            expect(find.text('999 مندوب'), findsOneWidget);
          });
        }
      }
    }

    testWidgets('titles stay on one line on a 411dp phone (M31) at x1.0', (
      tester,
    ) async {
      final catcher = _OverflowCatcher();
      await pumpSheet(
        tester,
        width: 411,
        textScale: 1.0,
        onlyNotCheckedOut: true,
      );

      expect(catcher.stop(), isEmpty);
      expect(_lineCount(tester, _notCheckedOutTitle), 1);
      expect(_lineCount(tester, _fullTitle), 1);
    });
  });

  testWidgets('loading skeleton: long branch name at 360dp x1.3 (TAS-848)', (
    tester,
  ) async {
    final catcher = _OverflowCatcher();
    _setScreen(tester, 360);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: branchSectionSkeletonForTest(
              branchName: _longBranch,
              colorScheme: Theme.of(context).colorScheme,
            ),
          ),
        ),
        textScale: 1.3,
      ),
    );
    await tester.pump();

    expect(catcher.stop(), isEmpty);
    final spinner = tester.getRect(find.byType(CircularProgressIndicator));
    expect(spinner.left, greaterThanOrEqualTo(0));
    expect(spinner.right, lessThanOrEqualTo(360));
  });

  group('branch home rows (TAS-848)', () {
    late _MockMarketingBloc bloc;
    const second = 'فرع ثاني';

    setUp(() async {
      await di.sl.reset();
      bloc = _MockMarketingBloc();
      final records = _records(999, branch: _longBranch);
      whenListen(
        bloc,
        const Stream<MarketingState>.empty(),
        initialState: AllBranchesAttendanceLoaded(
          data: {_longBranch: records, second: const []},
          favoriteBranches: const [_longBranch, second],
        ),
      );

      final floor = _MockFloorVerificationService();
      // Every delegate verified: the counter reads "999 من 999 (100%)".
      final verified = {
        for (final r in records)
          r['delegateId'] as String: FloorVerificationItem(
            delegateId: r['delegateId'] as String,
            branchName: _longBranch,
            date: '2026-12-10',
            status: 'verified',
            timestamp: DateTime(2026, 12, 10, 10),
            verifiedBy: 'marketing123',
            verifierName: 'رانيا',
          ),
      };
      when(() => floor.getLocalVerifications(any())).thenReturn(verified);
      when(
        () => floor.fetchCloudVerifications(
          date: any(named: 'date'),
          branchNames: any(named: 'branchNames'),
        ),
      ).thenAnswer((_) async => verified);
      final prefs = _MockBranchPreferenceService();
      when(
        () => prefs.getFavoriteBranches(any()),
      ).thenReturn(const [_longBranch, second]);
      when(() => prefs.getActiveBranch(any())).thenReturn(null);

      di.sl.registerFactory<MarketingBloc>(() => bloc);
      di.sl.registerSingleton<FloorVerificationService>(floor);
      di.sl.registerSingleton<BranchPreferenceService>(prefs);
    });

    tearDown(() async => di.sl.reset());

    testWidgets(
      'followed-branches label and verification counter fit 320dp x1.3',
      (tester) async {
        final catcher = _OverflowCatcher();
        _setScreen(tester, 320);
        await tester.pumpWidget(
          _app(
            Scaffold(body: BranchHomeScreen(marketingUser: _marketingUser())),
            textScale: 1.3,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final overflows = catcher.stop();

        expect(overflows, isEmpty);
        expect(find.text('الفروع المتابعة (2)'), findsOneWidget);
        expect(find.text('المرور على المناديب'), findsOneWidget);
        expect(find.textContaining('999 من 999 ('), findsOneWidget);
      },
    );
  });
}

DelegateModel _marketingUser() => DelegateModel(
  uid: 'marketing123',
  firstName: 'رانيا',
  middleName: 'M',
  lastName: 'تسويق',
  fullName: 'رانيا',
  nationalityID: '12345678901234',
  motherName: 'Mother',
  city: 'Alexandria',
  phoneNumber: '+201000000000',
  gender: DelegateGender.female,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995, 1, 1),
  organizationUID: 'org1',
  companyUID: 'comp1',
  organizationName: 'سوبر ماركت فتح الله',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: 'pub123',
  allReceiptCodes: const [],
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'superAdmin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.marketing,
);
