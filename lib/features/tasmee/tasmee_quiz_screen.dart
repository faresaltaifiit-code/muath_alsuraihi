import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import '../../core/constants/app_colors.dart';
import '../../providers/player_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../mushaf/data/mushaf_full_catalog.dart';
import 'tasmee_engine.dart';
import 'tasmee_listener.dart';
import 'tasmee_quiz.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';
import 'tasmee_widgets.dart';

enum _Scope { memorized, surah, juz }

final _surahNames = {
  for (final page in fullMushafCatalog.pages)
    for (final range in page.ranges) range.surah: range.name,
};

/// A stop sign belongs to the word before it. The text writes a space between
/// them, which the font shows as a sign standing alone; only the look changes.
final _stopSign = RegExp(' (?=[\u06d6-\u06dc])');
String _joined(String text) => text.replaceAll(_stopSign, '');

String _name(int surah) => 'سورة ${_surahNames[surah]}';

/// Questions on what the reader has memorized. It closes with the ayah the
/// reader chose to review, if any.
class TasmeeQuizScreen extends StatefulWidget {
  const TasmeeQuizScreen({
    super.key,
    required this.quran,
    required this.history,
    required this.weak,
    this.maker,
  });
  final TasmeeQuran quran;
  final List<String> history;
  final List<WeakAyah> weak;
  final QuizMaker? maker;

  @override
  State<TasmeeQuizScreen> createState() => _TasmeeQuizScreenState();
}

class _TasmeeQuizScreenState extends State<TasmeeQuizScreen> {
  late final _listener = TasmeeListener(
    context.read<PlayerProvider>(),
    widget.quran,
    onDone: _onRecited,
  );
  late final _recited = recitedAyahs(widget.history, widget.weak);
  late List<WeakAyah> _weak = widget.weak;
  QuizMaker? _maker;
  Future<void> _saving = Future.value();

  late _Scope _scope = _recited.isEmpty ? _Scope.surah : _Scope.memorized;
  late int _surah = lastSessions(widget.history).keys.firstOrNull ?? 67;
  Set<int> _juzs = {30};
  int _count = 10;
  bool _customCount = false;
  ({String scope, int count})? _available;
  QuizKind _kind = QuizKind.recite;
  bool _modelReady = false;
  String? _note;

  List<QuizQuestion> _quiz = const [];
  final _results = <bool>[];
  int _at = 0;
  // Set once the question on the screen is answered.
  bool? _right;
  int? _picked;
  TasmeeProgress? _answer;

  bool get _asking => _quiz.isNotEmpty && _at < _quiz.length;
  bool get _finished => _quiz.isNotEmpty && _at >= _quiz.length;
  QuizQuestion get _question => _quiz[_at];

  @override
  void initState() {
    super.initState();
    _listener.addListener(_refresh);
    TasmeeEngine.download.addListener(_refresh);
    TasmeeEngine.isDownloaded().then((ready) {
      if (mounted) setState(() => _modelReady = ready || TasmeeEngine.isLoaded);
    });
  }

