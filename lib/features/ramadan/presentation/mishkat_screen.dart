import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/ramadan_night.dart';

const _soon = 'قريبًا';

/// «مِشكاة رمضان»: everything the section will hold. Nothing in it opens yet.
class MishkatScreen extends StatelessWidget {
  const MishkatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void later() => showAppMessage(context, _soon);
    Widget tile(IconData icon, Color color, String title) =>
        SquareTile(icon: icon, color: color, title: title, subtitle: _soon, onTap: later);
    Widget row(IconData icon, Color color, String title) => AppListCard(children: [
          AppListRow(icon: icon, color: color, title: title, subtitle: _soon,
              trailing: const AppChevron(), onTap: later),
        ]);
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('مِشكاة رمضان')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(18, 6, 18, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          const _Night(),
          gap,
          row(Icons.menu_book_rounded, AppColors.emerald, 'ختمة رمضان'),
          gap,
          SquarePair(
            tile(Icons.volunteer_activism_rounded, AppColors.goldAccent, 'القنوت والأدعية'),
            tile(Icons.mosque_rounded, AppColors.emerald, 'صفة العمرة'),
          ),
          gap,
          SquarePair(
            tile(Icons.help_outline_rounded, AppColors.emerald, 'نوازل الصيام'),
            tile(Icons.grain_rounded, AppColors.goldAccent, 'زكاة الفطر'),
          ),
          gap,
          row(Icons.notifications_active_outlined, AppColors.goldAccent, 'تنبيهات رمضان'),
        ],
      ),
    );
  }
}

/// How long it is to Ramadan, or which day of it this is.
class _Night extends StatelessWidget {
  const _Night();

  @override
  Widget build(BuildContext context) {
    final (now, calendar) = context.select(
        (PrayerTimesProvider prayers) => (DateUtils.dateOnly(prayers.now), prayers.hijriCalendar));
    final today = calendar.dateOf(now);
    final left = daysToRamadan(now, calendar);
    final (over, big) = today?.month == 9
        ? ('اليوم', '${today!.day} رمضان')
        : left != null ? ('باقي على رمضان', daysCount(left)) : ('', '');
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: RamadanNight(
        lantern: 84,
        child: Container(
          constraints: const BoxConstraints(minHeight: 136, minWidth: double.infinity),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: 118, end: 14, top: 10, bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (big.isNotEmpty) ...[
                Text(over, style: const TextStyle(fontSize: 15, color: AppColors.softGold)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(big, softWrap: false, style: const TextStyle(
                      fontFamily: 'Amiri', fontSize: 30, height: 1.5,
                      fontWeight: FontWeight.w700, color: Color(0xFFFFF0C9))),
                ),
              ],
              const ShiningWord(_soon, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// The days left to the first of the next Ramadan, or null where the calendar
/// does not reach it.
int? daysToRamadan(DateTime now, HijriCalendar calendar) {
  for (var days = 1; days <= 385; days++) {
    final date = calendar.dateOf(DateTime(now.year, now.month, now.day + days));
    if (date == null) return null;
    if (date.month == 9 && date.day == 1) return days;
  }
  return null;
}
