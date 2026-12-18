import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_hub_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<List<Object>> open(WidgetTester tester,
      {Size size = const Size(390, 844), double text = 1, bool dark = false}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final events = <Object>[];
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (_, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: MushafHubScreen(
        key: UniqueKey(),
        onResume: () => events.add('resume'),
        onOpenPage: events.add,
        onOpenKhatma: () => events.add('khatma'),
        onOpenTarget: (target) => events.add((target.page, target.surah, target.verse)),
      ),
    ));
    await tester.pumpAndSettle();
    return events;
  }

  testWidgets('reading, searching and the khatma are one tap away', (tester) async {
    SharedPreferences.setMockInitialValues({'qcf4_last_page': 293});
    final events = await open(tester);
    expect(find.textContaining('293'), findsWidgets);
    // Nothing is marked yet, so there is no list of markers to open.
    expect(find.text('فواصل المصحف'), findsOneWidget);
    await tester.tap(find.text('ختمتي'));
    expect(events, ['khatma']);

    await tester.tap(find.text('سورة، جزء، حزب، صفحة، أو آية'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField), '42');
    await tester.pumpAndSettle();
    await tester.tap(find.text('صفحة 42').first);
    await tester.pumpAndSettle();
    expect(events.last, anyOf(42, (42, null, null)));
  });

  testWidgets('the three indexes open on their own list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    for (final label in ['السور', 'الأجزاء', 'الأحزاب']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget, reason: label);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    }
    expect(const MushafIndexTarget(1).verse, isNull);
  });

  testWidgets('nothing overflows with large text or in the dark', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'qcf4_last_page': 293, 'qcf4_bookmark_page': 9, 'mushaf_mark_review_page': 293});
    for (final (size, text, dark) in [
      (const Size(320, 568), 1.6, false), (const Size(375, 667), 1.0, true),
      (const Size(844, 390), 1.3, false), (const Size(800, 1200), 1.0, true),
    ]) {
      await open(tester, size: size, text: text, dark: dark);
      expect(tester.takeException(), isNull, reason: '$size $text');
    }
  });
}
