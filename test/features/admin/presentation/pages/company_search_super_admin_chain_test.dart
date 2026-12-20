// TAS-979: a super admin has no chain of their own, so the search used an
// empty organizationUID and Firestore threw «A document path must be a
// non-empty string». The screen now asks for the chain first.
import 'package:delegate_app/features/admin/data/datasources/company_remote_datasource.dart';
import 'package:delegate_app/features/admin/data/repositories/company_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/usecases/search_companies_by_code.dart';
import 'package:delegate_app/features/admin/presentation/bloc/company_search_bloc.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_search_screen.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthLocal extends Mock implements AuthLocalDataSource {}

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    await di.sl.reset();
    CurrentSession.reset();
    db = FakeFirebaseFirestore();
    await db.collection('organizations').doc('org-b').set({'name': 'سلسلة ب'});
    await db.collection('organizations').doc('org-a').set({'name': 'سلسلة أ'});
    await db
        .collection('organizations')
        .doc('org-a')
        .collection('companies')
        .doc('co1')
        .set({'name': 'شركة ألفا', 'code': 9002});
    final local = _MockAuthLocal();
    when(local.getCachedDelegateData).thenReturn(null);
    di.sl
      ..registerSingleton<FirebaseFirestore>(db)
      ..registerSingleton<AuthLocalDataSource>(local)
      ..registerFactory(
        () => CompanySearchBloc(
          searchCompaniesByCode: SearchCompaniesByCode(
            CompanyRepositoryImpl(
              remoteDataSource: CompanyRemoteDataSourceImpl(firestore: db),
            ),
          ),
          countDelegates: (_, _) async => 6,
        ),
      );
  });

  tearDown(() async => di.sl.reset());

  Future<void> pump(WidgetTester tester, String? org) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: CompanySearchScreen(organizationUID: org),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('no chain: asks for a chain, then searches inside it', (
    tester,
  ) async {
    await pump(tester, null);
    expect(
      find.byKey(const Key('company_search_chain_picker')),
      findsOneWidget,
    );
    expect(find.textContaining('اختار السلسلة الأول'), findsOneWidget);

    await tester.tap(find.byKey(const Key('company_search_chain_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سلسلة أ').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '9002');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('شركة ألفا'), findsWidgets);
    expect(find.textContaining('document path'), findsNothing);
  });

  testWidgets('an empty organizationUID is treated as no chain', (
    tester,
  ) async {
    await pump(tester, '');
    expect(
      find.byKey(const Key('company_search_chain_picker')),
      findsOneWidget,
    );
  });

  testWidgets('a chain admin (organizationUID given) sees no picker', (
    tester,
  ) async {
    await pump(tester, 'org-a');
    expect(find.byKey(const Key('company_search_chain_picker')), findsNothing);
  });
}
