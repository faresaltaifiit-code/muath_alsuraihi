import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_date.dart';
import 'calendar_screen.dart';

/// Today's leaf of the calendar: the Hijri date on one side and the civil date on
/// the other, and it turns from one to the other by itself. It hangs in the sky of
/// Home, so it is paper in either look of the app.
class CalendarLeaf extends StatefulWidget {
  const CalendarLeaf({super.key, required this.today, required this.date});
  final HijriDate? today;
  final DateTime date;

  /// How long each side is read.
  static const rest = Duration(seconds: 5);

  static const height = 60.0;

  @override
  State<CalendarLeaf> createState() => _CalendarLeafState();
}

class _CalendarLeafState extends State<CalendarLeaf> with SingleTickerProviderStateMixin {
  /// 0 is the Hijri side, 1 the civil one.
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _timer;
  var _civil = false, _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    // It waits behind another tab.
    if (!Visibility.of(context)) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(CalendarLeaf.rest, (_) => _next());
    }
  }

  void _next() {
    if (widget.today == null) return;
    _civil = !_civil;
    final to = _civil ? 1.0 : 0.0;
    _still ? _turn.value = to : _turn.animateTo(to, curve: Curves.easeInOutCubic);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today, date = widget.date;
    final hijri = today == null
        ? null : '${today.day} ${HijriCalendar.monthName(today.month)} ${today.year} هـ';
    final civil = '${date.day} ${arabicMonths[date.month - 1]} ${date.year} م';
    return Tooltip(
      message: 'التقويم الهجري',
      child: Semantics(
        button: true,
        label: 'التقويم الهجري. اليوم ${hijri == null ? '' : '$hijri، '}$civil',
        excludeSemantics: true,
        child: AnimatedBuilder(
          animation: _turn,
          builder: (context, _) {
            final back = _turn.value > .5;
            return Transform(
              alignment: Alignment.center,
              // The back is turned once more, so that its words are not mirrored.
              transform: Matrix4.identity()
                ..setEntry(3, 2, .004)
                ..rotateY(math.pi * (back ? _turn.value - 1 : _turn.value)),
              child: _paper(context, today == null
                  ? const Icon(Icons.calendar_month_rounded, color: AppColors.emerald)
                  : back
                      ? _Side(month: arabicMonths[date.month - 1], day: date.day,
                          year: '${date.year} م', color: _bronze)
                      : _Side(month: HijriCalendar.monthName(today.month), day: today.day,
                          year: '${today.year} هـ', color: AppColors.emerald)),
            );
          },
        ),
      ),
    );
  }

  static const _bronze = Color(0xFF8A6420);

  Widget _paper(BuildContext context, Widget side) => Material(
        color: AppColors.lightSurface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13), side: const BorderSide(color: AppColors.lightBorder)),
        child: InkWell(
          key: const ValueKey('calendar-leaf'),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const CalendarScreen())),
          child: SizedBox(width: 54, height: CalendarLeaf.height, child: MediaQuery.withNoTextScaling(child: side)),
        ),
      );
}

class _Side extends StatelessWidget {
  const _Side({required this.month, required this.day, required this.year, required this.color});
  final String month, year;
  final int day;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          height: 17,
          width: double.infinity,
          color: color,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(month, softWrap: false, style: const TextStyle(fontSize: 11.5, height: 1.25,
                fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ),
        Expanded(
          child: Center(
            child: Text('$day', style: const TextStyle(fontSize: 20, height: 1.1,
                fontWeight: FontWeight.w700, color: AppColors.forestGreen)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(year, softWrap: false, style: const TextStyle(fontSize: 11, height: 1.2,
              fontWeight: FontWeight.w700, color: AppColors.lightMutedText)),
        ),
      ]);
}
