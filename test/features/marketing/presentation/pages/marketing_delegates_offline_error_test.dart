// TAS-1093: on the marketing «delegates» screen an offline load shows the
// data layer's «server not reached» text in the app language: English in
// English, the same Arabic text in Arabic.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_delegates_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/server_unreachable_failures.dart';

class _FakeBloc extends MockBloc<MarketingEvent, MarketingState>
    implements MarketingBloc {}

const _arabic =
    'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.';
const _english =
    'No internet connection, or the server is temporarily unavailable. '
    'Check your network.';

void main() {
  late _FakeBloc bloc;

  setUp(() {
    bloc = _FakeBloc();
    if (sl.isRegistered<MarketingBloc>()) sl.unregister<MarketingBloc>();
    sl.registerFactory<MarketingBloc>(() => bloc);
  });

  tearDown(() {
    if (sl.isRegistered<MarketingBloc>()) sl.unregister<MarketingBloc>();
  });

  Future<void> pump(WidgetTester t, Locale locale) async {
    // As MarketingBloc does: emit(DelegatesError(message: failure.message)).
    whenListen(
      bloc,
      const Stream<MarketingState>.empty(),
      initialState: DelegatesError(
        message: firestoreUnreachableFailure().message,
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const MarketingDelegatesScreen(
          organizationUID: 'seed-fake-org',
          companyName: 'Fake Company Alpha',
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('English: the offline error is English', (t) async {
    useAppLanguage('en');
    await pump(t, const Locale('en'));
    expect(find.text(_english), findsOneWidget);
    expect(find.text(_arabic), findsNothing);
  });

  testWidgets('Arabic: the offline error is the same Arabic text', (t) async {
    await pump(t, const Locale('ar'));
    expect(find.text(_arabic), findsOneWidget);
  });
}
