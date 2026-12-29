import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/magnetic_declination.dart';
import 'package:muath_alsuraihi/features/qibla/own_compass.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_sense.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_steady.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/simulated_hand.dart';

double _apart(double a, double b) => ((a - b + 540) % 360 - 180).abs();

Direction _direction(Object? of) {
  final list = of! as List<double>;
  return (list[0], list[1], list[2]);
}

const _earth = (declination: 0.0, level: 32.0, down: 28.0);

/// One who looks for the qibla: holds the phone, turns by [turn] and holds it.
void _finds(SimulatedHand hand, double t, {double turn = 100}) => hand
  ..heading = 100 + turn * (.5 - .5 * math.cos(math.pi * ((t - 1.5) / 3).clamp(0, 1))) + 2 * math.sin(1.7 * t)
  ..tilt = 35 + 4 * math.sin(1.1 * t)
  ..roll = 3 * math.sin(.8 * t);

/// How far a compass is bent by a magnet the phone [carries].
double _bent(SimulatedHand hand, List<double> carries) {
  final field = _direction(hand.field(carries: carries)['field']), pose = hand.pose;
  final east = pose[0][0] * field.$1 + pose[0][1] * field.$2 + pose[0][2] * field.$3;
  final north = pose[1][0] * field.$1 + pose[1][1] * field.$2 + pose[1][2] * field.$3;
  return -math.atan2(east, north) * 180 / math.pi;
}

