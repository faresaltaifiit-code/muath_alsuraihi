import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../player/presentation/player_screen.dart';

/// Plays a set of adhkar in the app's own player, so that it goes on with the
/// screen locked, while the reader stays on the text.
class AdhkarListenCard extends StatelessWidget {
  const AdhkarListenCard(this.audio, {super.key});

  final SurahModel audio;

  static String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    if (player == null) return const SizedBox.shrink();
    final total = Duration(seconds: audio.durationSeconds);
    final current = player.currentSurah?.id == audio.id;
    final ended =
        current && player.position >= total - const Duration(seconds: 1);
    final playing = current && !ended && player.isPlaying;
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: !current
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlayerScreen(surah: audio, viewOnly: true),
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton.filled(
                    tooltip: playing ? 'إيقاف مؤقت' : 'استمع إلى ${audio.name}',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.emerald,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                    onPressed: () => current && !ended
                        ? player.togglePlayPause()
                        : player.prepareSurah(audio, autoplay: true),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'استمع إلى ${audio.name}',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          'بصوت ${audio.reciterName}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    current
                        ? '${_time(player.position)} / ${audio.durationText}'
                        : audio.durationText,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              if (current) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (player.position.inMilliseconds / total.inMilliseconds)
                      .clamp(0.0, 1.0),
                  color: AppColors.goldAccent,
                  backgroundColor: theme.dividerColor,
                ),
              ],
              const SizedBox(height: 8),
              Text(
                player.error != null && current
                    ? player.error!
                    : 'قد يختلف ترتيب التسجيل عن الترتيب المكتوب.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
