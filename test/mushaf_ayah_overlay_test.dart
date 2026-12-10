import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_ayah_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_ayah_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('candidate selection is guarded and tap outside retains reader gesture', (tester) async {
    final data = await tester.runAsync(() async =>
      (await MushafMarkerGeometry.load(), await MushafAyahGeometry.load()));
    final markers = data!.$1;
    final geometry = data.$2;
    final markerFuture = Future.value(markers);
    final geometryFuture = Future.value(geometry);
    final key = GlobalKey();
    var taps = 0;
    (int, int)? selected;
    Future<void> build(bool ready) async {
      await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(
        key: key, width: 382.677, height: 547.086,
        child: MushafAyahOverlay(page: 1, markers: markerFuture, geometry: geometryFuture,
          ready: ready, surah: 1, ayah: 3,
          onSelect: (s, a) => selected = (s, a),
          child: GestureDetector(behavior: HitTestBehavior.opaque,
            onTap: () => taps++, child: const ColoredBox(color: Colors.white)),
        ),
      ))));
      await tester.pumpAndSettle();
    }
    // Independent full-page ArtBox transform for an interior point of 1:3.
    final page = markers.pages[1]!;
    final source = page.art.inflate(2).intersect(page.media);
    const size = Size(382.677, 547.086);
    final scale = math.min(size.width / source.width, size.height / source.height);
    final target = Offset((size.width - source.width * scale) / 2 + (230 - source.left) * scale,
      (size.height - source.height * scale) / 2 + (250 - (page.media.bottom - source.bottom)) * scale);
    await build(false);
    await tester.tapAt(tester.getTopLeft(find.byKey(key)) + target);
    expect(selected, isNull);
    expect(taps, 1);
    await build(true);
    await tester.tapAt(tester.getTopLeft(find.byKey(key)) + target);
    expect(selected, (1, 3));
    selected = null;
    // Shared x=198 boundary of 1:3 and 1:4 must not guess either verse.
    final boundary = Offset((size.width - source.width * scale) / 2 + (198 - source.left) * scale,
      (size.height - source.height * scale) / 2 + (250 - (page.media.bottom - source.bottom)) * scale);
    await tester.tapAt(tester.getTopLeft(find.byKey(key)) + boundary);
    expect(selected, isNull);
    await tester.tapAt(tester.getTopLeft(find.byKey(key)) + const Offset(5, 5));
    expect(taps, greaterThanOrEqualTo(2));
  });
}
