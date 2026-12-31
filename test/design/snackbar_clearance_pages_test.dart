// TAS-960: pages whose scroll view ends with an action (a "حفظ" / "إرسال"
// button) and that have no FAB, navigation bar or fixed footer under it keep
// room for a snackbar (SnackBarClearance, TAS-844). A snackbar stays across
// screens until the user closes it (TAS-593) and floats over the body, so
// without the room the last button of a page opened while one is up can't
// be tapped: the tap lands on the snackbar. Fake data only.
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/presentation/bloc/create_admin_bloc.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/features/admin/presentation/pages/create_admin_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/edit_delegate_profile_screen.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/feedback_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/feedback_event.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/feedback_state.dart';
import 'package:delegate_app/features/feedback/presentation/pages/submit_feedback_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/create_task_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _message =
    'تعذّر تحديث البيانات دلوقتي، اتأكد من الاتصال بالإنترنت '
    'وجرّب تاني بعد شوية';

Delegate _person({
  String uid = 'seed-fake-tas960-sup',
  UserRole role = UserRole.admin,
  DelegatePosition position = DelegatePosition.supervisor,
}) => Delegate(
  uid: uid,
  firstName: 'Fake',
  middleName: '',
  lastName: 'Person',
  fullName: 'Fake Person',
  nationalityID: '29001010100011',
  motherName: '',
  city: '',
  phoneNumber: '01000000011',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'Fake Co',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

/// A phone (411x914dp, like the M31). A tab shows a snackbar (or not) and
/// opens [page] as a route, like a page opened while a snackbar stays.
Future<void> _openUnderSnackBar(
  WidgetTester t,
  WidgetBuilder page, {
  bool withSnackBar = true,
  double textScale = 1,
}) async {
  t.view.physicalSize = const Size(411, 914);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (c) => Center(
            child: TextButton(
              onPressed: () {
                if (withSnackBar) showTashilSnackBar(c, _message);
                Navigator.of(c).push(MaterialPageRoute<void>(builder: page));
              },
              child: const Text('tab'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('tab'));
  await t.pumpAndSettle();
}

/// Scrolls [scroll] to its end (a lazy list may grow while it builds).
Future<void> _scrollToEnd(WidgetTester t, Finder scroll) async {
  final state = t.state<ScrollableState>(
    find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
  );
  for (var i = 0; i < 5; i++) {
    state.position.jumpTo(state.position.maxScrollExtent);
    await t.pumpAndSettle();
  }
}

/// The bottom padding of the ListView / SingleChildScrollView [scroll].
double _bottomPadding(WidgetTester t, Finder scroll) {
  final w = t.widget(scroll);
  final padding = switch (w) {
    ListView() => w.padding,
    SingleChildScrollView() => w.padding,
    _ => throw StateError('not a scroll view: $w'),
  };
  return padding!.resolve(TextDirection.rtl).bottom;
}

/// [action] is on screen, above the snackbar if one is up, and a tap at
/// its centre reaches it (not the snackbar on top of it).
void _expectClearAndTappable(WidgetTester t, Finder action) {
  expect(action, findsOneWidget);
  final rect = t.getRect(action);
  final screen = Offset.zero & t.view.physicalSize;
  expect(screen.contains(rect.bottomCenter), isTrue, reason: '$rect');
  final bar = find.byType(SnackBar);
  if (bar.evaluate().isNotEmpty) {
    final barRect = t.getRect(bar);
    expect(
      rect.bottom,
      lessThanOrEqualTo(barRect.top),
      reason: 'action $rect must end above the snackbar $barRect',
    );
  }
  final own = find
      .descendant(
        of: action,
        matching: find.byWidgetPredicate((_) => true),
        matchRoot: true,
      )
      .evaluate()
      .map((e) => e.renderObject)
      .whereType<RenderObject>()
      .toSet();
  final hit = t.hitTestOnBinding(rect.center);
  expect(
    hit.path.any((e) => own.contains(e.target)),
    isTrue,
    reason: 'a tap at the action centre must reach it',
  );
  // Nothing of the snackbar sits under the tap.
  final bars = find
      .descendant(
        of: find.byType(SnackBar),
        matching: find.byWidgetPredicate((_) => true),
        matchRoot: true,
      )
      .evaluate()
      .map((el) => el.renderObject)
      .whereType<RenderObject>()
      .toSet();
  expect(hit.path.any((e) => bars.contains(e.target)), isFalse);
}

/// The button around [icon].
Finder _button(Finder icon) => find
    .ancestor(of: icon, matching: find.bySubtype<ButtonStyleButton>())
    .first;

Future<void> _closeSnackBar(WidgetTester t) async {
  await t.tap(find.byIcon(Icons.close_rounded));
  await t.pumpAndSettle();
  expect(find.byType(SnackBar), findsNothing);
}

/// The checks every page gets: with a snackbar the last action scrolls
/// clear of it at 100% and 130% text, the room goes away when it closes,
/// and with no snackbar the padding is the page's own.
void _clearanceTests({
  required WidgetBuilder page,
  required Finder scroll,
  required Finder action,
  required double basePadding,
  Future<void> Function(WidgetTester t)? afterOpen,
}) {
  for (final scale in [1.0, 1.3]) {
    testWidgets('snackbar up, text ${(scale * 100).round()}%: last action '
        'clear and tappable', (t) async {
      await _openUnderSnackBar(t, page, textScale: scale);
      await afterOpen?.call(t);
      expect(find.text(_message), findsOneWidget, reason: 'it stays');
      await _scrollToEnd(t, scroll);
      expect(
        _bottomPadding(t, scroll),
        moreOrLessEquals(basePadding + kTashilSnackBarClearance * scale),
      );
      _expectClearAndTappable(t, action);
      await _closeSnackBar(t);
      expect(_bottomPadding(t, scroll), basePadding);
    });
  }

  testWidgets('no snackbar: the page keeps its own padding', (t) async {
    await _openUnderSnackBar(t, page, withSnackBar: false);
    await afterOpen?.call(t);
    expect(find.byType(SnackBar), findsNothing);
    await _scrollToEnd(t, scroll);
    expect(_bottomPadding(t, scroll), basePadding);
    _expectClearAndTappable(t, action);
  });
}

class _MockFeedbackBloc extends MockBloc<FeedbackEvent, FeedbackState>
    implements FeedbackBloc {}

class _MockCreateTaskBloc extends MockBloc<CreateTaskEvent, CreateTaskState>
    implements CreateTaskBloc {}

class _MockCreateAdminBloc extends MockBloc<CreateAdminEvent, CreateAdminState>
    implements CreateAdminBloc {}

class _MockAdminTasksBloc extends Mock implements AdminTasksBloc {}

class _MockDelegateTasksBloc extends Mock implements DelegateTasksBloc {}

class _MockProofs extends Mock implements TaskRemoteDataSource {}

/// Changed pages that are not pumped here: their source must keep the
/// wrapper (add_branch_screen loads chains from Firestore in initState and
/// draws a GoogleMap).
const _pages = {
  'lib/features/admin/presentation/pages/add_branch_screen.dart': 1,
  'lib/features/admin/presentation/pages/add_delegate_form_screen.dart': 2,
  'lib/features/admin/presentation/pages/create_admin_screen.dart': 1,
  'lib/features/admin/presentation/pages/edit_delegate_profile_screen.dart': 1,
  'lib/features/feedback/presentation/pages/submit_feedback_screen.dart': 1,
  'lib/features/settings/presentation/pages/settings_screen.dart': 1,
  'lib/features/tasks/presentation/pages/create_task_screen.dart': 2,
  'lib/features/tasks/presentation/pages/task_details_screen.dart': 2,
};

void main() {
  group('pages keep SnackBarClearance', () {
    for (final MapEntry(key: path, value: count) in _pages.entries) {
      test(path.split('/').last, () {
        final src = File(path).readAsStringSync();
        expect(
          'SnackBarClearance('.allMatches(src).length,
          count,
          reason: '$path wraps its scroll view(s) ending with an action',
        );
        expect(src, contains('clearance'));
      });
    }
  });

  group('submit feedback', () {
    _clearanceTests(
      page: (_) {
        final bloc = _MockFeedbackBloc();
        whenListen(
          bloc,
          const Stream<FeedbackState>.empty(),
          initialState: FeedbackInitial(),
        );
        return BlocProvider<FeedbackBloc>.value(
          value: bloc,
          child: SubmitFeedbackScreen(delegate: _person()),
        );
      },
      scroll: find.byKey(const Key('submit_feedback_scroll')),
      action: _button(find.byIcon(Icons.send)),
      basePadding: TashilSpacing.page,
    );
  });

  group('edit delegate profile', () {
    _clearanceTests(
      page: (_) => EditDelegateProfileScreen(
        supervisor: _person(),
        delegate: _person(
          uid: 'seed-fake-tas960-del',
          role: UserRole.delegate,
          position: DelegatePosition.promoter,
        ),
      ),
      scroll: find.byKey(const Key('edit_delegate_list')),
      action: _button(find.byIcon(Icons.save_rounded)),
      basePadding: 32,
    );
  });

  group('create task', () {
    setUp(() {
      sl.allowReassignment = true;
      sl.registerFactory<CreateTaskBloc>(() {
        final b = _MockCreateTaskBloc();
        whenListen(
          b,
          const Stream<CreateTaskState>.empty(),
          initialState: const CreateTaskInitial(delegates: []),
        );
        return b;
      });
    });
    tearDown(() => sl.unregister<CreateTaskBloc>());

    _clearanceTests(
      page: (_) => CreateTaskScreen(adminDelegate: _person()),
      scroll: find.byKey(const Key('create_task_scroll')),
      action: find.byKey(const Key('create_task_submit')),
      basePadding: 16,
    );

    // TAS-1168 / TAS-1169: one readable column on a computer, and the field
    // names who gets the task when nobody was chosen.
    testWidgets('desktop: narrow column, «all delegates» by default', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: CreateTaskScreen(adminDelegate: _person()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('جميع المناديب'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('create_task_submit'))).width,
        720,
      );
    });
  });

  group('create admin', () {
    setUp(() {
      sl.allowReassignment = true;
      sl.registerFactory<CreateAdminBloc>(() {
        final b = _MockCreateAdminBloc();
        // The chains arrive like from the bloc (the page keeps them from
        // the listener); with none it shows a spinner.
        whenListen(
          b,
          Stream<CreateAdminState>.value(
            const CreateAdminOrgsLoaded(
              organizations: [
                {'uid': 'seed-fake-org', 'name': 'Fake Org'},
              ],
            ),
          ),
          initialState: CreateAdminInitial(),
        );
        return b;
      });
    });
    tearDown(() => sl.unregister<CreateAdminBloc>());

    _clearanceTests(
      page: (_) => CreateAdminScreen(
        organizationUID: 'seed-fake-org',
        currentDelegate: _person(role: UserRole.superAdmin),
        currentUserRole: UserRole.superAdmin,
      ),
      scroll: find.byKey(const Key('create_admin_scroll')),
      action: find.byKey(const Key('create_admin_submit')),
      basePadding: 16,
    );

    // As a tab of the technical-support shell the shell's navigation bar is
    // under the page: no extra room there.
    testWidgets('tab of the shell (no app bar): no extra room', (t) async {
      await _openUnderSnackBar(
        t,
        (_) => CreateAdminScreen(
          organizationUID: 'seed-fake-org',
          currentUserRole: UserRole.technicalSupport,
          showAppBar: false,
        ),
      );
      expect(find.text(_message), findsOneWidget);
      expect(
        _bottomPadding(t, find.byKey(const Key('create_admin_scroll'))),
        16,
      );
    });
  });

  group('task details', () {
    setUp(() {
      sl.allowReassignment = true;
      sl.registerFactory<AdminTasksBloc>(() {
        final b = _MockAdminTasksBloc();
        when(() => b.state).thenReturn(AdminTasksInitial());
        when(() => b.stream).thenAnswer((_) => const Stream.empty());
        when(() => b.close()).thenAnswer((_) async {});
        return b;
      });
      sl.registerFactory<DelegateTasksBloc>(() {
        final b = _MockDelegateTasksBloc();
        when(() => b.state).thenReturn(DelegateTasksInitial());
        when(() => b.stream).thenAnswer((_) => const Stream.empty());
        when(() => b.close()).thenAnswer((_) async {});
        return b;
      });
    });
    tearDown(() {
      sl.unregister<AdminTasksBloc>();
      sl.unregister<DelegateTasksBloc>();
    });

    // The sender (`createdBy`, opened as admin) reads the task; «حذف المهمة»
    // ends the read view, the notes field ends the edit form (its save is
    // in the app bar).
    Widget details(BuildContext _) {
      final proofs = _MockProofs();
      when(
        () => proofs.getTaskProof(any(), any(), any()),
      ).thenAnswer((_) async => null);
      when(
        () => proofs.listTaskProofs(any(), any()),
      ).thenAnswer((_) async => const []);
      return TaskDetailsScreen(
        task: TaskEntity(
          uid: 'seed-fake-tas960-task',
          title: 'Title',
          description: 'Body',
          priority: TaskPriority.medium,
          status: TaskStatus.inProgress,
          assignedTo: 'seed-fake-tas960-del',
          assignedToName: 'Del',
          companyId: 'seed-fake-co',
          createdBy: 'seed-fake-tas960-sup',
          createdByName: 'Sup',
          dueDate: DateTime.now().add(const Duration(days: 3)),
          createdAt: DateTime(2026, 11, 2),
        ),
        isAdmin: true,
        organizationId: 'seed-fake-org',
        authUidOverride: 'seed-fake-tas960-sup',
        currentUserId: 'seed-fake-tas960-sup',
        currentUserRole: 'admin',
        currentUserCompanyId: 'seed-fake-co',
        proofSource: proofs,
      );
    }

    group('read view', () {
      _clearanceTests(
        page: details,
        scroll: find.byKey(const Key('task_read_view')),
        action: _button(find.byIcon(Symbols.delete_rounded)),
        basePadding: TashilSpacing.xxl,
      );
    });

    group('edit form', () {
      _clearanceTests(
        page: details,
        afterOpen: (t) async {
          await t.tap(find.byKey(const Key('task-more-actions')));
          await t.pumpAndSettle();
          await t.tap(find.byIcon(Symbols.edit_rounded));
          await t.pumpAndSettle();
        },
        scroll: find.byKey(const Key('task_edit_form')),
        action: find
            .descendant(
              of: find.byKey(const Key('task_edit_form')),
              matching: find.byType(TextFormField),
            )
            .last,
        basePadding: TashilSpacing.sm,
      );
    });
  });

  group('add delegate (mobile)', () {
    setUp(() async {
      sl.allowReassignment = true;
      SubscriptionCycleHelper.nowOverride = () => DateTime.utc(2026, 6, 10, 10);
      SharedPreferences.setMockInitialValues({'app_locale': 'ar'});
      final prefs = await SharedPreferences.getInstance();
      if (!sl.isRegistered<SharedPreferences>()) {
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
    tearDown(SubscriptionCycleHelper.resetConfigForTest);

    _clearanceTests(
      page: (_) => AddDelegateFormScreen(
        supervisor: _person(),
        debugOrganizationsLoader: () async => [
          {'uid': 'seed-fake-org', 'name': 'سلسلة تجريبية'},
        ],
        debugFreeChainOnlyLoader: () async => false,
      ),
      scroll: find.byKey(const ValueKey('add_delegate_mobile_scroll')),
      action: find.byType(AddDelegateSubmitButton),
      basePadding: 12,
    );
  });
}
