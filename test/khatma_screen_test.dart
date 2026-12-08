import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('starting and opening a page does not claim it was read', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: KhatmaScreen(onOpenPage: (page) async {
        opened = page;
      }),
    ));
    await tester.pumpAndSettle();

    Future<void> press(String key) async {
      final finder = find.byKey(ValueKey(key));
      expect(finder, findsOneWidget, reason: key);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await press('khatma_start');
    await press('khatma_read');
    expect(opened, 1);

    final before = await KhatmaStore.load();
    expect(before.pagesRead, 0);
    before.dispose();

    await press('khatma_confirm');

    final after = await KhatmaStore.load();
    expect(after.pagesRead, 1);
    after.dispose();
  });
}
