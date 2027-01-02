import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../../core/utils/arabic_count.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/hifz_repeat.dart';
import '../../home/presentation/home_screen.dart';
import '../../mushaf/hifz/hifz_card.dart';
import '../../mushaf/presentation/professional_mushaf_screen.dart';
import '../../mushaf/presentation/mushaf_hub_screen.dart';
import '../../mushaf/presentation/mushaf_trial_index_sheet.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../mushaf/data/surah_read_request.dart';
import '../../khatma/presentation/khatma_screen.dart';
import '../../khatma/data/khatma_store.dart';
import '../../more/presentation/more_screen.dart';
import '../../surahs/presentation/recitations_screen.dart';
import '../../../providers/player_provider.dart';
import '../../qibla/qibla_screen.dart';
import '../../tasmee/tasmee_pages.dart';
import '../../tasmee/tasmee_screen.dart';
import '../../tasmee/tasmee_strip.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/mini_player.dart';
import '../../../widgets/app_layout.dart';
import '../../siraj/presentation/siraj_question.dart';

/// Set when the Khatma widget is tapped. It waits here until the main screen
/// exists, because the Khatma page needs its reader.
final khatmaOpenRequest = ValueNotifier<bool>(false);

/// Set when a reminder of «سِراج الودّ» is tapped: Home asks about that one.
final sirajAskRequest = ValueNotifier<({int slot, bool again})?>(null);

_RootNavigationScreenState? _root;

/// The reader of the Khatma over the page that asks for it, until it is closed.
Future<void> openKhatmaReader(BuildContext source, int page) async =>
    _root?._openKhatmaReader(source, page);

