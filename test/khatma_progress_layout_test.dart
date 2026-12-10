import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';

void main() {
  void configureView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'khatma displays fractional completion percentage',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      configureView(tester);

      final store = await KhatmaStore.load();
      await store.start(30);
      await store.markPagesRead([1, 2, 3]);
      store.dispose();

      await tester.pumpWidget(
        MaterialApp(
          home: KhatmaScreen(onOpenPage: (_) async {}),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('0.5٪'), findsOneWidget);
    },
  );

  testWidgets(
    'only 7 15 and 30 day choices are displayed in one RTL row',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      configureView(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: KhatmaScreen(onOpenPage: (_) async {}),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final seven = find.widgetWithText(ChoiceChip, '7 أيام');
      final fifteen = find.widgetWithText(ChoiceChip, '15 يومًا');
      final thirty = find.widgetWithText(ChoiceChip, '30 يومًا');

      expect(find.byType(ChoiceChip), findsNWidgets(3));

      expect(seven, findsOneWidget);
      expect(fifteen, findsOneWidget);
      expect(thirty, findsOneWidget);

      expect(find.text('60 يومًا'), findsNothing);
      expect(find.text('90 يومًا'), findsNothing);
      expect(find.text('120 يومًا'), findsNothing);

      final p7 = tester.getCenter(seven);
      final p15 = tester.getCenter(fifteen);
      final p30 = tester.getCenter(thirty);

      expect(p7.dy, closeTo(p15.dy, 0.1));
      expect(p15.dy, closeTo(p30.dy, 0.1));

      expect(p7.dx, greaterThan(p15.dx));
      expect(p15.dx, greaterThan(p30.dx));

      expect(tester.widget<ChoiceChip>(thirty).selected, isTrue);
      expect(find.text('21 صفحة'), findsOneWidget);

      await tester.tap(seven);
      await tester.pumpAndSettle();

      expect(tester.widget<ChoiceChip>(seven).selected, isTrue);
      expect(find.text('87 صفحة'), findsOneWidget);

      await tester.tap(fifteen);
      await tester.pumpAndSettle();

      expect(tester.widget<ChoiceChip>(fifteen).selected, isTrue);
      expect(find.text('41 صفحة'), findsOneWidget);

      expect(find.byType(TextField), findsOneWidget);
    },
  );
}