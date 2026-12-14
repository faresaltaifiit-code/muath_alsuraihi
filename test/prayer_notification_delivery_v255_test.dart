import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  test('one native delivery is consumed once, even when delivered twice', () {
    final event = {'eventId': 'unique-a', 'payload': 'open_adhan_nafis'};
    PrayerNotificationEvents.handleNativeEvent(event);
    expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openNafisAdhan);
    PrayerNotificationEvents.handleNativeEvent(event);
    expect(PrayerNotificationEvents.takePendingAction(), isNull);
  });
  test('separate deliveries sharing a payload are not suppressed', () {
    for (final id in ['unique-b', 'unique-c']) {
      PrayerNotificationEvents.handleNativeEvent({'eventId': id, 'payload': 'open_adhan'});
      expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openAdhan);
    }
  });
  test('live events are not retained for replay by a later listener', () async {
    final received = <PrayerNotificationAction>[];
    final sub = PrayerNotificationEvents.actions.listen(received.add);
    try {
      final event = {'eventId': 'unique-d', 'payload': 'open_iqama'};
      PrayerNotificationEvents.handleNativeEvent(event);
      PrayerNotificationEvents.handleNativeEvent(event);
      await Future<void>.delayed(Duration.zero);
      expect(received, [PrayerNotificationAction.openIqama]);
      expect(PrayerNotificationEvents.takePendingAction(), isNull);
    } finally {
      await sub.cancel();
    }
  });
  test('old Muath and new Nafis payloads keep their own voices', () {
    for (final entry in {
      'open_adhan': PrayerNotificationAction.openAdhan,
      'open_adhan_nafis': PrayerNotificationAction.openNafisAdhan,
      'open_iqama': PrayerNotificationAction.openIqama,
      'open_kahf': PrayerNotificationAction.openKahf,
      'open_azkar_sleep': PrayerNotificationAction.openSleepAzkar,
      'open_azkar_morning|2027-01-01': PrayerNotificationAction.openMorningAzkar,
      'open_azkar_evening|2027-01-01': PrayerNotificationAction.openEveningAzkar,
    }.entries) {
      PrayerNotificationEvents.handleNativeEvent({
        'eventId': 'route-${entry.key}', 'payload': entry.key,
      });
      expect(PrayerNotificationEvents.takePendingAction(), entry.value);
    }
  });
  test('legacy persisted strings and malformed events are ignored', () {
    for (final raw in [null, 'open_adhan', {'payload': 'open_adhan'},
      {'eventId': '', 'payload': 'open_adhan'}]) {
      PrayerNotificationEvents.handleNativeEvent(raw);
      expect(PrayerNotificationEvents.takePendingAction(), isNull);
    }
  });
  test('unrecognized native events are ignored', () {
    PrayerNotificationEvents.handleNativeEvent({'eventId': 'unique-e', 'payload': 'unknown'});
    expect(PrayerNotificationEvents.takePendingAction(), isNull);
  });
}
