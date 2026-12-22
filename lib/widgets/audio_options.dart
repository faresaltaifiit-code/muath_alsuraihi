import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

/// The speeds offered wherever a recitation is heard beside its text.
const kListeningSpeeds = [1.0, 1.25, 1.5, 1.75, 2.0];

/// The recitations and the repetition for hifz can be slowed down as well.
const kRecitationSpeeds = [.75, ...kListeningSpeeds];

String speedLabel(double speed) =>
    '×${speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}';

String audioTime(Duration value) {
  String two(int part) => part.remainder(60).toString().padLeft(2, '0');
  return value.inHours > 0
      ? '${value.inHours}:${two(value.inMinutes)}:${two(value.inSeconds)}'
      : '${value.inMinutes}:${two(value.inSeconds)}';
}

/// The speed one press goes to: the next one up, then round to the slowest.
double nextSpeed(double current, List<double> speeds) =>
    speeds.firstWhere((speed) => speed > current + .001, orElse: () => speeds.first);

/// The line of time of a recording, in gold on a green card. Without
/// [onChanged] it stands empty.
class AudioLine extends StatelessWidget {
  const AudioLine({super.key, required this.value, required this.max, required this.onChanged, required this.onChangeEnd});
  final double value, max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 5,
          activeTrackColor: AppColors.softGold,
          inactiveTrackColor: Colors.white24,
          disabledActiveTrackColor: Colors.white24,
          disabledInactiveTrackColor: Colors.white24,
          thumbColor: AppColors.softGold,
          overlayShape: SliderComponentShape.noOverlay,
          thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 6, disabledThumbRadius: 0),
        ),
        child: Slider(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          value: value,
          max: max,
          semanticFormatterCallback: (value) =>
              audioTime(Duration(milliseconds: value.round())),
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      );
}
