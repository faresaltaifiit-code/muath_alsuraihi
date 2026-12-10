import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  testWidgets(
    'reader keeps its page during rotation and landscape zoom',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'qcf4_last_page': 150,
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);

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

      expect(find.text('mock page 150'), findsOneWidget);

      tester.view.physicalSize = const Size(1000, 600);

      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('qcf4-landscape')),
        findsOneWidget,
      );

      expect(
        find.textContaining('· صفحة 150'),
        findsOneWidget,
      );

      for (var i = 0; i < 8; i++) {
        await tester.tap(find.byTooltip('تكبير'));
        await tester.pumpAndSettle();
      }

      expect(find.text('300٪'), findsOneWidget);

      expect(
        find.textContaining('· صفحة 150'),
        findsOneWidget,
      );

      final pageText = find.text('mock page 150');

      expect(pageText, findsOneWidget);

      final horizontal = Scrollable.of(
        tester.element(pageText),
      ).position;

      expect(
        horizontal.maxScrollExtent,
        greaterThan(0),
      );

      horizontal.jumpTo(horizontal.maxScrollExtent);

      await tester.pumpAndSettle();

      expect(
        horizontal.pixels,
        closeTo(horizontal.maxScrollExtent, 0.1),
      );

      expect(
        find.textContaining('· صفحة 150'),
        findsOneWidget,
      );

      await tester.tap(find.text('إعادة الحجم'));
      await tester.pumpAndSettle();

      expect(find.text('100٪'), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);

      await tester.pumpAndSettle();

      expect(find.text('mock page 150'), findsOneWidget);

      expect(
        find.textContaining('· صفحة 150'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}