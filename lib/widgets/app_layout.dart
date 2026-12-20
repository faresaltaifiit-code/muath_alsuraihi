import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import 'app_design_widgets.dart';

/// The shapes that every page of the app is built from. A change here changes
/// them everywhere.

/// The green card of a page with one line or two, and its one action.
class GreenHeader extends StatelessWidget {
  const GreenHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GreenBanner(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                TintedIconTile(icon: icon, color: AppColors.softGold, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: text.titleMedium
                              ?.copyWith(color: Colors.white, height: 1.5)),
                      if (subtitle case final subtitle?)
                        Text(subtitle,
                            style: text.bodyMedium
                                ?.copyWith(color: AppColors.softGold)),
                    ],
                  ),
                ),
                if (trailing case final trailing?) ...[
                  const SizedBox(width: 10),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The gold button on a green card.
final goldButtonStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.softGold,
  foregroundColor: AppColors.forestGreen,
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 20),
  textStyle: const TextStyle(
      fontFamily: 'Tajawal', fontSize: 15, fontWeight: FontWeight.w700),
);

/// The one main button of a page, and the second beside it or below it.
final mainButtonStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.forestGreen,
  foregroundColor: Colors.white,
  minimumSize: const Size(0, 52),
  padding: const EdgeInsets.symmetric(horizontal: 12),
  textStyle: const TextStyle(
      fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700),
);

ButtonStyle secondButtonStyle(BuildContext context) {
  final color = Theme.of(context).brightness == Brightness.dark
      ? AppColors.softGold
      : AppColors.forestGreen;
  return OutlinedButton.styleFrom(
    foregroundColor: color,
    side: BorderSide(color: color),
    minimumSize: const Size(0, 52),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    textStyle: const TextStyle(
        fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700),
  );
}

/// The one shape of every row of tabs in the app.
class AppTabs<T> extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });
  final Map<T, String> tabs;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: softFill(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: value, value: label) in tabs.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                child: Material(
                  color: value == selected
                      ? AppColors.forestGreen
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelected(value),
                    child: SizedBox(
                      height: 44,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 15,
                              color: value == selected
                                  ? AppColors.softGold
                                  : null,
                              fontWeight: value == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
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
      ),
    );
  }
}

/// The cream behind tabs and summaries.
Color softFill(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkSecondarySurface
        : const Color(0xFFE9E1CB);

class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 18, 4, 6),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );
}

/// Rows joined in one card, with a thin line between them.
class AppListCard extends StatelessWidget {
  const AppListCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0) const Divider(height: 1),
              child,
            ],
          ],
        ),
      );
}

/// One row of a long list that is built as it is scrolled, yet looks like a
/// single card: only the first and the last are rounded.
class JoinedRow extends StatelessWidget {
  const JoinedRow({
    super.key,
    required this.index,
    required this.count,
    required this.child,
    this.highlighted = false,
  });
  final int index, count;
  final Widget child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const corner = Radius.circular(22);
    final side = BorderSide(color: theme.dividerColor);
    final radius = BorderRadius.vertical(
      top: index == 0 ? corner : Radius.zero,
      bottom: index == count - 1 ? corner : Radius.zero,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.dividerColor,
        borderRadius: radius,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(1, 1, 1, index == count - 1 ? side.width : 0),
        child: Material(
          color: highlighted ? Colors.transparent : theme.colorScheme.surface,
          borderRadius: BorderRadius.vertical(
            top: index == 0 ? const Radius.circular(21) : Radius.zero,
            bottom: index == count - 1 ? const Radius.circular(21) : Radius.zero,
          ),
          clipBehavior: Clip.antiAlias,
          child: highlighted
              ? Ink(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [AppColors.emerald, AppColors.forestGreen],
                    ),
                  ),
                  child: child,
                )
              : child,
        ),
      ),
    );
  }
}

