// TAS-829: copies a secret (e.g. the TOTP key) so Android 13+ hides it in
// the clipboard preview. Flutter's Clipboard cannot set
// ClipDescription.EXTRA_IS_SENSITIVE, so Android goes through a small
// channel in MainActivity. Everywhere else, and if the channel is missing
// or fails, it falls back to Clipboard.setData so copying always works.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SensitiveClipboard {
  const SensitiveClipboard._();

  static const MethodChannel channel = MethodChannel(
    'tashil/sensitive_clipboard',
  );

  static Future<void> copy(String text) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await channel.invokeMethod<void>('copy', {'text': text});
        return;
      } on MissingPluginException {
        // Old native build: fall back below.
      } on PlatformException catch (e) {
        debugPrint('SensitiveClipboard failed: ${e.code}');
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
  }
}
