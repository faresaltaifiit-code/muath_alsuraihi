import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_side_marks.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';

void main() {
  test('every hizb opens where the Quran text and the printed pages mark it', () {
    final marked = <(int, int)>{};
    for (final line in File('assets/data/quran-uthmani.txt').readAsLinesSync()) {
      final fields = line.split('|');
      if (fields.length == 3 && fields[2].contains('۞')) {
        marked.add((int.parse(fields[0]), int.parse(fields[1])));
      }
    }
    expect(marked, hasLength(199));
    var previous = 0;
    for (var hizb = 1; hizb <= 60; hizb++) {
      final (surah, verse) = mushafHizbStart(hizb);
      // The text leaves out the sign where a surah begins.
      expect(verse == 1 || marked.contains((surah, verse)), isTrue, reason: 'hizb $hizb');
      final page = fullMushafCatalog.pages.singleWhere((page) => page.ranges.any((range) =>
          range.surah == surah && range.firstVerse <= verse && verse <= range.lastVerse));
      expect(mushafQuarterPage(hizb, 0), page.page, reason: 'hizb $hizb');
      if (hizb.isOdd) expect(page.page, fullMushafCatalog.juzStartPages[hizb ~/ 2 + 1]);
      for (var quarter = 0; quarter < 4; quarter++) {
        final at = mushafQuarterPage(hizb, quarter);
        expect(at, greaterThan(previous));
        if (hizb * 4 + quarter > 4) {
          expect(mushafSideMark(at), contains(arabicDigits(hizb)));
        }
        previous = at;
      }
    }
  });

  late MushafIndexTarget? chosen;

  Future<void> open(WidgetTester tester, {
    Size size = const Size(390, 844), Brightness brightness = Brightness.light,
    double scale = 1, MushafIndexTab tab = MushafIndexTab.surahs, MushafCatalog? catalog,
  }) async {
    chosen = null;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () async => chosen = await showMushafIndex(context,
            catalog: catalog ?? fullMushafCatalog, tab: tab),
        child: const Text('open'),
      ))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a surah, a juz, a hizb and its quarter open at their page', (tester) async {
    await open(tester);
    expect(find.text('286 آية'), findsOneWidget);
    await tester.tap(find.text('آل عمران'));
    await tester.pumpAndSettle();
    expect(chosen!.page, 50);

    await open(tester);
    await tester.tap(find.text('الأجزاء'));
    await tester.pumpAndSettle();
    expect(find.text('آل عمران · صفحة 62'), findsOneWidget);
    await tester.tap(find.text('الجزء 4'));
    await tester.pumpAndSettle();
    expect(chosen!.page, 62);

    await open(tester);
    await tester.tap(find.text('الأحزاب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الحزب 2'));
    await tester.pumpAndSettle();
    expect(chosen!.page, 11);

    await open(tester, tab: MushafIndexTab.hizbs);
    await tester.tap(find.textContaining('صفحة 17'));
    await tester.pumpAndSettle();
    expect(chosen!.page, 17);
  });

  testWidgets('a number finds its surah, juz, hizb and page only', (tester) async {
    await open(tester, tab: MushafIndexTab.juzs);
    await tester.enterText(find.byType(TextField), '٥');
    await tester.pumpAndSettle();
    for (final title in ['سورة المائدة', 'الجزء 5', 'الحزب 5', 'صفحة 5']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('الجزء 15'), findsNothing);
    await tester.tap(find.text('الحزب 5'));
    await tester.pumpAndSettle();
    expect(chosen!.page, 42);
  });

  testWidgets('what is not found explains how to search for an ayah number', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '999');
    await tester.pumpAndSettle();
    expect(find.textContaining('2:255'), findsOneWidget);
  });

  testWidgets('an incomplete Mushaf has no hizb list', (tester) async {
    await open(tester, catalog: MushafCatalog(fullMushafCatalog.pages.take(30)));
    expect(find.text('الأجزاء'), findsOneWidget);
    expect(find.text('الأحزاب'), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(844, 390), Size(1024, 1366)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('every tab fits $size at text scale $scale', (tester) async {
        for (final tab in MushafIndexTab.values) {
          await open(tester, size: size, scale: scale, tab: tab,
              brightness: tab == MushafIndexTab.juzs ? Brightness.dark : Brightness.light);
          expect(tester.takeException(), isNull, reason: '$tab');
          final list = find.byWidgetPredicate((widget) =>
              widget is ListView && widget.key.toString().contains('mushaf_index_'));
          await tester.drag(list, const Offset(0, -4000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$tab scrolled');
          await tester.tap(find.byTooltip('إغلاق'));
          await tester.pumpAndSettle();
        }
      });
    }
  }
}
