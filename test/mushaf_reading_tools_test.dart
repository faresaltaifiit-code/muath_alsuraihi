import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  for (final landscape in [false, true]) {
    testWidgets(
      landscape
          ? 'reading tools and listening work in landscape'
          : 'reading tools and listening work in portrait',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'qcf4_last_page': 1,
        });

        tester.view.devicePixelRatio = 1;

        tester.view.physicalSize = landscape
            ? const Size(1000, 600)
            : const Size(390, 844);

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final listened = <int>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ProfessionalMushafScreen(
                catalog: fullMushafCatalog,
                pageBuilder: (context, page) =>
                    Center(child: Text('mock page $page')),
                onListen: (surah) async {
                  listened.add(surah);
                  return null;
                },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final reader = landscape
            ? find.byKey(
                const ValueKey('qcf4-landscape'),
              )
            : find.byType(PageView);

        expect(reader, findsOneWidget);
        expect(find.byTooltip('البحث والفهرس'), findsOneWidget);
        expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
        expect(find.byTooltip('مظهر المصحف'), findsOneWidget);

        final visibleHeight = tester.getSize(reader).height;

        await tester.tap(find.byTooltip('استمع للسورة'));
        await tester.pumpAndSettle();

        expect(listened, [1]);

        await tester.tapAt(tester.getCenter(reader));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byTooltip('البحث والفهرس'), findsNothing);
        expect(find.byTooltip('فواصل المصحف'), findsNothing);
        expect(find.byTooltip('مظهر المصحف'), findsNothing);

        expect(
          tester.getSize(reader).height,
          visibleHeight,
          reason: 'the page keeps its size',
        );

        expect(
          find.textContaining('· صفحة 1'),
          findsOneWidget,
        );

        await tester.tapAt(tester.getCenter(reader));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byTooltip('البحث والفهرس'), findsOneWidget);
        expect(find.byTooltip('استمع للسورة'), findsOneWidget);
        expect(find.byTooltip('استمع للسورة'), findsOneWidget);

        expect(
          find.text('صفحة 1'),
          findsOneWidget,
        );

        expect(listened, [1]);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}