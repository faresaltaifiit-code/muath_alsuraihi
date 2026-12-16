import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_verse_search.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MushafVerseSearchIndex index;

  setUpAll(() async {
    index = await MushafVerseSearchIndex.load(
      fullMushafCatalog,
    );
  });

  Future<void> openIndex(
    WidgetTester tester, {
    required Future<MushafVerseSearchIndex>
        Function() loader,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final target = await showMushafIndex(
                    context,
                    catalog: fullMushafCatalog,
                    verseLoader: (_) => loader(),
                  );

                  if (target != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(
                      SnackBar(
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('page ${target.page}'),
                            Text('verse ${target.surah}:${target.verse}'),
                            Text('highlight ${target.highlightText}'),
                          ],
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Open index'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open index'));
    await tester.pumpAndSettle();
  }

  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets(
      'verse search opens correct page at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);

        addTearDown(
          () => tester.binding.setSurfaceSize(null),
        );

        var loads = 0;

        await openIndex(
          tester,
          loader: () async {
            loads++;
            return index;
          },
        );

        expect(loads, 0);

        await tester.enterText(
          find.byType(TextField),
          'الحي القيوم',
        );

        await tester.pumpAndSettle();

        expect(loads, 1);

        final result = find.byKey(
          const ValueKey('mushaf_verse_2_255'),
        );

        await tester.scrollUntilVisible(
          result,
          100,
          scrollable: find.descendant(
            of: find.byKey(
              const ValueKey('mushaf_index_results'),
            ),
            matching: find.byType(Scrollable),
          ),
        );

        expect(result, findsOneWidget);

        final original = index.verses.singleWhere(
          (v) => v.surah == 2 && v.verse == 255,
        );

        expect(
          find.descendant(
            of: result,
            matching: find.text(original.displayWords.join(' ')),
          ),
          findsOneWidget,
        );

        // A long ayah is taller than a phone on its side.
        await tester.ensureVisible(find.text('البقرة · 255'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('البقرة · 255'));
        await tester.pumpAndSettle();

        expect(tester.testTextInput.isVisible, isFalse);
        expect(find.byType(TextField), findsNothing);
        expect(find.text('page 42'), findsOneWidget);
        expect(find.text('verse 2:255'), findsOneWidget);
        expect(find.text('highlight true'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the count, the clear button and the close button', (tester) async {
    await openIndex(tester, loader: () async => index);
    expect(find.byTooltip('مسح'), findsNothing);
    await tester.enterText(find.byType(TextField), 'الحي القيوم');
    await tester.pumpAndSettle();
    expect(find.text('آيتان'), findsOneWidget);
    await tester.tap(find.byTooltip('مسح'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf_verse_count')), findsNothing);
    expect(find.textContaining('2:255'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets(
    'numeric verse lookup works without loading text',
    (tester) async {
      var loads = 0;

      await openIndex(
        tester,
        loader: () async {
          loads++;
          return index;
        },
      );

      await tester.enterText(
        find.byType(TextField),
        '2:255',
      );

      await tester.pumpAndSettle();

      expect(loads, 0);

      await tester.tap(
        find.text('سورة البقرة · الآية 255'),
      );

      await tester.pumpAndSettle();

      expect(find.text('page 42'), findsOneWidget);
      expect(find.text('verse 2:255'), findsOneWidget);
      expect(find.text('highlight true'), findsOneWidget);
    },
  );

  testWidgets(
    'search recovers after a loader failure',
    (tester) async {
      var attempts = 0;

      await openIndex(
        tester,
        loader: () async {
          attempts++;

          if (attempts == 1) {
            throw const FormatException(
              'Test load failure',
            );
          }

          return index;
        },
      );

      await tester.enterText(
        find.byType(TextField),
        'الحي القيوم',
      );

      await tester.pumpAndSettle();

      expect(
        find.text('تعذر تحميل البحث عن الآيات'),
        findsOneWidget,
      );

      await tester.tap(
        find.text('إعادة المحاولة'),
      );

      await tester.pumpAndSettle();

      expect(attempts, 2);

      expect(
        find.byKey(
          const ValueKey('mushaf_verse_2_255'),
        ),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
    },
  );
}
