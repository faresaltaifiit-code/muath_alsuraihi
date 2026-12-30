import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AdhanVoices> stored(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return AdhanVoices.read(await SharedPreferences.getInstance());
  }

  test('what an earlier version stored is kept, and Fajr takes its own voice', () async {
    for (final (old, others, fajr) in [
      (null, AdhanVoice.muath, AdhanVoice.farouq),
      ('unknown', AdhanVoice.muath, AdhanVoice.farouq),
      ('muath', AdhanVoice.muath, AdhanVoice.farouq),
      ('muathTakbeer', AdhanVoice.muath, AdhanVoice.farouq),
      ('nafis', AdhanVoice.nafis, AdhanVoice.farouq),
      ('nafisTakbeer', AdhanVoice.nafis, AdhanVoice.farouq),
      // The phone's own tone was chosen for every prayer.
      ('system', AdhanVoice.system, AdhanVoice.system),
    ]) {
      expect(await stored({if (old != null) adhanVoicePreferenceKey: old}),
          AdhanVoices(fajr: fajr, others: others), reason: '$old');
    }
    expect(await stored({adhanVoicePreferenceKey: 'system', fajrAdhanVoicePreferenceKey: 'nafis'}),
        const AdhanVoices(fajr: AdhanVoice.nafis, others: AdhanVoice.system));
  });

  test('every voice has its sound, short enough for a notification', () {
    final sounds = {
      for (final voice in AdhanVoice.values)
        for (final fajr in [true, false]) voice.sound(fajr: fajr),
    }..remove(null);
    expect(sounds, hasLength(4));
    for (final sound in sounds) {
      // 44100 Hz, one channel, 16 bits: the phone refuses thirty seconds.
      final seconds = File('assets/notification-sounds/$sound').lengthSync() / 88200;
      expect(seconds, inExclusiveRange(10, 29.9), reason: sound);
    }
    expect(AdhanVoice.farouq.sound(fajr: true), 'adhan_fajr_farouq_notification.caf');
    expect(AdhanVoice.farouq.sound(fajr: false), 'adhan_farouq_notification.caf');
    expect(AdhanVoice.muath.sound(fajr: true), AdhanVoice.muath.sound(fajr: false));
    // The full recordings are gone.
    expect(Directory('assets/audio').listSync().where((file) => file.path.contains('adhan')), isEmpty);
  });

  test('changing the voices touches the sound and the payload only', () {
    for (final family in [NotificationFamily.prayer, NotificationFamily.firstAdhan]) {
      for (final fajr in [true, false]) {
        final first = const AdhanVoices();
        final voice = fajr ? first.fajr : first.others;
        final original = NotificationCandidate(
          id: 41101, time: DateTime(2027, 1, 1, 12), family: family,
          title: 'adhan', body: 'body', payload: voice.payload(fajr: fajr),
          sound: voice.sound(fajr: fajr), prayerKind: PrayerNotificationKind.adhan,
        );
        for (final other in AdhanVoice.values) {
          final voices = fajr ? first.copyWith(fajr: other) : first.copyWith(others: other);
          final changed = applyAdhanVoices(original, voices);
          expect(changed.toJson(), {
            ...original.toJson(),
            'payload': other.payload(fajr: fajr),
            'sound': other.sound(fajr: fajr),
          });
          expect(applyAdhanVoices(changed, first).toJson(), original.toJson());
        }
        // The other group of prayers has nothing to do with it.
        expect(applyAdhanVoices(original, fajr
            ? first.copyWith(others: AdhanVoice.nafis)
            : first.copyWith(fajr: AdhanVoice.nafis)).toJson(), original.toJson());
      }
    }
  });

  test('a payload tells the voice and the prayer, and a tap only opens the app', () {
    final payloads = <String>{};
    for (final voice in AdhanVoice.values) {
      for (final fajr in [true, false]) {
        final payload = voice.payload(fajr: fajr);
        expect(payloads.add(payload), isTrue);
        expect(adhanOfPayload(payload), (voice: voice, fajr: fajr));
        PrayerNotificationEvents.handlePayload(payload);
        expect(PrayerNotificationEvents.takePendingAction(), isNull);
      }
    }
    // Left in the phone by an earlier version.
    expect(adhanOfPayload('open_adhan_takbeer'), (voice: AdhanVoice.muath, fajr: false));
    expect(adhanOfPayload('open_adhan_nafis_takbeer'), (voice: AdhanVoice.nafis, fajr: false));
  });

  test('iqama and unrelated reminders remain unchanged', () {
    for (final payload in [iqamaPayload, plainAdhanPayload, 'open_kahf', 'open_azkar_sleep', null]) {
      final original = NotificationCandidate(
        id: 1, time: DateTime(2027, 1, 1), family: NotificationFamily.prayer,
        payload: payload, sound: null,
      );
      expect(applyAdhanVoices(original, const AdhanVoices(others: AdhanVoice.nafis)), same(original));
    }
  });
}
