import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_design_widgets.dart';

/// The last recitation, where it stopped, or nothing before the first one.
class ResumeListeningTile extends StatelessWidget {
  const ResumeListeningTile({super.key, this.padding = EdgeInsets.zero});

  /// Around the card, and gone with it.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final (surah, at) = context.select((PlayerProvider player) =>
        (player.lastSurah, player.lastPosition.inSeconds));
    if (surah == null) return const SizedBox.shrink();
    String two(int value) => value.remainder(60).toString().padLeft(2, '0');
    final time = at >= 3600
        ? '${at ~/ 3600}:${two(at ~/ 60)}:${two(at)}'
        : '${at ~/ 60}:${two(at)}';
    return Padding(padding: padding, child: SquareTile(
      height: 66,
      icon: Icons.headphones_rounded,
      color: AppColors.goldAccent,
      title: 'تابع الاستماع',
      subtitle: '${surah.displayName} · $time',
      progress: surah.durationSeconds <= 0
          ? 0
          : (at / surah.durationSeconds).clamp(0.0, 1.0).toDouble(),
      onTap: () {
        final player = context.read<PlayerProvider>();
        player.setMiniPlayerHidden(false);
        // Already open in the player: carry on from there, do not reload it.
        if (player.miniPlayerVisible &&
            player.currentSurah?.audioPath == surah.audioPath) {
          if (!player.isPlaying) unawaited(player.togglePlayPause());
          return;
        }
        unawaited(player.resumeLast());
      },
    ));
  }
}
