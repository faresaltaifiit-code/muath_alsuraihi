import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/devotional_messages.dart';
import 'package:muath_alsuraihi/core/services/notification_catalog.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

void main() {
  test('each group cycles through 30 distinct messages deterministically', () {
    final start = DateTime.utc(2026, 12, 17);
    for (final group in Devotion.values) {
      final bodies = <String>{};
      final titles = <String>{};
      for (var index = 0; index < 30; index++) {
        final slot = index % 6;
        final offset = group == Devotion.salawat ? (index ~/ 6) * 7 + (slot < 2 ? 0 : 1) : index;
        final date = start.add(Duration(days: offset));
        final message = devotionalMessage(group, date, fridaySlot: slot);
        expect(message.title, isNotEmpty);
        titles.add(message.title);
        expect(bodies.add(message.body), isTrue);
        expect(devotionalMessage(group, date, fridaySlot: slot), message);
      }
      expect(bodies, hasLength(30));
      // One look at the title says which reminder it is.
      expect(titles, switch (group) {
        Devotion.morning => {'أذكار الصباح'},
        Devotion.evening => {'أذكار المساء'},
        Devotion.sleep => {'أذكار النوم'},
        Devotion.duha => {'صلاة الضحى'},
        Devotion.salawat => {'الصلاة على النبي ﷺ'},
        Devotion.qiyam => {qiyamTitle, istighfarTitle},
      });
      for (final body in bodies) {
        expect(body.split('\n').length, lessThanOrEqualTo(4), reason: body);
        expect(titles, isNot(contains(body.split('\n').first)), reason: body);
      }
    }
  });

  test('the Quran is recalled every other day after the Asr prayer, thirty days without repeating', () {
    final start = DateTime(2026, 12, 21);
    final days = [for (var i = 0; i < 30; i++) DateTime(start.year, start.month, start.day + i)];
    final messages = [for (final day in days) readingMessage(day)];
    for (var i = 1; i < messages.length; i++) { expect(messages[i] == null, messages[i - 1] != null); }
    expect(messages.nonNulls.toSet(), hasLength(15));
    expect({for (final message in messages.nonNulls) message.title}, {'قراءة القرآن'});
    final week = [for (final d in days.take(7)) PrayerDay(date: d, times: {
      for (final prayer in PrayerName.values) prayer: d.add(Duration(hours: [5, 12, 15, 18, 20][prayer.index]))})];
    final list = buildReadingCandidates(days: week, asrIqama: const Duration(minutes: 20), now: start);
    expect(list.length, inInclusiveRange(3, 4));
    for (final c in list) {
      expect((c.time.hour, c.time.minute), (15, 35));
      expect(c.payload, 'open_reading');
      expect(notificationScope(c.id), 'reading');
    }
    expect(File('tooling/ios/AppDelegate.swift').readAsStringSync(), contains('"open_reading"'));
    PrayerNotificationEvents.takePendingAction();
    PrayerNotificationEvents.handleNativeEvent({'payload': 'open_reading', 'eventId': 'reading-test'});
    expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openReading);
  });

  test('who asks for it hears the verse every Friday night, and both apps ship it', () {
    PrayerDay day(int offset) {
      final d = DateTime(2026, 12, 21 + offset);
      return PrayerDay(date: d, sunrise: d.add(const Duration(hours: 6)), times: {
        PrayerName.fajr: d.add(const Duration(hours: 5)),
        PrayerName.dhuhr: d.add(const Duration(hours: 12)),
        PrayerName.asr: d.add(const Duration(hours: 15)),
        PrayerName.maghrib: d.add(const Duration(hours: 18)),
        PrayerName.isha: d.add(const Duration(hours: 20)),
      });
    }
    final nights = [for (var i = 0; i < 31; i++) day(i)];
    List<NotificationCandidate> plan(int index, {bool verse = true}) => [
      for (var i = 0; i < 30; i++)
        ...buildNafilaCandidates(index: index, days: [nights[i], nights[i + 1]], now: DateTime(2026, 12, 20), verse: verse).take(1),
    ];
    // Nobody hears it without asking, and the morning prayer never recites.
    expect(plan(1, verse: false).where((c) => c.sound != null), isEmpty);
    expect(plan(0).where((c) => c.sound != null), isEmpty);
    final voiced = plan(1).where((c) => c.sound != null).toList();
    expect(voiced, hasLength(nights.take(30).where((d) => d.date.weekday == DateTime.thursday).length));
    for (final c in voiced) {
      expect(c.time.weekday, DateTime.friday);
      expect(c.title, istighfarTitle);
      expect(c.body, contains('يَسْتَغْفِرُونَ'));
      expect(c.sound, qiyamVerseSound);
    }
    expect(File('assets/notification-sounds/$qiyamVerseSound').lengthSync(), greaterThan(100000));
    final workflow = File('.github/workflows/ios-ipa.yml').readAsStringSync();
    expect(qiyamVerseSound.allMatches(workflow).length, 7);
    final raw = Directory('android/app/src/main/res/raw');
    if (raw.existsSync()) expect(File('${raw.path}/${qiyamVerseSound.replaceFirst('.caf', '.ogg')}').existsSync(), isTrue);
  });
}
