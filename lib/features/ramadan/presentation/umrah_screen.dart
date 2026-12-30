import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/umrah_guide.dart';
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const umrahTitle = 'خُطى المعتمر';

/// The Umrah a step a screen, with a count of the rounds that stays when the
/// app is left. It needs no connection.
class UmrahScreen extends StatefulWidget {
  const UmrahScreen({super.key, this.clock = DateTime.now});
  final DateTime Function() clock;

  @override
  State<UmrahScreen> createState() => _UmrahScreenState();
}

class _UmrahScreenState extends State<UmrahScreen> {
  static const _key = 'umrah_place_v1';

  /// An Umrah left for longer than a day is not the one done now.
  static const _kept = Duration(hours: 24);

  SharedPreferences? _prefs;
  UmrahPart _part = UmrahPart.ihram;
  int _tawaf = 0, _sai = 0;

  int get _done => _part == UmrahPart.tawaf ? _tawaf : _sai;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        final saved = prefs.getStringList(_key)?.map(int.tryParse).toList();
        if (saved case [final int part, final int tawaf, final int sai, final int at]
            when part >= 0 && part < UmrahPart.values.length &&
                widget.clock().difference(DateTime.fromMillisecondsSinceEpoch(at)) < _kept) {
          _part = UmrahPart.values[part];
          _tawaf = tawaf.clamp(0, 7);
          _sai = sai.clamp(0, 7);
        }
      });
    });
  }

  void _change(VoidCallback change) {
    setState(change);
    _prefs?.setStringList(_key, [
      for (final value in [_part.index, _tawaf, _sai, widget.clock().millisecondsSinceEpoch]) '$value',
    ]);
  }

  void _round(int by) {
    final next = _done + by;
    if (next < 0 || next > 7) return;
    if (by > 0) next == 7 ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
    _change(() => _part == UmrahPart.tawaf ? _tawaf = next : _sai = next);
  }

  void _next() {
    if (_part != UmrahPart.values.last) {
      return _change(() => _part = UmrahPart.values[_part.index + 1]);
    }
    _prefs?.remove(_key);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 640;
    final gap = SizedBox(height: short ? 6 : 10);
    final counting = _part.counts && _done < 7;
    return RamadanPage(
      title: umrahTitle,
      icon: Icons.mosque_rounded,
      sky: short ? 92 : 118,
      part: _part,
      head: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الخطوة ${_part.step + 1} من ${umrahSteps.length}', style: const TextStyle(
              fontSize: AppText.body, height: 1.4, color: AppColors.softGold)),
          RamadanHeadTitle(_part.title),
          Text(_part.line, style: const TextStyle(
              fontSize: AppText.body, height: 1.4, color: Color(0xFFFFF0C9))),
        ]),
      ),
      foot: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: SizedBox(height: 52, child: Row(children: [
          if (!counting)
            Expanded(flex: 5, child: FilledButton(key: const ValueKey('umrah-next'), style: mainButtonStyle,
                onPressed: _next, child: _one(_part.next)))
          else if (_done > 0)
            Expanded(flex: 5, child: OutlinedButton.icon(style: secondButtonStyle(context),
                onPressed: () => _round(-1), icon: const Icon(Icons.undo_rounded, size: 20),
                label: _one('تراجع عن آخر شوط'))),
          if (_part != UmrahPart.hair) ...[
            if (!counting || _done > 0) const SizedBox(width: 9),
            Expanded(flex: 4, child: OutlinedButton(style: secondButtonStyle(context),
                onPressed: _questions, child: _one('ماذا أفعل إذا؟'))),
          ],
        ])),
      ),
      children: [
        _Steps(_part.step, onStep: (step) => _change(() =>
            _part = UmrahPart.values.firstWhere((part) => part.step == step))),
        SizedBox(height: short ? 4 : 8),
        ...switch (_part) {
          UmrahPart.ihram => [
              _points(), gap,
              const RamadanWords(umrahTalbiyah, title: 'ثم لبِّ، وأكثر منها حتى تصل الكعبة'),
            ],
          UmrahPart.entering => [
              const RamadanWords(umrahEntering, title: 'عند دخول المسجد، برجلك اليمنى', size: 17), gap,
              _points(),
            ],
          UmrahPart.tawaf => [
              _ring(short), gap,
              const RamadanWords(umrahCorners, title: 'بين الركن اليماني والحجر الأسود', source: 'البقرة 201'), gap,
              RamadanCard(
                padding: const EdgeInsets.all(8),
                child: Text('ادعُ بما تيسّر، فليس له دعاء مخصوص، ويجوز الكلام.\n'
                    '${_tawaf < 3
                        ? 'والرجل يسرع في الأشواط الثلاثة الأولى بخطوات متقاربة.'
                        : 'واختم السابع عند الحجر الأسود كما بدأت.'}',
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
              ),
            ],
          UmrahPart.prayer => [
              _points(), gap,
              GoldHeading('ماذا أقرأ بعد الفاتحة؟',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 20)),
              const SizedBox(height: 7),
              const AppListCard(children: [
                AppListRow(icon: Icons.looks_one_rounded, title: 'الركعة الأولى',
                    subtitle: 'سورة الكافرون', oneLine: true),
                AppListRow(icon: Icons.looks_two_rounded, title: 'الركعة الثانية',
                    subtitle: 'سورة الإخلاص', oneLine: true),
              ]),
              gap,
              Text('هذا الأفضل، ولا بأس بغيرهما.', textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge),
            ],
          UmrahPart.safa => [
              const RamadanWords(umrahSafa, title: 'إذا وصلت الصفا أول مرة', source: 'البقرة 158'), gap,
              const RamadanWords(umrahOnSafa, title: 'استقبل القبلة وقل', size: 19), gap,
              _points(),
            ],
          UmrahPart.sai => [
              _ring(short), gap, _points(),
            ],
          UmrahPart.hair => [
              _points(), const SizedBox(height: 16), const _Finished(), gap,
              Text(umrahSource, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            ],
        },
      ],
    );
  }

  void _questions() => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UmrahQuestionsScreen()));

  static Widget _one(String words) => FittedBox(fit: BoxFit.scaleDown, child: Text(words, softWrap: false));

  Widget _points() => RamadanCard(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
        child: Column(children: [
          for (final (i, (title, line)) in umrahPoints[_part]!.indexed)
            RamadanPoint(leading: StarMark(word: '${i + 1}', color: AppColors.emerald),
                title: title, line: line),
        ]),
      );

  Widget _ring(bool short) {
    final done = _done;
    final line = done == 7
        ? 'أتممتها'
        : _part == UmrahPart.tawaf
            ? 'المسها إذا أتممته'
            : done.isEven ? 'من الصفا إلى المروة' : 'من المروة إلى الصفا';
    return Center(
      child: Semantics(
        button: done < 7,
        label: done == 7 ? 'أتممت سبعة أشواط' : 'الشوط ${done + 1} من 7، المس إذا أتممته',
        excludeSemantics: true,
        onTap: done < 7 ? () => _round(1) : null,
        child: GestureDetector(
          key: const ValueKey('umrah-ring'),
          behavior: HitTestBehavior.opaque,
          onTap: done < 7 ? () => _round(1) : null,
          child: SizedBox.square(
            dimension: short ? 212 : 216,
            child: CustomPaint(
              painter: _RingPainter(done, quiet: quietStar(context),
                  muted: Theme.of(context).textTheme.bodyMedium!.color!),
              child: Center(child: SizedBox(width: short ? 112 : 116, child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(done == 7 ? 'الأشواط' : 'الشوط', style: const TextStyle(
                      fontSize: AppText.row, height: 1.4, color: AppColors.softGold)),
                  Text('${math.min(done + 1, 7)}', style: const TextStyle(fontSize: 52, height: 1.1,
                      fontWeight: FontWeight.w700, color: Colors.white)),
                  // Within the circle, that is narrower at its foot.
                  SizedBox(width: short ? 88 : 92, child: FittedBox(fit: BoxFit.scaleDown,
                      child: Text(line, style: const TextStyle(
                          fontSize: AppText.small, height: 1.45, color: Color(0xFFFFF0C9))))),
                ]),
              ))),
            ),
          ),
        ),
      ),
    );
  }
}

