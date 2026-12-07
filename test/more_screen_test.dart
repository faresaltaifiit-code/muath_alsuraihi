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
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider(create: (_) => DownloadsProvider()),
      ChangeNotifierProvider(create: (_) => RecitationsProvider()),
    ], child: const MaterialApp(home: MoreScreen())));
    await tester.pumpAndSettle();
    expect(find.text('﴿ وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا ﴾'), findsOneWidget);
    expect(find.text('عن الشيخ'), findsNothing);
    final list = find.byType(ListView).first;
    await tester.scrollUntilVisible(find.text('التطبيق والدعم'), 300, scrollable: find.descendant(of: list, matching: find.byType(Scrollable)));
    expect(find.text('تابع تلاوات القارئ معاذ السريحي'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('معاذ السريحي · الإصدار 1.2.3'), 300, scrollable: find.descendant(of: list, matching: find.byType(Scrollable)));
    expect(find.text('معاذ السريحي · الإصدار 1.2.3'), findsOneWidget);
  });
}
