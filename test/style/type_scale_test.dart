// Guards the type scale documented in lib/config/design_tokens.dart: no text
// smaller than 11, and whole sizes only (half sizes had multiplied to 31
// different sizes, blurring the hierarchy).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

  // Every number literal in a `fontSize:` expression (up to the comma).
  Iterable<({String where, double size})> fontSizes() sync* {
    final expr = RegExp(r'fontSize:([^,)\n]*)');
    final number = RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)(?![\w.])');
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final m in expr.allMatches(lines[i])) {
          for (final n in number.allMatches(m.group(1)!)) {
            final value = double.parse(n.group(1)!);
            // Multipliers such as `size * 0.4` are not sizes.
            if (value < 1) continue;
            yield (where: '${file.path}:${i + 1}', size: value);
          }
        }
      }
    }
  }

  test('no text is smaller than 11', () {
    final tooSmall = [
      for (final s in fontSizes())
        if (s.size < 11) '${s.where} (${s.size})',
    ];
    expect(tooSmall, isEmpty, reason: 'Below the 11px minimum');
  });

  test('font sizes are whole numbers', () {
    final fractional = [
      for (final s in fontSizes())
        if (s.size != s.size.roundToDouble()) '${s.where} (${s.size})',
    ];
    expect(fractional, isEmpty, reason: 'Use a whole size from the scale');
  });
}
