import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_layout.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_clock.dart';
import '../data/nafila_times.dart';

class NafilaCard extends StatefulWidget {
  const NafilaCard({super.key, required this.today, required this.tomorrow, this.yesterday});
  final PrayerDay? today, tomorrow, yesterday;
  @override
  State<NafilaCard> createState() => _NafilaCardState();
}

class _NafilaCardState extends State<NafilaCard> {
  String _time(DateTime value) {
    return arabicClock(value.hour, value.minute);
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    final tomorrow = widget.tomorrow;
    final times = today == null ? null : NafilaTimes.fromDays(today, tomorrow);
    final previousNight = today != null && widget.yesterday != null && DateTime.now().isBefore(today.timeFor(PrayerName.fajr));
    final night = previousNight ? NafilaTimes.fromDays(widget.yesterday!, today) : times;
    String range(DateTime? a, DateTime? b) => a == null || b == null ? 'المواقيت غير متاحة' : '${_time(a)} – ${_time(b)}';
    final midnight = (previousNight ? widget.yesterday : today)?.midnight;
    final half = midnight == null ? 'المواقيت غير متاحة' : _time(midnight);
    return Column(spacing: 6, children: [
      IntrinsicHeight(child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Expanded(child: _card('الضحى', range(times?.duhaStart, times?.duhaEnd), Icons.wb_sunny_outlined,
              'تصلى ركعتين فأكثر، ويسلّم من كل ركعتين. قال النبي ﷺ: «ويجزئ من ذلك ركعتان يركعهما من الضحى»؛ رواه مسلم. الأوقات المعروضة تقريبية بهامش 15 دقيقة.')),
          Expanded(child: _card('منتصف الليل', half, Icons.timelapse,
              'ينتهي وقت العشاء الاختياري.')),
        ],
      )),
      _card('الثلث الأخير من الليل', range(night?.lastThird, night?.fajr), Icons.nights_stay_outlined,
          'صلاة الليل مثنى مثنى، والثلث الأخير وقت فاضل. قال النبي ﷺ: «صلاة الليل مثنى مثنى»؛ متفق عليه.',
          note: 'وقت قيام الليل'),
    ]);
  }

  /// A time that has no adhan. A tap says what it is for.
  Widget _card(String title, String times, IconData icon, String text, {String? note}) {
    final theme = Theme.of(context);
    Widget line(String words, TextStyle? style) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(words, softWrap: false, textDirection: TextDirection.rtl, style: style),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAppNote(context, icon: icon, title: title, text: text),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(children: [
            Icon(icon, color: AppColors.goldAccent, size: 24),
            const SizedBox(width: 10),
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(title, theme.textTheme.titleMedium?.copyWith(fontSize: AppText.card, height: 1.2)),
                line(times, theme.textTheme.bodyMedium?.copyWith(fontSize: AppText.small)),
              ],
            )),
            if (note != null) ...[
              const SizedBox(width: 10),
              line(note, theme.textTheme.bodySmall?.copyWith(
                  fontSize: AppText.small,
                  color: theme.brightness == Brightness.dark
                      ? AppColors.softGold : const Color(0xFF8A6A24))),
            ],
          ]),
        ),
      ),
    );
  }
}
