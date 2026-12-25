import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/home/presentation/living_brand.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:muath_alsuraihi/widgets/app_design_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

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
    for (final gone in ['ابدأ القراءة', 'أكمل القراءة', 'ابدأ الاستماع', 'تابع الاستماع',
      'القرآن الكريم', 'ختمتي', 'ورد اليوم']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    await tester.pumpWidget(const SizedBox());
  });

  for (final (width, scale) in [(440.0, 1.0), (320.0, 1.0), (375.0, 2.0)]) {
    testWidgets('home sections fit a $width pt phone at text $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final player = PlayerProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider(create: (_) => PrayerTimesProvider()),
            ChangeNotifierProvider(create: (_) => RecitationsProvider()),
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
            home: const HomeScreen(),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final order = [
        for (final part in [find.byKey(const ValueKey('home-dates')), find.text('تسميع'),
          find.text('مِشكاة رمضان'), find.byKey(const ValueKey('day-card'))]) top(part),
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
      await tester.tap(find.text('تسميع'));
      await settle();
      expect(find.byType(TasmeeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }

  testWidgets('a light passes over the mark and the name, and rests with less motion', (tester) async {
    Future<void> show({required bool still}) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: const Directionality(textDirection: TextDirection.rtl,
                child: Scaffold(body: Center(child: SizedBox(width: 260, child: LivingBrand())))),
          ),
        ));
    await show(still: false);
    final light = find.byKey(const ValueKey('brand-light'));
    final mark = tester.getRect(find.byType(BrandMark)), name = tester.getRect(find.byType(AppNameText));
    expect(tester.getRect(light), mark);
    for (final moment in [1000, 1200, 800, 1500]) {
      await tester.pump(Duration(milliseconds: moment));
      expect(tester.takeException(), isNull);
      // Only light moves.
      expect(tester.getRect(find.byType(AppNameText)), name);
    }
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
    await show(still: true);
    expect(light, findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.getRect(find.byType(AppNameText)), name);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
