import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/recitations_provider.dart';
import '../../widgets/app_design_widgets.dart';
import 'tasmee_quran.dart';

class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen({super.key});

  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

class _TasmeeScreenState extends State<TasmeeScreen>
    with WidgetsBindingObserver {
  late final PlayerProvider _player;
  late final Future<TasmeeQuran> _quran = _loadQuran();
  Tilawa? _engine;
  TilawaSession? _session;
  Microphone? _microphone;
  StreamSubscription<TilawaEvent>? _events;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _routeChanges;
  Future<void>? _starting, _stopping;
  SurahModel? _surah;
  TasmeeProgress? _progress;
  LoadProgress? _download;
  String? _error;
  int _first = 1, _last = 1, _generation = 0;
  bool _assist = false, _vibrate = false, _ownsAudio = false;
  bool _finished = false,
      _left = false,
      _listening = false,
      _openingAudio = false;
  DateTime? _startedAt;

  bool get _busy => _starting != null || _stopping != null || _openingAudio;

  static Future<TasmeeQuran> _loadQuran() async {
    final source = await rootBundle.load('assets/data/quran-uthmani.txt');
    final index = await rootBundle.loadString(
      'assets/data/tasmee-word-index.json',
    );
    return TasmeeQuran(
      source.buffer.asUint8List(source.offsetInBytes, source.lengthInBytes),
      index,
    );
  }

  @override
  void initState() {
    super.initState();
    _player = context.read<PlayerProvider>();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // An iOS permission prompt temporarily makes the app inactive.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_finish());
    }
  }

  void _update(VoidCallback change) {
    change();
    if (mounted && !_left) setState(() {});
  }

  Future<void> _pickSurah(TasmeeQuran quran) async {
    final recitations =
        context
            .read<RecitationsProvider>()
            .surahs
            .where((s) => quran.verseCount(s.number) > 0)
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number));
    final selected = await showModalBottomSheet<SurahModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SurahPicker(recitations),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _surah = selected;
      _first = 1;
      _last = quran.verseCount(selected.number);
      _progress = null;
      _finished = false;
      _error = null;
    });
  }

  void _start(TasmeeQuran quran) {
    if (_busy || _listening || _surah == null) return;
    final generation = ++_generation;
    final passage = Passage(
      surah: _surah!.number,
      fromAyah: _first,
      toAyah: _last,
    );
    _update(() {
      _progress = TasmeeProgress(quran, passage);
      _error = null;
      _finished = false;
      _download = null;
      _starting = _startSession(passage, generation);
    });
  }

  Future<void> _startSession(Passage passage, int generation) async {
    bool active() => generation == _generation && !_left;
    try {
      final engine = _engine ??= await Tilawa.create(
        TilawaOptions(
          models: 'v3',
          tier: TilawaTier.lite,
          telemetry: false,
          onProgress: (progress) {
            if (active()) _update(() => _download = progress);
          },
        ),
      );
      if (!active()) return;
      if (engine.capabilities.referenceVersion != TasmeeQuran.reference ||
          engine.model.sha256 !=
              '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a') {
        await engine.dispose();
        _engine = null;
        throw const FormatException('Unexpected Tilawa model or reference');
      }
      final audio = await AudioSession.instance;
      if (!active()) return;
      _ownsAudio = true;
      await _player.beginTasmeeAudio(_finish);
      if (!active()) return;
      _interruptions = audio.interruptionEventStream.listen((event) {
        if (event.begin) unawaited(_finish());
      });
      _routeChanges = audio.becomingNoisyEventStream.listen(
        (_) => unawaited(_finish()),
      );
      _session = await engine.startMemorization(
        passage,
        policy: const SessionPolicy(
          confirm: Confirm.nextWord,
          minConfidence: .8,
          countSelfCorrections: false,
        ),
      );
      if (!active()) return;
      _events = _session!.events.listen(
        (event) {
          if (active()) _apply(event);
        },
        onError: (Object error) {
          if (active()) {
            _update(() => _error = 'توقّف التسميع. يمكنك البدء من جديد.');
            unawaited(_finish());
          }
        },
      );
      _microphone = await _session!.listen();
      if (!active()) return;
      _update(() {
        _startedAt = DateTime.now();
        _listening = true;
      });
    } catch (error) {
      if (active()) {
        _update(
          () => _error =
              error is TilawaException && error.name == 'MicrophoneError'
              ? 'تعذر استخدام الميكروفون. تحقّق من إذن الميكروفون في الإعدادات.'
              : _engine == null
              ? 'تعذر تجهيز نموذج التسميع. تحقّق من الاتصال ثم أعد المحاولة.'
              : 'تعذر بدء التسميع. حاول مرة أخرى.',
        );
      }
    } finally {
      try {
        if (!_listening) await _releaseAudio();
      } catch (_) {
        _update(() => _error ??= 'تعذر إنهاء استخدام الميكروفون.');
      } finally {
        _update(() => _starting = null);
      }
    }
  }

  void _apply(TilawaEvent event) {
    _update(() {
      if (_progress?.apply(event) == true &&
          _vibrate &&
          !_left &&
          _stopping == null) {
        unawaited(HapticFeedback.mediumImpact());
      }
    });
  }

  Future<void> _finish() {
    if (_stopping case final pending?) return pending;
    if (_starting == null && !_listening && !_ownsAudio) return Future.value();
    _generation++;
    final stopped = _stopSession(_starting);
    _update(() => _stopping = stopped);
    return stopped;
  }

  Future<void> _stopSession(Future<void>? starting) async {
    try {
      await starting;
      await _releaseAudio();
      final progress = _progress;
      final started = _startedAt;
      if (progress != null && started != null) {
        await _save(progress, started);
        _update(() => _finished = true);
      }
    } catch (_) {
      _update(() => _error = 'تعذر حفظ نتيجة الجلسة.');
    } finally {
      _update(() {
        _startedAt = null;
        _listening = false;
        _stopping = null;
      });
    }
  }

  Future<void> _releaseAudio() async {
    await _interruptions?.cancel();
    _interruptions = null;
    await _routeChanges?.cancel();
    _routeChanges = null;
    final mic = _microphone;
    final session = _session;
    _microphone = null;
    _session = null;
    try {
      if (mic != null) {
        for (final event in await mic.stop()) {
          _apply(event);
        }
      }
    } catch (_) {
      _update(() => _error ??= 'انقطع الميكروفون أثناء الجلسة.');
    } finally {
      try {
        await session?.dispose();
      } finally {
        unawaited(_events?.cancel());
        _events = null;
        if (_ownsAudio) {
          _ownsAudio = false;
          try {
            await (await AudioSession.instance).configure(
              AudioSessionConfiguration.music(),
            );
          } finally {
            _player.endTasmeeAudio();
          }
        }
      }
    }
  }

  Future<void> _save(TasmeeProgress progress, DateTime started) async {
    final prefs = await SharedPreferences.getInstance();
    const key = 'tasmee_sessions_v1';
    final history = prefs.getStringList(key) ?? [];
    final end = DateTime.now();
    final passage = progress.passage;
    final entry = jsonEncode({
      'date': started.toIso8601String(),
      'seconds': end.difference(started).inSeconds,
      'surah': passage.surah,
      'first': passage.fromAyah,
      'last': passage.toAyah,
      'revealed': progress.revealed.length,
      'errors': [
        for (final mistake in progress.errors.values.toSet())
          {'ayah': mistake.ayah, 'token': mistake.token, 'kind': mistake.kind},
      ],
    });
    if (!await prefs.setStringList(key, [entry, ...history.take(99)])) {
      throw StateError('Could not save Tasmee session');
    }
  }

  Future<void> _listen() async {
    final surah = _surah;
    if (surah == null || !surah.available) return;
    _update(() => _openingAudio = true);
    try {
      await _finish();
      if (!mounted || _left) return;
      await _player.prepareSurah(surah, autoplay: true);
      if (_player.error != null && mounted)
        _update(() => _error = _player.error);
    } finally {
      _update(() => _openingAudio = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _left = true;
    unawaited(
      _finish().whenComplete(() async {
        try {
          await _engine?.dispose();
        } on PlatformException {
          /* Engine already released. */
        }
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('تسميع'),
      actions: [
        IconButton(
          icon: const Icon(Icons.history),
          tooltip: 'جلسات التسميع',
          onPressed: _busy
              ? null
              : () async {
                  await _finish();
                  if (context.mounted)
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const _TasmeeHistory(),
                      ),
                    );
                },
        ),
      ],
    ),
    body: FutureBuilder<TasmeeQuran>(
      future: _quran,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Center(child: Text('تعذر قراءة فهرس القرآن للتسميع.'));
        final quran = snapshot.data;
        if (quran == null)
          return const Center(child: CircularProgressIndicator());
        final enabled = !_busy && !_listening;
        final surah = _surah;
        final controls = <Widget>[
          Card(
            child: ListTile(
              leading: const TintedIconTile(
                icon: Icons.mic_none_rounded,
                color: AppColors.emerald,
                size: 40,
              ),
              title: Text(surah?.displayName ?? 'اختر السورة'),
              subtitle: const Text('تسميع القرآن على جهازك'),
              onTap: enabled ? () => _pickSurah(quran) : null,
            ),
          ),
          if (surah != null) ...[
            if (enabled)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppFilterChip(
                    label: 'السورة كاملة',
                    selected:
                        _first == 1 && _last == quran.verseCount(surah.number),
                    onSelected: () => _range(1, quran.verseCount(surah.number)),
                  ),
                  AppFilterChip(
                    label: 'نطاق الآيات',
                    selected:
                        _first != 1 || _last != quran.verseCount(surah.number),
                    onSelected: () =>
                        _pickRange(quran.verseCount(surah.number)),
                  ),
                ],
              ),
            ListTile(title: Text('الآيات $_first إلى $_last')),
            SwitchListTile(
              title: const Text('إظهار الآيات للمساعدة'),
              value: _assist,
              onChanged: (value) => setState(() => _assist = value),
            ),
            SwitchListTile(
              title: const Text('اهتزاز عند الخطأ المؤكد'),
              value: _vibrate,
              onChanged: (value) => setState(() => _vibrate = value),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: Icon(_listening ? Icons.stop : Icons.mic_none_rounded),
                  label: Text(_listening ? 'إنهاء التسميع' : 'ابدأ التسميع'),
                  onPressed: _busy
                      ? null
                      : _listening
                      ? _finish
                      : () => _start(quran),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.headphones),
                  label: const Text('استماع'),
                  onPressed: surah.available && !_busy ? _listen : null,
                ),
              ],
            ),
            if (_starting != null) ...[
              const SizedBox(height: 12),
              Text(
                _engine != null
                    ? 'جارٍ بدء التسميع…'
                    : switch (_download?.stage) {
                        'reference' => 'جارٍ تنزيل فهرس المحرك…',
                        'warmup' => 'جارٍ تجهيز النموذج…',
                        _ => 'جارٍ تجهيز نموذج التسميع…',
                      },
              ),
              LinearProgressIndicator(
                value: _download?.total == null || _download!.total == 0
                    ? null
                    : _download!.fraction.clamp(0.0, 1.0),
              ),
              TextButton(
                onPressed: _stopping == null ? _finish : null,
                child: const Text('إلغاء البدء'),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_finished)
              ListTile(
                title: const Text('نتيجة التسميع'),
                subtitle: Text(
                  'الكلمات المتابَعة: ${_progress?.revealed.length ?? 0} · مواضع المراجعة: ${_progress?.errors.values.toSet().length ?? 0}',
                ),
              ),
          ],
        ];
        final ayahs = surah == null ? const <int>[] : _visibleAyahs;
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: controls.length + ayahs.length,
          itemBuilder: (context, index) {
            if (index < controls.length) return controls[index];
            final number = ayahs[index - controls.length];
            return _verse(quran.verse(surah!.number, number), number);
          },
        );
      },
    ),
  );

  List<int> get _visibleAyahs {
    if (_assist) return [for (var ayah = _first; ayah <= _last; ayah++) ayah];
    final progress = _progress;
    if (progress == null) return const [];
    return {
      ...progress.revealed.map((word) => word.ayah),
      ...progress.errors.values.map((word) => word.ayah),
    }.toList()..sort();
  }

  Widget _verse(TasmeeVerse verse, int ayah) {
    final errors =
        _progress?.errors.values
            .where((value) => value.ayah == ayah)
            .toList() ??
        [];
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    if (_assist && errors.isEmpty) {
      spans.add(TextSpan(text: verse.text));
    } else {
      var end = 0;
      for (final (index, token) in verse.tokens.indexed) {
        final error = errors.any((word) => word.token == index);
        final visible =
            _assist ||
            error ||
            _progress?.revealed.contains((ayah: ayah, token: index)) == true;
        if (_assist && token.start > end)
          spans.add(TextSpan(text: verse.text.substring(end, token.start)));
        if (visible) {
          spans.add(
            TextSpan(
              text: token.group(0),
              style: error
                  ? TextStyle(
                      backgroundColor: scheme.errorContainer,
                      color: scheme.onErrorContainer,
                    )
                  : null,
            ),
          );
          if (!_assist) spans.add(const TextSpan(text: ' '));
        } else {
          spans.add(const TextSpan(text: '••• '));
        }
        end = token.end;
      }
      if (_assist && end < verse.text.length)
        spans.add(TextSpan(text: verse.text.substring(end)));
    }
    return Card(
      child: ListTile(
        leading: StarNumberBadge(number: ayah, size: 34),
        title: Text.rich(
          TextSpan(children: spans),
          style: const TextStyle(
            fontFamily: 'Amiri',
            fontSize: 25,
            height: 1.7,
          ),
        ),
        subtitle: errors.isEmpty
            ? null
            : Text(
                errors
                    .map((error) => _mistakeLabel(error.kind))
                    .toSet()
                    .join(' · '),
              ),
      ),
    );
  }

  void _range(int first, int last) => setState(() {
    _first = first;
    _last = last;
    _progress = null;
    _finished = false;
  });

  Future<void> _pickRange(int count) async {
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _RangeDialog(_first, _last, count),
    );
    if (mounted && result != null) _range(result.$1, result.$2);
  }
}