/// A row of [AppListCard]: its icon, its name, and what it opens or changes.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.icon,
    this.color = AppColors.emerald,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.height = usualHeight,
    this.oneLine = false,
    this.footer,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  static const usualHeight = 70.0;

  /// Lower, where the whole page would not fit the screen otherwise.
  final double height;

  /// On a narrow phone the title and the subtitle shrink a little rather than
  /// breaking into two lines.
  final bool oneLine;

  /// An action of the row itself, under its words.
  final Widget? footer;

  Widget _words(String words, TextStyle? style) => oneLine
      ? FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(words, style: style))
      : Text(words, style: style);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final low = height < usualHeight;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: ListTile(
        minTileHeight: height - 8,
        minVerticalPadding: low ? 0 : null,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 4),
        leading: SizedBox(
          width: 42,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: TintedIconTile(
                icon: icon, color: color, size: low ? (height - 14).clamp(30, 42) : 42),
          ),
        ),
        title: _words(title, text.bodyLarge?.copyWith(fontSize: 16)),
        subtitle: subtitle == null
            ? null
            : footer == null
                ? _words(subtitle!, text.bodyMedium)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [_words(subtitle!, text.bodyMedium), const SizedBox(height: 6), footer!],
                  ),
        trailing: trailing ?? (onTap == null ? null : const AppChevron()),
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

class AppChevron extends StatelessWidget {
  const AppChevron({super.key});

  @override
  Widget build(BuildContext context) => Icon(Icons.chevron_right_rounded,
      color: Theme.of(context).textTheme.bodyMedium?.color);
}

/// The search field above a list.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.trailing,
  });
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded,
              size: 24, color: AppColors.emerald),
          suffixIcon: trailing,
          fillColor: Theme.of(context).colorScheme.surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        ),
      );
}

/// A choice among a few, marked with the gold circle.
class AppChoiceRow extends StatelessWidget {
  const AppChoiceRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 2, 16, 2),
        title: Text(title, style: text.bodyLarge?.copyWith(fontSize: 16)),
        subtitle:
            subtitle == null ? null : Text(subtitle!, style: text.bodyMedium),
        trailing: Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_off_rounded,
          color: selected ? AppColors.goldAccent : null,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// The short message over the bottom of a page: a tick when something is
/// [done], a notice otherwise.
void showAppMessage(
  BuildContext context,
  String message, {
  bool done = false,
  String? action,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  assert((action == null) == (onAction == null));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.forestGreen,
      elevation: 4,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      duration: duration,
      // A message with a button would otherwise stay until it is pressed.
      persist: false,
      content: Row(children: [
        TintedIconTile(
          icon: done ? Icons.check_rounded : Icons.info_outline_rounded,
          color: AppColors.softGold,
          size: 36,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              fontFamily: 'Tajawal',
              color: Colors.white,
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ]),
      action: action == null
          ? null
          : SnackBarAction(
              label: action,
              textColor: AppColors.softGold,
              onPressed: onAction!,
            ),
    ));
}

/// One choice of [showAppMenu].
typedef AppMenuItem<T> = ({T value, IconData icon, Color color, String title, String? subtitle});

/// The choices behind a button, from the bottom as every list of the app.
Future<T?> showAppMenu<T>(BuildContext context, {required String title, required List<AppMenuItem<T>> items}) =>
    _showAppSheet<T>(context, title, (context) => [
          for (final item in items)
            AppListRow(
              key: ValueKey(item.value),
              icon: item.icon,
              color: item.color,
              title: item.title,
              subtitle: item.subtitle,
              trailing: const SizedBox.shrink(),
              onTap: () => Navigator.of(context).pop(item.value),
            ),
        ]);

/// One of [options], the present one marked.
Future<T?> showAppChoice<T>(BuildContext context,
        {required String title, required Map<T, String> options, required T selected}) =>
    _showAppSheet<T>(context, title, (context) => [
          for (final MapEntry(key: value, value: label) in options.entries)
            AppChoiceRow(
              title: label,
              selected: value == selected,
              onTap: () => Navigator.of(context).pop(value),
            ),
        ]);

Future<T?> _showAppSheet<T>(BuildContext context, String title, List<Widget> Function(BuildContext) rows) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              AppListCard(children: rows(context)),
            ],
          ),
        ),
      ),
    );
