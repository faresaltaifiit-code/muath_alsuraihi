import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_verse_search.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MushafVerseSearchIndex index;

  setUpAll(() async {
    index = await MushafVerseSearchIndex.load(
      fullMushafCatalog,
    );
  });

  for (final size in [
    const Size(390, 844),
    const Size(1000, 600),
  ]) {
    testWidgets(
      'search, audio and khatma remain independent at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);

        addTearDown(
          () => tester.binding.setSurfaceSize(null),
        );

        SharedPreferences.setMockInitialValues({
          'qcf4_last_page': 150,
          'mushaf_reading_position': '{"page":150}',
        });

        final audioRequests = <int>[];
        final confirmed = <(int, int)>[];
        final pending = <(int, int)>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ProfessionalMushafScreen(
                catalog: fullMushafCatalog,
                initialKhatmaPage: 1,
                initialKhatmaRangeStart: 1,
                onExit: () {},
                verseLoader: (_) async => index,
                pageBuilder: (context, page) => Center(
                  child: Text('mock page $page'),
                ),
                onListen: (surah) async {
                  audioRequests.add(surah);
                  return null;
                },
                onReadingSessionChanged: (
                  first,
                  current,
                ) async {
                  pending.add((first, current));
                },
                onConfirmRead: (first, last) async {
                  confirmed.add((first, last));
                  return 'تم التسجيل';
                },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.text('تسجيل تقدمي · صفحة 1'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('استمع للسورة'));
        await tester.pumpAndSettle();

        expect(audioRequests, [1]);

        await tester.tap(find.byTooltip('البحث والفهرس'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField),
          'الحي القيوم',
        );

        await tester.pumpAndSettle();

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

        await tester.tap(result);
        await tester.pumpAndSettle();

        expect(
          find.text('تسجيل تقدمي · صفحة 42'),
          findsOneWidget,
        );

        expect(
          find.text('البقرة · صفحة 42 · الآية 255'),
          findsOneWidget,
        );
        expect(tester.testTextInput.isVisible, isFalse);

        expect(audioRequests, [1]);
        expect(confirmed, isEmpty);
        expect(pending.last, (42, 42));

        await tester.tap(
          find.byKey(
            const ValueKey('khatma_record_progress'),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.text('هل أتممت قراءة الصفحة 42؟'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(
            const ValueKey('khatma_confirm_range'),
          ),
        );

        await tester.pumpAndSettle();

        expect(confirmed, [(42, 42)]);
        expect(audioRequests, [1]);

        final prefs =
            await SharedPreferences.getInstance();

        expect(prefs.getInt('qcf4_last_page'), 150);

        expect(
          prefs.getString('mushaf_reading_position'),
          '{"page":150}',
        );

        expect(tester.takeException(), isNull);
      },
    );
  }
}