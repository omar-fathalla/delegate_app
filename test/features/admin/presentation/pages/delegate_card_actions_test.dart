// TAS-601: the delegate card's ⋮ menu keeps the pills' conditions per role.
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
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

  test('company supervisor on a Fathalla delegate: no delete request', () {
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
    expect(actions, isNot(contains(DelegateCardAction.deleteRequest)));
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

  // TAS-601 review: Maestro taps the ⋮ by its semantics id; the id must sit
  // on the button (container node), and a second tap closes the menu.
  testWidgets('⋮ opens by its semantics id and closes on a second tap', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: DelegateActionsMenuButton(
              options: [
                MenuOption(
                  label: 'تعديل البيانات',
                  supportingText: 'الاسم أو الموبايل أو الصور',
                  onPressed: () {},
                ),
                MenuOption(label: 'إضافة جزاء', onPressed: () {}),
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

    await t.tap(byId);
    await t.pumpAndSettle();
    expect(find.text('تعديل البيانات'), findsNothing);
    handle.dispose();
  });
}
