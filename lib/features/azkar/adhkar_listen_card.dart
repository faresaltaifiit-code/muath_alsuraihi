import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/adhkar_audio.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../widgets/audio_options.dart';
import '../player/presentation/player_screen.dart';

/// Plays a set of adhkar in the app's own player, so that it goes on with the
/// screen locked, while the reader stays on the text. Stands on a green card.
class AdhkarPlayer extends StatefulWidget {
  const AdhkarPlayer(this.audio, {super.key, this.from});

  final SurahModel audio;

  /// The dhikr on the screen, from which the recording starts.
  final String? from;

  @override
  State<AdhkarPlayer> createState() => _AdhkarPlayerState();
}

class _AdhkarPlayerState extends State<AdhkarPlayer> {
  bool _choosingSpeed = false;

  static const _quiet = Color(0x26FFFFFF);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    if (player == null) return const SizedBox.shrink();
    final audio = widget.audio;
    final current = player.currentSurah?.id == audio.id;
    final resumable = current &&
        player.position < Duration(seconds: audio.durationSeconds - 1);
    final playing = resumable && player.isPlaying;
    final position = current ? player.position : Duration.zero;

    final starts = kAdhkarStarts[audio.id] ?? const <String, int>{};
    final times = starts.values.toList();
    final at = times.lastIndexWhere((time) => time <= position.inMilliseconds);

    Widget skip(IconData icon, String label, int to) => IconButton(
          tooltip: label,
          onPressed: resumable && to >= 0 && to < times.length
              ? () => unawaited(player.seek(Duration(milliseconds: times[to])))
              : null,
          style: IconButton.styleFrom(
            backgroundColor: _quiet,
            disabledBackgroundColor: const Color(0x14FFFFFF),
            foregroundColor: AppColors.softGold,
            disabledForegroundColor: AppColors.softGold.withValues(alpha: .4),
            fixedSize: const Size.square(44),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(icon, size: 24),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      // Large text stays readable here without squeezing the buttons.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // The line of time runs from the right, and the arrows with it.
                skip(Icons.skip_next_rounded, 'الذكر السابق', at - 1),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: playing
                      ? 'إيقاف مؤقت'
                      : 'استمع إلى ${audio.name} بصوت ${audio.reciterName}',
                  onPressed: () => unawaited(resumable
                      ? player.togglePlayPause()
                      : player.prepareSurah(audio, autoplay: true,
                          // One that has ended starts again from its beginning.
                          initialPosition: Duration(
                              milliseconds: current ? 0 : starts[widget.from] ?? 0))),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.softGold,
                    foregroundColor: AppColors.forestGreen,
                    fixedSize: const Size.square(54),
                    padding: EdgeInsets.zero,
                  ),
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 6),
                skip(Icons.skip_previous_rounded, 'الذكر التالي', at + 1),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: !current
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    PlayerScreen(surah: audio, viewOnly: true),
                              ),
                            ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(audio.reciterName,
                                style: const TextStyle(
                                    color: AppColors.softGold, fontSize: 13)),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${audioTime(position)} / ${audio.durationText}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: 'سرعة القراءة',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.softGold,
                      foregroundColor: AppColors.forestGreen,
                      minimumSize: const Size(66, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () =>
                        setState(() => _choosingSpeed = !_choosingSpeed),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Text(speedLabel(player.speed),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        const Icon(Icons.speed_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_choosingSpeed) ...[
              const SizedBox(height: 12),
              AudioChoiceRow<double>(
                options: kListeningSpeeds,
                selected: player.speed,
                label: speedLabel,
                color: _quiet,
                ink: Colors.white,
                selectedColor: AppColors.softGold,
                selectedInk: AppColors.forestGreen,
                onSelected: (speed) {
                  setState(() => _choosingSpeed = false);
                  unawaited(player.changeSpeed(speed));
                },
              ),
            ],
            if (player.error case final error? when current) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: const TextStyle(color: AppColors.softGold, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
