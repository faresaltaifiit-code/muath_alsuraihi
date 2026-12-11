import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_manifest.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_review_overlay.dart';

void main() {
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
      art: const Rect.fromLTRB(0, 0, 100, 100), body: null, markers: [marker]);
    var selected = '';
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(10, 80, 20, 90)), verified: true);
    Future<void> render(bool verified, String sourceHash) => tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 200, height: 200,
        child: MushafReviewOverlay(page: 1, markerPage: page,
          geometry: MushafReviewPageGeometry(page: 1, sourceHash: sourceHash,
            words: [MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
              path: word.path, verified: verified)]),
          marks: const [], onWord: (value, _) => selected = value.id,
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

  testWidgets('review hit testing follows the viewer at 300% and preserves taps', (tester) async {
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash,
      media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), body: null, markers: [marker]);
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(10, 80, 20, 90)), verified: true);
    var presses = 0;
    var taps = 0;
    final controller = TransformationController(Matrix4.identity()..scaleByDouble(3, 3, 1, 1));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 200, height: 200, child: GestureDetector(
        onTap: () => taps++, child: InteractiveViewer(
          transformationController: controller, minScale: 1, maxScale: 3,
          child: MushafReviewOverlay(page: 1, markerPage: page,
            geometry: MushafReviewPageGeometry(page: 1, sourceHash: hash, words: [word]),
            marks: const [], onWord: (word, point) => presses++, child: const ColoredBox(color: Colors.white)),
        )))))));
    final origin = tester.getTopLeft(find.byType(InteractiveViewer));
    // The word's untransformed centre is (30,170); shift the test viewport
    // vertically so that its 300% transformed centre remains visible.
    controller.value = Matrix4.identity()..translateByDouble(0, -400, 0, 1)..scaleByDouble(3, 3, 1, 1);
    await tester.pump();
    await tester.longPressAt(origin + const Offset(90, 110));
    expect(presses, 1);
    await tester.tapAt(origin + const Offset(90, 110));
    expect(taps, 1);
  });
}
