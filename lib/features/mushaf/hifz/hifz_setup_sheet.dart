import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/hifz_repeat.dart';
import '../../tasmee/tasmee_widgets.dart';
import '../data/mushaf_catalog.dart';

const _eachKey = 'hifz_repeat_each', _roundsKey = 'hifz_repeat_rounds', _pauseKey = 'hifz_repeat_pause';
const _eachChoices = [1, 2, 3, 5, 10];
const _roundChoices = [1, 3, 5, 10, HifzPlan.endless];

/// Chooses the ayahs and how often they are heard. The repetition choices are
/// remembered; the range starts at [verse], or where [current] already is.
/// With [listen] the range may end in a later surah, and is heard as it is.
Future<HifzPlan?> showHifzSetup(
  BuildContext context, {
  required MushafCatalog catalog,
  required SharedPreferences prefs,
  required int surah,
  required int verse,
  HifzPlan? current,
  bool listen = false,
}) => showModalBottomSheet<HifzPlan>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
  builder: (_) => _HifzSetup(catalog: catalog, prefs: prefs, surah: surah, verse: verse, current: current, listen: listen),
);

class _HifzSetup extends StatefulWidget {
  const _HifzSetup({required this.catalog, required this.prefs, required this.surah,
    required this.verse, required this.listen, this.current});
  final MushafCatalog catalog;
  final SharedPreferences prefs;
  final int surah, verse;
  final HifzPlan? current;
  final bool listen;
  @override
  State<_HifzSetup> createState() => _HifzSetupState();
}

class _HifzSetupState extends State<_HifzSetup> {
  /// Name and number of ayahs of every surah.
  late final Map<int, (String, int)> _surahs = {
    for (final page in widget.catalog.pages)
      for (final range in page.ranges) range.surah: (range.name, range.lastVerse),
  };
  late int _surah = widget.current?.surah ?? widget.surah;
  late int _first = widget.current?.first ?? widget.verse;
  late int _lastSurah = widget.current?.lastSurah ?? _surah;
  late int _last = widget.current?.last ??
      (widget.listen ? _countOf(_lastSurah) : (_first + 4).clamp(_first, _countOf(_surah)));
  late int _each = _remembered(_eachKey, _eachChoices, 3);
  late int _rounds = widget.listen
      ? widget.current?.rounds ?? 1
      : _remembered(_roundsKey, _roundChoices, HifzPlan.endless);
  late HifzPause _pause = HifzPause.values.firstWhere(
      (value) => value.name == widget.prefs.getString(_pauseKey), orElse: () => HifzPause.ayah);

  int _countOf(int surah) => _surahs[surah]!.$2;

  int _remembered(String key, List<int> choices, int otherwise) {
    final saved = widget.prefs.getInt(key);
    return choices.contains(saved) ? saved! : otherwise;
  }

  void _setFirst(int value) => setState(() {
    _first = value;
    if (_lastSurah == _surah && _last < _first) _last = _first;
  });

  void _setLast(int value) => setState(() {
    _last = value;
    if (_lastSurah == _surah && _first > _last) _first = _last;
  });

