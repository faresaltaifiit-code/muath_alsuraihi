import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../providers/player_provider.dart';
import '../../player/presentation/player_screen.dart';

class MushafAudioIcon extends StatelessWidget {
  const MushafAudioIcon({super.key});
  @override
  Widget build(BuildContext context) {
    final active = context.select<PlayerProvider?, bool>((player) =>
        player?.hasPlaybackInSession == true && player?.currentSurah != null);
    return Icon(active ? Icons.headphones : Icons.headphones_outlined,
        color: active ? AppColors.goldAccent : null);
  }
}

class MushafAudioControls extends StatelessWidget {
  const MushafAudioControls({super.key});
  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    final surah = player?.currentSurah;
    if (player == null || surah == null || !player.hasPlaybackInSession) return const SizedBox.shrink();
    final progress = player.duration.inMilliseconds > 0
        ? (player.position.inMilliseconds / player.duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    return Padding(
      key: const ValueKey('mushaf-mini-player'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          height: 50,
          decoration: const BoxDecoration(gradient: LinearGradient(
            begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd,
            colors: [AppColors.emerald, AppColors.forestGreen])),
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => PlayerScreen(surah: surah, viewOnly: true))),
            child: Stack(fit: StackFit.expand, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Row(children: [
                IconButton(tooltip: player.isPlaying ? 'إيقاف مؤقت' : 'استكمال التلاوة',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.softGold, foregroundColor: AppColors.forestGreen,
                    fixedSize: const Size.square(36), minimumSize: const Size.square(36),
                    padding: EdgeInsets.zero, iconSize: 22),
                  onPressed: player.togglePlayPause,
                  icon: Icon(player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded)),
                const SizedBox(width: 6),
                Expanded(child: Text(surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: AppFonts.title, fontSize: 18, height: 1.3, color: Colors.white))),
                if (player.duration > Duration.zero)
                  Text('${_clock(player.position)} / ${_clock(player.duration)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 12, color: Colors.white70,
                      fontFeatures: [FontFeature.tabularFigures()])),
                IconButton(tooltip: 'إغلاق المشغل', color: Colors.white, iconSize: 21,
                  onPressed: player.closePlayback, icon: const Icon(Icons.close_rounded)),
              ])),
              Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(
                value: progress, minHeight: 3, color: AppColors.softGold, backgroundColor: Colors.white24)),
            ]),
          ),
        ),
      ),
    );
  }

  static String _clock(Duration value) {
    String two(int part) => part.toString().padLeft(2, '0');
    final hours = value.inHours;
    return '${hours > 0 ? '$hours:${two(value.inMinutes % 60)}' : value.inMinutes}:${two(value.inSeconds % 60)}';
  }
}