void main() {
  test('the field of the earth has its strength', () {
    // The official test values of the model: 6523 along the ground, 54792 down.
    final north = earthField(80, 0, DateTime.utc(2025));
    expect(north.level, closeTo(6.523, .02));
    expect(north.down, closeTo(54.79, .02));
    final riyadh = earthField(24.7, 46.7, DateTime.utc(2027));
    expect(riyadh.level, inInclusiveRange(32, 36));
    expect(riyadh.down, inInclusiveRange(26, 31));
  });

  test('a turn tells the earth from any magnet the phone carries', () {
    for (var seed = 0; seed < 24; seed++) {
      final random = math.Random(seed);
      double some(double most) => (random.nextDouble() * 2 - 1) * most;
      final size = const [0.0, 30.0, 100.0, 400.0][seed % 4];
      final carries = [some(size), some(size), some(size)];
      final hand = SimulatedHand()..stray = some(.05);
      final felt = FeltHeading(), own = OwnCompass();
      for (var i = 0; i < 400; i++) {
        _finds(hand, i * .02, turn: seed.isEven ? 90 : -90);
        hand.move();
        felt.read(_direction(hand.felt['rate']), _direction(hand.felt['up']), hand.time);
        final read = _direction(hand.field(carries: carries)['field']);
        if (i.isOdd) own.read((read.$1 + some(1.2), read.$2 + some(1.2), read.$3 + some(1.2)), felt.frame!, hand.time);
        // Before the turn nobody can tell, and it says so.
        if (i == 60) expect(own.accuracy, greaterThan(25), reason: 'hand $seed');
      }
      expect(own.accuracy, lessThan(12), reason: 'hand $seed');
      expect(_apart(felt.value! - own.north, hand.pointing), lessThan(4), reason: 'hand $seed, magnet $carries');
      expect(own.strangeness(_earth), lessThan(.1), reason: 'hand $seed');
    }
  });

  ({double wrongUntil, double worst, double sureAndWrong, double sureFrom, double hidden, double metal}) open(
    void Function(SimulatedHand hand, double time) move, {
    double Function(double time, SimulatedHand hand)? wrong,
    double accuracy = 8,
    List<double> carries = const [0, 0, 0],
    List<double> Function(double time)? room,
    bool iphone = false,
    bool bare = true,
    double seconds = 25,
  }) {
    final random = math.Random(1);
    double some(double most) => (random.nextDouble() * 2 - 1) * most;
    final hand = SimulatedHand();
    move(hand, 0);
    hand.move();
    final sense = QiblaSense()..place(_earth);
    var until = 0.0, worst = 0.0, sure = 0.0, from = -1.0, hidden = 0.0, metal = 0.0;
    for (var i = 0; i < seconds * 50; i++) {
      final t = i * .02;
      move(hand, t);
      hand.move();
      sense.turned(_direction(hand.felt['rate']), _direction(hand.felt['up']), hand.time);
      if (bare && i % 3 == 1) {
        final read = _direction(hand.field(carries: carries, room: room?.call(t) ?? const [0, 0, 0])['field']);
        sense.magnet((read.$1 + some(1), read.$2 + some(1), read.$3 + some(1)));
      }
      if (i % 3 == 0) {
        final said = (iphone ? hand.top : hand.pointing) + (wrong?.call(t, hand) ?? 0) + some(3);
        sense.compass((said + 360) % 360, accuracy: accuracy, level: qiblaLevel(accuracy), fromTop: iphone);
      }
      sense.steady.advance(.02);
      final value = sense.steady.value, level = sense.level;
      if (value == null || level == null || level > 2) {
        hidden += .02;
        continue;
      }
      if (sense.metal) metal += .02;
      final off = _apart(value, hand.pointing), can = level <= 1 && sense.steady.settled && sense.proven;
      worst = math.max(worst, off);
      if (off > 12) {
        until = t;
        if (can) sure += .02;
      } else if (can && from < 0) {
        from = t;
      }
    }
    return (wrongUntil: until, worst: worst, sureAndWrong: sure, sureFrom: from, hidden: hidden, metal: metal);
  }

  test('a compass that is right is sure after a small turn, and only then', () {
    for (final bare in [true, false]) {
      final found = open(_finds, bare: bare);
      expect(found.worst, lessThan(6));
      expect(found.sureFrom, inInclusiveRange(1.5, 4.5));
      expect(found.metal, 0);
      // Held still, it may be right, but nothing shows it.
      final still = open((hand, t) => _finds(hand, t, turn: 0), bare: bare);
      expect(still.worst, lessThan(6));
      expect(still.sureFrom, -1);
    }
  });

  test('a compass that starts wrong, or stays wrong, is put right by the turn', () {
    for (final wrong in <double Function(double)>[
      (t) => 150 * math.exp(-t / 4),
      (t) => t < 6 ? 150 : 0,
      (_) => 150,
      (_) => 180,
      (_) => -60,
    ]) {
      final found = open(_finds, wrong: (t, _) => wrong(t));
      expect(found.wrongUntil, lessThan(4.5));
      expect(found.sureAndWrong, 0);
      expect(found.sureFrom, inInclusiveRange(1.5, 6));
    }
  });

  test('a case with a magnet is found out, however strong', () {
    for (final size in [15.0, 30.0, 60.0, 200.0]) {
      final carries = [size * .3, -size * .9, size * .3];
      final found = open(_finds, carries: carries, wrong: (_, hand) => _bent(hand, carries));
      expect(found.wrongUntil, lessThan(4.5), reason: 'magnet $size');
      expect(found.sureAndWrong, 0, reason: 'magnet $size');
      // Without the bare sensor it is at least never sure while it is wrong.
      expect(open(_finds, carries: carries, wrong: (_, hand) => _bent(hand, carries), bare: false).sureAndWrong, 0);
    }
  });

  test('metal that passes does not move a direction that is known', () {
    final found = open(_finds,
        room: (t) => t > 10 && t < 14 ? [40, -20, 10] : [0, 0, 0], wrong: (t, _) => t > 10 && t < 14 ? 73 : 0);
    expect(found.worst, lessThan(6));
  });

  test('beside much metal it is told, and not sure', () {
    final found = open(_finds, room: (_) => [50, 20, 20], wrong: (_, _) => 40);
    expect(found.metal, greaterThan(15));
    expect(found.sureAndWrong, 0);
    expect(found.sureFrom, -1);
    // Away from it, the direction comes right at once.
    final left = open(_finds, room: (t) => t < 10 ? [50, 20, 20] : [0, 0, 0], wrong: (t, _) => t < 10 ? 40 : 0);
    expect(left.wrongUntil, lessThan(12));
    expect(left.sureAndWrong, 0);
  });

  test('a phone that stops feeling its turning leaves the metal behind', () {
    final hand = SimulatedHand(), sense = QiblaSense()..place(_earth);
    for (var i = 0; i < 500; i++) {
      _finds(hand, i * .02);
      hand.move();
      sense.turned(_direction(hand.felt['rate']), _direction(hand.felt['up']), hand.time);
      sense.magnet(_direction(hand.field(room: [60, 20, 20])['field']));
      if (i % 5 == 0) sense.compass(hand.pointing, accuracy: 8, level: 0);
    }
    expect(sense.metal, isTrue);
    expect(sense.level, 2);
    for (var i = 0; i < 25; i++) {
      sense.compass(hand.pointing, accuracy: 8, level: 0);
    }
    expect(sense.metal, isFalse);
    expect(sense.level, 0);
  });

  test('metal passed for a moment is not told of', () {
    expect(open(_finds, room: (t) => t > 2 && t < 2.6 ? [60, 20, 20] : [0, 0, 0]).metal, 0);
  });

  test('an iPhone held upright or leaning back never points the other way', () {
    for (final tilt in [60.0, 80.0, 90.0, 98.0, 110.0, 130.0]) {
      for (final bare in [true, false]) {
        final found = open((hand, t) {
          _finds(hand, t);
          hand.tilt = tilt;
        }, iphone: true, bare: bare);
        expect(found.worst, lessThan(8), reason: 'tilt $tilt');
      }
    }
    final lowered = open((hand, t) {
      _finds(hand, t, turn: 40);
      hand.tilt = t < 5 ? 98 : math.max(40, 98 - 60 * (t - 5));
    }, iphone: true, bare: false);
    expect(lowered.worst, lessThan(8));
    expect(lowered.hidden, lessThan(6.5));
  });

  testWidgets('the page asks for a turn, tells of metal, and confirms what is known', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    final messenger = tester.binding.defaultBinaryMessenger;
    for (final name in ['flutter.baseflow.com/geolocator', 'flutter.baseflow.com/geolocator_android', 'flutter.baseflow.com/geolocator_apple']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => call.method == 'isLocationServiceEnabled' ? false : null);
    }
    late MockStreamHandlerEventSink compass;
    messenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final qibla = qiblaBearing(24.7136, 46.6753);
    final hand = SimulatedHand();
    Future<void> hold(double seconds, double Function(double t) heading, {double wrong = 0, List<double> room = const [0, 0, 0], bool silent = false}) async {
      for (var i = 0; i < seconds * 50; i++) {
        final t = i * .02;
        hand..heading = heading(t)..tilt = 35 + 4 * math.sin(1.1 * t);
        hand.move();
        compass.success(hand.felt);
        if (i % 3 == 1) compass.success(hand.field(room: room));
        if (i % 5 == 0) compass.success(silent ? {'ready': false, 'accuracy': -1.0} : hand.compass(wrong: wrong));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    // The compass says that the reader faces the qibla, and is wrong by 90.
    await hold(3, (_) => qibla - 90, wrong: 90);
    expect(find.text('لُفّ الهاتف يمينًا ويسارًا للتأكد'), findsOneWidget);
    expect(find.text('متوسطة'), findsOneWidget);
    // The turn shows where the qibla really is.
    await hold(3, (t) => qibla - 90 + 30 * t, wrong: 90);
    await hold(3, (_) => qibla, wrong: 90);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
    expect(find.text('جيدة'), findsOneWidget);
    // It stays though the compass of the phone falls silent for long.
    await hold(6, (_) => qibla, silent: true);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);

    // Opened anew beside much metal.
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    await hold(6, (t) => qibla - 90 + 20 * t, wrong: 40, room: const [60, 20, 20]);
    await hold(4, (_) => qibla - 40, wrong: 40, room: const [60, 20, 20]);
    expect(find.textContaining('يوجد حديد أو مغناطيس قريب'), findsOneWidget);
    expect(find.text('أنت باتجاه القبلة'), findsNothing);
    expect(find.text('ضعيفة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
