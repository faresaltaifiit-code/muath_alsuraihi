import 'package:flutter/material.dart';

import '../../data/models/surah_model.dart';

/// The morning and evening adhkar recited by Ahmad Al-Nufais, shipped with his
/// permission. They stay outside the recitation catalog and its history.
const kMorningAdhkarAudio = SurahModel(
  id: 'adhkar_morning',
  number: 0,
  name: 'أذكار الصباح',
  reciterName: 'أحمد النفيس',
  durationSeconds: 1464,
  durationText: '24:24',
  audioPath: 'assets/audio/adhkar_morning_nafis.m4a',
  available: true,
  fileSizeBytes: 11977506,
  fileSizeText: '11.4 MB',
  isBundled: true,
);

const kEveningAdhkarAudio = SurahModel(
  id: 'adhkar_evening',
  number: 0,
  name: 'أذكار المساء',
  reciterName: 'أحمد النفيس',
  durationSeconds: 1163,
  durationText: '19:23',
  audioPath: 'assets/audio/adhkar_evening_nafis.m4a',
  available: true,
  fileSizeBytes: 9579471,
  fileSizeText: '9.1 MB',
  isBundled: true,
);

const kAdhkarAudio = [kMorningAdhkarAudio, kEveningAdhkarAudio];

/// Stands where a surah shows its number; null for everything else.
IconData? adhkarAudioIcon(String id) => switch (id) {
  'adhkar_morning' => Icons.wb_twilight,
  'adhkar_evening' => Icons.nightlight_outlined,
  _ => null,
};
