// TAS-1063: in the chain admin's «Penalties» tab (English, 360dp) the
// «Fines summary by company» card showed «1 companies», cut inside the word
// («1 compa / nies»). The label above already says «Companies», so the value
// is the number alone, on one line, like the violations count beside it.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _orgAdmin() => Delegate(
  uid: 'seed-fake-oa',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Admin',
  fullName: 'Fake Chain Admin',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000903',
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
  role: UserRole.organizationAdmin,
);

PenaltyEntity _penalty(int i, String company) => PenaltyEntity(
  penaltyId: 'seed-fake-tas1063-pen-$i',
  companyId: company,
  companyName: 'Fake Company $company',
  createdById: 'seed',
  createdByName: 'Fake Marketing',
  title: 'Fake violation $i',
  category: ViolationCategory.dataMissing,
  incidentDescription: 'fake',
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

  for (final companies in const [1, 12]) {
    // 2.0 is back since TAS-1085: the penalty card header below it no
    // longer overflows at 200% (the amount goes to its own line).
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('360dp English x$scale, $companies companies', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final penalties = [
          for (var i = 0; i < companies; i++) _penalty(i, 'co-$i'),
        ];
        final bloc = _MockPenaltyBloc();
        whenListen(
          bloc,
          const Stream<PenaltyState>.empty(),
          initialState: PenaltyLoadedState(
            penalties: penalties,
            totalFineAmount: 100.0 * companies,
            deductedAmount: 0,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: BlocProvider<PenaltyBloc>.value(
              value: bloc,
              child: CompanyPenaltiesSettingsPage(delegate: _orgAdmin()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('$companies companies'), findsNothing);
        final value = find.text('$companies');
        expect(value, findsWidgets);
        final paragraph = tester.renderObject<RenderParagraph>(value.first);
        final text = '$companies';
        final lines = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: text.length),
            )
            .map((b) => b.top.round())
            .toSet();
        expect(lines, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
