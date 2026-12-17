import '../../tasmee/tasmee_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mushaf/data/mushaf_reading_position.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../khatma/data/khatma_store.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../surahs/presentation/surahs_screen.dart';
import '../../azkar/azkar_screen.dart';
import '../../qibla/qibla_screen.dart';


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

                        Widget progressCard({
                          required String title,
                          required String subtitle,
                          required String footer,
                          required IconData icon,
                          required Color color,
                          required double progress,
                          required VoidCallback? onTap,
                        }) {
                          return Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: onTap,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        TintedIconTile(
                                            icon: icon, color: color, size: 36),
                                        const SizedBox(width: 10),
                                        Expanded(child: _TileTitle(title)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      subtitle,
                                      style: Theme.of(context)
                                          .textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius:
                                          BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 5,
                                        color: color,
                                        backgroundColor:
                                            color.withValues(alpha: .12),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      footer,
                                      style: Theme.of(context)
                                          .textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }

                        final reading = progressCard(
                          title: page == null
                              ? 'ابدأ القراءة'
                              : 'أكمل القراءة',
                          subtitle: entry == null
                              ? 'مصحف المدينة النبوية'
                              : verse == null
                                  ? '${entry.ranges.map((range) => range.name).toSet().join('، ')} · صفحة $page'
                                  : '${verse.name} · صفحة $page · الآية ${verse.verse}',
                          footer: page == null
                              ? '604 صفحات'
                              : 'صفحة $page من 604',
                          icon: Icons.auto_stories_outlined,
                          color: AppColors.emerald,
                          progress: ((page ?? 0) / 604)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          onTap: onResumeReading ?? onOpenMushaf,
                        );

                        if (summary == null) return reading;

                        final done = summary.target > 0 &&
                            summary.read >= summary.target;

                        final daily = progressCard(
                          title: 'ورد اليوم',
                          subtitle: done
                              ? 'أتممت ورد اليوم، تقبّل الله منك'
                              : 'من صفحة ${summary.start} إلى ${summary.end}',
                          footer:
                              '${summary.read} من ${_pages(summary.target)}',
                          icon: done
                              ? Icons.check_circle_outline
                              : Icons.bookmark_outline,
                          color: AppColors.goldAccent,
                          progress: summary.target <= 0
                              ? 0.0
                              : (summary.read / summary.target)
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                          onTap: onOpenKhatma,
                        );

                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final compact =
                                constraints.maxWidth < 280 ||
                                MediaQuery.textScalerOf(context)
                                        .scale(1.0) > 1.4;

                            if (compact) {
                              return Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  reading,
                                  const SizedBox(height: 10),
                                  daily,
                                ],
                              );
                            }

                            return IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: reading),
                                  const SizedBox(width: 10),
                                  Expanded(child: daily),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(
                child: _GroupTile(
                  icon: Icons.menu_book_outlined,
                  color: AppColors.emerald,
                  title: 'القرآن الكريم',
                  subtitle: 'المصحف والتلاوات والتسميع والختمة',
                  services: _quranServices,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(
                child: _GroupTile(
                  icon: Icons.auto_stories_outlined,
                  color: AppColors.goldAccent,
                  title: 'زادك اليومي',
                  subtitle: 'الأذكار والأدعية واتجاه القبلة',
                  services: _dailyServices,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _quranServices(BuildContext context) {
    // The Mushaf and the recitations are tabs, so this page closes first.
    void leaveTo(VoidCallback? open) {
      Navigator.of(context).pop();
      open?.call();
    }

    return [
      _WideTile(
        icon: Icons.menu_book_outlined,
        color: AppColors.emerald,
        title: 'المصحف',
        subtitle: 'قراءة القرآن الكريم',
        onTap: onOpenMushaf == null ? null : () => leaveTo(onOpenMushaf),
      ),
      _WideTile(
        icon: Icons.headphones_rounded,
        color: AppColors.goldAccent,
        title: 'التلاوات',
        subtitle: 'السور والأجزاء',
        onTap: onOpenSurahs == null
            ? () => _openSurahs(context)
            : () => leaveTo(() => onOpenSurahs!(focusSearch: false)),
      ),
      _WideTile(
        icon: Icons.mic_none_rounded,
        color: AppColors.emerald,
        title: 'تسميع',
        subtitle: 'راجع حفظك بصوتك',
        onTap: () => _push(context, const TasmeeScreen()),
      ),
      _WideTile(
        icon: Icons.bookmark_outline,
        color: AppColors.goldAccent,
        title: 'ختمتي',
        subtitle: 'خطط لختم القرآن',
        onTap: onOpenKhatma,
      ),
    ];
  }

  List<Widget> _dailyServices(BuildContext context) => [
        _WideTile(
          icon: Icons.auto_stories_outlined,
          color: AppColors.emerald,
          title: 'زاد المسلم',
          subtitle: 'الأذكار والأدعية',
          onTap: () => _push(context, const AzkarScreen()),
        ),
        _WideTile(
          icon: Icons.explore_outlined,
          color: AppColors.goldAccent,
          title: 'اتجاه القبلة',
          subtitle: 'وجهتك إلى الكعبة',
          onTap: () => _push(context, const QiblaScreen()),
        ),
      ];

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
                // Room for the damma above the name.
                const SizedBox(height: 6),
                Text(
                  AppStrings.appName,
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

/// A title that shrinks rather than being cut on a narrow phone.
class _TileTitle extends StatelessWidget {
  const _TileTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontSize: 21),
        ),
      );
}

/// One entry of the home screen that opens a page of related services.
class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.services,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<Widget> Function(BuildContext context) services;

  @override
  Widget build(BuildContext context) => _WideTile(
        icon: icon,
        color: color,
        title: title,
        subtitle: subtitle,
        onTap: () => HomeScreen._push(
          context,
          Scaffold(
            appBar: AppBar(title: Text(title)),
            body: Builder(
              builder: (context) => SafeArea(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                  itemCount: services(context).length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) => services(context)[index],
                ),
              ),
            ),
          ),
        ),
      );
}

class _WideTile extends StatelessWidget {
  const _WideTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              children: [
                TintedIconTile(icon: icon, color: color, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TileTitle(title),
                      Text(
                        subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
}

/// The counted noun as Arabic requires it: 3 to 10 take the plural.
String _pages(int count) => switch (count) {
      1 => 'صفحة واحدة',
      2 => 'صفحتين',
      >= 3 && <= 10 => '$count صفحات',
      _ => '$count صفحة',
    };