String _mistakeLabel(String kind) => switch (kind) {
  'wrong_word' => 'كلمة تحتاج مراجعة',
  'omitted_word' => 'كلمة ناقصة',
  'added_word' => 'كلمة زائدة',
  _ => 'موضع متجاوز',
};

class _RangeDialog extends StatefulWidget {
  const _RangeDialog(this.first, this.last, this.count);
  final int first, last, count;
  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  late int _first = widget.first;
  late int _last = widget.last;
  bool _invalid = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('نطاق الآيات'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: '$_first',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'من الآية'),
          onChanged: (value) => _first = int.tryParse(_digits(value)) ?? 0,
        ),
        TextFormField(
          initialValue: '$_last',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'إلى الآية'),
          onChanged: (value) => _last = int.tryParse(_digits(value)) ?? 0,
        ),
        if (_invalid) Text('اختر نطاقًا صحيحًا بين 1 و${widget.count}.'),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (_first < 1 || _last < _first || _last > widget.count) {
            setState(() => _invalid = true);
            return;
          }
          Navigator.pop(context, (_first, _last));
        },
        child: const Text('اعتماد'),
      ),
    ],
  );
}

String _digits(String input) =>
    input.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return (code >= 0x6f0 ? code - 0x6f0 : code - 0x660).toString();
    });

