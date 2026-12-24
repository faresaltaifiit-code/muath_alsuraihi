import 'package:flutter/material.dart';

import '../../data/models/surah_model.dart';

/// The adhkar and the ruqyah recited by Rashid Al-Halibah, shipped with his
/// permission. They stay outside the recitation catalog and its history.
const kMorningAdhkarAudio = SurahModel(
  id: 'adhkar_morning',
  number: 0,
  name: 'أذكار الصباح',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 573,
  durationText: '9:33',
  audioPath: 'assets/audio/adhkar_morning_halibah.m4a',
  available: true,
  fileSizeBytes: 4703687,
  fileSizeText: '4.5 MB',
  isBundled: true,
);

const kEveningAdhkarAudio = SurahModel(
  id: 'adhkar_evening',
  number: 0,
  name: 'أذكار المساء',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 884,
  durationText: '14:44',
  audioPath: 'assets/audio/adhkar_evening_halibah.m4a',
  available: true,
  fileSizeBytes: 7267778,
  fileSizeText: '6.9 MB',
  isBundled: true,
);

const kSleepAdhkarAudio = SurahModel(
  id: 'adhkar_sleep',
  number: 0,
  name: 'أذكار النوم',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 466,
  durationText: '7:46',
  audioPath: 'assets/audio/adhkar_night_halibah.m4a',
  available: true,
  fileSizeBytes: 3783002,
  fileSizeText: '3.6 MB',
  isBundled: true,
);

const kPrayerAdhkarAudio = SurahModel(
  id: 'adhkar_prayer',
  number: 0,
  name: 'أذكار بعد الصلاة',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 247,
  durationText: '4:07',
  audioPath: 'assets/audio/adhkar_prayer_halibah.m4a',
  available: true,
  fileSizeBytes: 2479269,
  fileSizeText: '2.4 MB',
  isBundled: true,
);

const kRuqyahQuranAudio = SurahModel(
  id: 'ruqyah_quran',
  number: 0,
  name: 'الرقية من القرآن',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 515,
  durationText: '8:35',
  audioPath: 'assets/audio/ruqyah_quran_halibah.m4a',
  available: true,
  fileSizeBytes: 4247385,
  fileSizeText: '4.1 MB',
  isBundled: true,
);

const kRuqyahSunnahAudio = SurahModel(
  id: 'ruqyah_sunnah',
  number: 0,
  name: 'الرقية من السنة',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 243,
  durationText: '4:03',
  audioPath: 'assets/audio/ruqyah_sunnah_halibah.m4a',
  available: true,
  fileSizeBytes: 1998679,
  fileSizeText: '1.9 MB',
  isBundled: true,
);

/// Verses of tranquillity, the opening of a longer recording, shipped with the
/// reciter's permission.
const kSakinahAudio = SurahModel(
  id: 'sakinah',
  number: 0,
  name: 'آيات السكينة',
  reciterName: 'أحمد النفيس',
  durationSeconds: 261,
  durationText: '4:21',
  audioPath: 'assets/audio/sakinah.m4a',
  available: true,
  fileSizeBytes: 3213516,
  fileSizeText: '3.1 MB',
  isBundled: true,
);

const kAdhkarAudio = [kMorningAdhkarAudio, kEveningAdhkarAudio, kSleepAdhkarAudio, kPrayerAdhkarAudio, kRuqyahQuranAudio, kRuqyahSunnahAudio];

/// Every dhikr of a recording, in the order of the reciter, and the millisecond
/// at which he begins it. The text of the app has the same words and order.
const kAdhkarStarts = <String, Map<String, int>>{
  'adhkar_morning': {
    'morning_alive': 0,
    'morning_wellbeing': 13370,
    'morning_kingdom': 51410,
    'morning_master_forgiveness': 97910,
    'morning_knowledge_refuge': 126310,
    'morning_ever_living': 153350,
    'morning_fitrah': 168930,
    'protection': 186790,
    'morning_witness': 221590,
    'morning_tahlil': 305070,
    'morning_creation_praise': 429670,
    'morning_blessing': 442790,
    'morning_sufficiency': 454770,
    'morning_contentment': 466070,
    'morning_health': 478870,
    'morning_knowledge': 504210,
    'morning_salawat': 513670,
  },
  'adhkar_evening': {
    'evening_wellbeing': 0,
    'evening_master_forgiveness': 52130,
    'evening_knowledge_refuge': 80530,
    'evening_ever_living': 107570,
    'protection_evening': 124390,
    'evening_tahlil': 160350,
    'evening_creation_praise': 284950,
    'evening_sufficiency': 299930,
    'evening_contentment': 311230,
    'evening_health': 324030,
    'evening_salawat': 350690,
    'evening_refuge': 409190,
    'evening_alive': 416730,
    'evening_kingdom': 428310,
    'evening_fitrah': 472450,
    'evening_witness': 488850,
    'evening_blessing': 505430,
    'quran:evening:112': 517910,
    'quran:evening:113': 569890,
    'quran:evening:114': 649770,
    'quran:evening:2:255': 742370,
    'quran:evening:2:285': 797210,
  },
  // In the order the owner wrote. The verses are his too, from the evening, then
  // what is counted, said once for the reader to count, then his recording for
  // the night.
  'adhkar_sleep': {
    'sleep_refuge': 0,
    'quran:sleep:2:255': 5510,
    'quran:sleep:2:285': 55560,
    'quran:sleep:112': 136670,
    'quran:sleep:113': 189180,
    'quran:sleep:114': 269490,
    'sleep_tasbih': 362640,
    'sleep_hamd': 366270,
    'sleep_takbir': 369640,
    'sleep': 372560,
    'sleep_side': 378120,
    'sleep_soul': 395210,
    'sleep_punishment': 414920,
    'sleep_provision': 422100,
    'sleep_surrender': 435670,
  },
  // The words of tawhid and the verses are his too, from the evening.
  'adhkar_prayer': {
    'istighfar': 0,
    'prayer_salam': 8100,
    'prayer_grant': 18650,
    'prayer_favor': 40700,
    'prayer_tasbih': 77550,
    'prayer_hamd': 81460,
    'prayer_takbir': 85420,
    'prayer_tahlil': 89300,
    'prayer_help': 102070,
    'prayer_punishment': 108620,
    'quran:prayer:112': 116450,
    'quran:prayer:113': 134230,
    'quran:prayer:114': 161020,
    'quran:prayer:2:255': 191980,
  },
  'ruqyah_quran': {
    'quran:ruqyah:2:255': 0,
    'quran:ruqyah:7:117': 49490,
    'quran:ruqyah:10:79': 83860,
    'quran:ruqyah:20:65': 127420,
    'quran:ruqyah:109': 185290,
    'quran:ruqyah:112': 217560,
    'quran:ruqyah:113': 260420,
    'quran:ruqyah:114': 328900,
    'quran:ruqyah:1': 405380,
    'quran:ruqyah:2:285': 437200,
  },
  // The recording as published, without three supplications whose narrations
  // were found weak.
  'ruqyah_sunnah': {
    'ruqyah_ask': 0,
    'ruqyah_name': 35870,
    'ruqyah_power': 41100,
    'ruqyah_healer': 84750,
    'ruqyah_eye': 98290,
    'ruqyah_created': 108980,
    'ruqyah_anger': 114700,
    'ruqyah_throne': 128040,
    'ruqyah_jibril': 167140,
    'ruqyah_cure': 179660,
    'ruqyah_envy': 190460,
    'ruqyah_soil': 200350,
    'ruqyah_heart': 210810,
    'ruqyah_relief': 222850,
    'ruqyah_servant': 235610,
  },
};

