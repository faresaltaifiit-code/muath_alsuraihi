import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_share.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;
import '../../mushaf/data/mushaf_books.dart';
import '../data/day_cards.dart';

const _verse = TextStyle(fontFamily: 'Amiri', height: 1.65, fontWeight: FontWeight.w700);

/// The verse or the hadith of the day at the foot of Home. In a low place it
/// gives up its least needed lines, never a part of the text; a tap shows all.
/// Green, by day and by night, so that it stands out from what is around it.
class DayCard extends StatelessWidget {
  const DayCard({super.key, required this.choice, this.onOpenKahf});
  final DayCardChoice choice;

  /// Given while Surah al-Kahf is due.
  final VoidCallback? onOpenKahf;

  static const _padding = EdgeInsets.fromLTRB(14, 9, 14, 9);
  static const _head = 32.0, _gap = 4.0;

  /// The height of the card with the longest text in small lines under its name.
  static double get least => _padding.vertical + 2 + _head + _gap + 70;

  /// Room for a verse on two lines and its phrase.
  static const most = 150.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = choice.card;
    final small = theme.textTheme.bodyMedium?.copyWith(
        fontSize: AppText.small, color: AppColors.softGold);
    final lead = small?.copyWith(fontSize: AppText.body, height: 1.4, fontFamilyFallback: const ['Amiri']);
    final phrase = lead?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700);
    final kahf = onOpenKahf;
    void open() => showDayCard(context, choice, onOpenKahf: kahf);

    TextSpan text(double size, bool joined) => TextSpan(
          style: _verse.copyWith(fontSize: size, height: size < 19 ? 1.5 : 1.65, color: Colors.white),
          children: [
            if (joined && card.lead.isNotEmpty)
              TextSpan(text: '${card.lead}: ', style: lead?.copyWith(height: 1, fontWeight: FontWeight.w400)),
            TextSpan(text: card.quoted),
          ],
        );

    return _RunningLight(child: Card(
      key: const ValueKey('day-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: GreenBanner.gradient),
        child: InkWell(
        onTap: open,
        child: Stack(fit: StackFit.passthrough, children: [
          const PositionedDirectional(
              end: -30, bottom: -34, child: StarOrnament(color: Colors.white, size: 190)),
          Padding(
            padding: _padding,
            child: LayoutBuilder(builder: (context, box) {
              final scaler = MediaQuery.textScalerOf(context);
              double height(InlineSpan? span) {
                if (span == null) return 0;
                final painter = TextPainter(text: span, textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl, textScaler: scaler)
                  ..layout(maxWidth: box.maxWidth);
                final height = painter.height;
                painter.dispose();
                return height;
              }

              TextSpan? line(String words, TextStyle? style) => words.isEmpty ? null
                  : TextSpan(text: words, style: DefaultTextStyle.of(context).style.merge(style));
              final leadLine = line(card.lead, lead), phraseLine = line(choice.phrase, phrase);
              final room = box.maxHeight - scaler.scale(_head) - _gap;
              final phraseHeight = height(phraseLine);
              // From the whole card to its name alone.
              final shape = [
                for (final size in [25.0, 23.0, 21.0]) (lead: true, size: size, phrase: true),
                for (final size in [21.0, 19.0, 17.0, 15.5]) (lead: false, size: size, phrase: true),
                for (final size in [21.0, 19.0, 17.0, 15.5]) (lead: false, size: size, phrase: false),
              ].where((shape) => height(text(shape.size, !shape.lead))
                  + (shape.lead ? height(leadLine) : 0)
                  + (shape.phrase ? phraseHeight : 0) <= room).firstOrNull;

              final words = shape == null ? const SizedBox.shrink() : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (shape.lead && leadLine != null)
                    Text.rich(leadLine, textAlign: TextAlign.center),
                  Text.rich(text(shape.size, !shape.lead), textAlign: TextAlign.center),
                  if (shape.phrase && phraseLine != null)
                    Text.rich(phraseLine, textAlign: TextAlign.center),
                ],
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: scaler.scale(_head),
                    child: Row(children: [
                      TintedIconTile(
                          icon: card.isVerse ? Icons.auto_stories_rounded : Icons.format_quote_rounded,
                          color: AppColors.softGold, size: _head),
                      const SizedBox(width: 10),
                      Expanded(child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Row(children: [
                          Text(card.title, softWrap: false, style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: AppText.card, color: AppColors.softGold)),
                          const SizedBox(width: 8),
                          Text(card.source, style: small),
                        ]),
                      )),
                      const SizedBox(width: 8),
                      if (kahf != null)
                        _KahfButton(onTap: kahf)
                      else ...[
                        if (card.isVerse)
                          Text('التفسير', style: small?.copyWith(fontWeight: FontWeight.w700)),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.softGold),
                      ],
                    ]),
                  ),
                  const SizedBox(height: _gap),
                  if (box.hasTightHeight) Expanded(child: Center(child: words)) else words,
                ],
              );
            }),
          ),
        ]),
        ),
      ),
    ));
  }
}

