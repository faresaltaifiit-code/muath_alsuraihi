import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Handler extends BaseAudioHandler {
  final calls = <String>[];

  void at(int seconds, {bool playing = true}) => playbackState.add(
        playbackState.value.copyWith(playing: playing, updatePosition: Duration(seconds: seconds)),
      );

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    calls.add('shuffle ${shuffleMode.name}');
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> skipToNext() async => calls.add('next');
}

SurahModel _surah(int number) => SurahModel.fromJson({
      'id': 'surah_$number', 'number': number, 'name': 'سورة', 'audio_path': 'audio/$number',
    });

Future<({String id, int seconds})?> _saved() async {
  final value = (await SharedPreferences.getInstance()).getString('last_playback');
  if (value == null) return null;
  final json = jsonDecode(value) as Map<String, dynamic>;
  return (id: json['surah']['id'] as String, seconds: (json['position_ms'] as int) ~/ 1000);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  PlayerProvider player(_Handler handler, {SurahModel? surah}) => PlayerProvider.forTesting(
        handler: handler, surah: surah ?? _surah(1), position: Duration.zero,
        playlist: [_surah(1), _surah(2)], listen: true,
      );

  testWidgets('saves while playing, about every ten seconds and not constantly', (tester) async {
    final handler = _Handler();
    final provider = player(handler);
    final saves = <int>{};
    // Five position updates a second for one minute, without any pause.
    for (var tick = 1; tick <= 300; tick++) {
      handler.at(tick ~/ 5);
      await tester.pump(const Duration(milliseconds: 200));
      final saved = await _saved();
      if (saved != null) saves.add(saved.seconds);
    }
    expect(saves.length, inInclusiveRange(4, 7));
    expect((await _saved())!.seconds, greaterThanOrEqualTo(48));
    provider.dispose();
  });

  testWidgets('saves at once on pause and when the app leaves the screen', (tester) async {
    final handler = _Handler();
    final provider = player(handler);
    handler.at(33);
    await tester.pump();
    handler.at(34, playing: false);
    await tester.pump();
    await tester.pump();
    expect(await _saved(), (id: 'surah_1', seconds: 34));
    handler.at(40);
    await tester.pump();
    await provider.savePosition();
    expect((await _saved())!.seconds, 40);
    provider.dispose();
  });

  testWidgets('moving to another surah saves it from its beginning', (tester) async {
    final handler = _Handler();
    final provider = player(handler);
    handler.at(50);
    await tester.pump();
    handler.mediaItem.add(const MediaItem(id: 'audio/2', title: 'سورة'));
    await tester.pump();
    await tester.pump();
    expect(provider.currentSurah!.id, 'surah_2');
    expect(await _saved(), (id: 'surah_2', seconds: 0));
    provider.dispose();
  });

  testWidgets('the adhkar never replace the recitation to resume', (tester) async {
    final handler = _Handler();
    final provider = player(handler, surah: kAdhkarAudio.first);
    handler.at(20);
    await tester.pump();
    await provider.savePosition();
    expect(await _saved(), isNull);
    expect(provider.lastSurah, isNull);
    provider.dispose();
  });

  testWidgets('shuffle is one state and never touches the current recitation', (tester) async {
    final handler = _Handler();
    final provider = player(handler);
    handler.at(25);
    await tester.pump();
    await provider.toggleShuffle();
    await tester.pump();
    expect(provider.shuffleEnabled, isTrue);
    expect(provider.position, const Duration(seconds: 25));
    expect(handler.calls, ['shuffle all']);
    // A change from the car or Siri reaches the phone.
    await handler.setShuffleMode(AudioServiceShuffleMode.none);
    await tester.pump();
    expect(provider.shuffleEnabled, isFalse);
    expect(provider.isPlaying, isTrue);
    provider.dispose();
  });
}
