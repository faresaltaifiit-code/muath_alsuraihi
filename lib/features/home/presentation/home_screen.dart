import '../../tasmee/tasmee_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import '../../azkar/azkar_screen.dart';
import '../../ramadan/data/ramadan_count.dart';
import '../../siraj/presentation/siraj_card.dart';
import 'home_head.dart';
import 'kahf_button.dart';
import 'mishkat_card.dart';
import 'home_flow.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenKahf});

  final VoidCallback? onOpenKahf;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: _DayWatch(builder: (context, kahfTime, count, today, date) => LayoutBuilder(
          builder: (context, box) {
            final top = MediaQuery.paddingOf(context).top;
            // From the shortest phone to one with room for everything.
            final room = ((box.maxHeight - top - 500) / 150).clamp(0.0, 1.0);
            double between(double short, double tall) => short + (tall - short) * room;
            final openKahf = kahfTime ? onOpenKahf : null;
            final tile = between(openKahf == null ? 60 : 58, 82);
            Widget part(Widget child) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18), child: child);
            return SingleChildScrollView(
              child: HomeFlow(
                page: box.maxHeight,
                least: PrayerTimesHomeStrip.heightOf(context, sky: 56),
                most: PrayerTimesHomeStrip.heightOf(context, sky: 240),
                gap: openKahf == null ? between(10, 19) : between(6, 12),
                children: [
                  Stack(fit: StackFit.passthrough, children: [
                    const PrayerTimesHomeStrip(),
                    Positioned(top: top + 4, left: 18, right: 18, child: HomeHead(today: today, date: date)),
                  ]),
                  part(SquarePair(
                    SquareTile(
                      height: tile,
                      sign: AppSign.recite,
                      color: AppColors.emerald,
                      title: 'تسميع',
                      subtitle: 'راجع حفظك',
                      onTap: () => TasmeeScreen.open(context),
                    ),
                    SquareTile(
                      height: tile,
                      sign: AppSign.daily,
                      color: AppColors.goldAccent,
                      title: 'زادك اليومي',
                      subtitle: 'أذكار وأدعية',
                      onTap: () => _push(context, const AzkarScreen()),
                    ),
                  )),
                  part(MishkatCard(count: count, height: tile)),
                  part(SirajCard(height: tile)),
                  if (openKahf != null)
                    part(KahfButton(height: between(42, 50), onTap: openKahf)),
                ],
              ),
            );
          },
        )),
      );

  static void _push(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));
}

/// Gives what belongs to the day, and changes it at midnight and at maghrib.
class _DayWatch extends StatefulWidget {
  const _DayWatch({required this.builder});

  final Widget Function(BuildContext context, bool kahfTime,
      RamadanCount? count, HijriDate? today, DateTime date) builder;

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
    final (kahfTime, count, today, date) = context.select((PrayerTimesProvider prayers) => (
          prayers.isKahfTime,
          ramadanCountAt(prayers.now, prayers.hijriCalendar),
          prayers.hijriCalendar.dateOf(prayers.now),
          DateUtils.dateOnly(prayers.now),
        ));
    return widget.builder(context, kahfTime, count, today, date);
  }
}
