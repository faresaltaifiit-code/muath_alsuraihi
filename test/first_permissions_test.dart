import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/first_permissions.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

const _denied = 0, _deniedForever = 1;

void main() {
  setUpAll(loadAppFonts);
  late List<String> calls;
  late int permission;

  setUp(() {
    calls = [];
    permission = _denied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'checkPermission' || 'requestPermission' => permission,
          'isLocationServiceEnabled' => false,
          _ => null,
        };
      },
    );
  });

  Future<void> show(WidgetTester tester, {Map<String, Object> saved = const {}, bool location = true,
      bool notifications = true, Size size = const Size(390, 844), ThemeData? theme}) async {
    SharedPreferences.setMockInitialValues(saved);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final prayers = PrayerTimesProvider();
    await prayers.load();
    addTearDown(prayers.dispose);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      theme: theme ?? AppTheme.light,
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Scaffold(body: Text('الرئيسية')),
    ));
    askFirstPermissions(key.currentState!, prayers, after: Future<void>.value(), location: location, notifications: notifications);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(320, 568), Size(375, 667), Size(390, 844), Size(844, 390)]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      testWidgets('a new user is told why, then asked, on $size ${theme.brightness}', (tester) async {
        await show(tester, size: size, theme: theme);
        expect(find.text('خطوة أخيرة'), findsOneWidget);
        expect(find.text('الموقع'), findsOneWidget);
        expect(find.text('الإشعارات'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // One button only, and nothing is asked before it is pressed.
        expect(find.byType(OutlinedButton), findsNothing);
        expect(calls, isNot(contains('requestPermission')));
        // It always leads on to the questions of the phone.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('خطوة أخيرة'), findsOneWidget);
        await tester.ensureVisible(find.text('متابعة'));
        await tester.tap(find.text('متابعة'));
        await tester.pumpAndSettle();
        expect(find.text('خطوة أخيرة'), findsNothing);
        expect(calls.where((call) => call == 'requestPermission'), hasLength(1));
        // Refused: the place is not looked for.
        expect(calls, isNot(contains('getCurrentPosition')));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a permission given leads to the place', (tester) async {
    await show(tester, notifications: false);
    expect(find.text('الإشعارات'), findsNothing);
    permission = 2;
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(calls, contains('isLocationServiceEnabled'));
  });

  testWidgets('only what is missing is named', (tester) async {
    await show(tester, saved: {'prayer_latitude': 24.7, 'prayer_longitude': 46.7});
    expect(find.text('الموقع'), findsNothing);
    expect(find.text('الإشعارات'), findsOneWidget);
  });

  testWidgets('a refused place is not brought up again', (tester) async {
    permission = _deniedForever;
    await show(tester, notifications: false);
    expect(find.text('خطوة أخيرة'), findsNothing);
  });

  for (final (name, saved, asked) in [
    ('who has both', <String, Object>{'prayer_latitude': 24.7, 'prayer_longitude': 46.7, 'prayer_alerts_enabled': true}, false),
    ('who turned the alerts off before', <String, Object>{'prayer_latitude': 24.7, 'prayer_longitude': 46.7, 'prayer_alerts_enabled': false}, false),
    ('who answered on the page of the choices', <String, Object>{}, true),
  ]) {
    testWidgets('nothing is shown to one $name', (tester) async {
      await show(tester, saved: saved, location: !asked, notifications: !asked);
      expect(find.text('خطوة أخيرة'), findsNothing);
      expect(calls, isNot(contains('requestPermission')));
    });
  }
}
