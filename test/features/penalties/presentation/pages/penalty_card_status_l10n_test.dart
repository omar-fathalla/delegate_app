// TAS-836: in English the penalty card shows the status and the category in
// English («Issued and approved», «Other»); in Arabic it keeps the old texts
// («محررة وموافق عليها», «أخرى»). Covers the supervisor's company page card
// and the admin list (badge, category and the status change menu).
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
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

Delegate _user(UserRole role) => Delegate(
  uid: 'seed-fake-tas836-user',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Rahman',
  fullName: 'Khalid Rahman',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '0500000836',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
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
  penaltyId: 'seed-fake-pen-tas836',
  companyId: 'seed-fake-co',
  companyName: 'Fake Company',
  createdById: 'seed-fake-tas836-user',
  createdByName: 'Khalid Rahman',
  title: 'Fake penalty TAS-836',
  category: ViolationCategory.other,
  incidentDescription: 'fake',
  fineAmount: 100,
  currency: 'AED',
  status: PenaltyStatus.issued,
  evidenceFiles: const [],
  organizationId: 'seed-fake-org',
  targetDelegateId: 'seed-fake-tas836-del',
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

Future<void> _pump(WidgetTester t, Locale locale, Widget page) async {
  t.view.physicalSize = const Size(1280, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: BlocProvider<PenaltyBloc>.value(value: _bloc(), child: page),
    ),
  );
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> _expandCard(WidgetTester t) async {
  await t.tap(find.textContaining('Fake penalty TAS-836').first);
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('company penalties page card', () {
    Widget page() =>
        CompanyPenaltiesSettingsPage(delegate: _user(UserRole.delegate));

    testWidgets('English: status and category in English', (t) async {
      await _pump(t, const Locale('en'), page());
      await _expandCard(t);
      expect(find.text('Issued and approved'), findsWidgets);
      expect(find.text('Other'), findsWidgets);
      expect(find.text('محررة وموافق عليها'), findsNothing);
      expect(find.text('أخرى'), findsNothing);
    });

    testWidgets('Arabic: the old texts', (t) async {
      await _pump(t, const Locale('ar'), page());
      await _expandCard(t);
      expect(find.text('محررة وموافق عليها'), findsWidgets);
      expect(find.text('أخرى'), findsWidgets);
    });
  });

  group('admin penalties list card (super admin)', () {
    Widget page() =>
        AdminPenaltiesListPage(adminDelegate: _user(UserRole.superAdmin));

    testWidgets('English: badge, category and status menu in English', (
      t,
    ) async {
      await _pump(t, const Locale('en'), page());
      expect(find.text('Fake penalty TAS-836'), findsWidgets);
      expect(find.text('Issued and approved'), findsWidgets);
      expect(find.text('Other'), findsWidgets);
      expect(find.text('محررة وموافق عليها'), findsNothing);

      if (find.byType(PopupMenuButton<PenaltyStatus>).evaluate().isEmpty) {
        await _expandCard(t);
      }
      await t.tap(find.byType(PopupMenuButton<PenaltyStatus>).first);
      await t.pumpAndSettle();
      for (final st in PenaltyStatus.values.where(
        (s) => s != PenaltyStatus.acknowledged && s != PenaltyStatus.disputed,
      )) {
        expect(
          find.text(
            st.localizedName(lookupAppLocalizations(const Locale('en'))),
          ),
          findsWidgets,
          reason: '$st in the status menu',
        );
        expect(find.text(st.displayName), findsNothing, reason: '$st Arabic');
      }
    });
  });
}
