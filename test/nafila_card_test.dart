import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/nafila_card.dart';

void main() {
  testWidgets('card shows duha and night prayer and their details', (tester) async {
    final now = DateTime.now();
    PrayerDay day(int offset) {
      final d = DateTime(now.year, now.month, now.day + offset);
      return PrayerDay(date: d, sunrise: d.add(const Duration(hours: 6)), times: {
        PrayerName.fajr: d.add(const Duration(hours: 5)),
        PrayerName.dhuhr: d.add(const Duration(hours: 12)),
        PrayerName.asr: d.add(const Duration(hours: 15)),
        PrayerName.maghrib: d.add(const Duration(hours: 18)),
        PrayerName.isha: d.add(const Duration(hours: 20)),
      });
    }
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: NafilaCard(today: day(0), tomorrow: day(1), yesterday: day(-1)),
    ))));
    await tester.pump();
    expect(find.text('الضحى'), findsOneWidget);
    expect(find.text('الثلث الأخير من الليل'), findsOneWidget);
    expect(find.text('وقت قيام الليل'), findsOneWidget);
    expect(find.text('منتصف الليل'), findsOneWidget);
    expect(find.text('الوتر'), findsNothing);
    expect(find.byIcon(Icons.notifications_none_outlined), findsNothing);
    await tester.tap(find.text('الضحى'));
    await tester.pumpAndSettle();
    expect(find.textContaining('رواه مسلم'), findsOneWidget);
    expect(find.textContaining('15 دقيقة'), findsOneWidget);
  });
}
