import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  test('one native delivery is consumed once, even when delivered twice', () {
    final event = {'eventId': 'unique-a', 'payload': 'open_khatma'};
    PrayerNotificationEvents.handleNativeEvent(event);
    expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openKhatma);
    PrayerNotificationEvents.handleNativeEvent(event);
    expect(PrayerNotificationEvents.takePendingAction(), isNull);
  });
  test('separate deliveries sharing a payload are not suppressed', () {
    for (final id in ['unique-b', 'unique-c']) {
      PrayerNotificationEvents.handleNativeEvent({'eventId': id, 'payload': 'open_reading'});
      expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openReading);
    }
  });
  test('live events are not retained for replay by a later listener', () async {
    final received = <PrayerNotificationAction>[];
    final sub = PrayerNotificationEvents.actions.listen(received.add);
    try {
      final event = {'eventId': 'unique-d', 'payload': 'open_kahf'};
      PrayerNotificationEvents.handleNativeEvent(event);
      PrayerNotificationEvents.handleNativeEvent(event);
      await Future<void>.delayed(Duration.zero);
      expect(received, [PrayerNotificationAction.openKahf]);
      expect(PrayerNotificationEvents.takePendingAction(), isNull);
    } finally {
      await sub.cancel();
    }
  });
  test('every payload opens its own page, and an adhan only the app', () {
    for (final entry in {
      'open_adhan': null,
      'open_adhan_nafis': null,
      'open_adhan_fajr_farouq': null,
      'open_kahf': PrayerNotificationAction.openKahf,
      'open_azkar_sleep': PrayerNotificationAction.openSleepAzkar,
      'open_siraj|3': PrayerNotificationAction.askOfSiraj,
      'open_siraj|3|again': PrayerNotificationAction.askOfSiraj,
      'open_siraj|': null,
      'open_rahm': PrayerNotificationAction.openKinTree,
      'open_qandil': PrayerNotificationAction.openDeparted,
      'open_mishkat': PrayerNotificationAction.openMishkat,
      'open_azkar_morning|2027-01-01': PrayerNotificationAction.openMorningAzkar,
      'open_azkar_evening|2027-01-01': PrayerNotificationAction.openEveningAzkar,
    }.entries) {
      PrayerNotificationEvents.handleNativeEvent({
        'eventId': 'route-${entry.key}', 'payload': entry.key,
      });
      expect(PrayerNotificationEvents.takePendingAction(), entry.value);
    }
  });
  test('the iPhone hands over every tap, and chooses none of them itself', () {
    final app = File('tooling/ios/AppDelegate.swift').readAsStringSync();
    final tap = app.substring(app.indexOf('didReceive response: UNNotificationResponse'));
    final body = tap.substring(0, tap.indexOf('super.userNotificationCenter('));
    expect(body, contains('openPage(payload: payload'));
    // A list of names here once left out the reminders that came after it.
    expect(body, isNot(contains('"open_')));
  });
  test('legacy persisted strings and malformed events are ignored', () {
    for (final raw in [null, 'open_kahf', {'payload': 'open_kahf'},
      {'eventId': '', 'payload': 'open_kahf'}]) {
      PrayerNotificationEvents.handleNativeEvent(raw);
      expect(PrayerNotificationEvents.takePendingAction(), isNull);
    }
  });
  test('unrecognized native events are ignored', () {
    PrayerNotificationEvents.handleNativeEvent({'eventId': 'unique-e', 'payload': 'unknown'});
    expect(PrayerNotificationEvents.takePendingAction(), isNull);
  });
}
