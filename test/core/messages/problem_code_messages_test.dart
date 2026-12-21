import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-467 review: a message that carries a problem number says what it is
/// and to call support with it, in Arabic and English.
void main() {
  for (final entry in const {'ar': 'الدعم', 'en': 'support'}.entries) {
    test('problem-number messages (${entry.key})', () async {
      final l = await AppLocalizations.delegate.load(Locale(entry.key));
      final messages = [
        l.photoSaveFailed('K7Q2XA'),
        l.cameraOpenFailed('K7Q2XA'),
        l.photoUploadFailed('K7Q2XA'),
        l.photoDeleteFailed('K7Q2XA'),
        l.logoutFailed('K7Q2XA'),
        l.cancelRequestFailed('K7Q2XA'),
        l.sendRequestFailed('K7Q2XA'),
        l.taskDeleteFailed('K7Q2XA'),
        l.deviceLockSendError('K7Q2XA'),
        l.delegateMsgPhotoUploadFailedBody('K7Q2XA'),
        l.photosNotSaved(1, 'K7Q2XA'),
        l.photosNotSaved(3, 'K7Q2XA'),
      ];
      // TAS-467 review: the photo messages are about space, not the network.
      expect(
        l.delegateMsgPhotoUploadFailedBody('K7Q2XA'),
        isNot(contains(entry.key == 'ar' ? 'النت' : 'internet')),
      );
      expect(l.photosNotSaved(1, 'X'), isNot(contains('1 صور')));
      for (final m in messages) {
        expect(m, contains('K7Q2XA'));
        expect(m, contains(entry.value), reason: m);
      }
    });
  }
}
