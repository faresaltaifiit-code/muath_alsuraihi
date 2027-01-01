import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/surah_model.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_layout.dart';
import '../../../widgets/app_share.dart';
import '../../tasmee/ayah_audio.dart';
import '../../tasmee/tasmee_quran.dart';
import 'clip_art.dart';
import 'clip_maker.dart';
import 'clip_plan.dart';
import 'clip_sound.dart';

/// What the page needs, read once.
typedef ClipContents = ({ClipPlan plan, TasmeeQuran quran, ui.Image logo});

/// Chooses ayahs of a recitation and shares them as a video, seen beforehand
/// as it will be.
class ClipPage extends StatefulWidget {
  const ClipPage({super.key, required this.contents, this.maker, this.audio});

  final ClipContents contents;
  final ClipMaker? maker;
  final AyahAudio? audio;

  @override
  State<ClipPage> createState() => _ClipPageState();
}

enum _Work { none, listening, making }

class _ClipPageState extends State<ClipPage> with SingleTickerProviderStateMixin {
  late final ClipPlan _plan = widget.contents.plan;
  late final PlayerProvider _player = context.read<PlayerProvider>();
  late final _maker = widget.maker ?? ClipMaker();
  late final AyahAudio _audio = widget.audio ?? RecitedAyahAudio(recordings: _maker.recordings);
  late final _art = ClipArt(
    title: 'سورة ${_plan.surah.displayName}',
    reciter: 'القارئ معاذ السريحي',
    logo: widget.contents.logo,
    verses: [
      for (final piece in _plan.pieces) ClipArt.versesOf(widget.contents.quran, _plan.surah.number, piece),
    ],
  );
  late int _from = 0, _to = math.min(2, _plan.furthest(0));

  _Work _work = _Work.none;
  int _request = 0;
  double? _progress;

  // The preview while it is heard.
  bool _playing = false;
  ClipSound? _sound;
  StreamSubscription<double>? _heard;
  late final Ticker _ticker = createTicker(_tick);
  final _second = ValueNotifier<double>(0);
  final _since = Stopwatch();
  double _known = 0;
  bool _ending = false;

  @override
  void dispose() {
    _request++;
    if (_playing || _work == _Work.listening) _player.endTasmeeAudio();
    if (_work == _Work.making) unawaited(_maker.stop().catchError((_) {}));
    _heard?.cancel();
    _ticker.dispose();
    unawaited(_audio.dispose());
    _second.dispose();
    _art.dispose();
    super.dispose();
  }

  void _tick(Duration _) => _second.value = _known + _since.elapsedMicroseconds / 1e6;

  Future<void> _listen() async {
    final request = ++_request;
    setState(() => _work = _Work.listening);
    try {
      // The recitation waits, and ends the preview if it is started again.
      await _player.beginTasmeeAudio(() async => _stopListening());
      if (request != _request) return;
      final take = await _maker.prepare(_plan, _from, _to);
      if (request != _request) return;
      final cut = _plan.cut(_from, _to);
      _heard ??= _audio.progress.listen((part) {
        if (_ending) return;
        _known = part * _plan.length(_from, _to).inMicroseconds / 1e6;
        _since.reset();
      });
      await _audio.play(cut, surah: _plan.surah, repeat: false, onReady: () {
        if (request != _request || !mounted) return;
        _ending = false;
        _known = 0;
        _since..reset()..start();
        _ticker.start();
        setState(() {
          _sound = take.sound;
          _playing = true;
          _work = _Work.none;
        });
      });
      if (request != _request) return;
      // The recitation has ended; the ending is seen as in the video.
      _ending = true;
      _known = take.sound.frames / ClipSound.fps;
      _since.reset();
      await Future<void>.delayed(const Duration(seconds: ClipSound.ending));
      if (request == _request) _stopListening();
    } catch (_) {
      if (request != _request || !mounted) return;
      _stopListening();
      showAppMessage(context, 'تعذّر تشغيل الآيات. تأكد من الإنترنت وحاول مرة أخرى.');
    }
  }

  void _stopListening() {
    if (!_playing && _work != _Work.listening) return;
    _request++;
    _player.endTasmeeAudio();
    _ticker.stop();
    _since.stop();
    unawaited(_audio.stop());
    if (!mounted) return;
    setState(() {
      _playing = false;
      _sound = null;
      _work = _Work.none;
      _second.value = 0;
    });
  }

