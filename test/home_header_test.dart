import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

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

/// Riyadh, at a chosen moment.
Future<PrayerTimesProvider> _at(DateTime now) async {
  SharedPreferences.setMockInitialValues({
    'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض',
  });
  final provider = PrayerTimesProvider(clock: () => now);
  await provider.load();
  return provider;
}

void main() {
  setUpAll(loadAppFonts);
  test('al-Kahf is offered from maghrib on Thursday to maghrib on Friday', () async {
    const second = Duration(seconds: 1);
    final thursday = DateTime(2026, 12, 17), friday = DateTime(2026, 12, 18);
    Future<DateTime> maghrib(DateTime day) async => (await _at(day)).today!.timeFor(PrayerName.maghrib);
    Future<bool> shown(DateTime now) async => (await _at(now)).isKahfTime;
    final opens = await maghrib(thursday), closes = await maghrib(friday);
    expect(await shown(opens.subtract(second)), isFalse);
    expect(await shown(opens), isTrue);
    expect(await shown(friday), isTrue);
    expect(await shown(closes.subtract(second)), isTrue);
    expect(await shown(closes), isFalse);
    for (final day in [14, 15, 16, 19, 20]) {
      expect(await shown(DateTime(2026, 12, day, 20)), isFalse, reason: '$day');
    }
    // No city yet.
    SharedPreferences.setMockInitialValues({});
    for (final (now, open) in [
      (DateTime(2026, 12, 17, 17), false), (DateTime(2026, 12, 17, 19), true),
      (DateTime(2026, 12, 18, 12), true), (DateTime(2026, 12, 18, 18), false),
    ]) {
      final provider = PrayerTimesProvider(clock: () => now);
      await provider.load();
      expect(provider.isKahfTime, open, reason: '$now');
    }
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('al-Kahf is a button on the card of Friday at $width and text $scale', (tester) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var opened = 0;
      for (final (day, open) in [(18, true), (19, false)]) {
        final prayers = await _at(DateTime(2026, 12, day, 10));
        await tester.pumpWidget(MultiProvider(
          key: ValueKey(day),
          providers: [
            ChangeNotifierProvider(create: (_) => PlayerProvider()),
            ChangeNotifierProvider.value(value: prayers),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(textDirection: TextDirection.rtl, child: child!),
            ),
            home: HomeScreen(onOpenKahf: () => opened++),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 100));
        final line = find.textContaining('سورة الكهف');
        expect(line, open ? findsOneWidget : findsNothing);
        if (open) {
          await tester.tap(line);
          expect(opened, 1);
          expect(find.descendant(of: find.byKey(const ValueKey('day-card')), matching: line),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        prayers.dispose();
      }
    });
  }

  test('the ayah above the Quran page is the licensed text', () {
    final screen = File('lib/features/home/presentation/home_screen.dart')
        .readAsStringSync();
    final shown = RegExp('﴿ (.+) ﴾').firstMatch(screen)!.group(1)!;
    final ayah = File('assets/data/quran-uthmani.txt')
        .readAsLinesSync()
        .firstWhere((line) => line.startsWith('73|4|'));
    expect(ayah.endsWith(shown), isTrue);
  });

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
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // No Khatma is running, so one is offered in place of the daily portion.
    expect(find.text('ابدأ القراءة'), findsOneWidget);
    expect(find.text('ورد اليوم'), findsNothing);
    // Nothing was listened to, so nothing waits to be resumed.
    expect(find.text('تابع الاستماع'), findsNothing);
    expect(find.text('ابدأ الاستماع'), findsOneWidget);
    expect(find.text('ختمتي'), findsOneWidget);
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
      var mushaf = 0;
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
            home: HomeScreen(onOpenKhatma: () => khatma++, onOpenMushaf: () => mushaf++),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      for (final text in [
        'القرآن الكريم', 'زادك اليومي',
        'أكمل القراءة', 'البقرة · صفحة 17', 'ورد اليوم', '0 من 21 صفحة',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('الفاتحة · 0:12'), findsOneWidget);
      await tester.tap(find.text('تابع الاستماع'));
      expect(player.resumed, 1);
      expect(find.byKey(const ValueKey('home-dates')), findsOneWidget);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final order = [
        top(find.byKey(const ValueKey('home-dates'))), top(find.text('أكمل القراءة')),
        top(find.text('القرآن الكريم')), top(find.text('ورد اليوم')),
      ];
      expect(order, [...order]..sort());

      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.tap(find.text('زادك اليومي'));
      await settle();
      // The adhkar open at once, with no page in between.
      expect(find.byType(AzkarScreen), findsOneWidget);
      expect(find.text('اتجاه القبلة'), findsNothing);
      await tester.pageBack();
      await settle();
      await tester.tap(find.text('القرآن الكريم'));
      await settle();
      for (final text in ['المصحف', 'تلاوات', 'ليالي رمضان 1446هـ', 'تسميع', 'ختمتي']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('ختمتي'));
      expect(khatma, 1);
      await tester.tap(find.text('المصحف'));
      await settle();
      expect(mushaf, 1);
      expect(find.text('ختمتي'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }
}
