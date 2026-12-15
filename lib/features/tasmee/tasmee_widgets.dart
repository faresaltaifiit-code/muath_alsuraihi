import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import 'tasmee_review.dart';

/// Full-width pill for the one main action of a Tasmee screen.
final tasmeePrimaryStyle = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  backgroundColor: AppColors.emerald,
  foregroundColor: Colors.white,
  textStyle: const TextStyle(
    fontFamily: 'Tajawal',
    fontSize: 17,
    fontWeight: FontWeight.w700,
  ),
);

final tasmeeSecondaryStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 54),
  foregroundColor: AppColors.emerald,
  padding: const EdgeInsets.symmetric(horizontal: 18),
  side: const BorderSide(color: AppColors.emerald),
  textStyle: const TextStyle(
    fontFamily: 'Tajawal',
    fontSize: 15,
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
  });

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
            padding: const EdgeInsets.all(16),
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
  const HeardBeat({super.key, required this.words});
  final int words;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(words),
    tween: Tween(begin: words == 0 ? 0 : 1, end: 0),
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOut,
    builder: (context, beat, child) => Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: .18 + .22 * beat),
      ),
      child: Transform.scale(scale: 1 + .18 * beat, child: child),
    ),
    child: const Icon(Icons.mic, color: AppColors.softGold, size: 26),
  );
}

class ElapsedTime extends StatefulWidget {
  const ElapsedTime({super.key, required this.since});
  final DateTime since;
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
    style: const TextStyle(
      color: AppColors.softGold,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );
}

/// An icon over its label; three of these share the session's control bar.
class TasmeeControl extends StatelessWidget {
  const TasmeeControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Opacity(
        opacity: onPressed == null ? .4 : 1,
        child: Semantics(
          button: true,
          enabled: onPressed != null,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: theme.colorScheme.secondary, size: 24),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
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
        top: BorderSide(color: DividerTheme.of(context).color ?? Colors.transparent),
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
                fontSize: 20,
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
