import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_bell.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

const _week = 7;
// Sunday to Saturday.
final _days = [for (var day = 27; day < 27 + _week; day++) DateTime(2026, 12, day)];

/// Keeps the voice without a phone.
class _Voice extends PrayerNotificationsService {
  AdhanVoices? chosen;
  @override
  Future<void> setAdhanVoices(AdhanVoices voices) async => chosen = voices;
}

List<NotificationCandidate> _plan(PrayerAlert Function(PrayerName, DateTime)? alertFor) => buildPrayerCandidates(
      days: [for (final day in _days) const PrayerTimesService().dayFor(day, latitude: 21.4858, longitude: 39.1925)],
      iqamaDelays: const {}, preAdhanReminderMinutes: 10, firstOffset: 60, firstEnabled: false,
      firstId: 41100, limit: 41205, now: DateTime(2026, 12, 26), stableCalendarIds: true, alertFor: alertFor);

void main() {
  setUpAll(loadAppFonts);

  Future<PrayerTimesProvider> load([Map<String, Object> saved = const {}, _Voice? voice]) async {
    SharedPreferences.setMockInitialValues(saved);
    final prayers = PrayerTimesProvider(notificationsService: voice ?? _Voice());
    await prayers.load();
    addTearDown(prayers.dispose);
    return prayers;
  }

  test('every prayer has its adhan every day until it is changed', () async {
    final prayers = await load();
    expect(prayers.adhanVoices, const AdhanVoices(fajr: AdhanVoice.farouq, others: AdhanVoice.muath));
    for (final prayer in PrayerName.values) {
      expect(prayers.weekOf(prayer), List.filled(7, PrayerAlert.adhan));
    }
    final plan = _plan(prayers.alertFor);
    expect([for (final c in plan) c.toJson()], [for (final c in _plan(null)) c.toJson()]);
    expect(plan.where((c) => c.payload == 'open_adhan'), hasLength(28));
    expect(plan.where((c) => c.payload == 'open_adhan_fajr_farouq').map((c) => c.sound),
        List.filled(7, 'adhan_fajr_farouq_notification.caf'));
  });

  test('each day of a prayer is announced as it was chosen, and nothing else changes', () async {
    final prayers = await load();
    final week = List.filled(7, PrayerAlert.alert);
    week[DateTime.friday - 1] = PrayerAlert.adhan;
    week[DateTime.saturday - 1] = PrayerAlert.none;
    await prayers.chooseAlerts([PrayerName.dhuhr], week);

    final again = PrayerTimesProvider(notificationsService: _Voice());
    addTearDown(again.dispose);
    await again.load();
    expect(again.weekOf(PrayerName.dhuhr), week);
    expect(again.weekOf(PrayerName.asr), List.filled(7, PrayerAlert.adhan));

    final before = {for (final c in _plan(null)) c.id: c}, after = {for (final c in _plan(again.alertFor)) c.id: c};
    for (final day in _days) {
      for (final prayer in PrayerName.values) {
        final ids = [for (var kind = 0; kind < 3; kind++) 41100 + (day.weekday - 1) * 15 + prayer.index * 3 + kind];
        if (prayer == PrayerName.dhuhr && day.weekday == DateTime.saturday) {
          // Neither the reminder, nor the adhan, nor the iqama.
          for (final id in ids) { expect(after[id], isNull); }
          continue;
        }
        for (final id in ids) { expect(after[id]!.time, before[id]!.time); }
        final plain = prayer == PrayerName.dhuhr && day.weekday != DateTime.friday;
        final fajr = prayer == PrayerName.fajr;
        expect(after[ids[1]]!.sound, plain ? isNull : fajr ? 'adhan_fajr_farouq_notification.caf' : 'adhan_notification.caf');
        expect(after[ids[1]]!.payload, plain ? plainAdhanPayload : fajr ? 'open_adhan_fajr_farouq' : 'open_adhan');
        // Another voice does not bring the adhan back.
        expect(applyAdhanVoices(after[ids[1]]!, const AdhanVoices(fajr: AdhanVoice.nafis, others: AdhanVoice.nafis)).sound,
            plain ? isNull : 'adhan_nafis_notification.caf');
      }
    }
  });

  test("the phone's tone as a voice shows as an alert, and an adhan brings a voice", () async {
    final voice = _Voice();
    final prayers = await load({adhanVoicePreferenceKey: 'system'}, voice);
    expect(prayers.weekOf(PrayerName.fajr), List.filled(7, PrayerAlert.alert));
    await prayers.chooseAlerts([PrayerName.fajr], List.filled(7, PrayerAlert.adhan));
    // Fajr has a voice of its own: the others keep the phone's tone.
    expect(voice.chosen, const AdhanVoices(fajr: AdhanVoice.farouq, others: AdhanVoice.system));
    expect(prayers.weekOf(PrayerName.fajr), List.filled(7, PrayerAlert.adhan));
    expect(prayers.weekOf(PrayerName.isha), List.filled(7, PrayerAlert.alert));
    await prayers.chooseAlerts([PrayerName.asr], List.filled(7, PrayerAlert.adhan));
    expect(voice.chosen, const AdhanVoices());
    expect(prayers.weekOf(PrayerName.asr), List.filled(7, PrayerAlert.adhan));
    expect(prayers.weekOf(PrayerName.isha), List.filled(7, PrayerAlert.alert));
  });

  test('the first adhan of Friday can be plain', () {
    final days = [for (final day in _days) const PrayerTimesService().dayFor(day, latitude: 21.4858, longitude: 39.1925)];
    final first = buildFridayCandidates(days: days, firstAdhanMinutes: 60, firstEnabled: true, eveningEnabled: true,
        lastHourEnabled: true, now: DateTime(2026, 12, 26), plainFirst: true)['firstAdhan']!.single;
    expect((first.sound, first.payload), (null, plainAdhanPayload));
  });

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      testWidgets('the days are chosen on one page on $size ${theme.brightness}', (tester) async {
        final prayers = await load({'prayer_alerts_enabled': true});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ChangeNotifierProvider<PrayerTimesProvider>.value(
          value: prayers,
          child: MaterialApp(
            theme: theme,
            builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
            home: Scaffold(body: Center(child: PrayerBell(
                prayer: PrayerName.dhuhr, day: DateTime(2026, 12, 26), height: 41))),
          ),
        ));
        expect(find.text('أذان'), findsOneWidget);
        await tester.tap(find.byType(PrayerBell));
        await tester.pumpAndSettle();
        expect(find.text('معاذ السريحي'), findsOneWidget);
        await tester.tap(find.text('حسب اليوم'));
        await tester.pumpAndSettle();
        final scroll = tester.state<ScrollableState>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
        expect(scroll.position.maxScrollExtent, 0);
        await tester.tap(find.byKey(const ValueKey('day-6-none')));
        await tester.tap(find.byKey(const ValueKey('day-7-alert')));
        await tester.pump();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('بدون'), findsOneWidget);
        expect(prayers.weekOf(PrayerName.dhuhr), [
          for (var day = 1; day < 6; day++) PrayerAlert.adhan, PrayerAlert.none, PrayerAlert.alert]);
        expect(prayers.weekOf(PrayerName.asr), List.filled(7, PrayerAlert.adhan));

        // The same days for all, and the sheet opens on the days again.
        await tester.tap(find.byType(PrayerBell));
        await tester.pumpAndSettle();
        expect(find.text('السبت'), findsOneWidget);
        await tester.tap(find.text('طبّقه على كل الصلوات'));
        await tester.pumpAndSettle();
        for (final prayer in PrayerName.values) {
          expect(prayers.weekOf(prayer), prayers.weekOf(PrayerName.dhuhr));
        }
        expect(prayers.weekOf(PrayerName.fajr)[5], PrayerAlert.none);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 6));
      });
    }
  }
}
