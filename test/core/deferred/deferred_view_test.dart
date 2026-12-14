// TAS-528: the deferred role shell view (loading, ready, reload once,
// Arabic update message).
import 'dart:async';

import 'package:delegate_app/core/deferred/deferred_library_loader.dart';
import 'package:delegate_app/core/deferred/deferred_view.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: child,
);

void main() {
  testWidgets('builds the shell once the library is loaded', (tester) async {
    final done = Completer<void>();
    final loader = DeferredLibraryLoader(() => done.future);
    await tester.pumpWidget(
      _app(
        DeferredView(
          loader: loader,
          policy: DeferredLoadFailurePolicy(
            store: MemoryReloadFlagStore(),
            reload: () => fail('no reload on success'),
          ),
          builder: (_) => const Text('shell'),
        ),
      ),
    );
    expect(find.text('shell'), findsNothing);
    done.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('shell'), findsOneWidget);
  });

  testWidgets('an already loaded library builds in the first frame', (
    tester,
  ) async {
    final loader = DeferredLibraryLoader(() async {});
    await loader.ensureLoaded();
    await tester.pumpWidget(
      _app(DeferredView(loader: loader, builder: (_) => const Text('shell'))),
    );
    expect(find.text('shell'), findsOneWidget);
  });

  testWidgets('first failure reloads the page, the second shows the message', (
    tester,
  ) async {
    var reloads = 0;
    final store = MemoryReloadFlagStore();
    final policy = DeferredLoadFailurePolicy(
      store: store,
      reload: () => reloads++,
    );
    DeferredLibraryLoader broken() =>
        DeferredLibraryLoader(() async => throw Exception('bad part'));

    await tester.pumpWidget(
      _app(
        DeferredView(
          loader: broken(),
          policy: policy,
          builder: (_) => const Text('shell'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(reloads, 1);
    expect(find.text('shell'), findsNothing);

    // The page came back (same session) and the part is still broken.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _app(
        DeferredView(
          loader: broken(),
          policy: policy,
          builder: (_) => const Text('shell'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(reloads, 1, reason: 'reload only once per session');
    expect(find.text('فيه نسخة جديدة من النظام'), findsOneWidget);
    expect(find.text('إعادة تحميل الصفحة'), findsOneWidget);
  });
}
