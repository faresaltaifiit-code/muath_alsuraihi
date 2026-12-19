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
