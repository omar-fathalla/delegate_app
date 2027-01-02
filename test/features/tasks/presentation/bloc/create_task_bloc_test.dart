import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/admin/domain/repositories/admin_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/create_task.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockCreateTask extends Mock implements CreateTask {}

class MockGetCompanyDelegates extends Mock implements GetCompanyDelegates {}

class FakeTaskEntity extends Fake implements TaskEntity {}

class FakeGetCompanyDelegatesParams extends Fake
    implements GetCompanyDelegatesParams {}

void main() {
  late CreateTaskBloc bloc;
  late MockCreateTask mockCreateTask;
  late MockGetCompanyDelegates mockGetCompanyDelegates;

  setUpAll(() {
    registerFallbackValue(FakeTaskEntity());
    registerFallbackValue(FakeGetCompanyDelegatesParams());
  });

  setUp(() {
    mockCreateTask = MockCreateTask();
    mockGetCompanyDelegates = MockGetCompanyDelegates();

    bloc = CreateTaskBloc(
      createTask: mockCreateTask,
      getCompanyDelegates: mockGetCompanyDelegates,
    );
  });

  Delegate inChain(String uid, String org) => Delegate(
    uid: uid,
    firstName: 'Del',
    middleName: '1',
    lastName: 'Test',
    fullName: 'Del 1 Test',
    nationalityID: '1234567890',
    motherName: 'Mother',
    city: 'City',
    phoneNumber: '1234567890',
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1990, 1, 1),
    organizationUID: org,
    organizationName: 'Org 1',
    companyUID: 'comp1',
    companyName: 'Comp 1',
    status: DelegateStatus.active,
    delegatePublicId: 'del1_pub',
    allReceiptCodes: const [],
    createdAt: DateTime.now(),
    createdBy: 'admin',
    hasPendingUpdate: false,
    isDeductedFromCompany: false,
    isPrinted: false,
    isProfileComplete: true,
    numberOfDocuments: 0,
    paymentAmount: 0,
    version: 1,
    documents: const [],
    role: UserRole.delegate,
    email: 'del1@test.com',
  );

  final tDelegates = [inChain('del1', 'org1')];

  test('initial state should be CreateTaskInitial', () {
    expect(bloc.state, equals(const CreateTaskInitial()));
  });

  blocTest<CreateTaskBloc, CreateTaskState>(
    'should emit [LoadingDelegates, CreateTaskInitial] when LoadDelegatesRequested is successful',
    build: () {
      when(() => mockGetCompanyDelegates(any())).thenAnswer(
        (_) async => Right(CompanyDelegatesResult(delegates: tDelegates)),
      );
      return bloc;
    },
    act: (bloc) => bloc.add(
      const LoadDelegatesRequested(organizationId: 'org1', companyId: 'comp1'),
    ),
    expect: () => [
      LoadingDelegates(),
      CreateTaskInitial(delegates: tDelegates),
    ],
  );

  blocTest<CreateTaskBloc, CreateTaskState>(
    'should emit [CreateTaskLoading, CreateTaskSuccess] when CreateTaskSubmitted is successful',
    build: () {
      when(() => mockCreateTask(any(), any())).thenAnswer(
        (_) async => Right(FakeTaskEntity()),
      ); // We just need a Right
      return bloc;
    },
    act: (bloc) => bloc.add(
      CreateTaskSubmitted(
        organizationId: 'org1',
        title: 'Task Title',
        description: 'Desc',
        priority: TaskPriority.high,
        dueDate: DateTime.now(),
        assignedTo: 'del1',
        assignedToName: 'Del 1',
        companyId: 'comp1',
        createdBy: 'admin',
        createdByName: 'Admin Name',
      ),
    ),
    expect: () => [
      const CreateTaskLoading(delegates: null),
      const CreateTaskSuccess(delegates: null),
    ],
  );

  blocTest<CreateTaskBloc, CreateTaskState>(
    'should emit [CreateTaskLoading, CreateTaskError] when CreateTaskSubmitted fails',
    build: () {
      when(
        () => mockCreateTask(any(), any()),
      ).thenAnswer((_) async => const Left(ServerFailure('Error')));
      return bloc;
    },
    act: (bloc) => bloc.add(
      CreateTaskSubmitted(
        organizationId: 'org1',
        title: 'Task Title',
        description: 'Desc',
        priority: TaskPriority.high,
        dueDate: DateTime.now(),
        assignedTo: 'del1',
        assignedToName: 'Del 1',
        companyId: 'comp1',
        createdBy: 'admin',
        createdByName: 'Admin Name',
      ),
    ),
    expect: () => [
      const CreateTaskLoading(delegates: null),
      const CreateTaskError(message: 'Error', delegates: null),
    ],
  );

  // TAS-1194: company staff send to their delegates in any chain.
  group('across chains', () {
    final people = [inChain('own', 'org1'), inChain('general', 'org2')];
    CreateTaskSubmitted send(String to) => CreateTaskSubmitted(
      organizationId: 'org1',
      title: 'T',
      description: 'D',
      priority: TaskPriority.high,
      dueDate: DateTime(2027),
      assignedTo: to,
      assignedToName: to,
      companyId: 'comp1',
      createdBy: 'sup',
      createdByName: 'Sup',
      acrossChains: true,
    );
    void answer(List<String?> warnings) {
      var call = 0;
      when(() => mockGetCompanyDelegates(any())).thenAnswer(
        (_) async => Right(
          CompanyDelegatesResult(delegates: people, warning: warnings[call++]),
        ),
      );
      when(
        () => mockCreateTask(any(), any()),
      ).thenAnswer((_) async => Right(FakeTaskEntity()));
    }

    Future<List<CreateTaskState>> run(List<CreateTaskEvent> events) async {
      final states = <CreateTaskState>[];
      final sub = bloc.stream.listen(states.add);
      for (final e in events) {
        bloc.add(e);
        await pumpEventQueue();
      }
      await sub.cancel();
      return states;
    }

    // «org» or «org: chain, chain».
    String sent() {
      final args = verify(
        () => mockCreateTask(captureAny(), captureAny()),
      ).captured;
      final chains = (args[1] as TaskEntity).chainIds;
      return chains.isEmpty ? '${args[0]}' : '${args[0]}: ${chains.join(', ')}';
    }

    const load = LoadDelegatesRequested(
      organizationId: '',
      companyId: 'comp1',
      preferOrganizationId: 'org1',
    );

    test('a general delegate: the task goes to that chain', () async {
      answer([null]);
      await run([load, send('general')]);
      expect(sent(), 'org2');
      final params =
          verify(() => mockGetCompanyDelegates(captureAny())).captured.single
              as GetCompanyDelegatesParams;
      expect(params.preferOrganizationUID, 'org1');
    });

    test('a delegate of the same chain: as before', () async {
      answer([null]);
      await run([load, send('own')]);
      expect(sent(), 'org1');
    });

    test('everybody: one task for both chains', () async {
      answer([null]);
      await run([load, send('all')]);
      expect(sent(), 'org1: org1, org2');
    });

    test('everybody, one chain did not load: read again, then sent', () async {
      answer(['a chain failed', null]);
      await run([load, send('all')]);
      expect(sent(), 'org1: org1, org2');
    });

    test('everybody, the chain still fails: not sent, and says so', () async {
      answer(['a chain failed', 'a chain failed']);
      final states = await run([load, send('all')]);
      expect(
        states.last,
        isA<CreateTaskError>().having(
          (s) => s.delegatesIncomplete,
          'delegatesIncomplete',
          isTrue,
        ),
      );
      verifyNever(() => mockCreateTask(any(), any()));
    });
  });
}
