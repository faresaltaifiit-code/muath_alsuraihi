import 'package:flutter/material.dart';

import '../../data/models/surah_model.dart';

/// The adhkar and the ruqyah recited by Rashid Al-Halibah, shipped with his
/// permission. They stay outside the recitation catalog and its history.
const kMorningAdhkarAudio = SurahModel(
  id: 'adhkar_morning',
  number: 0,
  name: 'أذكار الصباح',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 743,
  durationText: '12:23',
  audioPath: 'assets/audio/adhkar_morning_halibah_counted.m4a',
  available: true,
  fileSizeBytes: 6107198,
  fileSizeText: '5.8 MB',
  isBundled: true,
);

const kEveningAdhkarAudio = SurahModel(
  id: 'adhkar_evening',
  number: 0,
  name: 'أذكار المساء',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 1094,
  durationText: '18:14',
  audioPath: 'assets/audio/adhkar_evening_halibah_counted.m4a',
  available: true,
  fileSizeBytes: 8995823,
  fileSizeText: '8.6 MB',
  isBundled: true,
);

const kSleepAdhkarAudio = SurahModel(
  id: 'adhkar_sleep',
  number: 0,
  name: 'أذكار النوم',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 739,
  durationText: '12:19',
  audioPath: 'assets/audio/adhkar_night_halibah_counted.m4a',
  available: true,
  fileSizeBytes: 5743333,
  fileSizeText: '5.5 MB',
  isBundled: true,
);

