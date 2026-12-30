// TAS-1163: the summary counted cancelled fines, while the company's own total
// below it did not, so the same penalties showed two amounts.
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

PenaltyEntity _penalty(int i, double fine, PenaltyStatus status) =>
    PenaltyEntity(
      penaltyId: 'seed-fake-tas1163-pen-$i',
      companyId: 'co',
      companyName: 'Fake Company',
      createdById: 'seed',
      createdByName: 'Fake Marketing',
      title: 'Fake violation $i',
      category: ViolationCategory.dataMissing,
      incidentDescription: 'fake',
      fineAmount: fine,
      currency: 'EGP',
      status: status,
      evidenceFiles: const [],
      organizationId: 'seed-fake-org',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in const [412.0, 1440.0]) {
    testWidgets('a cancelled fine is in no total at $width', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bloc = _MockPenaltyBloc();
      whenListen(
        bloc,
        const Stream<PenaltyState>.empty(),
        initialState: PenaltyLoadedState(
          penalties: [
            _penalty(1, 700, PenaltyStatus.issued),
            _penalty(2, 129, PenaltyStatus.cancelled),
          ],
          totalFineAmount: 829,
          deductedAmount: 0,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: BlocProvider<PenaltyBloc>.value(
            value: bloc,
            child: CompanyPenaltiesSettingsPage(delegate: _orgAdmin()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('829'), findsNothing);
      // The summary and the company's own line.
      expect(find.textContaining('700'), findsAtLeastNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }
}
