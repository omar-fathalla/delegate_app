import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/create_task_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockBloc extends MockBloc<CreateTaskEvent, CreateTaskState>
    implements CreateTaskBloc {}

class _Person extends Mock implements Delegate {}

/// TAS-1181: the create task form in the design kit and in both languages.
void main() {
  final sl = GetIt.instance;
  late _MockBloc bloc;

  Delegate person(String uid, String name, UserRole role) {
    final p = _Person();
    when(() => p.uid).thenReturn(uid);
    when(() => p.fullName).thenReturn(name);
    when(() => p.firstName).thenReturn(name);
    when(() => p.lastName).thenReturn('');
    when(() => p.role).thenReturn(role);
    when(() => p.organizationUID).thenReturn('org');
    when(() => p.companyUID).thenReturn('co');
    return p;
  }

  setUp(() async {
    await sl.reset();
    bloc = _MockBloc();
    whenListen(
      bloc,
      const Stream<CreateTaskState>.empty(),
      initialState: CreateTaskInitial(
        delegates: [
          person('d1', 'Mona Field', UserRole.delegate),
          person('m1', 'Sara Market', UserRole.marketing),
        ],
      ),
    );
    sl.registerFactory<CreateTaskBloc>(() => bloc);
  });
  tearDown(sl.reset);

  Future<void> pump(
    WidgetTester tester, {
    UserRole role = UserRole.superAdmin,
    double width = 1440,
    double scale = 1,
    String language = 'en',
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme() : AppTheme.lightTheme(),
        locale: Locale(language),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        home: CreateTaskScreen(adminDelegate: person('me', 'Boss', role)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('create_task_assignee')));
    await tester.pumpAndSettle();
  }

  Finder option(String id) => find.byKey(ValueKey('assignee_$id'));

  void expectNoArabic(WidgetTester tester) {
    final arabic = RegExp(r'[\u0600-\u06FF]');
    final found = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((t) => t.text.toPlainText())
        .where(arabic.hasMatch);
    expect(found, isEmpty);
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('create_task_title')), 'T');
    await tester.enterText(
      find.byKey(const Key('create_task_description')),
      'D',
    );
    await tester.pumpAndSettle();
  }

  List<CreateTaskSubmitted> submitted() => verify(
    () => bloc.add(captureAny(that: isA<CreateTaskSubmitted>())),
  ).captured.cast<CreateTaskSubmitted>();

  setUpAll(
    () => registerFallbackValue(
      const LoadDelegatesRequested(organizationId: '', companyId: ''),
    ),
  );

  testWidgets('the English form and picker have no Arabic', (tester) async {
    await pump(tester);
    expectNoArabic(tester);
    await openPicker(tester);
    expect(option('all_branch_marketing'), findsOneWidget);
    expectNoArabic(tester);
  });

  testWidgets('computer: the picker is a dialog', (tester) async {
    await pump(tester);
    await openPicker(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.getSize(find.byType(CustomScrollView)).width, 560);
  });

  testWidgets('phone: the picker is the whole screen', (tester) async {
    await pump(tester, width: 360);
    await openPicker(tester);
    expect(tester.getSize(find.byType(CustomScrollView)).width, 360);
  });

  testWidgets('search, clear, filter, choose', (tester) async {
    await pump(tester);
    await openPicker(tester);
    await tester.enterText(find.byKey(const Key('assignee_search')), 'mona');
    await tester.pumpAndSettle();
    expect(option('d1'), findsOneWidget);
    expect(option('m1'), findsNothing);
    await tester.enterText(find.byKey(const Key('assignee_search')), 'zzz');
    await tester.pumpAndSettle();
    expect(option('d1'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('assignee_search')),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(option('m1'), findsOneWidget, reason: 'cleared');

    await tester.tap(find.widgetWithText(FilterChip, 'Delegates'));
    await tester.pumpAndSettle();
    expect(option('m1'), findsNothing);
    await tester.tap(option('d1'));
    await tester.pumpAndSettle();
    expect(find.text('Mona Field'), findsOneWidget);
  });

  testWidgets('organization admin: marketing only, never delegates', (
    tester,
  ) async {
    await pump(tester, role: UserRole.organizationAdmin);
    await openPicker(tester);
    expect(option('m1'), findsOneWidget);
    expect(option('d1'), findsNothing);
    expect(option('all'), findsNothing);
  });

  testWidgets('a double press sends one task, with the stored team name', (
    tester,
  ) async {
    await pump(tester);
    await fill(tester);
    final button = find.byKey(const Key('create_task_submit'));
    // No frame between the presses, as on a slow computer.
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final sent = submitted();
    expect(sent, hasLength(1));
    expect(sent.single.assignedTo, 'all');
    expect(sent.single.assignedToName, 'جميع المناديب');
  });

  // TAS-1194: company staff choose from every chain of their company.
  testWidgets('a supervisor loads and sends across chains, others do not', (
    tester,
  ) async {
    whenListen(
      bloc,
      const Stream<CreateTaskState>.empty(),
      initialState: const CreateTaskInitial(),
    );
    for (final (role, across) in [
      (UserRole.admin, true),
      (UserRole.superAdmin, false),
    ]) {
      await pump(tester, role: role);
      // Asked again on each rebuild until the list is there.
      final load = verify(
        () => bloc.add(captureAny(that: isA<LoadDelegatesRequested>())),
      ).captured.first;
      expect(
        load,
        LoadDelegatesRequested(
          organizationId: across ? '' : 'org',
          companyId: 'co',
          preferOrganizationId: across ? 'org' : '',
        ),
      );
      await fill(tester);
      await tester.tap(find.byKey(const Key('create_task_submit')));
      await tester.pumpAndSettle();
      expect(submitted().single.acrossChains, across);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('empty fields send nothing', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('create_task_submit')));
    await tester.pumpAndSettle();
    verifyNever(() => bloc.add(any(that: isA<CreateTaskSubmitted>())));
  });

  for (final (width, scale, language, dark) in [
    (360.0, 1.0, 'ar', false),
    (360.0, 2.0, 'en', true),
    (840.0, 1.3, 'ar', false),
    (1440.0, 2.0, 'ar', true),
    (1920.0, 1.0, 'en', false),
  ]) {
    testWidgets('fits at $width x$scale $language dark:$dark', (tester) async {
      await pump(
        tester,
        width: width,
        scale: scale,
        language: language,
        dark: dark,
      );
      expect(tester.takeException(), isNull);
      await openPicker(tester);
      expect(tester.takeException(), isNull);
      expect(option('all'), findsOneWidget);
    });
  }
}
