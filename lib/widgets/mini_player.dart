import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/constants/adhkar_audio.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_strings.dart';
import '../core/services/clip_repeat.dart';
import '../features/azkar/azkar_screen.dart';
import '../features/player/presentation/player_screen.dart';
import '../providers/player_provider.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final surah = player.currentSurah;
    if (surah == null || !player.miniPlayerVisible) {
      return const SizedBox.shrink();
    }
    if (player.miniPlayerHidden) return const _HiddenMiniPlayer();
    final duration = player.duration;
    final progress = duration > Duration.zero
        ? (player.position.inMilliseconds / duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? AppColors.darkSecondarySurface
              : AppColors.lightSecondarySurface,
          border: Border.all(color: theme.dividerColor),
          borderRadius: BorderRadius.circular(22),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => repeatsAsClip(surah)
                // Its player is its card there.
                ? const AzkarScreen()
                : PlayerScreen(surah: surah, viewOnly: true)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: [AppColors.emerald, AppColors.forestGreen]),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Center(
                        child: adhkarAudioIcon(surah.id) != null ? Icon(adhkarAudioIcon(surah.id), color: AppColors.softGold) : Text(
                          '${surah.number}',
                          style: const TextStyle(
                            color: AppColors.softGold,
                            fontFamily: AppFonts.title,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            surah.number > 0
                                ? 'سورة ${surah.displayName}'
                                : surah.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontFamily: AppFonts.title,
                                  fontWeight: FontWeight.w700,
                                  fontSize: AppText.card,
                                ),
                          ),
                          Text(
                            surah.number > 0 ? kReciterName : surah.reciterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => player.setMiniPlayerHidden(true),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: theme.textTheme.bodyMedium?.color,
                      ),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                      label: const Text('إخفاء'),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: player.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                      onPressed: player.togglePlayPause,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.goldAccent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(42, 42),
                        maximumSize: const Size(42, 42),
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      icon: Icon(player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      color: AppColors.goldAccent,
                      backgroundColor: AppColors.trackOf(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What is left of the mini player once hidden: press it to bring it back.
class _HiddenMiniPlayer extends StatelessWidget {
  const _HiddenMiniPlayer();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final surah = player.currentSurah!;
    final theme = Theme.of(context);
    final shape = StadiumBorder(side: BorderSide(color: theme.dividerColor));
    return Align(
      heightFactor: 1,
      child: Material(
        color: theme.brightness == Brightness.dark
            ? AppColors.darkSecondarySurface
            : AppColors.lightSecondarySurface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InkWell(
                onTap: () => player.setMiniPlayerHidden(false),
                child: Semantics(
                  button: true,
                  label: 'إظهار المشغل',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.keyboard_arrow_up_rounded, size: 22),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              surah.number > 0
                                  ? 'سورة ${surah.displayName}'
                                  : surah.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: player.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
              onPressed: player.togglePlayPause,
              color: AppColors.goldAccent,
              icon: Icon(player.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
