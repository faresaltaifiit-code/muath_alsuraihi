import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/place_needed.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_times_screen.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';
import 'package:muath_alsuraihi/widgets/text_size_choice.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The phone, as the location plugin tells of it.
class _Phone {
  bool service = true;

  /// 0 refused for now, 1 refused for good, 2 allowed in use.
  int permission = 0, answer = 2;
  Duration thinking = Duration.zero;
  final calls = <String>[];

  void install(WidgetTester tester) {
    for (final name in ['', '_android', '_apple']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('flutter.baseflow.com/geolocator$name'), (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'isLocationServiceEnabled': return service;
          case 'checkPermission': return permission;
          case 'requestPermission':
            // The time that a person takes, on the real clock.
            sleep(thinking);
            return permission = answer;
          case 'openAppSettings' || 'openLocationSettings': return true;
          case 'getCurrentPosition' || 'getLastKnownPosition':
            return {'latitude': 24.7136, 'longitude': 46.6753, 'accuracy': 10.0,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
              'altitude': 0.0, 'altitude_accuracy': 0.0, 'heading': 0.0,
              'heading_accuracy': 0.0, 'speed': 0.0, 'speed_accuracy': 0.0};
        }
        return null;
      });
    }
  }
}

void main() {
  late PrayerTimesProvider prayers;

  Future<_Phone> open(WidgetTester tester, Widget page,
      {void Function(_Phone)? on, TextSize size = TextSize.normal, Size screen = const Size(393, 852)}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = screen;
    addTearDown(tester.view.reset);
    final it = _Phone();
    on?.call(it);
    it.install(tester);
    prayers = PrayerTimesProvider(clock: () => DateTime(2026, 12, 27, 16, 12));
    addTearDown(prayers.dispose);
    await prayers.load();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: prayers,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AppTextSize(size: size, child: page),
        ),
      ),
    ));
    await _settle(tester);
    return it;
  }

  testWidgets('the prayer page says what it needs, and the button brings the times', (tester) async {
    final phone = await open(tester, const PrayerTimesScreen());
    expect(find.byType(PrayerPlaceNeeded), findsOneWidget);
    expect(find.text('اختر مدينتك'), findsOneWidget);
    expect(find.text(PrayerTimesProvider.noLocationMessage), findsNothing);
    expect(find.text('غدًا'), findsNothing);
    expect(find.text('--:--:--'), findsNothing);
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(phone.calls, contains('requestPermission'));
    expect(prayers.hasLocation, isTrue);
    expect(find.byType(PrayerPlaceNeeded), findsNothing);
    expect(find.text('غدًا'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home has the same button instead of dashes', (tester) async {
    await open(tester, const Scaffold(body: SizedBox(height: 420, child: PrayerTimesHomeStrip())));
    expect(find.text('المواقيت تحتاج موقعك'), findsOneWidget);
    expect(find.text('--:--:--'), findsNothing);
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(prayers.hasLocation, isTrue);
    expect(find.text('تفعيل الموقع'), findsNothing);
    expect(find.byType(PrayerTimesScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a location that is off opens the settings of the phone', (tester) async {
    final phone = await open(tester, const PrayerTimesScreen(), on: (it) => it.service = false);
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(phone.calls, contains('openLocationSettings'));
    expect(phone.calls, isNot(contains('requestPermission')));
    expect(prayers.hasLocation, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refusal of before leads to the settings of the app', (tester) async {
    final phone = await open(tester, const PrayerTimesScreen(), on: (it) => it.permission = 1);
    await tester.tap(find.text('افتح الإعدادات'));
    await _settle(tester);
    expect(phone.calls, contains('openAppSettings'));
    // Allowed there: the app finds the place by itself on the way back.
    phone.permission = 2;
    unawaited(prayers.refreshAuthorizedLocation());
    await _settle(tester);
    expect(prayers.hasLocation, isTrue);
    expect(find.byType(PrayerPlaceNeeded), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Android tells of an old refusal only when asked', (tester) async {
    final phone = await open(tester, const PrayerTimesScreen(), on: (it) => it.answer = 1);
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(phone.calls, contains('openAppSettings'));
    expect(find.text('افتح الإعدادات'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('whoever has just said no is not sent to the settings', (tester) async {
    final phone = await open(tester, const PrayerTimesScreen(), on: (it) => it
      ..answer = 1
      ..thinking = const Duration(milliseconds: 700));
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(phone.calls, contains('requestPermission'));
    expect(phone.calls, isNot(contains('openAppSettings')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the qibla has the button too, and serves the prayer times', (tester) async {
    final phone = await open(tester, const QiblaScreen(), on: (it) => it
      ..service = false
      ..permission = 2);
    expect(find.text('القبلة تحتاج موقعك'), findsOneWidget);
    await tester.tap(find.text('تفعيل الموقع'));
    await _settle(tester);
    expect(phone.calls, contains('openLocationSettings'));
    phone.service = true;
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
      AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _settle(tester);
    expect(find.text('القبلة تحتاج موقعك'), findsNothing);
    expect(find.text('اتجاه القبلة من موقعك الحالي'), findsOneWidget);
    expect(prayers.hasLocation, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  for (final size in TextSize.values) {
    testWidgets('the messages fit the smallest phone in ${size.name} text', (tester) async {
      for (final page in const [PrayerTimesScreen(), QiblaScreen()]) {
        await open(tester, page, size: size, screen: const Size(320, 568), on: (it) => it
          ..permission = 1);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('افتح الإعدادات'));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
