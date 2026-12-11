import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  testWidgets(
    'landscape pinch is limited and snaps to verified text fit',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'qcf4_last_page': 3,
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 600);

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

      final scroll = find.byKey(
        const ValueKey('qcf4-landscape'),
      );

      expect(scroll, findsOneWidget);
      expect(find.text('100٪'), findsOneWidget);

      final center = tester.getCenter(scroll);

      final finger1 = await tester.startGesture(
        center - const Offset(50, 0),
        pointer: 1,
      );

      final finger2 = await tester.startGesture(
        center + const Offset(50, 0),
        pointer: 2,
      );

      await tester.pump();

      await finger1.moveTo(
        center - const Offset(100, 0),
      );

      await finger2.moveTo(
        center + const Offset(100, 0),
      );

      await tester.pumpAndSettle();

      expect(find.text('125٪'), findsOneWidget);

      await finger1.moveTo(
        center - const Offset(200, 0),
      );

      await finger2.moveTo(
        center + const Offset(200, 0),
      );

      await tester.pumpAndSettle();

      expect(find.text('125٪'), findsOneWidget);

      await finger1.moveTo(
        center - const Offset(25, 0),
      );

      await finger2.moveTo(
        center + const Offset(25, 0),
      );

      await tester.pumpAndSettle();

      expect(find.text('100٪'), findsOneWidget);

      await finger1.moveTo(
        center - const Offset(100, 0),
      );
      await finger2.moveTo(
        center + const Offset(100, 0),
      );
      await tester.pumpAndSettle();

      expect(find.text('125\u066a'), findsOneWidget);

      await finger1.up();
      await finger2.up();

      await tester.pumpAndSettle();

      expect(
        tester.widget<ListView>(scroll).physics,
        isNot(isA<NeverScrollableScrollPhysics>()),
      );

      expect(
        find.textContaining('· صفحة 3'),
        findsOneWidget,
      );

      expect(find.text('100\u066a'), findsOneWidget);
      expect((await SharedPreferences.getInstance())
          .getBool('mushaf_reading_fit_text_v224'), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}