import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../player/presentation/player_screen.dart';

bool _ended(PlayerProvider player, SurahModel audio) =>
    player.position >= Duration(seconds: audio.durationSeconds - 1);

/// Plays a set of adhkar in the app's own player, so that it goes on with the
/// screen locked, while the reader stays on the text.
class AdhkarListenButton extends StatelessWidget {
  const AdhkarListenButton(this.audio, {super.key});

  final SurahModel audio;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    if (player == null) return const SizedBox.shrink();
    final resumable =
        player.currentSurah?.id == audio.id && !_ended(player, audio);
    final playing = resumable && player.isPlaying;
    return Tooltip(
      message: 'استمع إلى ${audio.name} بصوت ${audio.reciterName}',
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.softGold,
          foregroundColor: AppColors.forestGreen,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        onPressed: () => resumable
            ? player.togglePlayPause()
            : player.prepareSurah(audio, autoplay: true),
        icon: Icon(
          playing ? Icons.pause_rounded : Icons.headphones_rounded,
          size: 20,
        ),
        label: Text(playing ? 'إيقاف' : 'استمع'),
      ),
    );
  }
}

/// Where the recording is, once it has been started. Opens the full player.
class AdhkarListenStatus extends StatelessWidget {
  const AdhkarListenStatus(this.audio, {super.key});

  final SurahModel audio;

  static String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    if (player == null || player.currentSurah?.id != audio.id) {
      return const SizedBox.shrink();
    }
    const style = TextStyle(color: AppColors.softGold, fontSize: 13);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(surah: audio, viewOnly: true),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                player.error ?? 'قد يختلف ترتيب التسجيل عن الترتيب المكتوب.',
                style: style,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${_time(player.position)} / ${audio.durationText}',
              textDirection: TextDirection.ltr,
              style: style,
            ),
          ],
        ),
      ),
    );
  }
}
