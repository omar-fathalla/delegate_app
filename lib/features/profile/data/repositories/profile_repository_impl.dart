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
      // TAS-451: the data source text can be English or raw (10.2).
      return Left(unexpectedServerFailure(e, st, 'getDelegateProfile'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'getDelegateProfile'));
    }
  }
}
