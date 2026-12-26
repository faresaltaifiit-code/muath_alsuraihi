import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  for (final landscape in [false, true]) {
    testWidgets(
      landscape
          ? 'landscape reader unlocks after failed confirmation'
          : 'portrait reader blocks navigation during confirmation',
      (tester) async {
        SharedPreferences.setMockInitialValues({});

        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = landscape
            ? const Size(1000, 600)
            : const Size(390, 844);

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final pending = Completer<String>();
        var confirmations = 0;
        var exits = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ProfessionalMushafScreen(
                catalog: fullMushafCatalog,
                pageBuilder: (_, page) =>
                    Center(child: Text('mock page $page')),
                initialKhatmaPage: 3,
                initialKhatmaRangeStart: 3,
                onReadingSessionChanged: (first, current) async {},
                onExit: () => exits++,
                onConfirmRead: (first, last) {
                  confirmations++;
                  expect(first, 3);
                  expect(last, 3);
                  return pending.future;
                },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final progress = find.byKey(
          const ValueKey('khatma_record_progress'),
        );

        final lock = find.byKey(
          const ValueKey('mushaf_confirmation_lock'),
        );

        final scroll = landscape
            ? find.byKey(const ValueKey('qcf4-landscape'))
            : find.byType(PageView);

        double position() => landscape
            ? tester.widget<ListView>(scroll).controller!.offset
            : tester.widget<PageView>(scroll).controller!.page!;

        await tester.tap(progress);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(
          const ValueKey('khatma_confirm_range'),
        ));

        await tester.pumpAndSettle();

        expect(confirmations, 1);

        expect(
          tester.widget<AbsorbPointer>(lock).absorbing,
          isTrue,
        );

        expect(
          tester.widget<FilledButton>(progress).onPressed,
          isNull,
        );

        final physics = landscape
            ? tester.widget<ListView>(scroll).physics
            : tester.widget<PageView>(scroll).physics;

        expect(physics, isA<NeverScrollableScrollPhysics>());

        final before = position();

        await tester.dragFrom(
          tester.getCenter(scroll),
          landscape
              ? const Offset(0, -350)
              : const Offset(300, 0),
        );

        await tester.pumpAndSettle();

        expect(position(), closeTo(before, 0.1));

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(exits, 0);
        expect(confirmations, 1);

        if (landscape) {
          pending.completeError(StateError('Storage failed'));
        } else {
          pending.complete('saved');
        }

        await tester.pumpAndSettle();

        expect(
          tester.widget<AbsorbPointer>(lock).absorbing,
          isFalse,
        );

        expect(
          tester.widget<FilledButton>(progress).onPressed,
          isNotNull,
        );

        final unlockedPhysics = landscape
            ? tester.widget<ListView>(scroll).physics
            : tester.widget<PageView>(scroll).physics;

        expect(
          unlockedPhysics,
          isNot(isA<NeverScrollableScrollPhysics>()),
        );

        expect(confirmations, 1);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final (pages, first) in [([4, 5], 3), ([20], 20)]) {
    testWidgets('a portion recited on to page ${pages.last} begins at $first',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      (int, int)? kept;
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ProfessionalMushafScreen(
            catalog: fullMushafCatalog,
            pageBuilder: (_, page) => Center(child: Text('mock page $page')),
            initialKhatmaPage: 3,
            initialKhatmaRangeStart: 3,
            onReadingSessionChanged: (first, current) async =>
                kept = (first, current),
            onExit: () {},
            onConfirmRead: (_, _) async => '',
            onRecitePage: (recital) async {
              for (final page in pages) {
                recital.page = page;
              }
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('سمّع من المصحف'));
      await tester.pumpAndSettle();
      expect(find.text('mock page ${pages.last}'), findsOneWidget);
      expect(kept, (first, pages.last));
    });
  }
}