// TAS-959: the refresh button used to show «تم تحديث بيانات الغرامات» at
// once, before the load finished (and even when it failed). It now shows no
// snackbar: the loading spinner and the error view show the result.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _bmm() => Delegate(
      uid: 'seed-fake-bmm',
      firstName: 'مدير',
      middleName: '',
      lastName: 'وهمي',
      fullName: 'مدير تسويق وهمي',
      nationalityID: '',
      motherName: '',
      city: '',
      phoneNumber: '01000000902',
      gender: DelegateGender.male,
      position: DelegatePosition.supervisor,
      paymentAmount: 0,
      birthDate: DateTime(1990),
      organizationUID: 'seed-fake-org',
      organizationName: 'Fake Org',
      companyUID: '',
      companyName: '',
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
      role: UserRole.branchesMarketingManager,
    );

PenaltyEntity _penalty() => PenaltyEntity(
      penaltyId: 'seed-fake-pen-1',
      companyId: 'seed-fake-co',
      companyName: 'شركة وهمية',
      createdById: 'seed',
      createdByName: 'تسويق وهمي',
      title: 'مخالفة وهمية للاعتماد',
      category: ViolationCategory.dataMissing,
      incidentDescription: 'وهمي',
      fineAmount: 100,
      currency: 'EGP',
      status: PenaltyStatus.pendingBranchesMarketing,
      evidenceFiles: const [],
      organizationId: 'seed-fake-org',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_MockPenaltyBloc> pumpPage(
    WidgetTester tester,
    StreamController<PenaltyState> states,
  ) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final bloc = _MockPenaltyBloc();
    whenListen(
      bloc,
      states.stream,
      initialState: PenaltyLoadedState(
        penalties: [_penalty()],
        totalFineAmount: 100,
        deductedAmount: 0,
      ),
    );
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: BlocProvider<PenaltyBloc>.value(
        value: bloc,
        child: CompanyPenaltiesSettingsPage(delegate: _bmm()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    return bloc;
  }

  int loads(_MockPenaltyBloc bloc) => verify(() => bloc.add(captureAny()))
      .captured
      .whereType<LoadCompanyPenaltiesEvent>()
      .length;

  testWidgets('refresh reloads, shows the spinner and no snackbar', (tester) async {
    final states = StreamController<PenaltyState>();
    addTearDown(states.close);
    final bloc = await pumpPage(tester, states);
    expect(loads(bloc), 1);

    await tester.tap(find.byTooltip('تحديث بيانات الغرامات'));
    await tester.pump();
    expect(loads(bloc), 1, reason: 'one more load after the tap');
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('تم تحديث بيانات الغرامات'), findsNothing);

    states.add(PenaltyLoadingState());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failed refresh shows the error view, not a success message', (tester) async {
    final states = StreamController<PenaltyState>();
    addTearDown(states.close);
    await pumpPage(tester, states);

    await tester.tap(find.byTooltip('تحديث بيانات الغرامات'));
    await tester.pump();
    states.add(const PenaltyErrorState('تعذر تحميل الغرامات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('تعذر تحميل الغرامات'), findsWidgets);
    expect(find.text('تم تحديث بيانات الغرامات'), findsNothing);
  });
}
