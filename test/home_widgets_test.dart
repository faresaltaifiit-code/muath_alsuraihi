import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the Khatma widget has no days without an active plan', () async {
    final plan = await KhatmaStore.load();
    expect(plan.widgetDays(), isEmpty);
    await plan.start(1);
    expect(plan.widgetDays(), isNotEmpty);
    await plan.markPagesRead([for (var page = 1; page <= 604; page++) page]);
    expect(plan.widgetDays(), isEmpty);
    plan.dispose();
  });

  test('each widget day equals what the app shows when opened that day', () async {
    var now = DateTime(2026, 12, 30, 21, 40);
    final plan = await KhatmaStore.load(now: () => now);
    await plan.start(5);
    await plan.markPagesRead([1, 2, 3]);
    final days = plan.widgetDays();
    expect(days, hasLength(14));
    expect(days.first['read'], 3);
    expect(days.first['target'], plan.todayTarget);
    for (var offset = 0; offset < days.length; offset++) {
      now = DateTime(2026, 12, 30 + offset, 9);
      expect(days[offset]['start'], DateTime(2026, 12, 30 + offset).millisecondsSinceEpoch / 1000);
      expect(days[offset]['read'], plan.todayRead, reason: 'day $offset');
      expect(days[offset]['target'], plan.todayTarget, reason: 'day $offset');
    }
    plan.dispose();
  });

  test('the widgets get the sunrise between fajr and dhuhr, with no iqama', () {
    const service = PrayerTimesService();
    final days = [for (var day = 21; day < 28; day++) service.dayFor(DateTime(2026, 12, day), latitude: 21.5, longitude: 39.17)];
    final rows = PrayerTimesProvider.widgetTimes(days, (_, _) => const Duration(minutes: 25));
    expect(rows, hasLength(42));
    expect([for (final row in rows.take(6)) row['name']], ['الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء']);
    expect(rows[1]['adhan'], days.first.sunrise!.millisecondsSinceEpoch / 1000);
    for (final row in rows) {
      expect((row['iqama'] as double) - (row['adhan'] as double), row['name'] == 'الشروق' ? 0 : 1500);
    }
    // Sorted by time, so the widget takes them in order.
    final times = [for (final row in rows) row['adhan'] as double];
    expect(times, [...times]..sort());
    final swift = File('tooling/ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    expect(swift, contains('name == "الشروق"'));
    // No widget passes over it, and the next adhan stands where the iqama would.
    expect(swift, isNot(contains('isSunrise == true ? entry.following')));
    expect(swift, contains('time(prayer.isSunrise ? "نهاية الفجر" : "الأذان", prayer.adhan)'));
    expect(swift, contains(r'time("أذان \(next.name)", next.adhan)'));
  });

  test('widget taps reach their own pages, also twice in a row', () {
    PrayerNotificationEvents.takePendingAction();
    for (final (payload, action) in [
      ('open_prayer_times', PrayerNotificationAction.openPrayerTimes),
      ('open_khatma', PrayerNotificationAction.openKhatma),
    ]) {
      for (var tap = 0; tap < 2; tap++) {
        PrayerNotificationEvents.handleNativeEvent({'payload': payload, 'eventId': 'widget|$payload|$tap'});
        expect(PrayerNotificationEvents.takePendingAction(), action);
      }
    }
  });

  test('native code sends the payloads and data names that Dart uses', () {
    final scene = File('tooling/ios/MuathSceneDelegate.swift').readAsStringSync();
    final app = File('tooling/ios/AppDelegate.swift').readAsStringSync();
    final star = File('tooling/ios/PrayerWidget/StarWidgets.swift').readAsStringSync();
    for (final payload in ['open_prayer_times', 'open_khatma']) { expect(scene, contains('"$payload"')); }
    for (final page in ['prayer', 'khatma']) {
      expect(scene, contains('case "$page"'));
      expect(star, contains('moeen-widget://$page'));
    }
    for (final name in ['savePrayerSnapshot', 'saveKhatmaSnapshot', 'PrayerStarWidget', 'KhatmaStarWidget']) {
      expect(app, contains('"$name"'));
    }
    final kotlin = File('android/app/src/main/kotlin/com/faresaltaifi/muath_alsuraihi/StarWidgets.kt');
    if (!kotlin.existsSync()) return;
    for (final name in ['savePrayerSnapshot', 'saveKhatmaSnapshot', 'open_prayer_times', 'open_khatma']) {
      expect(kotlin.readAsStringSync(), contains('"$name"'));
    }
  });

  test('the iOS build ships the star widgets with the app fonts and no Flutter deep links', () {
    final ruby = File('tooling/ios/add_prayer_widget.rb').readAsStringSync();
    final plist = File('tooling/ios/PrayerWidget/Info.plist').readAsStringSync();
    final star = File('tooling/ios/PrayerWidget/StarWidgets.swift').readAsStringSync();
    expect(ruby, contains("new_file('StarWidgets.swift')"));
    for (final font in ['Amiri-Bold', 'Tajawal-Bold', 'Tajawal-Medium']) {
      expect(File('assets/fonts/$font.ttf').existsSync(), isTrue);
      expect(ruby, contains('$font.ttf'));
      expect(plist, contains('<string>$font.ttf</string>'));
      expect(star, contains('"$font"'));
    }
    expect(File('tooling/ios/configure_carplay.py').readAsStringSync(), contains("info['FlutterDeepLinkingEnabled'] = False"));
  });

  test('the lock screen widgets use the app fonts and say what their time is', () {
    final swift = File('tooling/ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    // Only symbols take a system font.
    expect(swift, isNot(contains('weight: .bold')));
    expect(swift, isNot(contains('weight: .semibold')));
    // A bare «7:23» was read as an hour of the day.
    expect('timerInterval:'.allMatches(swift), hasLength(1));
    expect(swift, contains('Text("باقي ") + timer(entry, target)'));
    for (final kind in ['PrayerCountdownWidget', 'PrayerProgressWidget']) {
      final widget = swift.substring(swift.indexOf('struct $kind: Widget'));
      expect(widget.substring(0, widget.indexOf('supportedFamilies')), contains('PrayerProvider(words: true)'));
    }
  });

  test('the verses of the widgets are letter for letter from the Mushaf text', () {
    final swift = File('tooling/ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    final surahs = {for (final page in fullMushafCatalog.pages) for (final range in page.ranges) range.name: range.surah};
    // The pause signs, and the shadda that joins a word to the one before it.
    String plain(String text) => text.replaceAll(RegExp('[\u06d6-\u06dc\u06de\u06e9]'), '').replaceAll(RegExp(' +'), ' ');
    final mushaf = <String, String>{};
    for (final line in File('assets/data/quran-uthmani.txt').readAsLinesSync()) {
      final parts = line.split('|');
      if (parts.length == 3) mushaf['${parts[0]}|${parts[1]}'] = plain(parts[2]);
    }
    for (final (name, next, count) in [('quranSupplications', 'supplications', 30), ('supplications', 'remembrance', 30),
      ('remembrance', 'verses', 15), ('verses', null, 40)]) {
      final from = swift.substring(swift.indexOf('case .$name:'));
      final part = from.substring(0, from.indexOf(next == null ? 'func item' : 'case .$next:'));
      final items = RegExp(r'\("([^"]+)", "([^"]+)"\)').allMatches(part).toList();
      expect(items, hasLength(count), reason: name);
      expect({for (final m in items) m[1]}, hasLength(count), reason: name);
      if (name == 'supplications' || name == 'remembrance') continue;
      for (final m in items) {
        final source = RegExp(r'^(.+): (\d+)( • مقتطف)?$').firstMatch(m[2]!)!;
        final ayah = mushaf['${surahs[source[1]!.replaceFirst('إبراهيم', 'ابراهيم')]}|${source[2]}']!;
        final words = m[1]!.split(' '), all = ayah.split(' ');
        final found = [for (var i = 0; i + words.length <= all.length; i++) i].where((i) {
          final first = all[i].replaceFirst(RegExp('(?<=^.[\u064e\u0650\u064f]?)\u0651'), '');
          return first == words.first && all.sublist(i + 1, i + words.length).join(' ') == words.skip(1).join(' ');
        });
        expect(found, isNotEmpty, reason: m[0]);
        expect(words.length == all.length, source[3] == null, reason: m[0]);
      }
    }
  });

  test('widgets already placed by users keep their kinds', () {
    final swift = File('tooling/ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    for (final kind in ['PrayerWidget', 'HijriWidget', 'PrayerCountdownWidget', 'DuaWidget', 'SelectedDuaWidget',
      'DhikrWidget', 'VerseWidget', 'PrayerProgressWidget', 'PrayerTimesWidget']) {
      expect(swift, contains('let kind = "$kind"'));
    }
    expect(swift, isNot(matches(RegExp('[٠-٩]'))));
  });
}
