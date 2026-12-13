import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/models/pagination_response.dart';
import 'package:delegate_app/features/admin/data/company_delegate_count.dart';
import 'package:delegate_app/features/admin/domain/entities/company.dart';
import 'package:delegate_app/features/admin/domain/usecases/search_companies_by_code.dart';
import 'package:delegate_app/features/admin/presentation/bloc/company_search_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/company_search_event.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_details_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_list_item.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-557: «عدد المناديب» is counted live (active + suspended in the
/// company's nested delegates collection), never read from the drifting
/// `companies/{c}.delegates` counter.
const _org = 'seed-fake-hr-org';

Company _company(String uid, {int storedCounter = 99}) => Company(
  uid: uid,
  name: 'Fake $uid',
  companyCodeInOrg: '1',
  organizationUID: _org,
  type: 'retail',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  admins: 1,
  delegates: storedCounter,
  deferredPayment: false,
);

class _MockSearch extends Mock implements SearchCompaniesByCode {}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  setUpAll(() {
    registerFallbackValue(
      const SearchCompaniesByCodeParams(organizationUID: _org, companyCode: ''),
    );
  });

  group('countCompanyDelegates', () {
    test('counts active and suspended (both spellings) only', () async {
      final db = FakeFirebaseFirestore();
      final col = db
          .collection('organizations')
          .doc(_org)
          .collection('companies')
          .doc('co-a')
          .collection('delegates');
      for (final (id, status) in [
        ('d1', 'active'),
        ('d2', 'suspended'),
        ('d3', 'Active'),
        ('d4', 'Suspended'),
        ('d5', 'pending'),
        ('d6', 'rejected'),
        ('d7', 'Pending'),
      ]) {
        await col.doc(id).set({'status': status, 'fake': true});
      }
      await db
          .collection('organizations')
          .doc(_org)
          .collection('companies')
          .doc('co-b')
          .collection('delegates')
          .doc('other')
          .set({'status': 'active'});

      expect(await countCompanyDelegates(db, _org, 'co-a'), 4);
      expect(await countCompanyDelegates(db, _org, 'co-b'), 1);
      expect(await countCompanyDelegates(db, _org, 'empty'), 0);
    });
  });

  group('CompanySearchBloc.delegateCountFor', () {
    test('counts each company once and keys by org/company', () async {
      final calls = <String>[];
      final bloc = CompanySearchBloc(
        searchCompaniesByCode: _MockSearch(),
        countDelegates: (org, co) async {
          calls.add('$org/$co');
          return 3;
        },
      );
      final a = _company('co-a');
      expect(await bloc.delegateCountFor(a), 3);
      expect(await bloc.delegateCountFor(a), 3);
      expect(await bloc.delegateCountFor(_company('co-b')), 3);
      expect(calls, ['$_org/co-a', '$_org/co-b']);
      await bloc.close();
    });

    test('a failed count stays cached until a new search', () async {
      final search = _MockSearch();
      when(() => search(any())).thenAnswer(
        (_) async => Right(
          PaginationResponse<Company>(
            items: [_company('co-a')],
            hasReachedMax: true,
          ),
        ),
      );
      var n = 0;
      final bloc = CompanySearchBloc(
        searchCompaniesByCode: search,
        countDelegates: (org, co) async {
          n++;
          if (n == 1) throw Exception('denied');
          return 5;
        },
      );
      final a = _company('co-a');
      await expectLater(bloc.delegateCountFor(a), throwsException);
      await expectLater(bloc.delegateCountFor(a), throwsException);
      expect(n, 1);
      bloc.add(
        const SearchCompaniesRequested(organizationUID: _org, companyCode: '1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(await bloc.delegateCountFor(a), 5);
      expect(n, 2);
      await bloc.close();
    });

    test('a new search counts again', () async {
      final search = _MockSearch();
      when(() => search(any())).thenAnswer(
        (_) async => Right(
          PaginationResponse<Company>(
            items: [_company('co-a')],
            hasReachedMax: true,
          ),
        ),
      );
      var n = 0;
      final bloc = CompanySearchBloc(
        searchCompaniesByCode: search,
        countDelegates: (org, co) async => ++n,
      );
      final a = _company('co-a');
      expect(await bloc.delegateCountFor(a), 1);
      bloc.add(
        const SearchCompaniesRequested(organizationUID: _org, companyCode: '1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(await bloc.delegateCountFor(a), 2);
      await bloc.close();
    });
  });

  group('screens show the live count, not company.delegates', () {
    testWidgets('details screen: loading, then the counted number', (t) async {
      final done = Completer<int>();
      var calls = 0;
      await t.pumpWidget(
        _app(
          CompanyDetailsScreen(
            company: _company('co-a', storedCounter: 99),
            countDelegates: (org, co) {
              calls++;
              expect('$org/$co', '$_org/co-a');
              return done.future;
            },
          ),
        ),
      );
      await t.pump();
      expect(find.text('…'), findsOneWidget);
      expect(find.text('99'), findsNothing);
      done.complete(7);
      await t.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);
      expect(find.text('99'), findsNothing);
      // A rebuild does not count again.
      await t.pumpWidget(
        _app(
          CompanyDetailsScreen(
            company: _company('co-a', storedCounter: 99),
            countDelegates: (org, co) {
              calls++;
              return done.future;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, 1);
    });

    testWidgets('details screen: a failed count shows —', (t) async {
      await t.pumpWidget(
        _app(
          CompanyDetailsScreen(
            company: _company('co-a', storedCounter: 99),
            countDelegates: (org, co) async => throw Exception('denied'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('—'), findsOneWidget);
      expect(find.text('99'), findsNothing);
    });

    testWidgets('search card shows the cached count', (t) async {
      await t.pumpWidget(
        _app(
          Scaffold(
            body: CompanyListItem(
              company: _company('co-a', storedCounter: 99),
              delegateCount: Future.value(12),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('12'), findsOneWidget);
      expect(find.text('99'), findsNothing);
    });
  });
}
