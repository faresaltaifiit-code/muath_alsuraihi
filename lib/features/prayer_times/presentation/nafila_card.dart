import 'package:flutter/material.dart';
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
    final items = <(String, String, String, IconData)>[
      ('الضحى', range(times?.duhaStart, times?.duhaEnd), 'تصلى ركعتين فأكثر، ويسلّم من كل ركعتين. قال النبي ﷺ: «ويجزئ من ذلك ركعتان يركعهما من الضحى»؛ رواه مسلم. الأوقات المعروضة تقريبية بهامش 15 دقيقة.', Icons.wb_sunny_outlined),
      ('قيام الليل', range(night?.lastThird, night?.fajr), 'صلاة الليل مثنى مثنى، والثلث الأخير وقت فاضل. قال النبي ﷺ: «صلاة الليل مثنى مثنى»؛ متفق عليه.', Icons.nights_stay_outlined),
    ];
    final theme = Theme.of(context);
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (index, (title, times, text, icon)) in items.indexed) ...[
        if (index > 0) const SizedBox(width: 10),
        Expanded(child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showModalBottomSheet<void>(context: context, showDragHandle: true,
              builder: (context) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: 12), Text(text),
              ])))),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Icon(icon, color: AppColors.goldAccent, size: 24),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 19)),
                    Text(times, textDirection: TextDirection.rtl,
                        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5)),
                  ],
                )),
              ]),
            ),
          ),
        )),
      ],
    ]));
  }
}
