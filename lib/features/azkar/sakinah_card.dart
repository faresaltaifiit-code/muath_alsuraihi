import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/adhkar_audio.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/player_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../../widgets/audio_options.dart';

/// «آيات السكينة», played and repeated from its own card. From the start of
/// the recording to its end the line of time takes the place of the name; the
/// card keeps one size, so that the page around it never moves.
class SakinahCard extends StatefulWidget {
  const SakinahCard({super.key, this.tight = false});
  final bool tight;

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
    final error = current ? player.error : null;
    final repeat = player?.clipRepeat ?? (times: 1, time: 1);

    final status = switch (repeat) {
      (times: 1, time: _) => null,
      (times: 0, time: _) => 'يتكرر حتى توقفه',
      (:final times, time: 1) => 'يتكرر $times مرات',
      (:final times, :final time) => 'المرة $time من $times',
    };

    // Large text stays readable here without squeezing the buttons.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Builder(
        builder: (context) => GreenBanner(
          padding: EdgeInsetsDirectional.fromSTEB(
              14, widget.tight ? 4 : 8, 12, widget.tight ? 4 : 8),
          child: SizedBox(
            height: MediaQuery.textScalerOf(context).scale(52),
            child: Row(children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: player != null && error == null && SakinahCard.inUse(player)
                        ? _timeLine(player, SakinahCard._lengthOf(player), status)
                        : _name(error ?? status ?? _audio.reciterName),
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
                              fontSize: AppText.body,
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
          ),
        ),
      ),
    );
  }

  Widget _name(String below) => Row(children: [
        const DecoratedBox(
          decoration:
              BoxDecoration(color: AppColors.softGold, shape: BoxShape.circle),
          child: SizedBox.square(
              dimension: 44,
              child: Icon(Icons.spa_outlined,
                  color: AppColors.forestGreen, size: 25)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(_audio.name,
                    style: const TextStyle(
                        fontFamily: AppFonts.title,
                        fontSize: AppText.section,
                        height: 1.45,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(below,
                    maxLines: 1,
                    style: const TextStyle(
                        color: AppColors.softGold, fontSize: AppText.small, height: 1.3)),
              ),
            ],
          ),
        ),
      ]);

  /// The time, with the name, or how often it repeats, between its two ends.
  Widget _timeLine(PlayerProvider player, Duration length, String? status) {
    final total = length.inMilliseconds.toDouble();
    final at = (_drag ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, total);
    const small = TextStyle(
        color: AppColors.softGold,
        fontSize: AppText.small,
        height: 1.1,
        fontFeatures: [FontFeature.tabularFigures()]);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              Text(audioTime(Duration(milliseconds: at.round())), style: small),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(status ?? _audio.name,
                        style: status == null
                            ? const TextStyle(
                                fontFamily: AppFonts.title,
                                fontSize: AppText.row,
                                height: 1.4,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)
                            : const TextStyle(
                                fontSize: AppText.small, height: 1.4, color: Colors.white)),
                  ),
                ),
              ),
              Text(audioTime(length), style: small),
            ]),
          ),
        ),
        SizedBox(
          height: 26,
          child: AudioLine(
            value: at,
            max: total,
            onChanged: (value) => setState(() => _drag = value),
            onChangeEnd: (value) async {
              await player.seek(Duration(milliseconds: value.round()));
              if (mounted) setState(() => _drag = null);
            },
          ),
        ),
      ],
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
