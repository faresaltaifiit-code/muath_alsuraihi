import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  test('existing users default to Muath; Nafis uses bundled audio', () {
    expect(AdhanVoice.fromStored(null), AdhanVoice.muath);
    expect(AdhanVoice.fromStored('unknown'), AdhanVoice.muath);
    expect(AdhanVoice.fromStored('nafis'), AdhanVoice.nafis);
    expect(AdhanVoice.nafis.audio.isBundled, isTrue);
    expect(AdhanVoice.nafis.audio.audioPath, 'assets/audio/adhan_nafis_full.mp3');
    expect(AdhanVoice.muath.audio, same(kAdhanAudio));
  });

  test('Muath metadata matches the approved full recording', () {
    expect(kAdhanAudio.durationSeconds, 207);
    expect(kAdhanAudio.durationText, '3:27');
    expect(kAdhanAudio.fileSizeBytes, 3359260);
    expect(kAdhanAudio.fileSizeText, '3.2 MB');
  });

  test('switching adhan preserves the candidate except sound and payload', () {
    for (final family in [NotificationFamily.prayer, NotificationFamily.firstAdhan]) {
      final original = NotificationCandidate(
        id: 41101, time: DateTime(2027, 1, 1, 12), family: family,
        title: 'adhan', body: 'body', payload: 'open_adhan',
        sound: 'adhan_notification.caf', prayerKind: PrayerNotificationKind.adhan,
      );
      final changed = applyAdhanVoice(original, AdhanVoice.nafis);
      expect(changed.toJson(), {
        ...original.toJson(),
        'payload': 'open_adhan_nafis',
        'sound': 'adhan_nafis_notification.caf',
      });
      expect(applyAdhanVoice(changed, AdhanVoice.muath).toJson(), original.toJson());
    }
  });

  test('the phone tone carries no recording and its tap plays nothing', () {
    expect(AdhanVoice.fromStored('system'), AdhanVoice.system);
    final original = NotificationCandidate(
      id: 41101, time: DateTime(2027, 1, 1, 12), family: NotificationFamily.prayer,
      title: 'adhan', body: 'body', payload: 'open_adhan',
      sound: 'adhan_notification.caf', prayerKind: PrayerNotificationKind.adhan,
    );
    final plain = applyAdhanVoice(original, AdhanVoice.system);
    expect(plain.toJson(), {...original.toJson(), 'payload': 'open_adhan_system', 'sound': null});
    expect(applyAdhanVoice(plain, AdhanVoice.muath).toJson(), original.toJson());
    PrayerNotificationEvents.handlePayload('open_adhan_system');
    expect(PrayerNotificationEvents.takePendingAction(), isNull);
  });

  test('two takbeers sound alone, and a tap starts nothing', () {
    for (final (voice, full, sound) in [
      (AdhanVoice.muathTakbeer, AdhanVoice.muath, 'adhan_takbeer_notification'),
      (AdhanVoice.nafisTakbeer, AdhanVoice.nafis, 'adhan_nafis_takbeer_notification'),
    ]) {
      expect(AdhanVoice.fromStored(voice.name), voice);
      expect(AdhanVoice.fromPayload(voice.payload), voice);
      expect(voice.audio, same(full.audio));
      expect(voice.notificationSound, '$sound.caf');
      expect(File('assets/notification-sounds/$sound.caf').existsSync(), isTrue);
      PrayerNotificationEvents.handlePayload(voice.payload);
      expect(PrayerNotificationEvents.takePendingAction(), isNull);
    }
    expect({for (final voice in AdhanVoice.values) voice.payload}.length, AdhanVoice.values.length);
  });

  test('iqama and unrelated reminders remain unchanged', () {
    for (final payload in [iqamaPayload, 'open_kahf', 'open_azkar_sleep', null]) {
      final original = NotificationCandidate(
        id: 1, time: DateTime(2027, 1, 1), family: NotificationFamily.prayer,
        payload: payload, sound: null,
      );
      expect(applyAdhanVoice(original, AdhanVoice.nafis), same(original));
    }
  });

  test('Nafis notification payload resolves to the correct action', () {
    PrayerNotificationEvents.handlePayload('open_adhan_nafis');
    expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openNafisAdhan);
  });
}