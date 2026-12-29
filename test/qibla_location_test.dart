import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/simulated_hand.dart';

void main() {
  test('an uncertain position matters near Makkah, not far away', () {
    expect(qiblaDistance(24.7136, 46.6753) / 1000, closeTo(790, 15));
    expect(qiblaPositionError(24.7136, 46.6753, 10000), lessThan(1));
    expect(qiblaPositionError(21.4300, 39.8300, 10000), 180);
    expect(qiblaPositionError(21.5, 39.2, 10000), greaterThan(qiblaPositionLimit));
    expect(qiblaPositionError(21.5, 39.2, 50), lessThan(1));
    expect(qiblaPositionError(24.7136, 46.6753, double.nan), 180);
    expect(qiblaPositionError(24.7136, 46.6753, -1), 180);
  });

  void closedLocation(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    for (final name in ['flutter.baseflow.com/geolocator', 'flutter.baseflow.com/geolocator_android', 'flutter.baseflow.com/geolocator_apple']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => call.method == 'isLocationServiceEnabled' ? false : null);
    }
  }

  testWidgets('closed location uses the saved place and says so', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('الرياض'), findsOneWidget);
    compass.success({'ready': true, 'heading': 200.0, 'accuracy': 8.0});
    await tester.pump(); await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(QiblaCompass), findsOneWidget);
    expect(find.textContaining('اتجه يمينًا'), findsOneWidget);
    // A moment without a reading keeps the dial; a longer one asks for help.
    compass.success({'ready': false, 'accuracy': -1.0});
    await tester.pump(); await tester.pump(const Duration(seconds: 1));
    expect(find.byType(QiblaCompass), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(QiblaCompass), findsNothing);
    expect(find.textContaining('لا تصل قراءة من البوصلة'), findsOneWidget);
    compass.success({'ready': true, 'heading': 200.0, 'accuracy': 8.0});
    await tester.pump(); await tester.pump();
    expect(find.byType(QiblaCompass), findsOneWidget);
    // Coming back, frames are drawn before the compass starts again.
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(QiblaCompass), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    compass.success({'ready': true, 'heading': 200.0, 'accuracy': 8.0});
    await tester.pump(); await tester.pump();
    expect(find.byType(QiblaCompass), findsOneWidget);
    compass.error(code: 'heading_unavailable');
    await tester.pump(); await tester.pump();
    expect(find.text('لا توجد بوصلة في هذا الجهاز'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('beside metal the direction stays, and is not confirmed', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final north = qiblaBearing(24.7136, 46.6753);
    final hand = SimulatedHand();
    Future<void> read(double seconds, double wrong, {double turn = 0}) async {
      for (var i = 0; i < (seconds * 50).round(); i++) {
        hand.move(heading: turn / seconds * .02);
        compass.success(hand.felt);
        if (i % 5 == 0) compass.success(hand.compass(wrong: wrong));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    // What the phone feels says nothing before the first reading.
    hand.heading = north - 40;
    compass.success(hand.felt);
    await tester.pump();
    expect(find.byType(QiblaCompass), findsNothing);
    await read(5, 0);
    expect(find.text('اتجه يمينًا 40°'), findsOneWidget);
    await read(3, 100);
    expect(find.text('تقريبًا يمينًا 40°'), findsOneWidget);
    // The reader turns to the qibla with the compass still wrong: it is not confirmed.
    await read(1, 100, turn: 40);
    await read(1.5, -60);
    expect(find.text('اتجاه القبلة تقريبًا'), findsOneWidget);
    await read(4, 0);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in a car the compass is not taken at its word', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final hand = SimulatedHand()..heading = qiblaBearing(24.7136, 46.6753);
    Future<void> read(double seconds, double wrong, {required bool carried, double turn = 0}) async {
      for (var i = 0; i < (seconds * 50).round(); i++) {
        hand.move(heading: turn / seconds * .02);
        compass.success(hand.felt);
        if (i % 5 == 0) compass.success({...hand.compass(wrong: wrong), 'top': true, 'carried': carried});
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    // A phone that was never turned has shown nothing yet.
    await read(4, 0, carried: false);
    expect(find.text('لُفّ الهاتف يمينًا ويسارًا للتأكد'), findsOneWidget);
    await read(1.5, 0, carried: false, turn: 40);
    await read(1.5, 0, carried: false, turn: -40);
    await read(2, 0, carried: false);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
    // iOS now gives the direction of the road: the dial stays, but is not sure.
    await read(20, 90, carried: true);
    expect(find.text('اتجاه القبلة تقريبًا'), findsOneWidget);
    await read(3, 0, carried: false);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a compass lost for good is told of, though the own one stood then', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, events) { compass = events; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final hand = SimulatedHand();
    var step = 0;
    Future<void> hold(double seconds, {bool compassToo = false, bool metal = false}) async {
      for (var i = 0; i < seconds * 50; i++, step++) {
        final t = step * .02;
        hand..heading = 200 + 50 * math.sin(.8 * t)..tilt = 35 + 6 * math.sin(1.1 * t);
        hand.move();
        compass.success(hand.felt);
        // Metal that never stands still, so that no field can be learnt.
        if (i % 3 == 1) compass.success(hand.field(room: metal ? [90 * math.sin(3 * t), 90 * math.cos(2 * t), 60] : [0, 0, 0]));
        if (compassToo && i % 5 == 0) compass.success(hand.compass());
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
    final lost = find.text('حرّك الهاتف لمعايرة البوصلة');
    await hold(8, compassToo: true);
    expect(lost, findsNothing);
    // Android says so once.
    compass.success({'ready': false, 'accuracy': -1.0});
    await hold(20);
    expect(lost, findsNothing);
    await hold(66, metal: true);
    expect(lost, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone that stops feeling its turning goes on with the compass', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final hand = SimulatedHand()..heading = qiblaBearing(24.7136, 46.6753) - 40;
    for (var i = 0; i < 20; i++) {
      hand.move();
      compass.success(hand.felt);
      compass.success(hand.compass());
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('اتجه يمينًا 40°'), findsOneWidget);
    for (var i = 0; i < 100; i++) {
      hand.move(heading: i < 60 ? 20 / 60 : 0);
      compass.success(hand.compass());
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('اتجه يمينًا 20°'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a trembling compass keeps the page steady and confirms the direction', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final north = qiblaBearing(24.7136, 46.6753);
    final lines = <String>{};
    Future<void> hold(double away) async {
      for (var i = 0; i < 100; i++) {
        final tremor = const [3.0, -2.5, 1.0, -3.5, 2.0][i % 5];
        // The sensor doubts itself for a moment, then trusts itself again.
        final accuracy = const [8.0, 22.0, 18.0, 60.0][i % 4];
        compass.success({'ready': true, 'heading': (north - away + tremor) % 360, 'accuracy': i == 0 ? 8.0 : accuracy});
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.byType(QiblaCompass), findsOneWidget);
        if (i > 30) {
          lines.addAll(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data ?? '')
              .where((text) => text.contains('يمينًا') || text.contains('يسارًا') || text.contains('تقريبًا') || text.contains('باتجاه القبلة') || text.contains('ثبّت')));
        }
      }
    }
    await hold(40);
    expect(lines, hasLength(lessThanOrEqualTo(2)));
    expect(lines.every((line) => line.startsWith('اتجه يمينًا')), isTrue, reason: '$lines');
    lines.clear();
    await hold(0);
    expect(lines.last, 'أنت باتجاه القبلة');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two degrees to either side are the qibla, told by two strong vibrations', (tester) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض'});
    closedLocation(tester);
    late MockStreamHandlerEventSink compass;
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading'),
      MockStreamHandler.inline(onListen: (_, sink) { compass = sink; }),
    );
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    final north = qiblaBearing(24.7136, 46.6753);
    Future<void> hold(double away) async {
      for (var i = 0; i < 80; i++) {
        compass.success({'ready': true, 'heading': (north - away) % 360, 'accuracy': 8.0});
        await tester.pump(const Duration(milliseconds: 60));
      }
    }
    for (final side in [1, -1]) {
      felt.clear();
      await hold(40.0 * side);
      expect(find.text('أنت باتجاه القبلة'), findsNothing);
      await hold(4.4 * side);
      expect(find.text('أنت باتجاه القبلة'), findsNothing);
      expect(felt, isEmpty);
      await hold(2.0 * side);
      expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
      // Null is the full vibration, not one of the light touch haptics.
      expect(felt, [null, null]);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('closed location without a saved place asks for it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    closedLocation(tester);
    await tester.pumpWidget(const MaterialApp(home: QiblaScreen()));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('القبلة تحتاج موقعك'), findsOneWidget);
    expect(find.text('تفعيل الموقع'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
