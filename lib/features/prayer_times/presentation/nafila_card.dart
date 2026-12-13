import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../data/nafila_times.dart';

class NafilaCard extends StatefulWidget {
  const NafilaCard({super.key, required this.today, required this.tomorrow, this.yesterday});
  final PrayerDay? today, tomorrow, yesterday;
  @override
  State<NafilaCard> createState() => _NafilaCardState();
}

class _NafilaCardState extends State<NafilaCard> {
  Set<int> _enabled = {};
  Set<int> _pending = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final enabled = await prayerNotificationsService.enabledNafilaReminders();
      final pending = await prayerNotificationsService.pendingNafilaReminders();
      if (mounted) setState(() { _enabled = enabled; _pending = pending; });
    } catch (_) { /* The unavailable notification plugin must not block reading. */ }
  }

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
      ('الضحى', range(times?.duhaStart, times?.duhaEnd), 'تصلى ركعتين فأكثر، ويسلّم من كل ركعتين. قال النبي ﷺ: «ويجزئ من ذلك ركعتان يركعهما من الضحى»؛ رواه مسلم. الأوقات المعروضة تقريبية بهامش ١٥ دقيقة.', Icons.wb_sunny_outlined),
      ('قيام الليل', range(night?.lastThird, night?.fajr), 'صلاة الليل مثنى مثنى، والثلث الأخير وقت فاضل. قال النبي ﷺ: «صلاة الليل مثنى مثنى»؛ متفق عليه.', Icons.nights_stay_outlined),
    ];
    return Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('النوافل', style: Theme.of(context).textTheme.titleMedium)),
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const Divider(height: 1),
        ListTile(dense: true, leading: Icon(items[i].$4), title: Text(items[i].$1),
          subtitle: Text(items[i].$2, textDirection: TextDirection.rtl),
          trailing: IconButton(
            tooltip: _enabled.contains(i) ? (_pending.contains(i) ? 'إلغاء التذكير' : 'مفعّل، غير مجدول حاليًا؛ اضغط للإلغاء') : 'تفعيل التذكير',
            icon: Icon(_enabled.contains(i) ? Icons.notifications_active_outlined : Icons.notifications_none_outlined),
            onPressed: () async {
              try {
                if (_enabled.contains(i)) {
                  await prayerNotificationsService.setNafilaReminder(index: i);
                } else {
                  final daily = await showModalBottomSheet<bool>(context: context, builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [ListTile(title: const Text('مرة واحدة'), onTap: () => Navigator.pop(context, false)), ListTile(title: const Text('يوميًا'), subtitle: const Text('حسب مواقيت كل يوم'), onTap: () => Navigator.pop(context, true))])));
                  if (daily == null || !context.mounted) return;
                  final now = DateTime.now();
                  final nextDuha = tomorrow == null ? null : NafilaTimes.fromDays(tomorrow, null).duhaStart;
                  final initialDuha = times?.duhaStart;
                  final DateTime? when = switch (i) {
                    0 => initialDuha != null && initialDuha.isAfter(now) ? initialDuha : nextDuha,
                    1 => times?.lastThird,
                    _ => null,
                  };
                  if (!daily && (when == null || !when.isAfter(now))) throw StateError('وقت التذكير غير متاح؛ حدّث المواقيت أولًا');
                  if (!await prayerNotificationsService.requestPermission()) throw StateError('يلزم السماح بالإشعارات');
                  if (daily) {
                    if (!context.mounted) return;
                    await context.read<PrayerTimesProvider>().enableDailyNafila(i);
                  } else {
                    await prayerNotificationsService.setNafilaReminder(index: i, time: when!);
                  }
                }
                await _load();
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_enabled.contains(i) ? (_pending.contains(i) ? 'تم ضبط التذكير' : 'حُفظ اختيارك، لا يوجد موعد مجدول حاليًا') : 'أُلغي التذكير')));
              } catch (error) {
                await _load();
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
              }
            },
          ),
          onTap: () => showModalBottomSheet<void>(context: context, showDragHandle: true,
            builder: (context) => SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(items[i].$1, style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: 12), Text(items[i].$3),
            ])))),
        ),
      ],
    ]));
  }
}
