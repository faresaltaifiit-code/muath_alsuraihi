import 'package:flutter/material.dart';

import '../data/khatma_store.dart';
import '../../../core/services/prayer_notifications_service.dart';

class KhatmaScreen extends StatefulWidget {
  const KhatmaScreen({super.key, required this.onOpenPage});
  final Future<void> Function(int page) onOpenPage;

  @override
  State<KhatmaScreen> createState() => _KhatmaScreenState();
}

class _KhatmaScreenState extends State<KhatmaScreen> {
  KhatmaStore? _store;
  int _days = 30;
  bool _reminder = false;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 0);
  final _custom = TextEditingController();

  @override
  void initState() {
    super.initState();
    KhatmaStore.load().then((value) { if (mounted) setState(() => _store = value); });
  }

  @override
  void dispose() { _custom.dispose(); _store?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final colors = Theme.of(context).colorScheme;
    final doneToday = store != null && store.todayTarget > 0 && store.todayRead >= store.todayTarget;
    return Scaffold(
      appBar: AppBar(title: const Text('ختمتي')),
      body: store == null ? const Center(child: CircularProgressIndicator()) :
        ListView(padding: const EdgeInsets.all(16), children: [
          if (store.isActive) ...[
            Card(color: const Color(0xff145342), child: Padding(
              padding: const EdgeInsets.all(20), child: Column(children: [
                Stack(alignment: Alignment.center, children: [
                  SizedBox(width: 90, height: 90, child: CircularProgressIndicator(value: store.progress, color: const Color(0xffe5c27d), strokeWidth: 7)),
                  Text('${(store.progress * 100).round()}٪', style: const TextStyle(color: Colors.white, fontSize: 22)),
                ]),
                const SizedBox(height: 16),
                Text('خطة ختم القرآن · ${store.duration} يومًا', style: const TextStyle(color: Colors.white)),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _stat('المقروء', '${store.pagesRead}'),
                  _stat('المتبقي', '${KhatmaStore.pageCount - store.pagesRead}'),
                  _stat('الأيام المتبقية', '${store.daysRemaining}'),
                ]),
              ]))),
            const SizedBox(height: 16),
            Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              Text('ورد اليوم', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('من صفحة ${store.todayStart} إلى صفحة ${store.todayEnd}'),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: store.todayTarget == 0 ? 0 : store.todayRead / store.todayTarget),
              const SizedBox(height: 8),
              Text('${store.todayRead} من ${store.todayTarget} صفحات'),
              const SizedBox(height: 12),
              if (doneToday) ...[
                Icon(Icons.check_circle_outline, color: colors.primary),
                const SizedBox(height: 6),
                Text('أتممت ورد اليوم، تقبّل الله منك', textAlign: TextAlign.center,
                  style: TextStyle(color: colors.primary)),
                const SizedBox(height: 8),
              ],
              FilledButton.icon(onPressed: () async {
                await widget.onOpenPage(store.nextPage);
                if (!mounted) return;
                final updated = await KhatmaStore.load();
                if (!mounted) { updated.dispose(); return; }
                setState(() { _store = updated; });
                store.dispose();
              }, icon: const Icon(Icons.menu_book), label: const Text('أكمل القراءة')),
              TextButton(onPressed: () async {
                final current = store.nextPage;
                await store.markPageRead(current);
                if (!context.mounted) return;
                setState(() {});
                if (store.todayTarget > 0 && store.todayRead == store.todayTarget) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أتممت ورد اليوم، تقبّل الله منك')));
                }
              }, child: Text('تأكيد إتمام صفحة ${store.nextPage}')),
            ]))),
          ] else ...[
            if (store.pagesRead == KhatmaStore.pageCount) ...[
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
                Icon(Icons.check_circle_outline, color: colors.primary, size: 40),
                const Text('أتممت ختمة القرآن، تقبّل الله منك', textAlign: TextAlign.center),
              ]))),
              const SizedBox(height: 12),
            ],
            Text('ابدأ ختمتك', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            const Text('اختر المدة المناسبة لك، وسنقسم صفحات المصحف على أيامها.'),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final n in [7, 15, 30, 60, 90, 120]) ChoiceChip(label: Text('$n يومًا'), selected: _days == n, onSelected: (_) => setState(() => _days = n))]),
            const SizedBox(height: 16),
            TextField(controller: _custom, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة مخصصة بالأيام (١–٦٠٤)'), onChanged: (v) { final n = int.tryParse(v); if (n != null && n > 0 && n <= 604) setState(() => _days = n); }),
            const SizedBox(height: 12),
            Card(child: ListTile(
              leading: Icon(Icons.menu_book, color: colors.primary),
              title: const Text('متوسط الورد اليومي'),
              trailing: Text('${(KhatmaStore.pageCount / _days).ceil()} صفحة'),
              subtitle: const Text('يتوزع الورد حسب تقدمك الفعلي'),
            )),
            const SizedBox(height: 12),
            SwitchListTile(title: const Text('تذكير يومي'), value: _reminder, onChanged: (v) => setState(() => _reminder = v)),
            if (_reminder) ListTile(title: const Text('وقت التذكير'), trailing: Text(_reminderTime.format(context)), onTap: () async {
              final value = await showTimePicker(context: context, initialTime: _reminderTime);
              if (value != null && mounted) setState(() => _reminderTime = value);
            }),
            FilledButton(onPressed: () async {
              try {
                if (_reminder) {
                  final allowed = await prayerNotificationsService.requestPermission();
                  if (!allowed) throw StateError('اسمح بالإشعارات لتفعيل التذكير.');
                  await prayerNotificationsService.scheduleKhatmaReminder(hour: _reminderTime.hour, minute: _reminderTime.minute);
                } else if (store.reminderMinutes != null) {
                  await prayerNotificationsService.cancelKhatmaReminder();
                }
                await store.start(_days, reminder: _reminder ? _reminderTime.hour * 60 + _reminderTime.minute : null);
                if (mounted) setState(() {});
              } catch (_) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر إعداد التذكير، تحقق من إذن الإشعارات.')));
              }
            }, child: const Text('ابدأ الختمة')),
          ],
        ]),
    );
  }
  Widget _stat(String label, String value) => Column(children: [
    Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
  ]);
}
