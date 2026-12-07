import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/entities/company_billing.dart';

/// TAS-711: «مستحقات الشركات» for the super admin. Reads
/// `company_billing` (super admin only in the rules) and records a
/// collection through the `settleCompanyBalance` callable.
class CompanyBillingRepository {
  CompanyBillingRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _functionsOverride = functions;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions? _functionsOverride;

  FirebaseFunctions get _functions =>
      _functionsOverride ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  CollectionReference<Map<String, dynamic>> get _billing =>
      _firestore.collection('company_billing');

  /// Every company that was ever billed, the ones that owe money first.
  Future<Either<Failure, List<CompanyBalance>>> loadBalances() async {
    try {
      final snap = await _billing.get();
      final list =
          [for (final d in snap.docs) CompanyBalance.fromMap(d.id, d.data())]
            ..sort((a, b) {
              final owe = b.balancePiastres.compareTo(a.balancePiastres);
              if (owe != 0) return owe;
              return a.companyName.compareTo(b.companyName);
            });
      return Right(list);
    } catch (e) {
      return Left(ServerFailure('تعذر تحميل مستحقات الشركات: $e'));
    }
  }

  /// The unsettled entries (the company's current cycle).
  Future<Either<Failure, List<CompanyBillingEntry>>> loadOpenEntries(
    CompanyBalance balance,
  ) async {
    try {
      final snap = await _billing
          .doc(balance.companyUID)
          .collection('entries')
          .where('cycle', isEqualTo: balance.cycle)
          .get();
      final list =
          [
            for (final d in snap.docs)
              CompanyBillingEntry.fromMap(d.id, d.data()),
          ]..sort((a, b) {
            final m = b.month.compareTo(a.month);
            return m != 0 ? m : a.fullName.compareTo(b.fullName);
          });
      return Right(list);
    } catch (e) {
      return Left(ServerFailure('تعذر تحميل تفاصيل الشركة: $e'));
    }
  }

  Future<Either<Failure, List<CompanySettlement>>> loadSettlements(
    String companyUID, {
    int limit = 20,
  }) async {
    try {
      final snap = await _billing
          .doc(companyUID)
          .collection('settlements')
          .orderBy('settledAt', descending: true)
          .limit(limit)
          .get();
      return Right([
        for (final d in snap.docs) CompanySettlement.fromMap(d.id, d.data()),
      ]);
    } catch (e) {
      return Left(ServerFailure('تعذر تحميل سجل التحصيل: $e'));
    }
  }

  /// «تم التحصيل»: zero the balance the super admin saw. The server refuses
  /// it when another approval changed the balance meanwhile.
  Future<Either<Failure, void>> settle({
    required String companyUID,
    required int expectedBalancePiastres,
    String note = '',
  }) async {
    try {
      await _functions
          .httpsCallable(CloudCallableNames.settleCompanyBalance)
          .call({
            'companyUID': companyUID,
            'expectedBalanceCents': expectedBalancePiastres,
            'note': note.trim(),
          });
      return const Right(null);
    } on FirebaseFunctionsException catch (e) {
      final message = (e.message ?? '').trim();
      return Left(
        ServerFailure(message.isNotEmpty ? message : 'تعذر تسجيل التحصيل.'),
      );
    } catch (e) {
      return Left(ServerFailure('تعذر تسجيل التحصيل: $e'));
    }
  }
}
