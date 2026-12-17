import '../data/mushaf_marker_geometry.dart';
import '../data/mushaf_ayah_geometry.dart';
import '../data/mushaf_review_marks.dart';
import 'mushaf_review_overlay.dart';
import 'mushaf_ayah_overlay.dart';
import 'mushaf_marker_preview.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'mushaf_remote_page.dart';
import '../data/mushaf_remote_store.dart';
import '../data/mushaf_remote_appearance_store.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mushaf_appearance.dart';
import '../data/mushaf_marks.dart';
import '../data/mushaf_side_marks.dart';
import '../hifz/hifz_card.dart';
import '../hifz/hifz_setup_sheet.dart';
import 'mushaf_ayah_bar.dart';
import 'mushaf_marks_sheet.dart';
import 'mushaf_appearance_picker.dart';
import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_verse_search.dart';
import '../data/mushaf_content_bounds.dart';
import '../data/mushaf_lines.dart';
import '../data/mushaf_tajweed.dart';
import '../data/mushaf_safe_fit_bounds.dart';
import 'mushaf_trial_index_sheet.dart';
import 'mushaf_audio_controls.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/hifz_repeat.dart';
import '../../../providers/player_provider.dart';

typedef Qcf4PageBuilder = Widget Function(BuildContext context, int page);

class ProfessionalMushafScreen extends StatefulWidget {
  const ProfessionalMushafScreen({
    super.key,
    this.onExit,
    this.pageBuilder,
    this.preferencesLoader,
    this.onListen,
    this.onRepeat,
    this.onRecite,
    this.catalog,
    this.onConfirmRead,
    this.onConfirmPartialRead,
    this.onReadingSessionChanged,
    this.initialKhatmaRangeStart,
    this.initialKhatmaPage,
    this.verseLoader,
    this.initialIndexTarget,
    this.reviewGeometryLoader,
    this.reviewMarkerForPage,
  });

  final MushafIndexTarget? initialIndexTarget;
  @visibleForTesting
  final Future<MushafReviewPageGeometry?> Function(int page)? reviewGeometryLoader;
  @visibleForTesting
  final MushafMarkerPage? Function(int page)? reviewMarkerForPage;

  final MushafCatalog? catalog;
  final Future<String> Function(int first, int last)? onConfirmRead;

  final Future<String> Function(
    int first,
    int last,
    int current,
  )? onConfirmPartialRead;

  final Future<void> Function(int first, int current)?
      onReadingSessionChanged;

  final int? initialKhatmaRangeStart;
  final int? initialKhatmaPage;

  @visibleForTesting
  final Future<MushafVerseSearchIndex> Function(MushafCatalog)? verseLoader;
  final VoidCallback? onExit;
  @visibleForTesting
  final Qcf4PageBuilder? pageBuilder;
  @visibleForTesting
  final Future<SharedPreferences> Function()? preferencesLoader;
  final Future<String?> Function(int surahNumber)? onListen;

  /// Starts repeating a range of ayahs. Returns a message for the reader.
  final Future<String?> Function(HifzPlan plan)? onRepeat;

  /// Opens Tasmee for these ayahs, and comes back to the page.
  final void Function(int surah, int first, int last)? onRecite;

  @override
  State<ProfessionalMushafScreen> createState() =>
      _ProfessionalMushafScreenState();
}

class _ProfessionalMushafScreenState extends State<ProfessionalMushafScreen> with WidgetsBindingObserver {
  final PageController _pages = PageController();
  final ScrollController _vertical = ScrollController();
  final Map<int, ScrollController> _reviewHorizontal = {};
  final Map<int, TransformationController> _transforms = {};
  final Map<int, VoidCallback> _listeners = {};
  final ValueNotifier<bool> _zoomed = ValueNotifier(false);
  final ValueNotifier<double> _zoomScale = ValueNotifier(1);
  double _preferredZoom = 1;
  double _landscapeZoom = 1;

  final Map<int, Offset> _landscapePointers = {};
  bool _landscapePinching = false;
  double _pinchStartDistance = 0;
  double _pinchStartZoom = 1;
  double? _pendingPinchZoom;
  bool _pinchFrameQueued = false;
  bool _pinchSavePending = false;
  bool _portraitPinchChanged = false;
  bool _landscapePinchChanged = false;
  double _portraitPinchStartZoom = 1;
  static const double _temporaryPinchLimit = 1.25;
  bool _fitText = false;
  bool _modeChanged = false;
  static const _modeKey = 'mushaf_reading_fit_text_v224';
  Rect? _fitBounds(int page) => _fitText ? mushafSafeFitBounds[page] : null;
  MushafCatalog get _catalog => widget.catalog ?? trialCatalog;
  int get _pageCount => _catalog.pages.length;
  bool get _fullEdition => _pageCount > 4;
  MushafPageEntry _entry(int page) => _catalog.page(page)!;
  int _page = 1;
  MushafIndexTarget? _selectedVerseTarget;

  bool _validVerseTarget(MushafIndexTarget? target) {
    if (target == null ||
        target.surah == null ||
        target.verse == null) {
      return false;
    }

    final entry = _catalog.page(target.page);
    if (entry == null) return false;

    return entry.ranges.any(
      (range) => range.surah == target.surah &&
          target.verse! >= range.firstVerse &&
          target.verse! <= range.lastVerse,
    );
  }

  String get _readingHeading {
    final target = _selectedVerseTarget;
    final entry = _entry(_page);

    if (target != null &&
        target.page == _page &&
        _validVerseTarget(target)) {
      final range = entry.ranges.firstWhere(
        (item) => item.surah == target.surah,
      );

      return '${range.name} · صفحة $_page · الآية ${target.verse}';
    }

    return '${entry.ranges.first.name} · صفحة $_page';
  }

  void _openIndexTarget(MushafIndexTarget target) {
    if (_confirmingRead || _catalog.page(target.page) == null) return;

    _changePage(target.page, discontinuous: true);
    _jumpTo(target.page);

    if (!mounted) return;

    setState(() {
      _selectedVerseTarget =
          target.page == _page && _validVerseTarget(target)
              ? target
              : null;
    });
    _scheduleSave();
    if (_reviewMarksEnabled && target.word != null) {
      unawaited(_focusReviewWord(target));
    }
  }

