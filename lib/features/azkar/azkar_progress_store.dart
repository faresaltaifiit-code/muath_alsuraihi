import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Each day, period and prayer has an independent resumable session.
class AzkarProgressStore {
  AzkarProgressStore._(this.preferences, this._sessions);
  static const storageKey = 'azkar_sessions_v2';
  final SharedPreferences preferences;
  final Map<String, dynamic> _sessions;
  static String dayKey(DateTime day) => '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  static String sessionKey(DateTime day, String period, {String? prayer}) => '${dayKey(day)}|$period|${prayer ?? ''}';
  static Future<AzkarProgressStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> sessions = {};
    try { sessions = Map<String, dynamic>.from(jsonDecode(prefs.getString(storageKey) ?? '{}') as Map); } catch (_) { /* Preserve unrelated preferences. */ }
    return AzkarProgressStore._(prefs, sessions);
  }
  Map<String, int> counts(String key) {
    final entry = _sessions[key];
    if (entry is! Map || entry['counts'] is! Map) return {};
    return (entry['counts'] as Map).map((k, v) => MapEntry(k.toString(), v is int && v >= 0 ? v : 0));
  }
  int index(String key) { final value = _sessions[key]; return value is Map && value['index'] is int ? value['index'] as int : 0; }
  bool completed(String key, Map<String, int> targets) {
    if (targets.isEmpty) return false;
    final values = counts(key);
    return targets.entries.every((e) => (values[e.key] ?? 0) >= e.value);
  }
  Future<void> save(String key, Map<String, int> counts, int index) async {
    final previous = _sessions[key];
    _sessions[key] = {'counts': Map<String, int>.from(counts), 'index': index};
    try {
      if (!await preferences.setString(storageKey, jsonEncode(_sessions))) throw StateError('تعذر حفظ تقدم الأذكار');
    } catch (_) {
      if (previous == null) { _sessions.remove(key); } else { _sessions[key] = previous; }
      rethrow;
    }
  }
}
