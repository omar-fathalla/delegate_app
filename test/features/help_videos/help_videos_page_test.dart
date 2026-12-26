import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/features/help_videos/data/help_videos_repository.dart';
import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_cubit.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_shell.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_video_page.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_videos_page.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_cards.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_player.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Delegate _user(UserRole role, [String uid = 'seed-fake-u']) => Delegate(
  uid: uid,
  firstName: 'Fake',
  middleName: '',
  lastName: 'User',
  fullName: 'Fake User',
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
  companyUID: 'co',
  companyName: 'Co',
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
  role: role,
);

Map<String, dynamic> _entry(
  String id, {
  String topic = 'المهام',
  String audience = 'delegate',
  bool fresh = false,
  String? target,
}) => {
  'id': id,
  'title': 'عنوان $id',
  'topic': topic,
  'audience': audience,
  'status': 'published',
  'youtubeId': 'dQw4w9WgXcQ',
  'durationSec': 42,
  'steps': ['خطوة $id'],
  'targetScreen': ?target,
  'publishedAt': Timestamp.fromDate(
    DateTime.now().subtract(Duration(days: fresh ? 1 : 60)),
  ),
};

class _FailingRepository extends HelpVideosRepository {
  _FailingRepository({required super.firestore, required super.prefs});
  int calls = 0;
  bool fail = true;

  @override
  Stream<List<HelpVideo>> watch() {
    calls++;
    return fail ? Stream.error(const HelpVideosUnavailable()) : super.watch();
  }
}

class _SlowRepository extends HelpVideosRepository {
  _SlowRepository({required super.firestore, required super.prefs});
  final answer = StreamController<List<HelpVideo>>();

  @override
  Stream<List<HelpVideo>> watch() => answer.stream;
}

class _Shell extends StatefulWidget {
  const _Shell(this.user);
  final Delegate user;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with HelpVideosShell {
  HelpTarget? opened;

  @override
  void initState() {
    super.initState();
    startHelpVideos(widget.user);
  }

  @override
  void dispose() {
    stopHelpVideos();
    super.dispose();
  }

  @override
  void openHelpTarget(HelpTarget target) => setState(() => opened = target);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('new=$newHelpVideos'),
      Text('opened=${opened?.menu ?? opened?.tab}'),
      TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HelpVideosPage(
              viewer: widget.user,
              cubit: di.sl<HelpVideosCubit>(),
            ),
          ),
        ),
        child: const Text('open'),
      ),
    ],
  );
}

