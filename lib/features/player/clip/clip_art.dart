import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_count.dart';
import '../../tasmee/tasmee_quran.dart';
import 'clip_frame.dart';
import 'clip_plan.dart';
import 'clip_sound.dart';

/// Draws the clip, on the page before it is shared and into the video alike.
class ClipArt {
  ClipArt({required this.title, required this.reciter, required this.logo, required this.verses});

  final String title, reciter;
  final ui.Image logo;

  /// The ayahs of each piece, with their numbers.
  final List<List<({int number, String text})>> verses;

  /// The measure everything here is drawn in.
  static const size = Size(390, 390 * 16 / 9);
  static const bars = Rect.fromLTWH(70, 509, 250, 64);
  static const barRadius = 2.9;

  static Future<ui.Image> loadLogo() async {
    final data = await rootBundle.load('assets/images/app-icon.png');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      targetWidth: 160,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static List<({int number, String text})> versesOf(TasmeeQuran quran, int surah, ClipPiece piece) => [
    for (var ayah = piece.first; ayah <= piece.last; ayah++)
      (number: ayah, text: ayahText(quran, surah, ayah)),
  ];

  static TextPainter _line(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    maxLines: 1,
    ellipsis: '…',
  );

  static const _gold = TextStyle(color: AppColors.softGold);
  static const _top = 202.0;

  static void _ground(Canvas canvas) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          colors: [AppColors.emerald, AppColors.forestGreen],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ).createShader(Offset.zero & size),
    );
    ClipFrame.paint(canvas, size);
  }

  static void _say(Canvas canvas, String text, double middle, double font,
      {Color color = Colors.white, FontWeight weight = FontWeight.w400}) {
    final line = _line(text, TextStyle(fontFamily: 'Tajawal', fontSize: font, height: 1.5, color: color, fontWeight: weight))
      ..layout(maxWidth: size.width - 80);
    line.paint(canvas, Offset((size.width - line.width) / 2, middle - line.height / 2));
    line.dispose();
  }

  void _paintLogo(Canvas canvas, Rect place, double corner) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(place, Radius.circular(corner)));
    paintImage(canvas: canvas, rect: place, image: logo, filterQuality: FilterQuality.medium);
    canvas.restore();
  }

  void paintBase(Canvas canvas) {
    _ground(canvas);
    paintTitle(canvas);
    _say(canvas, reciter, 169, 18);

    const icon = 38.0, gap = 10.0, middle = 618.0;
    final width = nameWidth(24);
    final left = (size.width - width - gap - icon) / 2;
    _paintLogo(canvas, Rect.fromLTWH(left + width + gap, middle - icon / 2, icon, icon), 9);
    paintName(canvas, Offset(left + width / 2, middle), 24);
    _say(canvas, 'مصحف · تسميع · أذكار · مواقيت الصلاة', 648, 13.5);
  }

  /// Where the app is to be had. Apple refuses an app that names another store.
  static List<String> get stores =>
      defaultTargetPlatform == TargetPlatform.iOS ? const ['آب ستور'] : const ['آب ستور', 'قوقل بلاي'];

  /// What follows the recitation: the app and its reciter, for whoever has
  /// been sent the clip and knows neither.
  void paintEnd(Canvas canvas) {
    _ground(canvas);
    final middle = size.width / 2;
    final place = Rect.fromCenter(center: Offset(middle, 170), width: 96, height: 96);
    _paintLogo(canvas, place, 22);
    canvas.drawRRect(RRect.fromRectAndRadius(place, const Radius.circular(22)), ClipFrame.line(.8, 1.2));
    paintName(canvas, Offset(middle, 258), 44, weight: FontWeight.w700);
    _say(canvas, 'مصحف وتلاوات وتسميع', 318, 19);
    _say(canvas, 'أذكار ومواقيت الصلاة والقبلة', 348, 19);
    for (final y in const [381.0, 459.0]) {
      canvas.drawLine(Offset(96, y), Offset(middle - 14, y), ClipFrame.line(.6, .9));
      canvas.drawLine(Offset(middle + 14, y), Offset(size.width - 96, y), ClipFrame.line(.6, .9));
      canvas.drawPath(ClipFrame.star(Offset(middle, y), 6), Paint()..color = AppColors.softGold);
    }
    _say(canvas, 'التلاوات بصوت القارئ', 400, 16);
    _say(canvas, 'معاذ بن ماجد السريحي', 429, 23, color: AppColors.softGold, weight: FontWeight.w700);
    _say(canvas, 'مجاني · بدون إعلانات', 482, 16, color: AppColors.softGold);
    _say(canvas, 'حمّله الآن من', 514, 16);
    const wide = 134.0, gap = 14.0;
    var right = middle + (stores.length * (wide + gap) - gap) / 2;
    for (final store in stores) {
      final button = Rect.fromLTWH(right - wide, 534, wide, 48);
      canvas.drawRRect(RRect.fromRectAndRadius(button, const Radius.circular(16)), Paint()..color = AppColors.softGold);
      final name = _line(store, const TextStyle(
        fontFamily: 'Tajawal', fontSize: 19, height: 1.4, color: AppColors.forestGreen, fontWeight: FontWeight.w700,
      ))..layout();
      name.paint(canvas, button.center - Offset(name.width / 2, name.height / 2 - 1));
      name.dispose();
      right -= wide + gap;
    }
    _say(canvas, 'ابحث عن «معين المسلم»', 604, 15.5, color: AppColors.softGold);
  }

  /// The name of the surah, low enough and narrow enough for any of the 114 to
  /// stand clear of the arch.
  void paintTitle(Canvas canvas) {
    const widest = 196.0;
    TextPainter lay(double font) => _line(
      title,
      TextStyle(fontFamily: 'Amiri', fontSize: font, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.softGold),
    )..layout();
    var line = lay(37);
    if (line.width > widest) {
      final fitting = 37 * widest / line.width;
      line.dispose();
      line = lay(fitting);
    }
    line.paint(canvas, Offset((size.width - line.width) / 2, 130 - line.height / 2));
    line.dispose();
  }

  static const _name = 'مُعين المسلم';

  static TextPainter _word(String text, double em, FontWeight weight) => _line(
    text,
    TextStyle(fontFamily: 'Amiri', fontSize: em, height: 1.5, color: AppColors.softGold, fontWeight: weight),
  )..layout();

  static double nameWidth(double em) {
    final word = _word(_name, em, FontWeight.w400), width = word.width;
    word.dispose();
    return width;
  }

  /// The name of the app with its damma low, as [AppNameText] shows it: the
  /// mark alone is taken from the vowelled word and drawn just above the meem.
  static void paintName(Canvas canvas, Offset middle, double em, {FontWeight weight = FontWeight.w400}) {
    final plain = _word(_name.replaceAll('\u064F', ''), em, weight), full = _word(_name, em, weight);
    final at = Offset(middle.dx - plain.width / 2, middle.dy - plain.height / 2);
    plain.paint(canvas, at);
    final right = at.dx + plain.width;
    final baseline = full.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    canvas.save();
    canvas.translate(0, em * .34);
    canvas.clipRect(Rect.fromLTRB(right - em * .6, at.dy - em, right + em, at.dy + baseline - em * .645));
    full.paint(canvas, Offset(right - full.width, at.dy));
    canvas.restore();
    plain.dispose();
    full.dispose();
  }

  /// Amiri draws a stop sign far above its word. As in the adhkar it is drawn
  /// small beside the word, and never begins a line. The small seen written
  /// inside a word has no space before it and stays as it is.
  static List<TextSpan> ayahSpans(String text, double font) {
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(' ([\u06D6-\u06DC])'),
      onMatch: (match) {
        spans.add(TextSpan(text: '\u00a0${match[1]}', style: TextStyle(fontSize: font * .62)));
        return '';
      },
      onNonMatch: (words) {
        if (words.isNotEmpty) spans.add(TextSpan(text: words));
        return '';
      },
    );
    return spans;
  }

  static const _bottom = 475.0;
  final _laid = <int, TextPainter>{};

  /// The ayah as large as there is room for, in lines of like length, so that
  /// no word stands alone on the last.
  TextPainter _verse(int index) => _laid.putIfAbsent(index, () {
    const width = 304.0, height = _bottom - _top;
    TextPainter lay(double font, double width) => TextPainter(
      text: TextSpan(
        style: TextStyle(fontFamily: 'Amiri', fontSize: font, height: 2.05, color: Colors.white),
        children: [
          const TextSpan(text: '﴿\u00a0', style: _gold),
          for (final (at, verse) in verses[index].indexed) ...[
            if (at > 0) const TextSpan(text: ' '),
            ...ayahSpans(verse.text, font),
            TextSpan(text: '\u00a0\u06dd${_eastern(verse.number)}', style: _gold),
          ],
          const TextSpan(text: '\u00a0﴾', style: _gold),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: width);

    int lines(TextPainter painter) => painter.computeLineMetrics().length;
    var font = 34.0;
    var laid = lay(font, width);
    while (font > 9 && laid.height > height) {
      laid.dispose();
      laid = lay(font -= .5, width);
    }
    final count = lines(laid);
    var low = 60.0, high = width;
    while (high - low > 2) {
      final middle = (low + high) / 2, trial = lay(font, middle);
      lines(trial) > count ? low = middle : high = middle;
      trial.dispose();
    }
    laid.dispose();
    return lay(font, high);
  });

  static String _eastern(int number) =>
      '$number'.split('').map((digit) => String.fromCharCode(0x660 + int.parse(digit))).join();

  void paintVerse(Canvas canvas, int index) {
    final laid = _verse(index);
    laid.paint(canvas, Offset((size.width - laid.width) / 2, (_top + _bottom - laid.height) / 2));
  }

  /// The bars at rest where [levels] is missing.
  void paintBars(Canvas canvas, Uint8List? levels, int frame, {double alpha = 1}) {
    const gap = 250 / ClipSound.bars;
    final paint = Paint()..color = AppColors.softGold.withValues(alpha: alpha);
    for (var i = 0; i < ClipSound.bars; i++) {
      final level = levels == null ? .12 : levels[frame * ClipSound.bars + i] / 255;
      final half = level * bars.height / 2 < barRadius ? barRadius : level * bars.height / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(bars.left + (i + .5) * gap, bars.center.dy), width: barRadius * 2, height: half * 2),
          const Radius.circular(barRadius),
        ),
        paint,
      );
    }
  }

  /// One layer as the video maker takes it: a picture of 1080 by 1920.
  Future<Uint8List> picture(void Function(Canvas) paint) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(1080 / size.width);
    paint(canvas);
    final drawn = recorder.endRecording();
    final image = await drawn.toImage(1080, 1920);
    drawn.dispose();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  void dispose() {
    for (final laid in _laid.values) {
      laid.dispose();
    }
    logo.dispose();
  }
}

String clipLength(Duration length) {
  final minutes = length.inSeconds ~/ 60, seconds = length.inSeconds % 60;
  return [
    if (minutes > 0) arabicCount(minutes, one: 'دقيقة', two: 'دقيقتان', few: 'دقائق', many: 'دقيقة'),
    if (seconds > 0 || minutes == 0)
      arabicCount(seconds, one: 'ثانية واحدة', two: 'ثانيتان', few: 'ثوانٍ', many: 'ثانية'),
  ].join(' و');
}
