import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../providers/settings_provider.dart';

/// The size that the person chose for the words of the app, on top of the size
/// that the phone itself is set to.
class AppTextSize extends StatelessWidget {
  const AppTextSize({super.key, required this.size, required this.child});
  final TextSize size;
  final Widget child;

  /// The Mushaf keeps its own sizes, whatever is chosen for the app.
  static Widget withoutIt(BuildContext context, {required Widget child}) {
    final scaler = MediaQuery.textScalerOf(context);
    return scaler is _ChosenScaler
        ? MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: scaler.phone),
            child: child)
        : child;
  }

  // The same tree for every size: choosing one must not open the page anew.
  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: size.factor == 1
          ? data
          : data.copyWith(
              textScaler: _ChosenScaler(data.textScaler, size.factor)),
      child: child,
    );
  }
}

@immutable
class _ChosenScaler extends TextScaler {
  const _ChosenScaler(this.phone, this.factor);
  final TextScaler phone;
  final double factor;

  @override
  double scale(double fontSize) => phone.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => phone.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _ChosenScaler && other.phone == phone && other.factor == factor;

  @override
  int get hashCode => Object.hash(phone, factor);
}

/// A large letter beside a small one: the sign of the size of the words.
class TextSizeSign extends StatelessWidget {
  const TextSizeSign({super.key, required this.color, this.size = 25});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            for (final size in [size, size * .64])
              Text('أ', style: _letter(size, color)),
          ],
        ),
      );
}

TextStyle _letter(double size, Color color) => TextStyle(
    fontFamily: AppFonts.title,
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.w700,
    color: color);

/// Small, usual, large or very large, each with a letter of its size.
class TextSizeChoice extends StatelessWidget {
  const TextSizeChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? AppColors.softGold : AppColors.forestGreen;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(children: [
          for (final size in TextSize.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: size == settings.textSize,
                child: Material(
                  key: ValueKey('text-size-${size.name}'),
                  color: size == settings.textSize
                      ? AppColors.forestGreen
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => settings.setTextSize(size),
                    // All of them keep their sizes: they show the difference.
                    child: MediaQuery.withNoTextScaling(
                      child: SizedBox(
                        height: 74,
                        child: Column(children: [
                          Expanded(
                            child: Center(
                              child: ExcludeSemantics(
                                child: Text('أ',
                                    style: _letter(
                                        switch (size) {
                                          TextSize.small => 18,
                                          TextSize.normal => 25,
                                          TextSize.large => 31,
                                          TextSize.huge => 37,
                                        },
                                        size == settings.textSize
                                            ? AppColors.softGold
                                            : ink)),
                              ),
                            ),
                          ),
                          Text(size.label,
                              style: TextStyle(
                                fontSize: AppText.body,
                                height: 1.3,
                                color: size == settings.textSize
                                    ? Colors.white
                                    : ink,
                                fontWeight: size == settings.textSize
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              )),
                          const SizedBox(height: 7),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// The choice over the page that is being read, which changes behind it.
Future<void> showTextSizeChoice(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('حجم الخط',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const TextSizeChoice(),
          ]),
        ),
      ),
    );
