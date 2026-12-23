import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../data/mushaf_full_catalog.dart';
import '../data/mushaf_appearance.dart';
import '../data/mushaf_marks.dart';
import 'mushaf_marks_sheet.dart';
import 'mushaf_appearance_picker.dart';
import 'mushaf_download_card.dart';
import '../data/mushaf_download_controller.dart';
import '../data/mushaf_remote_store.dart';
import 'mushaf_trial_index_sheet.dart';
import '../../khatma/presentation/wird_tile.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/mushaf_reading_position.dart';


class MushafHubScreen extends StatelessWidget {
  const MushafHubScreen({super.key, required this.onResume,
    required this.onOpenPage, required this.onOpenKhatma,
    this.onOpenTarget});
  final ValueChanged<MushafIndexTarget>? onOpenTarget;
  final VoidCallback onResume;
  final ValueChanged<int> onOpenPage;
  final VoidCallback onOpenKhatma;

  Future<void> _index(BuildContext context,
      {MushafIndexTab tab = MushafIndexTab.surahs, bool search = false}) async {
    final target = await showMushafIndex(
      context, catalog: fullMushafCatalog, tab: tab, focusSearch: search,
    );
    if (context.mounted && target != null) _open(target);
  }

  void _open(MushafIndexTarget target) {
    if (onOpenTarget != null) {
      onOpenTarget!(target);
    } else {
      onOpenPage(target.page);
    }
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
    const gap = SizedBox(height: 12);
    return Scaffold(body: SafeArea(child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20), children: [
        Text('المصحف الشريف', style: theme.textTheme.displaySmall),
        const Text('مصحف المدينة النبوية · رواية حفص'),
        const SizedBox(height: 14),
        _SearchField(onTap: () => _index(context, search: true)),
        gap,
        FutureBuilder<SharedPreferences>(
          initialData: readyPreferences,
          future: SharedPreferences.getInstance(),
          builder: (context, snapshot) =>
              _ResumeCard(prefs: snapshot.data, onResume: onResume),
        ),
        gap,
        Row(spacing: 8, children: [
          for (final tab in MushafIndexTab.values)
            Expanded(child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: const StadiumBorder(),
                backgroundColor: theme.colorScheme.surface,
                foregroundColor: theme.colorScheme.onSurface,
                side: BorderSide(color: theme.dividerColor),
              ),
              onPressed: () => _index(context, tab: tab),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(tab.label)),
            )),
        ]),
        gap,
        WirdTile(onTap: onOpenKhatma, invite: true),
        gap,
        FutureBuilder<SharedPreferences>(
          initialData: readyPreferences,
          future: SharedPreferences.getInstance(),
          builder: (context, snapshot) {
            final prefs = snapshot.data;
            final placed = prefs == null ? 0 : MushafMark.values
                .where((mark) => mark.read(prefs, fullMushafCatalog) != null)
                .length;
            return SquarePair(
              SquareTile(
                icon: Icons.bookmark_border,
                color: AppColors.emerald,
                title: 'فواصل المصحف',
                subtitle: switch (placed) {
                  0 => 'ضعها داخل المصحف',
                  1 => 'فاصل واحد',
                  2 => 'فاصلان',
                  _ => '$placed فواصل',
                },
                onTap: placed == 0 ? null : () async {
                  final target = (await showMushafMarks(context,
                      prefs: prefs!, catalog: fullMushafCatalog))?.place;
                  if (target != null && context.mounted) _open(target);
                },
              ),
              SquareTile(
                icon: Icons.palette_outlined,
                color: AppColors.goldAccent,
                title: 'مظهر المصحف',
                subtitle: 'الألوان والخلفية',
                onTap: () => _appearance(context),
              ),
            );
          },
        ),
        if (MushafRemoteStore.pilotEnabled) ...[
          gap,
          const _CompactMushafDownload(),
        ],
      ],
    )));
  }
}

/// Opens the index of the Mushaf ready to type in: every way to a place in it,
/// by name, number or words, starts here.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: theme.dividerColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(spacing: 12, children: [
              const Icon(Icons.search_rounded, color: AppColors.emerald),
              Expanded(child: Text('سورة، جزء، حزب، صفحة، أو آية',
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: AppText.body))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.prefs, required this.onResume});
  final SharedPreferences? prefs;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final page = lastMushafReadingPage(prefs);
    final place = lastMushafReadingAyah(prefs);
    final entry = page == null ? null : fullMushafCatalog.page(page);
    return GreenBanner(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entry != null)
            const Text('آخر موضع للقراءة',
                style: TextStyle(color: AppColors.softGold)),
          Text(
            entry == null
                ? 'القرآن الكريم'
                : place!.name,
            style: const TextStyle(fontFamily: 'Amiri', fontSize: 28,
                height: 1.5, fontWeight: FontWeight.w700, color: Colors.white),
          ),
          if (entry != null)
            Text('الجزء ${entry.juz} · صفحة $page · ${place!.ayah}',
                style: const TextStyle(color: AppColors.softGold)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onResume,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              shape: const StadiumBorder(),
              backgroundColor: AppColors.softGold,
              foregroundColor: AppColors.forestGreen,
            ),
            child: Text(entry == null ? 'ابدأ القراءة' : 'استكمل القراءة',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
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
    builder: (context, _) => Card(
     margin: EdgeInsets.zero,
     clipBehavior: Clip.antiAlias,
     child: ListTile(
      leading: const Icon(Icons.download_rounded, color: AppColors.emerald),
      title: const Text('تنزيل المصحف'),
      subtitle: Text(model.downloading
          ? 'جار التحميل · ${(model.progress * 100).floor()}٪'
          : model.complete
              ? 'المصحف متاح دون إنترنت'
              : 'للقراءة دون إنترنت · ${(model.totalBytes / 1000000).round()} ميجابايت'),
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
    ),
  );
}
