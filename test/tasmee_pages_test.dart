import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_furniture.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_page_view.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_pages.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all 604 pages hold every word of the Quran in its printed line',
    () async {
      final quran = TasmeeQuran(
        File('assets/data/quran-uthmani.txt').readAsBytesSync(),
        File('assets/data/tasmee-word-index.json').readAsStringSync(),
      );
      final geometry = await MushafMarkerGeometry.load();
      final words = <(int, int), Set<int>>{};
      final surahs = <int>[];
      for (var number = 1; number <= 604; number++) {
        final page = await TasmeePages.instance.load(number);
        expect(page, isNotNull, reason: 'Page $number');
        // The two opening pages are laid out apart.
        expect(page!.rows, hasLength(number > 2 ? 15 : 8), reason: '$number');
        final reading = <(int, int, int)>[];
        for (final (index, row) in page.rows.indexed) {
          switch (row) {
            case TasmeeSurahRow():
              surahs.add(row.surah);
              final below = page.rows[index + 1];
              expect(
                below is TasmeeBasmalaRow,
                row.surah != 1 && row.surah != 9,
              );
            case TasmeeBasmalaRow():
              expect(page.rows[index + 1], isA<TasmeeLineRow>());
            case TasmeeLineRow():
              for (final word in row.words) {
                reading.add((word.surah, word.ayah, word.word));
                expect(
                  words[(word.surah, word.ayah)] ??= {},
                  isNot(contains(word.word)),
                );
                words[(word.surah, word.ayah)]!.add(word.word);
                expect(tasmeePageOf(word.surah, word.ayah), number);
                expect(word.bounds.width, inInclusiveRange(1, 100));
                expect(word.bounds.height, inInclusiveRange(1, 46));
              }
              for (final (surah, ayah, _) in row.markers) {
                // The number stands after its ayah's last word.
                expect(
                  reading.where((w) => w.$1 == surah && w.$2 == ayah),
                  isNotEmpty,
                );
              }
          }
        }
        // From right to left and from top to bottom, the words keep their order.
        for (var i = 1; i < reading.length; i++) {
          final (a, b) = (reading[i - 1], reading[i]);
          final (int x, int y) = (
            a.$1 * 1000000 + a.$2 * 1000 + a.$3,
            b.$1 * 1000000 + b.$2 * 1000 + b.$3,
          );
          expect(y, greaterThan(x), reason: 'Page $number: $a then $b');
        }
        expect(
          page.rows.whereType<TasmeeLineRow>().expand((row) => row.markers),
          hasLength(geometry.pages[number]!.markers.length),
        );
        // Every sign of an ayah is printed, with its number.
        for (final role in [MushafPieceRole.star, MushafPieceRole.digit]) {
          expect(
            page.ayahOf.entries
                .where((entry) => entry.key.role == role)
                .map((entry) => entry.value)
                .toSet(),
            hasLength(page.markers.length),
            reason: 'Page $number',
          );
        }
      }
      expect(surahs, [for (var surah = 1; surah <= 114; surah++) surah]);
      for (var surah = 1; surah <= 114; surah++) {
        for (var ayah = 1; ayah <= quran.verseCount(surah); ayah++) {
          expect(words[(surah, ayah)], {
            for (var i = 1; i <= quran.wordCount(surah, ayah); i++) i,
          }, reason: '$surah:$ayah');
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test('the lines fit every screen, or scroll rather than overlap', () async {
    for (final number in [1, 2, 3, 350, 604]) {
      final page = (await TasmeePages.instance.load(number))!;
      for (final size in const [
        Size(292, 300),
        Size(362, 570),
        Size(402, 680),
        Size(740, 900),
        Size(800, 200),
      ]) {
        final layout = TasmeePageLayout.of(page, size);
        expect(layout.height, greaterThanOrEqualTo(size.height - .01));
        // No word leaves the screen, and none covers the line below it.
        var below = 0.0;
        for (final row in page.rows.whereType<TasmeeLineRow>()) {
          final middles = [
            for (final word in row.words) layout.rectOf(word).center.dy,
          ];
          for (final word in row.words) {
            final rect = layout.rectOf(word);
            expect(rect.left, greaterThanOrEqualTo(-.5), reason: '$number $size');
            expect(rect.right, lessThanOrEqualTo(size.width + .5));
            expect(rect.bottom, lessThanOrEqualTo(layout.height + 2));
          }
          final middle = middles.reduce((a, b) => a + b) / middles.length;
          expect(middle, greaterThan(below));
          below = middle + 8 * layout.place.scale;
        }
        // Touching a word or a number finds it.
        for (final word in page.words) {
          expect(layout.wordAt(layout.rectOf(word).center), isNotNull);
        }
        for (final (surah, ayah, _) in page.markers) {
          expect(
            layout.ayahAt(layout.markerOf(surah, ayah)!.center),
            (surah, ayah),
          );
        }
      }
    }
  });

  test('there is no page outside the Mushaf', () async {
    expect(await TasmeePages.instance.load(0), isNull);
    expect(await TasmeePages.instance.load(605), isNull);
    expect(arabicDigits(286), '٢٨٦');
  });
}
