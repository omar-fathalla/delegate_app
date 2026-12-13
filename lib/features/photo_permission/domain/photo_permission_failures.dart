import 'package:delegate_app/core/error/failures.dart';

/// The company already has an active or pending photo permission, so a new
/// request is refused (TAS-856). Carries a code, never display text: each
/// screen shows its own translated line (see `photoPermissionErrorText`).
class PhotoPermissionExistsFailure extends ServerFailure {
  const PhotoPermissionExistsFailure() : super(kPhotoPermissionExistsCode);
}

const kPhotoPermissionExistsCode = 'photo_permission_exists';
