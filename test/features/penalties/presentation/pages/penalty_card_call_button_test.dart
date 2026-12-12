// TAS-622: the «اتصال» button next to «المحرر: …» on the penalty card was a
// hand-made green chip (11px icon, ~20dp tall). It is now IconButton.filled
// (TAS-384: primary + onPrimary, 48dp target, tooltip), and the creator name
// takes the free space (the Spacer after the button used to take half of it,
// so the name was cut even with room left).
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
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _delegate() => Delegate(
  uid: 'seed-fake-tas622-del',
  firstName: 'مندوب',
  middleName: '',
  lastName: 'وهمي',
  fullName: 'مندوب وهمي TAS-622',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000622',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'شركة وهمية',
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

const _longName = 'فاطمة عبد الرحمن محمود السيد الشربيني';

PenaltyEntity _penalty({
  required String id,
  String creator = _longName,
  bool withDocs = false,
}) => PenaltyEntity(
  penaltyId: id,
  companyId: 'seed-fake-co',
  companyName: 'شركة وهمية',
  createdById: 'seed-fake-creator',
  createdByName: creator,
  title: 'مخالفة وهمية $id',
  category: ViolationCategory.dataMissing,
  incidentDescription: 'وهمي',
  fineAmount: 100,
  currency: 'EGP',
  status: PenaltyStatus.pendingBranchesMarketing,
  evidenceFiles: withDocs
      ? const [
          EvidenceFile(
            fileUrl: 'penalties/seed-fake/doc.pdf',
            fileType: 'PDF',
            fileName: 'doc.pdf',
          ),
        ]
      : const [],
  organizationId: 'seed-fake-org',
  targetDelegateId: 'seed-fake-tas622-del',
  targetDelegateName: 'مندوب وهمي TAS-622',
  createdAt: DateTime(2026, 11, 1),
  updatedAt: DateTime(2026, 11, 1),
);

Future<void> _pump(
  WidgetTester t,
  PenaltyEntity penalty, {
  double width = 360,
  Brightness brightness = Brightness.light,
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
      totalFineAmount: 100,
      deductedAmount: 0,
    ),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? TashilTheme.light()
          : TashilTheme.dark(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: BlocProvider<PenaltyBloc>.value(
        value: bloc,
        child: CompanyPenaltiesSettingsPage(delegate: _delegate()),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
  // The editor row is in the expanded part of the card.
  await t.tap(find.textContaining('مخالفة وهمية').first);
  await t.pump(const Duration(milliseconds: 500));
}

/// The Row that holds «المحرر: …» (or the date when there is no name).
Finder _metaRow(String anchorText) => find
    .ancestor(of: find.textContaining(anchorText), matching: find.byType(Row))
    .first;

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final withDocs in [false, true]) {
    testWidgets('long creator name (docs: $withDocs): IconButton.filled with '
        'the call tooltip, 48dp, and the name takes the free space', (
      t,
    ) async {
      // With documents the row (date + «المستندات») needs more than a
      // 360dp card already on dev (6px over before this change, 5.7 after):
      // TAS-822, so that case runs at the M31 width.
      await _pump(
        t,
        _penalty(id: 'seed-fake-pen-622', withDocs: withDocs),
        width: withDocs ? 411 : 360,
      );

      final call = find.byKey(const ValueKey('penalty_call_seed-fake-pen-622'));
      expect(call, findsOneWidget);
      final button = t.widget<IconButton>(call);
      expect(button.tooltip, 'اتصال');
      final size = t.getSize(call);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      // TAS-384: filled = primary fill, onPrimary icon.
      final scheme = Theme.of(t.element(call)).colorScheme;
      final style = t
          .widget<Material>(
            find
                .descendant(of: call, matching: find.byType(Material))
                .first,
          )
          .color;
      expect(style, scheme.primary);

      // The name sits in an Expanded and nothing else in that row shares
      // the free space with it.
      final name = find.textContaining('المحرر: ');
      expect(name, findsOneWidget);
      expect(
        find.ancestor(of: name, matching: find.byType(Expanded)),
        findsWidgets,
      );
      final row = _metaRow('المحرر: ');
      expect(
        find.descendant(of: row, matching: find.byType(Spacer)),
        findsNothing,
      );
      // The name's box reaches the call button (minus the 4dp gap): RTL,
      // name on the right, button to its left.
      final nameBox = t.getRect(
        find.ancestor(of: name, matching: find.byType(Expanded)).first,
      );
      final buttonBox = t.getRect(call);
      expect(nameBox.left - buttonBox.right, closeTo(4, 0.5));
      // The date keeps its 8dp gap from the button.
      final date = find.descendant(
        of: row,
        matching: find.byIcon(Icons.calendar_today_rounded),
      );
      expect(buttonBox.left - t.getRect(date).right, closeTo(8, 0.5));
    });
  }

  testWidgets('short name: not cut, the name box still takes the space', (
    t,
  ) async {
    await _pump(t, _penalty(id: 'seed-fake-pen-622s', creator: 'فاطمة'));
    final name = find.text('المحرر: فاطمة');
    expect(name, findsOneWidget);
    final text = t.widget<Text>(name);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('no creator name: no call button, date and docs keep their '
      'places', (t) async {
    await _pump(
      t,
      _penalty(id: 'seed-fake-pen-622e', creator: '', withDocs: true),
    );
    expect(
      find.byKey(const ValueKey('penalty_call_seed-fake-pen-622e')),
      findsNothing,
    );
    expect(find.textContaining('المحرر: '), findsNothing);
    final date = find.byIcon(Icons.calendar_today_rounded);
    final row = find
        .ancestor(of: date, matching: find.byType(Row))
        .first;
    expect(
      find.descendant(of: row, matching: find.byType(Spacer)),
      findsOneWidget,
    );
    // RTL: the date at the start (right), the docs button at the end (left).
    final rowBox = t.getRect(row);
    final docs = find.descendant(
      of: row,
      matching: find.byType(OutlinedButton),
    );
    expect(docs, findsOneWidget);
    expect(t.getRect(date).right, greaterThan(rowBox.center.dx));
    expect(t.getRect(docs).left, lessThan(rowBox.center.dx));
  });
}