/// Two lights that run after each other round the frame of the card, so that
/// the eye finds what is new today. They never pass over the words.
class _RunningLight extends StatelessWidget {
  const _RunningLight({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: QuietLoop(
                  period: const Duration(seconds: 7),
                  builder: (context, turn) => CustomPaint(
                    key: const ValueKey('day-card-light'),
                    painter: _FramePainter(turn,
                        still: MediaQuery.disableAnimationsOf(context),
                        dark: Theme.of(context).brightness == Brightness.dark),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.turn, {required this.still, required this.dark}) : super(repaint: turn);
  final Animation<double> turn;

  /// The frame alone, for whoever asked the phone for less motion.
  final bool still;

  /// A pale page needs a deeper gold than a dark one.
  final bool dark;

  /// How much of the way round each light leaves behind it, and in how many steps.
  static const _tail = .24, _steps = 30;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1), const Radius.circular(21));
    Paint line(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    canvas.drawRRect(frame, line(1.2, (dark ? AppColors.softGold : AppColors.goldAccent).withValues(alpha: .38)));
    if (still) return;
    final light = dark ? const Color(0xFFFFDC8F) : const Color(0xFFD99A22);
    final tip = dark ? Colors.white : const Color(0xFFFFD36B);
    final way = (Path()..addRRect(frame)).computeMetrics().first;
    final length = way.length;
    // The tail is laid from its end to the light again and again, each time
    // shorter, so that it grows brighter with no joint in it.
    for (final head in [turn.value * length + length, (turn.value + .5) * length + length]) {
      for (var i = _steps; i >= 1; i--) {
        final long = _tail * length * i / _steps, near = 1 - (i - 1) / _steps;
        final start = (head - long) % length;
        final path = way.extractPath(start, math.min(length, start + long));
        if (start + long > length) {
          path.addPath(way.extractPath(0, start + long - length), Offset.zero);
        }
        canvas
          ..drawPath(path, line(3 + 4 * near, light.withValues(alpha: .018)))
          ..drawPath(path, line(1.2 + 1.7 * near, Color.lerp(light, tip, near * near)!.withValues(alpha: .13)));
      }
      final at = way.getTangentForOffset(head % length)!.position;
      final spot = Rect.fromCircle(center: at, radius: 7);
      canvas.drawCircle(at, 7, Paint()
        ..shader = RadialGradient(colors: [tip.withValues(alpha: .85), light.withValues(alpha: 0)])
            .createShader(spot));
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.turn != turn || old.still != still || old.dark != dark;
}

class _KahfButton extends StatelessWidget {
  const _KahfButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final words = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text('سورة الكهف', style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: AppText.small, height: 1.4, fontWeight: FontWeight.w700,
          color: AppColors.forestGreen)),
    );
    return Material(
      color: const Color(0xFFFBF5E6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.softGold),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 9, end: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.menu_book_rounded, size: 16, color: AppColors.goldAccent),
            const SizedBox(width: 6),
            words,
            Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.goldAccent),
          ]),
        ),
      ),
    );
  }
}

/// The whole card of the day, and the explanation of its verse.
Future<void> showDayCard(BuildContext context, DayCardChoice choice, {VoidCallback? onOpenKahf}) async {
  final card = choice.card;
  // Read before the sheet opens, so that it opens at its full height.
  String? tafsir;
  if (card.isVerse) {
    try {
      tafsir = (await MushafBooks.load()).tafsir(card.surah!, card.ayah!);
    } catch (_) {
      if (context.mounted) showAppMessage(context, 'تعذّر فتح التفسير الآن. حاول مرة أخرى.');
    }
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => _DaySheet(choice, tafsir, onOpenKahf == null ? null : () {
      Navigator.pop(sheet);
      onOpenKahf();
    }),
  );
}

class _DaySheet extends StatelessWidget {
  const _DaySheet(this.choice, this.tafsir, this.onOpenKahf);
  final DayCardChoice choice;
  final String? tafsir;
  final VoidCallback? onOpenKahf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = choice.card;
    final source = card.isVerse
        ? 'سورة ${card.source.replaceFirst(' · ', ' · الآية ')}'
        : 'رواه ${card.source}';
    final said = card.lead.isEmpty ? card.quoted : '${card.lead}:\n${card.quoted}';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(card.title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          GreenBanner(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: SizedBox(
              width: double.infinity,
              child: Column(children: [
                if (card.lead.isNotEmpty)
                  Text(card.lead, textAlign: TextAlign.center, style: const TextStyle(
                      fontFamilyFallback: ['Amiri'], fontSize: 15, height: 1.5, color: Colors.white)),
                Text(card.quoted, textAlign: TextAlign.center,
                    style: _verse.copyWith(fontSize: 23, height: 1.8, color: Colors.white)),
                const SizedBox(height: 4),
                Text(source, textAlign: TextAlign.center, style: const TextStyle(
                    fontSize: AppText.small, color: AppColors.softGold)),
              ]),
            ),
          ),
          if (choice.phrase.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(choice.phrase, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 17, height: 1.5, fontWeight: FontWeight.w700, fontFamilyFallback: const ['Amiri'])),
          ],
          if (tafsir case final tafsir?) ...[
            const SizedBox(height: 14),
            Text('التفسير', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(tafsir, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16.5, height: 1.7)),
          ],
          const SizedBox(height: 18),
          Row(spacing: 10, children: [
            if (onOpenKahf != null)
              Expanded(child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: onOpenKahf,
                icon: const Icon(Icons.menu_book_rounded),
                label: const FittedBox(fit: BoxFit.scaleDown, child: Text('سورة الكهف')),
              )),
            Expanded(child: Builder(builder: (context) => OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
              onPressed: () => shareFrom(context, text: '$said\n$source'
                  '${tafsir == null ? '' : '\n\nالتفسير: $tafsir\nالمختصر في تفسير القرآن الكريم'}'),
              icon: const Icon(Icons.ios_share_rounded),
              label: const FittedBox(fit: BoxFit.scaleDown, child: Text('مشاركة')),
            ))),
          ]),
        ]),
      ),
    );
  }
}
