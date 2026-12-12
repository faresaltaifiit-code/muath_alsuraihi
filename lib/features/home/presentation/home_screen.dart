import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mushaf/data/mushaf_reading_position.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../library/presentation/library_screens.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../library/presentation/special_recitations_screen.dart';
import '../../khatma/data/khatma_store.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../surahs/presentation/surahs_screen.dart';
import '../../azkar/azkar_screen.dart';
import '../../qibla/qibla_screen.dart';


Future<({int start, int end, int read, int target})?> _khatmaSummary() async {
  final store = await KhatmaStore.load();
  try {
    if (!store.isActive) return null;
    return (start: store.todayStart, end: store.todayEnd,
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
    final player = context.watch<PlayerProvider>();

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
              if (player.lastSurah != null) ...[
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
                SliverToBoxAdapter(child: _ContinueCard(player: player)),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              const SliverToBoxAdapter(child: PrayerTimesHomeStrip()),
              if (onOpenKahf != null)
                SliverToBoxAdapter(
                  child: _FridayKahfShortcut(onTap: onOpenKahf!),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(
                child: FutureBuilder<SharedPreferences>(
                  future: SharedPreferences.getInstance(),
                  builder: (context, prefsSnapshot) {
                    final page = lastMushafReadingPage(prefsSnapshot.data);
                    final verse = lastMushafReadingVerse(prefsSnapshot.data);
                    final entry = page == null
                        ? null
                        : fullMushafCatalog.page(page);

                    return FutureBuilder<
                        ({int start, int end, int read, int target})?>(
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
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: .12),
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Icon(icon, color: color),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      title,
                                      style: Theme.of(context)
                                          .textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      subtitle,
                                      style: Theme.of(context)
                                          .textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 12),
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
                              '${summary.read} من ${summary.target} صفحات',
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
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: 'استكشف',
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverGrid(
                delegate: SliverChildListDelegate.fixed([
                  _ExploreTile(
                    icon: Icons.menu_book_outlined,
                    color: AppColors.emerald,
                    title: 'المصحف',
                    subtitle: 'قراءة القرآن الكريم',
                    onTap: onOpenMushaf,
                  ),
                  _ExploreTile(
                    icon: Icons.headphones_rounded,
                    color: AppColors.goldAccent,
                    title: 'التلاوات',
                    subtitle: 'السور والأجزاء',
                    onTap: () => _openSurahs(context),
                  ),
                  _ExploreTile(icon: Icons.auto_awesome_outlined, color: AppColors.goldAccent,
                    title: 'المحتوى المختار', subtitle: 'تلاوات وخطب وأدعية',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SpecialRecitationsScreen()))),
                  _ExploreTile(icon: Icons.bookmark_outline, color: AppColors.emerald,
                    title: 'ختمتي', subtitle: 'خطط لختم القرآن', onTap: onOpenKhatma),
                  _ExploreTile(icon: Icons.auto_stories_outlined, color: AppColors.emerald,
                    title: 'زاد المسلم', subtitle: 'الأذكار والأدعية', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AzkarScreen()))),
                  _ExploreTile(icon: Icons.explore_outlined, color: AppColors.goldAccent,
                    title: 'اتجاه القبلة', subtitle: 'تحديد اتجاه القبلة', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const QiblaScreen()))),
                ]),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 164 + 100 * (MediaQuery.textScalerOf(context).scale(1.0) - 1).clamp(0.0, 2.0),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverToBoxAdapter(
                child: _FavoritesCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const FavoritesScreen()),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          ),
        ),
      ),
    );
  }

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
                const Icon(Icons.chevron_left_rounded),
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
                Text('القارئ',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.goldAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        )),
                Text(
                  AppStrings.reciterName.replaceFirst('القارئ ', ''),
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

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.player});
  final PlayerProvider player;

  @override
  Widget build(BuildContext context) {
    final surah = player.lastSurah!;
    final duration = Duration(seconds: surah.durationSeconds);
    final progress = duration > Duration.zero
        ? (player.lastPosition.inMilliseconds / duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.emerald, AppColors.forestGreen],
          ),
        ),
        child: Stack(
          children: [
            const PositionedDirectional(
                start: -42, top: -42, child: _HeroPattern()),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.history_rounded,
                          color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Text('تابع الاستماع',
                          style: Theme.of(context)
                              .textTheme
                              .bodyLarge
                              ?.copyWith(color: Colors.white, fontSize: 14)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName,
                      style: Theme.of(context)
                          .textTheme
                          .displaySmall
                          ?.copyWith(color: Colors.white, fontSize: 38)),
                  Text(
                    'توقفت عند ${_formatDuration(player.lastPosition)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: .75),
                        fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 5,
                        color: AppColors.softGold,
                        backgroundColor: Colors.white.withValues(alpha: .22),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: player.resumeLast,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: AppColors.softGold,
                      foregroundColor: const Color(0xFF0F4A3A),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 24),
                    label: const Text('استكمل الاستماع'),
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

class _HeroPattern extends StatelessWidget {
  const _HeroPattern();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Opacity(
          opacity: .13,
          child: SizedBox(
            width: 220,
            height: 220,
            child: CustomPaint(painter: _HeroPatternPainter()),
          ),
        ),
      );
}

class _HeroPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final scale in [.9, .42, .18]) {
      final path = Path();
      for (var index = 0; index < 16; index++) {
        final radius = size.width * scale * (index.isEven ? .5 : .35);
        final angle = -math.pi / 2 + index * math.pi / 8;
        final point = Offset(center.dx + math.cos(angle) * radius,
            center.dy + math.sin(angle) * radius);
        index == 0
            ? path.moveTo(point.dx, point.dy)
            : path.lineTo(point.dx, point.dy);
      }
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
              child:
                  Text(title, style: Theme.of(context).textTheme.titleLarge)),
        ],
      );
}

class _ExploreTile extends StatelessWidget {
  const _ExploreTile(
      {required this.icon,
      required this.color,
      required this.title,
      required this.subtitle,
      required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintedIconTile(icon: icon, color: color, size: 46),
                const Spacer(),
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleLarge),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontSize: 13)),
              ],
            ),
          ),
        ),
      );
}

class _FavoritesCard extends StatelessWidget {
  const _FavoritesCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const TintedIconTile(
                    icon: Icons.favorite_border_rounded,
                    color: AppColors.favoriteRed),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('المفضلة',
                          style: Theme.of(context).textTheme.titleMedium),
                      Text('تلاواتك المحفوظة',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 13)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded,
                    color: Theme.of(context).textTheme.bodyMedium?.color),
              ],
            ),
          ),
        ),
      );
}

String _formatDuration(Duration value) {
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (value.inHours > 0)
    return '${value.inHours}:${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:$seconds';
  return '${value.inMinutes}:$seconds';
}

