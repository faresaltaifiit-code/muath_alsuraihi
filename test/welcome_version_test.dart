import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/welcome_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('new welcome shows once to existing users without changing other settings', () async {
    SharedPreferences.setMockInitialValues({'has_seen_welcome': true, 'welcome_version': 6, 'theme_mode': 'dark', 'prayer_alerts_enabled': true});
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
  testWidgets('six pages end with independent optional choices', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    final prayers = PrayerTimesProvider();
    await settings.load();
    await prayers.load();
    await tester.pumpWidget(MultiProvider(providers: [ChangeNotifierProvider.value(value: settings), ChangeNotifierProvider.value(value: prayers)], child: const MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: WelcomeScreen()))));
    expect(find.textContaining('معاذ السريحي'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      if (i == 1) {
        expect(find.textContaining('ابحث عن أي آية'), findsOneWidget);
        expect(find.textContaining('للتظليل'), findsOneWidget);
        expect(find.textContaining('تملأ شاشة جوالك'), findsOneWidget);
        expect(find.textContaining('تلوين التجويد'), findsOneWidget);
      }
      if (i == 2) {
        expect(find.text('الحفظ والتسميع'), findsOneWidget);
        expect(find.textContaining('تكمل أو تعيد الكلمة'), findsOneWidget);
        expect(find.textContaining('اختبرني'), findsOneWidget);
        expect(find.textContaining('كرّر للحفظ'), findsOneWidget);
      }
      if (i == 3) expect(find.textContaining('راشد الحليبة'), findsOneWidget);
      if (i == 4) {
        expect(find.textContaining('أول تكبيرتين'), findsOneWidget);
      }
      await tester.tap(find.text('التالي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(find.text('خصّص تجربتك'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    expect(find.text('إشعارات الصلاة والأذكار'), findsOneWidget);
    expect(find.text('ابدأ الآن'), findsOneWidget);
    for (final tile in tester.widgetList<SwitchListTile>(find.byType(SwitchListTile))) { expect(tile.value, isFalse); }
    await tester.pumpWidget(const SizedBox());
    settings.dispose(); prayers.dispose();
  });
}
