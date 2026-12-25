import '../../../core/theme/app_theme.dart';
import '../../tasmee/tasmee_screen.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../azkar/azkar_screen.dart';
import '../../ramadan/data/ramadan_count.dart';
import '../data/day_cards.dart';
import 'day_card.dart';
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
          child: _DayWatch(builder: (context, day, kahfTime, count) {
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
                      _Header(onSearch: onSearch),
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
      RamadanCount? count) builder;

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
    final (day, kahfTime, count) = context.select((PrayerTimesProvider prayers) => (
          dayCardAt(prayers.now,
              kahfTime: prayers.isKahfTime, calendar: prayers.hijriCalendar),
          prayers.isKahfTime,
          ramadanCountAt(prayers.now, prayers.hijriCalendar),
        ));
    return widget.builder(context, day, kahfTime, count);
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
                          fontSize: AppText.small,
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
