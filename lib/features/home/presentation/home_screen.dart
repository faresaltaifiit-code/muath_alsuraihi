import '../../tasmee/tasmee_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mushaf/data/mushaf_reading_position.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../khatma/presentation/wird_tile.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../surahs/presentation/surahs_screen.dart';
import '../../azkar/azkar_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenSurahs, this.onOpenMushaf, this.onResumeReading, this.onOpenKhatma, this.onOpenKahf, this.onSearch});

  final VoidCallback? onOpenSurahs;
  final VoidCallback? onSearch;
  final VoidCallback? onOpenMushaf;
  final VoidCallback? onResumeReading;
  final VoidCallback? onOpenKhatma;
  final VoidCallback? onOpenKahf;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _Header(
                  onSearch: onSearch,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              const SliverToBoxAdapter(child: PrayerTimesHomeStrip()),
              if (onOpenKahf != null)
                SliverToBoxAdapter(
                  child: _KahfShortcut(onTap: onOpenKahf!),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(
                child: FutureBuilder<SharedPreferences>(
                  initialData: readyPreferences,
                  future: SharedPreferences.getInstance(),
                  builder: (context, prefsSnapshot) {
                    final page = lastMushafReadingPage(prefsSnapshot.data);
                    final place = lastMushafReadingAyah(prefsSnapshot.data);

                    final reading = SquareTile(
                      title: page == null ? 'ابدأ القراءة' : 'أكمل القراءة',
                      subtitle: place == null
                          ? 'مصحف المدينة النبوية'
                          : '${place.name} · ${place.ayah}\nصفحة $page',
                      icon: Icons.auto_stories_outlined,
                      color: AppColors.emerald,
                      progress:
                          ((page ?? 0) / 604).clamp(0.0, 1.0).toDouble(),
                      onTap: onResumeReading ?? onOpenMushaf,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Builder(
                          // Nothing to resume until a recitation is played.
                          builder: (context) => context.select(
                                  (PlayerProvider player) =>
                                      player.lastSurah != null)
                              ? SquarePair(reading, const _ListenTile())
                              : reading,
                        ),
                        const SizedBox(height: 12),
                        SquarePair(
                          SquareTile(
                            icon: Icons.menu_book_outlined,
                            color: AppColors.emerald,
                            title: 'القرآن الكريم',
                            subtitle: 'المصحف والتلاوات والتسميع',
                            onTap: () => _push(context, _quranPage()),
                          ),
                          SquareTile(
                            icon: Icons.wb_twilight,
                            color: AppColors.goldAccent,
                            title: 'زادك اليومي',
                            subtitle: 'الأذكار والأدعية',
                            onTap: () =>
                                _push(context, const AzkarScreen()),
                          ),
                        ),
                        WirdTile(
                          onTap: onOpenKhatma,
                          margin: const EdgeInsets.only(top: 12),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quranPage() => Scaffold(
        appBar: AppBar(title: const Text('القرآن الكريم')),
        body: Builder(
          builder: (context) {
            // The Mushaf and the recitations are tabs, so this page closes first.
            void leaveTo(VoidCallback? open) {
              Navigator.of(context).pop();
              open?.call();
            }

            return ListView(
              padding: EdgeInsets.fromLTRB(
                  18, 12, 18, 20 + MediaQuery.paddingOf(context).bottom),
              children: [
                const GreenBanner(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 20),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '﴿ وَرَتِّلِ ٱلْقُرْءَانَ تَرْتِيلًا ﴾',
                            style: TextStyle(
                                fontFamily: 'Amiri',
                                fontSize: 25,
                                height: 1.7,
                                fontWeight: FontWeight.w700,
                                color: Colors.white),
                          ),
                        ),
                        Text('سورة المزمل · الآية 4',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.softGold)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SquarePair(
                  SquareTile(
                    icon: Icons.menu_book_outlined,
                    color: AppColors.emerald,
                    title: 'المصحف',
                    subtitle: 'قراءة القرآن الكريم',
                    onTap:
                        onOpenMushaf == null ? null : () => leaveTo(onOpenMushaf),
                  ),
                  // Every recitation was recorded in the mosque that Ramadan.
                  SquareTile(
                    icon: Icons.headphones_rounded,
                    color: AppColors.goldAccent,
                    title: 'ليالي رمضان',
                    subtitle: '1446هـ',
                    mihrab: true,
                    onTap: onOpenSurahs == null
                        ? () => _push(context, const SurahsScreen(title: 'التلاوات'))
                        : () => leaveTo(onOpenSurahs),
                  ),
                ),
                const SizedBox(height: 12),
                SquarePair(
                  SquareTile(
                    icon: Icons.mic_none_rounded,
                    color: AppColors.emerald,
                    title: 'تسميع',
                    subtitle: 'راجع حفظك بصوتك',
                    onTap: () => _push(context, const TasmeeScreen()),
                  ),
                  SquareTile(
                    icon: Icons.bookmark_outline,
                    color: AppColors.goldAccent,
                    title: 'ختمتي',
                    subtitle: 'خطط لختم القرآن',
                    onTap: onOpenKhatma,
                  ),
                ),
              ],
            );
          },
        ),
      );

  static void _push(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

}

class _KahfShortcut extends StatefulWidget {
  const _KahfShortcut({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_KahfShortcut> createState() => _KahfShortcutState();
}

class _KahfShortcutState extends State<_KahfShortcut>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wait();
  }

  /// Looks again every minute, and at the very moment of maghrib.
  void _wait() {
    _timer?.cancel();
    final left = context
        .read<PrayerTimesProvider>()
        .today
        ?.timeFor(PrayerName.maghrib)
        .difference(DateTime.now());
    const minute = Duration(minutes: 1);
    _timer = Timer(
      left == null || left.isNegative || left > minute
          ? minute
          : left + const Duration(milliseconds: 50),
      _refresh,
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _wait();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<PrayerTimesProvider>().isKahfTime) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    // One thin line, so that the squares below it stay in sight.
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.brightness == Brightness.dark
            ? theme.colorScheme.surface
            : const Color(0xFFEAE4D0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.goldAccent.withValues(alpha: .55)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.auto_stories_outlined,
                      color: AppColors.goldAccent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('سورة الكهف',
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontSize: 19, height: 1.6)),
                        Text('من سنن يوم الجمعة',
                            style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.goldAccent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSearch});
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const BrandMark(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppNameText(
                  style: Theme.of(context)
                      .textTheme
                      .displaySmall
                      ?.copyWith(fontSize: 25, fontWeight: FontWeight.w700),
                ),
                // Clear of the tail of the last letter of the name.
                const SizedBox(height: 5),
                Text('رفيقك في الطاعة',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.goldAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        )),
              ],
            ),
          ),
          IconButton(
            tooltip: 'البحث',
            onPressed: onSearch,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: Theme.of(context).colorScheme.surface,
              side: BorderSide(color: Theme.of(context).dividerColor),
            ),
            icon: const Icon(Icons.search_rounded, color: AppColors.emerald),
          ),
        ],
      );
}

