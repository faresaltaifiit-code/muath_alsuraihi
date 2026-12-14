import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';
import 'package:muath_alsuraihi/providers/favorites_provider.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/widgets/mini_player.dart';
import 'package:muath_alsuraihi/features/player/presentation/player_screen.dart';

class _Handler extends BaseAudioHandler {}

class _Player extends PlayerProvider {
  _Player(SurahModel audio) : super.forTesting(
    handler: _Handler(), surah: audio,
    position: const Duration(seconds: 37));
  int prepares = 0;
  int notificationStarts = 0;
  @override
  Future<void> prepareSurah(SurahModel surah, {bool autoplay = false,
    Duration? initialPosition, bool keepCurrentPlaylist = false, bool Function()? shouldAutoplay}) async {
    prepares++;
  }
  @override
  Future<void> playPrayerNotification(SurahModel audio, {
    required bool Function() stillCurrent,
  }) async {
    if (stillCurrent()) notificationStarts++;
  }
}

void main() {
  for (final audio in [kAdhanAudio, kNafisAdhanAudio, kIqamaAudio]) {
    testWidgets('mini player preserves paused position: ${audio.id}', (tester) async {
      final player = _Player(audio);
      final downloads = DownloadsProvider();
      final favorites = FavoritesProvider();
      addTearDown(player.dispose);
      addTearDown(downloads.dispose);
      addTearDown(favorites.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<DownloadsProvider>.value(value: downloads),
        ChangeNotifierProvider<FavoritesProvider>.value(value: favorites),
      ], child: const MaterialApp(home: Scaffold(body: MiniPlayer()))));
      await tester.tap(find.text(audio.displayName).first);
      await tester.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(player.prepares, 0);
      expect(player.notificationStarts, 0);
      expect(player.position, const Duration(seconds: 37));
      expect(player.isPlaying, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
