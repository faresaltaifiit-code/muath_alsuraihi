import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/pending_notification_snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('reads iOS schedule metadata without changing the pending requests', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(PendingNotificationBridge.channel, (call) async {
      expect(call.method, 'getPendingSchedule');
      return [{'identifier': '45000', 'title': 'الكهف', 'body': 'تذكير', 'triggerType': 'calendar', 'repeats': true, 'nextMilliseconds': 1800000000000, 'payload': 'open_kahf', 'components': {'weekday': 6, 'hour': 9}, 'timeZone': 'Asia/Riyadh'}];
    });
    final rows = await const PendingNotificationBridge().read();
    expect(rows.single.identifier, '45000');
    expect(rows.single.repeats, isTrue);
    expect(rows.single.next!.millisecondsSinceEpoch, 1800000000000);
    expect(rows.single.components['hour'], 9);
    expect(rows.single.payload, 'open_kahf');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(PendingNotificationBridge.channel, null);
  });
}
