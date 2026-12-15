import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ListenedPlayer extends PlayerProvider {
  int resumed = 0;

  @override
  SurahModel? get lastSurah => SurahModel.fromJson(const {
    'number': 1,
    'name': 'الفاتحة',
    'duration_seconds': 45,
  });

  @override
  Duration get lastPosition => const Duration(seconds: 12);

  @override
  Future<void> resumeLast({bool Function()? shouldAutoplay}) async => resumed++;
}

void main() {
  testWidgets('home header shows the app identity', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PlayerProvider()),
          ChangeNotifierProvider(create: (_) => PrayerTimesProvider()),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('رفيقك في الطاعة'), findsOneWidget);
    expect(find.text('مُعين المسلم'), findsOneWidget);
    expect(find.text('القارئ'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (width, scale) in [(440.0, 1.0), (320.0, 1.0), (375.0, 2.0)]) {
    testWidgets('home sections fit a $width pt phone at text $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'qcf4_last_page': 17});
      final plan = await KhatmaStore.load();
      await plan.start(29);
      plan.dispose();
      final player = _ListenedPlayer();
      var khatma = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider(create: (_) => PrayerTimesProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: HomeScreen(onOpenKhatma: () => khatma++),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      for (final text in [
        'القرآن الكريم', 'المصحف', 'التلاوات', 'ختمتي', 'تسميع',
        'زادك اليومي', 'زاد المسلم', 'اتجاه القبلة', 'المحتوى المختار',
        'أكمل القراءة', 'ورد اليوم', '0 من 21 صفحة',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.tap(find.text('سورة الفاتحة'));
      expect(player.resumed, 1);
      await tester.tap(find.text('ختمتي'));
      expect(khatma, 1);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }
}
