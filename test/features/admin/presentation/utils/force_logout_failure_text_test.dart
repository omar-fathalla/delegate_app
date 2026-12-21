// TAS-871: each force sign-out failure has its own text in both languages,
// and only the network failure talks about the internet.
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/features/admin/presentation/utils/force_logout_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp(r'[؀-ۿ]');

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  final en = lookupAppLocalizations(const Locale('en'));

  const arExpected = <ForceLogoutFailure, String>{
    ForceLogoutFailure.delegateNotFound: 'المندوب ده مش موجود في الشركة دي.',
    ForceLogoutFailure.notAllowed: 'مش مسموح لك تعمل خروج إجباري للمندوب ده.',
    ForceLogoutFailure.signInRequired: 'سجّل دخول تاني وبعدين جرّب.',
    ForceLogoutFailure.invalidTarget:
        'بيانات المندوب ناقصة، فمش هينفع نعمل له خروج إجباري.',
    ForceLogoutFailure.serverRetry: 'حصلت مشكلة في السيرفر، حاول تاني.',
    ForceLogoutFailure.network: 'تعذر إنهاء الجلسة. تأكد من الاتصال بالإنترنت.',
    ForceLogoutFailure.serviceMissing: 'الخدمة دي مش متاحة لسه، حاول بعدين.',
    ForceLogoutFailure.unknown: 'فشل تنفيذ تسجيل الخروج الإجباري',
  };

  test('every failure has its Arabic text', () {
    for (final f in ForceLogoutFailure.values) {
      expect(forceLogoutFailureText(ar, f), arExpected[f], reason: f.name);
    }
  });

  test('the texts are distinct, and only network mentions the internet', () {
    for (final l in [ar, en]) {
      final texts = ForceLogoutFailure.values
          .map((f) => forceLogoutFailureText(l, f))
          .toList();
      expect(texts.toSet().length, texts.length);
    }
    for (final f in ForceLogoutFailure.values) {
      final mentions =
          forceLogoutFailureText(ar, f).contains('الإنترنت') ||
          forceLogoutFailureText(en, f).toLowerCase().contains('internet');
      expect(mentions, f == ForceLogoutFailure.network, reason: f.name);
    }
  });

  test('English has no Arabic letters', () {
    for (final f in ForceLogoutFailure.values) {
      expect(
        _arabic.hasMatch(forceLogoutFailureText(en, f)),
        isFalse,
        reason: f.name,
      );
    }
  });

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('snackbar shows the reason text (${locale.languageCode})', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (c) {
                ctx = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final l10n = AppLocalizations.of(ctx)!;
      showTashilSnackBar(
        ctx,
        forceLogoutFailureText(l10n, ForceLogoutFailure.serviceMissing),
      );
      await tester.pump();
      expect(
        find.text(
          locale.languageCode == 'ar'
              ? arExpected[ForceLogoutFailure.serviceMissing]!
              : en.supDelForceLogoutServiceMissing,
        ),
        findsOneWidget,
      );
    });
  }
}
