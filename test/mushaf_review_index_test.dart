import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';

void main() {
  testWidgets('index returns the exact saved word reference', (tester) async {
    MushafIndexTarget? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        selected = await showMushafIndex(context, catalog: fullMushafCatalog,
          reviewMarks: const [MushafReviewMark(page: 3, surah: 2, verse: 6,
            word: 3, color: MushafReviewColor.red)]);
      }, child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final item = find.textContaining('علامات المراجعة');
    expect(item, findsOneWidget);
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect((selected?.page, selected?.surah, selected?.verse, selected?.word), (3, 2, 6, 3));
  });
}
