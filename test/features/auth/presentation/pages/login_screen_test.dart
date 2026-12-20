import 'dart:async';

import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/auth/presentation/pages/login_screen.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/main.dart';
import 'package:delegate_app/core/services/push_notification_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class MockAuthBloc extends Mock implements AuthBloc {}

class MockPushNotificationService extends Mock
    implements PushNotificationService {}

void main() {
  late MockAuthBloc mockAuthBloc;
  late MockPushNotificationService mockPushNotificationService;

  setUpAll(() {
    registerFallbackValue(AuthInitial());
    registerFallbackValue(
      LoginRequested(phoneNumber: '', password: '', rememberMe: false),
    );
  });

  setUp(() async {
    sl.allowReassignment = true;
    mockAuthBloc = MockAuthBloc();
    mockPushNotificationService = MockPushNotificationService();

    // Default stream for AuthBloc
    when(() => mockAuthBloc.state).thenReturn(AuthInitial());
    when(
      () => mockAuthBloc.stream,
    ).thenAnswer((_) => Stream.value(AuthInitial()));
    when(() => mockAuthBloc.close()).thenAnswer((_) async {});

    if (!sl.isRegistered<AuthBloc>()) {
      sl.registerFactory<AuthBloc>(() => mockAuthBloc);
    }

    if (!sl.isRegistered<PushNotificationService>()) {
      sl.registerLazySingleton<PushNotificationService>(
        () => mockPushNotificationService,
      );
    }

    if (!sl.isRegistered<SharedPreferences>()) {
      SharedPreferences.setMockInitialValues({'app_locale': 'en'});
      final prefs = await SharedPreferences.getInstance();
      sl.registerLazySingleton<SharedPreferences>(() => prefs);
    }

    if (!sl.isRegistered<LocaleProvider>()) {
      sl.registerLazySingleton(() => LocaleProvider(sl<SharedPreferences>()));
      localeProvider = sl<LocaleProvider>();
    }

    if (!sl.isRegistered<ThemeCubit>()) {
      sl.registerLazySingleton(() => ThemeCubit(sl<SharedPreferences>()));
    }
  });

  Widget createWidgetUnderTest() {
    return MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: BlocProvider<AuthBloc>.value(
        value: mockAuthBloc,
        child: const LoginScreen(),
      ),
    );
  }

  testWidgets('LoginScreen disposes correctly', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());

    // Interact with text fields to ensure controllers are active
    await tester.enterText(find.byType(TextFormField).at(0), '1234567890');
    await tester.enterText(find.byType(TextFormField).at(1), '29712200201981');

    // Verify text is entered
    expect(find.text('1234567890'), findsOneWidget);
    expect(find.text('29712200201981'), findsOneWidget);

    // Pump another widget to trigger disposal of LoginScreen
    await tester.pumpWidget(const SizedBox());

    // Ensure all animations and controllers are disposed without errors
    await tester.pump();
  });

  testWidgets('LoginScreen toggles password visibility', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle(); // let the sheet entrance animation finish

    await tester.tap(find.byKey(ValueKey('group_item_${LoginMode.staff}')));
    await tester.pumpAndSettle();
    final passwordFieldFinder = find.byType(TextFormField).at(1);

    // Verify initial state: obscured
    TextField passwordTextField = tester.widget(
      find.descendant(
        of: passwordFieldFinder,
        matching: find.byType(TextField),
      ),
    );
    expect(passwordTextField.obscureText, isTrue);

    // Verify initial visibility off icon exists
    final visibilityOffIconFinder = find.byIcon(Icons.visibility_off_outlined);
    expect(visibilityOffIconFinder, findsOneWidget);

    // Tap the visibility toggle button (IconButton)
    await tester.ensureVisible(visibilityOffIconFinder);
    await tester.tap(
      find.ancestor(
        of: visibilityOffIconFinder,
        matching: find.byType(IconButton),
      ),
    );
    await tester.pump();

    // Verify state: visible
    passwordTextField = tester.widget(
      find.descendant(
        of: passwordFieldFinder,
        matching: find.byType(TextField),
      ),
    );
    expect(passwordTextField.obscureText, isFalse);

    // Verify icon changed to visibility on
    final visibilityOnIconFinder = find.byIcon(Icons.visibility_outlined);
    expect(visibilityOnIconFinder, findsOneWidget);

    // Tap the visibility toggle button again
    await tester.tap(
      find.ancestor(
        of: visibilityOnIconFinder,
        matching: find.byType(IconButton),
      ),
    );
    await tester.pump();

    // Verify state: obscured again
    passwordTextField = tester.widget(
      find.descendant(
        of: passwordFieldFinder,
        matching: find.byType(TextField),
      ),
    );
    expect(passwordTextField.obscureText, isTrue);
  });

  testWidgets('LoginScreen requires both phone and national ID', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    when(() => mockAuthBloc.add(any())).thenAnswer((_) {});
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle(); // let the sheet entrance animation finish
    // The previous test may have saved staff mode; pick delegate explicitly.
    await tester.tap(find.byKey(ValueKey('group_item_${LoginMode.delegate}')));
    await tester.pumpAndSettle();

    final loginButton = find.widgetWithText(FilledButton, 'Login');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pump();

    expect(find.text('Please enter mobile number'), findsOneWidget);
    expect(find.text('Please enter the national ID number'), findsOneWidget);
    verifyNever(() => mockAuthBloc.add(any()));

    await tester.enterText(find.byType(TextFormField).at(0), '01234567890');
    await tester.enterText(find.byType(TextFormField).at(1), '1234');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pump();

    expect(
      find.text(
        'Enter a 14-digit national ID or a 15-digit Emirates ID starting with 784',
      ),
      findsOneWidget,
    );
    verifyNever(() => mockAuthBloc.add(any()));

    await tester.enterText(find.byType(TextFormField).at(1), '29712200201981');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pump();

    final captured =
        verify(() => mockAuthBloc.add(captureAny())).captured.single
            as LoginRequested;
    expect(captured.phoneNumber, '01234567890');
    expect(captured.password, '29712200201981');
    expect(captured.mode, LoginMode.delegate);
  });

  // TAS-562: an error that comes back before the submit animation's first
  // tick (no network: the call fails at once) must still bring the form
  // back. Before the fix the loader stayed for good.
  group('submit loader after a fast error (TAS-562)', () {
    late StreamController<AuthState> states;
    late AuthState current;

    // How visible the submit loader is (0 = gone, the form is back). The
    // spinner can stay in the tree at opacity 0, so check the opacity.
    double loaderOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find.byKey(const ValueKey('login_submit_loader')),
        )
        .opacity
        .value;

    // A timed pump is one frame, and a ticker starts on the frame after it
    // is asked to, so pump once more before measuring. (No pumpAndSettle:
    // the spinner's ticker keeps running.)
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    Future<void> tapTryAgain(WidgetTester tester) async {
      final button = find.widgetWithText(TextButton, 'Try again');
      expect(button, findsOneWidget, reason: 'the error message is shown');
      await tester.tap(button);
      await settle(tester);
    }

    Future<void> fillAndSubmit(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('group_item_${LoginMode.delegate}')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '01500045701');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        '00000000045701',
      );
      final loginButton = find.widgetWithText(FilledButton, 'Login');
      await tester.ensureVisible(loginButton);
      await tester.tap(loginButton);
    }

    setUp(() {
      states = StreamController<AuthState>.broadcast();
      current = AuthInitial();
      when(() => mockAuthBloc.state).thenAnswer((_) => current);
      when(() => mockAuthBloc.stream).thenAnswer((_) => states.stream);
    });
    tearDown(() => states.close());

    void emit(AuthState s) {
      current = s;
      states.add(s);
    }

    testWidgets('no network, error in the same frame as the tap: form comes '
        'back, and «Try again» sends the login again', (tester) async {
      var sent = 0;
      // The bloc answers at once, before any frame is pumped.
      when(() => mockAuthBloc.add(any())).thenAnswer((_) {
        sent++;
        emit(AuthLoading());
        emit(const AuthError(message: 'no network', code: 'no_network'));
      });
      await fillAndSubmit(tester);
      await settle(tester);

      expect(loaderOpacity(tester), 0, reason: 'the loader is gone');
      expect(sent, 1);
      await tapTryAgain(tester);
      expect(sent, 2, reason: '«Try again» resubmits on a network error');
      expect(loaderOpacity(tester), 0);
      expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
    });

    testWidgets('wrong credentials after the animation started: form comes '
        'back, and «Try again» only closes the message', (tester) async {
      var sent = 0;
      when(() => mockAuthBloc.add(any())).thenAnswer((_) {
        sent++;
        emit(AuthLoading());
      });
      await fillAndSubmit(tester);
      await settle(tester);
      expect(loaderOpacity(tester), greaterThan(0), reason: 'loader shown');

      emit(const AuthError(message: 'bad', code: 'invalid_credentials'));
      await settle(tester);
      expect(loaderOpacity(tester), 0);
      await tapTryAgain(tester);
      expect(sent, 1, reason: 'the delegate fixes the form first');
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.widgetWithText(FilledButton, 'Login').hitTestable(),
        findsOneWidget,
        reason: 'the form is back and can be sent again',
      );
    });

    // TAS-566: a rate limit must not resend the login (it would burn more
    // of the same window).
    testWidgets('rate limited: no «Try again» that sends the login again', (
      tester,
    ) async {
      var sent = 0;
      when(() => mockAuthBloc.add(any())).thenAnswer((_) {
        sent++;
        emit(AuthLoading());
        emit(const AuthError(message: '', code: 'rate_limited'));
      });
      await fillAndSubmit(tester);
      await settle(tester);

      expect(loaderOpacity(tester), 0);
      expect(find.widgetWithText(TextButton, 'Try again'), findsNothing);
      expect(sent, 1, reason: 'no resend inside the rate-limit window');
    });
  });

  // TAS-349 (C-06, C-08): the mode switch is the kit's connected ButtonGroup
  // (keys kept for tests and patrol), and limited fields show a counter.
  testWidgets('mode switch is a connected ButtonGroup with its keys', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();
    final group = tester.widget<ButtonGroup<LoginMode>>(
      find.byKey(const ValueKey('login_mode_switch')),
    );
    expect(group.variant, ButtonGroupVariant.connected);
    expect(
      find.byKey(ValueKey('group_item_${LoginMode.delegate}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('group_item_${LoginMode.staff}')),
      findsOneWidget,
    );
  });

  testWidgets('phone and national ID show a character counter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();
    expect(find.text('0/11'), findsOneWidget);
    expect(find.text('0/14'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('login_national_id')),
      '2971',
    );
    await tester.pump();
    expect(find.text('4/14'), findsOneWidget);
    // TAS-724: an Emirates ID (784…) counts up to 15.
    await tester.enterText(
      find.byKey(const ValueKey('login_national_id')),
      '784199012345671',
    );
    await tester.pump();
    expect(find.text('15/15'), findsOneWidget);
  });

  // TAS-671: the supervisor Maestro journeys (maestro/subflows/
  // login-staff-remember.yaml) tap «تذكرني» on the staff form and assert a
  // node with that text is `checked: true`. That only works if the label
  // and the checkbox state sit on one accessibility node, and if picking
  // «موظف إداري» again keeps the tick.
  testWidgets('«تذكرني» is one checkable node the staff journeys can tick', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: BlocProvider<AuthBloc>.value(
          value: mockAuthBloc,
          child: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('group_item_${LoginMode.staff}')));
    await tester.pumpAndSettle();

    final box = find.byType(Checkbox);
    expect(
      tester.getSemantics(box),
      isSemantics(label: 'تذكرني', hasCheckedState: true, isChecked: false),
    );

    await tester.ensureVisible(find.text('تذكرني'));
    await tester.tap(find.text('تذكرني'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(box),
      isSemantics(label: 'تذكرني', hasCheckedState: true, isChecked: true),
    );

    // login-staff.yaml taps «موظف إداري» again after the tick.
    await tester.tap(find.byKey(ValueKey('group_item_${LoginMode.staff}')));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(box).value, isTrue);
    // The mode is saved in SharedPreferences: give the tests below the
    // delegate form again.
    await sl<SharedPreferences>().remove(kLoginModePrefKey);
    semantics.dispose();
  });

  // TAS-742: the country code sits on the left of the phone field in Arabic
  // and English, and the digits start right after it.
  for (final code in ['ar', 'en']) {
    testWidgets('phone country code is on the left ($code)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale(code),
          home: BlocProvider<AuthBloc>.value(
            value: mockAuthBloc,
            child: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('login_phone'));
      final dial = find.descendant(
        of: field,
        matching: find.byKey(const ValueKey('phone_country_dial_code')),
      );
      expect(dial, findsOneWidget);
      final fieldRect = tester.getRect(field);
      expect(
        tester.getCenter(dial).dx,
        lessThan(fieldRect.left + fieldRect.width / 3),
      );
      final editable = tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(editable.textAlign, TextAlign.left);
      expect(editable.textDirection, TextDirection.ltr);
      final idEditable = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('login_national_id')),
          matching: find.byType(EditableText),
        ),
      );
      expect(idEditable.textAlign, TextAlign.left);
    });
  }
}
