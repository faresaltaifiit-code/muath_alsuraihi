import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  Finder number(int page) =>
      find.byKey(ValueKey('mushaf-fit-page-number-$page'));
  Finder artwork(int page) => find.byKey(ValueKey('mock-artwork-$page'));

  Future<void> mount(
      WidgetTester tester, Size size, Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(
        catalog: fullMushafCatalog,
        pageBuilder: (_, page) =>
            SizedBox.expand(key: ValueKey('mock-artwork-$page')),
      ),
    )));
    await tester.pumpAndSettle();
  }

  for (final page in [1, 25, 604]) {
    testWidgets(
        'portrait fit footer $page is outside artwork and survives hidden tools',
        (tester) async {
      await mount(tester, const Size(390, 844), {
        'qcf4_last_page': page,
        'mushaf_reading_fit_text_v224': true,
      });
      expect(number(page), findsOneWidget);
      final digits =
          String.fromCharCodes(page.toString().codeUnits.map((d) => d + 0x630));
      expect(find.descendant(of: number(page), matching: find.text(digits)),
          findsOneWidget);
      expect(tester.getRect(artwork(page)).bottom,
          lessThanOrEqualTo(tester.getRect(number(page)).top + 0.1));
      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(number(page), findsOneWidget);
      expect(tester.getRect(artwork(page)).bottom,
          lessThanOrEqualTo(tester.getRect(number(page)).top + 0.1));
      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
      'landscape fit preserves artwork dimensions and page-specific footer',
      (tester) async {
    await mount(tester, const Size(844, 390), {
      'qcf4_last_page': 1,
      'mushaf_reading_fit_text_v224': true,
    });
    final list =
        tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
    final firstHeight =
        844 * mushafSafeFitBounds[1]!.height / mushafSafeFitBounds[1]!.width;
    expect(tester.getSize(artwork(1)).height, closeTo(firstHeight, 0.1));
    // Scroll near the end of page one to expose the footer.
    list.controller!.jumpTo(firstHeight - 100);
    await tester.pumpAndSettle();
    expect(number(1), findsOneWidget);
    expect(tester.getRect(number(1)).top,
        closeTo(tester.getRect(artwork(1)).bottom, 0.1));
    list.controller!.jumpTo(firstHeight + 844 * 0.035);
    await tester.pumpAndSettle();
    expect(artwork(2), findsOneWidget);
  });

  testWidgets(
      'legacy landscape fit position migrates with previous page footers',
      (tester) async {
    const width = 844.0;
    final oldOffset = [1, 2]
        .map((p) =>
            mushafSafeFitBounds[p]!.height / mushafSafeFitBounds[p]!.width)
        .reduce((a, b) => a + b);
    await mount(tester, const Size(width, 390), {
      'qcf4_last_page': 3,
      'mushaf_reading_fit_text_v224': true,
      'mushaf_reading_position':
          jsonEncode({'page': 3, 'landscapeOffsetPerWidth': oldOffset}),
    });
    final list =
        tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
    expect(
        list.controller!.offset, closeTo((oldOffset + 2 * 0.035) * width, 0.1));
    expect(artwork(3), findsOneWidget);
  });

  testWidgets('a place kept on another page size opens the page itself',
      (tester) async {
    const width = 844.0;
    double height(int page) =>
        width * mushafSafeFitBounds[page]!.height / mushafSafeFitBounds[page]!.width;
    final start = height(1) + height(2) + 2 * 0.035 * width;
    for (final old in <Map<String, Object>>[
      {'mushaf_reading_fit_text_v224': false},
      {'mushaf_reading_fit_text_v224': true, 'mushaf_preferred_zoom': 2.0},
      {},
    ]) {
      await mount(tester, const Size(width, 390), {
        ...old,
        'mushaf_reading_position':
            jsonEncode({'page': 3, 'landscapeOffsetPerWidth': 4.4}),
      });
      final list =
          tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
      expect(list.controller!.offset, closeTo(start, 1), reason: '$old');
      await tester.pumpWidget(const SizedBox());
    }
    // A place kept by this version or the last one is returned to exactly.
    await mount(tester, const Size(width, 390), {
      'mushaf_reading_position': jsonEncode(
          {'page': 3, 'landscapeOffsetPerWidth': 3.1, 'fitFooterVersion': 2}),
    });
    final list =
        tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
    expect(list.controller!.offset, closeTo(3.1 * width, 0.1));
  });
}
