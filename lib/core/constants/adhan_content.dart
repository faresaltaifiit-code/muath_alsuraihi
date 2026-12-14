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
  nafis;

  static AdhanVoice fromStored(String? value) =>
      value == 'nafis' ? AdhanVoice.nafis : AdhanVoice.muath;

  SurahModel get audio =>
      this == AdhanVoice.nafis ? kNafisAdhanAudio : kAdhanAudio;

  String get notificationSound => this == AdhanVoice.nafis
      ? 'adhan_nafis_notification.caf'
      : 'adhan_notification.caf';

  String get payload =>
      this == AdhanVoice.nafis ? 'open_adhan_nafis' : 'open_adhan';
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
