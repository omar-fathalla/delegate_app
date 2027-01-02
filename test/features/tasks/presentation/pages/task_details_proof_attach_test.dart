import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_proof.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class _MockAdminBloc extends Mock implements AdminTasksBloc {}

class _MockDelegateBloc extends Mock implements DelegateTasksBloc {}

class _MockProofs extends Mock implements TaskRemoteDataSource {}

/// B1: «إرفاق إثبات» shows only to users who may write proofs for the task.
void main() {
  final sl = GetIt.instance;

  setUp(() {
    sl.reset();
    sl.registerFactory<AdminTasksBloc>(() {
      final b = _MockAdminBloc();
      when(() => b.state).thenReturn(AdminTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
    sl.registerFactory<DelegateTasksBloc>(() {
      final b = _MockDelegateBloc();
      when(() => b.state).thenReturn(DelegateTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
  });

  TaskEntity task({
    String assignedTo = 'del-1',
    TaskStatus status = TaskStatus.inProgress,
  }) => TaskEntity(
    uid: 't1',
    title: 'Title',
    description: 'Body',
    priority: TaskPriority.medium,
    status: status,
    assignedTo: assignedTo,
    assignedToName: 'Del',
    companyId: 'c1',
    createdBy: 'sup-1',
    createdByName: 'Sup',
    dueDate: DateTime(2026, 11, 3),
    createdAt: DateTime(2026, 11, 2),
  );

  Future<_MockProofs> pump(
    WidgetTester tester, {
    required TaskEntity t,
    required String uid,
    required String role,
    String company = 'c1',
    String? profileId,
    Map<String, TaskProof> own = const {},
  }) async {
    // TAS-368 added a fact on shared tasks; keep the whole page on screen.
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final proofs = _MockProofs();
    when(
      () => proofs.getTaskProof(any(), any(), any()),
    ).thenAnswer((i) async => own[i.positionalArguments.first]);
    when(
      () => proofs.listTaskProofs(any(), any()),
    ).thenAnswer((_) async => const []);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TaskDetailsScreen(
          task: t,
          isAdmin: false,
          organizationId: 'o1',
          authUidOverride: uid,
          currentUserId: profileId ?? uid,
          currentUserRole: role,
          currentUserCompanyId: company,
          proofSource: proofs,
        ),
      ),
    );
    await tester.pump();
    return proofs;
  }

  final attach = find.text('Attach proof');

  testWidgets('the assignee sees attach', (tester) async {
    await pump(tester, t: task(), uid: 'del-1', role: 'delegate');
    expect(attach, findsOneWidget);
  });

  testWidgets('a cancelled task hides attach for the assignee', (tester) async {
    await pump(
      tester,
      t: task(status: TaskStatus.cancelled),
      uid: 'del-1',
      role: 'delegate',
    );
    expect(attach, findsNothing);
  });

  testWidgets('unassigned marketing does not see attach', (tester) async {
    await pump(tester, t: task(), uid: 'mp-1', role: 'marketingPromotion');
    expect(attach, findsNothing);
  });

  testWidgets('«الكل»: marketing roles do not see attach', (tester) async {
    await pump(
      tester,
      t: task(assignedTo: 'all'),
      uid: 'bm-1',
      role: 'marketing',
    );
    expect(attach, findsNothing);
    await pump(
      tester,
      t: task(assignedTo: 'all'),
      uid: 'bm-2',
      role: 'branchesMarketingManager',
    );
    expect(attach, findsNothing);
  });

  testWidgets('«الكل»: a same-company delegate sees attach', (tester) async {
    await pump(
      tester,
      t: task(assignedTo: 'all'),
      uid: 'del-2',
      role: 'delegate',
    );
    expect(attach, findsOneWidget);
  });

  testWidgets('a sector task shows attach to the matching sector role', (
    tester,
  ) async {
    await pump(
      tester,
      t: task(assignedTo: 'all_marketing_promotion'),
      uid: 'mp-1',
      role: 'marketingPromotion',
    );
    expect(attach, findsOneWidget);
  });

  // A delegate in two companies has one profile id per company; the active
  // company's profile ('prof-2') is not an id the rules take as the caller
  // (isSelfId: Auth uid or the delegateId claim 'del-1'). The proof doc
  // must be keyed by the claim, like the uploaded photo path.
  testWidgets('a second-company profile keys its own proof by the claim id', (
    tester,
  ) async {
    final proofs = await pump(
      tester,
      t: task(assignedTo: 'prof-2'),
      uid: 'del-1',
      profileId: 'prof-2',
      role: 'delegate',
    );
    expect(attach, findsOneWidget);
    verify(() => proofs.getTaskProof('o1', 't1', 'del-1')).called(1);
    verifyNever(() => proofs.getTaskProof(any(), any(), 'prof-2'));
  });

  testWidgets('own photos sent in another chain show, from that chain', (
    tester,
  ) async {
    const path = 'task_proof/c1/del-2/proof_del-2_1.jpg';
    await pump(
      tester,
      t: task(assignedTo: 'all').copyWith(chainIds: ['o1', 'o2']),
      uid: 'del-2',
      role: 'delegate',
      own: const {
        'o2': TaskProof(
          uploaderUid: 'del-2',
          imagePaths: [path],
          organizationId: 'o2',
        ),
      },
    );
    await tester.pump();
    final picker = tester.widget<TaskImagePickerList>(
      find.byType(TaskImagePickerList),
    );
    expect(picker.initialPaths, [path]);
    expect(picker.organizationId, 'o2');
    // Let the photo's retries run out.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
