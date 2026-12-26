import '../../data/models/surah_model.dart';

/// Full prayer sounds opened from their corresponding notifications.
/// They intentionally stay outside the recitation manifest.
const kAdhanAudio = SurahModel(
  id: 'prayer_adhan',
  number: 0,
  name: 'الأذان',
  reciterName: 'مواقيت الصلاة',
  durationSeconds: 207,
  durationText: '3:27',
  audioPath: 'assets/audio/adhan_full.m4a',
  available: true,
  fileSizeBytes: 3359260,
  fileSizeText: '3.2 MB',
  isBundled: true,
);

const kNafisAdhanAudio = SurahModel(
  id: 'prayer_adhan_nafis',
  number: 0,
  name: 'الأذان',
  reciterName: 'أحمد النفيس',
  durationSeconds: 212,
  durationText: '3:32',
  audioPath: 'assets/audio/adhan_nafis_full.mp3',
  available: true,
  fileSizeBytes: 3080925,
  fileSizeText: '2.9 MB',
  isBundled: true,
);

/// How a prayer is announced: with the adhan, with the phone's own tone, or
/// not at all.
enum PrayerAlert { adhan, alert, none }

const adhanVoicePreferenceKey = 'prayer_adhan_voice_v255';

/// A reciter, and how much of the adhan the notification sounds.
enum AdhanVoice {
  muath,

  /// The first two takbeers only, one breath in both recordings.
  muathTakbeer,
  nafis,
  nafisTakbeer,

  /// The notification tone chosen in the phone, with no adhan recording.
  system;

  static AdhanVoice fromStored(String? value) => switch (value) {
        'muathTakbeer' => AdhanVoice.muathTakbeer,
        'nafis' => AdhanVoice.nafis,
        'nafisTakbeer' => AdhanVoice.nafisTakbeer,
        'system' => AdhanVoice.system,
        _ => AdhanVoice.muath,
      };

  /// The choice an adhan request was made with; null for other reminders.
  static AdhanVoice? fromPayload(String? payload) {
    for (final voice in values) {
      if (voice.payload == payload) return voice;
    }
    return null;
  }

  SurahModel get audio => switch (this) {
        AdhanVoice.nafis || AdhanVoice.nafisTakbeer => kNafisAdhanAudio,
        _ => kAdhanAudio,
      };

  /// Null is the phone's own tone.
  String? get notificationSound => switch (this) {
        AdhanVoice.muath => 'adhan_notification.caf',
        AdhanVoice.muathTakbeer => 'adhan_takbeer_notification.caf',
        AdhanVoice.nafis => 'adhan_nafis_notification.caf',
        AdhanVoice.nafisTakbeer => 'adhan_nafis_takbeer_notification.caf',
        AdhanVoice.system => null,
      };

  /// Only the two full choices start the adhan when tapped. Nobody who chose
  /// two takbeers or a plain tone expects the full adhan to start.
  String get payload => switch (this) {
        AdhanVoice.muath => 'open_adhan',
        AdhanVoice.muathTakbeer => 'open_adhan_takbeer',
        AdhanVoice.nafis => 'open_adhan_nafis',
        AdhanVoice.nafisTakbeer => 'open_adhan_nafis_takbeer',
        AdhanVoice.system => 'open_adhan_system',
      };
}
