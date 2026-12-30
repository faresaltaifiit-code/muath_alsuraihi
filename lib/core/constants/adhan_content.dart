import 'package:shared_preferences/shared_preferences.dart';

import '../services/prayer_times_service.dart' show PrayerName;

/// How a prayer is announced: with the adhan, with the phone's own tone, or
/// not at all.
enum PrayerAlert { adhan, alert, none }

const adhanVoicePreferenceKey = 'prayer_adhan_voice_v255';
const fajrAdhanVoicePreferenceKey = 'prayer_fajr_adhan_voice';

/// Who calls to prayer. Every alert sounds the four takbeers that open the
/// adhan, except the Fajr of [farouq], which sounds «الصلاة خير من النوم».
enum AdhanVoice {
  muath,
  nafis,
  farouq,

  /// The notification tone chosen in the phone, with no adhan recording.
  system;

  static AdhanVoice? _named(String? value) => switch (value) {
        // Choices of earlier versions, which had two lengths of each voice.
        'muathTakbeer' => AdhanVoice.muath,
        'nafisTakbeer' => AdhanVoice.nafis,
        _ => AdhanVoice.values.asNameMap()[value],
      };

  /// Null is the phone's own tone.
  String? sound({required bool fajr}) => switch (this) {
        AdhanVoice.muath => 'adhan_notification.caf',
        AdhanVoice.nafis => 'adhan_nafis_notification.caf',
        AdhanVoice.farouq when fajr => 'adhan_fajr_farouq_notification.caf',
        AdhanVoice.farouq => 'adhan_farouq_notification.caf',
        AdhanVoice.system => null,
      };

  /// Tells the adhan of Fajr from the others. A tap on it only opens the app.
  String payload({required bool fajr}) => fajr
      ? 'open_adhan_fajr_$name'
      : this == AdhanVoice.muath ? 'open_adhan' : 'open_adhan_$name';
}

/// The voice of the adhan of Fajr, and the voice of the four other prayers.
class AdhanVoices {
  const AdhanVoices({this.fajr = AdhanVoice.farouq, this.others = AdhanVoice.muath});

  /// Whoever chose the phone's own tone before Fajr had a voice of its own
  /// keeps it for Fajr too.
  factory AdhanVoices.read(SharedPreferences preferences) {
    final others = AdhanVoice._named(preferences.getString(adhanVoicePreferenceKey)) ?? AdhanVoice.muath;
    return AdhanVoices(
      fajr: AdhanVoice._named(preferences.getString(fajrAdhanVoicePreferenceKey)) ??
          (others == AdhanVoice.system ? AdhanVoice.system : AdhanVoice.farouq),
      others: others,
    );
  }

  final AdhanVoice fajr;
  final AdhanVoice others;

  AdhanVoice of(PrayerName prayer) => prayer == PrayerName.fajr ? fajr : others;

  AdhanVoices copyWith({AdhanVoice? fajr, AdhanVoice? others}) =>
      AdhanVoices(fajr: fajr ?? this.fajr, others: others ?? this.others);

  @override
  bool operator ==(Object other) =>
      other is AdhanVoices && other.fajr == fajr && other.others == others;

  @override
  int get hashCode => Object.hash(fajr, others);
}

/// The voice an adhan request was made with; null for other reminders.
({AdhanVoice voice, bool fajr})? adhanOfPayload(String? payload) {
  for (final voice in AdhanVoice.values) {
    for (final fajr in [true, false]) {
      if (voice.payload(fajr: fajr) == payload) return (voice: voice, fajr: fajr);
    }
  }
  return switch (payload) {
    // Requests that an earlier version left in the phone.
    'open_adhan_takbeer' => (voice: AdhanVoice.muath, fajr: false),
    'open_adhan_nafis_takbeer' => (voice: AdhanVoice.nafis, fajr: false),
    _ => null,
  };
}
