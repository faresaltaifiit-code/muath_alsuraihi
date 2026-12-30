import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/khatma_reminder.dart';
import '../data/khatma_store.dart';
import 'khatma_plan_form.dart';

/// Edits the running plan, begins it anew or cancels it, wherever it is shown.
/// [run] is the page at work: it does the change, or says what failed.
Future<void> showKhatmaOptions(
  BuildContext context,
  KhatmaStore store,
  Future<void> Function(Future<void> Function() change, String failed) run,
) async {
  final option = await showAppMenu<String>(context, title: 'خيارات الختمة', items: const [
    (
      value: 'khatma_edit',
      icon: Icons.tune_rounded,
      color: AppColors.emerald,
      title: 'تعديل الخطة',
      subtitle: 'المدة والورد والتذكير',
    ),
    (
      value: 'khatma_reset',
      icon: Icons.restart_alt_rounded,
      color: AppColors.goldAccent,
      title: 'ابدأ من الصفحة الأولى',
      subtitle: 'نفس الخطة من جديد',
    ),
    (
      value: 'khatma_cancel',
      icon: Icons.delete_outline_rounded,
      color: AppColors.favoriteRed,
      title: 'إلغاء الختمة',
      subtitle: 'يوقف الختمة الحالية',
    ),
  ]);
  if (option == null || !context.mounted || !store.isActive) return;
  if (option == 'khatma_edit') return editKhatmaPlan(context, store, run);

  final reset = option == 'khatma_reset';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: reset ? Icons.restart_alt_rounded : Icons.auto_stories_outlined,
      title: reset ? 'ابدأ من الصفحة الأولى؟' : 'إلغاء الختمة؟',
      content: Text(reset
          ? 'ستبدأ الختمة من الصفحة الأولى بتاريخ اليوم مع الاحتفاظ بالمدة والتذكير.'
          : 'ستُحذف الخطة النشطة وتذكيرها، ويُحفظ سجل الختمات.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(context, true),
            child: Text(reset ? 'ابدأ من جديد' : 'إلغاء الختمة')),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await run(reset ? store.resetActivePlan : () => _cancel(store), 'تعذر تحديث الخطة، حاول مرة أخرى.');
}

Future<KhatmaPlan?> askKhatmaPlan(BuildContext context, KhatmaStore store) =>
    Navigator.of(context).push(MaterialPageRoute<KhatmaPlan>(
        builder: (_) => KhatmaPlanScreen(store: store)));

/// Another length or reminder for the running plan; what was read stays.
Future<void> editKhatmaPlan(BuildContext context, KhatmaStore store,
    Future<void> Function(Future<void> Function(), String) run) async {
  final plan = await askKhatmaPlan(context, store);
  if (plan == null || !context.mounted) return;
  // The plan keeps its first day, so the days already spent are part of it.
  final days = plan.days == store.daysRemaining
      ? store.duration
      : (store.daysElapsed + plan.days).clamp(1, KhatmaStore.pageCount);
  await run(() async {
    await saveKhatmaWithReminder(store, plan.reminder,
        () => store.editPlan(days, reminder: plan.reminder, split: plan.split));
    if (context.mounted) showAppMessage(context, 'تم تعديل الخطة مع حفظ تقدمك', done: true);
  }, 'تعذر حفظ الخطة، تحقق من إذن الإشعارات وحاول مجددًا.');
}

/// The plan goes with its reminder, or neither does.
Future<void> _cancel(KhatmaStore store) async {
  final reminder = store.reminderMinutes;
  if (reminder != null) await prayerNotificationsService.cancelKhatmaReminder();
  try {
    await store.cancelActivePlan();
  } catch (_) {
    if (reminder != null) {
      try {
        await prayerNotificationsService.scheduleKhatmaReminder(hour: reminder ~/ 60, minute: reminder % 60);
      } catch (_) {/* The failure of the plan itself is what is told of. */}
    }
    rethrow;
  }
}