void main() {
  final l10n = AppLocalizationsAr();
  late FakeFirebaseFirestore db;
  late SharedPreferences prefs;
  late HelpVideosRepository repo;

  Future<void> publish(List<Map<String, dynamic>> videos) =>
      db.doc('system_config/help_videos').set({'videos': videos});

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = FakeFirebaseFirestore();
    repo = HelpVideosRepository(firestore: db, prefs: prefs);
    HelpVideoPlayer.debugBuilder = (_) => const Text('player');
  });
  tearDown(() async {
    HelpVideoPlayer.debugBuilder = null;
    helpTargetRequest.value = null;
    await di.sl.reset();
  });

  Future<void> pump(
    WidgetTester t,
    Widget home, {
    double height = 1400,
    double textScale = 1,
    ThemeData? theme,
    Locale locale = const Locale('ar'),
  }) async {
    t.view.physicalSize = Size(360, height);
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: home is _Shell ? Scaffold(body: home) : home,
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('new first, then by topic; a topic chip filters', (t) async {
    await publish([
      _entry('a'),
      _entry('b', topic: 'الحضور'),
      _entry('c', fresh: true),
    ]);
    await pump(
      t,
      HelpVideosPage(
        viewer: _user(UserRole.delegate),
        cubit: HelpVideosCubit(repo),
      ),
    );
    expect(find.text(l10n.helpVideosNewSection), findsOneWidget);
    expect(find.byType(HelpVideoFeatureCard), findsOneWidget);
    expect(find.text(l10n.helpVideosNewLabel), findsOneWidget);
    expect(find.byType(HelpVideoTile), findsNWidgets(2));
    expect(find.text(l10n.helpVideosForSupervisor), findsNothing);

    await t.tap(find.widgetWithText(FilterChip, 'الحضور'));
    await t.pumpAndSettle();
    expect(find.text('عنوان b'), findsOneWidget);
    expect(find.text('عنوان a'), findsNothing);
    expect(find.text('عنوان c'), findsNothing);
  });

  testWidgets('a supervisor switches to the delegates\' videos; no «افتح '
      'الشاشة» there', (t) async {
    await publish([
      _entry('s', audience: 'supervisor', target: 'tasks'),
      _entry('d', target: 'tasks'),
    ]);
    await pump(
      t,
      HelpVideosPage(
        viewer: _user(UserRole.admin),
        cubit: HelpVideosCubit(repo),
      ),
    );
    expect(find.text('عنوان s'), findsOneWidget);
    expect(find.text('عنوان d'), findsNothing);
    await t.tap(find.text(l10n.helpVideosForDelegate));
    await t.pumpAndSettle();
    expect(find.text('عنوان s'), findsNothing);
    await t.tap(find.text('عنوان d'));
    await t.pumpAndSettle();
    expect(find.byType(HelpVideoPage), findsOneWidget);
    expect(find.text('خطوة d'), findsOneWidget);
    expect(find.text(l10n.helpVideosOpenScreen), findsNothing);
  });

  testWidgets('a supervisor\'s mark counts both lists; each button shows its '
      'own, and watching a delegate video lowers it', (t) async {
    await publish([
      _entry('s', fresh: true, audience: 'supervisor'),
      _entry('d1', fresh: true),
      _entry('d2', fresh: true),
      _entry('old'),
    ]);
    di.sl.registerLazySingleton(() => HelpVideosCubit(repo));
    await pump(t, _Shell(_user(UserRole.admin)));
    expect(find.text('new=3'), findsOneWidget);

    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    Finder button(String label, int n) =>
        find.bySemanticsLabel(n == 0 ? label : '$label\n$n');
    expect(button(l10n.helpVideosForSupervisor, 1), findsOneWidget);
    expect(button(l10n.helpVideosForDelegate, 2), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ButtonGroup<HelpAudience>),
        matching: find.byType(Badge),
      ),
      findsNWidgets(2),
    );

    await t.tap(find.text(l10n.helpVideosForDelegate));
    await t.pumpAndSettle();
    await t.tap(find.text('عنوان d1'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(button(l10n.helpVideosForDelegate, 1), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('new=2'), findsOneWidget);
  });

  testWidgets('a notification opens its video over the list', (t) async {
    await publish([_entry('a'), _entry('b')]);
    await pump(
      t,
      HelpVideosPage(
        viewer: _user(UserRole.delegate),
        cubit: HelpVideosCubit(repo),
        initialVideoId: 'b',
      ),
    );
    expect(find.byType(HelpVideoPage), findsOneWidget);
    expect(find.text('خطوة b'), findsOneWidget);
    // Same topic: the other video is offered under it.
    expect(find.text(l10n.helpVideosRelated), findsOneWidget);
    await t.tap(find.text('عنوان a'));
    await t.pumpAndSettle();
    expect(find.text('خطوة a'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.byType(HelpVideoPage), findsNothing);
    expect(find.byType(HelpVideosPage), findsOneWidget);
  });

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('text at 200% on a small phone does not overflow, $locale', (
      t,
    ) async {
      await publish([
        _entry('a', fresh: true, target: 'tasks'),
        _entry('b', topic: 'الحضور والانصراف'),
        _entry('s', fresh: true, audience: 'supervisor', target: 'tasks'),
      ]);
      for (final role in [UserRole.delegate, UserRole.admin]) {
        await pump(
          t,
          HelpVideosPage(
            key: ValueKey(role),
            viewer: _user(role),
            cubit: HelpVideosCubit(repo),
          ),
          height: 640,
          textScale: 2,
          theme: AppTheme.darkTheme(),
          locale: locale,
        );
        expect(t.takeException(), isNull);
        await t.tap(
          find.text(role == UserRole.admin ? 'عنوان s' : 'عنوان a'),
          warnIfMissed: false,
        );
        await t.pumpAndSettle();
        expect(find.byType(HelpVideoPage), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets(
    'while the list loads: the tiles\' skeleton, then it fades to the '
    'answer',
    (t) async {
      final slow = _SlowRepository(firestore: db, prefs: prefs);
      addTearDown(slow.answer.close);
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: HelpVideosPage(
            viewer: _user(UserRole.delegate),
            cubit: HelpVideosCubit(slow),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(HelpVideoTileSkeleton), findsNWidgets(3));
      expect(find.text(l10n.helpVideosEmpty), findsNothing);

      slow.answer.add(const []);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      // Both are on screen during the fade.
      expect(find.byType(HelpVideoTileSkeleton), findsNWidgets(3));
      expect(find.text(l10n.helpVideosEmpty), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.byType(HelpVideoTileSkeleton), findsNothing);
    },
  );

  testWidgets('nothing published: the empty state', (t) async {
    await publish([]);
    await pump(
      t,
      HelpVideosPage(
        viewer: _user(UserRole.delegate),
        cubit: HelpVideosCubit(repo),
      ),
    );
    expect(find.text(l10n.helpVideosEmpty), findsOneWidget);
  });

  testWidgets('never read and offline: retry loads the list', (t) async {
    await publish([_entry('a')]);
    final failing = _FailingRepository(firestore: db, prefs: prefs);
    await pump(
      t,
      HelpVideosPage(
        viewer: _user(UserRole.delegate),
        cubit: HelpVideosCubit(failing),
      ),
    );
    expect(find.text(l10n.helpVideosLoadFailed), findsOneWidget);
    failing.fail = false;
    await t.tap(find.text(l10n.retry));
    await t.pumpAndSettle();
    expect(find.text('عنوان a'), findsOneWidget);
    expect(failing.calls, 2);
  });

  testWidgets('the listener ends with its shell, not with a replaced one, and '
      'the same user gets a live one at the next login', (t) async {
    await publish([]);
    final cubit = HelpVideosCubit(repo);
    addTearDown(cubit.close);
    final user = _user(UserRole.delegate);
    final oldShell = Object(), newShell = Object();
    cubit.start(user, owner: oldShell);
    cubit.start(user, owner: newShell);
    cubit.stop(oldShell);
    await publish([_entry('a')]);
    await t.pumpAndSettle();
    expect(cubit.state.videos, hasLength(1));

    cubit.stop(newShell);
    await publish([_entry('a'), _entry('b')]);
    await t.pumpAndSettle();
    expect(cubit.state.videos, hasLength(1));
    cubit.start(user, owner: Object());
    await t.pumpAndSettle();
    expect(cubit.state.videos, hasLength(2));
  });

  testWidgets('shell mark: counts own new videos, drops when watched, stays '
      'dropped after a restart, and «افتح الشاشة» reaches the shell', (
    t,
  ) async {
    await publish([
      _entry('a', fresh: true, target: 'tasks'),
      _entry('old'),
      _entry('s', fresh: true, audience: 'supervisor'),
    ]);
    di.sl.registerLazySingleton(() => HelpVideosCubit(repo));
    await pump(t, _Shell(_user(UserRole.delegate)));
    expect(find.text('new=1'), findsOneWidget);

    // A video published while the app is open.
    await publish([
      _entry('a', fresh: true, target: 'tasks'),
      _entry('b', fresh: true),
    ]);
    await t.pumpAndSettle();
    expect(find.text('new=2'), findsOneWidget);

    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('عنوان a'));
    await t.pumpAndSettle();
    await t.tap(find.text(l10n.helpVideosOpenScreen));
    await t.pumpAndSettle();
    expect(find.text('opened=tasks'), findsOneWidget);
    expect(find.text('new=1'), findsOneWidget);

    final again = HelpVideosCubit(repo)..start(_user(UserRole.delegate));
    await t.pumpAndSettle();
    expect(again.state.newCount(DateTime.now()), 1);
    // Another person on the same phone has their own marks.
    again.start(_user(UserRole.delegate, 'seed-fake-other'));
    await t.pumpAndSettle();
    expect(again.state.newCount(DateTime.now()), 2);
  });
}
