// TAS-1117: the penalties record links to the fines catalog (header icon and
// card) only for the roles that may see it.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/app_theme.dart';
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
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _user(UserRole role) => Delegate(
  uid: 'seed-fake-tas1117-${role.name}',
  firstName: 'حساب',
  middleName: '',
  lastName: 'وهمي',
  fullName: 'حساب وهمي TAS-1117',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000001117',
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

Future<void> _pump(WidgetTester t, UserRole role) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(360, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bloc = _MockPenaltyBloc();
  whenListen(
    bloc,
    const Stream<PenaltyState>.empty(),
    initialState: const PenaltyLoadedState(
      penalties: [],
      totalFineAmount: 0,
      deductedAmount: 0,
    ),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: BlocProvider<PenaltyBloc>.value(
        value: bloc,
        child: CompanyPenaltiesSettingsPage(
          delegate: _user(role),
          showAppBar: true,
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  final icon = find.byTooltip('لائحة المخالفات');
  final card = find.byKey(const Key('penalties_rules_link'));

  for (final role in [UserRole.delegate, UserRole.admin]) {
    testWidgets('${role.name}: no icon and no card', (t) async {
      await _pump(t, role);
      expect(find.byIcon(Icons.refresh_rounded), findsWidgets);
      expect(icon, findsNothing);
      expect(card, findsNothing);
    });
  }

  for (final role in [
    UserRole.marketing,
    UserRole.organizationAdmin,
    UserRole.branchesMarketingManager,
  ]) {
    testWidgets('${role.name}: icon and card stay', (t) async {
      await _pump(t, role);
      expect(icon, findsOneWidget);
      expect(card, findsOneWidget);
    });
  }
}
