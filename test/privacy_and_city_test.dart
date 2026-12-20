import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/saudi_cities.dart';
import 'package:muath_alsuraihi/features/more/presentation/about_privacy_screen.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_city_sheet.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _Prayers extends PrayerTimesProvider {
  PrayerCity? chosen;
  @override
  Future<void> useCity(PrayerCity city) async => chosen = city;
}

void main() {
  testWidgets('privacy text states what leaves the device and the real version', (tester) async {
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '9.8.7', buildNumber: '1', buildSignature: '');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 3000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: AboutPrivacyScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('9.8.7'), findsOneWidget);
    expect(find.text('لا نجمع أي بيانات عنك'), findsNothing);
    expect(find.textContaining('يبقى على جهازك'), findsOneWidget);
    // The details live in the full policy, one tap away.
    expect(find.text('سياسة الخصوصية'), findsOneWidget);
    final policy = File('PRIVACY.md').readAsStringSync();
    expect(policy, contains('AlAdhan'));
    expect(policy, contains('تُحسب على جهازك دون إنترنت'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a city is found despite spelling variants and can be chosen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    final prayers = _Prayers();
    addTearDown(prayers.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: PrayerCityTile(prayers: prayers)),
      ),
    ));
    await tester.tap(find.text('المدينة'));
    await tester.pumpAndSettle();
    expect(find.text('مكة المكرمة'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ابها');
    await tester.pumpAndSettle();
    await tester.tap(find.text('أبها'));
    await tester.pumpAndSettle();
    expect(prayers.chosen?.name, 'أبها');
    expect(tester.takeException(), isNull);
  });

  test('the iOS build bundles both privacy manifests and one version number', () {
    final ruby = File('tooling/ios/add_prayer_widget.rb').readAsStringSync();
    final workflow = File('.github/workflows/ios-ipa.yml').readAsStringSync();
    final app = File('tooling/ios/PrivacyInfo.xcprivacy').readAsStringSync();
    final widget = File('tooling/ios/PrayerWidget/PrivacyInfo.xcprivacy').readAsStringSync();
    expect('PrivacyInfo.xcprivacy'.allMatches(ruby).length, greaterThanOrEqualTo(4));
    expect(ruby, isNot(contains("'1.1.1'")));
    expect(workflow, contains('Runner.app/PrivacyInfo.xcprivacy'));
    expect(workflow, contains('PrayerWidget.appex/PrivacyInfo.xcprivacy'));
    for (final reason in ['CA92.1', '1C8F.1', 'E174.1', 'CoarseLocation']) {
      expect(app, contains(reason));
    }
    expect(widget, contains('1C8F.1'));
  });
  test('a build that can send recitations says so everywhere', () {
    expect(File('.github/workflows/ios-ipa.yml').readAsStringSync(),
        contains('--dart-define=VOICE_ENDPOINT=https://moeen-voice.'));
    expect(File('tooling/ios/PrivacyInfo.xcprivacy').readAsStringSync(),
        contains('NSPrivacyCollectedDataTypeAudioData'));
    final policy = File('PRIVACY.md').readAsStringSync();
    expect(policy, contains('ساهم في تحسين التسميع'));
    expect(policy, contains('6 شهور'));
    for (final page in [policy, File('SUPPORT.md').readAsStringSync()]) {
      expect(page, isNot(contains('ولا يُرسل إلى أي خادم')));
    }
  });
}