  Future<void> _chooseSurah({bool end = false}) async {
    final now = end ? _lastSurah : _surah;
    final chosen = await showModalBottomSheet<int>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => FractionallySizedBox(heightFactor: .75, child: ListView(children: [
        for (final MapEntry(:key, :value) in _surahs.entries)
          if (!end || key >= _surah) ListTile(selected: key == now, title: Text('سورة ${value.$1}'),
              subtitle: Text('عدد الآيات: ${value.$2}'), onTap: () => Navigator.pop(context, key)),
      ])));
    if (chosen == null || chosen == now || !mounted) return;
    setState(() {
      if (end) {
        _lastSurah = chosen;
        _last = _countOf(chosen);
        if (chosen == _surah && _first > _last) _first = _last;
        return;
      }
      _surah = chosen;
      _first = 1;
      if (!widget.listen) {
        _lastSurah = chosen;
        _last = 5.clamp(1, _countOf(chosen));
      } else if (_lastSurah < chosen) {
        _lastSurah = chosen;
        _last = _countOf(chosen);
      }
    });
  }

  Future<void> _typeAyah(String label, int current, int count, ValueChanged<int> apply) async {
    final value = await showDialog<int>(context: context,
        builder: (_) => _AyahDialog(label: label, current: current, count: count));
    if (value != null && mounted) apply(value);
  }

  void _start() {
    if (widget.listen) {
      return Navigator.pop(context, HifzPlan.range(surah: _surah, first: _first, lastSurah: _lastSurah,
          last: _last, rounds: _rounds,
          names: {for (var n = _surah; n <= _lastSurah; n++) n: _surahs[n]!.$1}));
    }
    // Remembering the choice must not delay the recitation.
    widget.prefs.setInt(_eachKey, _each);
    widget.prefs.setInt(_roundsKey, _rounds);
    widget.prefs.setString(_pauseKey, _pause.name);
    Navigator.pop(context, HifzPlan(surah: _surah, name: _surahs[_surah]!.$1,
        first: _first, last: _last, each: _each, rounds: _rounds, pause: _pause));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.dividerColor));
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(text, style: theme.textTheme.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w700)));
    Widget choices<T>(String name, List<T> values, T selected, String Function(T) label, ValueChanged<T> choose) =>
        Wrap(spacing: 7, children: [
          for (final value in values) ChoiceChip(
            key: ValueKey('hifz-$name-${value is Enum ? value.name : value}'),
            label: Text(label(value)),
            selected: value == selected,
            showCheckmark: false,
            onSelected: (_) => setState(() => choose(value)),
            selectedColor: AppColors.forestGreen,
            backgroundColor: theme.colorScheme.surface,
            side: BorderSide(color: value == selected ? AppColors.forestGreen : theme.dividerColor),
            shape: const StadiumBorder(),
            labelStyle: TextStyle(fontFamily: 'Tajawal', fontSize: 14.5, fontWeight: FontWeight.w700,
                color: value == selected ? AppColors.softGold : theme.colorScheme.onSurface.withValues(alpha: .7)),
          ),
        ]);
    Widget stepper(String name, String label, int surah, int value, ValueChanged<int> apply) => Expanded(child: Material(
      color: theme.colorScheme.surface, shape: shape, clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.only(top: 8, bottom: 2), child: Column(children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
        Row(children: [
          IconButton(key: ValueKey('hifz-$name-less'), tooltip: 'أقل', color: AppColors.emerald,
              onPressed: value > 1 ? () => apply(value - 1) : null, icon: const Icon(Icons.remove_rounded)),
          Expanded(child: InkWell(
            key: ValueKey('hifz-$name'),
            onTap: () => _typeAyah(label, value, _countOf(surah), apply),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: FittedBox(fit: BoxFit.scaleDown,
                child: Text('$value', style: theme.textTheme.titleLarge?.copyWith(fontSize: 25, fontWeight: FontWeight.w700)))))),
          IconButton(key: ValueKey('hifz-$name-more'), tooltip: 'أكثر', color: AppColors.emerald,
              onPressed: value < _countOf(surah) ? () => apply(value + 1) : null, icon: const Icon(Icons.add_rounded)),
        ]),
      ]))));
    Widget surahTile(String name, int surah, VoidCallback onTap) => Material(
      color: theme.colorScheme.surface, shape: shape, clipBehavior: Clip.antiAlias, child: ListTile(
        key: ValueKey('hifz-$name'),
        title: Text('سورة ${_surahs[surah]!.$1}', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.expand_more), onTap: onTap));
    // The surah and its ayah side by side, for each end of the range.
    Widget edge(String name, int surah, VoidCallback onSurah, int ayah, ValueChanged<int> apply) =>
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Material(color: theme.colorScheme.surface, shape: shape, clipBehavior: Clip.antiAlias,
            child: InkWell(key: ValueKey('hifz-$name-surah'), onTap: onSurah, child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
              child: Row(children: [
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart,
                    child: Text(_surahs[surah]!.$1, style: theme.textTheme.titleMedium?.copyWith(
                        fontFamily: 'Amiri', fontSize: 21, fontWeight: FontWeight.w700)))),
                const Icon(Icons.expand_more),
              ]))))),
          const SizedBox(width: 10),
          stepper(name, 'الآية', surah, ayah, apply),
        ]));
    return SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.listen ? 'استمع لنطاق' : 'كرّر للحفظ', textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontFamily: 'Amiri', fontSize: 25)),
          const SizedBox(height: 10),
          if (widget.listen) ...[
            Text('يبدأ من أي آية وينتهي عند أي آية، ولو في سورة أخرى', textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
            heading('من'),
            edge('first', _surah, _chooseSurah, _first, _setFirst),
            heading('إلى'),
            edge('last', _lastSurah, () => _chooseSurah(end: true), _last, _setLast),
          ] else ...[
            surahTile('surah', _surah, _chooseSurah),
            const SizedBox(height: 10),
            Row(children: [
              stepper('first', 'من الآية', _surah, _first, _setFirst),
              const SizedBox(width: 10),
              stepper('last', 'إلى الآية', _surah, _last, _setLast),
            ]),
            heading('كرّر كل آية'),
            choices('each', _eachChoices, _each, (n) => n == 1 ? 'مرة' : '$n', (n) => _each = n),
          ],
          heading('كرّر المقطع كامل'),
          choices('rounds', _roundChoices, _rounds,
              (n) => n == HifzPlan.endless ? 'بلا توقف' : n == 1 ? 'مرة' : '$n', (n) => _rounds = n),
          if (!widget.listen) ...[
            heading('سكتة بعد كل آية لتردّدها'),
            choices('pause', HifzPause.values, _pause, (value) => value.label, (value) => _pause = value),
          ],
        ]),
      )),
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 16), child: FilledButton.icon(
        style: tasmeePrimaryStyle, onPressed: _start,
        icon: const Icon(Icons.play_arrow_rounded), label: Text(widget.listen ? 'استمع' : 'ابدأ'))),
    ]));
  }
}

class _AyahDialog extends StatefulWidget {
  const _AyahDialog({required this.label, required this.current, required this.count});
  final String label;
  final int current, count;
  @override
  State<_AyahDialog> createState() => _AyahDialogState();
}

class _AyahDialogState extends State<_AyahDialog> {
  int? _value;
  bool get _valid => _value != null && _value! >= 1 && _value! <= widget.count;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.label),
    content: TextField(autofocus: true, keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: 'رقم الآية (1–${widget.count})', hintText: '${widget.current}'),
      onChanged: (text) => setState(() => _value = int.tryParse(normalizeMushafSearch(text)))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _valid ? () => Navigator.pop(context, _value) : null, child: const Text('تم')),
    ]);
}
