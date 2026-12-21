import 'package:delegate_app/core/widgets/organization_selector_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../patrol_test/support/smoke_login_screen_probe.dart';

/// TAS-715: the Patrol delegate login must get past «اختر المؤسسة» by
/// tapping the seed chain, and say what is on screen when it cannot.
void main() {
  Future<List<String>> pumpSheet(WidgetTester tester) async {
    final tapped = <String>[];
    const orgs = ['فتح الله (تجريبي)', 'Fake Test Organization'];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizationSelectorSheet(
            header: const [Text('اختر المؤسسة')],
            itemCount: orgs.length,
            itemBuilder: (_, i) => OrganizationCard(
              organizationName: orgs[i],
              companyName: 'Fake Company alpha',
              onTap: () => tapped.add(orgs[i]),
            ),
          ),
        ),
      ),
    );
    return tapped;
  }

  test('default chain is the seed chain of the gate delegate', () {
    expect(patrolDevDelegateOrganization, 'Fake Test Organization');
  });

  testWidgets('card finder taps only the named chain', (tester) async {
    final tapped = await pumpSheet(tester);
    final card = devOrganizationCardFinder('Fake Test Organization');
    expect(card, findsOneWidget);
    await tester.tap(card);
    expect(tapped, ['Fake Test Organization']);
    expect(devOrganizationCardFinder('Other chain'), findsNothing);
  });

  testWidgets('screen description names the sheet and its chains', (
    tester,
  ) async {
    await pumpSheet(tester);
    expect(tester.any(devOrganizationSelectorFinder()), isTrue);
    expect(devVisibleOrganizationNames(tester), [
      'فتح الله (تجريبي)',
      'Fake Test Organization',
    ]);
    final text = describeDevLoginScreen(tester);
    expect(text, contains('organization sheet'));
    expect(text, contains('Fake Test Organization'));
    expect(text, contains('اختر المؤسسة'));
    expect(text, isNot(contains('dialog open')));
  });

  testWidgets('screen description without a sheet lists texts only', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('تسجيل الدخول'))),
    );
    final text = describeDevLoginScreen(tester);
    expect(text, isNot(contains('organization sheet')));
    expect(text, contains('تسجيل الدخول'));
  });
}
