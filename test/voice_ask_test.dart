import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/features/tasmee/voice_share.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ask = 'ساهم في تحسين التسميع';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;
  setUp(() {
    cache = Directory.systemTemp.createTempSync('ask');
    messenger.setMockMethodCallHandler(paths, (_) async => cache.path);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    cache.deleteSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VoiceShare.allowed.value = false;
  });
  tearDown(() => VoiceShare.testEndpoint = null);
  setUp(rootBundle.clear);

  Future<void> open(
    WidgetTester tester,
    Widget home, {
    PlayerProvider? player,
  }) async {
    player ??= PlayerProvider.forTesting(
      handler: BaseAudioHandler(),
      surah: kSakinahAudio,
      position: Duration.zero,
    );
    final catalog = RecitationsProvider();
    await tester.runAsync(catalog.loadSurahs);
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Directionality(textDirection: TextDirection.rtl, child: home),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Tasmee asks nothing until recordings have a place', (tester) async {
    await open(tester, const TasmeeScreen());
    expect(find.text(_ask), findsNothing);
  });

  testWidgets('the first Tasmee asks, once, and fits a small phone', (tester) async {
    VoiceShare.testEndpoint = 'https://voice.test';
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // With the bars of the phone above and below.
    final ratio = tester.view.devicePixelRatio;
    tester.view.padding = tester.view.viewPadding =
        FakeViewPadding(top: 24 * ratio, bottom: 48 * ratio);
    addTearDown(tester.view.reset);
    await open(tester, const TasmeeScreen());
    expect(find.text(_ask), findsOneWidget);
    expect(find.textContaining('كاملًا'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('ليس الآن')).dy, lessThan(592));
    await tester.tap(find.text('ليس الآن'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(VoiceShare.allowed.value, isFalse);
    await open(tester, const TasmeeScreen());
    expect(find.text(_ask), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('who agrees can stop, which deletes it all unasked', (tester) async {
    VoiceShare.testEndpoint = 'https://voice.test';
    final asked = <String>[];
    VoiceShare.client = () => MockClient((request) async {
      asked.add('${request.method} ${request.url.path}');
      return http.Response('{}', 200);
    });
    addTearDown(() => VoiceShare.client = http.Client.new);
    await open(tester, const TasmeeScreen());
    await tester.tap(find.text('أوافق'));
    await tester.pumpAndSettle();
    expect(VoiceShare.allowed.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tasmee_voice_code', 'a' * 32);
    // Stopped from the settings, where anyone can also agree later.
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester, const TasmeeScreen());
    await tester.tap(find.byTooltip('إعدادات التسميع'));
    await tester.pumpAndSettle();
    final share = find.widgetWithText(
      SwitchListTile,
      'إرسال تسجيلي لتحسين التسميع',
    );
    expect(tester.widget<SwitchListTile>(share).value, isTrue);
    await tester.tap(share);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
    expect(VoiceShare.allowed.value, isFalse);
    expect(asked, ['DELETE /takes/${'a' * 32}']);
    expect(find.text('توقف الإرسال، وحُذفت تسجيلاتك.'), findsOneWidget);
    expect(await VoiceShare.hasSent(), isFalse);
    // Without internet it is told that it will be, later.
    await prefs.setString('tasmee_voice_code', 'b' * 32);
    VoiceShare.allowed.value = true;
    VoiceShare.client = () =>
        MockClient((_) => throw const SocketException('offline'));
    await tester.pumpAndSettle(const Duration(seconds: 6));
    await tester.tap(find.byTooltip('إعدادات التسميع'));
    await tester.pumpAndSettle();
    expect(find.text('إيقافه يحذف ما أرسلته من قبل.'), findsOneWidget);
    await tester.tap(share);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('عند اتصالك بالإنترنت'), findsOneWidget);
    expect(prefs.getStringList('tasmee_voice_delete'), ['b' * 32]);
    await tester.pumpAndSettle(const Duration(seconds: 6));
    await tester.tap(find.byTooltip('إعدادات التسميع'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(share).value, isFalse);
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(find.text(_ask), findsOneWidget);
  });
}
