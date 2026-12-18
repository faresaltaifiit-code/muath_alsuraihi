import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_verse_search.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';
import 'package:muath_alsuraihi/features/search/presentation/unified_search_screen.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';

class _Recitations extends RecitationsProvider {
  @override
  List<SurahModel> get surahs => [
        SurahModel.fromJson(const {'number': 18, 'name': 'الكهف'}),
      ];
}

void main() {
  test('surahs are found by name, part of it, or number', () {
    List<int> numbers(String query) =>
        [for (final surah in searchSurahs(query)) surah.number];
    expect(numbers('الكهف'), [18]);
    expect(numbers('سورة الكَهْف'), [18]);
    expect(numbers('كهف'), [18]);
    expect(numbers('١٨'), [18]);
    expect(numbers('آل عمران').first, 3);
    expect(numbers('ملك').first, 67);
    expect(numbers('115'), isEmpty);
    expect(numbers(''), isEmpty);
    final kahf = searchSurahs('الكهف').single;
    expect((kahf.page, kahf.ayahs), (293, 110));
  });

  testWidgets('the text of chosen ayahs is the licensed one', (tester) async {
    String source(String place) => File('assets/data/quran-uthmani.txt')
        .readAsLinesSync().firstWhere((line) => line.startsWith(place))
        .substring(place.length);
    await tester.runAsync(() async {
      final texts = await loadAyahTexts(const [
        MushafVerseRange(surah: 1, name: 'الفاتحة', firstVerse: 1, lastVerse: 7),
        MushafVerseRange(surah: 2, name: 'البقرة', firstVerse: 1, lastVerse: 5),
        MushafVerseRange(surah: 9, name: 'التوبة', firstVerse: 1, lastVerse: 1),
        MushafVerseRange(surah: 114, name: 'الناس', firstVerse: 1, lastVerse: 6),
      ]);
      expect(texts, hasLength(19));
      // The basmala is an ayah of Al-Fatihah only.
      expect(texts[(1, 1)], source('1|1|'));
      expect(texts[(2, 1)], 'الٓمٓ');
      expect(texts[(9, 1)], source('9|1|'));
      expect(texts[(114, 1)], startsWith('قُلْ'));
      expect(texts[(114, 6)], isNotEmpty);
      for (final text in texts.values) {
        expect(text, isNot(contains('|')));
        expect(text, isNot(contains(' \u06d6')));
      }
    });
  });

  testWidgets('one search finds surahs, ayahs and adhkar', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MushafIndexTarget? read;
    final recitations = _Recitations();
    addTearDown(recitations.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<RecitationsProvider>.value(
        value: recitations,
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      UnifiedSearchScreen(onRead: (target) => read = target),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> open() async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    await open();
    await type('الكهف');
    for (final text in [
      'اقرأ سورة الكهف', 'صفحة 293 · 110 آيات', 'استمع لسورة الكهف',
      'سمّع سورة الكهف', 'سورة الكهف · الآية 9',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    // Only what was chosen is shown.
    await tester.tap(find.text('الآيات').first);
    await tester.pumpAndSettle();
    expect(find.text('اقرأ سورة الكهف'), findsNothing);
    await tester.tap(find.text('سورة الكهف · الآية 9'));
    await tester.pumpAndSettle();
    expect((read!.page, read!.surah, read!.verse), (294, 18, 9));
    expect(find.byType(UnifiedSearchScreen), findsNothing);

    await open();
    for (final query in ['الكهف 10', '18:10']) {
      await type(query);
      expect(find.text('سورة الكهف · الآية 10'), findsOneWidget, reason: query);
    }
    // No recitation of it is available, so none is offered.
    await type('يس');
    expect(find.text('اقرأ سورة يس'), findsOneWidget);
    expect(find.text('استمع لسورة يس'), findsNothing);
    await type('أستغفر الله');
    expect(find.textContaining('أذكار بعد الصلاة · '), findsWidgets);
    await type('ظظظظ');
    expect(find.text('لا توجد نتائج'), findsOneWidget);
    await type('300');
    await tester.tap(find.text('صفحة 300'));
    await tester.pumpAndSettle();
    expect(read!.page, 300);
    expect(tester.takeException(), isNull);
  });
}
