import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/adhkar_audio.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/player_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../../widgets/audio_options.dart';

enum _Choice { repeat, speed }

/// The player of «آيات السكينة»: a recording only, heard as often as wished.
/// [PlayerScreen] shows it and starts the recording.
class SakinahScreen extends StatefulWidget {
  const SakinahScreen({super.key});

  @override
  State<SakinahScreen> createState() => _SakinahScreenState();
}

class _SakinahScreenState extends State<SakinahScreen> {
  static const _audio = kSakinahAudio;
  _Choice? _choosing;
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final strong = dark ? AppColors.softGold : AppColors.forestGreen;
    final onStrong = dark ? AppColors.forestGreen : Colors.white;
    final current = player.currentSurah?.id == _audio.id;
    final length = current && player.duration > Duration.zero
        ? player.duration
        : const Duration(seconds: 261);
    final total = length.inMilliseconds.toDouble();
    final at = (_drag ??
            (current ? player.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, total);
    final playing = current && player.isPlaying;
    final repeat = player.clipRepeat;
    final repeating = repeat.times != 1;
    final small = theme.textTheme.bodyMedium?.copyWith(
        fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()]);

    Widget control(String label, Widget child, VoidCallback? onPressed) =>
        IconButton(
          tooltip: label,
          onPressed: onPressed,
          color: strong,
          constraints: const BoxConstraints.tightFor(width: 52, height: 52),
          padding: EdgeInsets.zero,
          icon: child,
        );

    return Scaffold(
      appBar: AppBar(title: Text(_audio.name)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final disc = math.min(box.maxWidth * .56, box.maxHeight * .36);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                children: [
                  _Disc(size: disc),
                  const SizedBox(height: 20),
                  Text(_audio.name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall
                          ?.copyWith(fontFamily: 'Amiri', fontSize: 34)),
                  if (_audio.reciterName.isNotEmpty)
                    Text(_audio.reciterName, style: theme.textTheme.bodyLarge),
                  if (player.error != null) ...[
                    const SizedBox(height: 10),
                    Text(player.error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent)),
                  ],
                  const SizedBox(height: 16),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 5,
                      activeTrackColor: AppColors.goldAccent,
                      inactiveTrackColor: theme.dividerColor,
                      thumbColor: AppColors.goldAccent,
                      overlayColor: AppColors.goldAccent.withValues(alpha: .12),
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      value: at,
                      max: total,
                      semanticFormatterCallback: (value) =>
                          audioTime(Duration(milliseconds: value.round())),
                      onChanged: current
                          ? (value) => setState(() => _drag = value)
                          : null,
                      onChangeEnd: (value) async {
                        await player.seek(Duration(milliseconds: value.round()));
                        if (mounted) setState(() => _drag = null);
                      },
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
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      spacing: 12,
                      children: [
                        control('تكرار المقطع', _RepeatMark(repeat, strong),
                            () => _toggle(_Choice.repeat)),
                        control(
                            'رجوع 10 ثوانٍ',
                            const Icon(Icons.replay_10_rounded, size: 34),
                            current
                                ? () => player.skipBy(const Duration(seconds: -10))
                                : null),
                        IconButton(
                          tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
                          onPressed: () => unawaited(current
                              ? player.togglePlayPause()
                              : player.prepareSurah(_audio, autoplay: true)),
                          style: IconButton.styleFrom(
                            backgroundColor: strong,
                            foregroundColor: onStrong,
                            fixedSize: const Size.square(76),
                          ),
                          icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 42),
                        ),
                        control(
                            'تقديم 10 ثوانٍ',
                            const Icon(Icons.forward_10_rounded, size: 34),
                            current
                                ? () => player.skipBy(const Duration(seconds: 10))
                                : null),
                        control(
                            'سرعة القراءة',
                            FittedBox(
                              child: Text(speedLabel(player.speed),
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: 18,
                                      color: strong,
                                      fontWeight: FontWeight.w700)),
                            ),
                            () => _toggle(_Choice.speed)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_choosing != null)
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          spacing: 10,
                          children: [
                            Text(
                              _choosing == _Choice.repeat
                                  ? 'كم مرة يتكرر المقطع؟'
                                  : 'سرعة القراءة',
                              style: theme.textTheme.bodyMedium,
                            ),
                            if (_choosing == _Choice.repeat)
                              _row<int>(const [1, 3, 7, 0], repeat.times,
                                  (times) => switch (times) {
                                        1 => 'بدون',
                                        0 => 'مستمر',
                                        3 => '3 مرات',
                                        _ => '$times مرات',
                                      },
                                  player.setClipRepeat)
                            else
                              _row<double>(kListeningSpeeds, player.speed,
                                  speedLabel, player.changeSpeed),
                          ],
                        ),
                      ),
                    )
                  else if (repeating)
                    Text(
                      repeat.times == 0
                          ? 'يتكرر حتى توقفه'
                          : 'المرة ${repeat.time} من ${repeat.times}',
                      style: theme.textTheme.bodyMedium,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _toggle(_Choice choice) =>
      setState(() => _choosing = _choosing == choice ? null : choice);

  Widget _row<T>(List<T> options, T selected, String Function(T) label,
      FutureOr<void> Function(T) onSelected) {
    final theme = Theme.of(context);
    return AudioChoiceRow<T>(
      options: options,
      selected: selected,
      label: label,
      color: theme.scaffoldBackgroundColor,
      ink: theme.colorScheme.onSurface,
      selectedColor: AppColors.forestGreen,
      selectedInk: AppColors.softGold,
      onSelected: onSelected,
    );
  }
}

/// Gold while the recording repeats, with which hearing this is below it.
class _RepeatMark extends StatelessWidget {
  const _RepeatMark(this.repeat, this.color);
  final ClipRepeat repeat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (repeat.times == 1) return Icon(Icons.repeat_rounded, size: 30, color: color);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: const BoxDecoration(
              color: AppColors.goldAccent, shape: BoxShape.circle),
          child: const Icon(Icons.repeat_rounded, size: 26, color: Colors.white),
        ),
        Positioned(
          bottom: -8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.goldAccent),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              repeat.times == 0 ? '∞' : '${repeat.time}/${repeat.times}',
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                  fontSize: 11,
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

class _Disc extends StatelessWidget {
  const _Disc({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.emerald, AppColors.forestGreen],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.forestGreen.withValues(alpha: .25),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            StarOrnament(color: Colors.white, size: size * .98),
            Icon(Icons.spa_outlined, size: size * .36, color: AppColors.softGold),
          ],
        ),
      );
}
