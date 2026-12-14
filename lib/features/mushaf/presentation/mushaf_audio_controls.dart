import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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
    return Container(
      key: const ValueKey('mushaf-mini-player'),
      width: 250,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: const EdgeInsetsDirectional.only(start: 8),
      decoration: BoxDecoration(color: AppColors.forestGreen, borderRadius: BorderRadius.circular(16)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => PlayerScreen(surah: surah, viewOnly: true))),
          child: Row(children: [
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13)),
          Text(player.isPlaying ? 'قيد التشغيل' : 'متوقفة مؤقتًا', style: const TextStyle(color: Colors.white70, fontSize: 10)),
          LinearProgressIndicator(value: progress, minHeight: 3, color: AppColors.goldAccent, backgroundColor: Colors.white24),
        ])),
        IconButton(tooltip: player.isPlaying ? 'إيقاف مؤقت' : 'استكمال التلاوة',
          color: AppColors.goldAccent, onPressed: player.togglePlayPause,
          icon: Icon(player.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill)),
        IconButton(tooltip: 'إغلاق المشغل', color: Colors.white, onPressed: player.closePlayback,
          icon: const Icon(Icons.close)),
      ]))),
    );
  }
}
