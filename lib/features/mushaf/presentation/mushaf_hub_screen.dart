import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_full_catalog.dart';
import '../data/mushaf_appearance.dart';
import 'mushaf_appearance_picker.dart';
import 'mushaf_download_card.dart';
import '../data/mushaf_download_controller.dart';
import '../data/mushaf_remote_store.dart';
import 'mushaf_trial_index_sheet.dart';
import '../data/mushaf_reading_position.dart';


/// Restores a bookmark without guessing an ambiguous verse.
/// Invalid verse metadata falls back to its saved page.
MushafIndexTarget? resolveMushafBookmarkTarget({
  required int? page,
  required int? surah,
  required int? verse,
}) {
  if (page == null) return null;

  final entry = fullMushafCatalog.page(page);
  if (entry == null) return null;

  if (verse == null) {
    return MushafIndexTarget(page);
  }

  final matches = entry.ranges.where(
    (range) =>
        (surah == null || range.surah == surah) &&
        verse >= range.firstVerse &&
        verse <= range.lastVerse,
  ).toList();

  if (matches.length != 1) {
    return MushafIndexTarget(page);
  }

  return MushafIndexTarget(
    page,
    surah: matches.single.surah,
    verse: verse,
  );
}

class MushafHubScreen extends StatelessWidget {
  const MushafHubScreen({super.key, required this.onResume,
    required this.onOpenPage, required this.onOpenKhatma,
    this.onOpenTarget});
  final ValueChanged<MushafIndexTarget>? onOpenTarget;
  final VoidCallback onResume;
  final ValueChanged<int> onOpenPage;
  final VoidCallback onOpenKhatma;

  Future<void> _index(BuildContext context) async {
    final target = await showMushafIndex(
      context, catalog: fullMushafCatalog,
    );

    if (!context.mounted || target == null) return;

    if (onOpenTarget != null) {
      onOpenTarget!(target);
    } else {
      onOpenPage(target.page);
    }
  }

  Future<void> _choose(BuildContext context, bool bySurah) async {
    final items = <int, (String, int)>{};
    for (final page in fullMushafCatalog.pages) {
      if (bySurah) {
        for (final range in page.ranges) {
          items.putIfAbsent(range.surah, () => ('سورة ${range.name}', page.page));
        }
      }
    }
    if (!bySurah) {
      for (final entry in fullMushafCatalog.juzStartPages.entries) {
        items[entry.key] = ('الجزء ${entry.key}', entry.value);
      }
    }
    final selected = await showModalBottomSheet<int>(context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true, builder: (context) => SafeArea(child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .72,
      child: Column(children: [
        Text(bySurah ? 'فهرس السور' : 'فهرس الأجزاء', style: Theme.of(context).textTheme.titleLarge),
        Expanded(child: ListView.builder(itemCount: items.length, itemBuilder: (context, i) {
          final item = items.values.elementAt(i);
          return ListTile(title: Text(item.$1), subtitle: Text('صفحة ${item.$2}'),
            dense: true,
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
              foregroundColor: Theme.of(context).colorScheme.primary,
              child: Text('${i + 1}')),
            onTap: () => Navigator.pop(context, item.$2));
        })),
      ]))));
    if (context.mounted && selected != null) onOpenPage(selected);
  }

  Future<void> _page(BuildContext context) async {
    final selected = await showDialog<int>(context: context, builder: (_) => const _PageDialog());
    if (context.mounted && selected != null) onOpenPage(selected);
  }

  Future<void> _appearance(BuildContext context) async {
    final prefs = MushafAppearancePreferences();
    final selected = await prefs.read();
    if (!context.mounted) return;
    final next = await showMushafAppearancePicker(context, selected);
    if (next != null) await prefs.write(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(body: SafeArea(child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), children: [
        Text('المصحف الشريف', style: theme.textTheme.displaySmall),
        const Text('مصحف المدينة النبوية · رواية حفص'),
        const SizedBox(height: 16),
        FutureBuilder<SharedPreferences>(initialData: readyPreferences, future: SharedPreferences.getInstance(), builder: (context, snapshot) {
          final page = lastMushafReadingPage(snapshot.data);
          final verse = lastMushafReadingVerse(snapshot.data);
          final entry = page == null ? null : fullMushafCatalog.page(page);
          return Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.forestGreen, AppColors.emerald]),
            borderRadius: BorderRadius.circular(30)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [const Icon(Icons.auto_stories_outlined, color: AppColors.softGold, size: 42),
                const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(entry == null ? 'ابدأ القراءة' : 'آخر موضع للقراءة', style: const TextStyle(color: AppColors.softGold)),
                  Text(entry == null ? 'القرآن الكريم' : verse?.name ?? entry.ranges.map((range) => range.name).toSet().join('، '), style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white)),
                  if (entry != null) Text('الجزء ${entry.juz} · صفحة $page${verse == null ? '' : ' · الآية ${verse.verse}'}', style: const TextStyle(color: Colors.white)),
                ]))]),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: onResume, icon: const Icon(Icons.menu_book_outlined),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder(), backgroundColor: AppColors.softGold, foregroundColor: AppColors.forestGreen),
                label: Text(entry == null ? 'ابدأ القراءة' : 'استكمل القراءة')),
            ]));
        }),
        const SizedBox(height: 12),
        if (MushafRemoteStore.pilotEnabled) ...[
          const _CompactMushafDownload(),
          const SizedBox(height: 12),
        ],
        _HubTile(icon: Icons.search, title: 'البحث في المصحف', subtitle: 'السورة أو الجزء أو الصفحة أو رقم الآية', onTap: () => _index(context)),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final surahs = _HubTile(
              icon: Icons.menu_book_outlined,
              title: 'فهرس السور',
              subtitle: '114 سورة',
              compact: true,
              onTap: () => _choose(context, true),
            );

            final parts = _HubTile(
              icon: Icons.layers_outlined,
              title: 'فهرس الأجزاء',
              subtitle: '30 جزءًا',
              compact: true,
              onTap: () => _choose(context, false),
            );

            if (constraints.maxWidth < 310 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.2) {
              return Column(children: [
                surahs,
                const SizedBox(height: 12),
                parts,
              ]);
            }

            return Row(children: [
              Expanded(child: surahs),
              const SizedBox(width: 12),
              Expanded(child: parts),
            ]);
          },
        ),
        const SizedBox(height: 12),
        _HubTile(icon: Icons.find_in_page_outlined, title: 'الانتقال إلى صفحة', subtitle: 'من 1 إلى 604', onTap: () => _page(context)),
        const SizedBox(height: 12),
        FutureBuilder<SharedPreferences>(initialData: readyPreferences, future: SharedPreferences.getInstance(), builder: (context, snapshot) {
          final page = snapshot.data?.getInt('qcf4_bookmark_page');
          final target = resolveMushafBookmarkTarget(
            page: page,
            surah: snapshot.data?.getInt('mushaf_bookmark_surah'),
            verse: snapshot.data?.getInt('qcf4_bookmark_verse'),
          );
          final entry = target == null
              ? null
              : fullMushafCatalog.page(target.page);
          final verse = target?.verse;
          final matching = entry?.ranges.where(
            (range) => range.surah == target?.surah,
          );
          final name = matching != null && matching.isNotEmpty
              ? matching.first.name
              : entry?.ranges.first.name;
          return _HubTile(icon: Icons.bookmark_border, title: 'العلامة المرجعية',
            subtitle: entry == null ? 'احفظ موضعك من داخل المصحف' : 'سورة $name · صفحة $page${verse == null ? '' : ' · الآية $verse'}',
            onTap: target == null ? null : () {
              if (onOpenTarget != null) {
                onOpenTarget!(target);
              } else {
                onOpenPage(target.page);
              }
            });
        }),
        const SizedBox(height: 12),
        _HubTile(icon: Icons.calendar_month_outlined, title: 'ختمتي', subtitle: 'تابع وردك اليومي وخطة الختمة', onTap: onOpenKhatma),
        const SizedBox(height: 12),
        _HubTile(icon: Icons.settings_outlined, title: 'مظهر المصحف', subtitle: 'الألوان وإعداد المظهر', onTap: () => _appearance(context)),

      ],
    )));
  }
}

