import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_ayah_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_ayah_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_marker_preview.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_review_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

int made = 0;

class Page extends StatefulWidget {
  const Page({super.key});
  @override
  State<Page> createState() => _PageState();
}

class _PageState extends State<Page> {
  @override
  void initState() {
    super.initState();
    made++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a page is made once while its ayahs and words load', (tester) async {
    late MushafMarkerGeometry markers;
    late MushafAyahGeometry ayahs;
    late MushafReviewPageGeometry? words;
    await tester.runAsync(() async {
      markers = await MushafMarkerGeometry.load();
      ayahs = await MushafAyahGeometry.load();
      words = await ExperimentalReviewGeometryStore.instance.load(3);
    });
    expect(words, isNotNull);
    made = 0;
    final markerFuture = Future.value(markers);
    final ayahFuture = Future.value(ayahs);
    Widget page({MushafReviewPageGeometry? words, bool drawn = false}) => MaterialApp(
          home: MushafReviewOverlay(
            page: 3, markerPage: markers.pages[3], geometry: words, marks: const [],
            onWord: (_, _) {},
            child: MushafMarkerPreview(
              page: 3, geometry: markerFuture, surah: 2, verse: 6,
              rendererReady: drawn, onMarkerTap: (_) {},
              child: MushafAyahOverlay(
                page: 3, markers: markerFuture, geometry: ayahFuture,
                ready: true, surah: 2, ayah: 6, child: const Page(),
              ),
            ),
          ),
        );
    await tester.pumpWidget(page());
    await tester.pump();
    await tester.pumpWidget(page(words: words, drawn: true));
    await tester.pump();
    await tester.pumpWidget(page());
    expect(made, 1);
  });

  test('highlights are read again only after a change', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MushafReviewMarkStore(await SharedPreferences.getInstance());
    expect(identical(store.read(), store.read()), isTrue);
    const mark = MushafReviewMark(page: 3, surah: 2, verse: 6, word: 1, color: MushafReviewColor.gold);
    await store.save(mark);
    expect(store.read().single.id, mark.id);
    await store.remove(mark.id);
    expect(store.read(), isEmpty);
  });

  testWidgets('a page settles soon after the finger leaves', (tester) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    await tester.pumpWidget(MaterialApp(home: PageView(
      controller: pages,
      physics: const MushafPagePhysics(),
      children: const [Text('1'), Text('2'), Text('3')],
    )));
    await tester.fling(find.byType(PageView), const Offset(-200, 0), 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(pages.page, closeTo(1, .01));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
  });
}
