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
  durationSeconds: 690,
  durationText: '11:30',
  audioPath: 'assets/audio/adhkar_night_halibah_steady.m4a',
  available: true,
  fileSizeBytes: 5864012,
  fileSizeText: '5.6 MB',
  isBundled: true,
);

const kPrayerAdhkarAudio = SurahModel(
  id: 'adhkar_prayer',
  number: 0,
  name: 'أذكار بعد الصلاة',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 457,
  durationText: '7:37',
  audioPath: 'assets/audio/adhkar_prayer_halibah_steady.m4a',
  available: true,
  fileSizeBytes: 4423057,
  fileSizeText: '4.2 MB',
  isBundled: true,
);

/// After fajr and maghrib, when the last three surahs are read three times.
const kPrayerThriceAdhkarAudio = SurahModel(
  id: 'adhkar_prayer_thrice',
  number: 0,
  name: 'أذكار بعد الفجر والمغرب',
  reciterName: 'د. راشد الحليبة',
  durationSeconds: 608,
  durationText: '10:08',
  audioPath: 'assets/audio/adhkar_prayer_thrice_halibah.m4a',
  available: true,
  fileSizeBytes: 5509730,
  fileSizeText: '5.3 MB',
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

const kAdhkarAudio = [kMorningAdhkarAudio, kEveningAdhkarAudio, kSleepAdhkarAudio, kPrayerAdhkarAudio, kPrayerThriceAdhkarAudio, kRuqyahQuranAudio, kRuqyahSunnahAudio];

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
    'quran:sleep:2:255': 5457,
    'quran:sleep:2:285': 55519,
    'quran:sleep:112': 136626,
    'quran:sleep:113': 189127,
    'quran:sleep:114': 269444,
    'sleep_tasbih': 362603,
    'sleep_hamd': 449376,
    'sleep_takbir': 529485,
    'sleep': 597031,
    'sleep_side': 602581,
    'sleep_soul': 619671,
    'sleep_punishment': 639385,
    'sleep_provision': 646560,
    'sleep_surrender': 660143,
  },
  // The words of tawhid and the verses are his too, from the evening.
  'adhkar_prayer': {
    'istighfar': 0,
    'prayer_salam': 8081,
    'prayer_grant': 18599,
    'prayer_favor': 40705,
    'prayer_tasbih': 77508,
    'prayer_hamd': 154761,
    'prayer_takbir': 233244,
    'prayer_tahlil': 299770,
    'prayer_help': 312541,
    'prayer_punishment': 319112,
    'quran:prayer:112': 326914,
    'quran:prayer:113': 344700,
    'quran:prayer:114': 371496,
    'quran:prayer:2:255': 402448,
  },
  'adhkar_prayer_thrice': {
    'istighfar': 0,
    'prayer_salam': 8081,
    'prayer_grant': 18599,
    'prayer_favor': 40705,
    'prayer_tasbih': 77508,
    'prayer_hamd': 154761,
    'prayer_takbir': 233244,
    'prayer_tahlil': 299770,
    'prayer_help': 312541,
    'prayer_punishment': 319112,
    'quran:prayer:112': 326914,
    'quran:prayer:113': 379414,
    'quran:prayer:114': 459732,
    'quran:prayer:2:255': 552890,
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
    'quran:sleep:112': [153756, 171156, 188456],
    'quran:sleep:113': [215347, 242047, 268747],
    'quran:sleep:114': [300154, 331054, 361854],
    'sleep_tasbih': [364949, 367549, 370149, 372749, 375349, 377949, 380549, 383149, 385749, 388349, 390949, 393549, 396149, 398749, 401349, 403949, 406549, 409149, 411749, 414349, 416949, 419549, 422149, 424749, 427349, 429949, 432549, 435149, 437749, 440349, 442949, 445549, 448149],
    'sleep_hamd': [451522, 453922, 456322, 458722, 461122, 463522, 465922, 468322, 470722, 473122, 475522, 477922, 480322, 482722, 485122, 487522, 489922, 492322, 494722, 497122, 499522, 501922, 504322, 506722, 509122, 511522, 513922, 516322, 518722, 521122, 523522, 525922, 528322],
    'sleep_takbir': [531191, 533151, 535111, 537071, 539031, 540991, 542951, 544911, 546871, 548831, 550791, 552751, 554711, 556671, 558631, 560591, 562551, 564511, 566471, 568431, 570391, 572351, 574311, 576271, 578231, 580191, 582151, 584111, 586071, 588031, 589991, 591951, 593911, 595871],
  },
  'adhkar_prayer': {
    'istighfar': [2240, 4950, 7850],
    'prayer_tasbih': [79554, 81854, 84154, 86454, 88754, 91054, 93354, 95654, 97954, 100254, 102554, 104854, 107154, 109454, 111754, 114054, 116354, 118654, 120954, 123254, 125554, 127854, 130154, 132454, 134754, 137054, 139354, 141654, 143954, 146254, 148554, 150854, 153154],
    'prayer_hamd': [156847, 159187, 161527, 163867, 166207, 168547, 170887, 173227, 175567, 177907, 180247, 182587, 184927, 187267, 189607, 191947, 194287, 196627, 198967, 201307, 203647, 205987, 208327, 210667, 213007, 215347, 217687, 220027, 222367, 224707, 227047, 229387, 231727],
    'prayer_takbir': [234970, 236950, 238930, 240910, 242890, 244870, 246850, 248830, 250810, 252790, 254770, 256750, 258730, 260710, 262690, 264670, 266650, 268630, 270610, 272590, 274570, 276550, 278530, 280510, 282490, 284470, 286450, 288430, 290410, 292390, 294370, 296350, 298330],
  },
  'adhkar_prayer_thrice': {
    'istighfar': [2240, 4950, 7850],
    'prayer_tasbih': [79554, 81854, 84154, 86454, 88754, 91054, 93354, 95654, 97954, 100254, 102554, 104854, 107154, 109454, 111754, 114054, 116354, 118654, 120954, 123254, 125554, 127854, 130154, 132454, 134754, 137054, 139354, 141654, 143954, 146254, 148554, 150854, 153154],
    'prayer_hamd': [156847, 159187, 161527, 163867, 166207, 168547, 170887, 173227, 175567, 177907, 180247, 182587, 184927, 187267, 189607, 191947, 194287, 196627, 198967, 201307, 203647, 205987, 208327, 210667, 213007, 215347, 217687, 220027, 222367, 224707, 227047, 229387, 231727],
    'prayer_takbir': [234970, 236950, 238930, 240910, 242890, 244870, 246850, 248830, 250810, 252790, 254770, 256750, 258730, 260710, 262690, 264670, 266650, 268630, 270610, 272590, 274570, 276550, 278530, 280510, 282490, 284470, 286450, 288430, 290410, 292390, 294370, 296350, 298330],
    'quran:prayer:112': [344044, 361444, 378744],
    'quran:prayer:113': [405634, 432334, 459034],
    'quran:prayer:114': [490442, 521342, 552142],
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
  'adhkar_prayer' || 'adhkar_prayer_thrice' => Icons.mosque_outlined,
  'ruqyah_quran' => Icons.auto_awesome_outlined,
  'ruqyah_sunnah' => Icons.eco_outlined,
  'sakinah' => Icons.spa_outlined,
  _ => null,
};
