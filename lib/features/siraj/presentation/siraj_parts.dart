import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_date.dart';
import '../data/dear.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_layout.dart';
import '../../ramadan/presentation/ramadan_page.dart' show ramadanBrown;

/// «كل الجمعة · 5:00 م», «كل شهر، يوم 15 · 5:00 م».
String whenWords(Dear dear) => [
      switch (dear.every) {
        Every.week => 'كل ${arabicWeekdays[dear.weekday - 1]}',
        Every.month when dear.section == SirajSection.tree => 'كل شهر، يوم ${dear.monthDay}',
        final every => every.word,
      },
      if (dear.every != Every.feasts) arabicClock(dear.minutes ~/ 60, dear.minutes % 60),
    ].join(' · ');

bool sirajShort(BuildContext context) => MediaQuery.sizeOf(context).height < 640;

Color sirajInk(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? AppColors.softGold : AppColors.forestGreen;

TextStyle sirajTitle(double size, Color color, {double height = 1.45}) => TextStyle(
    fontFamily: AppFonts.title, fontSize: size, height: height, fontWeight: FontWeight.w700, color: color);

/// Supplications and hadiths, in the font that has all their signs.
TextStyle sirajSacred(double size, Color color) => TextStyle(
    fontFamily: AppFonts.sacred, fontSize: size, height: 1.85, fontWeight: FontWeight.w700, color: color);

/// A page of «سِراج الودّ»: it fills the screen, scrolls only where the words
/// are too large for it, and keeps its button at the foot.
class SirajPage extends StatelessWidget {
  const SirajPage({super.key, required this.title, required this.children, this.button,
      this.actions = const [], this.least});
  final String title;

  /// May hold one [Spacer] or [Expanded] where there is a [least].
  final List<Widget> children;
  final Widget? button;
  final List<Widget> actions;

  /// For a page whose picture takes what room there is: the least height of it,
  /// for words of the usual size.
  final double? least;

  @override
  Widget build(BuildContext context) {
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    const around = EdgeInsets.fromLTRB(18, 2, 18, 0);
    return Scaffold(
        appBar: AppBar(title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)), actions: actions),
        body: SafeArea(
          top: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: least != null ? LayoutBuilder(builder: (context, box) => SingleChildScrollView(
                child: SizedBox(
                  height: math.max(box.maxHeight, MediaQuery.textScalerOf(context).scale(least!)),
                  child: Padding(padding: around, child: column),
                ),
              )) : SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: around,
                child: column,
              ),
            ),
            if (button case final button?)
              Padding(padding: EdgeInsets.fromLTRB(18, 10, 18, sirajShort(context) ? 8 : 14), child: button),
          ]),
        ),
      );
  }
}

class SirajLabel extends StatelessWidget {
  const SirajLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: sirajShort(context) ? 8 : 15, bottom: sirajShort(context) ? 4 : 7),
        child: Text(text, style: sirajTitle(18, sirajInk(context), height: 1.4)),
      );
}

/// What is kept here stays here.
class SirajLock extends StatelessWidget {
  const SirajLock(this.what, {super.key});
  final String what;

  @override
  Widget build(BuildContext context) {
    final color = ramadanBrown(context);
    return Row(children: [
      Icon(Icons.lock_outline_rounded, size: 18, color: color),
      const SizedBox(width: 6),
      Expanded(child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text('$what تبقى في جوالك، ولا تُرسل إلينا',
            style: TextStyle(fontSize: AppText.body, height: 1.4, color: color)),
      )),
    ]);
  }
}

class SirajButton extends StatelessWidget {
  const SirajButton(this.label, this.icon, this.onPressed, {super.key});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: mainButtonStyle,
          onPressed: onPressed,
          icon: Icon(icon, size: 21),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
        ),
      );
}

/// A line to write in, [lines] high.
class SirajField extends StatelessWidget {
  const SirajField({super.key, required this.controller, required this.hint, this.icon, this.lines = 1,
      this.longest = 30, this.keyboard, this.onChanged, this.autofocus = false});
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final int lines, longest;
  final TextInputType? keyboard;
  final VoidCallback? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        minLines: 1,
        maxLines: lines,
        maxLength: longest,
        keyboardType: keyboard,
        textInputAction: lines == 1 ? TextInputAction.done : null,
        onChanged: onChanged == null ? null : (_) => onChanged!(),
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          isDense: sirajShort(context),
          fillColor: Theme.of(context).colorScheme.surface,
          prefixIcon: icon == null ? null : Icon(icon, color: AppColors.emerald),
        ),
      );
}

/// Asks for a few words. Null where nothing was decided, and empty where what
/// was written is to go.
Future<String?> askSirajWords(BuildContext context, {required String title, required String hint,
    String? words, int lines = 5, int longest = 300, String? without}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _WordsDialog(title: title, hint: hint, words: words, lines: lines, longest: longest, without: without),
    );

class _WordsDialog extends StatefulWidget {
  const _WordsDialog({required this.title, required this.hint, this.words, required this.lines,
      required this.longest, this.without});
  final String title, hint;
  final String? words, without;
  final int lines, longest;

  @override
  State<_WordsDialog> createState() => _WordsDialogState();
}

class _WordsDialogState extends State<_WordsDialog> {
  late final _words = TextEditingController(text: widget.words);

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        icon: Icons.edit_rounded,
        title: widget.title,
        content: SirajField(controller: _words, hint: widget.hint, lines: widget.lines,
            longest: widget.longest, autofocus: true),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context, _words.text.trim()), child: const Text('حفظ')),
          if (widget.without case final without? when widget.words != null)
            OutlinedButton(onPressed: () => Navigator.pop(context, ''),
                child: FittedBox(child: Text(without)))
          else
            OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ],
      );
}
