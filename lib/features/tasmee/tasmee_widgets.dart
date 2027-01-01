import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';

/// Full-width pill for the one main action of a Tasmee screen.
final tasmeePrimaryStyle = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  backgroundColor: AppColors.forestGreen,
  foregroundColor: Colors.white,
  textStyle: const TextStyle(
    fontFamily: AppFonts.text,
    fontSize: AppText.row,
    fontWeight: FontWeight.w700,
  ),
);

final tasmeeSecondaryStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 54),
  foregroundColor: AppColors.emerald,
  padding: const EdgeInsets.symmetric(horizontal: 18),
  side: const BorderSide(color: AppColors.emerald),
  textStyle: const TextStyle(
    fontFamily: AppFonts.text,
    fontSize: AppText.body,
    fontWeight: FontWeight.w700,
  ),
);

/// The green card that heads every Tasmee screen, as the playing surah's row.
class TasmeeHero extends StatelessWidget {
  const TasmeeHero({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.progress,
    this.onTap,
    this.dense = false,
  });

  /// Lower, to leave the room to a Mushaf page below it.
  final bool dense;
  final Widget leading;
  final String title, subtitle;
  final Widget? trailing;
  final double? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.emerald, AppColors.forestGreen],
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: dense
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 7)
                : const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    leading,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: text.titleMedium?.copyWith(
                              color: AppColors.darkText,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: text.bodyMedium?.copyWith(
                              color: AppColors.darkText.withValues(alpha: .85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
                if (progress != null) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      color: AppColors.softGold,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The microphone badge. It beats once for each newly followed word, so the
/// reader can see that they are being heard.
class HeardBeat extends StatelessWidget {
  const HeardBeat({
    super.key,
    required this.words,
    required this.color,
    this.size = 46,
  });
  final Color color;
  final int words;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(words),
    tween: Tween(begin: words == 0 ? 0 : 1, end: 0),
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOut,
    builder: (context, beat, child) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: .12 + .2 * beat),
      ),
      child: Transform.scale(scale: 1 + .18 * beat, child: child),
    ),
    child: Icon(Icons.mic, color: color, size: size * .62),
  );
}

class ElapsedTime extends StatefulWidget {
  const ElapsedTime({
    super.key,
    required this.since,
    required this.color,
    this.fontSize = 18,
  });
  final Color color;
  final DateTime since;
  final double fontSize;
  @override
  State<ElapsedTime> createState() => _ElapsedTimeState();
}