const kPrayerAdhkarAudio = SurahModel(
  id: 'adhkar_prayer',
  number: 0,
  name: 'أذكار بعد الصلاة',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 546,
  durationText: '9:06',
  audioPath: 'assets/audio/adhkar_prayer_halibah_counted.m4a',
  available: true,
  fileSizeBytes: 5390821,
  fileSizeText: '5.1 MB',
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
    'morning_wellbeing': 13398,
    'morning_kingdom': 51432,
    'morning_master_forgiveness': 97942,
    'morning_knowledge_refuge': 126340,
    'morning_ever_living': 153368,
    'morning_fitrah': 168948,
    'protection': 186805,
    'morning_witness': 221611,
    'morning_tahlil': 305087,
    'morning_creation_praise': 429685,
    'morning_blessing': 469113,
    'morning_sufficiency': 481094,
    'morning_contentment': 559972,
    'morning_health': 598309,
    'morning_knowledge': 674656,
    'morning_salawat': 684106,
  },
  'adhkar_evening': {
    'evening_wellbeing': 0,
    'evening_master_forgiveness': 52152,
    'evening_knowledge_refuge': 80550,
    'evening_ever_living': 107601,
    'protection_evening': 124413,
    'evening_tahlil': 160380,
    'evening_creation_praise': 284979,
    'evening_sufficiency': 299955,
    'evening_contentment': 378694,
    'evening_health': 417100,
    'evening_salawat': 495282,
    'evening_refuge': 553773,
    'evening_alive': 576505,
    'evening_kingdom': 588092,
    'evening_fitrah': 632233,
    'evening_witness': 648626,
    'evening_blessing': 715082,
    'quran:evening:112': 727574,
    'quran:evening:113': 779540,
    'quran:evening:114': 859417,
    'quran:evening:2:255': 952018,
    'quran:evening:2:285': 1006864,
  },
  // In the order the owner wrote. The verses are his too, from the evening, then
  // what is counted, as often as its number, then his recording for
  // the night.
  'adhkar_sleep': {
    'sleep_refuge': 0,
    'quran:sleep:2:255': 5526,
    'quran:sleep:2:285': 55589,
    'quran:sleep:112': 136696,
    'quran:sleep:113': 189196,
    'quran:sleep:114': 269514,
    'sleep_tasbih': 362672,
    'sleep_hamd': 466698,
    'sleep_takbir': 562294,
    'sleep': 645770,
    'sleep_side': 651320,
    'sleep_soul': 668410,
    'sleep_punishment': 688123,
    'sleep_provision': 695298,
    'sleep_surrender': 708882,
  },
  // The words of tawhid and the verses are his too, from the evening.
  'adhkar_prayer': {
    'istighfar': 0,
    'prayer_salam': 8127,
    'prayer_grant': 18669,
    'prayer_favor': 40728,
    'prayer_tasbih': 77578,
    'prayer_hamd': 190055,
    'prayer_takbir': 296658,
    'prayer_tahlil': 388307,
    'prayer_help': 401078,
    'prayer_punishment': 407626,
    'quran:prayer:112': 415451,
    'quran:prayer:113': 433238,
    'quran:prayer:114': 460034,
    'quran:prayer:2:255': 490986,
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
/// says more than once.
const _readingEnds = <String, Map<String, List<int>>>{
  'adhkar_morning': {
    'protection': [197815, 209225, 220695],
    'morning_witness': [241951, 262541, 283481, 304151],
    'morning_tahlil': [317027, 329187, 341467, 353847, 366277, 378767, 391287, 403827, 416317, 428757],
    'morning_creation_praise': [442688, 455831, 468973],
    'morning_sufficiency': [492217, 503478, 514740, 526002, 537263, 548525, 559787],
    'morning_contentment': [572581, 585329, 598076],
    'morning_health': [623618, 649067, 674516],
    'morning_salawat': [689686, 695386, 701096, 706836, 712506, 718136, 723846, 729496, 735226, 740956],
  },
  'adhkar_evening': {
    'protection_evening': [135433, 146843, 158313],
    'evening_tahlil': [172330, 184480, 196760, 209140, 221580, 234070, 246590, 259120, 271610, 284040],
    'evening_sufficiency': [311055, 322293, 333531, 344770, 356008, 367247, 378485],
    'evening_contentment': [391326, 404097, 416868],
    'evening_health': [442061, 467836, 493610],
    'evening_salawat': [500842, 506302, 512032, 517742, 523422, 529042, 534752, 540432, 546132, 551902],
    'evening_refuge': [560878, 568448, 576017],
    'evening_witness': [665043, 681645, 698247, 714850],
    'quran:evening:112': [744464, 761824, 779024],
    'quran:evening:113': [805520, 832230, 858900],
    'quran:evening:114': [889497, 920307, 951227],
  },
  'adhkar_sleep': {
    'quran:sleep:112': [153826, 171226, 188526],
    'quran:sleep:113': [215416, 242116, 268816],
    'quran:sleep:114': [300224, 331124, 361924],
    'sleep_tasbih': [365459, 368594, 371728, 374863, 377998, 381132, 384267, 387402, 390536, 393671, 396806, 399940, 403075, 406210, 409345, 412479, 415614, 418749, 421883, 425018, 428153, 431287, 434422, 437557, 440692, 443826, 446961, 450096, 453230, 456365, 459500, 462634, 465769],
    'sleep_hamd': [469229, 472108, 474987, 477867, 480746, 483625, 486504, 489384, 492263, 495142, 498022, 500901, 503780, 506659, 509539, 512418, 515297, 518177, 521056, 523935, 526814, 529694, 532573, 535452, 538331, 541211, 544090, 546969, 549849, 552728, 555607, 558486, 561366],
    'sleep_takbir': [564384, 566822, 569260, 571699, 574137, 576575, 579013, 581451, 583889, 586327, 588765, 591203, 593641, 596079, 598518, 600956, 603394, 605832, 608270, 610708, 613146, 615584, 618022, 620460, 622899, 625337, 627775, 630213, 632651, 635089, 637527, 639965, 642403, 644841],
  },
  'adhkar_prayer': {
    'istighfar': [2240, 4950, 7850],
    'prayer_tasbih': [80620, 84010, 87400, 90790, 94180, 97570, 100960, 104350, 107741, 111131, 114521, 117911, 121301, 124691, 128081, 131471, 134861, 138252, 141642, 145032, 148422, 151812, 155202, 158592, 161982, 165373, 168763, 172153, 175543, 178933, 182323, 185713, 189103],
    'prayer_hamd': [192911, 196116, 199320, 202524, 205729, 208933, 212138, 215342, 218546, 221751, 224955, 228159, 231364, 234568, 237772, 240977, 244181, 247385, 250590, 253794, 256998, 260203, 263407, 266612, 269816, 273020, 276225, 279429, 282633, 285838, 289042, 292246, 295451],
    'prayer_takbir': [299003, 301743, 304483, 307223, 309963, 312703, 315443, 318183, 320923, 323663, 326403, 329143, 331883, 334623, 337363, 340103, 342843, 345583, 348323, 351062, 353802, 356542, 359282, 362022, 364762, 367502, 370242, 372982, 375722, 378462, 381202, 383942, 386682],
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
