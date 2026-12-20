// TAS-622: golden of the expanded penalty card (RTL, light and dark) with a
// long creator name: «المحرر: …» takes the free space and «اتصال» is an
// IconButton.filled (primary + onPrimary).
// TAS-822: the same card with documents at 360dp: the documents section
// header is one TextButton («المرفقات (n)») and the recorded-by row has no
// documents button.
// Run locally: flutter test --tags golden
// Re-record: flutter test --tags golden --update-goldens
@Tags(['golden'])
library;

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

const _goldenDir = '../../../../goldens/penalty_card';

final _delegate = Delegate(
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

PenaltyEntity _penaltyWith({
  required String id,
  List<EvidenceFile> evidenceFiles = const [],
}) => PenaltyEntity(
  penaltyId: id,
  companyId: 'seed-fake-co',
  companyName: 'شركة وهمية',
  createdById: 'seed-fake-creator',
  createdByName: 'فاطمة عبد الرحمن محمود السيد الشربيني',
  title: 'مخالفة وهمية للصورة',
  category: ViolationCategory.dataMissing,
  incidentDescription: 'وهمي',
  fineAmount: 100,
  currency: 'EGP',
  status: PenaltyStatus.pendingBranchesMarketing,
  evidenceFiles: evidenceFiles,
  organizationId: 'seed-fake-org',
  targetDelegateId: 'seed-fake-tas622-del',
  targetDelegateName: 'مندوب وهمي TAS-622',
  createdAt: DateTime(2026, 11, 1),
  updatedAt: DateTime(2026, 11, 1),
);

final _penalty = _penaltyWith(id: 'seed-fake-pen-622g');

// TAS-822: PDFs only, so the golden has no network image.
final _penaltyDocs = _penaltyWith(
  id: 'seed-fake-pen-822g',
  evidenceFiles: const [
    EvidenceFile(
      fileUrl: 'penalties/seed-fake/a.pdf',
      fileType: 'PDF',
      fileName: 'a.pdf',
    ),
    EvidenceFile(
      fileUrl: 'penalties/seed-fake/b.pdf',
      fileType: 'PDF',
      fileName: 'b.pdf',
    ),
  ],
);

void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (penalty, name) in [
    (_penalty, 'card_call'),
    (_penaltyDocs, 'card_docs'),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('penalty $name, long creator name (${brightness.name})', (
        t,
      ) async {
        t.view.physicalSize = const Size(360, 1400);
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
            debugShowCheckedModeBanner: false,
            theme: brightness == Brightness.light
                ? TashilTheme.light()
                : TashilTheme.dark(),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('ar'),
            home: BlocProvider<PenaltyBloc>.value(
              value: bloc,
              child: CompanyPenaltiesSettingsPage(delegate: _delegate),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('مخالفة وهمية للصورة'));
        await t.pump(const Duration(milliseconds: 500));

        await expectLater(
          find
              .ancestor(
                of: find.text('مخالفة وهمية للصورة'),
                matching: find.byType(Card),
              )
              .first,
          matchesGoldenFile('$_goldenDir/${name}_${brightness.name}.png'),
        );
      });
    }
  }
}
