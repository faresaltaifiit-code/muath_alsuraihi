import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/app_colors.dart';
import '../../widgets/app_layout.dart';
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
    this.choices,
    this.onSettings,
  });

  final MushafPageColors colors;

  /// The surah and the page before the reader.
  final String heading;

  /// The place the reader was just taken to.
  final String? arrived;
  final Widget page, strip;

  /// Before a recitation begins: other ways to begin, in a row above the
  /// strip. They go as it begins, and the page takes their room.
  final List<TasmeeChoice>? choices;

  /// Before a recitation begins, with the way back beside it.
  final VoidCallback? onSettings;

  // Those of the Mushaf: its line above the page, and the number below it.
  static const _top = 24.0, _bottom = 26.0;

  /// How far the ways to begin and the strip rise above the safe area.
  static double rise(BuildContext context) {
    final low = MediaQuery.sizeOf(context).height < 640;
    final inset = MediaQuery.paddingOf(context).bottom;
    return footRoom(inset) - inset + (low ? 46 + 30 : 52 + 32) + 7;
  }

  static final _button = IconButton.styleFrom(
    fixedSize: const Size(46, 36),
    minimumSize: const Size(46, 36),
    padding: EdgeInsets.zero,
    iconSize: 23,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final safe = MediaQuery.paddingOf(context);
      final low = box.maxHeight < 640;
      final strip = low ? 46.0 : 52.0, row = low ? 30.0 : 32.0;
      final below = footRoom(safe.bottom);
      final waits = choices != null;
      return ColoredBox(
        color: colors.paper,
        child: TweenAnimationBuilder<double>(
          // Opened by itself, it is there from the start.
          tween: Tween(begin: waits ? 1 : 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: page,
          builder: (context, at, page) => Stack(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: waits ? 1 : 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: page,
                builder: (context, more, page) => Positioned(
                  top: safe.top + _top + 12 * at,
                  bottom:
                      safe.bottom +
                      _bottom +
                      (below + strip + 8 - safe.bottom - _bottom) * at +
                      (row + 7) * more,
                  left: safe.left,
                  right: safe.right,
                  child: page!,
                ),
              ),
              if (waits)
                Positioned(
                  left: safe.left + 10,
                  right: safe.right + 10,
                  bottom: below + strip + 7,
                  height: row,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _Choices(choices!, colors),
                    ),
                  ),
                ),
              Positioned(
                top: safe.top,
                left: onSettings == null ? 12 : 58,
                right: onSettings == null ? 12 : 58,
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
                                  fontFamily: AppFonts.title,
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
              if (onSettings case final onSettings?)
                Positioned(
                  top: safe.top,
                  left: safe.left + 6,
                  right: safe.right + 6,
                  height: _top + 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'رجوع',
                        style: _button,
                        color: colors.ink,
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      IconButton(
                        tooltip: 'إعدادات التسميع',
                        style: _button,
                        color: colors.ink,
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: onSettings,
                      ),
                    ],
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

/// One of the ways to begin that stand above the strip.
typedef TasmeeChoice = ({
  IconData icon,
  String label,
  String tip,
  bool gold,
  VoidCallback? onTap,
});

class _Choices extends StatelessWidget {
  const _Choices(this.choices, this.colors);
  final List<TasmeeChoice> choices;
  final MushafPageColors colors;

  bool get _dark =>
      ThemeData.estimateBrightnessForColor(colors.paper) == Brightness.dark;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.15,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final (index, choice) in choices.indexed)
          Expanded(
            // The first has two words.
            flex: index == 0 ? 11 : 10,
            child: Tooltip(
              message: choice.tip,
              child: Material(
                color: Color.alphaBlend(
                  _dark ? const Color(0x14ffffff) : const Color(0xbfffffff),
                  colors.paper,
                ),
                shape: StadiumBorder(
                  side: BorderSide(
                    color: _dark
                        ? const Color(0xff6f6440)
                        : const Color(0xffd9c79a),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: choice.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        spacing: 4,
                        children: [
                          Icon(
                            choice.icon,
                            size: 15,
                            color: choice.gold
                                ? AppColors.goldAccent
                                : _dark
                                ? AppColors.softGold
                                : AppColors.emerald,
                          ),
                          Text(
                            choice.label,
                            style: TextStyle(
                              fontFamily: AppFonts.text,
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: _dark
                                  ? AppColors.softGold
                                  : AppColors.forestGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The strip before a recitation begins: one touch opens the microphone.
class TasmeeStart extends StatelessWidget {
  const TasmeeStart({super.key, required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    TextStyle style(double size, Color color, FontWeight weight) => TextStyle(
      fontFamily: AppFonts.text,
      fontSize: size,
      height: 1.3,
      fontWeight: weight,
      color: color,
    );
    final low = MediaQuery.sizeOf(context).height < 640;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: LayoutBuilder(
        builder: (context, box) => SizedBox(height: box.maxHeight, child: Material(
          color: AppColors.forestGreen,
          elevation: 4,
          shadowColor: const Color(0x8014503f),
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [AppColors.emerald, AppColors.forestGreen],
              ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(5, 0, 18, 0),
                child: Row(
                  children: [
                    Container(
                      width: box.maxHeight - 10,
                      height: box.maxHeight - 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.softGold,
                      ),
                      child: Icon(
                        Icons.mic_rounded,
                        size: box.maxHeight * .46,
                        color: AppColors.forestGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        // The letters of this font hang low in their line.
                        padding: const EdgeInsets.only(bottom: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'سمّع من أي آية',
                                style: style(
                                  low ? 14.5 : 16,
                                  Colors.white,
                                  FontWeight.w700,
                                ),
                              ),
                              Text(
                                'اضغط واقرأ، ونجد لك الموضع',
                                style: style(
                                  low ? 11.5 : 12.5,
                                  AppColors.softGold,
                                  FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        )),
      ),
    );
  }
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
              fontFamily: AppFonts.text,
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
    TextStyle style(double size, Color color, [FontWeight? weight]) =>
        TextStyle(
          fontFamily: AppFonts.text,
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
                          size: 25,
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
                      height: box.maxHeight - 12,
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
