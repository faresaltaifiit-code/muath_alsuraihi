import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/utils/western_digits.dart';
import '../../../core/utils/arabic_clock.dart';

import '../data/khatma_store.dart';
import '../../../core/services/prayer_notifications_service.dart';

class KhatmaScreen extends StatefulWidget {
  const KhatmaScreen({
    super.key,
    required this.onOpenPage,
    this.loadStore,
  });

  @visibleForTesting
  final Future<KhatmaStore> Function()? loadStore;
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
  bool _editingPlan = false;
  bool _openingPage = false;
  bool _confirmingPage = false;
  Future<bool>? _pendingReminder;

  @override
  void initState() {
    super.initState();
    (widget.loadStore?.call() ?? KhatmaStore.load()).then((value) {
      if (mounted) {
        setState(() { _store = value; if (value.reminderMinutes != null && value.isActive) _pendingReminder = prayerNotificationsService.pendingKhatmaReminder(); });
      } else {
        value.dispose();
      }
    });
  }

  @override
  void dispose() { _custom.dispose(); _store?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final colors = Theme.of(context).colorScheme;
    final doneToday = store != null && store.todayTarget > 0 && store.todayRead >= store.todayTarget;
    return PopScope(
      canPop: !_confirmingPage,
      child: Scaffold(
      appBar: AppBar(title: const Text('ختمتي')),
      body: store == null ? const QuietLoading() :
        ListView(padding: const EdgeInsets.all(16), children: [
          if (store.isActive) ...[
            Card(
              margin: EdgeInsets.zero,
              color: const Color(0xff14503f),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  const Text('رحلتك مع القرآن',
                    style: TextStyle(color: Color(0xffe5c27d), fontSize: 17)),
                  const SizedBox(height: 20),
                  Stack(alignment: Alignment.center, children: [
                    SizedBox(width: 138, height: 138,
                      child: CircularProgressIndicator(value: store.progress,
                        color: const Color(0xffe5c27d),
                        backgroundColor: Colors.white24, strokeWidth: 8)),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('${(store.progress * 100).toStringAsFixed(1)}٪',
                        style: const TextStyle(color: Colors.white,
                          fontSize: 32, fontWeight: FontWeight.bold)),
                      const Text('من الختمة',
                        style: TextStyle(color: Color(0xffe5c27d))),
                    ]),
                  ]),
                  const SizedBox(height: 22),
                  Row(children: [
                    Expanded(child: _stat('صفحة مقروءة', '${store.pagesRead}')),
                    Expanded(child: _stat('صفحة متبقية', '${KhatmaStore.pageCount - store.pagesRead}')),
                    Expanded(child: _stat('يومًا متبقيًا', '${store.daysRemaining}')),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              Row(children: [
                Icon(Icons.auto_stories_outlined, color: colors.primary, size: 30),
                const SizedBox(width: 12),
                Expanded(child: Text('ورد اليوم',
                  style: Theme.of(context).textTheme.titleLarge)),
              ]),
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
              FilledButton.icon(key: const ValueKey('khatma_read'), onPressed: (_editingPlan || _openingPage || _confirmingPage) ? null : () => _readPage(store), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), icon: const Icon(Icons.menu_book), label: Text(doneToday ? 'أكمل القراءة' : 'أكمل وردك اليوم')),
              TextButton(
                key: const ValueKey('khatma_confirm'),
                onPressed: (_editingPlan || _openingPage || _confirmingPage)
                    ? null : () => _confirmPage(store),
                child: Text('تأكيد إتمام صفحة ${store.nextPage}'),
              ),
            ]))),
            const SizedBox(height: 16),
            Card(margin: EdgeInsets.zero, child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('خطة الختمة', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                ListTile(contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.calendar_today_outlined, color: colors.primary),
                  title: const Text('مدة الختمة'), trailing: Text('${store.duration} يومًا')),
                const Divider(height: 1),
                ListTile(contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.menu_book_outlined, color: colors.primary),
                  title: const Text('الورد اليومي'), trailing: Text('${store.todayTarget} صفحة')),
                const Divider(height: 1),
                ListTile(contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.notifications_outlined, color: colors.primary),
                  title: const Text('التذكير اليومي'),
                  subtitle: store.reminderMinutes == null ? null : Text(arabicClock(
                    store.reminderMinutes! ~/ 60, store.reminderMinutes! % 60)),
                  trailing: store.reminderMinutes == null ? const Text('غير مفعّل') : FutureBuilder<bool>(future: _pendingReminder, builder: (context, state) => Text(state.data == true ? 'مجدول' : state.data == false ? 'غير مجدول حاليًا' : 'مفعّل'))),
                const Divider(height: 1),
                TextButton.icon(
                  onPressed: (_editingPlan || _openingPage || _confirmingPage) ? null : () => _editPlan(store),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل خطة الختمة')),
                Wrap(alignment: WrapAlignment.center, children: [
                  TextButton.icon(key: const ValueKey('khatma_reset'),
                    onPressed: (_editingPlan || _openingPage || _confirmingPage) ? null : () => _replacePlan(store, reset: true),
                    icon: const Icon(Icons.restart_alt), label: const Text('إعادة تعيين الختمة')),
                  TextButton.icon(key: const ValueKey('khatma_cancel'),
                    onPressed: (_editingPlan || _openingPage || _confirmingPage) ? null : () => _replacePlan(store, reset: false),
                    icon: const Icon(Icons.cancel_outlined), label: const Text('إلغاء الختمة')),
                ]),
              ]),
            )),
          ] else ...[
            if (store.pagesRead == KhatmaStore.pageCount) ...[
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
                Icon(Icons.check_circle_outline, color: colors.primary, size: 40),
                const Text('أتممت ختمة القرآن، تقبّل الله منك', textAlign: TextAlign.center),
              ]))),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xff14503f), Color(0xff176451)],
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.auto_stories_outlined,
                    color: Color(0xffe5c27d), size: 42),
                  const SizedBox(height: 12),
                  Text(
                    'ابدأ ختمتك',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'اختر المدة المناسبة لك، وسنقسم صفحات المصحف على أيامها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final n in const [7, 15, 30]) ...[
                  if (n != 7) const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: Text(n == 7 ? '7 أيام' : '$n يومًا'),
                      selected: _days == n,
                      onSelected: (_) {
                        _custom.clear();
                        setState(() => _days = n);
                      },
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            TextField(controller: _custom, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة مخصصة بالأيام (من 1 إلى 604)'), onChanged: (v) { final n = int.tryParse(v); if (n != null && n > 0 && n <= 604) setState(() => _days = n); }),
            const SizedBox(height: 12),
            Card(child: ListTile(
              leading: Icon(Icons.menu_book, color: colors.primary),
              title: const Text('متوسط الورد اليومي'),
              trailing: Text('${(KhatmaStore.pageCount / _days).ceil()} صفحة'),
              subtitle: const Text('يتوزع الورد حسب تقدمك الفعلي'),
            )),
            const SizedBox(height: 12),
            SwitchListTile(title: const Text('تذكير يومي'), value: _reminder, onChanged: (v) => setState(() => _reminder = v)),
            if (_reminder) ListTile(title: const Text('وقت التذكير'), trailing: Text(arabicClock(_reminderTime.hour, _reminderTime.minute)), onTap: () async {
              final value = await showTimePicker(context: context, initialTime: _reminderTime);
              if (value != null && mounted) setState(() => _reminderTime = value);
            }),
            FilledButton(key: const ValueKey('khatma_start'), onPressed: () async {
              try {
                if (_reminder) {
                  final allowed = await prayerNotificationsService.requestPermission();
                  if (!allowed) throw StateError('اسمح بالإشعارات لتفعيل التذكير.');
                  await prayerNotificationsService.scheduleKhatmaReminder(hour: _reminderTime.hour, minute: _reminderTime.minute);
                } else if (store.reminderMinutes != null) {
                  await prayerNotificationsService.cancelKhatmaReminder();
                }
                await store.start(_days, reminder: _reminder ? _reminderTime.hour * 60 + _reminderTime.minute : null);
                if (mounted) setState(() { _pendingReminder = _reminder ? prayerNotificationsService.pendingKhatmaReminder() : null; });
              } catch (_) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر إعداد التذكير، تحقق من إذن الإشعارات.')));
              }
            }, style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), child: const Text('ابدأ الختمة')),
          ],
          const SizedBox(height: 16),
          Card(margin: EdgeInsets.zero, child: ListTile(
            leading: Icon(Icons.history, color: colors.primary),
            title: const Text('سجل الختمات'),
            subtitle: Text('${store.history.length} ختمة مكتملة'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _confirmingPage ? null : () => _showHistory(store),
          )),
        ]),
      ),
    );
  }

  Future<void> _replacePlan(KhatmaStore store, {required bool reset}) async {
    if (_editingPlan || _openingPage || _confirmingPage || !store.isActive) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(reset ? 'إعادة تعيين الختمة؟' : 'إلغاء الختمة؟'),
      content: Text(reset ? 'ستبدأ الختمة من الصفحة الأولى بتاريخ اليوم مع الاحتفاظ بالمدة والتذكير.' : 'ستُحذف الخطة النشطة وتذكيرها، ويُحفظ سجل الختمات.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(reset ? 'إعادة التعيين' : 'إلغاء الختمة'))],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _editingPlan = true);
    final oldReminder = store.reminderMinutes;
    var reminderCancelled = false;
    try {
      if (reset) {
        await store.resetActivePlan();
      } else {
        if (oldReminder != null) {
          await prayerNotificationsService.cancelKhatmaReminder();
          reminderCancelled = true;
        }
        await store.cancelActivePlan();
      }
    } catch (_) {
      if (reminderCancelled && oldReminder != null) {
        try { await prayerNotificationsService.scheduleKhatmaReminder(hour: oldReminder ~/ 60, minute: oldReminder % 60); } catch (_) {}
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث الخطة، حاول مرة أخرى.')));
    } finally {
      if (mounted) setState(() => _editingPlan = false);
    }
  }

  Future<void> _confirmPage(KhatmaStore store) async {
    if (_confirmingPage || _openingPage || _editingPlan || !store.isActive) {
      return;
    }

    final current = store.nextPage;
    final wasDone = store.todayTarget > 0 &&
        store.todayRead >= store.todayTarget;

    setState(() => _confirmingPage = true);

    try {
      await store.markPageRead(current);

      if (!mounted) return;

      if (!wasDone &&
          store.todayTarget > 0 &&
          store.todayRead >= store.todayTarget) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أتممت ورد اليوم، تقبّل الله منك'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر حفظ تقدم القراءة، حاول مرة أخرى.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingPage = false);
      }
    }
  }

  Future<void> _readPage(KhatmaStore store) async {
    if (_openingPage || _editingPlan || _confirmingPage) return;
    setState(() => _openingPage = true);

    try {
      var page = store.nextPage;
      final session = store.readingSession;

      if (session != null) {
        final resume = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('متابعة القراءة'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.auto_stories_outlined, size: 40),
                const SizedBox(height: 16),
                Text(
                  'توقفت في جلسة القراءة السابقة عند صفحة '
                  '${session.currentPage}، ولم تؤكد تقدمك بعد.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'أول صفحة غير مؤكدة: ${store.nextPage}',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            actions: [
              FilledButton(
                key: const ValueKey('khatma_resume_session'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text('متابعة من صفحة ${session.currentPage}'),
              ),
              TextButton(
                key: const ValueKey('khatma_restart_unconfirmed'),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text('العودة إلى صفحة ${store.nextPage}'),
              ),
              TextButton(
                key: const ValueKey('khatma_cancel_resume'),
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
            ],
          ),
        );

        if (!mounted || resume == null) return;

        if (resume) {
          page = session.currentPage;
        } else {
          await store.saveReadingSession(null);
        }
      }

      if (!mounted) return;

      await widget.onOpenPage(page);
      if (!mounted) return;

      final updated = await KhatmaStore.load();
      if (!mounted) {
        updated.dispose();
        return;
      }

      setState(() => _store = updated);
      store.dispose();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر استعادة جلسة القراءة، حاول مرة أخرى.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _openingPage = false);
      }
    }
  }

  Future<void> _editPlan(KhatmaStore store) async {
    if (_editingPlan || _openingPage || _confirmingPage || !store.isActive) return;
    setState(() => _editingPlan = true);
    final previous = store.reminderMinutes;
    var duration = store.duration;
    var reminder = previous != null;
    var time = previous == null ? const TimeOfDay(hour: 20, minute: 0)
        : TimeOfDay(hour: previous ~/ 60, minute: previous % 60);
    var changedNotification = false;
    try {
      final result = await showDialog<({int days, int? reminder})>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (ctx, refresh) {
          final valid = duration >= 1 && duration <= 604;
          return AlertDialog(
            title: const Text('تعديل خطة الختمة'),
            content: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('لن تفقد الصفحات المقروءة. تُحسب المدة الإجمالية من تاريخ بدء الختمة.'),
                const SizedBox(height: 16),
                TextFormField(initialValue: '$duration',
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'المدة الإجمالية بالأيام',
                    errorText: valid ? null : 'أدخل مدة من 1 إلى 604 أيام'),
                  onChanged: (value) => refresh(() => duration = _parseDays(value))),
                const SizedBox(height: 8),
                const Text('إذا انتهت المدة الجديدة، يكون المتبقي مستحقًا اليوم.'),
                SwitchListTile(contentPadding: EdgeInsets.zero,
                  title: const Text('تذكير يومي'), value: reminder,
                  onChanged: (value) => refresh(() => reminder = value)),
                if (reminder) ListTile(contentPadding: EdgeInsets.zero,
                  title: const Text('وقت التذكير'), trailing: Text(time.format(ctx)),
                  onTap: () async {
                    final selected = await showTimePicker(context: ctx, initialTime: time);
                    if (selected != null && ctx.mounted) refresh(() => time = selected);
                  }),
              ],
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton(onPressed: !valid ? null : () => Navigator.pop(dialogContext,
                (days: duration, reminder: reminder ? time.hour * 60 + time.minute : null)),
                child: const Text('حفظ التعديلات')),
            ],
          );
        }),
      );
      if (result == null || !mounted) return;
      if (result.reminder != previous) {
        if (result.reminder != null) {
          final allowed = await prayerNotificationsService.requestPermission();
          if (!allowed) throw StateError('Notification permission denied');
          changedNotification = true;
          await prayerNotificationsService.scheduleKhatmaReminder(
            hour: result.reminder! ~/ 60, minute: result.reminder! % 60);
        } else {
          changedNotification = true;
          await prayerNotificationsService.cancelKhatmaReminder();
        }
      }
      await store.editPlan(result.days, reminder: result.reminder);
      if (mounted) {
        setState(() => _pendingReminder = result.reminder == null ? null : prayerNotificationsService.pendingKhatmaReminder());
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعديل الخطة مع حفظ تقدمك')));
      }
    } catch (_) {
      if (changedNotification) {
        try {
          if (previous == null) {
            await prayerNotificationsService.cancelKhatmaReminder();
          } else {
            await prayerNotificationsService.scheduleKhatmaReminder(
              hour: previous ~/ 60, minute: previous % 60);
          }
        } catch (_) { /* Recheck notification permissions on the device. */ }
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ التعديل، تحقق من إذن الإشعارات وحاول مجددًا')));
    } finally {
      if (mounted) setState(() => _editingPlan = false);
    }
  }

  int _parseDays(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return int.tryParse(value.trim()) ?? 0;
  }

  void _showHistory(KhatmaStore store) {
    final entries = store.history;
    showModalBottomSheet<void>(context: context, isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final l10n = MaterialLocalizations.of(ctx);
        return FractionallySizedBox(heightFactor: .75, child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text('سجل الختمات', style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('عدد الختمات المكتملة: ${entries.length}'),
            const SizedBox(height: 16),
            if (entries.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 32),
                child: Text('ستظهر ختماتك المكتملة هنا بإذن الله.', textAlign: TextAlign.center)),
            for (final entry in entries)
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.check_circle_outline, color: Theme.of(ctx).colorScheme.primary),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('ختمة مكتملة · 604 صفحات')),
                  ]),
                  const SizedBox(height: 8),
                  Text('البداية: ${westernDigits(l10n.formatMediumDate(entry.start))}'),
                  Text(entry.completedAt == null ? 'تاريخ الإتمام غير مسجل'
                    : 'الإتمام: ${westernDigits(l10n.formatMediumDate(entry.completedAt!))}'),
                  Text(entry.actualDays == null ? 'المدة المخططة: ${entry.plannedDays} يومًا'
                    : 'المدة المستغرقة: ${entry.actualDays} يومًا'),
                ],
              ))),
          ]),
        ));
      });
  }

  Widget _stat(String label, String value) => Column(children: [
    Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
    Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xffe5c27d), fontSize: 12)),
  ]);
}
