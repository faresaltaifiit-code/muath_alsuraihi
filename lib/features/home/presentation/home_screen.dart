import '../../tasmee/tasmee_screen.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../calendar/presentation/calendar_leaf.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../azkar/azkar_screen.dart';
import '../../ramadan/data/ramadan_count.dart';
import '../data/day_cards.dart';
import 'day_card.dart';
import 'living_brand.dart';
import 'mishkat_card.dart';
import 'home_flow.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenKahf, this.onSearch});

  final VoidCallback? onSearch;
  final VoidCallback? onOpenKahf;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: _DayWatch(builder: (context, day, kahfTime, count, today) {
              final openKahf = kahfTime ? onOpenKahf : null;
              return LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: HomeFlow(
                    page: box.maxHeight,
                    least: DayCard.least *
                        math.max(1, MediaQuery.textScalerOf(context).scale(1)),
                    most: DayCard.most *
                        math.max(1, MediaQuery.textScalerOf(context).scale(1)),
                    // Whoever asked for larger text keeps it.
                    smallest: MediaQuery.textScalerOf(context).scale(1) > 1.05 ? 1 : .8,
                    gap: 8,
                    rows: const {2, 3},
                    children: [
                      _Header(onSearch: onSearch, today: today),
                      const PrayerTimesHomeStrip(),
                      SquarePair(
                        SquareTile(
                          low: true,
                          icon: Icons.mic_none_rounded,
                          color: AppColors.emerald,
                          title: 'تسميع',
                          subtitle: 'راجع حفظك',
                          onTap: () => _push(context, const TasmeeScreen()),
                        ),
                        SquareTile(
                          low: true,
                          icon: Icons.wb_twilight,
                          color: AppColors.goldAccent,
                          title: 'زادك اليومي',
                          subtitle: 'أذكار وأدعية',
                          onTap: () => _push(context, const AzkarScreen()),
                        ),
                      ),
                      MishkatCard(count: count),
                      DayCard(choice: day, onOpenKahf: openKahf),
                    ],
                  ),
                ),
              );
            }),
        ),
      ),
    );
  }

  static void _push(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

}

/// Gives what belongs to the day, and changes it at midnight and at maghrib.
class _DayWatch extends StatefulWidget {
  const _DayWatch({required this.builder});

  final Widget Function(BuildContext context, DayCardChoice day, bool kahfTime,
      RamadanCount? count, HijriDate? today) builder;

  @override
  State<_DayWatch> createState() => _DayWatchState();
}

class _DayWatchState extends State<_DayWatch>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wait();
  }

  /// Looks again every minute, and at the very moment of maghrib and midnight.
  void _wait() {
    _timer?.cancel();
    final now = DateTime.now();
    var next = const Duration(minutes: 1);
    for (final moment in [
      context.read<PrayerTimesProvider>().today?.timeFor(PrayerName.maghrib),
      DateTime(now.year, now.month, now.day + 1),
    ]) {
      final left = moment?.difference(now);
      if (left != null && !left.isNegative && left < next) {
        next = left + const Duration(milliseconds: 50);
      }
    }
    _timer = Timer(next, _refresh);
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
    final (day, kahfTime, count, today) = context.select((PrayerTimesProvider prayers) => (
          dayCardAt(prayers.now,
              kahfTime: prayers.isKahfTime, calendar: prayers.hijriCalendar),
          prayers.isKahfTime,
          ramadanCountAt(prayers.now, prayers.hijriCalendar),
          prayers.hijriCalendar.dateOf(prayers.now),
        ));
    return widget.builder(context, day, kahfTime, count, today);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSearch, required this.today});
  final VoidCallback? onSearch;
  final HijriDate? today;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const Expanded(child: LivingBrand()),
          const SizedBox(width: 6),
          CalendarLeaf(today: today),
          const SizedBox(width: 6),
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
