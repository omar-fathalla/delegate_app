import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:delegate_app/features/photo_permission/presentation/widgets/sync_status_banner.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockRemote extends Mock implements PhotoPermissionRemoteDataSource {}

class _EmptyQueue extends PhotoOfflineDataSource {
  @override
  Future<List<Map<String, dynamic>>> getPendingPhotosForDelegates(
    Set<String> ids,
  ) async => const [];
}

/// TAS-811: on the M31 at 200% text and 360dp the «مزامنة الآن» button sat
/// beside the message and left it a narrow column that broke letter by
/// letter. From 130% text the button goes under the message.
void main() {
  Future<void> pumpBanner(WidgetTester t, double scale) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final sync = SyncManager(
      offlineDataSource: _EmptyQueue(),
      remoteDataSource: _MockRemote(),
      isBackground: true,
      selfIds: () => {'seed-fake-d'},
    );
    sl.registerSingleton<SyncManager>(sync);
    addTearDown(() => sl.unregister<SyncManager>());
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: SyncStatusBanner()),
      ),
    );
    await t.pump();
    sync.statusNotifier.value = const SyncState(pendingCount: 1);
    await t.pump();
  }

  Rect message(WidgetTester t) =>
      t.getRect(find.textContaining('محفوظة على الهاتف'));
  Rect button(WidgetTester t) =>
      t.getRect(find.byKey(const ValueKey('sync_banner_sync_now')));

  testWidgets('normal text: the button sits beside the message', (t) async {
    await pumpBanner(t, 1);
    expect(t.takeException(), isNull);
    expect(button(t).top, lessThan(message(t).bottom));
  });

  testWidgets('200% text on 360dp: the button goes under the message', (
    t,
  ) async {
    await pumpBanner(t, 2);
    expect(t.takeException(), isNull);
    expect(button(t).top, greaterThanOrEqualTo(message(t).bottom));
    // The message keeps most of the banner width (no letter-by-letter wrap).
    expect(message(t).width, greaterThan(150));
  });
}