class _ElapsedTimeState extends State<ElapsedTime> {
  late final _timer = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    durationLabel(DateTime.now().difference(widget.since).inSeconds),
    textDirection: TextDirection.ltr,
    style: TextStyle(
      color: widget.color,
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// One of the live figures above the page.
class TasmeeChip extends StatelessWidget {
  const TasmeeChip({super.key, required this.children, this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      shape: StadiumBorder(
        side: BorderSide(color: theme.dividerTheme.color ?? theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 32,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// An icon over its label; these share the session's control bar.
class TasmeeControl extends StatelessWidget {
  const TasmeeControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.flex = 1,
    this.slim = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final int flex;

  /// Lower, to leave the room to the Mushaf page above it.
  final bool slim;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Text(
      label,
      textAlign: TextAlign.center,
      maxLines: slim ? 1 : null,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurface,
        fontWeight: FontWeight.w500,
        fontSize: slim ? 12.5 : null,
        height: slim ? 1.15 : null,
      ),
    );
    return Expanded(
      flex: flex,
      child: Opacity(
        opacity: onPressed == null ? .4 : 1,
        child: Semantics(
          button: true,
          enabled: onPressed != null,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: Padding(
              padding: slim
                  ? const EdgeInsets.fromLTRB(2, 5, 2, 4)
                  : const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    color: theme.colorScheme.secondary,
                    size: slim ? 22 : 24,
                  ),
                  SizedBox(height: slim ? 2 : 4),
                  if (slim)
                    FittedBox(fit: BoxFit.scaleDown, child: text)
                  else
                    text,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Holds the main actions at the bottom, within reach of the thumb.
class TasmeeActionBar extends StatelessWidget {
  const TasmeeActionBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        top: BorderSide(
          color: DividerTheme.of(context).color ?? Colors.transparent,
        ),
      ),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class TasmeeStat extends StatelessWidget {
  const TasmeeStat({super.key, required this.value, required this.label});
  final String value, label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            Text(
              value,
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: AppText.card,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    ),
  );
}

/// A mistake in the result. It opens to show the ayah whole with the mistaken
/// word marked, and plays it where the recitation's times are known.
class TasmeeMistakeCard extends StatelessWidget {
  const TasmeeMistakeCard({
    super.key,
    required this.mark,
    required this.verse,
    required this.token,
    this.start = 0,
    required this.details,
    required this.open,
    required this.playing,
    required this.loading,
    required this.repeat,
    required this.canPlay,
    required this.onOpen,
    required this.onPlay,
    required this.onRepeat,
    this.progress,
    this.onDismiss,
  });

  final Widget mark;
  final TasmeeVerse verse;
  final int token;

  /// Where the ayah itself begins in the text, after a basmala.
  final int start;
  final String details;
  final bool open, playing, loading, repeat, canPlay;
  final Stream<double>? progress;
  final VoidCallback? onPlay;
  final VoidCallback onOpen, onRepeat;

  /// Takes the mistake out of the result, where the reader made none.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final dark = theme.brightness == Brightness.dark;
    final border = theme.dividerTheme.color ?? theme.dividerColor;
    final word = verse.tokens[token];
    final strong = dark ? AppColors.softGold : AppColors.forestGreen;
    final label = loading
        ? 'تحميل…'
        : playing
        ? 'إيقاف'
        : 'اسمع الآية';
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: open ? AppColors.emerald : border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  mark,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          word.group(0)!,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        Text(details, style: text.bodySmall),
                      ],
                    ),
                  ),
                  if (canPlay) ...[
                    const SizedBox(width: 8),
                    MergeSemantics(
                      child: Column(
                        children: [
                          IconButton(
                            tooltip: label,
                            onPressed: onPlay,
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(44),
                              backgroundColor: playing
                                  ? AppColors.emerald
                                  : AppColors.emerald.withValues(alpha: .14),
                              foregroundColor: playing
                                  ? Colors.white
                                  : AppColors.emerald,
                            ),
                            icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 26,
                            ),
                          ),
                          ExcludeSemantics(
                            child: Text(
                              label,
                              style: text.bodySmall?.copyWith(
                                color: strong,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                children: [
                  const Divider(),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: verse.text.substring(start, word.start)),
                        TextSpan(
                          text: word.group(0),
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                            backgroundColor: theme.colorScheme.errorContainer,
                          ),
                        ),
                        TextSpan(text: verse.text.substring(word.end)),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w400,
                      fontSize: AppText.section,
                      height: 2,
                    ),
                  ),
                  if (canPlay) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: StreamBuilder<double>(
                        stream: progress,
                        builder: (context, snapshot) => LinearProgressIndicator(
                          value: loading
                              ? null
                              : progress == null
                              ? 0
                              : snapshot.data ?? 0,
                          minHeight: 5,
                          color: AppColors.emerald,
                          backgroundColor: AppColors.emerald.withValues(
                            alpha: .14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'بصوت $kReciterName',
                            style: text.bodySmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          avatar: Icon(
                            Icons.repeat_rounded,
                            size: 18,
                            color: repeat ? AppColors.forestGreen : strong,
                          ),
                          label: const Text('تكرار الآية'),
                          labelStyle: TextStyle(
                            fontFamily: AppFonts.text,
                            fontSize: AppText.small,
                            fontWeight: FontWeight.w700,
                            color: repeat ? AppColors.forestGreen : strong,
                          ),
                          selected: repeat,
                          showCheckmark: false,
                          selectedColor: AppColors.softGold,
                          backgroundColor: Colors.transparent,
                          shape: StadiumBorder(
                            side: BorderSide(
                              color: repeat ? AppColors.softGold : border,
                            ),
                          ),
                          onSelected: (_) => onRepeat(),
                        ),
                      ],
                    ),
                  ],
                  if (onDismiss != null) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: onDismiss,
                      icon: const Icon(Icons.check_rounded, size: 20),
                      label: const Text('ما أخطأت'),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