  Future<void> _focusReviewWord(MushafIndexTarget target) async {
    final data = await ExperimentalReviewGeometryStore.instance.load(target.page);
    final markers = await _markerGeometry;
    if (!mounted || target.page != _page || data == null || target.word == null) return;
    final marker = markers.pages[target.page];
    final candidates = data.words.where((w) => w.verified && w.surah == target.surah &&
        w.verse == target.verse && w.word == target.word);
    if (marker == null || candidates.length != 1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _page != target.page) return;
      final landscape = _orientation == Orientation.landscape;
      final size = landscape ? Size(_pageWidth * _landscapeZoom, _pageArtworkHeight(target.page))
          : Size(_pageWidth, _viewportHeight);
      final center = reviewWordCenter(marker, candidates.single, size, _fitBounds(target.page));
      if (center == null) return;
      if (landscape && _vertical.hasClients) {
        final top = (_pageOffset(target.page) + center.dy - _viewportHeight / 2)
            .clamp(0.0, _vertical.position.maxScrollExtent);
        _vertical.jumpTo(top);
        final horizontal = _reviewHorizontal[target.page];
        if (horizontal != null && horizontal.hasClients) {
          horizontal.jumpTo((center.dx - _pageWidth / 2).clamp(0.0, horizontal.position.maxScrollExtent));
        }
      } else if (!landscape) {
        final controller = _transform(target.page);
        final scale = controller.value.getMaxScaleOnAxis();
        if (scale <= 1.001) return;
        controller.value = controller.value.clone()..setTranslationRaw(
            _pageWidth / 2 - center.dx * scale,
            _viewportHeight / 2 - center.dy * scale, 0);
        _keepLinesVisible(target.page, panning: true);
      }
    });
  }
  Map<MushafMark, MushafIndexTarget> _marks = const {};

  /// The ayah being repeated, and its page.
  PlayerProvider? _hifzPlayer;
  MushafIndexTarget? _hifzTarget;

  /// Set when a range is chosen here, so that the reader is taken to it.
  bool _openHifzPage = false;
  bool _bookmarkBusy = false;
  bool _confirmingRead = false;
  int? _khatmaRangeStart;
  bool _khatmaSessionDirty = false;
  int _khatmaSaveRevision = 0;
  Timer? _saveTimer;
  SharedPreferences? _preferences;
  bool _restoringOffset = false;
  double? _landscapeOffsetPerWidth;
  double _pageWidth = 1;
  double _viewportHeight = 0;
  double _toolbarHeight = 0;
  final GlobalKey _toolbarKey = GlobalKey();
  bool _showControls = true;
  MushafAppearance _appearance = MushafAppearance.daytime;
  bool _appearanceChanged = false;
  bool _tajweed = false;
  Orientation? _orientation;
  int _pageRevision = 0;

  List<double>? _cachedPageOffsets;
  double? _cachedOffsetWidth;
  double? _cachedOffsetZoom;
  bool? _cachedOffsetFitText;
  MushafCatalog? _cachedOffsetCatalog;

  // Reserve a separate footer only in text-fit mode. The landscape
  // extent scales with width and zoom, just like the original artwork.
  static const double _portraitNumberHeight = 26;
  double get _landscapeNumberHeight =>
      _fitText ? _pageWidth * _landscapeZoom * 0.035 : 0;

  double _pageHeight(int page) =>
      _pageArtworkHeight(page) + _landscapeNumberHeight;

  /// The page number, the same on every page, and beside it what the Mushaf
  /// prints in the margin.
  Widget _fitPageNumber(int page, Color foreground) {
    final mark = _fullEdition ? mushafSideMark(page) : null;
    return IgnorePointer(
      child: SizedBox(
        key: ValueKey('mushaf-fit-page-number-$page'),
        height: _orientation == Orientation.landscape
            ? _landscapeNumberHeight : _portraitNumberHeight,
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            Expanded(child: mark == null ? const SizedBox.shrink() : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                key: ValueKey('mushaf-side-mark-$page'),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.emerald.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(mark, style: TextStyle(
                  color: foreground, fontFamily: 'Amiri', fontSize: 14.5, height: 1.5,
                )),
              ),
            )),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  label: '\u0635\u0641\u062d\u0629 $page',
                  excludeSemantics: true,
                  child: Text(arabicDigits(page), style: TextStyle(
                    color: foreground, fontFamily: 'Amiri',
                    fontSize: 17, height: 1.2,
                  )),
                ),
              ),
            ),
            const Expanded(child: SizedBox.shrink()),
          ]),
        ),
      ),
    );
  }

  // Older builds saved offsets with no landscape footer. Convert that
  // coordinate before jumping, retaining the original position in the page.
  double _legacyFitOffset(double offset) {
    var remaining = offset;
    for (var page = 1; page < _pageCount; page++) {
      final height = _pageArtworkHeight(page);
      if (remaining < height - 0.000001) {
        return offset + (page - 1) * _landscapeNumberHeight;
      }
      remaining -= height;
    }
    return offset + (_pageCount - 1) * _landscapeNumberHeight;
  }

  double _pageArtworkHeight(int page) {
    final canvas = _fitBounds(page)?.size ?? mushafFullPageCanvas(page);
    return _pageWidth * _landscapeZoom * canvas.height / canvas.width;
  }

  double _contentFitZoom(int page) {
    if (_pageWidth <= 1 || _viewportHeight <= 0) return 1;
    return _geometry(page).contentFitZoom;
  }

  MushafPageGeometry _geometry(int page) => MushafPageGeometry(
      page, Size(_pageWidth, _viewportHeight), source: _fitBounds(page));

  void _keepLinesVisible(int page, {bool scaling = false, bool panning = false}) {
    if (_orientation != Orientation.portrait) return;
    final controller = _transform(page);
    final matrix = controller.value;
    final scale = matrix.getMaxScaleOnAxis();
    final position = matrix.getTranslation();
    if (scale <= 1.001) return;
    final geometry = _geometry(page);
    // One-finger panning may reveal the original page edges and header.
    final x = panning ? position.x : geometry.keepContentHorizontallyVisible(scale, position.x);
    var y = geometry.constrainPageY(scale, position.y);
    if (scaling && geometry.renderedContent.height * scale <= _viewportHeight) {
      final range = geometry.contentFitZoom - 1;
      final progress = range <= 0 ? 0.0 : ((scale - 1) / range).clamp(0.0, 1.0);
      y = geometry.constrainPageY(scale, y + (geometry.centerContentY(scale) - y) * progress);
    }
    if ((x - position.x).abs() > 0.01 || (y - position.y).abs() > 0.01) {
      controller.value = matrix.clone()..setTranslationRaw(x, y, position.z);
    }
  }

  List<double> _pageOffsets() {
    final catalog = _catalog;
    final cached = _cachedPageOffsets;

    if (cached != null &&
        _cachedOffsetWidth == _pageWidth &&
        _cachedOffsetZoom == _landscapeZoom &&
        _cachedOffsetFitText == _fitText &&
        identical(_cachedOffsetCatalog, catalog)) {
      return cached;
    }

    final offsets = List<double>.filled(_pageCount + 1, 0);

    for (var page = 1; page <= _pageCount; page++) {
      offsets[page] = offsets[page - 1] + _pageHeight(page);
    }

    _cachedOffsetWidth = _pageWidth;
    _cachedOffsetZoom = _landscapeZoom;
    _cachedOffsetFitText = _fitText;
    _cachedOffsetCatalog = catalog;
    _cachedPageOffsets = offsets;

    return offsets;
  }

  double _pageOffset(int page) {
    final index = (page - 1).clamp(0, _pageCount);
    return _pageOffsets()[index];
  }

  int _pageAtOffset(double offset) {
    final offsets = _pageOffsets();

    var low = 1;
    var high = _pageCount;

    while (low < high) {
      final middle = (low + high) ~/ 2;

      if (offset >= offsets[middle]) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }

    return low;
  }

  TransformationController _transform(int page) =>
      _transforms.putIfAbsent(page, () {
        final controller = TransformationController();
        void listener() {
          if (page == _page) {
            final scale = controller.value.getMaxScaleOnAxis();
            _zoomed.value = scale > 1.01;
            _zoomScale.value = scale;
          }
        }
        _listeners[page] = listener;
        controller.addListener(listener);
        return controller;
      });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vertical.addListener(_trackVerticalPage);
    _restoreReading();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<PlayerProvider?>();
    if (player != _hifzPlayer) {
      _hifzPlayer?.hifz.removeListener(_followHifz);
      _hifzPlayer = player?..hifz.addListener(_followHifz);
      // A repetition already running is shown without moving the reader.
      _hifzTarget = _hifzPlace();
    }

    final orientation = MediaQuery.orientationOf(context);

    if (_orientation != null && _orientation != orientation) {
      final page = _page;

      MushafVectorView.moving = false;
      _restoringOffset = true;
      _landscapeOffsetPerWidth = null;
      _landscapePointers.clear();
      _landscapePinching = false;
      _pendingPinchZoom = null;
      _pinchSavePending = false;

      for (final controller in _transforms.values) {
        controller.value = Matrix4.identity();
      }

      _landscapeZoom = _preferredZoom;
      _zoomed.value = false;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _orientation != orientation) return;

        _jumpTo(page);
        _applyZoom(_preferredZoom);

        if (orientation == Orientation.landscape &&
            _vertical.hasClients &&
            _pageWidth > 0) {
          _landscapeOffsetPerWidth =
              _vertical.offset / _pageWidth;
        }

        _restoringOffset = false;
        _scheduleSave();
      });
    }

    _orientation = orientation;
  }

  Future<void> _restoreReading() async {
    final revision = _pageRevision;
    final preferences = await (widget.preferencesLoader?.call() ??
        SharedPreferences.getInstance());
    _preferences = preferences;
    Map<String, dynamic>? position;
    try {
      final raw = preferences.getString('mushaf_reading_position');
      if (raw != null) position = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) { position = null; }
    final saved = (_isKhatmaReader
        ? (widget.initialKhatmaPage ??
            widget.initialKhatmaRangeStart ??
            1)
        : ((position?['page'] as num?)?.toInt() ??
            preferences.getInt('qcf4_last_page') ??
            1)).clamp(1, _pageCount);
    final savedOffset = _isKhatmaReader
        ? null
        : (position?['landscapeOffsetPerWidth'] as num?)?.toDouble();
    _landscapeOffsetPerWidth = savedOffset;
    if (!_modeChanged) {
      _fitText = preferences.getBool(_modeKey) ?? false;
      // Do not inherit the old reader's accidental immersive zoom on upgrade.
      _preferredZoom = preferences.containsKey(_modeKey)
          ? (preferences.getDouble('mushaf_preferred_zoom') ?? 1).clamp(1.0, 3.0)
          : 1.0;
      _landscapeZoom = _preferredZoom;
    }
    if (!mounted) return;
    setState(() {
      if (_pageRevision == revision) {
        _page = saved;
        final target = widget.initialIndexTarget;

        if (!_isKhatmaReader &&
            target != null &&
            target.page == _page &&
            _validVerseTarget(target)) {
          _selectedVerseTarget = target;
        } else if (!_isKhatmaReader &&
            position?['surah'] is int && position?['verse'] is int) {
          final restored = MushafIndexTarget(saved,
              surah: position!['surah'] as int,
              verse: position['verse'] as int);
          if (_validVerseTarget(restored)) _selectedVerseTarget = restored;
        }
      }
      if (widget.onConfirmRead != null) {
        final restoredStart = widget.initialKhatmaRangeStart;

        _khatmaRangeStart =
            _pageRevision == revision &&
                    restoredStart != null &&
                    restoredStart >= 1 &&
                    restoredStart <= _page
                ? restoredStart
                : _page;
      }
      _marks = _readMarks(preferences);
      _tajweed = preferences.getBool(mushafTajweedKey) ?? false;
      if (!_appearanceChanged) {
        final savedAppearance = migrateMushafAppearanceName(preferences.getString(MushafAppearancePreferences.key));
        _appearance = MushafAppearance.values.firstWhere(
          (value) => value.name == savedAppearance,
          orElse: () => preferences.getBool('mushaf_emerald_preview') == true
              ? MushafAppearance.emerald : MushafAppearance.daytime,
        );
      }
    });
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      _prefetchReadingPage(_page);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageRevision == revision) {
        if (_orientation == Orientation.landscape && savedOffset != null && savedOffset.isFinite && savedOffset >= 0 && _vertical.hasClients) {
          _restoringOffset = true;
          final storedPixels = savedOffset * _pageWidth;
          final restoredPixels = _fitText && position?['fitFooterVersion'] != 1
              ? _legacyFitOffset(storedPixels) : storedPixels;
          _vertical.jumpTo(restoredPixels.clamp(0, _vertical.position.maxScrollExtent));
          if (_pageWidth > 0) {
            _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
          }
          _restoringOffset = false;
        } else {
          _jumpTo(saved);
        }
        _applyZoom(_preferredZoom);
        _saveKhatmaSession();
      }
    });
  }

  void _jumpTo(int page) {
    if (_orientation == Orientation.landscape && _vertical.hasClients) {
      _vertical.jumpTo(_pageOffset(page)
          .clamp(0, _vertical.position.maxScrollExtent));
    } else if (_pages.hasClients) {
      _pages.jumpToPage(page - 1);
    }
  }

  void _changePage(int page, {bool discontinuous = false}) {
    if (_confirmingRead) return;
    final start = _khatmaRangeStart;

    if (widget.onConfirmRead != null && start != null) {
      if (discontinuous ||
          (page - _page).abs() > 1 ||
          page < start) {
        _khatmaRangeStart = page;
      }
    }

    if (_page == page) {
      if (discontinuous && start != _khatmaRangeStart) {
        _saveKhatmaSession();
      }
      return;
    }
    _pageRevision++;
    if (_orientation != Orientation.landscape) {
      _transform(_page).value = Matrix4.identity();
      _transform(page).value = Matrix4.identity();
    }
    setState(() {
      _page = page;
      _selectedVerseTarget = null;
    });
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      _prefetchReadingPage(page);
    }
    if (_orientation != Orientation.landscape) {
      _zoomed.value = false;
      _applyZoom(_preferredZoom);
    }
    _scheduleSave();
    _saveKhatmaSession();
  }

  void _trackVerticalPage() {
    if (_confirmingRead ||
        _orientation != Orientation.landscape ||
        !_vertical.hasClients ||
        _restoringOffset) {
      return;
    }

    if (_pageWidth > 0) {
      _landscapeOffsetPerWidth =
          _vertical.offset / _pageWidth;
    }

    final middle =
        _vertical.offset + _viewportHeight / 2;

    final page = _pageAtOffset(middle);

    _changePage(page);
    _scheduleSave();
  }

  void _saveKhatmaSession() {
    final callback = widget.onReadingSessionChanged;
    final first = _khatmaRangeStart;
    final current = _page;

    if (callback == null ||
        first == null ||
        first > current ||
        _confirmingRead) {
      return;
    }

    final revision = ++_khatmaSaveRevision;
    _khatmaSessionDirty = true;

    unawaited(() async {
      try {
        await callback(first, current);

        if (revision == _khatmaSaveRevision) {
          _khatmaSessionDirty = false;
        }
      } catch (_) {
        if (revision == _khatmaSaveRevision) {
          _khatmaSessionDirty = true;
        }

        debugPrint('Khatma session save failed; retry pending.');
      }
    }());
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), _saveReadingPosition);
  }

  void _saveReadingPosition() {
    if (_isKhatmaReader) return;
    final prefs = _preferences;
    if (prefs == null) return;
    final position = <String, Object>{'page': _page};
    final selected = _selectedVerseTarget;
    if (selected != null && selected.page == _page && _validVerseTarget(selected)) {
      position['surah'] = selected.surah!;
      position['verse'] = selected.verse!;
    }
    if (_orientation == Orientation.landscape && _landscapeOffsetPerWidth != null) {
      position['landscapeOffsetPerWidth'] = _landscapeOffsetPerWidth!;
      position['fitFooterVersion'] = 1;
    }
    prefs.setString('mushaf_reading_position', jsonEncode(position));
    prefs.setInt('qcf4_last_page', _page);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _saveTimer?.cancel();
      _saveReadingPosition();

      if (_khatmaSessionDirty) {
        _saveKhatmaSession();
      }
    }
  }

  Map<MushafMark, MushafIndexTarget> _readMarks(SharedPreferences prefs) => {
        for (final mark in MushafMark.values)
          if (mark.read(prefs, _catalog) case final place?) mark: place,
      };

  Future<void> _writeMark(MushafMark mark, MushafIndexTarget? place) async {
    final prefs = _preferences;

    if (!mounted ||
        prefs == null ||
        _bookmarkBusy ||
        _confirmingRead) {
      return;
    }

    setState(() => _bookmarkBusy = true);

    try {
      await mark.write(prefs, place);

      if (!mounted) return;

      final onPage = !_isKhatmaReader && place?.page == _page && place?.verse != null;
      setState(() {
        _marks = _readMarks(prefs);
        if (onPage) _selectedVerseTarget = place;
      });

      if (onPage) _saveReadingPosition();

      _bookmarkNotice(
        place == null
            ? 'حُذف فاصل ${mark.label(prefs)}'
            : 'وُضع فاصل ${mark.label(prefs)}',
      );
    } catch (_) {
      if (mounted) {
        _bookmarkNotice('تعذر حفظ الفاصل، حاول مرة أخرى.');
      }
    } finally {
      if (mounted) {
        setState(() => _bookmarkBusy = false);
      }
    }
  }

  Future<void> _openMarks() async {
    final prefs = _preferences;
    if (prefs == null) return;
    final selected = _selectedVerseTarget;
    final choice = await showMushafMarks(
      context,
      prefs: prefs,
      catalog: _catalog,
      here: selected != null && selected.page == _page && _validVerseTarget(selected)
          ? MushafIndexTarget(_page, surah: selected.surah, verse: selected.verse)
          : MushafIndexTarget(_page),
    );
    if (!mounted) return;
    if (choice == null) {
      // A marker may have another colour now.
      setState(() {});
      return;
    }

    switch (choice.action) {
      case MushafMarkAction.open:
        _openIndexTarget(choice.place!);
      case MushafMarkAction.delete:
        await _writeMark(choice.mark, null);
      case MushafMarkAction.place:
        await _writeMark(choice.mark, choice.place);
    }
  }

  MushafIndexTarget? _hifzPlace() {
    final ayah = _hifzPlayer?.hifz.value?.ayah;
    final surah = _hifzPlayer?.hifz.value?.surah;
    if (ayah == null || surah == null) return null;
    for (final entry in _catalog.pages) {
      if (entry.ranges.any((range) => range.surah == surah &&
          ayah >= range.firstVerse && ayah <= range.lastVerse)) {
        return MushafIndexTarget(entry.page, surah: surah, verse: ayah, highlightText: true);
      }
    }
    return null;
  }

  /// Turns the page with the recitation, unless the reader has left it.
  void _followHifz() {
    if (!mounted) return;
    final before = _hifzTarget;
    final target = _hifzPlace();
    if (!_openHifzPage && before?.surah == target?.surah && before?.verse == target?.verse) return;
    final follow = _openHifzPage || before == null || before.page == _page;
    _openHifzPage = false;
    setState(() => _hifzTarget = target);
    if (target == null || target.page == _page || _confirmingRead || !follow) return;
    _changePage(target.page, discontinuous: target.page != _page + 1);
    _jumpTo(target.page);
  }

  Future<void> _openHifzSetup({int? surah, int? verse, HifzPlan? current, bool listen = false}) async {
    final prefs = _preferences;
    if (prefs == null || widget.onRepeat == null) return;
    final selected = _selectedVerseTarget;
    final range = _entry(_page).ranges.first;
    final usesSelected = selected != null && selected.page == _page && _validVerseTarget(selected);
    final plan = await showHifzSetup(
      context,
      catalog: _catalog,
      prefs: prefs,
      surah: surah ?? (usesSelected ? selected.surah! : range.surah),
      verse: verse ?? (usesSelected ? selected.verse! : range.firstVerse),
      current: current,
      listen: listen,
    );
    if (plan == null || !mounted) return;
    _openHifzPage = true;
    final message = await widget.onRepeat!(plan);
    _openHifzPage = false;
    if (mounted && message != null) _bookmarkNotice(message);
  }

  bool get _isKhatmaReader =>
      widget.onReadingSessionChanged != null &&
      widget.onConfirmRead != null &&
      widget.onExit != null;

  Future<void> _requestExit() async {
    if (_confirmingRead) return;

    final first = _khatmaRangeStart;

    if (!_isKhatmaReader ||
        first == null ||
        first > _page) {
      widget.onExit?.call();
      return;
    }

    await _confirmRead(exiting: true);
  }

  Future<void> _confirmRead({bool exiting = false}) async {
    if (_confirmingRead ||
        widget.onConfirmRead == null ||
        _khatmaRangeStart == null) {
      return;
    }

    final page = _page;
    final revision = _pageRevision;
    final anchor = _khatmaRangeStart!;
    final first = anchor > page ? page : anchor;
    final partial = widget.onConfirmPartialRead;
    final canConfirmPrevious =
        partial != null && first < page;

    var leave = false;

    setState(() => _confirmingRead = true);

    try {
      if (_orientation == Orientation.landscape &&
          _vertical.hasClients) {
        _vertical.jumpTo(
          _vertical.offset.clamp(
            0.0,
            _vertical.position.maxScrollExtent,
          ),
        );
      } else if (_pages.hasClients) {
        _pages.jumpToPage(page - 1);
      }

      final choice = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(
            exiting
                ? 'قبل أن تغادر'
                : 'تسجيل تقدم القراءة',
            textAlign: TextAlign.center,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.auto_stories_outlined,
                size: 38,
                color: Theme.of(dialogContext)
                    .colorScheme.primary,
              ),

              const SizedBox(height: 12),

              Text(
                first == page
                    ? 'هل أتممت قراءة الصفحة $page؟'
                    : 'هل أتممت قراءة الصفحات من $first إلى $page؟',
                key: const ValueKey('khatma_range_summary'),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              Text(
                'الصفحة الحالية: $page',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 20),

              FilledButton(
                key: ValueKey(
                  exiting
                      ? 'khatma_confirm_exit'
                      : 'khatma_confirm_range',
                ),
                onPressed: () =>
                    Navigator.pop(dialogContext, 1),
                child: Text(
                  exiting
                      ? 'تأكيد حتى صفحة $page والخروج'
                      : 'أتممت القراءة حتى صفحة $page',
                  textAlign: TextAlign.center,
                ),
              ),

              if (canConfirmPrevious) ...[
                const SizedBox(height: 8),

                OutlinedButton(
                  key: ValueKey(
                    exiting
                        ? 'khatma_confirm_partial_exit'
                        : 'khatma_confirm_partial_range',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 3),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          exiting
                              ? 'تأكيد حتى صفحة ${page - 1} والخروج'
                              : 'أتممت الصفحات السابقة فقط',
                          textAlign: TextAlign.center,
                        ),
                        if (!exiting)
                          Text(
                            'حتى صفحة ${page - 1}',
                            textAlign: TextAlign.center,
                          ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 8),

              if (exiting) ...[
                TextButton(
                  key: const ValueKey(
                    'khatma_exit_without_confirmation',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 2),
                  child: const Text(
                    'الخروج دون تأكيد',
                  ),
                ),

                TextButton(
                  key: const ValueKey(
                    'khatma_continue_reading',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 0),
                  child: const Text('مواصلة القراءة'),
                ),
              ] else
                TextButton(
                  key: const ValueKey(
                    'khatma_cancel_range',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 0),
                  child: const Text('إلغاء'),
                ),
            ],
          ),
        ),
      );

      if (!mounted || _pageRevision != revision) {
        return;
      }

      if (exiting && choice == 2) {
        // Explicit exit must preserve the pending session.
        await widget.onReadingSessionChanged!(
          first,
          page,
        );

        if (mounted && _pageRevision == revision) {
          _khatmaSaveRevision++;
          _khatmaSessionDirty = false;
          leave = true;
        }
      } else if (choice == 1 || choice == 3) {
        final String message;

        if (choice == 3) {
          if (partial == null || first >= page) return;

          // Save only completed previous pages.
          // Keep the current page as the pending session.
          message = await partial(
            first,
            page - 1,
            page,
          );
        } else {
          message = await widget.onConfirmRead!(
            first,
            page,
          );
        }

        if (mounted) {
          if (_pageRevision == revision) {
            _khatmaRangeStart =
                choice == 3 ? page : page + 1;

            _khatmaSaveRevision++;
            _khatmaSessionDirty = false;
            leave = exiting;
          }

          if (!leave) {
            _bookmarkNotice(message);
          }
        }
      }
    } catch (_) {
      if (mounted) {
        _bookmarkNotice(
          'تعذر حفظ تقدم الختمة، حاول مرة أخرى.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingRead = false);

        if (_pageRevision != revision ||
            _khatmaSessionDirty) {
          _saveKhatmaSession();
        }
      }
    }

    if (leave && mounted) {
      widget.onExit?.call();
    }
  }

  void _bookmarkNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2), behavior: SnackBarBehavior.floating));
  }

  void _toggleZoom(int page) {
    if (page != _page ||
        _confirmingRead ||
        _restoringOffset ||
        _landscapePinching) return;
    _setFitText(!_fitText);
  }

  void _queueReadingFit(int page, Orientation orientation) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _page != page ||
          _orientation != orientation ||
          _confirmingRead ||
          _landscapePinching) return;

      if (!_fitText) {
        _setFitText(true);
      } else {
        _applyZoom(1);
        unawaited(_savePreferredZoom());
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  double _pinchDistance() {
    if (_landscapePointers.length < 2) return 0;

    final points =
        _landscapePointers.values.take(2).toList();

    return (points[0] - points[1]).distance;
  }

  void _landscapePointerDown(PointerEvent event) {
    if (_confirmingRead ||
        _orientation != Orientation.landscape) {
      return;
    }

    _landscapePointers[event.pointer] = event.position;

    if (_landscapePointers.length == 2) {
      _pinchStartDistance = _pinchDistance();
      _pinchStartZoom = _landscapeZoom;
      _landscapePinchChanged = false;

      setState(() => _landscapePinching = true);

      if (_vertical.hasClients) {
        _vertical.jumpTo(_vertical.offset);
      }
    }
  }

  void _landscapePointerMove(PointerEvent event) {
    if (!_landscapePointers.containsKey(event.pointer)) {
      return;
    }

    _landscapePointers[event.pointer] = event.position;

    if (!_landscapePinching ||
        _confirmingRead ||
        _pinchStartDistance <= 0) {
      return;
    }

    final scale = _pinchDistance() / _pinchStartDistance;

    if ((scale - 1).abs() > 0.03) {
      _landscapePinchChanged = true;
    }

    if (!_landscapePinchChanged) return;

    final limit = _pinchStartZoom.clamp(
        _temporaryPinchLimit, 3.0);

    _pendingPinchZoom =
        (_pinchStartZoom * scale).clamp(1.0, limit);

    if (_pinchFrameQueued) return;

    _pinchFrameQueued = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pinchFrameQueued = false;

      if (!mounted) return;

      final target = _pendingPinchZoom;
      _pendingPinchZoom = null;

      if (_orientation == Orientation.landscape &&
          !_confirmingRead) {
        if (target != null) {
          _applyZoom(target);
        }

        if (_pinchSavePending) {
          unawaited(_savePreferredZoom());
        }
      }

      _pinchSavePending = false;
    });

    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _landscapePointerEnd(
      PointerEvent event, {bool cancelled = false}) {
    _landscapePointers.remove(event.pointer);

    if (!_landscapePinching) return;

    if (_landscapePointers.length >= 2) {
      _pinchStartDistance = _pinchDistance();
      _pinchStartZoom =
          _pendingPinchZoom ?? _landscapeZoom;
      return;
    }

    setState(() => _landscapePinching = false);

    final shouldFit = _landscapePinchChanged && !cancelled;
    _landscapePinchChanged = false;

    if (shouldFit) {
      _pendingPinchZoom = null;
      _pinchSavePending = false;
      _queueReadingFit(_page, Orientation.landscape);
      return;
    }

    if (_pinchFrameQueued) {
      _pinchSavePending = true;
    } else if (!_confirmingRead) {
      unawaited(_savePreferredZoom());
    }
  }

  /// Tells the pages when they move, so that nothing heavy runs meanwhile.
  Widget _followMotion(Widget child) => NotificationListener<ScrollNotification>(
        onNotification: (event) {
          if (event.depth != 0) return false;
          if (event is ScrollStartNotification) MushafVectorView.moving = true;
          if (event is ScrollEndNotification) MushafVectorView.moving = false;
          return false;
        },
        child: child,
      );

  Widget _landscapeGestures(Widget child) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _landscapePointerDown,
      onPointerMove: _landscapePointerMove,
      onPointerUp: _landscapePointerEnd,
      onPointerCancel: (event) =>
          _landscapePointerEnd(event, cancelled: true),
      child: child,
    );
  }

  void _applyZoom(double scale, {Offset? focus}) {
    const maxZoom = 3.0;
    final bounded = scale.clamp(1.0, maxZoom);
    if (_orientation == Orientation.landscape) {
      if ((_landscapeZoom - bounded).abs() < 0.001) {
        _zoomScale.value = bounded;
        return;
      }
      final ratio = bounded / _landscapeZoom;
      final previous = _vertical.hasClients
          ? _vertical.offset
          : _pageOffset(_page);

      final viewportCenter = _viewportHeight / 2;

      final anchoredOffset =
          (previous + viewportCenter) * ratio -
          viewportCenter;
      _restoringOffset = true;
      setState(() => _landscapeZoom = bounded);
      _zoomScale.value = bounded;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_vertical.hasClients) {
          _vertical.jumpTo(
            anchoredOffset.clamp(
              0.0,
              _vertical.position.maxScrollExtent,
            ),
          );
          _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
        }
        _restoringOffset = false;
        _scheduleSave();
      });
      return;
    }
    if (bounded == 1) {
      _zoomScale.value = 1;
      _zoomed.value = false;
      _transform(_page).value = Matrix4.identity();
      return;
    }
    final focusY = _orientation == Orientation.landscape && _vertical.hasClients
        ? (_vertical.offset - _pageOffset(_page) + _viewportHeight / 2)
            .clamp(0.0, _pageHeight(_page))
        : _viewportHeight / 2;
    final viewportPoint = focus ?? Offset(_pageWidth / 2, focusY);
    final scenePoint = _transform(_page).toScene(viewportPoint);
    final height = _orientation == Orientation.landscape ? _pageHeight(_page) : _viewportHeight;
    var x = (viewportPoint.dx - scenePoint.dx * bounded).clamp(_pageWidth * (1 - bounded), 0.0);
    if (_orientation != Orientation.landscape) x = _geometry(_page).keepContentHorizontallyVisible(bounded, x);
    var y = (viewportPoint.dy - scenePoint.dy * bounded).clamp(height * (1 - bounded), 0.0);
    if (_orientation != Orientation.landscape) {
      final geometry = _geometry(_page);
      y = geometry.constrainPageY(bounded, y);
      {
        final range = geometry.contentFitZoom - 1;
        final progress = range <= 0 ? 0.0 : ((bounded - 1) / range).clamp(0.0, 1.0);
        y = geometry.constrainPageY(bounded, y + (geometry.preferredContentY(bounded) - y) * progress);
      }
    }
    _transform(_page).value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(bounded, bounded, 1, 1);
  }

  /// The reading tools: the place and its own actions first, then listening,
  /// marking, colours and size, then what is playing.
  Widget _toolbar(Color paper, Color foreground, bool dark) {
    final button = IconButton.styleFrom(
      foregroundColor: foreground,
      disabledForegroundColor: foreground.withValues(alpha: .35),
      fixedSize: const Size.square(42),
      minimumSize: const Size.square(42),
      padding: EdgeInsets.zero,
      iconSize: 23,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final line = foreground.withValues(alpha: .14);
    final listen = IconButton(
      tooltip: 'استمع للسورة',
      style: button,
      icon: const MushafAudioIcon(),
      onPressed: widget.onListen == null ? null : () async {
        final ranges = _entry(_page).ranges;
        final repeat = widget.onRepeat != null && _preferences != null;
        // Zero stands for repeating ayahs, and -1 for hearing a range.
        final number = ranges.length == 1 && !repeat ? ranges.first.surah :
            await showModalBottomSheet<int>(
              context: context,
              showDragHandle: true,
              builder: (context) => SafeArea(child: ListView(
                shrinkWrap: true,
                children: [
                  if (repeat)
                    ListTile(
                      leading: const Icon(Icons.linear_scale_rounded),
                      title: const Text('استمع لنطاق'),
                      subtitle: const Text('من أي سورة وآية إلى أي سورة وآية'),
                      onTap: () => Navigator.pop(context, -1)),
                  if (repeat)
                    ListTile(
                      leading: const Icon(Icons.repeat_rounded),
                      title: const Text('كرّر للحفظ'),
                      subtitle: const Text('اختر الآيات واسمعها أكثر من مرة'),
                      onTap: () => Navigator.pop(context, 0)),
                  for (final range in ranges)
                    ListTile(
                      leading: repeat ? const Icon(Icons.headphones_outlined) : null,
                      title: Text('${repeat ? 'استمع إلى ' : ''}سورة ${range.name}'),
                      onTap: () => Navigator.pop(context, range.surah)),
                ],
              )),
            );
        if (!mounted || number == null) return;
        if (number <= 0) return _openHifzSetup(listen: number < 0);
        final error = await widget.onListen!(number);
        if (mounted && error != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
        }
      },
    );
    final recite = widget.onRecite == null ? null : IconButton(
      tooltip: 'سمّع هذه الصفحة',
      style: button,
      icon: const Icon(Icons.mic_none_rounded),
      onPressed: _recitePage,
    );
    final search = IconButton(
      tooltip: 'البحث والفهرس', style: button, icon: const Icon(Icons.search_rounded),
      onPressed: () async {
        final target = await showMushafIndex(
          context,
          catalog: _catalog,
          verseLoader: widget.verseLoader,
          reviewMarks: _reviewMarksEnabled && _preferences != null
              ? (_reviewStore ??= MushafReviewMarkStore(_preferences!)).read()
              : const [],
        );

        if (target != null && mounted) {
          _openIndexTarget(target);
        }
      },
    );
    final pen = !_reviewMarksEnabled ? null : IconButton(
        tooltip: 'قلم التظليل',
      style: button,
        icon: Icon(Icons.edit_outlined, color: _reviewPen ? const Color(0xffb98a2e) : foreground),
        onPressed: _preferences == null ? null : () => setState(() {
          _reviewPen = !_reviewPen;
          _reviewEraser = false;
          if (_reviewPen) {
            _reviewStore ??= MushafReviewMarkStore(_preferences!);
            _reviewCurrent ??= {for (final mark in _reviewStore!.read()) mark.id: mark};
            final savedColor = _preferences!.getString(_reviewColorKey);
            _reviewColor = switch (savedColor) {
              'green' => MushafReviewColor.green,
              'pink' => MushafReviewColor.pink,
              _ => MushafReviewColor.gold,
            };
          }
        }),
      );
    final onPage = _marks.entries.where((mark) => mark.value.page == _page).firstOrNull;
    final bookmark = IconButton(
      tooltip: 'فواصل المصحف',
      style: button,
      onPressed: _bookmarkBusy || _confirmingRead || _preferences == null ? null : _openMarks,
      // Filled on a page that has a marker, in the colour of that marker.
      icon: Icon(onPage == null ? Icons.bookmark_border : Icons.bookmark,
          color: onPage?.key.color(_preferences!)),
    );
    final look = IconButton(
      tooltip: 'مظهر المصحف',
      style: button,
      onPressed: () async {
        final selected = await showMushafAppearancePicker(context, _appearance,
            tajweed: _tajweed, onTajweed: _setTajweed);
        if (selected == null || !mounted) return;
        setState(() { _appearanceChanged = true; _appearance = selected; });
        _prefetchReadingPage(_page);
        await MushafAppearancePreferences().write(selected);
      },
      icon: const Icon(Icons.palette_outlined),
    );
    Widget capsule(Widget child) => Material(
          color: dark ? const Color(0x12ffffff) : const Color(0xbfffffff),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: line),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(height: 44, child: child),
        );
    Widget label(String text) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: TextStyle(fontSize: 13, color: foreground)),
        );
    final target = _selectedVerseTarget;
    final verse = target != null && target.page == _page && _validVerseTarget(target)
        ? target.verse
        : null;
    final place = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(children: [
        Text(_readingHeading.split(' · ').first,
            style: TextStyle(fontFamily: 'Amiri', fontSize: 23, height: 1.3,
                fontWeight: FontWeight.w700, color: foreground)),
        const SizedBox(width: 10),
        Container(
          key: const ValueKey('mushaf-page-chip'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: foreground.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('صفحة $_page${verse == null ? '' : ' · الآية $verse'}',
              style: TextStyle(fontSize: 12.5, color: foreground)),
        ),
      ]),
    );
    Widget size({bool short = false}) => capsule(Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'تصغير', style: button, onPressed: () => _adjustZoom(-0.25),
          icon: const Icon(Icons.remove_rounded)),
      if (!short) Tooltip(
        message: 'إعادة الحجم',
        child: InkWell(
          onTap: () { _applyZoom(1); _savePreferredZoom(); },
          child: SizedBox(width: 40, height: 44, child: Center(
            child: ValueListenableBuilder<double>(
              valueListenable: _zoomScale,
              builder: (context, scale, _) => label('${(scale * 100).round()}٪'),
            ),
          )),
        ),
      ),
      IconButton(tooltip: 'تكبير', style: button, onPressed: () => _adjustZoom(0.25),
          icon: const Icon(Icons.add_rounded)),
    ]));
    final fit = capsule(InkWell(
      onTap: () => _setFitText(!_fitText),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Center(child: label(_fitText ? 'صفحة كاملة' : 'ملاءمة النص')),
      ),
    ));
    return Material(
      key: _toolbarKey,
      color: paper,
      elevation: 5,
      shadowColor: dark ? Colors.black : const Color(0x8014503f),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        // A shadow cannot be seen on a dark page.
        side: dark ? BorderSide(color: line) : BorderSide.none,
      ),
      child: LayoutBuilder(builder: (context, box) {
        final narrow = box.maxWidth < 370;
        final wide = box.maxWidth >= 720;
        final tools = capsule(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            listen, if (recite != null) recite, if (pen != null) pen, if (wide) look,
          ]),
        ));
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: 50, child: Row(children: [
              IconButton(
                onPressed: widget.onExit == null ? null : _requestExit,
                style: button,
                icon: const Icon(Icons.arrow_back),
                tooltip: 'رجوع',
              ),
              const SizedBox(width: 4),
              Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: place)),
              if (wide && !_reviewPen) ...[
                tools, const SizedBox(width: 8), size(), const SizedBox(width: 8),
                SizedBox(width: 96, child: fit), const SizedBox(width: 4),
              ],
              if (!wide || _reviewPen) look,
              search,
              bookmark,
            ])),
            if (_reviewPen) Wrap(alignment: WrapAlignment.center, children: [
              for (final item in const [
                (MushafReviewColor.gold, Color(0xffe8c34b), 'أصفر ذهبي'),
                (MushafReviewColor.green, Color(0xffa8d5a2), 'أخضر'),
                (MushafReviewColor.pink, Color(0xffe5a1a1), 'وردي'),
              ])
                IconButton(tooltip: item.$3, icon: Icon(
                  _reviewColor == item.$1 && !_reviewEraser ? Icons.check_circle : Icons.circle,
                  color: item.$2), onPressed: () {
                  setState(() { _reviewColor = item.$1; _reviewEraser = false; });
                  unawaited(_preferences!.setString(_reviewColorKey, item.$1.name));
                }),
              TextButton.icon(onPressed: () => setState(() => _reviewEraser = false),
                icon: Icon(Icons.edit, color: !_reviewEraser ? const Color(0xffb98a2e) : foreground),
                label: const Text('قلم')),
              TextButton.icon(onPressed: () => setState(() => _reviewEraser = true),
                icon: Icon(Icons.auto_fix_off, color: _reviewEraser ? const Color(0xffb98a2e) : foreground),
                label: const Text('ممحاة')),
              TextButton.icon(onPressed: _reviewUndo.isEmpty ? null : _undoReviewStroke,
                icon: const Icon(Icons.undo), label: const Text('تراجع')),
              TextButton(onPressed: () => setState(() { _reviewPen = false; _reviewEraser = false; }),
                child: const Text('تم')),
            ])
            else ...[
              if (!wide) Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  tools, const SizedBox(width: 8), size(short: narrow && recite != null), const SizedBox(width: 8),
                  Expanded(child: fit),
                ]),
              ),
              const MushafAudioControls(),
            ],
          ]),
        );
      }),
    );
  }

  void _measureToolbar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_showControls) return;
      final height = _toolbarKey.currentContext?.size?.height;
      if (height != null && (height - _toolbarHeight).abs() > 0.5) {
        setState(() => _toolbarHeight = height);
      }
    });
  }

  void _toggleControls() {
    if (_confirmingRead ||
        _restoringOffset ||
        _landscapePinching) {
      return;
    }

    if (_nextControls) return;
    void apply() => setState(() => _showControls = !_showControls);
    final drawing = _prepareControls();
    if (drawing == null) {
      apply();
      return;
    }
    _nextControls = true;
    // The lines take their new places in the same frame as the toolbar.
    unawaited(drawing
        .timeout(const Duration(milliseconds: 700), onTimeout: () {})
        .whenComplete(() {
      _nextControls = false;
      if (mounted) apply();
    }));
  }

  bool _nextControls = false;

  /// The height left for the page, as last seen with each set of controls.
  final Map<String, double> _knownHeights = {};
  String _heightKey(bool controls) =>
      '$controls:$_fitText:${_hifzTarget != null}:$_pageWidth';

  Future<void>? _prepareControls() {
    final bounds = _fitBounds(_page);
    if (bounds == null || _orientation == Orientation.landscape ||
        _pageWidth <= 1 || MushafLines.of(_page) == null) return null;
    final height = _knownHeights[_heightKey(!_showControls)] ??
        _viewportHeight + (_showControls ? 1 : -1) * (_toolbarHeight - 24);
    return MushafVectorView.prepare(
      'assets/mushaf-vector/${_page.toString().padLeft(3, '0')}.aiz',
      readingBounds: bounds, size: Size(_pageWidth, height));
  }

  void _setTajweed(bool value) {
    if (!mounted || _tajweed == value) return;
    setState(() => _tajweed = value);
    unawaited(_preferences?.setBool(mushafTajweedKey, value));
  }

  Future<void> _savePreferredZoom() async {
    _preferredZoom = (_orientation == Orientation.landscape
        ? _landscapeZoom : _transform(_page).value.getMaxScaleOnAxis()).clamp(1.0, 3.0);
    final preferences = _preferences ?? await SharedPreferences.getInstance();
    await preferences.setBool(_modeKey, _fitText);
    await preferences.setDouble('mushaf_preferred_zoom', _preferredZoom);
  }

  void _adjustZoom(double delta) {
    final step = _orientation == Orientation.landscape || _fitText
        ? delta : delta * (_contentFitZoom(_page) - 1).clamp(0.25, 2.0);
    _applyZoom((_zoomScale.value + step).clamp(1, 3));
    _savePreferredZoom();
  }

  /// The fit being drawn, before the page changes to it.
  bool? _nextFit;

  void _setFitText(bool value) {
    if ((_nextFit ?? _fitText) == value) return;
    final drawing = _prepareFit(value);
    if (drawing == null) {
      _applyFitText(value);
      return;
    }
    _nextFit = value;
    // The page stays as it is until everything can change at once.
    unawaited(drawing
        .timeout(const Duration(milliseconds: 1500), onTimeout: () {})
        .whenComplete(() {
      if (!mounted || _nextFit != value) return;
      _nextFit = null;
      _applyFitText(value);
    }));
  }

  Future<void>? _prepareFit(bool value) {
    if (_pageWidth <= 1) return null;
    final landscape = _orientation == Orientation.landscape;
    final waiting = <Future<void>>[];
    for (final page in landscape ? [_page, _page + 1, _page - 1] : [_page]) {
      if (page < 1 || page > _pageCount) continue;
      final bounds = value ? mushafSafeFitBounds[page] : null;
      final canvas = bounds?.size ?? mushafFullPageCanvas(page);
      final drawing = MushafVectorView.prepare(
        'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.aiz',
        readingBounds: bounds,
        size: Size(_pageWidth, landscape
            ? _pageWidth * canvas.height / canvas.width
            : _viewportHeight + (value ? -_portraitNumberHeight : _portraitNumberHeight)),
      );
      if (drawing != null) waiting.add(drawing);
    }
    return waiting.isEmpty ? null : Future.wait(waiting).then<void>((_) {});
  }

  void _applyFitText(bool value) {
    if (_fitText == value) return;
    final page = _page;

    final viewportAnchor = _viewportHeight / 2;
    final landscapeAnchor =
        _orientation == Orientation.landscape &&
                _vertical.hasClients &&
                _pageWidth > 0 &&
                _pageHeight(page) > 0
            ? ((_vertical.offset + viewportAnchor -
                        _pageOffset(page)) /
                    _pageArtworkHeight(page))
                .clamp(0.0, 1.0)
            : null;

    _modeChanged = true;
    _restoringOffset = true;
    setState(() { _fitText = value; _landscapeZoom = 1; });
    if (landscapeAnchor != null && _fullEdition) {
      // The list must not show one frame at the place of the earlier fit.
      _vertical.position.correctPixels((_pageOffset(page) +
          landscapeAnchor * _pageArtworkHeight(page) - viewportAnchor)
          .clamp(0.0, double.infinity));
    }
    for (final controller in _transforms.values) {
      controller.value = Matrix4.identity();
    }
    _zoomed.value = false;
    _zoomScale.value = 1;
    _preferredZoom = 1;
    unawaited(_savePreferredZoom());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_orientation == Orientation.landscape) {
        if (landscapeAnchor != null && _vertical.hasClients) {
          final offset = _pageOffset(page) +
              landscapeAnchor * _pageArtworkHeight(page) -
              viewportAnchor;

          _vertical.jumpTo(offset.clamp(
              0.0, _vertical.position.maxScrollExtent));
        } else {
          _jumpTo(page);
        }
      }
      if (_vertical.hasClients && _orientation == Orientation.landscape) {
        _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
      }
      _restoringOffset = false;
      _scheduleSave();
    });
  }

  @override
  void dispose() {
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      MushafRemoteStore.instance.stopPrefetch();
      if (const bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES')) {
        MushafRemoteAppearanceStore.instance.stopPrefetch();
      }
    }
    _saveTimer?.cancel();
    _saveReadingPosition();

    if (_khatmaSessionDirty) {
      _saveKhatmaSession();
    }

    WidgetsBinding.instance.removeObserver(this);
    _hifzPlayer?.hifz.removeListener(_followHifz);
    for (final entry in _transforms.entries) {
      entry.value.removeListener(_listeners[entry.key]!);
      entry.value.dispose();
    }
    MushafVectorView.moving = false;
    _pagesDrawn.dispose();
    _zoomed.dispose();
    _zoomScale.dispose();
    _pages.dispose();
    _vertical.removeListener(_trackVerticalPage);
    _vertical.dispose();
    for (final controller in _reviewHorizontal.values) { controller.dispose(); }
    super.dispose();
  }

  void _prefetchReadingPage(int page) {
    if (!mounted ||
        !MushafRemoteStore.pilotEnabled ||
        widget.pageBuilder != null) {
      return;
    }

    MushafRemoteStore.instance.prefetchAfter(page);

    if (!const bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES')) {
      return;
    }

    final theme = resolveMushafAppearance(
      _appearance,
      Theme.of(context).brightness,
    ).name;

    final store = MushafRemoteAppearanceStore.instance;

    if (theme == 'daytime') {
      store.stopPrefetch();
    } else {
      store.prefetchAfter(page, theme);
    }
  }

  static const _markerPreviewEnabled =
      bool.fromEnvironment('MUSHAF_MARKER_PREVIEW');
  static const _ayahHighlightEnabled =
      bool.fromEnvironment('MUSHAF_AYAH_HIGHLIGHT');
  static const _reviewMarksEnabled =
      bool.fromEnvironment('MUSHAF_REVIEW_MARKS');
  MushafReviewMarkStore? _reviewStore;
  bool _reviewPen = false;
  bool _reviewEraser = false;
  static const _reviewColorKey = 'mushaf_review_pen_color_v1';
  MushafReviewColor _reviewColor = MushafReviewColor.gold;
  Map<String, MushafReviewMark>? _reviewCurrent;
  Map<String, MushafReviewMark> _strokeBefore = {};
  final Set<String> _strokeVisited = {};
  final List<Map<String, MushafReviewMark?>> _reviewUndo = [];
  Map<String, MushafReviewMark?> _strokeUndo = {};

  void _beginReviewStroke() {
    final store = _reviewStore;
    if (store == null) return;
    _reviewCurrent ??= {for (final mark in store.read()) mark.id: mark};
    _strokeBefore = Map.of(_reviewCurrent!);
    _strokeVisited.clear();
    _strokeUndo = {};
  }

  void _markReviewWord(int page, MushafReviewWordGeometry word) {
    final store = _reviewStore;
    if (!_reviewPen || store == null || !word.verified || page != _page ||
        !_strokeVisited.add(word.id)) return;
    final previous = _strokeBefore[word.id];
    if (_reviewEraser && previous == null) return;
    if (!_reviewEraser && previous?.color == _reviewColor) return;
    _strokeUndo[word.id] = previous;
    final mark = MushafReviewMark(page: page, surah: word.surah, verse: word.verse,
        word: word.word, color: _reviewColor);
    if (_reviewEraser) { _reviewCurrent?.remove(word.id); }
    else { _reviewCurrent?[word.id] = mark; }
    final future = _reviewEraser ? store.remove(word.id) : store.save(mark);
    unawaited(future.then((_) { if (mounted) setState(() {}); }).catchError((Object _) {
      if (mounted) _bookmarkNotice('تعذر حفظ علامة المراجعة');
    }));
  }

  void _endReviewStroke() {
    if (_strokeUndo.isEmpty) return;
    _reviewUndo.add(Map.of(_strokeUndo));
    if (_reviewUndo.length > 30) _reviewUndo.removeAt(0);
    _strokeUndo = {};
    if (mounted) setState(() {});
  }

  Future<void> _undoReviewStroke() async {
    final store = _reviewStore;
    if (store == null || _reviewUndo.isEmpty) return;
    final changes = _reviewUndo.removeLast();
    try {
      for (final entry in changes.entries) {
        if (entry.value == null) { _reviewCurrent?.remove(entry.key); await store.remove(entry.key); }
        else { _reviewCurrent?[entry.key] = entry.value!; await store.save(entry.value!); }
      }
      if (mounted) setState(() {});
    } catch (_) { if (mounted) _bookmarkNotice('تعذر التراجع عن التظليل'); }
  }

  Widget _withReviewOverlay(Widget child, int page) {
    if (!_reviewMarksEnabled || _preferences == null ||
        (widget.pageBuilder != null && widget.reviewGeometryLoader == null)) return child;
    final store = _reviewStore ??= MushafReviewMarkStore(_preferences!);
    final marks = store.read();
    // The shapes of the words are large. Only a page that shows or takes
    // highlights needs them.
    final needed = (_reviewPen && page == _page) || marks.any((mark) => mark.page == page);
    if (!needed) _reviewWords.remove(page);
    final words = !needed ? null : _reviewWords[page] ??=
        widget.reviewGeometryLoader?.call(page) ?? ExperimentalReviewGeometryStore.instance.load(page);
    return FutureBuilder<MushafMarkerGeometry>(future: widget.reviewMarkerForPage == null ? _markerGeometry : null,
      builder: (context, snapshot) => FutureBuilder<MushafReviewPageGeometry?>(
        future: words,
        builder: (context, words) => MushafReviewOverlay(
          page: page,
          markerPage: widget.reviewMarkerForPage?.call(page) ?? snapshot.data?.pages[page],
          geometry: words.data, marks: marks,
          readingBounds: _fitBounds(page), penEnabled: _reviewPen && page == _page,
          onStrokeStart: _beginReviewStroke, onStrokeEnd: _endReviewStroke,
          onWord: (word, point) => _markReviewWord(page, word),
          child: child)));
  }
  final Map<int, Future<MushafReviewPageGeometry?>> _reviewWords = {};

  final Set<String> _firstDrawKeys = {};

  /// Changes when a page was drawn, so only the ayah signs are built again.
  final ValueNotifier<int> _pagesDrawn = ValueNotifier(0);

  String _drawKey(BuildContext context, int page) =>
      '$page:${resolveMushafAppearance(_appearance, Theme.of(context).brightness).name}:$_fitText:$_orientation';

  void _markFirstDraw(String key, int page) {
    if (!mounted || _firstDrawKeys.contains(key)) return;
    _firstDrawKeys.add(key);
    if (_firstDrawKeys.length > 8) _firstDrawKeys.remove(_firstDrawKeys.first);
    _pagesDrawn.value++;
  }

  late final Future<MushafMarkerGeometry> _markerGeometry =
      MushafMarkerGeometry.load();
  late final Future<MushafAyahGeometry> _ayahGeometry = MushafAyahGeometry.load();

  /// The ayahs of one surah on the page, or a choice where there are more.
  Future<void> _recitePage() async {
    final ranges = _entry(_page).ranges;
    final range = ranges.length == 1 ? ranges.first : await showModalBottomSheet<MushafVerseRange>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('سمّع من هذه الصفحة', style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontFamily: 'Amiri', fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Flexible(child: ListView(shrinkWrap: true, children: [
          for (final range in ranges) ListTile(
            leading: const Icon(Icons.mic_none_rounded, color: AppColors.emerald),
            title: Text('سورة ${range.name}'),
            subtitle: Text(range.firstVerse == range.lastVerse
                ? 'الآية ${range.firstVerse}' : 'الآيات ${range.firstVerse} إلى ${range.lastVerse}'),
            onTap: () => Navigator.pop(context, range)),
        ])),
        const SizedBox(height: 8),
      ])),
    );
    if (mounted && range != null) widget.onRecite!(range.surah, range.firstVerse, range.lastVerse);
  }

  Future<void> _selectAyah(int page, int surah, int verse) async {
    final target = MushafIndexTarget(
      page, surah: surah, verse: verse,
    );
    if (page != _page || !_validVerseTarget(target) || _bookmarkBusy) return;
    setState(() => _selectedVerseTarget = target);
    _scheduleSave();
    final messenger = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    void then(VoidCallback action) {
      messenger.hideCurrentSnackBar();
      if (mounted && _page == page) action();
    }

    final repeat = widget.onRepeat != null;
    final bar = _ayahBar = messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      clipBehavior: Clip.none,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      duration: const Duration(seconds: 8),
      content: MushafAyahBar(
        surah: _entry(page).ranges.firstWhere((range) => range.surah == surah).name,
        ayah: verse,
        onListen: repeat ? () => then(() => _openHifzSetup(surah: surah, verse: verse, listen: true)) : null,
        onRepeat: repeat ? () => then(() => _openHifzSetup(surah: surah, verse: verse)) : null,
        onRecite: widget.onRecite == null ? null : () => then(() => widget.onRecite!(surah, verse,
            _entry(page).ranges.firstWhere((range) => range.surah == surah).lastVerse)),
        onMark: () => then(_openMarks),
        onClose: messenger.hideCurrentSnackBar,
      ),
    ));
    unawaited(bar.closed.then((_) {
      if (_ayahBar == bar) _ayahBar = null;
    }));
  }

  /// The actions of the chosen ayah, while they are on the screen.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _ayahBar;

  Widget _pageContent(BuildContext context, int page) {
    final content = _rawPageContent(context, page);

    if ((!_markerPreviewEnabled && !_ayahHighlightEnabled) ||
        widget.pageBuilder != null ||
        !_fullEdition) {
      return _withReviewOverlay(content, page);
    }

    final repeated = _hifzTarget?.page == page;
    final target = repeated ? _hifzTarget : _selectedVerseTarget;

    final selected = target != null &&
        target.page == page &&
        (repeated || page == _page) &&
        _validVerseTarget(target);

    Widget pageContent = content;
    if (_ayahHighlightEnabled) {
      final appearance = resolveMushafAppearance(_appearance, Theme.of(context).brightness);
      pageContent = MushafAyahOverlay(
        page: page,
        markers: _markerGeometry,
        geometry: _ayahGeometry,
        // Internal experiment: tile readiness and polygon accuracy require iOS validation.
        ready: _ayahHighlightEnabled,
        readingBounds: _fitBounds(page),
        surah: selected && target.highlightText ? target.surah : null,
        ayah: selected && target.highlightText ? target.verse : null,
        dark: appearance == MushafAppearance.emerald || appearance == MushafAppearance.black,
        child: content,
      );
    }

    return _withReviewOverlay(ValueListenableBuilder<int>(
      valueListenable: _pagesDrawn,
      child: pageContent,
      builder: (context, _, pageContent) => MushafMarkerPreview(
      page: page,
      geometry: _markerGeometry,
      surah: selected ? target.surah : null,
      verse: selected ? target.verse : null,
      readingBounds: _fitBounds(page),
      rendererReady: _firstDrawKeys.contains(_drawKey(context, page)),
      onMarkerTap: (marker) => _selectAyah(page, marker.surah, marker.verse),
      child: pageContent!,
    )), page);
  }

  Widget _rawPageContent(BuildContext context, int page) {
    final drawKey = _drawKey(context, page);
    void onFirstDraw() {
      if (mounted && _drawKey(this.context, page) == drawKey) {
        _markFirstDraw(drawKey, page);
      }
    }
    return widget.pageBuilder?.call(context, page) ??
      (MushafRemoteStore.pilotEnabled
        ? MushafRemotePage(
            key: ValueKey('remote-page-$page'), page: page,
            transformation: _orientation == Orientation.landscape ? null : _transform(page),
            readingBounds: _fitBounds(page),
            lineCuts: MushafLines.of(page)?.cuts, frameSides: MushafLines.of(page)?.frame,
            tajweed: _tajweed,
            appearance: resolveMushafAppearance(_appearance, Theme.of(context).brightness).name,
             onFirstDraw: (_markerPreviewEnabled || _ayahHighlightEnabled) ? onFirstDraw : null,
          )
        : MushafVectorView(
        key: ValueKey('vector-page-$page'),
        asset: 'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.aiz',
        transformation: _orientation == Orientation.landscape ? null : _transform(page),
        readingBounds: _fitBounds(page),
        lineCuts: MushafLines.of(page)?.cuts, frameSides: MushafLines.of(page)?.frame,
        tajweed: _tajweed,
        appearance: resolveMushafAppearance(_appearance, Theme.of(context).brightness).name,
        onFirstDraw: (_markerPreviewEnabled || _ayahHighlightEnabled) ? onFirstDraw : null,
      ));
  }

  Widget _portraitPage(int page, bool zoomed) => GestureDetector(
        onTap: _reviewPen ? null : _toggleControls,
        onDoubleTap: _reviewPen ? null : () => _toggleZoom(page),
        child: InteractiveViewer(
          transformationController: _transform(page),
          minScale: 1,
          maxScale: 3,
          panEnabled: zoomed && !_reviewPen,
          onInteractionStart: (_) {
            _portraitPinchChanged = false;
            _portraitPinchStartZoom =
                _transform(page).value.getMaxScaleOnAxis();
          },
          onInteractionUpdate: (details) {
            if (page == _page && details.pointerCount > 1) {
              if ((details.scale - 1).abs() > 0.03) {
                _portraitPinchChanged = true;
              }

              final limit = _portraitPinchStartZoom.clamp(
                  _temporaryPinchLimit, 3.0);

              if (_transform(page).value.getMaxScaleOnAxis() >
                  limit) {
                _applyZoom(limit, focus: details.localFocalPoint);
              }
            }

            _keepLinesVisible(page,
                scaling: details.pointerCount > 1,
                panning: details.pointerCount == 1);
          },
          onInteractionEnd: (_) {
            final shouldFit = _portraitPinchChanged;
            _portraitPinchChanged = false;

            if (shouldFit && page == _page) {
              _queueReadingFit(page, Orientation.portrait);
            } else {
              unawaited(_savePreferredZoom());
            }
          },
          child: SizedBox.expand(child: _pageContent(context, page)),
        ),
      );

  /// The repetition controls, then the khatma button.
  Widget? _bottomBar(bool landscape) {
    final confirm = !_showControls || widget.onConfirmRead == null ? null : SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: landscape ? 2 : 6,
            ),
            child: FilledButton.icon(
              key: const ValueKey('khatma_record_progress'),
              style: FilledButton.styleFrom(
                minimumSize: Size.fromHeight(
                  landscape ? 40 : 48,
                ),
              ),
              onPressed: _confirmingRead ||
                      _khatmaRangeStart == null
                  ? null
                  : _confirmRead,
              icon: const Icon(Icons.check_circle_outline),
              label: Text('تسجيل تقدمي · صفحة $_page'),
            ),
          ),
        );
    if (_hifzTarget == null) return confirm;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SafeArea(
        top: false,
        bottom: confirm == null,
        child: HifzCard(
          compact: landscape || !_showControls,
          onSettings: widget.onRepeat == null ? null
              : () => _openHifzSetup(current: _hifzPlayer?.hifzPlan,
                  listen: _hifzPlayer?.hifzPlan?.flows ?? false),
        ),
      ),
      if (confirm != null) confirm,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final resolved = resolveMushafAppearance(_appearance, Theme.of(context).brightness);
    final palette = mushafNightPalettes[resolved];
    final dark = resolved == MushafAppearance.emerald || resolved == MushafAppearance.black;
    final paper = palette?.background ?? const Color(0xfff2ede1);
    final foreground = palette?.ink ?? const Color(0xff102a20);
    if (_showControls) _measureToolbar();
    return PopScope(
      canPop: !_isKhatmaReader,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isKhatmaReader) {
          unawaited(_requestExit());
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: paper,
      // The page must not be drawn again behind a dialog with a keyboard.
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: _bottomBar(landscape),
      body: AbsorbPointer(
        key: const ValueKey('mushaf_confirmation_lock'),
        absorbing: _confirmingRead,
        child: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: _showControls ? _toolbarHeight : 24,
              bottom: _fitText && !landscape ? _portraitNumberHeight : 0,
              left: 0, right: 0,
              child: LayoutBuilder(builder: (context, box) {
                final resized = (_pageWidth - box.maxWidth).abs() > 0.5 ||
                    (_viewportHeight - box.maxHeight).abs() > 0.5;
                _pageWidth = box.maxWidth;
                _viewportHeight = box.maxHeight;
                _knownHeights[_heightKey(_showControls)] = box.maxHeight;
                if (resized && !landscape && _transforms.containsKey(_page)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || _orientation != Orientation.portrait) return;
                    final scale = _transform(_page).value.getMaxScaleOnAxis();
                    if (scale > 3.001) {
                      _applyZoom(3);
                    } else {
                      _keepLinesVisible(_page);
                    }
                  });
                }
                if (landscape) {
                  return _landscapeGestures(_followMotion(ListView.builder(
                    key: const ValueKey('qcf4-landscape'),
                    controller: _vertical,
                    physics: _confirmingRead || _landscapePinching || _reviewPen
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemExtentBuilder: _fullEdition
                        ? (index, dimensions) => _pageHeight(index + 1)
                        : null,
                    itemCount: _pageCount,
                    // A page is longer than the screen. The whole next one is ready.
                    scrollCacheExtent: ScrollCacheExtent.pixels(_landscapeZoom > 1.3
                        ? box.maxHeight : math.max(box.maxHeight, _pageHeight(_page))),
                    padding: EdgeInsets.zero,
                    itemBuilder: (context, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _reviewPen ? null : _toggleControls,
                      onDoubleTap: _reviewPen ? null : () => _toggleZoom(_page),
                      child: SizedBox(
                        width: box.maxWidth,
                        height: _pageHeight(index + 1),
                        child: Column(
                          children: [
                            Expanded(child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          controller: _reviewMarksEnabled
                              ? _reviewHorizontal.putIfAbsent(index + 1, ScrollController.new)
                              : null,
                          physics: !_landscapePinching &&
                                  !_confirmingRead &&
                                  !_reviewPen &&
                                  _landscapeZoom > 1.001
                              ? const ClampingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          child: SizedBox(
                            width: box.maxWidth * _landscapeZoom,
                            height: _pageArtworkHeight(index + 1),
                            child: _pageContent(context, index + 1),
                          ),
                            )),
                            if (_fitText) _fitPageNumber(index + 1, foreground),
                          ],
                        ),
                      ),
                    ),
                  )));
                }
                return ValueListenableBuilder<bool>(
                  valueListenable: _zoomed,
                  builder: (context, zoomed, _) => _followMotion(PageView.builder(
                    controller: _pages,
                    allowImplicitScrolling: true,
                    // Two pages on each side are ready for quick turning.
                    scrollCacheExtent: ScrollCacheExtent.viewport(_fullEdition ? 2 : 1),
                    reverse: false,
                    itemCount: _pageCount,
                    physics: _confirmingRead || zoomed || _reviewPen
                        ? const NeverScrollableScrollPhysics()
                        : const MushafPagePhysics(),
                    onPageChanged: (index) {
                      _ayahBar?.close();
                      if (!_restoringOffset && !_confirmingRead) {
                        _changePage(index + 1);
                      }
                    },
                    itemBuilder: (context, index) => _fullEdition
                        ? _portraitPage(index + 1, zoomed)
                        : _KeepReadingPageAlive(
                            child: _portraitPage(index + 1, zoomed),
                          ),
                  )),
                );
              })),
              if (_fitText && !landscape)
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: _fitPageNumber(_page, foreground),
                ),
              if (!_showControls)
                PositionedDirectional(
                  top: 0, start: 8, end: 8,
                  child: IgnorePointer(child: SizedBox(height: 24, child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fullEdition ? 'الجزء ${_entry(_page).juz}' : 'الجزء ١', style: TextStyle(color: foreground, fontSize: _fitText ? 13 : 12)),
                      const SizedBox(width: 12),
                      // A page with several surahs has a long heading.
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_readingHeading,
                          style: TextStyle(color: foreground, fontSize: _fitText ? 13 : 12)))),
                    ],
                  ))),
                ),
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) { _measureToolbar(); return false; },
                  child: SizeChangedLayoutNotifier(child:
                  !_showControls ? const SizedBox.shrink() : _toolbar(paper, foreground, dark),
                ),
                ),
              ),
          ],
        ),
      ),
      ),
    )));
  }
}

/// Turns a page as before, but it settles sooner and can be turned again at
/// once. The usual movement of Flutter is slower than that of a phone.
class MushafPagePhysics extends PageScrollPhysics {
  const MushafPagePhysics({super.parent});

  @override
  MushafPagePhysics applyTo(ScrollPhysics? ancestor) =>
      MushafPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: .5, stiffness: 240, ratio: 1);
}

// Retain visited native views during portrait paging to avoid recreating them
// when the reader returns. The preview has at most four pages.
class _KeepReadingPageAlive extends StatefulWidget {
  const _KeepReadingPageAlive({required this.child});
  final Widget child;

  @override
  State<_KeepReadingPageAlive> createState() => _KeepReadingPageAliveState();
}

class _KeepReadingPageAliveState extends State<_KeepReadingPageAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
