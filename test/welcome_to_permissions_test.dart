import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/first_permissions.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/welcome_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

/// A phone needs longer than one frame to save.
class _SlowToSave extends SettingsProvider {
  @override
  Future<void> completeWelcome() async {
    await super.completeWelcome();
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => switch (call.method) {
        'checkPermission' || 'requestPermission' => 0,
        'isLocationServiceEnabled' => true,
        _ => null,
      },
    );
  });

  testWidgets('whoever hurries through the welcome pages is still asked', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final settings = _SlowToSave(), prayers = PrayerTimesProvider();
    await settings.load();
    await prayers.load();
    addTearDown(settings.dispose);
    addTearDown(prayers.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider.value(value: prayers),
        ChangeNotifierProvider<PlayerProvider>(create: (_) => PlayerProvider.forTesting(
            handler: BaseAudioHandler(), surah: kAdhkarAudio.first, position: Duration.zero)),
      ],
      // The app itself puts Home in the place of the welcome pages, as here.
      child: Consumer<SettingsProvider>(builder: (_, settings, __) => MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: settings.hasSeenWelcome ? const Scaffold(body: Text('الرئيسية')) : const WelcomeScreen(),
      )),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    for (var page = 0; page < 5; page++) {
      await tester.tap(find.text('التالي'));
      for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    }
    await tester.tap(find.text('ابدأ الآن'));
    for (var i = 0; i < 100; i++) { await tester.pump(const Duration(milliseconds: 16)); }
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('خطوة أخيرة'), findsOneWidget);
    expect(find.text('الموقع'), findsOneWidget);
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<GlobalKey<NavigatorState>> open(WidgetTester tester) async {
    final prayers = PrayerTimesProvider();
    await prayers.load();
    addTearDown(prayers.dispose);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      navigatorKey: key,
      theme: AppTheme.light,
      home: const Scaffold(body: Text('الرئيسية')),
    ));
    askMissedFirstPermissions(key.currentState!, prayers);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('closed before the questions, they come at the next opening, and once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    expect(find.text('خطوة أخيرة'), findsOneWidget);
    // Closed again without going on.
    await open(tester);
    expect(find.text('خطوة أخيرة'), findsOneWidget);
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    await open(tester);
    expect(find.text('خطوة أخيرة'), findsNothing);
  });

  testWidgets('whoever has both is never asked', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'prayer_latitude': 24.7, 'prayer_longitude': 46.7, 'prayer_alerts_enabled': true});
    await open(tester);
    expect(find.text('خطوة أخيرة'), findsNothing);
  });
}
