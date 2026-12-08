import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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


Future<({int start, int end, int read, int target})?> _khatmaSummary() async {
  final store = await KhatmaStore.load();
  try {
    if (!store.isActive) return null;
    return (start: store.todayStart, end: store.todayEnd,
      read: store.todayRead, target: store.todayTarget);
  } finally { store.dispose(); }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenSurahs, this.onOpenMushaf, this.onResumeReading, this.onOpenKhatma});

  final void Function({bool focusSearch})? onOpenSurahs;
  final VoidCallback? onOpenMushaf;
  final VoidCallback? onResumeReading;
  final VoidCallback? onOpenKhatma;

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
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(child: FutureBuilder<SharedPreferences>(
                future: SharedPreferences.getInstance(),
                builder: (context, snapshot) {
                  final prefs = snapshot.data;
                  final page = prefs?.getInt('qcf4_last_page');
                  final entry = page == null ? null : fullMushafCatalog.page(page);
                  return Card(margin: EdgeInsets.zero, child: ListTile(
                    leading: const Icon(Icons.auto_stories_outlined),
                    title: Text(page == null ? 'ابدأ القراءة' : 'أكمل القراءة'),
                    subtitle: entry == null ? const Text('مصحف المدينة النبوية') : Text('سورة ${entry.ranges.first.name} · صفحة $page'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: onResumeReading ?? onOpenMushaf,
                  ));
                },
              )),
              SliverToBoxAdapter(child: FutureBuilder<({int start, int end, int read, int target})?>(
                future: _khatmaSummary(),
                builder: (context, snapshot) {
                  final summary = snapshot.data;
                  if (summary == null) return const SizedBox.shrink();
                  final done = summary.target > 0 && summary.read == summary.target;
                  return Padding(padding: const EdgeInsets.only(top: 10), child: Card(margin: EdgeInsets.zero, child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      ListTile(
                        leading: Icon(done ? Icons.check_circle_outline : Icons.bookmark_outline),
                        title: Text(done ? 'أتممت ورد اليوم، تقبّل الله منك' : 'ورد اليوم'),
                        subtitle: Text('من صفحة ${summary.start} إلى صفحة ${summary.end}'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: onOpenKhatma,
                      ),
                      LinearProgressIndicator(value: summary.target == 0 ? 0 : summary.read / summary.target),
                      const SizedBox(height: 6),
                      Text('${summary.read} من ${summary.target} صفحات'),
                    ]),
                  )));
                },
              )),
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
                ]),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 118 + 50 * (MediaQuery.textScalerOf(context).scale(1.0) - 1).clamp(0.0, 2.0),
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
      borderRadius: BorderRadius.circular(26),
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
              padding: const EdgeInsets.all(16),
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
                          ?.copyWith(color: Colors.white, fontSize: 28)),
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
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: player.resumeLast,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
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
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintedIconTile(icon: icon, color: color, size: 40),
                const Spacer(),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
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

