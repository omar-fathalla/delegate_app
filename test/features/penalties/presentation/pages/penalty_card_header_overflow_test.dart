// TAS-874: on the supervisor penalty card the header row held the status
// label, the «Repeated violation» / «Confidential» badges, a Spacer and the
// amount, with no width limit on the labels. In English the long status
// «Awaiting branches marketing manager approval» pushed the amount out of the
// card («2,000.00 E…»). The labels now sit in Expanded(Wrap) and the amount
// and arrow stay outside it, at the end edge of the card.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _delegate() => Delegate(
  uid: 'seed-fake-tas874-del',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Delegate',
  fullName: 'Fake Delegate TAS-874',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000874',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'Fake Company Alpha',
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
  role: UserRole.delegate,
);

PenaltyEntity _penalty({required PenaltyStatus status, bool badges = false}) =>
    PenaltyEntity(
      penaltyId: 'seed-fake-tas874-p',
      companyId: 'seed-fake-co',
      companyName: 'Fake Company Alpha',
      createdById: 'seed-fake-creator',
      createdByName: 'Fake Supervisor',
      title: 'Fake violation TAS-874',
      category: ViolationCategory.dataMissing,
      incidentDescription: 'fake',
      fineAmount: 2000,
      currency: 'EGP',
      status: status,
      evidenceFiles: const [],
      organizationId: 'seed-fake-org',
      targetDelegateId: 'seed-fake-tas874-del',
      targetDelegateName: 'Fake Delegate TAS-874',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
      isRepeated: badges,
      isConfidential: badges,
      // Long branch name on the category line (wraps since TAS-874).
      branchName: badges
          ? 'Carrefour City Centre Maadi - Ring Road Branch'
          : null,
    );

Future<void> _pump(
  WidgetTester t,
  PenaltyEntity penalty, {
  required Locale locale,
  double width = 360,
  double textScale = 1,
}) async {
  t.view.physicalSize = Size(width, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bloc = _MockPenaltyBloc();
  whenListen(
    bloc,
    const Stream<PenaltyState>.empty(),
    initialState: PenaltyLoadedState(
      penalties: [penalty],
      totalFineAmount: 2000,
      deductedAmount: 0,
    ),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: BlocProvider<PenaltyBloc>.value(
        value: bloc,
        child: CompanyPenaltiesSettingsPage(delegate: _delegate()),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

/// The amount Text (2000 in either digit set); the page summary shows the
/// total too, so callers scope it to the card.
Finder _amountText() => find.byWidgetPredicate((w) {
  if (w is! Text) return false;
  final s = w.data ?? '';
  return s.contains('2,000') || s.contains('٢٬٠٠٠') || s.contains('2٬000');
});

void _expectAmountAtEndEdge(WidgetTester t, {required bool rtl}) {
  final arrow = find.byIcon(Icons.keyboard_arrow_down_rounded);
  expect(arrow, findsOneWidget);
  final card = find.ancestor(of: arrow, matching: find.byType(Card)).first;
  Finder amount() => find.descendant(of: card, matching: _amountText());
  expect(amount(), findsOneWidget);
  final cardRect = t.getRect(card);
  final amountRect = t.getRect(amount());
  final arrowRect = t.getRect(arrow);

  // The amount is drawn whole: inside the card and not cut to one ellipsis.
  expect(amountRect.left, greaterThanOrEqualTo(cardRect.left));
  expect(amountRect.right, lessThanOrEqualTo(cardRect.right));
  final paragraph = t.renderObject<RenderParagraph>(amount());
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
    paragraph.size.width,
    greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
    reason: 'amount text is not squeezed',
  );

  // Amount and arrow stay at the end edge of the card (padding 14 + slack).
  if (rtl) {
    expect(arrowRect.left - cardRect.left, lessThan(24));
    expect(amountRect.left, greaterThan(arrowRect.right - 1));
  } else {
    expect(cardRect.right - arrowRect.right, lessThan(24));
    expect(amountRect.right, lessThan(arrowRect.left + 1));
  }
}

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const cases = <(String, double, double)>[
    ('360dp', 360, 1),
    ('320dp text x1.3', 320, 1.3),
    // TAS-1085: chain admin, English, 360dp with 200% text overflowed 88px.
    ('360dp text x2.0', 360, 2.0),
    ('360dp text x1.5', 360, 1.5),
  ];

  for (final (label, width, scale) in cases) {
    for (final status in [
      PenaltyStatus.pendingBranchesMarketing,
      PenaltyStatus.issued,
    ]) {
      for (final badges in [false, true]) {
        for (final locale in const [Locale('en'), Locale('ar')]) {
          testWidgets('TAS-874 ${locale.languageCode} $label ${status.name}'
              '${badges ? ' + repeated + confidential' : ''}: '
              'no overflow, amount whole at the end edge', (t) async {
            await _pump(
              t,
              _penalty(status: status, badges: badges),
              locale: locale,
              width: width,
              textScale: scale,
            );
            expect(t.takeException(), isNull);
            _expectAmountAtEndEdge(t, rtl: locale.languageCode == 'ar');
          });
        }
      }
    }
  }
}
