import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/exceptions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/domain/repositories/profile_repository.dart';

class ProfileRepositoryImpl implements ProfileRepository {
  final ProfileRemoteDataSource remoteDataSource;

  ProfileRepositoryImpl({required this.remoteDataSource});

  @override
  Future<Either<Failure, Delegate>> getDelegateProfile(
    String uid, {
    String? organizationUID,
    String? companyUID,
  }) async {
    try {
      final remoteProfile = await remoteDataSource.getDelegateProfile(
        uid,
        organizationUID: organizationUID,
        companyUID: companyUID,
      );
      return Right(remoteProfile);
    } on ServerException catch (e, st) {
      // TAS-451 review: known cases keep a reason and stay out of
      // Crashlytics; only an unknown error gets a problem number (10.2).
      final text =
          e.message; // classified: Arabic kept, known gaps, else a number
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(text)) {
        return Left(ServerFailure(text));
      }
      if (_knownProfileGaps.any(text.startsWith)) {
        return const Left(
          ServerFailure(
            'مش لاقيين بيانات حسابك كاملة. اخرج وادخل تاني، ولو فضلت كلّم المشرف',
          ),
        );
      }
      return Left(unexpectedServerFailure(e, st, 'getDelegateProfile'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'getDelegateProfile'));
    }
  }
}

/// Data-source texts for a missing or incomplete profile (expected, not bugs).
const _knownProfileGaps = [
  'User not found',
  'User data is empty',
  'User is not a delegate',
  'User profile incomplete',
  'Delegate profile not found',
  'Delegate data is empty',
];
