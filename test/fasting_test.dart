import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/ramadan/data/fasting_rulings.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/fasting_screen.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  final all = [for (final section in fastingSections) ...section.rulings];

  test('every ruling has its answer and the scholar it was taken from', () {
    expect([for (final section in fastingSections) section.rulings.length], [6, 5, 5, 4, 5, 4, 4]);
    expect({for (final ruling in all) ruling.title}, hasLength(33));
    for (final ruling in all) {
      expect(ruling.summary, isNotEmpty);
      expect([ruling.qaimi, ruling.khathlan, ruling.sakakir].nonNulls, isNotEmpty, reason: ruling.title);
      // The third is a source only for what the first two did not speak of.
      expect(ruling.sakakir != null, ruling.qaimi == null && ruling.khathlan == null, reason: ruling.title);
    }
    expect(all.where((r) => r.qaimi != null), hasLength(15));
    expect(all.where((r) => r.khathlan != null), hasLength(11));
    expect(all.where((r) => r.sakakir != null), hasLength(15));
  });

  test('a word finds its rulings however it is written', () {
    List<String> found(String query) => [for (final ruling in findFastingRulings(query)) ruling.title];
    expect(found('بخاخ').first, 'بخاخ الربو');
    for (final word in ['إبرة', 'ابره', 'الإبر', ' ابرة ']) {
      expect(found(word).take(2), ['الإبر المغذّية', 'الإبر غير المغذّية'], reason: word);
    }
    expect(found('أنسولين'), ['الإبر غير المغذّية']);
    expect(found('قطرة الأنف'), contains('قطرة الأنف'));
    expect(found('طائرة'), containsAll(['أفطرت ثم رأيت الشمس من الطائرة', 'أقلعت الطائرة قبل المغرب']));
    expect(found(''), isEmpty);
    expect(found('  '), isEmpty);
    expect(found('كلمة لا توجد'), isEmpty);
    for (final ruling in all) {
      expect(found(ruling.title), contains(ruling.title));
    }
  });

  Future<void> open(WidgetTester tester, Widget page, {Size size = const Size(390, 844),
      ThemeData? theme, double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: page,
    ));
    await tester.pumpAndSettle();
  }

  ScrollPosition scroll(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(
      of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first).position;

  for (final size in const [Size(320, 568), Size(375, 667), Size(390, 844)]) {
    testWidgets('the sections and the sources are seen at once on $size', (tester) async {
      await open(tester, const FastingScreen(), size: size);
      expect(scroll(tester).maxScrollExtent, 0);
      for (final section in fastingSections) {
        expect(find.text(section.title), findsOneWidget);
      }
      // As tall as its words, at the foot of the page.
      expect(tester.getSize(find.ancestor(of: find.text('المصادر'), matching: find.byType(Card))).height,
          lessThan(size.width < 350 ? 90 : 76));
      for (final name in const ['الشيخ أحمد القعيمي', 'د. سعد الخثلان', 'د. عبد الله السكاكر']) {
        expect(find.textContaining(name), findsOneWidget);
      }
      await tester.tap(find.text('المصادر'));
      await tester.pumpAndSettle();
      expect(find.text('15 نازلة'), findsWidgets);
      if (size.height > 800) expect(scroll(tester).maxScrollExtent, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a question is found, opened and closed', (tester) async {
    await open(tester, const FastingScreen());
    await tester.enterText(find.byType(TextField), 'التبرع');
    await tester.pumpAndSettle();
    expect(find.text('التبرع بالدم'), findsOneWidget);
    expect(find.text('فيها خلاف'), findsOneWidget);
    expect(find.text('الشيخ أحمد القعيمي'), findsNothing);
    await tester.tap(find.text('التبرع بالدم'));
    await tester.pumpAndSettle();
    expect(find.text('الشيخ أحمد القعيمي'), findsOneWidget);
    await tester.tap(find.text('التبرع بالدم'));
    await tester.pumpAndSettle();
    expect(find.text('الشيخ أحمد القعيمي'), findsNothing);
    await tester.enterText(find.byType(TextField), 'ززز');
    await tester.pumpAndSettle();
    expect(find.textContaining('لم نجد هذه الكلمة'), findsOneWidget);
    await tester.tap(find.byTooltip('مسح'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لم نجد هذه الكلمة'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale) in const [(Size(320, 568), 1.0), (Size(390, 844), 1.0), (Size(320, 568), 1.6)]) {
    testWidgets('every ruling fits when it is open, $size and text $scale', (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        for (final section in fastingSections) {
          await open(tester, FastingSectionScreen(section, key: ValueKey((section, theme.brightness))),
              size: size, theme: theme, scale: scale);
          for (final ruling in section.rulings) {
            await tester.ensureVisible(find.text(ruling.title));
            await tester.pumpAndSettle();
            await tester.tap(find.text(ruling.title));
            await tester.pumpAndSettle();
            for (final said in [ruling.qaimi, ruling.khathlan, ruling.sakakir].nonNulls) {
              expect(find.text(said), findsOneWidget);
            }
          }
          expect(tester.takeException(), isNull, reason: section.title);
        }
      }
    });
  }
}
