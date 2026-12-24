import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_layout.dart';
import '../../../widgets/app_share.dart';
import '../data/mushaf_books.dart';
import 'mushaf_card.dart';
import 'mushaf_trial_index_sheet.dart';

/// Reads the explanation of an ayah and its unusual words, over the page.
/// [next] gives the ayah after or before another one, and [onMove] lets the
/// page follow.
Future<void> showMushafTafsir(
  BuildContext context, {
  required MushafBooks books,
  required MushafIndexTarget ayah,
  required String Function(MushafIndexTarget ayah) surahName,
  required MushafIndexTarget? Function(MushafIndexTarget ayah, int step) next,
  required ValueChanged<MushafIndexTarget> onMove,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      // The ayah stays clear behind the card.
      barrierColor: Colors.black.withValues(alpha: .08),
      builder: (context) => _TafsirSheet(books, ayah, surahName, next, onMove),
    );

class _TafsirSheet extends StatefulWidget {
  const _TafsirSheet(this.books, this.ayah, this.surahName, this.next, this.onMove);
  final MushafBooks books;
  final MushafIndexTarget ayah;
  final String Function(MushafIndexTarget) surahName;
  final MushafIndexTarget? Function(MushafIndexTarget, int) next;
  final ValueChanged<MushafIndexTarget> onMove;

  @override
  State<_TafsirSheet> createState() => _TafsirSheetState();
}

class _TafsirSheetState extends State<_TafsirSheet> {
  late MushafIndexTarget _ayah = widget.ayah;
  bool _words = false;

  void _move(MushafIndexTarget to) {
    setState(() => _ayah = to);
    widget.onMove(to);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? AppColors.softGold : AppColors.forestGreen;
    final screen = MediaQuery.sizeOf(context);
    final surah = widget.surahName(_ayah);
    final tafsir = widget.books.tafsir(_ayah.surah!, _ayah.verse!) ?? '';
    final words = widget.books.wordsOf(_ayah.page, _ayah.surah!, _ayah.verse!);
    final showWords = _words && words.isNotEmpty;
    final style = theme.textTheme.bodyLarge?.copyWith(
        fontSize: 16.5, height: 1.7, color: theme.colorScheme.onSurface);

    Widget button(Widget child, VoidCallback? onTap) => Material(
          color: AppColors.emerald.withValues(alpha: dark ? .24 : .11),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(height: 46, child: Opacity(opacity: onTap == null ? .35 : 1, child: child)),
          ),
        );
    Widget turn(String label, int step) {
      final to = widget.next(_ayah, step);
      final icon = Icon(step < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: accent);
      return Expanded(child: button(
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (step < 0) icon,
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: theme.textTheme.bodyMedium
              ?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700, color: accent)))),
          if (step > 0) icon,
        ]),
        to == null ? null : () => _move(to),
      ));
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: SizedBox(
          key: const ValueKey('mushaf-tafsir-sheet'),
          // The same height for every ayah, so the buttons stay under the finger.
          height: screen.height < 500 ? screen.height * .9 : math.min(520, screen.height * .62),
          child: MushafCard(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MushafAyahHeader(surah: surah, ayah: _ayah.verse!, onClose: () => Navigator.pop(context)),
              const SizedBox(height: 4),
              if (words.isNotEmpty) ...[
                AppTabs<bool>(
                  tabs: const {false: 'التفسير', true: 'معاني الكلمات'},
                  selected: showWords,
                  onSelected: (value) => setState(() => _words = value),
                ),
                const SizedBox(height: 4),
              ],
              Expanded(child: SingleChildScrollView(
                key: ValueKey((_ayah.surah, _ayah.verse, showWords)),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: !showWords
                    ? Text(tafsir, style: style)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                        for (final word in words)
                          Text.rich(TextSpan(children: [
                            TextSpan(text: '${word.word}: ',
                                style: TextStyle(fontWeight: FontWeight.w700, color: accent)),
                            TextSpan(text: word.meaning),
                          ]), style: style),
                      ]),
              )),
              const SizedBox(height: 8),
              Row(spacing: 8, children: [
                turn('السابقة', -1),
                SizedBox(width: 54, child: Builder(builder: (context) => Tooltip(
                  message: 'مشاركة',
                  child: button(
                    Icon(Icons.ios_share_rounded, size: 21, color: accent, semanticLabel: 'مشاركة'),
                    () => shareFrom(context, text: showWords
                        ? 'معاني الكلمات · سورة $surah · الآية ${_ayah.verse}\n\n'
                            '${words.map((word) => word.text).join('\n')}\n\n'
                            'السراج في بيان غريب القرآن'
                        : 'تفسير سورة $surah · الآية ${_ayah.verse}\n\n$tafsir\n\n'
                            'المختصر في تفسير القرآن الكريم'),
                  ),
                ))),
                turn('التالية', 1),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
