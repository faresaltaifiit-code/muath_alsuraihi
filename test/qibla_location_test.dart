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
    compass.error(code: 'heading_unavailable');
    await tester.pump(); await tester.pump();
    expect(find.text('لا توجد بوصلة في هذا الجهاز'), findsOneWidget);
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
