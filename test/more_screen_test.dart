import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/features/more/presentation/more_screen.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';

void main() {
  testWidgets('more screen shows ordered sections and installed app version', (tester) async {
    PackageInfo.setMockInitialValues(appName: 'معاذ السريحي', packageName: 'test', version: '1.2.3', buildNumber: '42', buildSignature: '');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider(create: (_) => DownloadsProvider()),
      ChangeNotifierProvider(create: (_) => RecitationsProvider()),
    ], child: const MaterialApp(home: MoreScreen())));
    await tester.pumpAndSettle();
    expect(find.text('﴿ وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا ﴾'), findsNothing);
    expect(find.text('عن الشيخ'), findsNothing);
    double previous = -1;

    Future<void> checkSection(String label) async {
      final finder = find.text(label);
      expect(finder, findsOneWidget);
      final position = tester.getTopLeft(finder).dy;
      expect(position, greaterThan(previous), reason: label);
      previous = position;
    }

    await checkSection('المظهر');
    await checkSection('حجم الخط');
    await checkSection('الإعدادات');
    await checkSection('التنزيلات');
    await checkSection('التلاوات');
    await checkSection('تابع تلاوات القارئ معاذ السريحي');

    expect(find.text('يوتيوب'), findsOneWidget);
    expect(find.text('تيك توك'), findsOneWidget);
    expect(find.text('قناة تنشر تلاوات القارئ'), findsOneWidget);
    expect(find.text('حساب ينشر تلاوات القارئ'), findsOneWidget);

    await checkSection('ساهم في نشر الخير');
    await checkSection('التطبيق والدعم');
    await checkSection('مُعين المسلم · الإصدار 1.2.3');

    await tester.tap(find.byKey(const ValueKey('more_audio_downloads')));
    await tester.pumpAndSettle();
    expect(find.text('مساحة التلاوات المحمّلة'), findsOneWidget);
    expect(find.text('حذف التلاوات المحمّلة'), findsOneWidget);
  });
}