/// The millisecond at which the reciter ends each reading of a dhikr that he
/// says more than once, or once with a rest after it for the reader to count.
const _readingEnds = <String, Map<String, List<int>>>{
  'adhkar_morning': {
    'protection': [197800, 209210, 220680],
    'morning_witness': [241930, 262520, 283460, 304130],
    'morning_tahlil': [317010, 329170, 341450, 353830, 366260, 378750, 391270, 403810, 416300, 428740],
    'morning_salawat': [519250, 524950, 530660, 536400, 542070, 547700, 553410, 559060, 564790, 570520],
  },
  'adhkar_evening': {
    'protection_evening': [135410, 146820, 158290],
    'evening_tahlil': [172300, 184450, 196730, 209110, 221550, 234040, 246560, 259090, 271580, 284010],
    'evening_salawat': [356250, 361710, 367440, 373150, 378830, 384450, 390160, 395840, 401540, 407310],
    'quran:evening:112': [534800, 552160, 569360],
    'quran:evening:113': [595870, 622580, 649250],
    'quran:evening:114': [679850, 710660, 741580],
  },
  'adhkar_sleep': {
    'quran:sleep:112': [153800, 171200, 188500],
    'quran:sleep:113': [215400, 242100, 268800],
    'quran:sleep:114': [300200, 331100, 361900],
    'sleep_tasbih': [365270],
    'sleep_hamd': [368640],
    'sleep_takbir': [371560],
  },
  'adhkar_prayer': {
    'istighfar': [2240, 4950, 7850],
    'prayer_tasbih': [80460],
    'prayer_hamd': [84420],
    'prayer_takbir': [88300],
  },
  'ruqyah_quran': {
    'quran:ruqyah:112': [231960, 246160, 260160],
    'quran:ruqyah:113': [283160, 305960, 328660],
    'quran:ruqyah:114': [354060, 379360, 404760],
  },
  'ruqyah_sunnah': {
    'ruqyah_ask': [5140, 10050, 15110, 20170, 25530, 30470, 35650],
    'ruqyah_name': [37500, 39160, 40900],
    'ruqyah_power': [47260, 53420, 59600, 65950, 72040, 78400, 84500],
  },
};

/// Every reading of the recording [audio], which one it is of its dhikr, and
/// the millisecond it ends at.
List<({String id, int nth, int end})> adhkarReadings(SurahModel audio) {
  final starts = (kAdhkarStarts[audio.id] ?? const <String, int>{}).entries.toList();
  return [
    for (final (i, MapEntry(key: id)) in starts.indexed)
      for (final (n, end) in (_readingEnds[audio.id]?[id] ??
          // Just before the next one, or the end of the recording.
          [i + 1 < starts.length ? starts[i + 1].value - 200 : audio.durationSeconds * 1000 - 1500]).indexed)
        (id: id, nth: n + 1, end: end),
  ];
}

/// The dhikr being recited at [position] of the recording [audio].
String? dhikrHeardAt(String audio, Duration position) {
  String? heard;
  for (final MapEntry(:key, :value) in (kAdhkarStarts[audio] ?? const <String, int>{}).entries) {
    if (value > position.inMilliseconds) break;
    heard = key;
  }
  return heard;
}

/// Stands where a surah shows its number; null for everything else.
IconData? adhkarAudioIcon(String id) => switch (id) {
  'adhkar_morning' => Icons.wb_twilight,
  'adhkar_evening' => Icons.nightlight_outlined,
  'adhkar_sleep' => Icons.bedtime_outlined,
  'adhkar_prayer' => Icons.mosque_outlined,
  'ruqyah_quran' => Icons.auto_awesome_outlined,
  'ruqyah_sunnah' => Icons.eco_outlined,
  'sakinah' => Icons.spa_outlined,
  _ => null,
};
