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

  group('where the phone feels its own turning', () {
    late SteadyHeading steady;
    late double time;
    setUp(() {
      steady = SteadyHeading();
      time = 0;
    });

    /// [turn] is where the phone really points, [compass] what is read there.
    /// The phone counts its turning from another place than north.
    List<double> hold(
      double seconds, {
      required double Function(double) turn,
      double Function(double)? compass,
      double accuracy = 10,
      bool unsure = false,
    }) {
      final shown = <double>[], start = time;
      while (time - start < seconds) {
        final now = time - start, felt = turn(now) - 77;
        steady.moved(felt);
        if ((time * 60).round() % 4 == 0) {
          steady.follow(
            (compass ?? turn)(now) % 360,
            turn: felt,
            at: time,
            accuracy: accuracy,
            unsure: unsure,
          );
        }
        steady.advance(1 / 60);
        shown.add(steady.value!);
        time += 1 / 60;
      }
      return shown;
    }

    double farthest(List<double> shown, double from) =>
        shown.map((v) => _apart(v, from)).reduce(math.max);

    test('metal that swings the compass does not swing the dial', () {
      hold(5, turn: (_) => 100);
      // To one side and another, each for a second or two.
      final shown = [
        ...hold(2, turn: (_) => 100, compass: (_) => 190),
        ...hold(1, turn: (_) => 100, compass: (_) => 20),
        ...hold(2, turn: (_) => 100, compass: (_) => 280),
      ];
      expect(farthest(shown, 100), lessThan(1));
      expect(steady.doubted, isTrue);
      hold(1, turn: (_) => 100);
      expect(steady.doubted, isFalse);
    });

    test('a turn is followed while the compass is lost', () {
      hold(5, turn: (_) => 350);
      hold(1, turn: (t) => 350 + 90 * t, compass: (t) => 40 + 200 * t);
      expect(farthest(hold(1, turn: (_) => 80, compass: (_) => 200).skip(30).toList(), 80), lessThan(1));
    });

    test('a compass that insists is believed, and the dial glides there', () {
      // It was opened beside metal.
      hold(5, turn: (_) => 100, compass: (_) => 160);
      final shown = hold(8, turn: (_) => 100);
      expect(_apart(shown.last, 100), lessThan(1));
      var step = 0.0;
      for (var i = 1; i < shown.length; i++) {
        step = math.max(step, _apart(shown[i], shown[i - 1]));
      }
      expect(step, lessThan(2.5));
    });

    test('what held for long is not given up in a moment', () {
      hold(20, turn: (t) => 100 + 20 * math.sin(t * math.pi / 10));
      expect(steady.proven, isTrue);
      expect(farthest(hold(9, turn: (_) => 100, compass: (_) => 160), 100), lessThan(1));
      expect(_apart(hold(4, turn: (_) => 100, compass: (_) => 160).last, 160), lessThan(2));
    });

    test('what no turn has shown to be right is given up sooner', () {
      hold(20, turn: (_) => 100);
      expect(steady.proven, isFalse);
      expect(_apart(hold(6, turn: (_) => 100, compass: (_) => 160).last, 160), lessThan(2));
    });

    test('north that is known is taken at once, and no compass changes it', () {
      hold(5, turn: (_) => 100, compass: (_) => 250);
      steady.know(77, turn: 23, at: time);
      final shown = hold(30, turn: (_) => 100, compass: (_) => 250);
      expect(_apart(shown.last, 100), lessThan(1));
      expect(farthest(shown.skip(180).toList(), 100), lessThan(1));
      var step = 0.0;
      for (var i = 1; i < shown.length; i++) {
        step = math.max(step, _apart(shown[i], shown[i - 1]));
      }
      expect(step, lessThan(6));
      expect(steady.proven, isTrue);
      expect(steady.doubted, isFalse);
    });

    test('a worse compass has to insist for longer', () {
      hold(5, turn: (_) => 100);
      expect(farthest(hold(10, turn: (_) => 100, compass: (_) => 160, accuracy: 40), 100), lessThan(1));
      expect(_apart(hold(6, turn: (_) => 100, compass: (_) => 160, accuracy: 40).last, 160), lessThan(2));
    });

    test('a clearly better compass is believed sooner', () {
      // Beside metal the phone itself says that it is less sure.
      hold(8, turn: (_) => 100, compass: (_) => 160, accuracy: 45);
      expect(_apart(hold(4.5, turn: (_) => 100).last, 100), lessThan(1));
    });

    test('it is settled only while the compass agrees', () {
      hold(.5, turn: (_) => 100);
      expect(steady.settled, isFalse);
      hold(2, turn: (_) => 100);
      expect(steady.settled, isTrue);
      hold(.2, turn: (_) => 100, compass: (_) => 160);
      expect(steady.settled, isFalse);
    });

    test('a compass that cannot be asked for two minutes leaves a doubt', () {
      hold(5, turn: (_) => 100);
      hold(110, turn: (_) => 100, unsure: true);
      expect(steady.doubted, isFalse);
      hold(12, turn: (_) => 100, unsure: true);
      expect(steady.doubted, isTrue);
      hold(1, turn: (_) => 100);
      expect(steady.doubted, isFalse);
    });

    test('raised upright, a reversed compass is not asked', () {
      hold(3, turn: (_) => 100);
      expect(farthest(hold(10, turn: (_) => 100, compass: (_) => 280, unsure: true), 100), lessThan(1));
      expect(steady.doubted, isFalse);
    });

    test('opened upright, it is put right once the phone lies flat', () {
      hold(3, turn: (_) => 100, compass: (_) => 280, unsure: true);
      expect(_apart(hold(4, turn: (_) => 100).last, 100), lessThan(1));
    });

    test('a small error of the first moment fades away', () {
      final random = math.Random(3);
      double noisy(double _) => 100 + random.nextDouble() * 10 - 5;
      steady.follow(109, turn: 23, at: 0, accuracy: 10);
      final shown = hold(20, turn: (_) => 100, compass: noisy);
      expect(farthest(shown.skip(240).toList(), 100), lessThan(1.5));
      hold(5, turn: (_) => 100);
      expect(steady.waiting, isFalse);
    });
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
