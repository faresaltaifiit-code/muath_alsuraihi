import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/azkar/adhkar_listen_card.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';

class _Player extends PlayerProvider {
  _Player(SurahModel surah, Duration position)
    : super.forTesting(
        handler: BaseAudioHandler(),
        surah: surah,
        position: position,
      );
  final prepared = <String>[];
  int toggles = 0;
  @override
  Future<void> prepareSurah(
    SurahModel surah, {
    bool autoplay = false,
    Duration? initialPosition,
    bool keepCurrentPlaylist = false,
    bool Function()? shouldAutoplay,
  }) async => prepared.add(surah.id);
  @override
  Future<void> togglePlayPause() async => toggles++;
}

void main() {
  test('both recordings are shipped', () {
    for (final audio in kAdhkarAudio) {
      expect(File(audio.audioPath).lengthSync(), audio.fileSizeBytes);
    }
  });

  testWidgets('starts its own recording, pauses it, and starts it again', (
    tester,
  ) async {
    Future<_Player> show(SurahModel playing, int seconds) async {
      final player = _Player(playing, Duration(seconds: seconds));
      addTearDown(player.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          key: UniqueKey(),
          value: player,
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: Column(children: [AdhkarListenButton(kMorningAdhkarAudio), AdhkarListenStatus(kMorningAdhkarAudio)])),
            ),
          ),
        ),
      );
      await tester.tap(find.text('استمع'));
      await tester.pump();
      return player;
    }

    final other = await show(kEveningAdhkarAudio, 60);
    expect(other.prepared, ['adhkar_morning']);
    expect(find.textContaining('24:24'), findsNothing);

    final paused = await show(kMorningAdhkarAudio, 65);
    expect(paused.prepared, isEmpty);
    expect(paused.toggles, 1);
    expect(find.text('1:05 / 24:24'), findsOneWidget);

    final ended = await show(kMorningAdhkarAudio, 1464);
    expect(ended.prepared, ['adhkar_morning']);
    expect(tester.takeException(), isNull);
  });
}
