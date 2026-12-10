import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/utils/arabic_clock.dart';

void main() {
  for (final direction in TextDirection.values) {
    for (final hour in [0, 5, 12, 17, 23]) {
      testWidgets('period stays visually left at $hour in $direction', (tester) async {
        final value = arabicClock(hour, 8);
        final period = hour < 12 ? 'ص' : 'م';
        final digit = hour % 12 == 0 ? '12' : '${hour % 12}';
        final painter = TextPainter(text: TextSpan(text: 'الوقت $value نهاية', style: const TextStyle(fontSize: 20)), textDirection: direction)..layout();
        final text = 'الوقت $value نهاية';
        final p = text.indexOf(period);
        final d = text.indexOf(digit, p);
        final periodBox = painter.getBoxesForSelection(TextSelection(baseOffset: p, extentOffset: p + 1)).single;
        final digitBox = painter.getBoxesForSelection(TextSelection(baseOffset: d, extentOffset: d + digit.length)).first;
        expect(periodBox.left, lessThan(digitBox.left));
      });
    }
  }
}
