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

const adhanVoicePreferenceKey = 'prayer_adhan_voice_v255';

enum AdhanVoice {
  muath,
  nafis,

  /// The notification tone chosen in the phone, with no adhan recording.
  system;

  static AdhanVoice fromStored(String? value) => switch (value) {
        'nafis' => AdhanVoice.nafis,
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

  SurahModel get audio =>
      this == AdhanVoice.nafis ? kNafisAdhanAudio : kAdhanAudio;

  /// Null is the phone's own tone.
  String? get notificationSound => switch (this) {
        AdhanVoice.muath => 'adhan_notification.caf',
        AdhanVoice.nafis => 'adhan_nafis_notification.caf',
        AdhanVoice.system => null,
      };

  /// A tap on 'open_adhan_system' only opens the app: nobody who chose a plain
  /// tone expects the full adhan to start.
  String get payload => switch (this) {
        AdhanVoice.muath => 'open_adhan',
        AdhanVoice.nafis => 'open_adhan_nafis',
        AdhanVoice.system => 'open_adhan_system',
      };
}

const kIqamaAudio = SurahModel(
  id: 'prayer_iqama',
  number: 0,
  name: 'الإقامة',
  reciterName: 'مواقيت الصلاة',
  durationSeconds: 48,
  durationText: '0:48',
  audioPath: 'assets/audio/iqama_full.m4a',
  available: true,
  fileSizeBytes: 595829,
  fileSizeText: '582 KB',
  isBundled: true,
);
