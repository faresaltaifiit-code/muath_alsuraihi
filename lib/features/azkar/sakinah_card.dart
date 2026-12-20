import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/adhkar_audio.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/player_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../../widgets/audio_options.dart';

/// «آيات السكينة», played and repeated from its own card. The line of time is
/// there only from the start of the recording to its end.
class SakinahCard extends StatefulWidget {
  const SakinahCard({super.key, this.tight = false});
  final bool tight;

  /// How the line of time opens, and whatever makes room for it.
  static const opening = Duration(milliseconds: 260);
  static const openingCurve = Curves.easeInOutCubic;

  /// Whether the recording is in use, from its start to its end.
  static bool inUse(PlayerProvider? player) =>
      player != null &&
      player.currentSurah?.id == kSakinahAudio.id &&
      (player.isPlaying ||
          player.position < _lengthOf(player) - const Duration(seconds: 1));

  static Duration _lengthOf(PlayerProvider player) =>
      player.duration > Duration.zero
          ? player.duration
          : Duration(seconds: kSakinahAudio.durationSeconds);

  @override
  State<SakinahCard> createState() => _SakinahCardState();
}

class _SakinahCardState extends State<SakinahCard> {
  static const _audio = kSakinahAudio;
  double? _drag;

  Widget _control(String label, Widget child, VoidCallback? onPressed) =>
      IconButton(
        tooltip: label,
        onPressed: onPressed,
        color: AppColors.softGold,
        disabledColor: AppColors.softGold.withValues(alpha: .4),
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        padding: EdgeInsets.zero,
        icon: child,
      );

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    final current = player != null && player.currentSurah?.id == _audio.id;
    final playing = current && player.isPlaying;
    final open = SakinahCard.inUse(player);
    final repeat = player?.clipRepeat ?? (times: 1, time: 1);

    // Large text stays readable here without squeezing the buttons.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: GreenBanner(
        padding: EdgeInsetsDirectional.fromSTEB(
            14, widget.tight ? 4 : 8, 12, widget.tight ? 4 : 8),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : SakinahCard.opening,
          curve: SakinahCard.openingCurve,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                      color: AppColors.softGold, shape: BoxShape.circle),
                  child: SizedBox.square(
                      dimension: 44,
                      child: Icon(Icons.spa_outlined,
                          color: AppColors.forestGreen, size: 25)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(_audio.name,
                            style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 22,
                                height: 1.45,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                      ),
                      Text(
                        switch (repeat) {
                          _ when current && player.error != null => player.error!,
                          (times: 1, time: _) => _audio.reciterName,
                          (times: 0, time: _) => 'يتكرر حتى توقفه',
                          (:final times, time: 1) => 'يتكرر $times مرات',
                          (:final times, :final time) => 'المرة $time من $times',
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.softGold, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                _control(
                    'تكرار المقطع',
                    _RepeatMark(repeat, AppColors.softGold),
                    player == null
                        ? null
                        // Each tap takes the next: 3, 7, on and on, once.
                        : () => unawaited(player.setClipRepeat(
                            switch (repeat.times) { 1 => 3, 3 => 7, 7 => 0, _ => 1 }))),
                _control(
                    'سرعة القراءة',
                    FittedBox(
                      child: Text(speedLabel(player?.speed ?? 1),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 15,
                              color: AppColors.softGold,
                              fontWeight: FontWeight.w700)),
                    ),
                    player == null
                        ? null
                        : () => unawaited(player.changeSpeed(
                            nextSpeed(player.speed, kListeningSpeeds)))),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: playing ? 'إيقاف مؤقت' : 'استمع إلى ${_audio.name}',
                  onPressed: player == null
                      ? null
                      : () => unawaited(current
                          ? player.togglePlayPause()
                          : player.prepareSurah(_audio, autoplay: true)),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.softGold,
                    foregroundColor: AppColors.forestGreen,
                    fixedSize: const Size.square(46),
                    padding: EdgeInsets.zero,
                  ),
                  icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 29),
                ),
              ]),
              if (open && player != null)
                _timeLine(player, SakinahCard._lengthOf(player)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeLine(PlayerProvider player, Duration length) {
    final total = length.inMilliseconds.toDouble();
    final at = (_drag ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, total);
    const small = TextStyle(
        color: AppColors.softGold,
        fontSize: 12,
        height: 1.1,
        fontFeatures: [FontFeature.tabularFigures()]);
    return SizedBox(
      height: 44,
      child: Row(children: [
        _control('رجوع 10 ثوانٍ', const Icon(Icons.replay_10_rounded, size: 27),
            () => player.skipBy(const Duration(seconds: -10))),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: AppColors.softGold,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: AppColors.softGold,
                  overlayShape: SliderComponentShape.noOverlay,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: SizedBox(
                  height: 26,
                  child: Slider(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    value: at,
                    max: total,
                    semanticFormatterCallback: (value) =>
                        audioTime(Duration(milliseconds: value.round())),
                    onChanged: (value) => setState(() => _drag = value),
                    onChangeEnd: (value) async {
                      await player.seek(Duration(milliseconds: value.round()));
                      if (mounted) setState(() => _drag = null);
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(audioTime(Duration(milliseconds: at.round())),
                        style: small),
                    Text(audioTime(length), style: small),
                  ],
                ),
              ),
            ],
          ),
        ),
        _control('تقديم 10 ثوانٍ', const Icon(Icons.forward_10_rounded, size: 27),
            () => player.skipBy(const Duration(seconds: 10))),
      ]),
    );
  }
}

/// Gold while the recording repeats, with how often below it.
class _RepeatMark extends StatelessWidget {
  const _RepeatMark(this.repeat, this.color);
  final ClipRepeat repeat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (repeat.times == 1) return Icon(Icons.repeat_rounded, size: 25, color: color);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
              color: AppColors.goldAccent, shape: BoxShape.circle),
          child: const Icon(Icons.repeat_rounded, size: 21, color: Colors.white),
        ),
        Positioned(
          bottom: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.goldAccent),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              repeat.times == 0 ? '∞' : '${repeat.times}',
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                  fontSize: 10,
                  height: 1.3,
                  color: AppColors.goldAccent,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
