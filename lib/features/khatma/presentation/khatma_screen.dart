import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../widgets/app_design_widgets.dart';

import '../data/khatma_reminder.dart';
import '../data/khatma_store.dart';
import 'khatma_cards.dart';
import 'khatma_options.dart';
import 'khatma_plan_form.dart';
import 'khatma_resume.dart';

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
  bool _editingPlan = false;
  bool _openingPage = false;
  bool _confirmingPage = false;

  @override
  void initState() {
    super.initState();
    (widget.loadStore?.call() ?? KhatmaStore.load()).then((value) {
      if (mounted) {
        setState(() { _store = value; });
      } else {
        value.dispose();
      }
    });
  }

  @override
  void dispose() { _store?.dispose(); super.dispose(); }

  bool get _busy => _editingPlan || _openingPage || _confirmingPage;

  void _say(String message, {bool done = false}) =>
      showAppMessage(context, message, done: done);

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final completed = store != null &&
        !store.isActive && store.pagesRead == KhatmaStore.pageCount;
    return PopScope(
      canPop: !_confirmingPage,
      child: Scaffold(
        appBar: AppBar(
          title: Text(store == null || store.isActive || completed
              ? 'ختمتي'
              : 'ختمة جديدة'),
          actions: [if (store != null && store.isActive) _menu(store)],
        ),
        body: store == null
            ? const QuietLoading()
            : ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                children: [
                  if (store.isActive)
                    ..._active(store)
                  else if (completed)
                    ..._completed(store)
                  else
                    KhatmaPlanForm(
                        store: store, onSubmit: (plan) => _start(store, plan)),
                  if (!completed && store.history.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    AppListCard(children: [_historyRow(store)]),
                  ],
                ],
              ),
      ),
    );
  }

  List<Widget> _active(KhatmaStore store) => [
        KhatmaProgressCard(store: store),
        const SizedBox(height: 12),
        KhatmaTodayCard(
          store: store,
          onRead: _busy ? null : () => _readPage(store),
          onLog: _busy ? null : () => _logReading(store),
        ),
        const SizedBox(height: 12),
        KhatmaJuzGrid(store: store),
        const SizedBox(height: 12),
        AppListCard(children: [
          AppListRow(
            icon: Icons.tune_rounded,
            title: 'خطة الختمة',
            subtitle: '${daysCount(store.duration)} · '
                '${switch (store.reminderMinutes) {
              null => 'بلا تذكير',
              final minutes =>
                'تذكير ${arabicClock(minutes ~/ 60, minutes % 60)}',
            }}',
            onTap: _busy ? null : () => editKhatmaPlan(context, store, _change),
          ),
        ]),
      ];

  List<Widget> _completed(KhatmaStore store) => [
        KhatmaCompletedCard(store: store),
        const SizedBox(height: 14),
        FilledButton(
          key: const ValueKey('khatma_again'),
          style: mainButtonStyle,
          onPressed: _busy
              ? null
              : () => _start(store, (
                    days: store.duration,
                    from: 1,
                    reminder: store.reminderMinutes,
                    split: store.splitByPrayers,
                  )),
          child: const Text('ابدأ ختمة جديدة بنفس الخطة'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('khatma_other_plan'),
          style: secondButtonStyle(context),
          onPressed: _busy
              ? null
              : () async {
                  final plan = await askKhatmaPlan(context, store);
                  if (plan != null && mounted) await _start(store, plan);
                },
          child: const Text('غيّر الخطة'),
        ),
        const AppSectionTitle('سجل الختمات'),
        KhatmaHistoryList(history: store.history),
      ];

  Widget _historyRow(KhatmaStore store) => AppListRow(
        icon: Icons.history_rounded,
        color: AppColors.goldAccent,
        title: 'سجل الختمات',
        subtitle: khatmasCount(store.history.length),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('سجل الختمات')),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
              children: [KhatmaHistoryList(history: store.history)],
            ),
          ),
        )),
      );

  Widget _menu(KhatmaStore store) => IconButton(
        key: const ValueKey('khatma_menu'),
        tooltip: 'خيارات الختمة',
        icon: const Icon(Icons.more_vert_rounded),
        onPressed: _busy
            ? null
            : () => showKhatmaOptions(context, store, _change),
      );

  Future<void> _start(KhatmaStore store, KhatmaPlan plan) =>
      _change(() => saveKhatmaWithReminder(store, plan.reminder, () => store.start(plan.days,
          reminder: plan.reminder, from: plan.from, split: plan.split)),
          'تعذر حفظ الخطة، تحقق من إذن الإشعارات وحاول مجددًا.');

  Future<void> _change(Future<void> Function() change, String failed) async {
    if (_busy) return;
    setState(() => _editingPlan = true);
    try {
      await change();
    } catch (_) {
      if (mounted) _say(failed);
    } finally {
      if (mounted) setState(() => _editingPlan = false);
    }
  }

  /// For what was read away from the app, or without confirming it.
  Future<void> _logReading(KhatmaStore store) async {
    if (_busy || !store.isActive) return;
    final first = store.nextPage;
    final last = await showKhatmaPageSheet(
      context,
      title: 'إلى أين وصلت؟',
      hint: 'مفيد إذا قرأت من مصحف ورقي',
      label: 'آخر صفحة قرأتها',
      placeLabel: 'آخر آية في الصفحة',
      placeAtEnd: true,
      page: math.max(first, store.todayEnd),
      first: first,
      action: 'سجّل',
      summary: (last) {
        final pages = store.unreadUntil(last).length;
        return (
          'سيُسجَّل لك ${pagesCount(pages, two: 'صفحتان')}',
          '${first == last ? 'صفحة $first' : 'من $first إلى $last'}'
              '${last >= store.todayEnd ? '، ويكتمل ورد اليوم' : ''}',
        );
      },
    );
    if (last == null || !mounted || _busy) return;
    final wasDone = store.todayRead >= store.todayTarget;
    setState(() => _confirmingPage = true);
    try {
      final session = store.readingSession;
      await store.markPagesRead(store.unreadUntil(last),
          finishSession: session != null && session.currentPage <= last);
      if (mounted && store.isActive && !wasDone &&
          store.todayRead >= store.todayTarget) {
        _say('أتممت ورد اليوم، تقبّل الله منك', done: true);
      }
    } catch (_) {
      if (mounted) _say('تعذر حفظ تقدم القراءة، حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _confirmingPage = false);
    }
  }

  Future<void> _readPage(KhatmaStore store) async {
    if (_openingPage || _editingPlan || _confirmingPage) return;
    setState(() => _openingPage = true);

    try {
      final page = await khatmaPageToRead(context, store);
      if (page == null || !mounted) return;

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
        showAppMessage(context, 'تعذر استعادة جلسة القراءة، حاول مرة أخرى.');
      }
    } finally {
      if (mounted) {
        setState(() => _openingPage = false);
      }
    }
  }
}
