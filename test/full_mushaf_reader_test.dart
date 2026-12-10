import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  test('complete catalog has 604 pages, 114 surahs, 30 juz and 6236 verses', () {
    final pages = fullMushafCatalog.pages;
    final surahs = <int>{};
    final juzs = <int>{};
    var verses = 0;
    expect(pages.map((p) => p.page), orderedEquals(List.generate(604, (i) => i + 1)));
    for (final page in pages) {
      juzs.add(page.juz);
      for (final range in page.ranges) {
        surahs.add(range.surah);
        verses += range.lastVerse - range.firstVerse + 1;
      }
    }
    expect(surahs.length, 114);
    expect(juzs.length, 30);
    expect(verses, 6236);
    expect(pages.last.ranges.last.surah, 114);
    expect(pages.last.ranges.last.lastVerse, 6);
  });

  testWidgets('reader restores page 604 and exposes all 604 pages', (tester) async {
    SharedPreferences.setMockInitialValues({'qcf4_last_page': 604});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Directionality(
      textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(
        catalog: fullMushafCatalog,
        pageBuilder: (_, page) => Center(child: Text('mock page $page')),
      ),
    )));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).childrenDelegate.estimatedChildCount, 604);
    expect(find.text('mock page 604'), findsOneWidget);
  });

  testWidgets('confirming a page is explicit and uses the current page', (tester) async {
    SharedPreferences.setMockInitialValues({'qcf4_last_page': 604});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final confirmed = <int>[];
    await tester.pumpWidget(MaterialApp(home: Directionality(
      textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(
        catalog: fullMushafCatalog,
        pageBuilder: (_, page) => Center(child: Text('mock page $page')),
        onConfirmRead: (first, last) async {
          confirmed.addAll([
            for (var page = first; page <= last; page++) page,
          ]);
          return 'saved';
        },
      ),
    )));
    await tester.pumpAndSettle();
    expect(confirmed, isEmpty);
    await tester.tap(find.byKey(
      const ValueKey('khatma_record_progress'),
    ));
    await tester.pumpAndSettle();

    expect(confirmed, isEmpty);

    await tester.tap(find.byKey(
      const ValueKey('khatma_confirm_range'),
    ));
    await tester.pumpAndSettle();
    expect(confirmed, [604]);
  });

  testWidgets('later original assets are bundled', (tester) async {
    for (final number in [5, 302, 604]) {
      final data = await rootBundle.load('assets/mushaf-vector/${number.toString().padLeft(3, '0')}.aiz');
      expect(String.fromCharCodes(zlib.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)).take(5)), '%PDF-');
    }
  });
}
