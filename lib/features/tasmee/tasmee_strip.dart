import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../mushaf/data/mushaf_appearance.dart';
import '../mushaf/data/mushaf_furniture.dart';
import 'tasmee_widgets.dart';

/// Where the reader stood in the Mushaf when they began to recite there, and
/// where the recitation has taken them since.
class RecitalInMushaf {
  RecitalInMushaf(this._page, this.appearance);
  int _page;
  int get page => _page;

  /// Whether the pages were passed one after another, as in reading.
  bool get inOrder => _inOrder;
  bool _inOrder = true;

  set page(int page) {
    if ((page - _page).abs() > 1) _inOrder = false;
    _page = page;
  }

  final MushafAppearance appearance;

  /// What there is to tell the reader once back in the Mushaf.
  String? message;
}

/// A recitation on the Mushaf page itself. It begins just where the Mushaf
/// shows its page; then the page draws up a little for the strip below it.
class TasmeeOnMushaf extends StatelessWidget {
  const TasmeeOnMushaf({
    super.key,
    required this.colors,
    required this.heading,
    required this.arrived,
    required this.page,
    required this.strip,
  });

  final MushafPageColors colors;

  /// The surah and the page before the reader.
  final String heading;

  /// The place the reader was just taken to.
  final String? arrived;
  final Widget page, strip;

  // Those of the Mushaf: its line above the page, and the number below it.
  static const _top = 24.0, _bottom = 26.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final safe = MediaQuery.paddingOf(context);
      final strip = box.maxHeight < 640 ? 54.0 : 64.0;
      // The home indicator needs less room than its safe area leaves.
      final below = safe.bottom > 20 ? safe.bottom - 14 : safe.bottom + 8;
      return ColoredBox(
        color: colors.paper,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: page,
          builder: (context, at, page) => Stack(
            children: [
              Positioned(
                top: safe.top + _top + 12 * at,
                bottom:
                    safe.bottom + _bottom +
                    (below + strip + 8 - safe.bottom - _bottom) * at,
                left: safe.left,
                right: safe.right,
                child: page!,
              ),
              Positioned(
                top: safe.top,
                left: 12,
                right: 12,
                height: _top + 12,
                child: Opacity(
                  opacity: at,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: FittedBox(
                        key: ValueKey(arrived ?? heading),
                        fit: BoxFit.scaleDown,
                        child: arrived == null
                            ? Text(
                                heading,
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 17,
                                  height: 1.3,
                                  color: colors.ink,
                                ),
                              )
                            : _Arrived(arrived!),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: safe.left + 10,
                right: safe.right + 10,
                bottom: below - (strip + below + 20) * (1 - at),
                height: strip,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: this.strip,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Arrived extends StatelessWidget {
  const _Arrived(this.place);
  final String place;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.forestGreen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.goldAccent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          const Icon(Icons.auto_awesome, size: 16, color: AppColors.softGold),
          Text(
            place,
            style: const TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
              fontSize: 15,
              height: 1.3,
              color: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The foot of a recitation on the Mushaf page: the end, what is heard, and
/// one button.
class TasmeeStrip extends StatelessWidget {
  const TasmeeStrip({
    super.key,
    required this.dark,
    required this.text,
    required this.onStop,
    this.textColor,
    this.onText,
    this.detail,
    this.since,
    this.mistakes,
    this.onMistakes,
    required this.action,
    this.actionIcon,
    required this.onAction,
  });

  final bool dark;
  final String text;
  final Color? textColor;
  final VoidCallback? onStop, onText, onMistakes, onAction;

  /// Below the text: a few words, or the time and the mistakes made.
  final String? detail, mistakes;
  final DateTime? since;
  final String action;
  final IconData? actionIcon;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? AppColors.softGold : AppColors.forestGreen;
    final quiet = dark ? const Color(0xffb9c7bf) : const Color(0xff4f5b54);
    final red = dark ? const Color(0xffffb4ab) : const Color(0xffb3261e);
    final urgent = actionIcon == null;
    TextStyle style(double size, Color color, [FontWeight? weight]) => TextStyle(
      fontFamily: 'Tajawal',
      fontSize: size,
      height: 1.3,
      fontWeight: weight ?? FontWeight.w700,
      color: color,
    );
    Widget fitted(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: child,
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: LayoutBuilder(
        builder: (context, box) => Material(
          color: dark ? const Color(0xff17332a) : Colors.white,
          elevation: 5,
          shadowColor: const Color(0x8014503f),
          shape: StadiumBorder(
            side: BorderSide(
              color: dark ? const Color(0xff6f6440) : const Color(0xffd9c896),
              width: 1.3,
            ),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 9, 0),
            child: Row(
              children: [
                Tooltip(
                  message: 'إنهاء',
                  child: Material(
                    color: AppColors.forestGreen,
                    shape: const CircleBorder(
                      side: BorderSide(color: AppColors.goldAccent, width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onStop,
                      child: SizedBox.square(
                        dimension: box.maxHeight - 10,
                        child: const Icon(
                          Icons.stop_rounded,
                          size: 28,
                          color: AppColors.softGold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: onText,
                        child: Semantics(
                          liveRegion: true,
                          child: fitted(
                            Text(text, style: style(15.5, textColor ?? ink)),
                          ),
                        ),
                      ),
                      if (detail != null || since != null)
                        fitted(
                          Row(
                            children: [
                              if (detail case final detail?)
                                Text(
                                  detail,
                                  style: style(13, quiet, FontWeight.w500),
                                )
                              else
                                ElapsedTime(
                                  since: since!,
                                  color: quiet,
                                  fontSize: 13,
                                ),
                              if (mistakes case final mistakes?)
                                InkWell(
                                  onTap: onMistakes,
                                  child: Text(
                                    '  ·  $mistakes',
                                    style: style(13, red),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Material(
                  color: urgent
                      ? AppColors.forestGreen
                      : dark
                      ? const Color(0xff24473b)
                      : const Color(0xffe9f2ee),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onAction,
                    child: SizedBox(
                      height: 44,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            if (actionIcon case final icon?)
                              Icon(icon, size: 21, color: ink),
                            Text(
                              action,
                              style: style(
                                13.5,
                                urgent ? AppColors.softGold : ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
