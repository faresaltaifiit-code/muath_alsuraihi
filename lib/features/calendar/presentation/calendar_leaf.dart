import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/umm_al_qura.dart';
import 'calendar_screen.dart';

/// Today's leaf of the Hijri calendar, beside the search on Home.
class CalendarLeaf extends StatelessWidget {
  const CalendarLeaf({super.key, required this.today});
  final HijriDate? today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = this.today;
    return Tooltip(
      message: 'التقويم الهجري',
      child: Semantics(
        button: true,
        label: 'التقويم الهجري',
        excludeSemantics: true,
        child: Material(
          color: theme.colorScheme.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13), side: BorderSide(color: theme.dividerColor)),
          child: InkWell(
            key: const ValueKey('calendar-leaf'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const CalendarScreen())),
            child: SizedBox(
              width: 48,
              height: 44,
              child: MediaQuery.withNoTextScaling(
                child: today == null
                    ? const Icon(Icons.calendar_month_rounded, color: AppColors.emerald)
                    : Column(children: [
                        Container(
                          height: 16,
                          width: double.infinity,
                          color: AppColors.emerald,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(HijriCalendar.monthName(today.month), softWrap: false,
                                style: const TextStyle(fontSize: 11.5, height: 1.25,
                                    fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text('${today.day}', style: TextStyle(
                                fontSize: 19, height: 1.15, fontWeight: FontWeight.w700,
                                color: theme.brightness == Brightness.dark
                                    ? AppColors.softGold : AppColors.forestGreen)),
                          ),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
