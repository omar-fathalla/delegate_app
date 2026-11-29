import 'package:delegate_app/core/config/app_env.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// TAS-552: the permission card buttons carry Maestro ids on dev builds. The
// wrapper hides the child's semantics, so the visible name must come back as
// the label, or TalkBack / VoiceOver and Maestro's text taps lose it.
void main() {
  testWidgets('dev id keeps the button name for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: tashilMaestroDevSemantics(
            identifier: 'permission_menu_seed-fake-tas392-pp1',
            label: 'خيارات الإذن',
            button: true,
            // No tooltip or text of its own: the label must come from the
            // wrapper.
            child: InkWell(
              onTap: () {},
              child: const Icon(Icons.more_vert_rounded),
            ),
          ),
        ),
      ),
    );

    final node = tester.getSemantics(find.bySemanticsLabel('خيارات الإذن'));
    expect(node.label, 'خيارات الإذن');
    expect(node.flagsCollection.isButton, isTrue);
    // flutter test runs as dev (AppEnv defaults to dev).
    expect(AppEnv.isDev, isTrue);
    expect(node.identifier, 'permission_menu_seed-fake-tas392-pp1');
    handle.dispose();
  });
}