  @override
  void dispose() {
    TasmeeEngine.download.removeListener(_refresh);
    _listener
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Iterable<WeakAyah> get _ayahs => switch (_scope) {
    _Scope.memorized => _recited,
    _Scope.surah => [
      for (var a = 1; a <= widget.quran.verseCount(_surah); a++)
        (surah: _surah, ayah: a),
    ],
    _Scope.juz => [for (final juz in _juzs) ...juzAyahs(widget.quran, juz)],
  };

  QuizMaker get _quizMaker =>
      _maker ??= widget.maker ?? QuizMaker(widget.quran);

  /// The most questions this choice can have. Kept until the choice changes.
  int get _most {
    final scope =
        '$_kind $_scope ${_scope == _Scope.surah ? _surah : (_juzs.toList()..sort())}';
    if (_available?.scope != scope) {
      _available = (
        scope: scope,
        count: _quizMaker.available(_kind, _ayahs),
      );
    }
    return _available!.count;
  }

  String get _scopeLabel => switch (_scope) {
    _Scope.memorized => 'حفظك',
    _Scope.surah => _name(_surah),
    _Scope.juz => juzSetLabel(_juzs),
  };

  void _start() {
    final quiz = _quizMaker.make(
      _kind,
      _ayahs,
      _customCount ? _count.clamp(1, math.max(1, _most)) : _count,
      first: _scope == _Scope.memorized ? _weak : const [],
    );
    setState(() {
      _note = quiz.isEmpty
          ? 'لا توجد آيات تكفي لهذا الاختبار. اختر سورة أو جزءًا.'
          : null;
      _quiz = quiz;
      _at = 0;
      _results.clear();
      _clearAnswer();
    });
    // The first download still waits for an explicit start.
    if (_kind == QuizKind.recite && _modelReady) {
      unawaited(TasmeeEngine.load().then((_) {}, onError: (Object _) {}));
    }
  }

  void _clearAnswer() {
    _right = null;
    _picked = null;
    _answer = null;
    _listener
      ..progress = null
      ..error = null;
  }

  void _onRecited(TasmeeProgress progress) {
    if (!mounted || !_asking || _right != null) return;
    setState(() {
      switch (progress.outcome) {
        case QuizOutcome.unheard:
          _listener.error ??= 'لم أسمع التلاوة بوضوح. حاول مرة أخرى.';
        case final outcome:
          _answer = progress;
          _right = outcome == QuizOutcome.right;
      }
    });
  }

  void _pick(int option) => setState(() {
    _picked = option;
    _right = option == _question.answer;
  });

  Future<void> _giveUp() async {
    await _listener.cancel();
    if (!mounted || !_asking || _right != null) return;
    setState(() {
      _listener.error = null;
      _right = false;
    });
  }

  /// The reader says the words marked were said right.
  void _wasRight() {
    final answer = _answer!;
    setState(() {
      for (final mistake in answer.errors.values.toList()) {
        answer.dismiss(mistake);
      }
      _right = answer.recitedWhole;
    });
  }

  void _next() {
    final question = _question, right = _right!, answer = _answer;
    final mistaken = right
        ? const <int>{}
        : answer == null || answer.mistakenAyahs.isEmpty
        ? {question.asked}
        : answer.mistakenAyahs;
    final weak = _weak = reviewedWeak(
      _weak,
      question.shown.surah,
      mistaken: mistaken,
      clean: right ? answer?.cleanAyahs ?? const [] : const [],
    );
    _saving = _saving.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(weakKey, encodeWeak(weak));
      } catch (_) {
        /* The result still shows what to review. */
      }
    });
    setState(() {
      _results.add(right);
      _at++;
      _clearAnswer();
    });
  }

  Future<void> _leave() async {
    if (_finished) return setState(() => _quiz = const []);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنهاء الاختبار؟'),
        content: const Text('ما أخطأت فيه محفوظ في مواضع مراجعتك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('أكمل الاختبار'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إنهاء'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    await _listener.cancel();
    if (mounted) setState(() => _quiz = const []);
  }

  Future<void> _review(WeakAyah ref) async {
    await _saving;
    if (mounted) Navigator.of(context).pop(ref);
  }

  @override
  Widget build(BuildContext context) => PopScope<WeakAyah>(
    canPop: _quiz.isEmpty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_leave());
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _asking
              ? 'السؤال ${_at + 1} من ${_quiz.length}'
              : _finished
              ? 'نتيجتك'
              : 'اختبرني',
        ),
      ),
      body: _asking
          ? _ask()
          : _finished
          ? _result()
          : _setup(),
    ),
  );

  Widget _page(List<Widget> children, List<Widget> actions) => Column(
    children: [
      Expanded(
        child: SingleChildScrollView(
          key: ValueKey((_quiz.length, _at)),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
      TasmeeActionBar(children: actions),
    ],
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Widget _error(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _setup() {
    Widget scope(_Scope value, String label) => AppFilterChip(
      label: label,
      selected: _scope == value,
      onSelected: () => setState(() {
        _scope = value;
        _note = null;
      }),
    );
    const kinds = [
      (
        QuizKind.recite,
        Icons.mic_none_rounded,
        'أكمل التلاوة',
        'تظهر آية، وتكمل ما بعدها بصوتك',
      ),
      (
        QuizKind.next,
        Icons.format_list_bulleted_rounded,
        'ما الآية التالية؟',
        'تختار من بين آيات، بلا صوت',
      ),
      (
        QuizKind.surah,
        Icons.menu_book_outlined,
        'من أي سورة؟',
        'تظهر آية وتعرف سورتها',
      ),
    ];
    return _page(
      [
        _heading('من أين أختبرك؟'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_recited.isNotEmpty) scope(_Scope.memorized, 'حفظي'),
            // The surah itself is then the answer.
            if (_kind != QuizKind.surah) scope(_Scope.surah, 'سورة'),
            scope(_Scope.juz, 'أجزاء'),
          ],
        ),
        const SizedBox(height: 10),
        if (_scope == _Scope.memorized)
          Text(
            'من ${ayahCountLabel(_recited.length)} سمّعتها من قبل.',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              title: Text(
                _scope == _Scope.surah ? _name(_surah) : juzSetLabel(_juzs),
              ),
              trailing: const Icon(Icons.expand_more),
              onTap: _pickScope,
            ),
          ),
        _heading('نوع الاختبار'),
        for (final (kind, icon, title, subtitle) in kinds)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _KindCard(
              icon: icon,
              title: title,
              subtitle: subtitle,
              selected: _kind == kind,
              onTap: () => setState(() {
                _kind = kind;
                _note = null;
                if (kind == QuizKind.surah && _scope == _Scope.surah) {
                  _scope = _Scope.juz;
                }
              }),
            ),
          ),
        _heading('عدد الأسئلة'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final count in const [10, 20])
              AppFilterChip(
                label: '$count',
                selected: !_customCount && _count == count,
                onSelected: () => setState(() {
                  _customCount = false;
                  _count = count;
                }),
              ),
            AppFilterChip(
              label: 'مخصص',
              selected: _customCount,
              onSelected: () => setState(() => _customCount = true),
            ),
          ],
        ),
        if (_customCount)
          _CountStepper(
            value: _count.clamp(1, math.max(1, _most)),
            most: math.max(1, _most),
            place: _scopeLabel,
            onChanged: (count) => setState(() => _count = count),
          ),
      ],
      [
        if (_note case final note?) _error(note),
        if (_kind == QuizKind.recite && !_modelReady)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'يُنزَّل نموذج التسميع مرة واحدة (نحو 34 ميجابايت)، وصوتك يبقى على جهازك.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        FilledButton.icon(
          style: tasmeePrimaryStyle,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('ابدأ الاختبار'),
          onPressed: _start,
        ),
      ],
    );
  }

  Future<void> _pickScope() async {
    if (_scope == _Scope.juz) {
      final picked = await showModalBottomSheet<Set<int>>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        builder: (_) => _JuzSheet(selected: _juzs),
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      return setState(() {
        _juzs = picked;
        _note = null;
      });
    }
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => _NumberSheet(
        count: 114,
        selected: _surah,
        label: _name,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _surah = picked;
      _note = null;
    });
  }

  TextStyle get _ayahStyle => TextStyle(
    fontFamily: 'Amiri',
    fontSize: 24,
    height: 2.05,
    color: Theme.of(context).colorScheme.onSurface,
  );

  Widget _ask() {
    final question = _question;
    final text = Theme.of(context).textTheme;
    final shown = question.shown;
    final answered = _right != null;
    final two = question.last > shown.ayah + 1;
    final stage = _listener.stage;
    return _page(
      [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: (_at + (answered ? 1 : 0)) / _quiz.length,
            minHeight: 6,
            color: AppColors.emerald,
            backgroundColor: AppColors.emerald.withValues(alpha: .14),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          switch (question.kind) {
            QuizKind.recite => 'أكمل بعد هذه الآية',
            QuizKind.next => 'ما الآية التي بعدها؟',
            QuizKind.surah => 'من أي سورة هذه الآية؟',
          },
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        // The place tells apart ayahs that begin alike.
        if (question.kind != QuizKind.surah || answered)
          Text(
            '${_name(shown.surah)} · الآية ${shown.ayah}',
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
        const SizedBox(height: 12),
        _AyahCard(
          child: Text(
            _joined(ayahText(widget.quran, shown.surah, shown.ayah)),
            textAlign: TextAlign.center,
            style: _ayahStyle,
          ),
        ),
        const SizedBox(height: 16),
        if (question.kind != QuizKind.recite)
          for (final (index, option) in question.options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _option(question, index, option),
            )
        else if (answered)
          _AyahCard(
            child: Column(
              children: [
                for (var a = shown.ayah + 1; a <= question.last; a++) ...[
                  if (a > shown.ayah + 1) const Divider(),
                  _marked(shown.surah, a),
                ],
              ],
            ),
          )
        else
          ..._microphone(question, two: two),
      ],
      [
        if (answered) ...[
          _verdict(),
          const SizedBox(height: 10),
          FilledButton(
            style: tasmeePrimaryStyle,
            onPressed: _next,
            child: Text(
              _at + 1 == _quiz.length ? 'اعرض النتيجة' : 'السؤال التالي',
            ),
          ),
        ] else if (question.kind == QuizKind.recite) ...[
          if (_listener.error case final error?) _error(error),
          if (stage == ListenerStage.listening) ...[
            FilledButton(
              style: tasmeePrimaryStyle,
              onPressed: _listener.finish,
              child: const Text('انتهيت'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            style: tasmeeSecondaryStyle,
            onPressed: stage == ListenerStage.stopping ? null : _giveUp,
            child: Text(
              two ? 'لا أتذكر، أرني الآيتين' : 'لا أتذكر، أرني الآية',
            ),
          ),
        ] else
          Text(
            'اختر الإجابة',
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
      ],
    );
  }

  Widget _verdict() {
    final right = _right!;
    final answer = _answer;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = right
        ? AppColors.emerald
        : dark
        ? AppColors.goldAccent
        : const Color(0xff8a6216);
    return Row(
      children: [
        Icon(
          right ? Icons.check_circle_rounded : Icons.replay_rounded,
          color: color,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            right
                ? answer != null && answer.doubts.isNotEmpty
                      ? 'أحسنت، وراجع الكلمة الذهبية'
                      : 'أحسنت'
                : answer != null &&
                      answer.mistakenAyahs.isEmpty &&
                      (answer.owed.isEmpty || !answer.recitedWhole)
                ? 'لم تكتمل، راجعها'
                : 'راجع هذا الموضع',
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
        if (!right &&
            answer != null &&
            (answer.errors.isNotEmpty ||
                answer.owed.isNotEmpty && answer.recitedWhole))
          TextButton.icon(
            onPressed: _wasRight,
            icon: const Icon(Icons.check_rounded, size: 20),
            label: const Text('ما أخطأت'),
          ),
      ],
    );
  }

  List<Widget> _microphone(QuizQuestion question, {required bool two}) {
    final stage = _listener.stage;
    final idle = stage == ListenerStage.idle;
    final ask = two ? 'الآيتين التاليتين' : 'الآية التالية';
    final download = TasmeeEngine.download.value;
    return [
      const SizedBox(height: 18),
      Center(
        child: stage == ListenerStage.listening
            ? HeardBeat(
                words: _listener.progress?.revealed.length ?? 0,
                size: 92,
                color: AppColors.emerald,
              )
            : Semantics(
                button: true,
                label: 'ابدأ الاستماع',
                child: Material(
                  color: AppColors.emerald.withValues(alpha: idle ? 1 : .5),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: !idle
                        ? null
                        : () => _listener.start(
                            Passage(
                              surah: question.shown.surah,
                              fromAyah: question.shown.ayah + 1,
                              toAyah: question.last,
                            ),
                          ),
                    child: const SizedBox.square(
                      dimension: 92,
                      child: Icon(
                        Icons.mic_rounded,
                        size: 44,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
      ),
      const SizedBox(height: 12),
      Text(
        switch (stage) {
          ListenerStage.idle => 'اضغط الميكروفون وأكمل $ask',
          ListenerStage.starting =>
            download == null
                ? 'جارٍ تجهيز الاستماع…'
                : 'جارٍ تجهيز نموذج التسميع…',
          ListenerStage.listening => 'أسمعك، أكمل $ask',
          ListenerStage.stopping => 'أراجع تلاوتك…',
        },
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      if (stage == ListenerStage.starting &&
          download != null &&
          download.total > 0)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(
            value: download.fraction.clamp(0.0, 1.0),
          ),
        ),
    ];
  }

  /// An ayah that was asked for, with the words missed in it coloured.
  Widget _marked(int surah, int ayah) {
    final verse = widget.quran.verse(surah, ayah);
    final answer = _answer;
    final scheme = Theme.of(context).colorScheme;
    final red = <int>{}, gold = <int>{};
    if (answer != null) {
      for (final MapEntry(key: id, value: m) in answer.errors.entries) {
        for (final word in {
          (ayah: m.ayah, token: m.token),
          ...answer.skippedWords(id),
        }) {
          if (word.ayah == ayah) red.add(word.token);
        }
      }
      for (final word in {
        for (final m in answer.doubts) (ayah: m.ayah, token: m.token),
        ...answer.owed,
      }) {
        if (word.ayah == ayah) gold.add(word.token);
      }
    }
    final basmala = widget.quran.basmalaTokens(surah, ayah);
    var end = verse.tokens[basmala].start;
    final spans = <InlineSpan>[];
    for (final (index, token) in verse.tokens.indexed.skip(basmala)) {
      final gap = verse.text.substring(end, token.start);
      if (!_stopSign.hasMatch('$gap${token.group(0)}')) {
        spans.add(TextSpan(text: gap));
      }
      spans.add(
        TextSpan(
          text: token.group(0),
          style: red.contains(index)
              ? TextStyle(
                  color: scheme.onErrorContainer,
                  backgroundColor: scheme.errorContainer,
                )
              : gold.contains(index)
              ? TextStyle(
                  backgroundColor: AppColors.goldAccent.withValues(alpha: .28),
                )
              : null,
        ),
      );
      end = token.end;
    }
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      style: _ayahStyle,
    );
  }

  Widget _option(QuizQuestion question, int index, WeakAyah option) {
    final theme = Theme.of(context);
    final answered = _right != null;
    final correct = answered && index == question.answer;
    final wrong = answered && index == _picked && !correct;
    final border = correct
        ? AppColors.emerald
        : wrong
        ? AppColors.goldAccent
        : theme.dividerTheme.color ?? theme.dividerColor;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border, width: correct || wrong ? 1.6 : 1),
      ),
      child: InkWell(
        onTap: answered ? null : () => _pick(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: question.kind == QuizKind.next
                    ? Text(
                        _joined(
                          ayahText(widget.quran, option.surah, option.ayah),
                        ),
                        // The right answer then shows whole.
                        maxLines: correct ? null : 2,
                        overflow: correct ? null : TextOverflow.ellipsis,
                        style: _ayahStyle.copyWith(fontSize: 21, height: 1.9),
                      )
                    : Text(
                        _name(option.surah),
                        style: theme.textTheme.titleMedium,
                      ),
              ),
              if (correct || wrong) ...[
                const SizedBox(width: 10),
                Icon(
                  correct ? Icons.check_circle_rounded : Icons.close_rounded,
                  color: border,
                  semanticLabel: correct ? 'الإجابة الصحيحة' : 'اختيارك',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _result() {
    final text = Theme.of(context).textTheme;
    final right = _results.where((r) => r).length;
    final missed = [
      for (final (index, question) in _quiz.indexed)
        if (!_results[index])
          (surah: question.shown.surah, ayah: question.asked),
    ];
    return _page(
      [
        TasmeeHero(
          leading: Container(
            width: 62,
            height: 62,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.softGold, width: 2),
            ),
            child: Text(
              '$right/${_quiz.length}',
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                color: AppColors.softGold,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          title: missed.isEmpty ? 'ما شاء الله' : 'أحسنت، واصل',
          subtitle: switch (missed.length) {
            0 => 'أجبت عن كل الأسئلة.',
            1 => 'بقي موضع واحد يحتاج مراجعة.',
            2 => 'بقي موضعان يحتاجان مراجعة.',
            final n when n <= 10 => 'بقيت $n مواضع تحتاج مراجعة.',
            final n => 'بقي $n موضعًا يحتاج مراجعة.',
          },
        ),
        const SizedBox(height: 14),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (index, question) in _quiz.indexed)
                ListTile(
                  leading: Icon(
                    _results[index]
                        ? Icons.check_circle_rounded
                        : Icons.replay_rounded,
                    color: _results[index]
                        ? AppColors.emerald
                        : AppColors.goldAccent,
                  ),
                  title: Text(
                    '${_name(question.shown.surah)} · الآية ${question.asked}',
                  ),
                  trailing: Text(
                    _results[index] ? 'صحيح' : 'راجعها',
                    style: text.bodyMedium,
                  ),
                  onTap: _results[index]
                      ? null
                      : () => _review((
                          surah: question.shown.surah,
                          ayah: question.asked,
                        )),
                ),
            ],
          ),
        ),
        if (missed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              'أُضيفت إلى «مواضع تحتاج مراجعة»، وتُزال إذا سمّعتها دون خطأ.',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
          ),
      ],
      [
        if (missed.isNotEmpty) ...[
          FilledButton.icon(
            style: tasmeePrimaryStyle,
            icon: const Icon(Icons.replay_rounded),
            label: Text(
              missed.length == 1 ? 'راجع موضع الخطأ' : 'راجع أول موضع',
            ),
            onPressed: () => _review(missed.first),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            style: tasmeeSecondaryStyle,
            onPressed: _start,
            child: const Text('اختبار جديد'),
          ),
        ] else
          FilledButton(
            style: tasmeePrimaryStyle,
            onPressed: _start,
            child: const Text('اختبار جديد'),
          ),
      ],
    );
  }
}

/// Any number of questions, by steps or typed.
class _CountStepper extends StatefulWidget {
  const _CountStepper({
    required this.value,
    required this.most,
    required this.place,
    required this.onChanged,
  });
  final int value, most;
  final String place;
  final ValueChanged<int> onChanged;
  @override
  State<_CountStepper> createState() => _CountStepperState();
}

class _CountStepperState extends State<_CountStepper> {
  late final _field = TextEditingController(text: '${widget.value}');
  late final _focus = FocusNode()..addListener(_settle);

  @override
  void didUpdateWidget(_CountStepper old) {
    super.didUpdateWidget(old);
    // What is being typed is left alone, unless it is out of the range.
    if (!_focus.hasFocus) _show();
  }

  @override
  void dispose() {
    _focus.dispose();
    _field.dispose();
    super.dispose();
  }

  void _show() {
    final text = '${widget.value}';
    if (_field.text != text) _field.text = text;
  }

  void _settle() {
    if (!_focus.hasFocus) {
      _show();
    } else {
      _field.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _field.text.length,
      );
    }
  }

  void _typed(String text) {
    final number = int.tryParse(text);
    if (number == null || number < 1) return;
    if (number > widget.most) {
      _field.value = TextEditingValue(
        text: '${widget.most}',
        selection: TextSelection.collapsed(offset: '${widget.most}'.length),
      );
    }
    widget.onChanged(number.clamp(1, widget.most));
  }

  void _step(int by) {
    _focus.unfocus();
    widget.onChanged((widget.value + by).clamp(1, widget.most));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget step(IconData icon, String tooltip, int by) => IconButton(
      tooltip: tooltip,
      onPressed: widget.value + by < 1 || widget.value + by > widget.most
          ? null
          : () => _step(by),
      icon: Icon(icon),
      style: IconButton.styleFrom(
        fixedSize: const Size(52, 48),
        foregroundColor: dark ? AppColors.softGold : AppColors.forestGreen,
        backgroundColor: AppColors.emerald.withValues(alpha: .14),
        disabledBackgroundColor: AppColors.emerald.withValues(alpha: .06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  step(Icons.remove_rounded, 'أقل', -1),
                  Expanded(
                    child: InkWell(
                      onTap: _focus.requestFocus,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 8,
                        children: [
                          IntrinsicWidth(
                            child: TextField(
                              key: const ValueKey('quiz_count_field'),
                              controller: _field,
                              focusNode: _focus,
                              onChanged: _typed,
                              onSubmitted: (_) => _focus.unfocus(),
                              onTapOutside: (_) => _focus.unfocus(),
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              textAlign: TextAlign.center,
                              inputFormatters: const [_WesternDigits()],
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 27,
                                fontWeight: FontWeight.w700,
                                color: dark
                                    ? AppColors.softGold
                                    : AppColors.forestGreen,
                              ),
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                              ),
                            ),
                          ),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ExcludeSemantics(
                                child: Text(
                                  switch (widget.value) {
                                    1 || 2 => 'سؤال',
                                    <= 10 => 'أسئلة',
                                    _ => 'سؤالًا',
                                  },
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  step(Icons.add_rounded, 'أكثر', 1),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'اضغط الرقم لكتابته · من 1 إلى ${widget.most} في ${widget.place}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

/// Digits only. An Arabic keyboard writes its own, shown as the app shows them.
class _WesternDigits extends TextInputFormatter {
  const _WesternDigits();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = StringBuffer();
    for (final rune in newValue.text.runes) {
      final digit = switch (rune) {
        >= 0x30 && <= 0x39 => rune - 0x30,
        >= 0x660 && <= 0x669 => rune - 0x660,
        >= 0x6f0 && <= 0x6f9 => rune - 0x6f0,
        _ => null,
      };
      if (digit != null && digits.length < 4) digits.write(digit);
    }
    final text = '$digits';
    return text == newValue.text
        ? newValue
        : TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
  }
}

/// A list of numbered places, opened at the one selected.
class _NumberSheet extends StatefulWidget {
  const _NumberSheet({
    required this.count,
    required this.selected,
    required this.label,
  });
  final int count, selected;
  final String Function(int number) label;
  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  static const _rowHeight = 58.0;
  late final _scroll = ScrollController(
    initialScrollOffset: (widget.selected - 3).clamp(0, 200) * _rowHeight,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .7,
      child: ListView.builder(
        controller: _scroll,
        itemExtent: _rowHeight,
        itemCount: widget.count,
        itemBuilder: (context, index) => ListTile(
          leading: StarNumberBadge(number: index + 1, size: 38),
          title: Text(
            widget.label(index + 1),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: index + 1 == widget.selected
              ? const Icon(Icons.check_rounded, color: AppColors.emerald)
              : null,
          onTap: () => Navigator.pop(context, index + 1),
        ),
      ),
    ),
  );
}

/// Any number of ajza at once. Nothing changes until the reader presses done.
class _JuzSheet extends StatefulWidget {
  const _JuzSheet({required this.selected});
  final Set<int> selected;
  @override
  State<_JuzSheet> createState() => _JuzSheetState();
}

class _JuzSheetState extends State<_JuzSheet> {
  static const _rowHeight = 58.0;
  late final _chosen = {...widget.selected};
  late final _scroll = ScrollController(
    initialScrollOffset:
        (widget.selected.reduce((a, b) => a < b ? a : b) - 3).clamp(0, 30) *
        _rowHeight,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = _chosen.length == 30;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'اختر جزءًا أو أكثر',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _chosen.clear();
                      if (!all) _chosen.addAll([for (var j = 1; j <= 30; j++) j]);
                    }),
                    child: Text(all ? 'إلغاء الكل' : 'تحديد الكل'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                itemExtent: _rowHeight,
                itemCount: 30,
                itemBuilder: (context, index) {
                  final juz = index + 1, chosen = _chosen.contains(juz);
                  return Semantics(
                    selected: chosen,
                    child: ListTile(
                      leading: StarNumberBadge(number: juz, size: 38),
                      title: Text('الجزء $juz'),
                      trailing: Icon(
                        chosen
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: chosen
                            ? AppColors.emerald
                            : Theme.of(context).dividerColor,
                      ),
                      onTap: () => setState(() =>
                          chosen ? _chosen.remove(juz) : _chosen.add(juz)),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: FilledButton(
                style: tasmeePrimaryStyle,
                onPressed: _chosen.isEmpty
                    ? null
                    : () => Navigator.pop(context, _chosen),
                child: Text(
                  _chosen.isEmpty ? 'اختر جزءًا' : 'تم · ${juzCountLabel(_chosen.length)}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AyahCard extends StatelessWidget {
  const _AyahCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title, subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = theme.dividerTheme.color ?? theme.dividerColor;
    return Semantics(
      button: true,
      selected: selected,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected ? AppColors.emerald : border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.emerald.withValues(alpha: .14),
                  ),
                  child: Icon(icon, color: AppColors.emerald, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(subtitle, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? AppColors.emerald : border,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
