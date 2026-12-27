import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    var time = 0.0;
    Future<void> read(double seconds, double heading, double turn) async {
      for (final end = time + seconds; time < end; time += .1) {
        compass.success({'turn': turn});
        compass.success({'ready': true, 'heading': heading % 360, 'accuracy': 8.0, 'turn': turn, 'time': time, 'steep': false});
        await tester.pump(); await tester.pump(const Duration(milliseconds: 100));
      }
    }
    // A turn that comes before the first reading says nothing yet.
    compass.success({'turn': 0.0});
    await tester.pump();
    expect(find.byType(QiblaCompass), findsNothing);
    await read(5, north - 40, 0);
    expect(find.text('اتجه يمينًا 40°'), findsOneWidget);
    await read(2.7, north + 60, 0);
    expect(find.text('تقريبًا يمينًا 40°'), findsOneWidget);
    // He turns to the qibla with the compass still wrong: it is not confirmed.
    await read(2, north - 60, 40);
    expect(find.text('اتجاه القبلة تقريبًا'), findsOneWidget);
    await read(2, north, 40);
    expect(find.text('أنت باتجاه القبلة'), findsOneWidget);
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
    expect(find.textContaining('فعّل خدمات الموقع'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
