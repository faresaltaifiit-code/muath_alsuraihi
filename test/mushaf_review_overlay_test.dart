import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_manifest.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_review_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';

class _TestInk extends CustomPainter {
  _TestInk({this.dark = false});
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(dark ? Colors.black : Colors.white, BlendMode.src);
    canvas.drawRect(const Rect.fromLTRB(20, 160, 40, 180), Paint()..color = dark ? Colors.white : Colors.black);
  }
  @override
  bool shouldRepaint(_TestInk oldDelegate) => oldDelegate.dark != dark;
}

void main() {
  for (final dark in [false, true]) {
   for (final color in [MushafReviewColor.gold, MushafReviewColor.green, MushafReviewColor.pink]) {
  testWidgets('highlight $color preserves ${dark ? 'light' : 'dark'} ink', (tester) async {
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash, media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), markers: [marker]);
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(10, 80, 20, 90)), verified: true);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: RepaintBoundary(
      key: const ValueKey('capture'), child: SizedBox(width: 200, height: 200,
      child: MushafReviewOverlay(page: 1, markerPage: page,
        geometry: MushafReviewPageGeometry(page: 1, sourceHash: hash, words: [word]),
        marks: [MushafReviewMark(page: 1, surah: 1, verse: 1, word: 1, color: color)],
        onWord: (word, point) {}, child: CustomPaint(painter: _TestInk(dark: dark)))))))));
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('capture')));
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final result = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      image.dispose();
      return result;
    });
    List<int> pixel(int x, int y) => bytes!.sublist((y * 200 + x) * 4, (y * 200 + x) * 4 + 4);
    final ink = dark ? [255, 255, 255] : [0, 0, 0];
    final background = dark ? [0, 0, 0] : [255, 255, 255];
    expect(pixel(30, 170).take(3), ink);
    expect(pixel(19, 170).take(3), isNot(background));
  });
   }
  }
  test('every page has its words, and no sound is packed twice', () {
    final hashes = jsonDecode(File('assets/data/mushaf-review-hashes.json').readAsStringSync())['files'] as Map;
    final files = Directory('assets/mushaf-review-words').listSync().whereType<File>().toList();
    expect(files, hasLength(604));
    var total = 0;
    for (final file in files) {
      final bytes = file.readAsBytesSync();
      total += bytes.length;
      expect(sha256.convert(bytes).toString(), hashes[file.uri.pathSegments.last.split('.').first]);
    }
    expect(total, lessThan(56 * 1000 * 1000));
    expect(Directory('assets/audio').listSync().where((f) => f.path.endsWith('.caf')), isEmpty);
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains('notification-sounds')));
  });
  testWidgets('experimental data loads only geometrically screened words', (tester) async {
    final pages = await tester.runAsync(() async => [
      await ExperimentalReviewGeometryStore.instance.load(1),
      await ExperimentalReviewGeometryStore.instance.load(3),
    ]);
    final first = pages![0];
    final third = pages[1];
    expect(first?.words.length, 28);
    expect(third?.words.length, 126);
    expect(third?.words.any((w) => w.id == '2:6:3'), isTrue);
    expect(third?.words.any((w) => w.id == '2:9:8'), isFalse);
  });
  testWidgets('only verified and source-matched words respond to long press', (tester) async {
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash,
      media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), markers: [marker]);
    var selected = '';
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(10, 80, 20, 90)), verified: true);
    Future<void> render(bool verified, String sourceHash) => tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 200, height: 200,
        child: MushafReviewOverlay(page: 1, markerPage: page,
          geometry: MushafReviewPageGeometry(page: 1, sourceHash: sourceHash,
            words: [MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
              path: word.path, verified: verified)]),
          marks: const [], penEnabled: true, onWord: (value, _) => selected = value.id,
          child: const ColoredBox(color: Colors.white)))))));
    await render(true, hash);
    final origin = tester.getTopLeft(find.byType(MushafReviewOverlay));
    await tester.longPressAt(origin + const Offset(30, 170));
    expect(selected, '1:1:1');
    selected = '';
    await render(false, hash);
    await tester.longPressAt(origin + const Offset(30, 170));
    expect(selected, isEmpty);
    await render(true, 'incorrect');
    await tester.longPressAt(origin + const Offset(30, 170));
    expect(selected, isEmpty);
  });

  testWidgets('review hit testing follows the viewer at 300% in pen mode', (tester) async {
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash,
      media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), markers: [marker]);
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(10, 80, 20, 90)), verified: true);
    var presses = 0;
    final controller = TransformationController(Matrix4.identity()..scaleByDouble(3, 3, 1, 1));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 200, height: 200, child: GestureDetector(
        onTap: null, child: InteractiveViewer(
          transformationController: controller, minScale: 1, maxScale: 3,
          child: MushafReviewOverlay(page: 1, markerPage: page,
            geometry: MushafReviewPageGeometry(page: 1, sourceHash: hash, words: [word]),
            marks: const [], penEnabled: true, onWord: (word, point) => presses++, child: const ColoredBox(color: Colors.white)),
        )))))));
    final origin = tester.getTopLeft(find.byType(InteractiveViewer));
    // The word's untransformed centre is (30,170); shift the test viewport
    // vertically so that its 300% transformed centre remains visible.
    controller.value = Matrix4.identity()..translateByDouble(0, -400, 0, 1)..scaleByDouble(3, 3, 1, 1);
    await tester.pump();
    await tester.longPressAt(origin + const Offset(90, 110));
    expect(presses, 1);
    await tester.tapAt(origin + const Offset(90, 110));
    expect(presses, 2);
  });

  testWidgets('drag selects multiple words only when pen is enabled', (tester) async {
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash,
      media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), markers: [marker]);
    final words = [for (var i = 0; i < 2; i++)
      MushafReviewWordGeometry(surah: 1, verse: 1, word: i + 1, verified: true,
        path: Path()..addRect(Rect.fromLTRB(10 + i * 15, 80, 20 + i * 15, 90)))];
    final selected = <String>{};
    var starts = 0, ends = 0;
    Future<void> mount(bool enabled) => tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Center(child: SizedBox(width: 200, height: 200, child: MushafReviewOverlay(
        page: 1, markerPage: page, geometry: MushafReviewPageGeometry(page: 1, sourceHash: hash, words: words),
        marks: const [], penEnabled: enabled, onStrokeStart: () => starts++, onStrokeEnd: () => ends++,
        onWord: (word, point) => selected.add(word.id), child: const ColoredBox(color: Colors.white)))))));
    await mount(false);
    var origin = tester.getTopLeft(find.byType(MushafReviewOverlay));
    await tester.longPressAt(origin + const Offset(30, 170));
    expect(selected, isEmpty);
    await mount(true);
    origin = tester.getTopLeft(find.byType(MushafReviewOverlay));
    final gesture = await tester.startGesture(origin + const Offset(30, 170));
    await gesture.moveTo(origin + const Offset(60, 170));
    await gesture.up();
    expect(selected, {'1:1:1', '1:1:2'});
    expect((starts, ends), (1, 1));
  });
}
