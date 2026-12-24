import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final page in [1, 40, 498, 558, 603]) {
    testWidgets('a phone on its side opens page $page where it was left', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(844, 390);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'qcf4_last_page': page});
      await tester.pumpWidget(MaterialApp(home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          catalog: fullMushafCatalog,
          pageBuilder: (context, page) => Text('mock $page')))));
      await tester.pumpAndSettle();
      expect(find.text('صفحة $page'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