/// Whether the person has the home page itself in front of them.
bool homeIsInView() {
  final root = _root;
  return root != null &&
      root._index == 0 &&
      ModalRoute.of(root.context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
}

class RootNavigationScreen extends StatefulWidget {
  const RootNavigationScreen({
    super.key,
    this.readerPageBuilder,
    this.destinationBuilder,
    this.initialMushafPage,
    this.resumeReading = false,
  });

  @visibleForTesting
  final Qcf4PageBuilder? readerPageBuilder;

  @visibleForTesting
  final Widget Function(Widget destination)? destinationBuilder;
  final int? initialMushafPage;

  /// Opens the Mushaf at once, where the reader stopped.
  final bool resumeReading;

  @override
  State<RootNavigationScreen> createState() => _RootNavigationScreenState();
}

class _RootNavigationScreenState extends State<RootNavigationScreen> {
  @override
  void initState() {
    super.initState();
    _root ??= this;
    khatmaOpenRequest.addListener(_takeKhatmaRequest);
    surahReadRequest.addListener(_takeSurahRequest);
    sirajAskRequest.addListener(_takeSirajRequest);
    _takeKhatmaRequest();
    _takeSirajRequest();
    if (widget.initialMushafPage != null || widget.resumeReading) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _openReading(page: widget.initialMushafPage); });
  }

  @override
  void dispose() {
    khatmaOpenRequest.removeListener(_takeKhatmaRequest);
    surahReadRequest.removeListener(_takeSurahRequest);
    sirajAskRequest.removeListener(_takeSirajRequest);
    if (_root == this) _root = null;
    super.dispose();
  }

  void _takeKhatmaRequest() {
    if (!khatmaOpenRequest.value) return;
    khatmaOpenRequest.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_khatmaOpen) _openKhatma();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _takeSirajRequest() {
    final asked = sirajAskRequest.value;
    // A reader opened from a reminder is a second one of these.
    if (asked == null || _root != this) return;
    sirajAskRequest.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final own = ModalRoute.of(context);
      Navigator.of(context).popUntil((route) => route == own || route.isFirst);
      if (_readerOpen) _closeReader();
      setState(() => _index = 0);
      await askOfSiraj(context, asked.slot, again: asked.again);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Opens the page over the service that asked for it. Where the reader had
  /// stopped in the Mushaf stays as it was.
  Future<void> _takeSurahRequest() async {
    final page = surahReadRequest.value;
    if (page == null) return;
    surahReadRequest.value = null;
    if (_openingReader) return;
    _openingReader = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final position = prefs.getString('mushaf_reading_position');
      final last = prefs.getInt('qcf4_last_page');
      // The reader opens at the page that is kept.
      await prefs.setString('mushaf_reading_position', jsonEncode({'page': page}));
      await prefs.setInt('qcf4_last_page', page);
      if (!mounted) return;
      final route = MaterialPageRoute<void>(builder: (readerContext) =>
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: Theme.of(readerContext).brightness == Brightness.dark
                ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: ScaffoldMessenger(child: ProfessionalMushafScreen(
              catalog: fullMushafCatalog,
              pageBuilder: widget.readerPageBuilder,
              onListen: _listenToSurah,
              onRepeat: _repeatAyahs,
              onRecite: _recite,
              onRecitePage: _reciteOnPage,
              onExit: () {
                if (readerContext.mounted && ModalRoute.of(readerContext)?.isCurrent == true) {
                  Navigator.of(readerContext).pop();
                }
              },
            )),
          ));
      await Navigator.of(context).push(route);
      await route.completed;
      await (position == null ? prefs.remove('mushaf_reading_position')
          : prefs.setString('mushaf_reading_position', position));
      await (last == null ? prefs.remove('qcf4_last_page') : prefs.setInt('qcf4_last_page', last));
    } finally {
      _openingReader = false;
    }
  }

  bool _khatmaOpen = false;
  int _index = 0;
  bool _readerOpen = false;
  bool _openingReader = false;
  int _readerReturnIndex = 0;
  MushafIndexTarget? _readerTarget;

  Future<void> _openReading({
    int? page,
    MushafIndexTarget? target,
  }) async {
    page ??= target?.page;
    if (_openingReader || _readerOpen) return;
    _openingReader = true;
    try {
      if (page != null) {
        if (fullMushafCatalog.page(page) == null) return;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('mushaf_reading_position', jsonEncode({'page': page}));
        await prefs.setInt('qcf4_last_page', page);
      }
      if (!mounted) return;
      setState(() {
        _readerReturnIndex = _index;
        _readerTarget = target;
        _index = 2;
        _readerOpen = true;
      });
    } finally { _openingReader = false; }
  }

  void _closeReader() => setState(() {
    _index = _readerReturnIndex;
    _readerOpen = false;
    _readerTarget = null;
  });

  Future<String?> _listenToSurah(int number) async {
    final recitations = context.read<RecitationsProvider>();
    final player = context.read<PlayerProvider>();
    final matches = recitations.surahs.where((item) => item.number == number && item.available);
    if (matches.isEmpty) return 'تلاوة هذه السورة غير متوفرة حاليًا.';
    try {
      await player.prepareSurah(matches.first, autoplay: true);
      return player.error;
    } catch (_) {
      return 'تعذر تشغيل التلاوة. حاول مرة أخرى.';
    }
  }

  void _recite(int surah, int first, int last) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) =>
          TasmeeScreen(passage: (surah: surah, first: first, last: last))));

  /// Follows the reader on the Mushaf page itself. It is ready before it comes
  /// over the one they see, so that nothing seems to change.
  Future<void> _reciteOnPage(RecitalInMushaf recital) async {
    await TasmeePages.instance.load(recital.page);
    if (!mounted) return;
    await Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 160),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) => TasmeeScreen(recital: recital),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ));
  }

  Future<String?> _repeatAyahs(HifzPlan plan) async {
    final recitations = context.read<RecitationsProvider>();
    final player = context.read<PlayerProvider>();
    final surahs = {
      for (final item in recitations.surahs.reversed)
        if (item.available && item.number >= plan.surah && item.number <= plan.lastSurah) item.number: item,
    };
    if (surahs.isEmpty) return 'تلاوة هذه السورة غير متوفرة حاليًا.';
    return player.startHifz(surahs, plan);
  }

  Future<void> _openKhatmaReader(
    BuildContext sourceContext, int page,
  ) async {
    if (_openingReader || _readerOpen) return;
    _openingReader = true;

    try {
      if (fullMushafCatalog.page(page) == null) return;

      if (!mounted || !sourceContext.mounted) return;
      if (ModalRoute.of(sourceContext)?.isCurrent != true) return;




      if (!mounted || !sourceContext.mounted) return;
      if (ModalRoute.of(sourceContext)?.isCurrent != true) return;

      final sessionStore = await KhatmaStore.load();
      final savedSession = sessionStore.readingSession;
      sessionStore.dispose();

      final initialRangeStart =
          savedSession?.currentPage == page
              ? savedSession?.firstPage ?? page
              : page;

      if (!mounted || !sourceContext.mounted) return;
      if (ModalRoute.of(sourceContext)?.isCurrent != true) return;

      Future<void> pendingWrites = Future<void>.value();

      Future<T> enqueue<T>(Future<T> Function() action) {
        final operation = pendingWrites.then((_) => action());

        pendingWrites = operation.then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {},
        );

        return operation;
      }

      final route = MaterialPageRoute<void>(
        builder: (readerContext) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: Theme.of(readerContext).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: ScaffoldMessenger(
            child: ProfessionalMushafScreen(
              catalog: fullMushafCatalog,
              pageBuilder: widget.readerPageBuilder,
              onListen: _listenToSurah,
              onRepeat: _repeatAyahs,
              onRecite: _recite,
              onRecitePage: _reciteOnPage,
              initialKhatmaRangeStart: initialRangeStart,
              initialKhatmaPage: page,

              onReadingSessionChanged: (first, current) {
                return enqueue(() async {
                  final store = await KhatmaStore.load();

                  try {
                    await store.saveReadingSession(
                      KhatmaReadingSession(
                        firstPage: first,
                        currentPage: current,
                      ),
                    );
                  } finally {
                    store.dispose();
                  }
                });
              },

              onConfirmRead: (first, last) {
                return enqueue(
                  () => _confirmKhatmaRange(first, last),
                );
              },

              onConfirmPartialRead: (first, last, current) {
                return enqueue(
                  () => _confirmKhatmaRange(
                    first,
                    last,
                    remainingPage: current,
                  ),
                );
              },
              onExit: () {
                if (readerContext.mounted &&
                    ModalRoute.of(readerContext)?.isCurrent == true) {
                  Navigator.of(readerContext).pop();
                }
              },
            ),
          ),
        ),
      );

      await Navigator.of(sourceContext).push(route);
      await route.completed;

      await pendingWrites;
    } finally {
      _openingReader = false;
    }
  }

  Future<void> _openKhatma() async {
    _khatmaOpen = true;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (sheetContext) =>
      KhatmaScreen(onOpenPage: (page) async {
        if (page < 1 || page > fullMushafCatalog.pages.length) {
          showAppMessage(sheetContext, 'هذه الصفحة غير متاحة.');
          return;
        }
        if (!sheetContext.mounted || !mounted) return;
        await _openKhatmaReader(sheetContext, page);
      })));
    _khatmaOpen = false;
    if (mounted) setState(() {});
  }

  Future<String> _confirmKhatmaRange(
    int first,
    int last, {
    int? remainingPage,
  }) async {
    if (remainingPage != null &&
        (remainingPage != last + 1 ||
            remainingPage > KhatmaStore.pageCount)) {
      throw ArgumentError('Invalid remaining page');
    }
    if (first < 1 ||
        last > KhatmaStore.pageCount ||
        first > last) {
      throw ArgumentError('Invalid reading range');
    }

    final store = await KhatmaStore.load();

    try {
      if (!store.isActive) return 'لا توجد ختمة نشطة.';

      final wasDone = store.todayTarget > 0 &&
          store.todayRead >= store.todayTarget;

      final added = await store.markPagesRead(
        [for (var page = first; page <= last; page++) page],
        finishSession: true,
        remainingSession: remainingPage == null
            ? null
            : KhatmaReadingSession(
                firstPage: remainingPage,
                currentPage: remainingPage,
              ),
      );

      if (added == 0) {
        return 'الصفحات المحددة مسجلة مسبقًا.';
      }

      if (!store.isActive) {
        return 'أتممت ختمتك، تقبّل الله منك.';
      }

      if (!wasDone &&
          store.todayTarget > 0 &&
          store.todayRead >= store.todayTarget) {
        return 'أتممت ورد اليوم، تقبّل الله منك';
      }

      return 'تم تسجيل ${pagesCount(added)} في ختمتك.';
    } finally {
      store.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recitations = context.watch<RecitationsProvider>();
    // Not the whole player: its position changes many times a second, and every
    // tab would be rebuilt with it.
    final showMiniPlayer =
        context.select((PlayerProvider player) => player.miniPlayerVisible);
    final repeating =
        context.select((PlayerProvider player) => player.hifz.value != null);
    context.read<PlayerProvider>().setPlaylist(recitations.surahs);
    return PopScope(
      canPop: !_readerOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _readerOpen) {
          _closeReader();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      // The clock of the phone stands on the sky of Home.
      value: _index == 0 || Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: !_readerOpen,
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                HomeScreen(onOpenKahf: () => _openReading(page: 293)),
                const RecitationsScreen(),
                if (_readerOpen)
                  ProfessionalMushafScreen(
                    catalog: fullMushafCatalog,
                    pageBuilder: widget.readerPageBuilder,
                    onExit: _closeReader,
                    onListen: _listenToSurah,
                    onRepeat: _repeatAyahs,
                    onRecite: _recite,
                    onRecitePage: _reciteOnPage,
                    initialIndexTarget: _readerTarget,
                  )
                else
                  MushafHubScreen(
                    onResume: () => _openReading(),
                    onOpenPage: (page) => _openReading(page: page),
                    onOpenTarget: (target) => _openReading(target: target),
                    onOpenKhatma: _openKhatma,
                  ),
                // The compass and the location work only while this tab is open.
                if (_index == 3) const QiblaScreen() else const SizedBox.shrink(),
                const MoreScreen(),
              ].map((destination) {
                if (destination is ProfessionalMushafScreen) {
                  return destination;
                }
                return widget.destinationBuilder?.call(destination)
                    ?? destination;
              }).toList(),
            ),
          ),
          if (repeating && !_readerOpen)
            const HifzCard(compact: true),
          if (showMiniPlayer && !_readerOpen)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
              child: MiniPlayer(),
            ),
        ],
      ),
      bottomNavigationBar: _readerOpen ? null : DecoratedBox(
        decoration: BoxDecoration(
          border:
              Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        // The names stay whole in very large text on a narrow phone.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: (MediaQuery.sizeOf(context).width / 393 * 1.3).clamp(1.0, 1.3),
          child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: _SelectedNavIcon(Icons.home_outlined),
                label: 'الرئيسية'),
            NavigationDestination(
                icon: Icon(Icons.headphones_outlined),
                selectedIcon: _SelectedNavIcon(Icons.headphones_outlined),
                label: 'التلاوات'),
            NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: _SelectedNavIcon(Icons.auto_stories_outlined),
                label: 'المصحف'),
            NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: _SelectedNavIcon(Icons.explore_outlined),
                label: 'القبلة'),
            NavigationDestination(
                icon: Icon(Icons.more_horiz_rounded),
                selectedIcon: _SelectedNavIcon(Icons.more_horiz_rounded),
                label: 'المزيد'),
          ],
        )),
      ),
    )));
  }
}

class _SelectedNavIcon extends StatelessWidget {
  const _SelectedNavIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 54,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.goldAccent.withValues(alpha: .22),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Icon(icon),
      );
}
