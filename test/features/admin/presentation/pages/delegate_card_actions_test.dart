// TAS-601: the delegate card's ⋮ menu keeps the pills' conditions per role.
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _d({
  required String uid,
  required UserRole role,
  String companyUID = 'co-a',
  String organizationName = 'Fake Test Organization',
  String organizationUID = 'org-a',
  DelegateStatus status = DelegateStatus.active,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: uid,
  firstName: uid,
  middleName: '',
  lastName: '',
  fullName: uid,
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: organizationUID,
  organizationName: organizationName,
  companyUID: companyUID,
  companyName: 'Fake Company',
  status: status,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  final target = _d(uid: 'del-1', role: UserRole.delegate);

  test('company supervisor: edit, penalty, hold, delete request', () {
    final sup = _d(uid: 'sup', role: UserRole.admin);
    expect(delegateCardActions(viewer: sup, delegate: target, showHold: true), [
      DelegateCardAction.edit,
      DelegateCardAction.penalty,
      DelegateCardAction.hold,
      DelegateCardAction.deleteRequest,
    ]);
  });

  // TAS-802: the delete request shows on Fathalla delegates too.
  test('company supervisor on a Fathalla delegate: delete request', () {
    final sup = _d(uid: 'sup', role: UserRole.admin);
    final fathalla = _d(
      uid: 'del-f',
      role: UserRole.delegate,
      organizationName: 'فتح الله ماركت',
    );
    final actions = delegateCardActions(
      viewer: sup,
      delegate: fathalla,
      showHold: false,
    );
    expect(actions, contains(DelegateCardAction.deleteRequest));
    expect(actions, contains(DelegateCardAction.penalty));
  });

  test('supervisor of another company: no edit, no penalty', () {
    final other = _d(uid: 'sup-b', role: UserRole.admin, companyUID: 'co-b');
    final actions = delegateCardActions(
      viewer: other,
      delegate: target,
      showHold: false,
    );
    expect(actions, isNot(contains(DelegateCardAction.edit)));
    expect(actions, isNot(contains(DelegateCardAction.penalty)));
  });

  test('super admin: edit and force logout, no penalty, no delete request', () {
    final sa = _d(uid: 'sa', role: UserRole.superAdmin, companyUID: '');
    expect(delegateCardActions(viewer: sa, delegate: target, showHold: true), [
      DelegateCardAction.edit,
      DelegateCardAction.hold,
      DelegateCardAction.forceLogout,
    ]);
  });

  test('a delegate account never gets supervisor actions (TAS-434)', () {
    final del = _d(
      uid: 'del-sup',
      role: UserRole.delegate,
      position: DelegatePosition.supervisor,
    );
    expect(
      delegateCardActions(viewer: del, delegate: target, showHold: false),
      isEmpty,
    );
  });

  // TAS-601 review: Maestro taps the ⋮ by its semantics id (on the button),
  // the items reach semantics, and Android back or a tap outside closes the
  // popup menu.
  testWidgets(
    '⋮ opens by its semantics id, items reach semantics, back closes it',
    (t) async {
      final handle = t.ensureSemantics();
      String? picked;
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: DelegateActionsMenuButton(
                entries: [
                  DelegateMenuEntry(
                    key: const Key('e1'),
                    icon: Icons.edit_rounded,
                    label: 'تعديل البيانات',
                    supportingText: 'الاسم أو الموبايل أو الصور',
                    onSelected: () {},
                  ),
                  DelegateMenuEntry(
                    key: const Key('e2'),
                    icon: Icons.gavel_rounded,
                    label: 'إضافة جزاء',
                    supportingText: 'بيتسجل على طول ويتخصم من المرتب',
                    onSelected: () => picked = 'penalty',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final byId = find.bySemanticsIdentifier(
        DelegateActionsMenuButton.semanticsId,
      );
      expect(byId, findsOneWidget);
      expect(t.getSemantics(byId).flagsCollection.isButton, isTrue);

      await t.tap(byId);
      await t.pumpAndSettle();
      expect(find.text('تعديل البيانات'), findsOneWidget);
      expect(find.text('الاسم أو الموبايل أو الصور'), findsOneWidget);
      expect(find.text('إضافة جزاء'), findsOneWidget);
      // The items are in the semantics tree too (Maestro and screen readers).
      expect(find.bySemanticsLabel(RegExp('تعديل البيانات')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('إضافة جزاء')), findsWidgets);

      // Android back (what Maestro presses) closes the menu, not the page.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('تعديل البيانات'), findsNothing);
      expect(byId, findsOneWidget);

      // A tap outside closes it too.
      await t.tap(byId);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.text('تعديل البيانات'), findsNothing);

      // Picking an item runs its action.
      await t.tap(byId);
      await t.pumpAndSettle();
      await t.tap(find.text('إضافة جزاء'));
      await t.pumpAndSettle();
      expect(picked, 'penalty');
      handle.dispose();
    },
  );
}
