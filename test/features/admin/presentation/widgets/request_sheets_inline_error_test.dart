// TAS-1053: a refused delete-delegate request or national ID update showed
// AppSnackBar.showError while the modal was still open, so the SnackBar sat
// on the page Scaffold behind the barrier. The error now shows inside the
// sheet (same pattern as TAS-432). Both sheets are opened through their real
// show() so a SnackBar behind the modal would still be found by find.text.
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/widgets/delete_delegate_request_sheet.dart';
import 'package:delegate_app/features/admin/presentation/widgets/update_national_id_request_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements DelegateSubscriptionRepository {}

Delegate _d(String uid, UserRole role) => Delegate(
      uid: uid,
      firstName: 'وهمي',
      middleName: '',
      lastName: 'تجريبي',
      fullName: 'مندوب وهمي',
      nationalityID: '',
      motherName: '',
      city: '',
      phoneNumber: '01000000901',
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
      role: role,
    );

Future<void> _pumpOpener(
  WidgetTester tester,
  bool desktop,
  Future<void> Function(BuildContext) open,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize =
      desktop ? const Size(1200, 900) : const Size(400, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: const Key('open'),
              onPressed: () => open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  expect(find.byType(desktop ? Dialog : BottomSheet), findsOneWidget);
}

void _expectInside(Finder sheet, Key key, String message) {
  final error = find.descendant(of: sheet, matching: find.byKey(key));
  expect(error, findsOneWidget);
  expect(find.descendant(of: sheet, matching: find.text(message)),
      findsOneWidget);
  expect(find.text(message), findsOneWidget);
  expect(find.byType(SnackBar), findsNothing);
  expect(sheet, findsOneWidget, reason: 'the sheet stays open');
}

void main() {
  const refusal = 'فيه طلب حذف مفتوح للمندوب ده.';
  late _MockRepo repo;

  setUpAll(() => registerFallbackValue(_d('fallback', UserRole.delegate)));

  setUp(() {
    repo = _MockRepo();
    sl.allowReassignment = true;
    sl.registerSingleton<DelegateSubscriptionRepository>(repo);
  });
  tearDown(() => sl.unregister<DelegateSubscriptionRepository>());

  for (final desktop in [false, true]) {
    testWidgets(
        'delete request refusal shows inside the '
        '${desktop ? 'dialog' : 'modal sheet'} (TAS-1053)', (tester) async {
      when(() => repo.submitDeleteDelegateRequest(
            supervisorUid: any(named: 'supervisorUid'),
            supervisorName: any(named: 'supervisorName'),
            supervisorPhone: any(named: 'supervisorPhone'),
            delegate: any(named: 'delegate'),
            reason: any(named: 'reason'),
          )).thenAnswer((_) async => const Left(ServerFailure(refusal)));

      await _pumpOpener(
        tester,
        desktop,
        (context) => DeleteDelegateRequestSheet.show(
          context,
          delegate: _d('seed-fake-del', UserRole.delegate),
          supervisor: _d('seed-fake-sup', UserRole.delegate),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('delete_request_submit')));
      await tester.pumpAndSettle();

      _expectInside(find.byType(DeleteDelegateRequestSheet),
          const Key('delete_request_error'), refusal);
    });

    testWidgets(
        'national ID request failure shows inside the '
        '${desktop ? 'dialog' : 'modal sheet'} (TAS-1053)', (tester) async {
      // No Firebase app in tests: the repository throws, which takes the
      // generic failure path of the sheet.
      await _pumpOpener(
        tester,
        desktop,
        (context) => UpdateNationalIdRequestSheet.show(
          context,
          supervisor: _d('seed-fake-sup', UserRole.delegate),
          currentNationalId: '29001010101010',
          companyUID: 'seed-fake-co',
          delegateName: 'مندوب وهمي',
        ),
      );
      await tester.enterText(find.byType(TextFormField), '29001010101011');
      await tester.tap(find.text('إرسال الطلب للاعتماد'));
      await tester.pumpAndSettle();

      _expectInside(find.byType(UpdateNationalIdRequestSheet),
          const Key('national_id_request_error'),
          'تعذر إرسال الطلب. حاول مرة أخرى.');
    });
  }
}
