import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/utils/arabic_count.dart';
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

    await press('khatma_log');
    await tester.enterText(find.byKey(const ValueKey('khatma_page')), '1');
    await tester.pump();
    await press('khatma_page_save');

    final after = await KhatmaStore.load();
    expect(after.pagesRead, 1);
    after.dispose();
  });

  testWidgets(
    'reloads progress after reading and prevents duplicate opening',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = await KhatmaStore.load();
      await store.start(30);
      store.dispose();

      final session = Completer<void>();
      final opened = <int>[];

      await tester.pumpWidget(MaterialApp(
        home: KhatmaScreen(
          onOpenPage: (page) async {
            opened.add(page);
            await session.future;
          },
        ),
      ));
      await tester.pumpAndSettle();

      final read = find.byKey(const ValueKey('khatma_read'));
      final confirm = find.byKey(const ValueKey('khatma_log'));

      await tester.ensureVisible(read);
      await tester.tap(read);
      await tester.pumpAndSettle();

      expect(opened, [1]);
      expect(tester.widget<FilledButton>(read).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(confirm).onPressed, isNull);

      final during = await KhatmaStore.load();
      expect(during.pagesRead, 0);
      await during.markPageRead(1);
      during.dispose();

      session.complete();
      await tester.pumpAndSettle();

      expect(tester.widget<FilledButton>(read).onPressed, isNotNull);
      expect(find.text('أكمل من صفحة 2'), findsOneWidget);

      final updated = await KhatmaStore.load();
      expect(updated.pagesRead, 1);
      expect(updated.nextPage, 2);
      expect(
        find.text('${updated.todayRead} من ${pagesCount(updated.todayTarget)}'),
        findsOneWidget,
      );
      updated.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