/// The five steps. Touching one goes to it.
class _Steps extends StatelessWidget {
  const _Steps(this.at, {required this.onStep});
  final int at;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Row(children: [
          for (final (i, name) in umrahSteps.indexed)
            Expanded(child: InkResponse(
              onTap: i == at ? null : () => onStep(i),
              radius: 34,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  StarMark(size: 24, color: i < at
                      ? AppColors.emerald : i == at ? AppColors.goldAccent : quietStar(context)),
                  Text(name, maxLines: 1, style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: i == at ? FontWeight.w700 : null,
                      color: i == at ? ramadanBrown(context) : null)),
                ]),
              ),
            )),
        ]),
      );
}

/// Seven stars around the round that is being done.
class _RingPainter extends CustomPainter {
  const _RingPainter(this.done, {required this.quiet, required this.muted});
  final int done;
  final Color quiet, muted;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.width / 2 - 17, inside = radius - 24;
    canvas.drawCircle(center, inside, Paint()
      ..shader = GreenBanner.gradient.createShader(Rect.fromCircle(center: center, radius: inside)));
    for (final part in const [.94, .62]) {
      canvas.drawPath(eightStar(center, inside * part, inner: .72), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: .14));
    }
    canvas
      ..drawCircle(center, radius, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = quiet)
      // Against the clock, as the tawaf goes.
      ..drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2,
          -math.pi * 2 * done / 7, false, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = AppColors.emerald);
    for (var i = 0; i < 7; i++) {
      final at = center + Offset.fromDirection(-math.pi / 2 - i * 2 * math.pi / 7, radius);
      final star = eightStar(at, 16);
      final color = i < done ? AppColors.emerald : i == done ? AppColors.goldAccent : null;
      canvas
        ..drawPath(star, Paint()..color = color ?? Color.alphaBlend(quiet, const Color(0xFFFFFFFF)
            .withValues(alpha: quiet.a < 1 ? 0 : 1)))
        ..drawPath(star, Paint()
          ..style = PaintingStyle.stroke
          ..color = i < done ? AppColors.emerald : AppColors.goldAccent);
      paintMark(canvas, at, '${i + 1}', 14, color == null ? muted : Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.done != done || old.quiet != quiet || old.muted != muted;
}

class _Finished extends StatelessWidget {
  const _Finished();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return RamadanCard(
      padding: const EdgeInsets.all(18),
      child: Column(children: [
        const Stack(alignment: Alignment.center, children: [
          StarMark(color: AppColors.emerald, size: 72),
          Icon(Icons.check_rounded, size: 40, color: Colors.white),
        ]),
        const SizedBox(height: 8),
        Text('تمّت عمرتك، والحمد لله', textAlign: TextAlign.center,
            style: text.titleLarge?.copyWith(height: 1.4)),
        Text('وحلّ لك كل ما حَرُم عليك بالإحرام', textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(fontSize: AppText.row)),
        Text('تقبّل الله منك', style: text.bodyLarge?.copyWith(fontSize: AppText.row,
            fontWeight: FontWeight.w700, color: ramadanBrown(context))),
      ]),
    );
  }
}

/// Short answers for the time of need.
class UmrahQuestionsScreen extends StatelessWidget {
  const UmrahQuestionsScreen({super.key});

  static const _icons = [
    Icons.water_drop_outlined, Icons.healing_outlined, Icons.woman_rounded, Icons.groups_rounded,
    Icons.place_outlined, Icons.accessible_rounded, Icons.clean_hands_outlined,
  ];

  @override
  Widget build(BuildContext context) => RamadanPage(
        title: umrahTitle,
        icon: Icons.question_mark_rounded,
        head: const RamadanPageHead('ماذا أفعل إذا؟', 'جواب قصير وقت الحاجة'),
        foot: Text(umrahSource, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
        children: [
          RamadanCard(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
            child: Column(children: [
              for (final (i, (title, line)) in umrahQuestions.indexed)
                RamadanPoint(leading: TintedIconTile(icon: _icons[i], color: AppColors.goldAccent, size: 38),
                    title: title, line: line),
            ]),
          ),
          const SizedBox(height: 8),
        ],
      );
}
