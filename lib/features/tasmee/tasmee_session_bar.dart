import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/app_colors.dart';
import 'tasmee_widgets.dart';

/// The foot of a session: one line naming the page and what there is to say,
/// then the controls, with the ring of the score rising between them.
class TasmeeSessionBar extends StatelessWidget {
  const TasmeeSessionBar({
    super.key,
    required this.title,
    required this.onPrevious,
    required this.onNext,
    required this.note,
    required this.score,
    required this.words,
    required this.hearing,
    required this.since,
    required this.color,
    required this.before,
    required this.after,
  });

  /// The surah and the page before the reader.
  final String title;
  final VoidCallback? onPrevious, onNext;
  final Widget note;

  /// Null until something has been judged.
  final int? score;

  /// How many have been recited: the microphone beats with each.
  final int words;

  /// Whether the reader listens to an ayah instead of reciting.
  final bool hearing;
  final DateTime? since;
  final Color color;
  final List<Widget> before, after;

  static const _ring = 54.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final line = DividerTheme.of(context).color ?? Colors.transparent;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // The home indicator needs less room than its safe area leaves.
    final foot = theme.platform == TargetPlatform.iOS && bottom > 20
        ? bottom - 18
        : bottom;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 30,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: _half(
                          AlignmentDirectional.centerStart,
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _turn(
                                'الصفحة السابقة',
                                Icons.chevron_left,
                                theme.colorScheme.secondary,
                                onPrevious,
                              ),
                              Text(
                                title,
                                style: TextStyle(
                                  fontFamily: AppFonts.title,
                                  fontSize: narrow ? 16 : 18,
                                  height: 1.3,
                                  color: dark
                                      ? AppColors.softGold
                                      : AppColors.forestGreen,
                                ),
                              ),
                              _turn(
                                'الصفحة التالية',
                                Icons.chevron_right,
                                theme.colorScheme.secondary,
                                onNext,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: _ring + 4),
                      Expanded(
                        child: _half(AlignmentDirectional.centerEnd, note),
                      ),
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(top: BorderSide(color: line)),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(10, 0, 10, foot),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ...before,
                      SizedBox(
                        width: narrow ? 58 : 70,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _clock(narrow ? 11.5 : 12.5),
                        ),
                      ),
                      ...after,
                    ],
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: 1,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: _ring,
                  height: _ring,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: line),
                  ),
                  child: _score(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _half(AlignmentGeometry alignment, Widget child) => Align(
    alignment: alignment,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: child,
    ),
  );

  static Widget _turn(
    String label,
    IconData icon,
    Color gold,
    VoidCallback? onTap,
  ) => Tooltip(
    message: label,
    child: InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: SizedBox(
        width: 34,
        height: 30,
        child: Icon(
          icon,
          size: 24,
          color: gold.withValues(alpha: onTap == null ? .25 : 1),
        ),
      ),
    ),
  );

  Widget _listening(double size) => hearing
      ? SizedBox.square(
          dimension: size,
          child: Icon(Icons.headphones, size: size * .7, color: color),
        )
      : Semantics(
          label: 'الميكروفون يستمع',
          child: HeardBeat(words: words, size: size, color: color),
        );

  Widget _score() {
    final score = this.score;
    if (score == null) return Center(child: _listening(42));
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: CircularProgressIndicator(
            value: score / 100,
            strokeWidth: 3.5,
            strokeCap: StrokeCap.round,
            color: color,
            backgroundColor: color.withValues(alpha: .15),
          ),
        ),
        Center(
          child: Text(
            '$score%',
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.noScaling,
            semanticsLabel: 'الدقة $score بالمئة',
            style: TextStyle(
              fontFamily: AppFonts.text,
              fontSize: AppText.small,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _clock(double size) => SizedBox(
    height: 18,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          if (score != null) _listening(18),
          if (since case final since?)
            ElapsedTime(since: since, fontSize: size, color: color),
        ],
      ),
    ),
  );
}

/// A few words beside the page's number, some with a button after them.
class TasmeeNote extends StatelessWidget {
  const TasmeeNote(
    String this.text, {
    super.key,
    required Color this.color,
    this.icon,
    this.action,
    this.onAction,
    this.hint,
    this.onTap,
  });

  /// The button that turns back to the page being recited.
  const TasmeeNote.back({super.key, required this.onAction})
    : text = null,
      color = null,
      icon = null,
      hint = null,
      onTap = null,
      action = 'ارجع لموضعك';

  final String? text, action, hint;
  final Color? color;
  final IconData? icon;
  final VoidCallback? onAction, onTap;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: AppFonts.text,
      fontSize: AppText.body,
      height: 1.3,
      fontWeight: FontWeight.w700,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (text case final text?)
          Semantics(
            hint: hint,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(15),
              child: SizedBox(
                height: 30,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      if (icon != null) Icon(icon, size: 17, color: color),
                      Text(text, style: style.copyWith(color: color)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (action case final action?)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Material(
              color: AppColors.forestGreen,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onAction,
                child: SizedBox(
                  height: 28,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        action,
                        style: style.copyWith(
                          color: AppColors.softGold,
                          fontSize: AppText.small,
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
}
