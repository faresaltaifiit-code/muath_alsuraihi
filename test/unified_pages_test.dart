import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/core/utils/arabic_clock.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/more/presentation/feedback_screen.dart';
import 'package:muath_alsuraihi/features/more/presentation/notification_settings_screen.dart';
import 'package:muath_alsuraihi/features/surahs/presentation/recitations_screen.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';
import 'package:muath_alsuraihi/providers/favorites_provider.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

class _Recitations extends RecitationsProvider {
  @override
  bool get isLoading => false;
  @override
  String? get errorMessage => null;
  @override
  List<SurahModel> get surahs => [
        for (final (number, name, seconds) in const [
          (1, 'الفاتحة', 60), (2, 'البقرة', 7200), (114, 'الناس', 40),
        ])
          SurahModel.fromJson({
            'number': number, 'name': name, 'duration_seconds': seconds,
            'duration_text': '$seconds', 'audio_path': '$number.mp3',
          }),
      ];
}

class _Prayers extends PrayerTimesProvider {
  bool on = false;
  int before = 0;
  @override
  bool get isLoaded => true;
  @override
  bool get alertsEnabled => on;
  @override
  int get preAdhanReminderMinutes => before;
  @override
  Future<void> setAlertsEnabled(bool enabled,
      {bool requestLocation = false, bool permissionGranted = false}) async {
    on = enabled;
    notifyListeners();
  }
  @override
  Future<void> setPreAdhanReminderMinutes(int minutes) async {
    before = minutes;
    notifyListeners();
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, Widget page,
      {Brightness brightness = Brightness.light, _Prayers? prayers}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<RecitationsProvider>(create: (_) => _Recitations()),
        ChangeNotifierProvider(create: (_) => DownloadsProvider()),
        ChangeNotifierProvider(create: (_) => FavoritesProvider()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()),
        ChangeNotifierProvider<PrayerTimesProvider>(create: (_) => prayers ?? _Prayers()),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.light ? AppTheme.light : AppTheme.dark,
        home: Directionality(textDirection: TextDirection.rtl, child: page),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  for (final brightness in Brightness.values) {
    testWidgets('recitations are searched, filtered and opened by juz in $brightness', (tester) async {
      await show(tester, const RecitationsScreen(), brightness: brightness);
      expect(find.text('سورة البقرة'), findsOneWidget);
      await tester.tap(find.text('القصيرة'));
      await tester.pumpAndSettle();
      expect(find.text('سورة البقرة'), findsNothing);
      expect(find.text('سورة الناس'), findsOneWidget);
      await tester.tap(find.text('الكل'));
      await tester.enterText(find.byType(TextField).first, 'البقره');
      await tester.pumpAndSettle();
      expect(find.text('سورة البقرة'), findsOneWidget);
      expect(find.text('سورة الفاتحة'), findsNothing);
      await tester.tap(find.text('الأجزاء'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جزء عمّ').first);
      await tester.pumpAndSettle();
      expect(find.text('سورة الناس'), findsOneWidget);
      expect(find.text('سورة الفاتحة'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the prayer and the adhkar share one switch', (tester) async {
    final prayers = _Prayers();
    await show(tester, const NotificationSettingsScreen(), prayers: prayers);
    for (final title in ['الأذان', 'أذكار الصباح', 'أذكار المساء', 'أذكار النوم', 'سورة الكهف']) {
      expect(find.text(title), findsOneWidget);
    }
    // That one, and the three that are optional, all on one page.
    expect(find.byType(Switch), findsNWidgets(4));
    expect(find.text('قراءة القرآن'), findsNothing);
    expect(find.text('بصوت القارئ معاذ، كل ليلة جمعة'), findsOneWidget);
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
    final before = find.byKey(const ValueKey('notifications-before-adhan'));
    expect(tester.widget<Switch>(before).onChanged, isNull);
    await tester.tap(find.byKey(const ValueKey('notifications-together')));
    await tester.pumpAndSettle();
    expect(prayers.on, isTrue);
    await tester.tap(before);
    await tester.pumpAndSettle();
    // The times show by themselves, and leaving them keeps the reminder on.
    expect(prayers.before, 15);
    expect(find.text('تذكير قبل الأذان'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('تذكير قبل الأذان'), findsNothing);
    expect(prayers.before, 15);
    await tester.tap(before);
    await tester.pumpAndSettle();
    expect(prayers.before, 0);
    expect(find.text('تذكير قبل الأذان'), findsNothing);
    await tester.tap(before);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('بـ 5'));
    await tester.pumpAndSettle();
    expect(prayers.before, 5);
    // The recited verse waits for the listener to ask for it.
    final verse = find.byKey(const ValueKey('notifications-qiyam-verse'));
    expect(tester.widget<Switch>(verse).value, isFalse);
    await tester.tap(verse);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(verse).value, isTrue);
    expect((await SharedPreferences.getInstance()).getBool(qiyamVerseKey), isTrue);
    expect(find.text('5 دقائق'), findsOneWidget);
    // No khatma is running.
    expect(tester.widget<Switch>(find.byKey(const ValueKey('notifications-wird'))).onChanged, isNull);
    expect(find.text('ابدأ ختمة أولًا'), findsOneWidget);
  });

  for (final (size, top, bottom) in const [(Size(393, 852), 59.0, 34.0), (Size(390, 844), 47.0, 34.0), (Size(440, 956), 62.0, 34.0)]) {
    testWidgets('the reminders fill one page without scrolling on $size', (tester) async {
      await show(tester, const NotificationSettingsScreen());
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
      tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
    });
  }

  testWidgets('the wird reminder belongs to a running khatma', (tester) async {
    final store = await KhatmaStore.load();
    await store.start(30);
    store.dispose();
    await show(tester, const NotificationSettingsScreen());
    expect(find.text('كل يوم ${arabicClock(20, 0)}'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const ValueKey('notifications-wird'))).onChanged, isNotNull);
  });

  testWidgets('feedback counts its letters and refuses to send nothing', (tester) async {
    await show(tester, const FeedbackScreen());
    expect(find.text('0/2000'), findsOneWidget);
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب ملاحظتك، بحد أقصى'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'شكرًا');
    await tester.pumpAndSettle();
    expect(find.text('${'شكرًا'.characters.length}/2000'), findsOneWidget);
  });
}
