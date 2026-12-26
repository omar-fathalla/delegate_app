import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-1043: a URL, email or domain inside an Arabic sentence must sit in a
/// LEFT-TO-RIGHT ISOLATE (U+2066 ... U+2069, the same as `Bidi.ltr`).
/// Without it, when the line wraps at a `-`, `/` or `.`, the neutral
/// characters take the paragraph's RTL direction and jump to the wrong side
/// (the privacy policy showed «-support@sw» and «.point.com»).
/// A value that is only the URL or email (used by `launchUrl`) is left alone.
void main() {
  final latinToken = RegExp(
    r'https?://[^\s)\u2069،]+'
    r'|[\w.+-]+@[\w-]+(?:\.[\w-]+)+'
    r'|\b[\w-]+\.(?:com|co|org|net|io|app)\b',
  );
  final arabic = RegExp(r'[\u0600-\u06FF]');

  List<String> offenders(Map<String, dynamic> arb) {
    final out = <String>[];
    arb.forEach((key, value) {
      if (key.startsWith('@') || value is! String) return;
      if (!arabic.hasMatch(value)) return;
      for (final m in latinToken.allMatches(value)) {
        final before = m.start > 0 ? value[m.start - 1] : '';
        final after = m.end < value.length ? value[m.end] : '';
        final insideUrl = before == '/' || before == '@' || before == '.';
        if (insideUrl) continue;
        if (before != '\u2066' || after != '\u2069') {
          out.add('$key: ${m.group(0)}');
        }
      }
    });
    return out;
  }

  test('URLs and emails inside Arabic strings are LTR-isolated', () {
    final arb =
        jsonDecode(File('lib/l10n/app_ar.arb').readAsStringSync())
            as Map<String, dynamic>;
    expect(offenders(arb), isEmpty);
  });

  test('the check catches a bare email and accepts an isolated one', () {
    expect(offenders({'a': 'تواصل عبر support@sw-point.com.'}), [
      'a: support@sw-point.com',
    ]);
    expect(
      offenders({'a': 'تواصل عبر \u2066support@sw-point.com\u2069.'}),
      isEmpty,
    );
    expect(offenders({'url': 'https://www.sw-point.com/privacy'}), isEmpty);
  });
}
