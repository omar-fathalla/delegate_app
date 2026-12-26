import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockFirebaseFirestore extends Mock implements FirebaseFirestore {}

class MockCollectionReference<T> extends Mock
    implements CollectionReference<T> {}

class MockDocumentReference<T> extends Mock implements DocumentReference<T> {}

class MockQuery<T> extends Mock implements Query<T> {}

class MockQuerySnapshot<T> extends Mock implements QuerySnapshot<T> {}

class MockQueryDocumentSnapshot<T> extends Mock
    implements QueryDocumentSnapshot<T> {}

void main() {
  late NotificationRemoteDataSourceImpl dataSource;
  late MockFirebaseFirestore mockFirestore;
  late MockCollectionReference<Map<String, dynamic>> mockCollection;
  late MockDocumentReference<Map<String, dynamic>> mockDocument;
  late MockQuery<Map<String, dynamic>> mockQuery;
  late MockQuerySnapshot<Map<String, dynamic>> mockQuerySnapshot;
  late MockQueryDocumentSnapshot<Map<String, dynamic>> mockQueryDoc;

  setUpAll(() {
    registerFallbackValue(MockDocumentReference<Map<String, dynamic>>());
  });

  setUp(() {
    mockFirestore = MockFirebaseFirestore();
    mockCollection = MockCollectionReference();
    mockDocument = MockDocumentReference();
    mockQuery = MockQuery();
    mockQuerySnapshot = MockQuerySnapshot();
    mockQueryDoc = MockQueryDocumentSnapshot();

    dataSource = NotificationRemoteDataSourceImpl(firestore: mockFirestore);

    when(() => mockFirestore.collection(any())).thenReturn(mockCollection);
    // TAS-1106: the «new guide video» broadcast query.
    when(
      () => mockQuery.where('type', isEqualTo: 'help_video'),
    ).thenReturn(mockQuery);
  });

  group('new guide video (TAS-1106)', () {
    Future<List<String>> listFor(String role) async {
      final db = FakeFirebaseFirestore();
      Future<void> put(String id, String to, String type) =>
          db.doc('notifications/$id').set({
            'delegateUid': to,
            'type': type,
            'title': 't',
            'body': 'b',
            'isRead': false,
            'createdAt': Timestamp.fromDate(DateTime(2026, 12, 22)),
          });
      await put('hv_d', 'delegates', 'help_video');
      await put('hv_s', 'supervisor', 'help_video');
      await put('old_d', 'delegates', 'general');
      final list = await NotificationRemoteDataSourceImpl(
        firestore: db,
        currentAuthUid: () => 'u1',
      ).getNotifications('u1', 'o1', userRole: role);
      return list.map((n) => n.id).toList();
    }

    test('a delegate sees the delegates\' one, no other broadcast', () async {
      expect(await listFor('delegate'), ['hv_d']);
    });
    test('a company supervisor sees the supervisors\' one', () async {
      expect(await listFor('admin'), ['hv_s']);
    });
    test('HR sees neither', () async {
      expect(await listFor('hr'), isEmpty);
    });
  });

  group('getNotifications', () {
    test('should return list of NotificationModel on success', () async {
      when(
        () => mockCollection.where(
          'delegateUid',
          isEqualTo: any(named: 'isEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(
        () => mockQuery.where(
          'organizationId',
          isEqualTo: any(named: 'isEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(() => mockQuery.limit(any())).thenReturn(mockQuery);
      when(() => mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);

      // Need a mutable list for sorting in the implementation
      final docsList = [mockQueryDoc];
      when(() => mockQuerySnapshot.docs).thenReturn(docsList);

      final data = {
        'delegateUid': 'delegate123',
        'organizationId': 'org123',
        'companyId': 'company123',
        'title': 'Title',
        'body': 'Body',
        'type': 'general',
        'isRead': false,
        'createdAt': Timestamp.fromDate(DateTime(2023, 1, 1)),
      };
      when(() => mockQueryDoc.data()).thenReturn(data);
      when(() => mockQueryDoc.id).thenReturn('notif123');

      final result = await dataSource.getNotifications('delegate123', 'org123');

      expect(result, isA<List<NotificationModel>>());
      expect(result.length, 1);
      expect(result.first.id, 'notif123');
    });
  });

  group('marketing roles (TAS-269)', () {
    test('broadcast targets per role', () {
      expect(marketingBroadcastTargets('marketing'), [
        'all',
        'marketing',
        'marketing_promotion',
        'marketingPromotion',
      ]);
      expect(marketingBroadcastTargets('marketingPromotion'), [
        'all',
        'marketing',
        'marketing_promotion',
        'marketingPromotion',
      ]);
      expect(marketingBroadcastTargets('branchesMarketingManager'), [
        'all',
        'branchesMarketingManager',
        'branches_marketing',
        'branches-marketing',
      ]);
      expect(marketingBroadcastTargets('branches_marketing'), [
        'all',
        'branchesMarketingManager',
        'branches_marketing',
        'branches-marketing',
      ]);
      expect(marketingBroadcastTargets('organizationAdmin'), isNull);
      expect(marketingBroadcastTargets('delegate'), isNull);
    });

    test(
      'sends only uid + role broadcast queries, no phone variants',
      () async {
        final asked = <String>[];
        when(
          () => mockCollection.where(
            'delegateUid',
            isEqualTo: any(named: 'isEqualTo'),
          ),
        ).thenAnswer((inv) {
          asked.add(inv.namedArguments[#isEqualTo] as String);
          return mockQuery;
        });
        when(
          () => mockCollection.where(
            'phoneNumber',
            isEqualTo: any(named: 'isEqualTo'),
          ),
        ).thenAnswer((inv) {
          asked.add('phoneNumber=${inv.namedArguments[#isEqualTo]}');
          return mockQuery;
        });
        when(() => mockQuery.limit(any())).thenReturn(mockQuery);
        when(() => mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
        when(() => mockQuerySnapshot.docs).thenReturn([]);

        await dataSource.getNotifications(
          'mk-uid',
          'org-1',
          phoneNumber: '01000000901',
          userRole: 'marketing',
        );

        expect(asked, [
          'mk-uid',
          'all',
          'marketing',
          'marketing_promotion',
          'marketingPromotion',
        ]);
      },
    );
  });

  group('getUnreadCount', () {
    test('should return stream of int representing unread notifications', () {
      when(
        () => mockCollection.where(
          'delegateUid',
          isEqualTo: any(named: 'isEqualTo'),
        ),
      ).thenReturn(mockQuery);
      when(() => mockQuery.limit(any())).thenReturn(mockQuery);
      when(() => mockQuery.get()).thenAnswer((_) async => mockQuerySnapshot);
      when(() => mockFirestore.collection(any())).thenReturn(mockCollection);
      when(() => mockCollection.doc(any())).thenReturn(mockDocument);
      when(() => mockDocument.get()).thenAnswer((_) async => mockQueryDoc);
      when(() => mockQueryDoc.exists).thenReturn(false);

      final data = {
        'delegateUid': 'delegate123',
        'organizationId': 'org123',
        'companyId': 'company123',
        'title': 'Title',
        'body': 'Body',
        'type': 'general',
        'isRead': false,
        'createdAt': Timestamp.fromDate(DateTime(2023, 1, 1)),
      };
      when(
        () => mockQuerySnapshot.docs,
      ).thenReturn([mockQueryDoc, mockQueryDoc]);
      when(() => mockQueryDoc.data()).thenReturn(data);
      when(() => mockQueryDoc.id).thenReturn('notif123');

      final result = dataSource.getUnreadCount('delegate123', 'org123');

      expect(result, emits(1));
    });
  });

  group('markAsRead', () {
    test('should update isRead field to true', () async {
      when(() => mockCollection.doc(any())).thenReturn(mockDocument);
      when(() => mockDocument.update(any())).thenAnswer((_) async => {});

      await dataSource.markAsRead('notif123');

      verify(() => mockCollection.doc('notif123')).called(1);
      verify(() => mockDocument.update(any())).called(1);
    });
  });

  // TAS-825: markAllAsRead is covered on fake Firestore in
  // notification_mark_all_read_test.dart.

  group('queryAllSettled', () {
    test('keeps successful results when one query fails (N-3)', () async {
      final ok = MockQuerySnapshot<Map<String, dynamic>>();
      final results = await queryAllSettled<Map<String, dynamic>>([
        Future.value(ok),
        Future<QuerySnapshot<Map<String, dynamic>>>.error(
          Exception('permission-denied'),
        ),
        Future.value(ok),
      ]);
      expect(results, hasLength(2));
      expect(results, everyElement(same(ok)));
    });
  });
}
