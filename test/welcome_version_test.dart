import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/welcome_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('new welcome shows once to existing users without changing other settings', () async {
    SharedPreferences.setMockInitialValues({'has_seen_welcome': true, 'welcome_version': 10, 'theme_mode': 'dark', 'prayer_alerts_enabled': true});
    final first = SettingsProvider();
    await first.load();
    expect(first.hasSeenWelcome, isFalse);
    await first.completeWelcome();
    final next = SettingsProvider();
    await next.load();
    expect(next.hasSeenWelcome, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'dark');
    expect(prefs.getBool('prayer_alerts_enabled'), isTrue);
    first.dispose(); next.dispose();
  });

  Future<(SettingsProvider, PrayerTimesProvider)> show(WidgetTester tester, {Size size = const Size(390, 844),
      TargetPlatform platform = TargetPlatform.iOS, Map<String, Object> saved = const {}}) async {
    SharedPreferences.setMockInitialValues(saved);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final settings = SettingsProvider();
    final prayers = PrayerTimesProvider();
    await settings.load();
    await prayers.load();
    addTearDown(settings.dispose);
    addTearDown(prayers.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: prayers),
        ChangeNotifierProvider<PlayerProvider?>.value(value: null),
      ],
      child: MaterialApp(
        theme: AppTheme.light.copyWith(platform: platform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: const WelcomeScreen(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    return (settings, prayers);
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('التالي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 50));
  }

  const features = [
    ['القرآن الكريم', 'تلاوات القارئ معاذ السريحي، مع التنزيل', 'تفسير كل آية، ومعاني الكلمات بلمسة'],
    ['الحفظ والتسميع', 'سمّع على صفحة المصحف نفسها', 'ابدأ من أي آية، وينتقل معك بين السور'],
    ['صلاتك وزادك اليومي', 'مواقيت الصلاة لمدينتك، والأذان والقبلة', 'الأذكار والرقية بصوت د. راشد الحليبة', 'تنبيه لكل صلاة في الأيام التي تختارها', 'خطة ختمة، وسورة الملك قبل النوم'],
    ['إلى شاشة جوالك', 'الشاشة الرئيسية'],
    ['خصّص تجربتك', 'صوت الأذان', 'تذكير قبل الأذان', 'آية مع إشعار قيام الليل'],
    ['اختر حجم الخط', 'هكذا يظهر النص في التطبيق', 'صغير', 'عادي', 'كبير', 'كبير جدًا'],
  ];
  for (final platform in const [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final size in const [Size(360, 640), Size(375, 667), Size(360, 780), Size(390, 844), Size(440, 956), Size(320, 568)]) {
      testWidgets('six whole pages, none skipped, on $size of $platform', (tester) async {
        await show(tester, size: size, platform: platform);
        for (final (index, words) in features.indexed) {
          expect(find.text('تخطَّ'), findsNothing);
          for (final word in words) {
            expect(find.text(word).hitTestable(), findsOneWidget, reason: word);
          }
          expect(find.byType(SingleChildScrollView), findsNothing);
          expect(tester.takeException(), isNull);
          if (index == 3) {
            // Only the iPhone has widgets on the lock screen.
            expect(find.text('شاشة القفل'), platform == TargetPlatform.iOS ? findsOneWidget : findsNothing);
          }
          if (index < features.length - 1) await next(tester);
        }
        expect(find.text('ابدأ الآن'), findsOneWidget);
      });
    }
  }

  testWidgets('the size chosen on the last page is used and kept', (tester) async {
    final (settings, _) = await show(tester, size: const Size(320, 568));
    for (var i = 0; i < 5; i++) { await next(tester); }
    expect(settings.textSize, TextSize.normal);
    for (final size in TextSize.values.reversed) {
      await tester.tap(find.byKey(ValueKey('text-size-${size.name}')));
      await tester.pump();
      expect(settings.textSize, size);
      expect(tester.takeException(), isNull);
    }
    final again = SettingsProvider();
    await again.load();
    expect(again.textSize, TextSize.small);
    again.dispose();
  });

  testWidgets('a phone held sideways scrolls instead of shrinking', (tester) async {
    await show(tester, size: const Size(844, 390), platform: TargetPlatform.android);
    for (var i = 0; i < 4; i++) { await next(tester); }
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('welcome-notifications'))).height, greaterThan(30));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new user chooses the reminders, which start off', (tester) async {
    final (_, prayers) = await show(tester);
    for (var i = 0; i < 4; i++) { await next(tester); }
    Switch toggle(String key) => tester.widget<Switch>(find.byKey(ValueKey(key)));
    expect(toggle('welcome-location').value, isFalse);
    expect(toggle('welcome-notifications').value, isFalse);
    // Without notifications there is nothing to choose for them.
    expect(toggle('notifications-qiyam-verse').onChanged, isNull);
    await tester.tap(find.text('10'), warnIfMissed: false);
    await tester.pump();
    expect(prayers.preAdhanReminderMinutes, 0);
  });

  testWidgets('what a present user chose before stays and can be changed', (tester) async {
    final (_, prayers) = await show(tester, saved: {
      'has_seen_welcome': true, 'welcome_version': 10, 'prayer_alerts_enabled': true, 'unified_notifications_v255': true,
      'prayer_latitude': 24.7, 'prayer_longitude': 46.7,
    });
    for (var i = 0; i < 4; i++) { await next(tester); }
    expect(tester.widget<Switch>(find.byKey(const ValueKey('welcome-notifications'))).value, isTrue);
    // The known city is kept.
    expect(prayers.hasLocation, isTrue);
    expect(find.byKey(const ValueKey('welcome-location')), findsNothing);
    await tester.tap(find.text('10'));
    await tester.pump();
    expect(prayers.preAdhanReminderMinutes, 10);
    expect(prayers.qiyamVerse, isFalse);
    await tester.tap(find.byKey(const ValueKey('notifications-qiyam-verse')));
    await tester.pump();
    expect(prayers.qiyamVerse, isTrue);
    await tester.tap(find.text('صوت الأذان'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('adhan-fajr-farouq')), findsOneWidget);
    expect(find.byKey(const ValueKey('adhan-preview-others-nafis')), findsOneWidget);
  });
}
