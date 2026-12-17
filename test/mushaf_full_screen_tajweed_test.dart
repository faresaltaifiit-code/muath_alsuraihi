import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_appearance.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_content_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_lines.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_tajweed.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_appearance_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const phone = Size(393, 750);

  test('every page except the two opening pages has fifteen lines', () {
    expect(MushafLines.of(1), isNull);
    expect(MushafLines.of(2), isNull);
    expect(MushafLines.of(0), isNull);
    expect(MushafLines.of(605), isNull);
    for (var page = 3; page <= 604; page++) {
      final cuts = MushafLines.of(page)!.cuts;
      expect(cuts, hasLength(14), reason: 'page $page');
      var last = 0.0;
      for (final cut in cuts) {
        expect(cut.length.isEven, isTrue);
        for (var i = 1; i < cut.length; i += 2) {
          expect(cut[i], greaterThan(last), reason: 'page $page');
          if (i > 1) expect(cut[i - 1], greaterThan(cut[i - 3]));
        }
        last = [for (var i = 1; i < cut.length; i += 2) cut[i]]
            .reduce((a, b) => a > b ? a : b);
      }
    }
  });

  test('the lines fill a tall screen and the letters keep their size',
      () async {
    final markers = await MushafMarkerGeometry.load();
    for (var page = 3; page <= 604; page++) {
      final bounds = mushafSafeFitBounds[page]!;
      final info = markers.pages[page]!;
      final place = info.placement(phone, readingBounds: bounds)!;
      final wide = info.placement(Size(phone.width, 400), readingBounds: bounds)!;
      expect(wide.extra, 0, reason: 'nothing to share on page $page');
      expect(place.extra, greaterThan(10), reason: 'page $page');
      expect(place.extra, lessThanOrEqualTo(140));

      final canvas = info.body == null ? place.source.height : info.body!.height + 44;
      final used = (canvas + place.extra) * place.scale;
      expect(used, lessThanOrEqualTo(phone.height), reason: 'page $page');
      expect(place.scale, closeTo(phone.width / place.source.width, .001),
          reason: 'the width still sets the size of the letters');

      // Every ayah mark stays on the screen, in the order of the page.
      for (final marker in info.markers) {
        final rect = info.project(marker, phone, readingBounds: bounds);
        if (rect == null) continue;
        expect(rect.top, greaterThanOrEqualTo(0), reason: 'page $page');
        expect(rect.bottom, lessThanOrEqualTo(phone.height));
        expect(rect.width, closeTo(marker.pdfRect.width * place.scale, .001));
        expect(info.hitTest(rect.center, phone, readingBounds: bounds), marker);
      }
    }
  });

  test('a whole line moves together and the colour behind it follows', () {
    final lines = MushafLines.of(3)!;
    const extra = 70.0;
    expect(lines.shiftAt(Offset(150, lines.cuts.first[1] - 5), extra), -35);
    expect(lines.shiftAt(Offset(150, lines.cuts.last[1] + 5), extra), 35);
    var last = double.negativeInfinity;
    for (var y = 60.0; y < 480; y += 1) {
      final near = lines.smoothShift(y, extra);
      expect(near, greaterThan(last));
      last = near;
      expect((near - lines.shiftAt(Offset(150, y), extra)).abs(), lessThan(6));
    }
  });

  test('the zoomed page can still be moved to its first and last line', () {
    final geometry = MushafPageGeometry(3, phone, source: mushafSafeFitBounds[3]);
    expect(geometry.renderedArt.top, greaterThanOrEqualTo(0));
    expect(geometry.renderedArt.height, greaterThan(phone.height * .95));
    // The full printed page is not changed.
    final full = MushafPageGeometry(3, phone);
    expect(full.renderedArt.height, closeTo(full.art.height * full.fit, .001));
  });

  test('each page has its verified tajweed file', () {
    final list = jsonDecode(
            File('assets/data/mushaf-tajweed-hashes.json').readAsStringSync())
        as Map<String, dynamic>;
    final files = (list['files'] as Map).cast<String, String>();
    expect(files, hasLength(604));
    for (final entry in files.entries) {
      final bytes =
          File('assets/mushaf-tajweed/${entry.key}.tjw').readAsBytesSync();
      expect(sha256.convert(bytes).toString(), entry.value);
      final data = zlib.decode(bytes.sublist(4));
      expect(data.length,
          (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]);
      expect(ascii.decode(data.sublist(0, 4)), 'TJW1');
      expect(data[4], inInclusiveRange(1, MushafTajweedRule.values.length));
    }
  });

  test('the legend shows the colours that the pages are drawn with', () {
    const base = 'packages/mushaf_vector_view';
    final native = [
      '$base/ios/Classes/MushafTajweed.swift',
      '$base/android/src/main/kotlin/com/faresaltaifi/mushaf_vector_view/MushafTajweed.kt',
    ].map(File.new).where((file) => file.existsSync());
    expect(native, isNotEmpty);
    for (final file in native) {
      final found = RegExp(r'\((\d+), (\d+), (\d+)\)')
          .allMatches(file.readAsStringSync())
          .map((m) => Color.fromARGB(255, int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)))
          .toList();
      expect(found, [
        for (final rule in MushafTajweedRule.values) rule.onLight,
        for (final rule in MushafTajweedRule.values) rule.onDark,
      ], reason: file.path);
    }
  });

  testWidgets('tajweed has one switch, and its colours are explained when on',
      (tester) async {
    bool? chosen;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMushafAppearancePicker(
                context, MushafAppearance.ivory,
                onTajweed: (value) => chosen = value),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('تلوين التجويد'), findsOneWidget);
    expect(find.text('قلقلة'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('mushaf-tajweed-switch')));
    await tester.pumpAndSettle();
    expect(chosen, isTrue);
    for (final rule in MushafTajweedRule.values) {
      expect(find.text(rule.label), findsOneWidget);
    }
  });
}
