import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-990 on the marketing photo permissions screen:
/// 1. action results come from the bloc as a kind and show in the app
///    language;
/// 2. turning the supervisor switch off asks first, turning it on does not;
/// 3. the date picker of «Edit duration» follows the app language.
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

final _arabic = RegExp(r'[؀-ۿ]');

Delegate _promoter() => Delegate(
  uid: 'seed-fake-marketing-promotion',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Promoter',
  fullName: 'Fake Promoter',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: UserRole.marketingPromotion,
);

PhotoPermission _p({bool supervisorEnabled = true}) {
  final now = DateTime.now();
  return PhotoPermission(
    uid: 'pp1',
    organizationUID: 'org',
    companyUID: 'co-1',
    companyName: 'Fake Toggle Co',
    companyCode: 7,
    branchIds: const ['br0'],
    branchNames: const ['Fake Branch A'],
    startDate: now.subtract(const Duration(days: 1)),
    endDate: now.add(const Duration(days: 13)),
    status: 'approved',
    requestedBy: 'seed-fake-d',
    createdAt: now,
    updatedAt: now,
    isSupervisorEnabled: supervisorEnabled,
    department: 'عام',
  );
}

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late StreamController<PhotoPermissionState> states;
  tearDown(() => states.close());

  Future<_MockBloc> pump(
    WidgetTester t, {
    required Locale locale,
    bool supervisorEnabled = true,
  }) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final bloc = _MockBloc();
    states = StreamController<PhotoPermissionState>.broadcast();
    whenListen(
      bloc,
      states.stream,
      initialState: PhotoPermissionsLoaded(
        permissions: [_p(supervisorEnabled: supervisorEnabled)],
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: MarketingPermissionsScreen(marketingDelegate: _promoter()),
        ),
      ),
    );
    await t.pumpAndSettle();
    // The supervisor switch and the options menu are on the current tab.
    await t.tap(
      find.text(
        locale.languageCode == 'ar'
            ? 'الأذونات الجارية'
            : 'Current permissions',
      ),
    );
    await t.pumpAndSettle();
    return bloc;
  }

  List<String> arabicTexts(WidgetTester t, Finder scope) {
    final out = <String>[];
    for (final e
        in find
            .descendant(of: scope, matching: find.byType(RichText))
            .evaluate()) {
      final s = (e.widget as RichText).text.toPlainText();
      if (_arabic.hasMatch(s)) out.add(s);
    }
    return out;
  }

  List<TogglePermissionRequested> toggles(_MockBloc bloc) {
    final calls = verify(() => bloc.add(captureAny()));
    return calls.captured.whereType<TogglePermissionRequested>().toList();
  }

  for (final (locale, result, text) in [
    (
      const Locale('en'),
      PhotoPermissionActionResult.paused,
      'Photo permission paused.',
    ),
    (
      const Locale('en'),
      PhotoPermissionActionResult.datesUpdated,
      'Photo permission dates updated.',
    ),
    (
      const Locale('ar'),
      PhotoPermissionActionResult.paused,
      'تم إيقاف/تجميد إذن التصوير مؤقتاً.',
    ),
    (
      const Locale('ar'),
      PhotoPermissionActionResult.permissionDeleted,
      'تم حذف إذن التصوير بنجاح.',
    ),
  ]) {
    testWidgets('${result.name} snackbar in ${locale.languageCode}', (t) async {
      await pump(t, locale: locale);
      if (result == PhotoPermissionActionResult.paused) {
        states.add(PermissionActionSuccess(permission: _p(), result: result));
      } else {
        states.add(PhotoPermissionActionSuccess(result: result));
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(text), findsOneWidget);
      if (locale.languageCode == 'en') {
        expect(arabicTexts(t, find.byType(SnackBar)), isEmpty);
      }
    });
  }

  testWidgets('switching off asks first; cancel keeps it on', (t) async {
    final bloc = await pump(t, locale: const Locale('en'));
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.text('Pause photo permission?'), findsOneWidget);
    expect(find.textContaining('Fake Toggle Co'), findsWidgets);
    expect(arabicTexts(t, find.byType(AlertDialog)), isEmpty);

    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(toggles(bloc), isEmpty);
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('switching off and confirming sends the toggle', (t) async {
    final bloc = await pump(t, locale: const Locale('en'));
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Pause'));
    await t.pumpAndSettle();
    final sent = toggles(bloc).single;
    expect(sent.isEnabled, isFalse);
    expect(sent.permissionId, 'pp1');
  });

  testWidgets('Arabic: the confirm dialog is Arabic', (t) async {
    await pump(t, locale: const Locale('ar'));
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.text('إيقاف إذن التصوير؟'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    expect(find.text('إيقاف'), findsOneWidget);
  });

  testWidgets('switching on needs no confirm', (t) async {
    final bloc = await pump(
      t,
      locale: const Locale('en'),
      supervisorEnabled: false,
    );
    // A paused permission is not in the «active» list: show all.
    await t.tap(find.text('All (1)'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(toggles(bloc).single.isEnabled, isTrue);
  });

  testWidgets('English: the edit-duration date picker has no Arabic', (
    t,
  ) async {
    await pump(t, locale: const Locale('en'));
    await t.tap(find.byTooltip('Permission options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit duration'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Start date'));
    await t.pumpAndSettle();
    final picker = find.byType(DatePickerDialog);
    expect(picker, findsOneWidget);
    expect(arabicTexts(t, picker), isEmpty);
    expect(Directionality.of(t.element(picker)), TextDirection.ltr);
  });
}
