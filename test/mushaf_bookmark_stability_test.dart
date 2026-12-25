import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_reading_position.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'mushaf_tools.dart';

Future<void> mountReader(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;

  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          catalog: fullMushafCatalog,
          pageBuilder: (context, page) =>
              Center(child: Text('mock page $page')),
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

Future<void> openBookmarks(WidgetTester tester) async {
  await showMushafTools(tester);
  await tester.tap(find.byTooltip('فواصل المصحف'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'invalid saved verse is not displayed as a valid bookmark',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'qcf4_last_page': 1,
        'qcf4_bookmark_page': 1,
        'qcf4_bookmark_verse': 999,
        'mushaf_bookmark_surah': 114,
      });

      await mountReader(tester);
      await openBookmarks(tester);

      expect(
        find.textContaining('الآية 999'),
        findsNothing,
      );

      expect(
        find.byKey(const ValueKey('mushaf-mark-edit-reading')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'verse bookmark can be saved opened and deleted',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'qcf4_last_page': 1,
      });

      await mountReader(tester);

      final prefs = await SharedPreferences.getInstance();

      await openBookmarks(tester);

      await tester.tap(
        find.text('اختر آية'),
      );

      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('mushaf-ayah-1-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-place-reading')));
      await tester.pumpAndSettle();

      expect(prefs.getInt('qcf4_bookmark_page'), 1);
      expect(prefs.getInt('qcf4_bookmark_verse'), 2);
      expect(prefs.getInt('mushaf_bookmark_surah'), 1);
      expect(lastMushafReadingVerse(prefs)?.verse, 2);

      tester
          .widget<PageView>(
            find.byType(PageView),
          )
          .controller!
          .jumpToPage(1);

      await tester.pumpAndSettle();

      await openBookmarks(tester);

      expect(
        find.textContaining('· الآية 2'),
        findsOneWidget,
      );

      await tester.tap(find.descendant(of: find.byKey(const ValueKey('mushaf-mark-reading')), matching: find.byIcon(Icons.bookmark)));
      await tester.pumpAndSettle();

      expect(find.text('mock page 1'), findsOneWidget);
      expect(find.textContaining('· الآية 2'), findsOneWidget);

      await openBookmarks(tester);

      await tester.tap(find.byKey(const ValueKey('mushaf-mark-edit-reading')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة الفاصل من موضعه'));

      await tester.pumpAndSettle();

      expect(prefs.containsKey('qcf4_bookmark_page'), false);
      expect(prefs.containsKey('qcf4_bookmark_verse'), false);
      expect(prefs.containsKey('mushaf_bookmark_surah'), false);
      expect(lastMushafReadingVerse(prefs)?.verse, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
