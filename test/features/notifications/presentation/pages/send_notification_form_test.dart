import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/notifications/presentation/pages/send_notification_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Sender extends Mock implements Delegate {}

/// TAS-1181: the send screen in the design kit and in both languages.
void main() {
  late FakeFirebaseFirestore db;

  Future<void> sent(Map<String, dynamic> data) =>
      db.collection('sent_notifications').add({
        'title': 'Stock count',
        'body': 'Tonight at nine',
        'type': 'announcement',
        'senderUid': 'me',
        'senderName': 'Sender',
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 30, 21)),
        ...data,
      });

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('organizations/org').set({'name': 'First org'});
    await db.doc('organizations/org2').set({'name': 'Second org'});
  });

  Future<void> pump(
    WidgetTester tester, {
    UserRole role = UserRole.branchesMarketingManager,
    double width = 1440,
    double scale = 1,
    String language = 'en',
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sender = _Sender();
    when(() => sender.uid).thenReturn('me');
    when(() => sender.role).thenReturn(role);
    when(() => sender.organizationUID).thenReturn('org');
    when(() => sender.organizationName).thenReturn('First org');
    when(() => sender.companyUID).thenReturn('');
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme() : AppTheme.lightTheme(),
        locale: Locale(language),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: SendNotificationScreen(senderDelegate: sender, firestore: db),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String field(WidgetTester tester, String key) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        ),
      )
      .controller
      .text;

  Future<void> openLog(WidgetTester tester) async {
    await tester.tap(find.byType(Tab).last);
    await tester.pumpAndSettle();
  }

  Future<void> resend(WidgetTester tester) async {
    await openLog(tester);
    await tester.tap(find.byKey(const ValueKey('resend_notification_0')));
    await tester.pumpAndSettle();
  }

  bool chosen(WidgetTester tester, String target) =>
      tester
          .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
          .groupValue ==
      target;

  void expectNoArabic(WidgetTester tester) {
    final arabic = RegExp(r'[\u0600-\u06FF]');
    final found = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((t) => t.text.toPlainText())
        .where(arabic.hasMatch);
    expect(found, isEmpty);
  }

  testWidgets('empty fields: errors, and no question yet', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('send_notification_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the notification title'), findsOneWidget);
    expect(find.text('Enter the notification text'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('asks before sending and names who gets it', (tester) async {
    await pump(tester);
    await tester.enterText(
      find.byKey(const Key('send_notification_title')),
      'Title',
    );
    await tester.enterText(
      find.byKey(const Key('send_notification_body')),
      'Body',
    );
    await tester.tap(find.byKey(const Key('send_notification_submit')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'It goes to: Everyone in your organization. It cannot be undone.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Sending…'), findsNothing);
    expect(field(tester, 'send_notification_title'), 'Title');
  });

  testWidgets('the English page has no Arabic', (tester) async {
    await sent({'targetAudience': 'role', 'targetRole': 'supervisor'});
    await pump(tester);
    expectNoArabic(tester);
    await openLog(tester);
    expect(find.text('Stock count'), findsOneWidget);
    expect(find.text('Supervisors'), findsOneWidget);
    expectNoArabic(tester);
  });

  testWidgets('send again keeps the role of the entry', (tester) async {
    await sent({'targetAudience': 'role', 'targetRole': 'supervisor'});
    await pump(tester);
    await resend(tester);
    expect(field(tester, 'send_notification_title'), 'Stock count');
    expect(field(tester, 'send_notification_body'), 'Tonight at nine');
    expect(chosen(tester, 'role'), isTrue);
    expect(
      tester
          .widget<MenuSelectField<String>>(
            find.byKey(const Key('send_notification_role')),
          )
          .value,
      'supervisor',
    );
  });

  testWidgets('send again keeps the organization of the entry', (tester) async {
    await sent({'targetAudience': 'org', 'targetOrgId': 'org2'});
    await pump(tester, role: UserRole.superAdmin);
    await resend(tester);
    expect(chosen(tester, 'org'), isTrue);
    expect(find.text('Second org'), findsOneWidget);
  });

  testWidgets('an organization that is gone must be chosen again', (
    tester,
  ) async {
    await sent({'targetAudience': 'org', 'targetOrgId': 'deleted'});
    await pump(tester, role: UserRole.superAdmin);
    await resend(tester);
    expect(find.text('First org'), findsNothing);
    await tester.tap(find.byKey(const Key('send_notification_submit')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a company entry never becomes the whole app', (tester) async {
    await sent({'targetAudience': 'company', 'targetOrgId': 'org2'});
    await pump(tester, role: UserRole.superAdmin);
    await resend(tester);
    expect(chosen(tester, 'org'), isTrue);
    expect(find.text('Second org'), findsOneWidget);
  });

  testWidgets('send again to one person brings their number back', (
    tester,
  ) async {
    await sent({
      'targetAudience': 'user',
      'targetName': 'Person',
      'targetPhone': '01000000011',
    });
    await pump(tester);
    await resend(tester);
    expect(chosen(tester, 'user'), isTrue);
    expect(field(tester, 'send_notification_phone'), '01000000011');
  });

  testWidgets('the sent log: a table on a computer, cards on a phone', (
    tester,
  ) async {
    await sent({'targetAudience': 'all'});
    await pump(tester);
    await openLog(tester);
    expect(find.byType(DesktopTableHeader), findsOneWidget);
    expect(find.byType(SummaryCard), findsNothing);

    await pump(tester, width: 360);
    await openLog(tester);
    expect(find.byType(DesktopTableHeader), findsNothing);
    expect(find.byType(SummaryCard), findsOneWidget);
  });

  for (final (width, scale, language, dark) in [
    (360.0, 1.0, 'ar', false),
    (360.0, 2.0, 'en', true),
    (840.0, 1.3, 'ar', false),
    (1024.0, 1.0, 'en', false),
    (1440.0, 2.0, 'ar', true),
    (1920.0, 1.0, 'ar', false),
  ]) {
    testWidgets('fits at $width x$scale $language dark:$dark', (tester) async {
      await sent({
        'targetAudience': 'user',
        'title': 'A long notification title that needs more than one line',
        'body': 'Body ' * 60,
        'targetName': 'A person with quite a long name',
        'targetPhone': '01000000011',
      });
      await pump(
        tester,
        role: UserRole.superAdmin,
        width: width,
        scale: scale,
        language: language,
        dark: dark,
      );
      expect(tester.takeException(), isNull);
      await openLog(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('sent_notification_0')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
