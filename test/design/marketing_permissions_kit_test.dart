import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-956: the marketing photo permissions screen («أذونات التصوير») stays
/// on the m3 kit: the status filters are FilterChip (no ChoiceChip), no
/// ElevatedButton for actions, every colour comes from the colour roles or
/// TashilSemanticColors (no `Colors.*` except transparent, no hex), and the
/// WhatsApp button has no brand colour.
void main() {
  const path =
      'lib/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
  late String src;
  setUpAll(() => src = File(path).readAsStringSync());

  test('no ChoiceChip or ElevatedButton', () {
    expect(src, isNot(contains('ChoiceChip')));
    expect(src, isNot(contains('ElevatedButton')));
  });

  test('no Colors.* except Colors.transparent', () {
    final hits = RegExp(r'\bColors\.([a-zA-Z]+)')
        .allMatches(src)
        .map((m) => m.group(1))
        .where((name) => name != 'transparent')
        .toList();
    expect(hits, isEmpty, reason: 'use colorScheme / TashilSemanticColors');
  });

  test('no hex colours', () {
    expect(RegExp(r'Color\(\s*0x[0-9A-Fa-f]{6,8}\s*\)').hasMatch(src), isFalse);
  });

  test('status values use semantic roles, not error', () {
    // Pending = warning, active / approve = success; expired and rejected
    // are values (neutral), not errors (AGENTS.md F-01).
    expect(src, contains('TashilSemanticColors.of(context)'));
    expect(src, contains('warningContainer'));
    expect(src, contains('successContainer'));
    expect(src, isNot(contains('selectedColor:')));
  });
}
