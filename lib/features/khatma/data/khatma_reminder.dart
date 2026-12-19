import '../../../core/services/prayer_notifications_service.dart';
import 'khatma_store.dart';

/// Keeps the plan and the phone's schedule together: both change, or neither.
/// [save] writes the plan that goes with the reminder at [minutes].
Future<void> saveKhatmaWithReminder(
  KhatmaStore store,
  int? minutes,
  Future<void> Function() save,
) async {
  final previous = store.reminderMinutes;
  // Completing a Khatma cancels its reminder, yet keeps the time it was at.
  final changed = minutes != previous || (minutes != null && !store.isActive);
  Future<void> schedule(int? minutes) => minutes == null
      ? prayerNotificationsService.cancelKhatmaReminder()
      : prayerNotificationsService.scheduleKhatmaReminder(
          hour: minutes ~/ 60, minute: minutes % 60);
  if (changed) {
    if (minutes != null && !await prayerNotificationsService.requestPermission()) {
      throw StateError('Notification permission denied');
    }
    final before = store.isActive ? previous : null;
    try {
      await schedule(minutes);
      await save();
    } catch (_) {
      try {
        await schedule(before);
      } catch (_) {/* The permissions are checked again on the phone. */}
      rethrow;
    }
  } else {
    await save();
  }
}
