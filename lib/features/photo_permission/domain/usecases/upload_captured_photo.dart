import 'dart:io';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import '../entities/captured_photo.dart';
import '../repositories/photo_permission_repository.dart';

class UploadCapturedPhoto
    implements UseCase<CapturedPhoto, UploadCapturedPhotoParams> {
  final PhotoPermissionRepository repository;

  UploadCapturedPhoto(this.repository);

  @override
  Future<Either<Failure, CapturedPhoto>> call(
    UploadCapturedPhotoParams params,
  ) {
    return repository.uploadPhoto(
      organizationUID: params.organizationUID,
      companyUID: params.companyUID,
      companyName: params.companyName,
      companyCode: params.companyCode,
      permissionId: params.permissionId,
      branchId: params.branchId,
      branchName: params.branchName,
      delegateUID: params.delegateUID,
      delegateName: params.delegateName,
      imageFile: params.imageFile,
      comment: params.comment,
      latitude: params.latitude,
      longitude: params.longitude,
      capturedAt: params.capturedAt,
      timeTrusted: params.timeTrusted,
      watermarkFailed: params.watermarkFailed,
      photoId: params.photoId,
      altitude: params.altitude,
      locationAccuracy: params.locationAccuracy,
      locationMocked: params.locationMocked,
    );
  }
}

class UploadCapturedPhotoParams extends Equatable {
  final String organizationUID;
  final String companyUID;
  final String companyName;
  final int? companyCode;
  final String permissionId;
  final String branchId;
  final String branchName;
  final String delegateUID;
  final String delegateName;
  final File imageFile;
  final String comment;
  final double latitude;
  final double longitude;

  /// TAS-537: when the photo was taken (an instant), stored as
  /// `deviceCapturedAt`.
  final DateTime capturedAt;

  /// TAS-556: [capturedAt] came from the server's clock; stored as
  /// `timeTrusted` (self-reported, audit only).
  final bool timeTrusted;

  /// TAS-537: the stamp failed and the original was sent.
  final bool watermarkFailed;

  /// TAS-554: fixed id of this photo (uuid v4), made once before the first
  /// try. Every try writes the same Storage name and the same doc id, so a
  /// retry never makes a second file or doc.
  final String photoId;

  /// TAS-1149: beside [latitude] / [longitude] (0,0 = no position).
  final double? altitude;
  final double? locationAccuracy;
  final bool locationMocked;

  const UploadCapturedPhotoParams({
    required this.organizationUID,
    required this.companyUID,
    this.companyName = '',
    this.companyCode,
    required this.permissionId,
    required this.branchId,
    required this.branchName,
    required this.delegateUID,
    required this.delegateName,
    required this.imageFile,
    required this.comment,
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    required this.timeTrusted,
    required this.watermarkFailed,
    required this.photoId,
    this.altitude,
    this.locationAccuracy,
    this.locationMocked = false,
  });

  @override
  List<Object?> get props => [
    organizationUID,
    companyUID,
    companyName,
    companyCode,
    permissionId,
    branchId,
    branchName,
    delegateUID,
    delegateName,
    imageFile,
    comment,
    latitude,
    longitude,
    capturedAt,
    timeTrusted,
    watermarkFailed,
    photoId,
    altitude,
    locationAccuracy,
    locationMocked,
  ];
}
