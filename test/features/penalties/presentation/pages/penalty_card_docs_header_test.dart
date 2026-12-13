// TAS-822: with documents, the «المحرر / التاريخ / المستندات» row went over
// the card width on 360dp (6px for a delegate, ~38px in the grouped admin
// view). The «المستندات (n)» button left that row; the documents section
// header is now one TextButton («المرفقات (n)», ellipsis) that opens the
// documents sheet. Neither row overflows on 360 / 320, text scale 1.0-1.3,
// ar / en, with or without a creator name, for a delegate and in the grouped
// super admin view. Other rows of the page that overflow at these sizes are
// other tickets (status / amount row: TAS-874), so the check is per row.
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
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/rendering.dart' show RenderFlex;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _user(UserRole role) => Delegate(
  uid: 'seed-fake-tas822-${role.name}',
  firstName: 'حساب',
  middleName: '',
  lastName: 'وهمي',
  fullName: 'حساب وهمي TAS-822',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000822',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: role == UserRole.superAdmin ? '' : 'seed-fake-co',
  companyName: role == UserRole.superAdmin ? '' : 'شركة وهمية',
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

const _longName = 'فاطمة عبد الرحمن محمود السيد الشربيني';
const _title = 'مخالفة وهمية TAS-822';

PenaltyEntity _penalty({String creator = _longName, int docs = 3}) =>
    PenaltyEntity(
      penaltyId: 'seed-fake-pen-822',
      companyId: 'seed-fake-co',
      companyName: 'شركة وهمية',
      createdById: 'seed-fake-creator',
      createdByName: creator,
      title: _title,
      category: ViolationCategory.dataMissing,
      incidentDescription: 'وهمي',
      fineAmount: 100,
      currency: 'EGP',
      status: PenaltyStatus.pendingBranchesMarketing,
      evidenceFiles: [
        for (var i = 0; i < docs; i++)
          EvidenceFile(
            fileUrl: 'penalties/seed-fake/doc$i.pdf',
            fileType: 'PDF',
            fileName: 'doc$i.pdf',
          ),
      ],
      organizationId: 'seed-fake-org',
      targetDelegateId: 'seed-fake-tas822-del',
      targetDelegateName: 'مندوب وهمي TAS-822',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

/// Pumps the page and opens the penalty card. Overflow errors from other
/// rows are dropped here (they belong to other tickets); the rows of this
/// ticket are measured with [_overflowOf]. Any other error is kept.
Future<void> _pumpOpen(
  WidgetTester t, {
  required UserRole role,
  required PenaltyEntity penalty,
  double width = 360,
  double textScale = 1.0,
  String locale = 'ar',
}) async {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('RenderFlex overflowed')) return;
    previous?.call(details);
  };
  try {
    await _pumpAndOpen(t, role, penalty, width, textScale, locale);
  } finally {
    FlutterError.onError = previous;
  }
}

