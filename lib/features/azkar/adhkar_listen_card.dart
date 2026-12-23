import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/adhkar_audio.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../../widgets/audio_options.dart';
import '../player/presentation/player_screen.dart';

/// The foot of the reading page, the same in every section: «repeat» and
/// «share», above the green bar of the recording where the section has one. It
/// keeps one size all the time.
///
/// The recording plays in the app's own player, so that it goes on with the
/// screen locked, while the reader stays on the text.
class DhikrBar extends StatefulWidget {
  const DhikrBar({
    super.key,
    required this.restartLabel,
    required this.onRestart,
    required this.onShare,
    this.audio,
    this.from,
    this.onPlaced,
  });

  final String restartLabel;
  final VoidCallback onRestart;
  final void Function(BuildContext button) onShare;
  final SurahModel? audio;

  /// The dhikr on the screen, from which the recording starts.
  final String? from;

  /// The reader moved the recording to another place.
  final ValueChanged<Duration>? onPlaced;

  @override
  State<DhikrBar> createState() => _DhikrBarState();
}

class _DhikrBarState extends State<DhikrBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, room) => _bar(context, room.maxWidth < 318));

  Widget _bar(BuildContext context, bool small) {
    final player = context.watch<PlayerProvider?>();
    final audio = widget.audio;
    final ink = Theme.of(context).brightness == Brightness.dark
        ? AppColors.softGold
        : AppColors.forestGreen;
    final sounds = player != null && audio != null;

    Widget side(IconData icon, String label, void Function(BuildContext) onTap) =>
        Expanded(
          child: Builder(
            builder: (button) => InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onTap(button),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 21, color: ink),
                      const SizedBox(width: 6),
                      Text(label, style: TextStyle(fontSize: AppText.body, color: ink)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );

    // Large text stays readable here without squeezing the buttons.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          side(Icons.refresh_rounded, widget.restartLabel, (_) => widget.onRestart()),
          side(Icons.share_outlined, 'مشاركة', widget.onShare),
        ]),
        if (sounds) _controls(player, audio, small),
      ]),
    );
  }

  Widget _controls(PlayerProvider player, SurahModel audio, bool small) {
    final current = player.currentSurah?.id == audio.id;
    final length = Duration(seconds: audio.durationSeconds);
    final open = current && player.position < length - const Duration(seconds: 1);
    final playing = open && player.isPlaying;
    final total = length.inMilliseconds.toDouble();
    final at = (!open ? 0.0 : _drag ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, total);
    const tiny = TextStyle(
        color: AppColors.softGold,
        fontSize: AppText.small,
        height: 1.15,
        fontFeatures: [FontFeature.tabularFigures()]);

    Future<void> place(Duration time) async {
      await player.seek(time);
      widget.onPlaced?.call(time);
    }

    Future<void> play() async {
      final starts = kAdhkarStarts[audio.id] ?? const <String, int>{};
      final from = starts[widget.from];
      if (!open) {
        // One that has ended starts again from its beginning.
        return player.prepareSurah(audio,
            autoplay: true,
            initialPosition: Duration(milliseconds: current ? 0 : from ?? 0));
      }
      // The reader went on alone while it was silent: it joins the reader.
      if (!playing && from != null && dhikrHeardAt(audio.id, player.position) != widget.from) {
        await player.seek(Duration(milliseconds: from));
      }
      await player.togglePlayPause();
    }

    Widget skip(IconData icon, String label, int seconds) => IconButton(
          tooltip: label,
          onPressed: open
              ? () async {
                  await player.skipBy(Duration(seconds: seconds));
                  widget.onPlaced?.call(player.position);
                }
              : null,
          color: AppColors.softGold,
          disabledColor: AppColors.softGold.withValues(alpha: .4),
          constraints: const BoxConstraints.tightFor(width: 42, height: 44),
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 28),
        );

    final error = current ? player.error : null;
    return GreenBanner(
      padding: EdgeInsets.fromLTRB(small ? 6 : 12, 9, small ? 6 : 12, 7),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // The line of time runs from the right, and these with it.
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          skip(Icons.replay_10_rounded, 'رجوع 10 ثوانٍ', -10),
          IconButton(
            tooltip: playing
                ? 'إيقاف مؤقت'
                : 'استمع إلى ${audio.name} بصوت ${audio.reciterName}',
            onPressed: () => unawaited(play()),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.softGold,
              foregroundColor: AppColors.forestGreen,
              fixedSize: const Size.square(46),
              minimumSize: const Size.square(46),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ),
            icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 29),
          ),
          skip(Icons.forward_10_rounded, 'تقديم 10 ثوانٍ', 10),
          Tooltip(
            message: 'سرعة القراءة',
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => unawaited(player.changeSpeed(
                  nextSpeed(player.speed, kListeningSpeeds))),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Container(
                    width: small ? 42 : 46,
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                          color: AppColors.softGold.withValues(alpha: .55)),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(speedLabel(player.speed),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: AppText.body,
                              color: AppColors.softGold,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
        SizedBox(height: small ? 2 : 5),
        SizedBox(
          height: 24,
          child: AudioLine(
            value: at,
            max: total,
            onChanged: open ? (value) => setState(() => _drag = value) : null,
            onChangeEnd: (value) async {
              await place(Duration(milliseconds: value.round()));
              if (mounted) setState(() => _drag = null);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(children: [
            Text(audioTime(Duration(milliseconds: at.round())), style: tiny),
            Expanded(
              child: InkWell(
                onTap: !current
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => PlayerScreen(surah: audio, viewOnly: true))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(error ?? audio.reciterName,
                        maxLines: 1,
                        style: tiny.copyWith(
                            fontSize: AppText.small,
                            color: error == null ? Colors.white : AppColors.softGold)),
                  ),
                ),
              ),
            ),
            Text(audio.durationText, style: tiny),
          ]),
        ),
      ]),
    );
  }
}
