import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_steady.dart';

double _apart(double a, double b) => ((a - b + 540) % 360 - 180).abs();

void main() {
  /// Feeds a reading every 60 ms and draws 60 frames a second.
  List<double> run(SteadyHeading steady, double seconds, double Function(double) sensor) {
    final shown = <double>[];
    var next = 0.0;
    for (var time = 0.0; time < seconds; time += 1 / 60) {
      if (time >= next) {
        steady.read(sensor(time) % 360);
        next += .06;
      }
      steady.advance(1 / 60);
      shown.add(steady.value!);
    }
    return shown;
  }

  test('a still phone with a trembling sensor shows a still compass', () {
    final random = math.Random(7);
    // Across north, where 359 and 1 are two degrees apart.
    final raw = <double>[];
    final shown = run(SteadyHeading()..read(0), 20, (_) {
      final noise = random.nextDouble() * 8 - 4;
      raw.add(noise.abs());
      return noise;
    }).skip(60).toList();
    expect(raw.reduce(math.max), greaterThan(3.5));
    expect(shown.map((v) => _apart(v, 0)).reduce(math.max), lessThan(1.5));
    var step = 0.0;
    for (var i = 1; i < shown.length; i++) {
      step = math.max(step, _apart(shown[i], shown[i - 1]));
    }
    expect(step, lessThan(.25));
  });

  test('a real turn is followed closely and ends on the right direction', () {
    final steady = SteadyHeading()..read(300);
    final shown = run(steady, 1, (time) => 300 + 90 * time);
    expect(_apart(shown.last, 30), lessThan(18));
    final rest = run(steady, 1, (_) => 30);
    expect(_apart(rest.last, 30), lessThan(1.5));
    expect(_apart(run(steady, 2, (_) => 30).last, 30), lessThan(.3));
  });

  test('one false reading is ignored, a lasting one is not', () {
    final steady = SteadyHeading()..read(100);
    final shown = run(steady, 2, (time) => time > 1 && time < 1.07 ? 190 : 100);
    expect(shown.map((v) => _apart(v, 100)).reduce(math.max), lessThan(.5));
    // Android is silent while nothing changes: one reading may be all there is.
    steady.read(190);
    for (var i = 0; i < 180; i++) {
      steady.advance(1 / 60);
    }
    expect(_apart(steady.value!, 190), lessThan(.5));
    for (var i = 0; i < 300; i++) {
      steady.advance(1 / 60);
    }
    expect(steady.advance(1 / 60), isFalse);
  });

  testWidgets('a level changes only when it lasts', (tester) async {
    var changes = 0;
    final level = SteadyLevel(() => changes++);
    level.read(1);
    for (var i = 0; i < 40; i++) {
      level.read(i.isEven ? 2 : 1);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect((level.value, changes), (1, 0));
    // Two worse levels in turn are still worse.
    for (var i = 0; i < 21; i++) {
      level.read(i.isEven ? 2 : 3);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(level.value, greaterThan(1));
    expect(changes, 1);
    level.read(0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(level.value, 0);
    level.reset();
  });
}
