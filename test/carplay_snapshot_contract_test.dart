import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/core/services/carplay_bridge.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';

SurahModel track(int number, {bool bundled = false, bool available = true, int duration = 80}) => SurahModel(
  id: 'track_$number', number: number, name: 'التلاوة $number - 1447',
  reciterName: 'معاذ السريحي', durationSeconds: duration, durationText: '',
  audioPath: 'audio/$number', available: available, fileSizeBytes: 0,
  fileSizeText: '', isBundled: bundled,
);

void main() {
  test('includes all 114 tracks, preserves order, and resolves Kahf', () {
    final surahs = List.generate(114, (index) => track(index + 1));
    final snapshot = buildCarPlaySnapshot(surahs: surahs, favorites: [], recent: [], isDownloaded: (_) => false);
    expect((snapshot['surahs'] as List).length, 114);
    expect((snapshot['tracks'] as List).length, 114 + 7);
    expect((snapshot['surahs'] as List).first, 'track_1');
    expect((snapshot['surahs'] as List).last, 'track_114');
    expect(snapshot['kahfId'], 'track_18');
    expect((snapshot['tracks'] as List).every((row) => !(row['title'] as String).contains('1447')), isTrue);
  });

  test('offline, favorites and history retain only actual available items', () {
    final bundled = track(1, bundled: true);
    final downloaded = track(2);
    final remote = track(3);
    final unavailable = track(4, available: false);
    final snapshot = buildCarPlaySnapshot(
      surahs: [bundled, downloaded, remote, unavailable],
      favorites: [downloaded, unavailable, downloaded], recent: [remote, downloaded, remote],
      isDownloaded: (item) => item.id == downloaded.id,
    );
    expect(snapshot['downloads'], ['track_1', 'track_2']);
    expect(snapshot['favorites'], ['track_2']);
    expect(snapshot['recent'], ['track_3', 'track_2']);
    expect((snapshot['tracks'] as List).length, 3 + 7);
    expect(snapshot['adhkar'], ['adhkar_morning', 'adhkar_evening', 'adhkar_sleep', 'adhkar_prayer', 'adhkar_prayer_thrice', 'ruqyah_quran', 'ruqyah_sunnah']);
  });

  test('restores saved position and keeps unknown durations unknown', () {
    final item = track(1, duration: 0);
    final snapshot = buildCarPlaySnapshot(surahs: [item], favorites: [], recent: [],
      isDownloaded: (_) => false, last: item, lastPosition: const Duration(seconds: 42));
    expect(snapshot['resumeId'], item.id);
    expect(snapshot['resumePositionSeconds'], 42);
    expect((snapshot['tracks'] as List).first['durationSeconds'], 0);
  });

  test('a clip being heard is never listed among the recitations', () {
    final snapshot = buildCarPlaySnapshot(surahs: [track(1, bundled: true)],
      favorites: [], recent: [], isDownloaded: (_) => false, current: kSakinahAudio);
    expect(snapshot['downloads'], ['track_1']);
    expect(snapshot['currentId'], kSakinahAudio.id);
  });
}
