import 'package:flutter/material.dart';

import '../../data/models/surah_model.dart';

/// The morning and evening adhkar recited by Rashid Al-Halibah, shipped with his
/// permission. They stay outside the recitation catalog and its history.
const kMorningAdhkarAudio = SurahModel(
  id: 'adhkar_morning',
  number: 0,
  name: 'أذكار الصباح',
  reciterName: 'راشد الحليبة',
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
  reciterName: 'راشد الحليبة',
  durationSeconds: 884,
  durationText: '14:44',
  audioPath: 'assets/audio/adhkar_evening_halibah.m4a',
  available: true,
  fileSizeBytes: 7267778,
  fileSizeText: '6.9 MB',
  isBundled: true,
);

/// Verses of tranquillity, the opening of a longer recording, shipped with the
/// reciter's permission. The reciter's name is still to be given by the owner.
const kSakinahAudio = SurahModel(
  id: 'sakinah',
  number: 0,
  name: 'آيات السكينة',
  reciterName: '',
  durationSeconds: 261,
  durationText: '4:21',
  audioPath: 'assets/audio/sakinah.m4a',
  available: true,
  fileSizeBytes: 3213516,
  fileSizeText: '3.1 MB',
  isBundled: true,
);

const kAdhkarAudio = [kMorningAdhkarAudio, kEveningAdhkarAudio];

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
};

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
  'sakinah' => Icons.spa_outlined,
  _ => null,
};
