import 'package:flutter/material.dart';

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

/// A row of equal choices with one of them chosen.
class AudioChoiceRow<T> extends StatelessWidget {
  const AudioChoiceRow({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
    required this.color,
    required this.ink,
    required this.selectedColor,
    required this.selectedInk,
  });

  final List<T> options;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onSelected;
  final Color color, ink, selectedColor, selectedInk;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 6,
        children: [
          for (final option in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == selected,
                child: Material(
                  color: option == selected ? selectedColor : color,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelected(option),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label(option),
                            style: TextStyle(
                              fontSize: 14,
                              color: option == selected ? selectedInk : ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}
