import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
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

  test('widgets already placed by users keep their kinds', () {
    final swift = File('tooling/ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    for (final kind in ['PrayerWidget', 'HijriWidget', 'PrayerCountdownWidget', 'DuaWidget', 'SelectedDuaWidget',
      'DhikrWidget', 'VerseWidget', 'PrayerProgressWidget', 'PrayerTimesWidget']) {
      expect(swift, contains('let kind = "$kind"'));
    }
    expect(swift, isNot(matches(RegExp('[٠-٩]'))));
  });
}
