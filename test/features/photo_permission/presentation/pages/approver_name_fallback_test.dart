import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// A company supervisor cannot read the chain admin who approved a photo
/// permission: the card says «Chain administration», never the raw uid.
void main() {
  Widget host(Locale locale, String approvedBy) => MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ApproverNameText(approvedBy: approvedBy)),
      );

  const uid = 'seed-fake-tas728-orgadmin';

  testWidgets('unreadable uid shows Chain administration (en)', (t) async {
    await t.pumpWidget(host(const Locale('en'), uid));
    await t.pumpAndSettle();
    expect(find.text('Chain administration'), findsOneWidget);
    expect(find.textContaining('seed-fake'), findsNothing);
  });

  testWidgets('unreadable uid shows إدارة السلسلة (ar)', (t) async {
    await t.pumpWidget(host(const Locale('ar'), 'aB3dE5fG7hJ9kL1mN3pQ5rS7'));
    await t.pumpAndSettle();
    expect(find.text('إدارة السلسلة'), findsOneWidget);
  });

  testWidgets('a plain name is shown as is', (t) async {
    await t.pumpWidget(host(const Locale('en'), 'Terminal 3 Admin'));
    await t.pumpAndSettle();
    expect(find.text('Terminal 3 Admin'), findsOneWidget);
  });
}