class _SurahPicker extends StatefulWidget {
  const _SurahPicker(this.surahs);
  final List<SurahModel> surahs;
  @override
  State<_SurahPicker> createState() => _SurahPickerState();
}

class _SurahPickerState extends State<_SurahPicker> {
  String _query = '';
  String _normalize(String text) => _digits(
    text,
  ).trim().replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll(RegExp('[ً-ْٰ]'), '');

  @override
  Widget build(BuildContext context) {
    final query = _normalize(_query);
    final rows = widget.surahs
        .where(
          (surah) =>
              _normalize('سورة ${surah.displayName}').contains(query) ||
              '${surah.number}' == query,
        )
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        24,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: 'ابحث باسم السورة أو رقمها',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                return ListTile(
                  leading: StarNumberBadge(number: row.number, size: 38),
                  title: Text(row.displayName),
                  onTap: () => Navigator.pop(context, row),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TasmeeHistory extends StatelessWidget {
  const _TasmeeHistory();

  @override
  Widget build(BuildContext context) {
    final surahs = {
      for (final s in context.read<RecitationsProvider>().surahs)
        s.number: s.displayName,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('جلسات التسميع')),
      body: FutureBuilder<SharedPreferences>(
        future: SharedPreferences.getInstance(),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(child: Text('تعذر قراءة الجلسات.'));
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final entries =
              snapshot.data!.getStringList('tasmee_sessions_v1') ?? [];
          if (entries.isEmpty)
            return const Center(child: Text('لا توجد جلسات محفوظة.'));
          return ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final session =
                  jsonDecode(entries[index]) as Map<String, dynamic>;
              final errors = session['errors'] as List;
              final date = DateTime.parse(session['date'] as String).toLocal();
              final dateLabel = MaterialLocalizations.of(
                context,
              ).formatMediumDate(date);
              return ExpansionTile(
                title: Text(
                  surahs[session['surah']] ?? 'سورة ${session['surah']}',
                ),
                subtitle: Text(
                  '$dateLabel · الآيات ${session['first']}–${session['last']} · ${errors.length} للمراجعة',
                ),
                children: [
                  for (final error in errors)
                    ListTile(
                      title: Text(
                        'الآية ${error['ayah']} · الموضع ${(error['token'] as int) + 1} · ${_mistakeLabel(error['kind'] as String)}',
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
