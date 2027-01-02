import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';
import 'package:muath_alsuraihi/features/azkar/mulk_card.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/surah_read_request.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_hub_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:muath_alsuraihi/features/navigation/presentation/root_navigation_screen.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';
import 'package:muath_alsuraihi/features/siraj/data/dear.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';

import 'mushaf_audio_controls_test.dart' show FakePlayer;
import 'mushaf_tools.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final player = FakePlayer()
      ..active = false
      ..playing = false;

    addTearDown(player.dispose);

    // Its ways into the reader are taken from the first tab.
    MushafHubScreen? hub;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider(create: (_) => RecitationsProvider()),
      ],
      child: MaterialApp(
        home: RootNavigationScreen(
          readerPageBuilder: (_, page) =>
              Center(child: Text('mock page $page')),
          destinationBuilder: (destination) {
            if (destination is HomeScreen) {
              return Column(children: [
                TextButton(
                  onPressed: () => hub!.onOpenKhatma(),
                  child: const Text('open khatma'),
                ),
                TextButton(
                  onPressed: () => hub!.onResume(),
                  child: const Text('home resume'),
                ),
              ]);
            }

            if (destination is MushafHubScreen) {
              hub = destination;
              return TextButton(
                onPressed: () => destination.onOpenPage(7),
                child: const Text('hub page 7'),
              );
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    ));

    await tester.pumpAndSettle();
  }

  testWidgets('a tapped reminder of سِراج الودّ comes back to Home and asks there', (tester) async {
    await mount(tester);
    await Siraj(people: [Dear(slot: 0, section: SirajSection.tree, name: 'أحمد', bond: Bond.maternalUncle,
        every: Every.week, since: DateTime(2026, 12))]).write(await SharedPreferences.getInstance());
    Navigator.of(tester.element(find.text('home resume'))).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('another page'))));
    await tester.pumpAndSettle();
    sirajAskRequest.value = (slot: 0, again: false);
    await tester.pumpAndSettle();
    expect(find.text('another page'), findsNothing);
    expect(find.text('هل وصلت خالك أحمد؟'), findsOneWidget);
    expect(sirajAskRequest.value, isNull);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('home resume'), findsOneWidget);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    expect(finder, findsOneWidget);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }


  Future<void> confirmProgress(
    WidgetTester tester,
    int first,
    int last, {
    bool save = true,
  }) async {
    final button =
        find.byKey(const ValueKey('khatma_record_progress'));

    // What was told of the last ones is over the tools for a moment.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await showMushafTools(tester);
    expect(button.hitTestable(), findsOneWidget);

    await tap(tester, button);

    expect(
      find.byKey(const ValueKey('khatma_range_summary')),
      findsOneWidget,
    );

    final summary = tester.widget<Text>(
      find.byKey(const ValueKey('khatma_range_summary')),
    );

    expect(summary.data, first == last
        ? 'هل أتممت قراءة الصفحة $last؟'
        : 'هل أتممت قراءة الصفحات من $first إلى $last؟');

    await tap(tester, find.byKey(ValueKey(
      save ? 'khatma_confirm_range' : 'khatma_cancel_range',
    )));
  }

  Future<void> moveTo(WidgetTester tester, int page) async {
    final view = tester.widget<PageView>(find.byType(PageView));
    view.controller!.jumpToPage(page - 1);
    await tester.pumpAndSettle();
  }


  Future<void> leaveReader(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final exit = find.byKey(
      const ValueKey('khatma_exit_without_confirmation'),
    );

    if (exit.evaluate().isNotEmpty) {
      await tap(tester, exit);
    }
  }

  Future<void> expectProgress(int count, int nextPage) async {
    final store = await KhatmaStore.load();
    expect(store.pagesRead, count);
    expect(store.nextPage, nextPage);
    store.dispose();
  }

  testWidgets('the compass works only while its tab is open', (tester) async {
    final built = <Type>[];
    final player = FakePlayer()..active = false..playing = false;
    addTearDown(player.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider(create: (_) => RecitationsProvider()),
      ],
      child: MaterialApp(home: RootNavigationScreen(destinationBuilder: (destination) {
        built.add(destination.runtimeType);
        return const SizedBox.shrink();
      })),
    ));
    await tester.pumpAndSettle();
    expect(built, isNot(contains(QiblaScreen)));
    await tap(tester, find.text('القبلة'));
    expect(built, contains(QiblaScreen));
    built.clear();
    await tap(tester, find.text('الرئيسية'));
    expect(built, isNot(contains(QiblaScreen)));
    expect(find.text('المفضلة'), findsNothing);
  });

  testWidgets(
    'khatma reader returns to its source and refreshes progress',
    (tester) async {
      final store = await KhatmaStore.load();
      await store.start(30);
      store.dispose();

      await mount(tester);
      await tap(tester, find.text('open khatma'));

      final read = find.byKey(const ValueKey('khatma_read'));

      await tap(tester, read);

      expect(find.byType(ProfessionalMushafScreen), findsOneWidget);
      expect(find.byType(KhatmaScreen, skipOffstage: false), findsOneWidget);
      expect(find.text('mock page 1'), findsOneWidget);

      await expectProgress(0, 1);

      await confirmProgress(tester, 1, 1);

      await expectProgress(1, 2);

      await tap(tester, find.byTooltip('\u0631\u062c\u0648\u0639'));

      expect(find.byType(ProfessionalMushafScreen), findsNothing);
      expect(find.byType(KhatmaScreen), findsOneWidget);

      expect(find.text(
        'أكمل من صفحة 2',
      ), findsOneWidget);

      await tap(tester, read);
      expect(find.text('mock page 2'), findsOneWidget);

      await leaveReader(tester);

      expect(find.byType(ProfessionalMushafScreen), findsNothing);
      expect(find.byType(KhatmaScreen), findsOneWidget);
      await expectProgress(1, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'ordinary reader returns to home and hub without confirming khatma',
    (tester) async {
      final store = await KhatmaStore.load();
      await store.start(30);
      store.dispose();

      await mount(tester);

      await tap(tester, find.text('home resume'));

      final reader = find.byType(ProfessionalMushafScreen);

      expect(reader, findsOneWidget);
      expect(tester.widget<ProfessionalMushafScreen>(reader).onConfirmRead, isNull);

      await tap(tester, find.byTooltip('\u0631\u062c\u0648\u0639'));

      expect(reader, findsNothing);
      expect(find.text('home resume'), findsOneWidget);

      tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      ).onDestinationSelected!(2);

      await tester.pumpAndSettle();

      await tap(tester, find.text('hub page 7'));

      expect(find.text('mock page 7'), findsOneWidget);
      expect(tester.widget<ProfessionalMushafScreen>(reader).onConfirmRead, isNull);

      await leaveReader(tester);

      expect(reader, findsNothing);
      expect(find.text('hub page 7'), findsOneWidget);

      await expectProgress(0, 1);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'confirms consecutive pages across multiple reading sessions',
    (tester) async {
      final store = await KhatmaStore.load();
      await store.start(30);
      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));
      await tap(tester, find.byKey(const ValueKey('khatma_read')));

      final progressButton =
          find.byKey(const ValueKey('khatma_record_progress'));

      expect(
        progressButton.hitTestable(),
        findsOneWidget,
      );
      final whole = tester.getRect(find.byType(PageView));
      await moveTo(tester, 2);
      expect(progressButton, findsNothing);
      expect(tester.getRect(find.byType(PageView)), whole, reason: 'the page keeps its size');
      await moveTo(tester, 1);

      await moveTo(tester, 2);
      await moveTo(tester, 3);

      await expectProgress(0, 1);

      await confirmProgress(tester, 1, 3, save: false);
      await expectProgress(0, 1);

      await confirmProgress(tester, 1, 3);
      await expectProgress(3, 4);

      await moveTo(tester, 4);
      await moveTo(tester, 5);

      await confirmProgress(tester, 4, 5);
      await expectProgress(5, 6);

      await confirmProgress(tester, 5, 5);
      await expectProgress(5, 6);

      await leaveReader(tester);

      expect(find.byType(KhatmaScreen), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('khatma_read')));
      expect(find.text('mock page 6'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'bookmark jump never confirms skipped pages',
    (tester) async {
      final store = await KhatmaStore.load();
      await store.start(30);
      store.dispose();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('qcf4_bookmark_page', 9);

      await mount(tester);

      await tap(tester, find.text('open khatma'));
      await tap(tester, find.byKey(const ValueKey('khatma_read')));

      await moveTo(tester, 2);
      await moveTo(tester, 3);

      await showMushafTools(tester);
      await tap(tester, find.byTooltip('فواصل المصحف'));

      await tap(tester, find.descendant(of: find.byKey(const ValueKey('mushaf-mark-reading')), matching: find.byIcon(Icons.bookmark)));

      expect(find.text('mock page 9'), findsOneWidget);

      await confirmProgress(tester, 9, 9);
      await expectProgress(1, 1);

      final updated = await KhatmaStore.load();

      expect(updated.isPageRead(9), isTrue);
      expect(updated.isPageRead(3), isFalse);
      expect(updated.isPageRead(4), isFalse);
      expect(updated.isPageRead(8), isFalse);

      updated.dispose();

      await leaveReader(tester);

      await tap(tester, find.byKey(const ValueKey('khatma_read')));
      expect(find.text('mock page 1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'reader automatically persists unconfirmed session',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      await tap(tester,
        find.byKey(const ValueKey('khatma_read')));

      expect(find.text('mock page 6'), findsOneWidget);

      await moveTo(tester, 7);
      await moveTo(tester, 8);
      await moveTo(tester, 9);

      final pending = await KhatmaStore.load();

      expect(pending.pagesRead, 5);
      expect(pending.nextPage, 6);
      expect(pending.readingSession?.firstPage, 6);
      expect(pending.readingSession?.currentPage, 9);

      pending.dispose();

      await confirmProgress(tester, 6, 9, save: false);

      final cancelled = await KhatmaStore.load();

      expect(cancelled.pagesRead, 5);
      expect(cancelled.readingSession?.currentPage, 9);

      cancelled.dispose();

      await confirmProgress(tester, 6, 9);

      final confirmed = await KhatmaStore.load();

      expect(confirmed.pagesRead, 9);
      expect(confirmed.nextPage, 10);
      expect(confirmed.readingSession, isNull);

      confirmed.dispose();

      await moveTo(tester, 10);
      await moveTo(tester, 11);

      await leaveReader(tester);

      final closed = await KhatmaStore.load();

      expect(closed.pagesRead, 9);
      expect(closed.readingSession?.firstPage, 10);
      expect(closed.readingSession?.currentPage, 11);

      closed.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'ordinary reading does not overwrite pending khatma session',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      await store.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 6,
          currentPage: 9,
        ),
      );

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('home resume'));

      await moveTo(tester, 2);
      await moveTo(tester, 3);

      expect(
        find.byKey(const ValueKey('khatma_record_progress')),
        findsNothing,
      );

      await leaveReader(tester);

      final restored = await KhatmaStore.load();

      expect(restored.pagesRead, 5);
      expect(restored.readingSession?.firstPage, 6);
      expect(restored.readingSession?.currentPage, 9);

      restored.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'khatma reading preserves ordinary mushaf position',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();

      const ordinaryPosition =
          '{"page":150,"landscapeOffsetPerWidth":2.5}';

      await prefs.setString(
        'mushaf_reading_position',
        ordinaryPosition,
      );

      await prefs.setInt('qcf4_last_page', 150);

      final store = await KhatmaStore.load();
      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      await store.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 6,
          currentPage: 9,
        ),
      );

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      await tap(tester,
        find.byKey(const ValueKey('khatma_read')));

      await tap(tester,
        find.byKey(const ValueKey('khatma_resume_session')));

      expect(find.text('mock page 9'), findsOneWidget);

      await moveTo(tester, 10);
      await confirmProgress(tester, 6, 10);
      await expectProgress(10, 11);

      await leaveReader(tester);

      expect(
        prefs.getString('mushaf_reading_position'),
        ordinaryPosition,
      );

      expect(prefs.getInt('qcf4_last_page'), 150);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tap(tester, find.text('home resume'));

      expect(find.text('mock page 150'), findsOneWidget);

      await expectProgress(10, 11);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'restores pending khatma session after reopening',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      await store.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 6,
          currentPage: 9,
        ),
      );

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      final read = find.byKey(const ValueKey('khatma_read'));

      await tap(tester, read);

      expect(
        find.byKey(const ValueKey('khatma_resume_session')),
        findsOneWidget,
      );

      await tap(tester,
        find.byKey(const ValueKey('khatma_cancel_resume')));

      await expectProgress(5, 6);

      await tap(tester, read);

      await tap(tester,
        find.byKey(const ValueKey('khatma_resume_session')));

      expect(find.text('mock page 9'), findsOneWidget);

      await expectProgress(5, 6);

      await confirmProgress(tester, 6, 9);

      await expectProgress(9, 10);

      final confirmed = await KhatmaStore.load();

      expect(confirmed.readingSession, isNull);

      confirmed.dispose();

      await leaveReader(tester);

      await tap(tester, read);

      expect(find.text('mock page 10'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'returning to first unread page keeps confirmed progress',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      await store.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 6,
          currentPage: 9,
        ),
      );

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      await tap(tester,
        find.byKey(const ValueKey('khatma_read')));

      await tap(tester,
        find.byKey(const ValueKey('khatma_restart_unconfirmed')));

      expect(find.text('mock page 6'), findsOneWidget);

      await expectProgress(5, 6);

      final pending = await KhatmaStore.load();

      expect(pending.readingSession?.firstPage, 6);
      expect(pending.readingSession?.currentPage, 6);

      pending.dispose();

      await moveTo(tester, 7);

      await confirmProgress(tester, 6, 7);
      await expectProgress(7, 8);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'partial confirmation excludes the current page',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      await tap(tester,
        find.byKey(const ValueKey('khatma_read')));

      await moveTo(tester, 7);
      await moveTo(tester, 8);
      await moveTo(tester, 9);

      final progressButton = find.byKey(
        const ValueKey('khatma_record_progress'),
      );

      await showMushafTools(tester);
      await tap(tester, progressButton);

      await tap(tester, find.byKey(
        const ValueKey('khatma_confirm_partial_range'),
      ));

      await expectProgress(8, 9);

      expect(find.text('mock page 9'), findsOneWidget);

      final pending = await KhatmaStore.load();

      expect(pending.isPageRead(9), isFalse);
      expect(pending.readingSession?.firstPage, 9);
      expect(pending.readingSession?.currentPage, 9);

      pending.dispose();

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tap(tester, progressButton);

      expect(
        find.byKey(
          const ValueKey('khatma_confirm_partial_range'),
        ),
        findsNothing,
      );

      await tap(tester,
        find.byKey(const ValueKey('khatma_cancel_range')));

      await moveTo(tester, 10);

      await confirmProgress(tester, 9, 10);

      await expectProgress(10, 11);

      final confirmed = await KhatmaStore.load();

      expect(confirmed.readingSession, isNull);

      confirmed.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'partial exit preserves the current page for resuming',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      await store.markPagesRead([1, 2, 3, 4, 5]);

      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      final read =
          find.byKey(const ValueKey('khatma_read'));

      await tap(tester, read);

      await moveTo(tester, 7);
      await moveTo(tester, 8);
      await moveTo(tester, 9);

      await showMushafTools(tester);
      await tap(tester, find.byTooltip('رجوع'));

      await tap(tester, find.byKey(
        const ValueKey('khatma_confirm_partial_exit'),
      ));

      expect(find.byType(KhatmaScreen), findsOneWidget);

      await expectProgress(8, 9);

      final pending = await KhatmaStore.load();

      expect(pending.readingSession?.firstPage, 9);
      expect(pending.readingSession?.currentPage, 9);

      pending.dispose();

      await tap(tester, read);

      await tap(tester, find.byKey(
        const ValueKey('khatma_resume_session'),
      ));

      expect(find.text('mock page 9'), findsOneWidget);

      await confirmProgress(tester, 9, 9);

      await expectProgress(9, 10);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('khatma_confirm_exit')),
        findsNothing,
      );

      expect(find.byType(KhatmaScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'first page has no partial option and exit does not count reading',
    (tester) async {
      final store = await KhatmaStore.load();

      await store.start(30);
      store.dispose();

      await mount(tester);

      await tap(tester, find.text('open khatma'));

      await tap(tester,
        find.byKey(const ValueKey('khatma_read')));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('khatma_confirm_exit')),
        findsOneWidget,
      );

      expect(
        find.byKey(
          const ValueKey('khatma_confirm_partial_exit'),
        ),
        findsNothing,
      );

      await tap(tester, find.byKey(
        const ValueKey('khatma_continue_reading'),
      ));

      expect(find.text('mock page 1'), findsOneWidget);

      await expectProgress(0, 1);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(
        const ValueKey('khatma_exit_without_confirmation'),
      ));

      expect(find.byType(KhatmaScreen), findsOneWidget);

      await expectProgress(0, 1);

      final pending = await KhatmaStore.load();

      expect(pending.readingSession?.firstPage, 1);
      expect(pending.readingSession?.currentPage, 1);

      pending.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a tap on the Khatma widget opens the Khatma once', (tester) async {
    // It arrived while the app was still starting.
    khatmaOpenRequest.value = true;
    await mount(tester);
    expect(find.byType(KhatmaScreen), findsOneWidget);
    khatmaOpenRequest.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(KhatmaScreen, skipOffstage: false), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(KhatmaScreen), findsNothing);
    khatmaOpenRequest.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(KhatmaScreen), findsOneWidget);
  });

  testWidgets('al-Mulk opens over the adhkar and leaves the place in the Mushaf', (tester) async {
    expect(fullMushafCatalog.page(MulkCard.page)!.ranges.any(
        (part) => part.surah == MulkCard.surah && part.firstVerse == 1), isTrue);
    SharedPreferences.setMockInitialValues({
      'qcf4_last_page': 7, 'mushaf_reading_position': '{"page":7}'});
    await mount(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: MulkCard())));
    await tester.pumpAndSettle();
    await tap(tester, find.text('اقرأ'));
    expect(surahReadRequest.value, isNull);
    expect(find.text('mock page ${MulkCard.page}'), findsOneWidget);
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(MulkCard), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qcf4_last_page'), 7);
    expect(prefs.getString('mushaf_reading_position'), '{"page":7}');
  });
}
