import '../../tasmee/tasmee_screen.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mushaf/data/mushaf_reading_position.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../library/presentation/special_recitations_screen.dart';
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
                const SliverToBoxAdapter(child: SizedBox(height: 14)),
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
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
              const SliverToBoxAdapter(
                child: _SectionHeader(title: 'القرآن الكريم'),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              SliverToBoxAdapter(
                child: _TileGrid(
                  columns: 2,
                  children: [
                    _WideTile(
                      icon: Icons.menu_book_outlined,
                      color: AppColors.emerald,
                      title: 'المصحف',
                      subtitle: 'قراءة القرآن الكريم',
                      onTap: onOpenMushaf,
                    ),
                    _WideTile(
                      icon: Icons.headphones_rounded,
                      color: AppColors.goldAccent,
                      title: 'التلاوات',
                      subtitle: 'السور والأجزاء',
                      onTap: () => _openSurahs(context),
                    ),
                    _WideTile(
                      icon: Icons.bookmark_outline,
                      color: AppColors.emerald,
                      title: 'ختمتي',
                      subtitle: 'خطط لختم القرآن',
                      onTap: onOpenKhatma,
                    ),
                    _WideTile(
                      icon: Icons.mic_none_rounded,
                      color: AppColors.emerald,
                      title: 'تسميع',
                      subtitle: 'راجع حفظك بصوتك',
                      onTap: () => _push(context, const TasmeeScreen()),
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
              const SliverToBoxAdapter(
                child: _SectionHeader(title: 'زادك اليومي'),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              SliverToBoxAdapter(
                child: _TileGrid(
                  columns: 3,
                  children: [
                    _MiniTile(
                      icon: Icons.auto_stories_outlined,
                      color: AppColors.emerald,
                      title: 'زاد المسلم',
                      onTap: () => _push(context, const AzkarScreen()),
                    ),
                    _MiniTile(
                      icon: Icons.explore_outlined,
                      color: AppColors.goldAccent,
                      title: 'اتجاه القبلة',
                      onTap: () => _push(context, const QiblaScreen()),
                    ),
                    _MiniTile(
                      icon: Icons.auto_awesome_outlined,
                      color: AppColors.goldAccent,
                      title: 'المحتوى المختار',
                      onTap: () =>
                          _push(context, const SpecialRecitationsScreen()),
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          ),
        ),
      ),
    );
  }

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
    final name =
        surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName;
    final small = Theme.of(context).textTheme.bodyMedium;
    return Material(
      color: AppColors.forestGreen,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.emerald, AppColors.forestGreen],
          ),
        ),
        child: InkWell(
          onTap: player.resumeLast,
          child: Stack(
            children: [
              const PositionedDirectional(
                  start: -42, top: -42, child: _HeroPattern()),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: AppColors.softGold,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.play_arrow_rounded,
                              color: Color(0xFF0F4A3A), size: 30),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('تابع الاستماع',
                                  style: small?.copyWith(color: Colors.white)),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .displaySmall
                                    ?.copyWith(
                                        color: Colors.white, fontSize: 27),
                              ),
                              Text(
                                'توقفت عند ${_formatDuration(player.lastPosition)}',
                                style: small?.copyWith(
                                    color:
                                        Colors.white.withValues(alpha: .78)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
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
                  ],
                ),
              ),
            ],
          ),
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

/// A title that shrinks rather than being cut on a narrow phone.
class _TileTitle extends StatelessWidget {
  const _TileTitle(this.title, {this.fontSize = 21, this.center = false});
  final String title;
  final double fontSize;
  final bool center;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: center ? Alignment.center : AlignmentDirectional.centerStart,
        child: Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontSize: fontSize),
        ),
      );
}

/// Rows of equal tiles. With large text each tile takes the full width.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1.0) > 1.4;
    final perRow = large ? 1 : columns;
    return Column(
      children: [
        for (var start = 0; start < children.length; start += perRow) ...[
          if (start > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = start; i < start + perRow; i++) ...[
                  if (i > start) const SizedBox(width: 10),
                  Expanded(child: children[i]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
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
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                TintedIconTile(icon: icon, color: color, size: 44),
                const SizedBox(width: 10),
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
                            ?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 13, 8, 8),
            child: Column(
              children: [
                TintedIconTile(icon: icon, color: color, size: 40),
                const SizedBox(height: 4),
                _TileTitle(title, fontSize: 18, center: true),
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

String _formatDuration(Duration value) {
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (value.inHours > 0)
    return '${value.inHours}:${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:$seconds';
  return '${value.inMinutes}:$seconds';
}

