import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/prayer_times_provider.dart';
import '../prayer_times/presentation/prayer_sky.dart';

/// The head of the daily adhkar: the sky of Home, with the name of the page and
/// the adhkar that are due now.
class ZadHead extends StatefulWidget {
  const ZadHead({
    super.key,
    required this.sky,
    required this.clock,
    required this.onSearch,
    required this.onInfo,
    this.due,
  });

  /// The height between the name of the page and the ground.
  final double sky;
  final DateTime Function() clock;
  final VoidCallback? onSearch;
  final VoidCallback onInfo;

  /// What is due at the hour, read again as the time goes. Null while the
  /// progress of the day is not known yet.
  final ({String title, int done, int total, VoidCallback open}) Function()? due;

  static const _bar = 46.0;

  /// Its height with [sky] above the ground.
  static double heightOf(BuildContext context, double sky) =>
      MediaQuery.paddingOf(context).top + _bar + sky + SkyCurve.deep;

  @override
  State<ZadHead> createState() => _ZadHeadState();
}

class _ZadHeadState extends State<ZadHead> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // The sky goes on with the sun while the page is open.
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static const _shade = [Shadow(color: Color(0x80000000), blurRadius: 6)];
  static const _name = TextStyle(
      fontFamily: AppFonts.title, fontSize: 23, height: 1.4, fontWeight: FontWeight.w700,
      color: Colors.white, shadows: _shade);

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider?>(), today = prayers?.today;
    final now = widget.clock(), times = PrayerSky.timesOf(today);
    final top = MediaQuery.paddingOf(context).top;
    final ground = top + ZadHead._bar + widget.sky;
    IconButton button(String tooltip, IconData icon, VoidCallback? onPressed) => IconButton(
        tooltip: tooltip, onPressed: onPressed, icon: Icon(icon, color: Colors.white, shadows: _shade));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: SizedBox(
        height: ZadHead.heightOf(context, widget.sky),
        child: Material(
          color: AppColors.forestGreen,
          shape: const SkyCurve(),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            Positioned.fill(child: PrayerSkyView(
              sky: PrayerSky.at(now, times),
              place: prayers?.place,
              now: now,
              night: PrayerSky.nightAt(now, times, today?.twilightEnd),
              day: PrayerSky.dayAt(now, times),
              ground: ground,
            )),
            PositionedDirectional(
              top: top, start: 4, end: 6, height: ZadHead._bar,
              child: Row(children: [
                if (Navigator.of(context).canPop()) const BackButton(color: Colors.white) else const SizedBox(width: 14),
                Expanded(child: Semantics(header: true, child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('زادك اليومي', style: _name),
                ))),
                button('بحث', Icons.search_rounded, widget.onSearch),
                button('معلومات التذكيرات', Icons.info_outline, widget.onInfo),
              ]),
            ),
            if (widget.due?.call() case final due?)
              PositionedDirectional(
                top: top + ZadHead._bar, start: 18, height: widget.sky,
                // The other side is the mosque's.
                width: MediaQuery.sizeOf(context).width * .54,
                child: _Due(due: due, low: widget.sky < 130),
              ),
          ]),
        ),
      ),
    );
  }
}

/// The adhkar of the hour: how much of them is read, and the way to them.
class _Due extends StatelessWidget {
  const _Due({required this.due, required this.low});
  final ({String title, int done, int total, VoidCallback open}) due;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final (:title, :done, :total, :open) = due;
    final progress = total == 0 ? 0.0 : done / total;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox.square(dimension: low ? 46 : 58, child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(
                value: progress, strokeWidth: 5, backgroundColor: const Color(0x59FFFFFF), color: AppColors.softGold)),
            Text('${(progress * 100).round()}%', textScaler: TextScaler.noScaling,
                style: const TextStyle(color: Colors.white, fontSize: AppText.small, fontWeight: FontWeight.bold, shadows: _ZadHeadState._shade)),
          ])),
          const SizedBox(width: 11),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: _ZadHeadState._name.copyWith(fontSize: 25)),
            Text('أكملت $done من $total', style: const TextStyle(
                color: Color(0xFFFFF0C9), fontSize: AppText.small, shadows: _ZadHeadState._shade)),
          ]),
        ]),
        SizedBox(height: low ? 5 : 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.softGold, foregroundColor: AppColors.forestGreen,
            minimumSize: Size(84, low ? 36 : 42), padding: const EdgeInsets.symmetric(horizontal: 24),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: const StadiumBorder()),
          onPressed: open,
          child: Text(done == 0 ? 'ابدأ' : done < total ? 'أكمل' : 'افتح',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
