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
    expect(find.text('﴿ وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا ﴾'), findsOneWidget);
    expect(find.text('عن الشيخ'), findsNothing);
    double previous = -1;

    Future<void> checkSection(String label) async {
      final finder = find.text(label);
      expect(finder, findsOneWidget);
      final position = tester.getTopLeft(finder).dy;
      expect(position, greaterThan(previous), reason: label);
      previous = position;
    }

    await checkSection('\u062a\u0627\u0628\u0639 \u0627\u0644\u0642\u0627\u0631\u0626');
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('TikTok'), findsOneWidget);

    await checkSection('\u0633\u0627\u0647\u0645 \u0641\u064a \u0646\u0634\u0631 \u0627\u0644\u062e\u064a\u0631');
    await checkSection('\u0627\u0644\u0645\u0638\u0647\u0631');
    await checkSection('\u0627\u0644\u0625\u0639\u062f\u0627\u062f\u0627\u062a');
    await checkSection('\u062a\u0646\u0632\u064a\u0644\u0627\u062a \u0627\u0644\u062a\u0644\u0627\u0648\u0627\u062a');
    await checkSection('\u0627\u0644\u062a\u0637\u0628\u064a\u0642 \u0648\u0627\u0644\u062f\u0639\u0645');
    await checkSection('\u0645\u0639\u0627\u0630 \u0627\u0644\u0633\u0631\u064a\u062d\u064a \u00b7 \u0627\u0644\u0625\u0635\u062f\u0627\u0631 1.2.3');
  });
}