class _CompactMushafDownload extends StatefulWidget {
  const _CompactMushafDownload();
  @override
  State<_CompactMushafDownload> createState() => _CompactMushafDownloadState();
}

class _CompactMushafDownloadState extends State<_CompactMushafDownload> {
  final model = MushafDownloadController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !model.ready && !model.busy) model.refresh();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => _HubTile(
      icon: Icons.download_outlined,
      title: 'تنزيل المصحف',
      subtitle: model.downloading
          ? 'جار التحميل · ${(model.progress * 100).floor()}٪'
          : model.complete
              ? 'المصحف متاح دون إنترنت'
              : 'للقراءة دون إنترنت · \u2066${(model.totalBytes / 1000000).toStringAsFixed(1)} MB\u2069',
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => const SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: MushafDownloadCard(),
          ),
        ),
      ),
    ),
  );
}

class _HubTile extends StatelessWidget {
  const _HubTile({required this.icon, required this.title, required this.subtitle, this.onTap, this.compact = false});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: ListTile(
        leading: Container(
          width: compact ? 32 : 40,
          height: compact ? 32 : 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: compact ? theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold) : theme.textTheme.titleMedium),
        subtitle: Text(subtitle),
        onTap: onTap,
        trailing: onTap == null || compact
            ? null
            : const Icon(Icons.chevron_right_rounded),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
    );
  }
}

class _PageDialog extends StatefulWidget {
  const _PageDialog();
  @override
  State<_PageDialog> createState() => _PageDialogState();
}
class _PageDialogState extends State<_PageDialog> {
  int? page;
  @override
  Widget build(BuildContext context) => AlertDialog(title: const Text('الانتقال إلى صفحة'),
    content: TextField(autofocus: true, keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'رقم الصفحة (1–604)'),
      onChanged: (text) => setState(() => page = int.tryParse(normalizeMushafSearch(text)))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: page != null && page! >= 1 && page! <= 604 ? () => Navigator.pop(context, page) : null, child: const Text('انتقال'))]);
}
