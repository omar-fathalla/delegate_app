import 'package:bloc_test/bloc_test.dart';

import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _hr() => Delegate(
  uid: 'seed-fake-hr-006',
  firstName: 'موارد',
  middleName: '',
  lastName: 'وهمي',
  fullName: 'موارد وهمي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000006',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'system_admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
);

/// TAS-624: the pin toggle in the penalties filter header is
/// IconButton.filled + selected when pinned and IconButton.outlined when not,
/// with a different icon, so the state does not rest on colour alone.
void main() {
  setUpAll(() => registerFallbackValue(const LoadAllPenaltiesEvent()));

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: BlocProvider<PenaltyBloc>.value(
            value: bloc,
            child: AdminPenaltiesListPage(adminDelegate: _hr()),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  IconButton pinButton(WidgetTester tester, String tooltip) => tester.widget(
    find
        .ancestor(
          of: find.byTooltip(tooltip),
          matching: find.byType(IconButton),
        )
        .first,
  );

  testWidgets('violation pin: outlined when not pinned', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);
    final b = pinButton(tester, 'تثبيت البند المحدد كافتراضي عند فتح السجل');
    expect(b.isSelected, isFalse);
    expect(
      find.descendant(
        of: find.byTooltip('تثبيت البند المحدد كافتراضي عند فتح السجل'),
        matching: find.byIcon(Icons.push_pin_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('violation pin: filled + selected when pinned', (tester) async {
    SharedPreferences.setMockInitialValues({
      'pinned_penalty_violation_title_seed-fake-hr-006': 'مخالفة وهمية',
    });
    await pump(tester);
    const tip = 'إلغاء تثبيت البند الافتراضي';
    final b = pinButton(tester, tip);
    expect(b.isSelected, isTrue);
    expect(
      find.descendant(
        of: find.byTooltip(tip),
        matching: find.byIcon(Icons.push_pin_rounded),
      ),
      findsOneWidget,
    );
    final scheme = Theme.of(tester.element(find.byTooltip(tip))).colorScheme;
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find
                .ancestor(
                  of: find.byTooltip(tip),
                  matching: find.byType(IconButton),
                )
                .first,
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.color, scheme.primary);
    // The pin loads after the first build (outlined -> filled): the icon must
    // still get onPrimary, not the outlined button's colour.
    final iconElement = tester.element(
      find.descendant(
        of: find.byTooltip(tip),
        matching: find.byIcon(Icons.push_pin_rounded),
      ),
    );
    expect(IconTheme.of(iconElement).color, scheme.onPrimary);
  });
}