  Future<void> _share() async {
    if (_playing || _work == _Work.listening) _stopListening();
    final request = ++_request;
    setState(() {
      _work = _Work.making;
      _progress = null;
    });
    try {
      final take = await _maker.prepare(_plan, _from, _to);
      if (request != _request) return;
      final path = await _maker.make(take, _art, onProgress: (part) {
        if (request == _request) setState(() => _progress = part);
      });
      if (request != _request) return;
      setState(() => _work = _Work.none);
      // From the page: the button gave way to the progress and is gone.
      if (mounted) await shareFrom(context, image: path);
    } catch (fault) {
      if (request != _request || !mounted) return;
      setState(() => _work = _Work.none);
      showAppMessage(
        context,
        fault is PlatformException
            ? 'لم يكتمل المقطع. ابقَ في التطبيق حتى يجهز وحاول مرة أخرى.'
            : 'تعذّر تجهيز المقطع. تأكد من الإنترنت وحاول مرة أخرى.',
      );
    }
  }

  void _cancel() {
    _request++;
    unawaited(_maker.stop().catchError((_) {}));
    setState(() => _work = _Work.none);
  }

  /// Which ayah of the clip is on the picture, and how much of it shows.
  ({int verse, double alpha}) get _shown => _sound?.shown(_second.value) ?? (verse: 0, alpha: 1);

  Future<void> _shareImage(BuildContext button) async {
    final verse = _from + _shown.verse;
    try {
      final bytes = await _art.picture((canvas) {
        _art.paintBase(canvas);
        _art.paintVerse(canvas, verse);
      });
      final file = File('${(await getTemporaryDirectory()).path}/ayah_share.png');
      await file.writeAsBytes(bytes);
      if (button.mounted) await shareFrom(button, image: file.path);
    } catch (_) {
      if (mounted) showAppMessage(context, 'تعذّرت المشاركة الآن. حاول مرة أخرى.');
    }
  }

  Future<void> _choose({required bool first}) async {
    if (_playing || _work == _Work.listening) _stopListening();
    final low = first ? 0 : _from;
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _AyahList(
        title: first ? 'من أي آية؟' : 'إلى أي آية؟',
        plan: _plan,
        verses: _art.verses,
        low: low,
        high: first ? _plan.pieces.length - 1 : _plan.furthest(_from),
        selected: first ? _from : _to,
        note: !first && _plan.furthest(_from) < _plan.pieces.length - 1
            ? 'أقصى مدة للمقطع ${clipLength(ClipPlan.longest)}'
            : null,
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (first) {
        _from = chosen;
        _to = math.max(_from, math.min(_to, _plan.furthest(_from)));
      } else {
        _to = chosen;
      }
    });
  }

  Widget _end(String label, int ayah, {required bool first}) => Expanded(
    child: Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key(first ? 'clip-from' : 'clip-to'),
        onTap: _work == _Work.making ? null : () => _choose(first: first),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                FittedBox(child: Text('الآية $ayah', style: Theme.of(context).textTheme.titleMedium)),
              ]),
            ),
            const Icon(Icons.expand_more_rounded, color: AppColors.emerald),
          ]),
        ),
      ),
    ),
  );

  Widget _preview() => AspectRatio(
    aspectRatio: 9 / 16,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Semantics(
        button: true,
        label: _playing ? 'إيقاف المعاينة' : 'تشغيل المعاينة',
        child: GestureDetector(
          key: const Key('clip-preview'),
          behavior: HitTestBehavior.opaque,
          onTap: switch (_work) {
            _Work.making => null,
            _Work.listening => _stopListening,
            _Work.none => _playing ? _stopListening : _listen,
          },
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(child: CustomPaint(painter: _BasePainter(_art))),
            RepaintBoundary(
              child: CustomPaint(painter: _MovingPainter(_art, _from, _playing ? _sound : null, _second)),
            ),
            if (!_playing && _work != _Work.making)
              Align(
                alignment: const Alignment(0, .624),
                child: FractionallySizedBox(
                  widthFactor: .18,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.softGold),
                      child: _work == _Work.listening
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.forestGreen),
                            )
                          : const FittedBox(child: Icon(Icons.play_arrow_rounded, color: AppColors.forestGreen)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final making = _work == _Work.making;
    final length = _plan.length(_from, _to);
    return Scaffold(
      appBar: AppBar(title: const Text('مشاركة')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Center(child: _preview())),
            const SizedBox(height: 14),
            Row(children: [
              _end('من', _plan.pieces[_from].first, first: true),
              const SizedBox(width: 12),
              _end('إلى', _plan.pieces[_to].last, first: false),
            ]),
            const SizedBox(height: 8),
            Text(
              // An iPhone takes the encoder away from an app that is left.
              making && defaultTargetPlatform == TargetPlatform.iOS
                  ? 'ابقَ في التطبيق حتى يجهز المقطع'
                  : 'مدة المقطع ${clipLength(length)}'
                      '${length > const Duration(minutes: 1) ? ' · للحالات اختر أقل من دقيقة' : ''}',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
            const SizedBox(height: 10),
            if (making) ...[
              SizedBox(
                height: 54,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(
                    _progress == null ? 'جاري تجهيز المقطع…' : 'جاري تجهيز المقطع… ${(_progress! * 100).round()}%',
                    style: text.bodyLarge,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _progress, borderRadius: BorderRadius.circular(4)),
                ]),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: _cancel, child: const Text('إلغاء')),
            ] else ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _share,
                icon: const Icon(Icons.share_rounded),
                label: const Text('مشاركة المقطع'),
              ),
              const SizedBox(height: 4),
              Builder(
                builder: (button) => TextButton(
                  onPressed: () => _shareImage(button),
                  child: const Text('مشاركة الصورة فقط'),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _BasePainter extends CustomPainter {
  _BasePainter(this.art);
  final ClipArt art;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / ClipArt.size.width);
    art.paintBase(canvas);
  }

  @override
  bool shouldRepaint(_BasePainter old) => old.art != art;
}

class _MovingPainter extends CustomPainter {
  _MovingPainter(this.art, this.from, this.sound, this.second) : super(repaint: second);
  final ClipArt art;
  final int from;
  final ClipSound? sound;
  final ValueNotifier<double> second;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / ClipArt.size.width);
    final sound = this.sound;
    if (sound == null) {
      art.paintVerse(canvas, from);
      return;
    }
    final seen = sound.seen(second.value);
    if (seen.alpha > 0) {
      canvas.saveLayer(Offset.zero & ClipArt.size, Paint()..color = Color.fromRGBO(0, 0, 0, seen.alpha));
      seen.verse > sound.changes.length ? art.paintEnd(canvas) : art.paintVerse(canvas, from + seen.verse);
      canvas.restore();
    }
    if (seen.bars > 0) {
      final frame = (second.value * ClipSound.fps).floor().clamp(0, sound.frames - 1);
      art.paintBars(canvas, sound.levels, frame, alpha: seen.bars);
    }
  }

  @override
  bool shouldRepaint(_MovingPainter old) => old.art != art || old.from != from || old.sound != sound;
}

