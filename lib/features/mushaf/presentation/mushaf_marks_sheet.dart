import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/mushaf_catalog.dart';
import '../data/mushaf_marks.dart';
import 'mushaf_trial_index_sheet.dart';

enum MushafMarkAction { open, place, delete }

typedef MushafMarkChoice = ({MushafMarkAction action, MushafMark mark, MushafIndexTarget? place});

/// The four markers. Without [here] they can only be opened.
Future<MushafMarkChoice?> showMushafMarks(
  BuildContext context, {
  required SharedPreferences prefs,
  required MushafCatalog catalog,
  MushafIndexTarget? here,
}) => showModalBottomSheet<MushafMarkChoice>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
  builder: (_) => _MarksSheet(prefs: prefs, catalog: catalog, here: here),
);

class _MarksSheet extends StatefulWidget {
  const _MarksSheet({required this.prefs, required this.catalog, this.here});
  final SharedPreferences prefs;
  final MushafCatalog catalog;
  final MushafIndexTarget? here;
  @override
  State<_MarksSheet> createState() => _MarksSheetState();
}

class _MarksSheetState extends State<_MarksSheet> {
  late MushafIndexTarget? _here = widget.here;

  Future<void> _chooseVerse() async {
    final page = _here!.page;
    final ranges = widget.catalog.page(page)!.ranges;
    final verse = await showModalBottomSheet<MushafIndexTarget>(
      context: context, showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => SafeArea(child: ListView(shrinkWrap: true, children: [
        for (final range in ranges) ...[
          if (ranges.length > 1) ListTile(title: Text('سورة ${range.name}')),
          for (var n = range.firstVerse; n <= range.lastVerse; n++)
            ListTile(title: Text('الآية $n'), onTap: () => Navigator.pop(context,
                MushafIndexTarget(page, surah: range.surah, verse: n))),
        ],
      ])));
    if (verse != null && mounted) setState(() => _here = verse);
  }

  /// Stays over the sheet, which shows the new name and colour at once.
  Future<void> _customize(MushafMark mark) async {
    final delete = await showDialog<bool>(context: context, builder: (_) => _MarkDialog(
        mark: mark, prefs: widget.prefs,
        canDelete: widget.here != null && mark.read(widget.prefs, widget.catalog) != null));
    if (!mounted || delete == null) return;
    delete ? _close(MushafMarkAction.delete, mark, null) : setState(() {});
  }

  void _close(MushafMarkAction action, MushafMark mark, MushafIndexTarget? place) =>
      Navigator.pop(context, (action: action, mark: mark, place: place));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final here = _here;
    return SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('فواصل المصحف', textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(fontFamily: 'Amiri', fontSize: 25)),
        Text('اضغط الفاصل لتنتقل إلى موضعه', textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
        for (final mark in MushafMark.values) _row(theme, mark),
        if (here != null) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            Expanded(child: Text('موضعك الآن: ${describeMushafPlace(widget.catalog, here)}',
                style: theme.textTheme.bodyMedium)),
            TextButton(onPressed: _chooseVerse, child: const Text('اختر آية')),
          ]),
        ),
      ]),
    ));
  }

  Widget _row(ThemeData theme, MushafMark mark) {
    final place = mark.read(widget.prefs, widget.catalog);
    final here = _here;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: theme.dividerColor)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('mushaf-mark-${mark.name}'),
          onTap: place == null ? null : () => _close(MushafMarkAction.open, mark, place),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
            child: Row(children: [
              Icon(place == null ? Icons.bookmark_border : Icons.bookmark, color: mark.color(widget.prefs), size: 32),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(mark.label(widget.prefs), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(place == null ? 'لم يوضع بعد' : describeMushafPlace(widget.catalog, place),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
              ])),
              if (here != null) TextButton(
                key: ValueKey('mushaf-mark-place-${mark.name}'),
                onPressed: () => _close(MushafMarkAction.place, mark, here),
                child: Text(place == null ? 'ضعه هنا' : 'انقله هنا')),
              IconButton(
                key: ValueKey('mushaf-mark-edit-${mark.name}'),
                tooltip: 'تخصيص الفاصل', iconSize: 22, color: theme.hintColor,
                onPressed: () => _customize(mark),
                icon: const Icon(Icons.edit_outlined)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The name and the colour of one marker. Pops false once they are saved, and
/// true when the marker is to be taken off its page.
class _MarkDialog extends StatefulWidget {
  const _MarkDialog({required this.mark, required this.prefs, required this.canDelete});
  final MushafMark mark;
  final SharedPreferences prefs;
  final bool canDelete;
  @override
  State<_MarkDialog> createState() => _MarkDialogState();
}

class _MarkDialogState extends State<_MarkDialog> {
  late final _name = TextEditingController(text: widget.mark.label(widget.prefs));
  late int _color = widget.mark.colorIndex(widget.prefs);
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await widget.mark.customize(widget.prefs, label: _name.text, color: _color);
      if (mounted) Navigator.pop(context, false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      title: Row(children: [
        Icon(Icons.bookmark, color: mushafMarkColors[_color].$1, size: 30),
        const SizedBox(width: 10),
        const Expanded(child: Text('تخصيص الفاصل')),
      ]),
      content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The keyboard waits until the name is tapped.
        TextField(
          controller: _name, maxLength: MushafMark.nameLength,
          decoration: InputDecoration(labelText: 'الاسم', hintText: widget.mark.ownLabel,
              errorText: _failed ? 'تعذر الحفظ، حاول مرة أخرى.' : null),
          onSubmitted: (_) => _save()),
        const SizedBox(height: 4),
        Text('اللون', style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
        const SizedBox(height: 4),
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          for (final (index, (color, name)) in mushafMarkColors.indexed) Semantics(
            selected: index == _color, button: true, label: name,
            child: InkResponse(
              key: ValueKey('mushaf-mark-color-$index'),
              radius: 24,
              onTap: () => setState(() => _color = index),
              child: SizedBox.square(dimension: 44, child: Center(child: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: index == _color
                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 22) : null))))),
        ]),
        if (widget.canDelete) TextButton.icon(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
          icon: const Icon(Icons.bookmark_remove_outlined, size: 20),
          label: const Text('إزالة الفاصل من موضعه')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ]);
  }
}
