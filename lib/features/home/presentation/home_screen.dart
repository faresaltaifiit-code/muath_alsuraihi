import '../../tasmee/tasmee_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mushaf/data/mushaf_reading_position.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../khatma/data/khatma_store.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../surahs/presentation/surahs_screen.dart';
import '../../azkar/azkar_screen.dart';

/// Shown at once when the reader returns to this screen, until it is read again.
({int start, int end, int read, int target})? _lastKhatmaSummary;

Future<({int start, int end, int read, int target})?> _khatmaSummary() async {
  final store = await KhatmaStore.load();
  try {
    if (!store.isActive) return _lastKhatmaSummary = null;
    return _lastKhatmaSummary = (start: store.todayStart, end: store.todayEnd,
      read: store.todayRead, target: store.todayTarget);
  } finally { store.dispose(); }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenSurahs, this.onOpenMushaf, this.onResumeReading, this.onOpenKhatma, this.onOpenKahf});

  final void Function({bool focusSearch})? onOpenSurahs;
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
                  onSearch: () => _openSurahs(context, focusSearch: true),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              const SliverToBoxAdapter(child: PrayerTimesHomeStrip()),
              if (onOpenKahf != null)
                SliverToBoxAdapter(
                  child: _FridayKahfShortcut(onTap: onOpenKahf!),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(
                child: FutureBuilder<SharedPreferences>(
                  initialData: readyPreferences,
                  future: SharedPreferences.getInstance(),
                  builder: (context, prefsSnapshot) {
                    final page = lastMushafReadingPage(prefsSnapshot.data);
                    final verse = lastMushafReadingVerse(prefsSnapshot.data);
                    final entry = page == null
                        ? null
                        : fullMushafCatalog.page(page);

                    return FutureBuilder<
                        ({int start, int end, int read, int target})?>(
                      initialData: _lastKhatmaSummary,
                      future: _khatmaSummary(),
                      builder: (context, snapshot) {
                        final summary = snapshot.data;

                        final reading = SquareTile(
                          title: page == null ? 'ابدأ القراءة' : 'أكمل القراءة',
                          subtitle: entry == null
                              ? 'مصحف المدينة النبوية'
                              : '${verse?.name ?? entry.ranges.map((range) => range.name).toSet().join('، ')} · صفحة $page',
                          icon: Icons.auto_stories_outlined,
                          color: AppColors.emerald,
                          progress:
                              ((page ?? 0) / 604).clamp(0.0, 1.0).toDouble(),
                          onTap: onResumeReading ?? onOpenMushaf,
                        );
                        final squares = Column(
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
                          ],
                        );

                        if (summary == null) return squares;

                        final done = summary.target > 0 &&
                            summary.read >= summary.target;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            squares,
                            const SizedBox(height: 12),
                            _WirdTile(
                              title: 'ورد اليوم',
                              subtitle: done
                                  ? 'أتممت ورد اليوم، تقبّل الله منك'
                                  : 'من صفحة ${summary.start} إلى ${summary.end}',
                              count:
                                  '${summary.read} من ${_pages(summary.target)}',
                              icon: done
                                  ? Icons.check_circle_outline
                                  : Icons.bookmark_outline,
                              progress: summary.target <= 0
                                  ? 0.0
                                  : (summary.read / summary.target)
                                      .clamp(0.0, 1.0)
                                      .toDouble(),
                              onTap: onOpenKhatma,
                            ),
                          ],
                        );
                      },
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
                        ? () => _openSurahs(context)
                        : () => leaveTo(() => onOpenSurahs!(focusSearch: false)),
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

  void _openSurahs(BuildContext context, {bool focusSearch = false}) {
    if (onOpenSurahs != null) {
      onOpenSurahs!(focusSearch: focusSearch);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SurahsScreen(focusSearch: focusSearch)));
  }
}

class _FridayKahfShortcut extends StatefulWidget {
  const _FridayKahfShortcut({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_FridayKahfShortcut> createState() =>
      _FridayKahfShortcutState();
}

class _FridayKahfShortcutState extends State<_FridayKahfShortcut>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _isFriday = DateTime.now().weekday == DateTime.friday;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _refresh(),
    );
  }

  void _refresh() {
    final friday = DateTime.now().weekday == DateTime.friday;
    if (mounted && friday != _isFriday) {
      setState(() => _isFriday = friday);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isFriday) return const SizedBox.shrink();

    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark
        ? Theme.of(context).colorScheme.surface
        : const Color(0xFFEAE4D0);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        margin: EdgeInsets.zero,
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: AppColors.goldAccent.withValues(alpha: .55),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.emerald,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.auto_stories_outlined,
                    color: AppColors.softGold,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'من سنن يوم الجمعة',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'سورة الكهف',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'اقرأ سورة الكهف من المصحف',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSearch});
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const BrandMark(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('رفيقك في الطاعة',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.goldAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        )),
                AppNameText(
                  style: Theme.of(context)
                      .textTheme
                      .displaySmall
                      ?.copyWith(fontSize: 25, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'البحث في السور',
            onPressed: onSearch,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: Theme.of(context).colorScheme.surface,
              side: BorderSide(color: Theme.of(context).dividerColor),
            ),
            icon: const Icon(Icons.search_rounded),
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

/// Today's portion of the Khatma, shown only while one is running.
class _WirdTile extends StatelessWidget {
  const _WirdTile({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.icon,
    required this.progress,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final String count;
  final IconData icon;
  final double progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final small =
        Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 12.5);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            const PositionedDirectional(
                end: -30, bottom: -34,
                child: StarOrnament(color: AppColors.goldAccent)),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  TintedIconTile(
                      icon: icon, color: AppColors.goldAccent, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              TileTitle(title),
                              Text(count, style: small),
                            ],
                          ),
                        ),
                        Text(subtitle, style: small),
                        const SizedBox(height: 10),
                        TileProgressBar(
                            value: progress, color: AppColors.goldAccent),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The counted noun as Arabic requires it: 3 to 10 take the plural.
String _pages(int count) => switch (count) {
      1 => 'صفحة واحدة',
      2 => 'صفحتين',
      >= 3 && <= 10 => '$count صفحات',
      _ => '$count صفحة',
    };
