import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';

void main() {
  testWidgets('stable alignment vibrates once and rearms only after five degrees', (tester) async {
    var count = 0;
    final gate = QiblaAlignmentGate(() => count++);
    gate.update(2, 5); await tester.pump(const Duration(milliseconds: 500));
    gate.update(5.1, 5); await tester.pump(const Duration(seconds: 2)); expect(count, 0);
    gate.update(4, 5); await tester.pump(const Duration(seconds: 2)); expect(count, 0);
    gate.update(2, 25); await tester.pump(const Duration(seconds: 2)); expect(count, 0);
    gate.update(0, 15); await tester.pump(const Duration(seconds: 1)); expect(count, 1);
    gate.update(4, 5); gate.update(2, 5); await tester.pump(const Duration(seconds: 1)); expect(count, 1);
    gate.update(5.1, 5); gate.update(2, 5); await tester.pump(const Duration(seconds: 1)); expect(count, 2);
    // A slight tremor does not start the wait again.
    gate.update(6, 5); gate.update(2, 5); await tester.pump(const Duration(milliseconds: 600));
    gate.update(4, 5); await tester.pump(const Duration(milliseconds: 500)); expect(count, 3);
    gate.dispose();
  });
  for (final brightness in Brightness.values) {
    testWidgets('compass uses actual relative direction in $brightness', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness), home: const Scaffold(body: SizedBox(width: 300, height: 300, child: QiblaCompass(heading: 28, relative: 32, aligned: false)))));
      expect(find.bySemanticsLabel('اتجه يمينًا 32 درجة'), findsOneWidget);
      await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness), home: const Scaffold(body: SizedBox(width: 300, height: 300, child: QiblaCompass(heading: 60, relative: 0, aligned: true)))));
      expect(find.bySemanticsLabel('أنت باتجاه القبلة'), findsOneWidget);
      semantics.dispose();
    });
  }
  test('great-circle direction and relative heading wrap correctly', () {
    expect(qiblaBearing(24.7136, 46.6753), closeTo(243, 2));
    expect(qiblaBearing(51.5074, -0.1278), closeTo(119, 2));
    expect(qiblaRelativeAngle(2, 358), closeTo(4, 0.001));
    expect(qiblaRelativeAngle(358, 2), closeTo(-4, 0.001));
    expect(() => qiblaBearing(91, 0), throwsArgumentError);
    expect(() => qiblaBearing(21.422487, 39.826206), throwsStateError);
  });
}
