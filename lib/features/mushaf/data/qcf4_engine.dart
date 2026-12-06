import 'package:mushaf/mushaf.dart';
// These types are isolated here because the package does not export its QCF4
// line model or font family helper. Pin and audit the package before upgrades.
// ignore: implementation_imports
import 'package:mushaf/src/hafs/hafs_qcf4_models.dart' as qcf;
// ignore: implementation_imports
import 'package:mushaf/src/hafs/hafs_qcf4_fonts.dart' as qcf_fonts;

sealed class Qcf4Block {
  const Qcf4Block();
}

class Qcf4Header extends Qcf4Block {
  const Qcf4Header(this.surah);
  final int surah;
}

class Qcf4Basmala extends Qcf4Block {
  const Qcf4Basmala();
}

class Qcf4Line extends Qcf4Block {
  const Qcf4Line(this.centered, this.words);
  final bool centered;
  final List<Qcf4Word> words;
}

class Qcf4Word {
  const Qcf4Word(this.glyphs, this.verse, this.endsVerse);
  final String glyphs;
  final int verse;
  final bool endsVerse;
}

/// Minimal boundary around the third-party QCF4 runtime.
///
/// The preview intentionally exposes only the first four pages. This adapter
/// does not declare the underlying font or text assets licensed for release.
abstract interface class Qcf4Runtime {
  Future<void> initialize();
  Future<void> prepareFont(int page);
  bool hasPageData(int page);
}

class BundledMushafRuntime implements Qcf4Runtime {
  @override
  Future<void> initialize() async {
    await Mushaf.initialize();
    await HafsQcf4Store.ensureReady();
    await QpcPageFonts.loadBasmalahFont();
  }

  @override
  Future<void> prepareFont(int page) =>
      Mushaf.ensurePageFonts(MushafRiwayah.hafs, page, neighbors: false);

  @override
  bool hasPageData(int page) => HafsQcf4Store.blocksForPage(page).isNotEmpty;
}

class Qcf4PreviewEngine {
  Qcf4PreviewEngine({Qcf4Runtime? runtime})
      : _runtime = runtime ?? BundledMushafRuntime();

  static const int pageCount = 4;
  final Qcf4Runtime _runtime;
  Future<void>? _initialization;

  static void validatePage(int page) {
    if (page < 1 || page > pageCount) {
      throw RangeError.range(page, 1, pageCount, 'page');
    }
  }

  /// Restricts preloading to the preview and keeps the current page first.
  static List<int> windowFor(int page) {
    validatePage(page);
    return [
      page,
      if (page > 1) page - 1,
      if (page < pageCount) page + 1,
    ];
  }

  Future<void> initialize() {
    final current = _initialization;
    if (current != null) return current;
    final future = _initializeOnce();
    _initialization = future;
    return future;
  }

  Future<void> _initializeOnce() async {
    try {
      await _runtime.initialize();
      for (var page = 1; page <= pageCount; page++) {
        if (!_runtime.hasPageData(page)) {
          throw StateError('QCF4 data is missing for page $page');
        }
      }
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> prepareWindow(int page) async {
    final pages = windowFor(page);
    await initialize();
    for (final item in pages) {
      await _runtime.prepareFont(item);
    }
  }

  Future<void> preparePage(int page) async {
    validatePage(page);
    await initialize();
    await _runtime.prepareFont(page);
  }

  /// The caller must await [prepareWindow] before reading the loaded data.
  List<Qcf4Block> pageBlocks(int page) {
    validatePage(page);
    return HafsQcf4Store.blocksForPage(page).map((block) {
      return switch (block) {
        qcf.HafsQcf4SurahHeaderBlock(:final surahNumber) =>
          Qcf4Header(surahNumber),
        qcf.HafsQcf4BasmallahBlock() => const Qcf4Basmala(),
        qcf.HafsQcf4AyahLineBlock(:final isCentered, :final segments) =>
          Qcf4Line(
            isCentered,
            segments.map((word) => Qcf4Word(
              word.glyphs, word.ayahNumber, word.isAyahEnd,
            )).toList(growable: false),
          ),
      };
    }).toList(growable: false);
  }

  String fontFamily(int page, {required bool dark}) {
    validatePage(page);
    return qcf_fonts.HafsQcf4Fonts.familyForPage(
      page, dark: dark, tajweed: false,
    );
  }
}