/// The last recitation, where it stopped.
class _ListenTile extends StatelessWidget {
  const _ListenTile();

  @override
  Widget build(BuildContext context) {
    final (surah, at) = context.select((PlayerProvider player) =>
        (player.lastSurah, player.lastPosition.inSeconds));
    if (surah == null) return const SizedBox.shrink();
    String two(int value) => value.remainder(60).toString().padLeft(2, '0');
    final time = at >= 3600
        ? '${at ~/ 3600}:${two(at ~/ 60)}:${two(at)}'
        : '${at ~/ 60}:${two(at)}';
    return SquareTile(
      icon: Icons.headphones_rounded,
      color: AppColors.goldAccent,
      title: 'تابع الاستماع',
      subtitle:
          '${surah.number > 0 ? 'سورة ' : ''}${surah.displayName} · $time',
      progress: surah.durationSeconds <= 0
          ? 0
          : (at / surah.durationSeconds).clamp(0.0, 1.0).toDouble(),
      onTap: () {
        final player = context.read<PlayerProvider>();
        player.setMiniPlayerHidden(false);
        // Already open in the player: carry on from there, do not reload it.
        if (player.miniPlayerVisible &&
            player.currentSurah?.audioPath == surah.audioPath) {
          if (!player.isPlaying) unawaited(player.togglePlayPause());
          return;
        }
        unawaited(player.resumeLast());
      },
    );
  }
}
