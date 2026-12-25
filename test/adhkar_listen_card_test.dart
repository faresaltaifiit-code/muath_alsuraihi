import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/core/services/clip_repeat.dart';
import 'package:muath_alsuraihi/features/azkar/sakinah_card.dart';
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
  Duration? from;
  int toggles = 0;
  @override
  Future<void> prepareSurah(
    SurahModel surah, {
    bool autoplay = false,
    Duration? initialPosition,
    bool keepCurrentPlaylist = false,
    bool Function()? shouldAutoplay,
  }) async {
    prepared.add(surah.id);
    from = initialPosition;
  }
  @override
  Future<void> togglePlayPause() async => toggles++;
}

void main() {
  test('both recordings are shipped', () {
    for (final audio in [...kAdhkarAudio, kSakinahAudio]) {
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
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: DhikrBar(audio: kMorningAdhkarAudio, from: 'morning_kingdom', restartLabel: 'إعادة الذكر', onRestart: () {}, onShare: (_) {})),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('استمع إلى أذكار الصباح بصوت د. راشد الحليبة'));
      await tester.pump();
      return player;
    }

    final other = await show(kEveningAdhkarAudio, 60);
    expect(other.prepared, ['adhkar_morning']);
    // From the dhikr on the screen.
    expect(other.from, Duration(milliseconds: kAdhkarStarts['adhkar_morning']!['morning_kingdom']!));
    expect(find.text('0:00'), findsOneWidget);
    expect(find.text(kMorningAdhkarAudio.durationText), findsOneWidget);

    final paused = await show(kMorningAdhkarAudio, 65);
    expect(paused.prepared, isEmpty);
    expect(paused.toggles, 1);
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text(kMorningAdhkarAudio.durationText), findsOneWidget);

    // Each press is one step up, with no list to choose from.
    expect(find.text('×1.5'), findsNothing);
    await tester.tap(find.byTooltip('سرعة القراءة'));
    await tester.pumpAndSettle();
    expect(paused.speed, 1.25);
    expect(find.text('×1.5'), findsNothing);
    await tester.tap(find.byTooltip('سرعة القراءة'));
    await tester.pumpAndSettle();
    expect(paused.speed, 1.5);
    expect(find.text('×1.5'), findsOneWidget);
    expect(find.text('×2'), findsNothing);

    final ended = await show(kMorningAdhkarAudio, kMorningAdhkarAudio.durationSeconds);
    expect(ended.prepared, ['adhkar_morning']);
    expect(ended.from, Duration.zero);
    expect(tester.takeException(), isNull);
  });

  test('a chosen repetition ends after its last hearing', () {
    expect(nextClipHearing(noClipRepeat), isNull);
    ClipRepeat? hearing = (times: 3, time: 1);
    final heard = <int>[];
    while (hearing != null) {
      heard.add(hearing.time);
      hearing = nextClipHearing(hearing);
    }
    expect(heard, [1, 2, 3]);
    expect(nextClipHearing((times: 0, time: 500)), (times: 0, time: 501));
  });

  for (final size in [const Size(320, 568), const Size(390, 844), const Size(844, 390)]) {
    testWidgets('Sakinah repeats as chosen on $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final player = _Player(kSakinahAudio, const Duration(seconds: 91));
      addTearDown(player.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: SakinahCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Already open in the player: it is not started again.
      expect(player.prepared, isEmpty);
      expect(find.text('1:31'), findsOneWidget);
      expect(find.text('4:21'), findsOneWidget);
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      // Each tap takes the next choice, with no list to open.
      final repeat = find.byTooltip('تكرار المقطع');
      await tap(repeat);
      expect(player.clipRepeat, (times: 3, time: 1));
      expect(find.text('3'), findsOneWidget);
      expect(find.text('يتكرر 3 مرات'), findsOneWidget);
      await tap(repeat);
      expect(player.clipRepeat, (times: 7, time: 1));
      await tap(repeat);
      expect(player.clipRepeat.times, 0);
      expect(find.text('∞'), findsOneWidget);
      await tap(repeat);
      expect(player.clipRepeat.times, 1);
      expect(find.text('∞'), findsNothing);
      await tap(find.byTooltip('استمع إلى آيات السكينة'));
      expect(player.toggles, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the line of time is there only while Sakinah is in use', (tester) async {
    Future<_Player> show(SurahModel playing, int seconds) async {
      final player = _Player(playing, Duration(seconds: seconds));
      addTearDown(player.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
        key: UniqueKey(),
        value: player,
        child: const MaterialApp(home: Directionality(
          textDirection: TextDirection.rtl, child: Scaffold(body: SakinahCard()))),
      ));
      await tester.pumpAndSettle();
      return player;
    }
    final other = await show(kMorningAdhkarAudio, 60);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('أحمد النفيس'), findsOneWidget);
    final height = tester.getSize(find.byType(SakinahCard)).height;
    await tester.tap(find.byTooltip('استمع إلى آيات السكينة'));
    expect(other.prepared, ['sakinah']);
    await show(kSakinahAudio, 20);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('آيات السكينة'), findsOneWidget);
    // The page around it stays where it is.
    expect(tester.getSize(find.byType(SakinahCard)).height, height);
    await show(kSakinahAudio, 261);
    expect(find.byType(Slider), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
