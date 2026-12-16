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

const kAdhkarAudio = [kMorningAdhkarAudio, kEveningAdhkarAudio];

/// Stands where a surah shows its number; null for everything else.
IconData? adhkarAudioIcon(String id) => switch (id) {
  'adhkar_morning' => Icons.wb_twilight,
  'adhkar_evening' => Icons.nightlight_outlined,
  _ => null,
};
