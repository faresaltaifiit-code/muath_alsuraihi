import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final saved in [true, false]) {
    test('restores prayer alert preference $saved', () async {
      SharedPreferences.setMockInitialValues({'prayer_alerts_enabled': saved, 'azkar_reminder_evening': true});
      final provider = PrayerTimesProvider();
      await provider.load();
      expect(provider.isLoaded, isTrue);
      expect((await SharedPreferences.getInstance()).getBool('unified_notifications_v255'), saved);
      expect(provider.alertsEnabled, saved);
      await provider.enableAlertsIfNotConfigured();
      expect(provider.alertsEnabled, saved);
      provider.dispose();
    });
  }
}