/// The ayahs to begin or end with, opened at the present one.
class _AyahList extends StatelessWidget {
  const _AyahList({
    required this.title,
    required this.plan,
    required this.verses,
    required this.low,
    required this.high,
    required this.selected,
    this.note,
  });
  final String title;
  final ClipPlan plan;
  final List<List<({int number, String text})>> verses;
  final int low, high, selected;
  final String? note;

  static const _row = 60.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: text.titleLarge),
        if (note != null) Text(note!, style: text.bodySmall),
        const SizedBox(height: 8),
        Flexible(
          child: ListView.builder(
            shrinkWrap: high - low < 20,
            controller: ScrollController(initialScrollOffset: math.max(0, selected - low - 2) * _row),
            itemExtent: _row,
            itemCount: high - low + 1,
            itemBuilder: (context, index) {
              final piece = plan.pieces[low + index];
              final number = piece.first == piece.last ? '${piece.first}' : '${piece.first}–${piece.last}';
              return ListTile(
                key: Key('clip-ayah-${piece.first}'),
                selected: low + index == selected,
                leading: SizedBox(width: 52, child: Center(child: Text(number, style: text.titleMedium))),
                title: Text(
                  verses[low + index].first.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: AppFonts.sacred, fontSize: 19, height: 1.8),
                ),
                trailing: low + index == selected
                    ? const Icon(Icons.check_rounded, color: AppColors.emerald)
                    : null,
                onTap: () => Navigator.pop(context, low + index),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// What the page shows of [surah], or null where its ayahs are not told apart.
Future<ClipContents?> loadClip(SurahModel surah) async {
  if (surah.number < 1) return null;
  final times = await AyahTimes.load();
  final source = await rootBundle.load('assets/data/quran-uthmani.txt');
  final quran = TasmeeQuran(
    source.buffer.asUint8List(source.offsetInBytes, source.lengthInBytes),
    await rootBundle.loadString('assets/data/tasmee-word-index.json'),
  );
  final plan = ClipPlan(times, surah, quran.verseCount(surah.number));
  return plan.pieces.isEmpty ? null : (plan: plan, quran: quran, logo: await ClipArt.loadLogo());
}