Future<void> _pumpAndOpen(
  WidgetTester t,
  UserRole role,
  PenaltyEntity penalty,
  double width,
  double textScale,
  String locale,
) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bloc = _MockPenaltyBloc();
  whenListen(
    bloc,
    const Stream<PenaltyState>.empty(),
    initialState: PenaltyLoadedState(
      penalties: [penalty],
      totalFineAmount: 100,
      deductedAmount: 0,
    ),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(locale),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: BlocProvider<PenaltyBloc>.value(
        value: bloc,
        child: CompanyPenaltiesSettingsPage(delegate: _user(role)),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
  if (role != UserRole.delegate && find.text(_title).evaluate().isEmpty) {
    // Grouped view: open the company group if it is closed (a super admin
    // sees it open when a penalty waits for a decision). Tap its
    // ExpansionTile, not the company filter chip with the same name.
    await t.tap(
      find
          .descendant(
            of: find.byType(ExpansionTile),
            matching: find.text('شركة وهمية'),
          )
          .first,
    );
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.tap(find.text(_title).first);
  await t.pump(const Duration(milliseconds: 500));
}

/// How many pixels the children of the first horizontal Flex in [row] take
/// beyond its width (0 when they fit).
double _overflowOf(WidgetTester t, Finder row) {
  final flex = t.renderObject<RenderFlex>(row);
  var sum = 0.0;
  flex.visitChildren((c) {
    if (c is RenderBox && c.hasSize) sum += c.size.width;
  });
  return sum - flex.size.width > 0 ? sum - flex.size.width : 0;
}

/// The recorded-by row: the Row holding the date icon.
Finder get _metaRow => find
    .ancestor(
      of: find.byIcon(Icons.calendar_today_rounded).last,
      matching: find.byType(Row),
    )
    .first;

Finder get _docsButton =>
    find.byKey(const ValueKey('penalty_docs_seed-fake-pen-822'));

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final role in [UserRole.delegate, UserRole.superAdmin]) {
    for (final width in [360.0, 320.0]) {
      for (final scale in [1.0, 1.1, 1.3]) {
        for (final locale in ['ar', 'en']) {
          for (final creator in [_longName, '']) {
            final name = creator.isEmpty ? 'no name' : 'long name';
            testWidgets('${role.name} ${width.toInt()}dp x$scale $locale '
                '$name: no overflow, one documents button in the header', (
              t,
            ) async {
              await _pumpOpen(
                t,
                role: role,
                penalty: _penalty(creator: creator),
                width: width,
                textScale: scale,
                locale: locale,
              );
              expect(_overflowOf(t, _metaRow), 0, reason: 'recorded-by row');
              expect(
                _overflowOf(
                  t,
                  find.descendant(of: _docsButton, matching: find.byType(Row)),
                ),
                0,
                reason: 'documents header button',
              );

              // The header is the only way to the sheet, the row has none.
              expect(_docsButton, findsOneWidget);
              expect(find.byType(OutlinedButton), findsNothing);
              final l10n = AppLocalizations.of(t.element(_docsButton))!;
              expect(find.text(l10n.documentsCount(3)), findsNothing);
              expect(find.text(l10n.tapToPreview2), findsNothing);
              final label = t.widget<Text>(
                find.descendant(
                  of: _docsButton,
                  matching: find.text(l10n.attachmentsCount(3)),
                ),
              );
              expect(label.maxLines, 1);
              expect(label.overflow, TextOverflow.ellipsis);

              // 48dp touch target.
              expect(t.getSize(_docsButton).height, greaterThanOrEqualTo(48));

              // The date stays visible in the recorded-by row.
              expect(find.byIcon(Icons.calendar_today_rounded), findsWidgets);
              if (creator.isEmpty) {
                expect(find.textContaining(l10n.editorName('')), findsNothing);
              }
            });
          }
        }
      }
    }
  }

  testWidgets('the header button opens the documents sheet', (t) async {
    await _pumpOpen(t, role: UserRole.delegate, penalty: _penalty());
    await t.tap(_docsButton);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('doc0.pdf'), findsWidgets);
  });

  testWidgets('a non-image thumbnail still opens the documents sheet', (
    t,
  ) async {
    await _pumpOpen(t, role: UserRole.delegate, penalty: _penalty(docs: 1));
    await t.tap(find.text('PDF').first);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  // Found while testing TAS-822 (pre-existing on dev): the super admin
  // filter header «عرض مخالفات الفرع / القطاع» went past the screen on 360
  // with large text / English, and the branch search clear button had no
  // tooltip.
  for (final width in [360.0, 320.0]) {
    for (final scale in [1.0, 1.3]) {
      for (final locale in ['ar', 'en']) {
        testWidgets(
          'super admin filter header fits: ${width.toInt()}dp x$scale $locale',
          (t) async {
            await _pumpOpen(
              t,
              role: UserRole.superAdmin,
              penalty: _penalty(),
              width: width,
              textScale: scale,
              locale: locale,
            );
            final header = find
                .ancestor(
                  of: find.byIcon(Icons.storefront_rounded).first,
                  matching: find.byType(Row),
                )
                .first;
            expect(_overflowOf(t, header), 0);
          },
        );
      }
    }
  }

  testWidgets('branch search clear button has a tooltip', (t) async {
    await _pumpOpen(t, role: UserRole.superAdmin, penalty: _penalty());
    final picker = find.byIcon(Icons.arrow_drop_down_rounded);
    expect(picker, findsWidgets, reason: 'branch picker field');
    await t.ensureVisible(picker.first);
    await t.tap(picker.first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'فرع');
    await t.pump();
    final clear = find.byKey(const ValueKey('branch_search_clear'));
    expect(clear, findsOneWidget);
    expect(t.widget<IconButton>(clear).tooltip, 'مسح');
  });
}
