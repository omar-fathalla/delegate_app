// TAS-845: on the admin penalties list (`AdminPenaltiesListPage`, used by the
// super admin, technical support, organization admin, HR and the web shell)
// the editor row of an opened card had a hand-made «اتصال» chip (11px
// phone_in_talk icon) and a `Spacer` that halved the free space, so the
// editor name was cut early («المحرر: Fake C…»). The card already has the
// IconButton.filled call button in the action row; the chip is gone, the name
// is Expanded + one line + ellipsis, and the one call button carries the same
// key / Maestro id as the company page card (TAS-622): `penalty_call_<id>`.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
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

const _penaltyId = 'seed-fake-pen-tas845';
const _longName = 'Fake Creator With A Very Long Display Name For TAS-845';

Delegate _user(UserRole role) => Delegate(
  uid: 'seed-fake-tas845-user',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Admin',
  fullName: 'Fake Admin',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '0500000845',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: role == UserRole.superAdmin ? '' : 'seed-fake-co',
  companyName: 'Fake Company',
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

PenaltyEntity _penalty() => PenaltyEntity(
  penaltyId: _penaltyId,
  companyId: 'seed-fake-co',
  companyName: 'Fake Company',
  createdById: 'seed-fake-tas845-creator',
  createdByName: _longName,
  title: 'Fake penalty TAS-845',
  category: ViolationCategory.other,
  incidentDescription: 'fake',
  fineAmount: 100,
  currency: 'AED',
  status: PenaltyStatus.issued,
  evidenceFiles: const [],
  organizationId: 'seed-fake-org',
  targetDelegateId: 'seed-fake-tas845-del',
  targetDelegateName: 'Fake Delegate',
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

_MockPenaltyBloc _bloc() {
  final bloc = _MockPenaltyBloc();
  whenListen(
    bloc,
    const Stream<PenaltyState>.empty(),
    initialState: PenaltyLoadedState(
      penalties: [_penalty()],
      totalFineAmount: 100,
      deductedAmount: 0,
    ),
  );
  return bloc;
}

Future<void> _pumpExpanded(WidgetTester t, UserRole role) async {
  t.view.physicalSize = const Size(360, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: BlocProvider<PenaltyBloc>.value(
        value: _bloc(),
        child: AdminPenaltiesListPage(adminDelegate: _user(role)),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 500));
  await t.tap(find.textContaining('Fake penalty TAS-845').first);
  await t.pump(const Duration(milliseconds: 500));
}

Finder _editorText() => find.textContaining(_longName);

/// The Row that holds «المحرر: …» (the editor / date metadata row).
Finder _editorRow() =>
    find.ancestor(of: _editorText().first, matching: find.byType(Row)).first;

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final role in [
    UserRole.superAdmin,
    UserRole.technicalSupport,
    UserRole.organizationAdmin,
    UserRole.hr,
  ]) {
    testWidgets('${role.name}: editor row has no hand-made call chip and '
        'one keyed call button, at 360dp', (t) async {
      await _pumpExpanded(t, role);

      expect(_editorText(), findsWidgets);
      // No 11px phone chip and no «اتصال» text in the editor row.
      expect(find.byIcon(Icons.phone_in_talk_rounded), findsNothing);
      expect(
        find.descendant(of: _editorRow(), matching: find.text('اتصال')),
        findsNothing,
      );
      expect(
        find.descendant(of: _editorRow(), matching: find.byType(Spacer)),
        findsNothing,
      );

      // Exactly one call button on the card, keyed like the company page.
      final call = find.byKey(const ValueKey('penalty_call_$_penaltyId'));
      expect(call, findsOneWidget);
      expect(t.widget(call), isA<IconButton>());
      expect(
        t.widget<IconButton>(call).onPressed,
        isNotNull,
        reason: 'the only call action on the card must stay enabled',
      );
      expect(find.byIcon(Icons.phone_forwarded_rounded), findsOneWidget);

      // The name takes the free space up to the date and ends with «…».
      final text = t.widget<Text>(_editorText().first);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      // The nearest flex parent of the name is an Expanded (not Flexible).
      final flexParent = t.widget(
        find
            .ancestor(
              of: _editorText().first,
              matching: find.byWidgetPredicate((w) => w is Flexible),
            )
            .first,
      );
      expect(flexParent, isA<Expanded>());

      expect(t.takeException(), isNull, reason: 'no overflow at 360dp');
    });
  }
}
