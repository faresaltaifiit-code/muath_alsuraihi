import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_steady.dart';

import 'support/simulated_hand.dart';

double _apart(double a, double b) => ((a - b + 540) % 360 - 180).abs();

Direction _direction(Object? of) {
  final list = of! as List<double>;
  return (list[0], list[1], list[2]);
}

void main() {
  double? feel(FeltHeading felt, SimulatedHand hand) =>
      felt.read(_direction(hand.felt['rate']), _direction(hand.felt['up']), hand.time);

  /// The farthest that what the phone feels is from where it really points.
  double strays(void Function(SimulatedHand hand, double time) move, {double seconds = 60, double heading = 200}) {
    final hand = SimulatedHand()..heading = heading;
    move(hand, 0);
    hand.move();
    final felt = FeltHeading();
    final from = feel(felt, hand)! - hand.pointing;
    var worst = 0.0;
    for (var time = .02; time < seconds; time += .02) {
      move(hand, time);
      hand.move();
      worst = math.max(worst, _apart(feel(felt, hand)! - from, hand.pointing));
    }
    return worst;
  }

  test('a turn to the right is felt as one, at any tilt', () {
    for (final tilt in [0.0, 30.0, 60.0, 72.0, 85.0]) {
      final hand = SimulatedHand()..tilt = tilt;
      hand.move();
      final felt = FeltHeading(), from = feel(felt, hand)!;
      for (var i = 0; i < 100; i++) {
        hand.move(heading: .9);
        feel(felt, hand);
      }
      expect((felt.value! - from + 360) % 360, closeTo(90, .5), reason: 'tilt $tilt');
    }
  });

  test('no movement of the hand is taken for a turn', () {
    expect(strays((hand, t) => hand..tilt = 40..roll = 25 * math.sin(2 * t)), lessThan(1));
    expect(strays((hand, t) => hand.tilt = 45 + 45 * math.sin(t)), lessThan(1));
    // Walking, with everything moving at once.
    expect(
        strays((hand, t) => hand
          ..heading = 350 + 25 * math.sin(.7 * t)
          ..tilt = 40 + 20 * math.sin(1.3 * t)
          ..roll = 20 * math.sin(1.9 * t)),
        lessThan(1));
    // The figure of eight that calibrates a compass.
    expect(
        strays((hand, t) => hand
          ..heading = 60 * math.sin(1.5 * t)
          ..tilt = 45 + 35 * math.sin(3 * t)
          ..roll = 50 * math.sin(1.5 * t + 1), seconds: 20),
        lessThan(1));
  });

  test('held upright or face down, it says so', () {
    for (final (tilt, steep) in [(0.0, false), (50.0, false), (75.0, true), (100.0, true), (180.0, true)]) {
      final hand = SimulatedHand()..tilt = tilt;
      hand.move();
      final felt = FeltHeading();
      feel(felt, hand);
      expect(felt.steep, steep, reason: 'tilt $tilt');
    }
  });

  test('a broken reading changes nothing', () {
    final hand = SimulatedHand()..move();
    final felt = FeltHeading(), value = feel(felt, hand);
    expect(felt.read((double.nan, 0, 0), (0, 0, 1), 200), value);
    expect(felt.read((0, 0, 0), (0, 0, 0), 200), value);
    expect(felt.read((0, 0, 0), (0, 0, 1), double.nan), value);
  });

  test('walking past metal for two minutes, the direction stays right', () {
    for (var seed = 0; seed < 20; seed++) {
      final random = math.Random(seed);
      double some(double most) => (random.nextDouble() * 2 - 1) * most;
      // A gyroscope strays by a little of a degree each second.
      final hand = SimulatedHand()..stray = some(.05);
      final felt = FeltHeading(), steady = SteadyHeading();
      final start = random.nextDouble() * 360;
      var wrong = 0.0, until = 0.0, next = 8.0, worst = 0.0;
      for (var i = 0; i < 6000; i++) {
        final t = i * .02;
        hand
          ..heading = start + 60 * math.sin(.3 * t) + 10 * math.sin(1.7 * t)
          ..tilt = 35 + 15 * math.sin(1.1 * t)
          ..roll = 12 * math.sin(1.9 * t);
        hand.move();
        if (t > next) {
          wrong = (random.nextBool() ? 1 : -1) * (20 + random.nextDouble() * 140);
          until = t + 1 + random.nextDouble() * 2;
          next = until + 5 + random.nextDouble() * 10;
        }
        if (t > until) wrong = 0;
        steady.moved(feel(felt, hand)!);
        if (i % 3 == 0) {
          steady.follow((hand.pointing + wrong + some(4)) % 360, turn: felt.value!, at: hand.time, accuracy: 10);
        }
        steady.advance(.02);
        if (t > 3) worst = math.max(worst, _apart(steady.value!, hand.pointing));
      }
      expect(worst, lessThan(6), reason: 'hand $seed');
    }
  });
}
