import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';

void main() {
  for (final succeeds in [true, false]) {
    testWidgets(
      succeeds
          ? 'confirmation blocks duplicate actions during saving'
          : 'failed confirmation restores progress and unlocks controls',
      (tester) async {
        SharedPreferences.setMockInitialValues({});

        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 1600);

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final seed = await KhatmaStore.load();
        await seed.start(30);
        seed.dispose();

        final pending = Completer<bool>();
        var writes = 0;
        var openedPages = 0;

        final store = await KhatmaStore.load(
          writePlan: (_) {
            writes++;
            return pending.future;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            home: KhatmaScreen(
              loadStore: () async => store,
              onOpenPage: (_) async {
                openedPages++;
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        final confirm = find.byKey(
          const ValueKey('khatma_confirm'),
        );

        final read = find.byKey(
          const ValueKey('khatma_read'),
        );

        final action = tester.widget<TextButton>(confirm).onPressed!;

        action();
        action();

        await tester.pump();

        expect(writes, 1);
        expect(tester.widget<TextButton>(confirm).onPressed, isNull);
        expect(tester.widget<FilledButton>(read).onPressed, isNull);
        expect(openedPages, 0);

        final blockedPop = find.descendant(
          of: find.byType(KhatmaScreen),
          matching: find.byWidgetPredicate(
            (widget) => widget is PopScope && !widget.canPop,
          ),
        );

        expect(blockedPop, findsOneWidget);

        pending.complete(succeeds);
        await tester.pumpAndSettle();

        expect(store.pagesRead, succeeds ? 1 : 0);
        expect(store.nextPage, succeeds ? 2 : 1);
        expect(writes, 1);
        expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
        expect(tester.widget<FilledButton>(read).onPressed, isNotNull);
        expect(blockedPop, findsNothing);
      },
    );
  }
}