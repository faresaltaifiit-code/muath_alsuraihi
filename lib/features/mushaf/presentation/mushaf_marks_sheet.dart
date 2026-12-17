import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/mushaf_catalog.dart';
import '../data/mushaf_marks.dart';
import 'mushaf_trial_index_sheet.dart';

enum MushafMarkAction { open, place, delete, rename }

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

/// Returns the trimmed name, or null when the dialog is dismissed.
Future<String?> askMushafMarkName(BuildContext context, String current) =>
    showDialog<String>(context: context, builder: (_) => _NameDialog(current));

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
              Icon(place == null ? Icons.bookmark_border : Icons.bookmark, color: mark.color, size: 32),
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
              if (here != null && (place != null || mark == MushafMark.custom))
                PopupMenuButton<MushafMarkAction>(
                  key: ValueKey('mushaf-mark-more-${mark.name}'),
                  tooltip: 'خيارات الفاصل',
                  onSelected: (action) => _close(action, mark, place),
                  itemBuilder: (_) => [
                    if (mark == MushafMark.custom) const PopupMenuItem(
                        value: MushafMarkAction.rename, child: Text('تغيير الاسم')),
                    if (place != null) const PopupMenuItem(
                        value: MushafMarkAction.delete, child: Text('حذف الفاصل')),
                  ])
              else const SizedBox(width: 10, height: 48),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.current);
  final String current;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('اسم الفاصل'),
    content: TextField(
      controller: _name, autofocus: true, maxLength: MushafMark.customNameLength,
      decoration: const InputDecoration(hintText: 'مثل: ورد الفجر'),
      onSubmitted: (value) => Navigator.pop(context, value.trim())),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () => Navigator.pop(context, _name.text.trim()), child: const Text('حفظ')),
    ]);
}
