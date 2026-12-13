import 'package:flutter/services.dart';

/// Metadata read from the operating system; original requests remain native.
class PendingNotificationSnapshot {
  const PendingNotificationSnapshot({required this.identifier, required this.title, required this.body, required this.triggerType, required this.repeats, this.next, this.payload, this.components = const {}, this.timeZone});
  final String identifier, title, body, triggerType;
  final bool repeats;
  final DateTime? next;
  final String? payload, timeZone;
  final Map<String, int> components;

  factory PendingNotificationSnapshot.fromMap(Map<Object?, Object?> value) {
    final rawComponents = value['components'];
    final milliseconds = value['nextMilliseconds'];
    return PendingNotificationSnapshot(
      identifier: value['identifier'] as String,
      title: value['title'] as String? ?? '',
      body: value['body'] as String? ?? '',
      triggerType: value['triggerType'] as String? ?? 'other',
      repeats: value['repeats'] as bool? ?? false,
      next: milliseconds is num ? DateTime.fromMillisecondsSinceEpoch(milliseconds.toInt()) : null,
      payload: value['payload'] as String?,
      timeZone: value['timeZone'] as String?,
      components: rawComponents is Map ? rawComponents.map((key, value) => MapEntry(key.toString(), (value as num).toInt())) : const {},
    );
  }
}

class PendingNotificationBridge {
  const PendingNotificationBridge();
  static const channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_notifications');
  Future<List<PendingNotificationSnapshot>> read() async {
    final rows = await channel.invokeListMethod<Object?>('getPendingSchedule');
    if (rows == null) throw StateError('تعذر قراءة الإشعارات المجدولة');
    return rows.map((row) => PendingNotificationSnapshot.fromMap(Map<Object?, Object?>.from(row as Map))).toList(growable: false);
  }
}
