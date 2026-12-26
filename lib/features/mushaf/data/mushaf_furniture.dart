import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'mushaf_appearance.dart';

/// The colours of a printed page, as the page itself has them.
class MushafPageColors {
  const MushafPageColors({
    required this.paper,
    required this.ink,
    required this.frame,
    required this.star,
    required this.digit,
    required this.plate,
  });

  /// The paper, the letters, the frame and the band of a surah's name, the sign
  /// of an ayah and its number, and the plate below a name.
  final Color paper, ink, frame, star, digit, plate;

  static const _daytime = MushafPageColors(
    paper: Color(0xfff2ede1),
    ink: Color(0xff231f20),
    frame: Color(0xffc0e2ca),
    star: Color(0xffc0e2ca),
    digit: Color(0xff231f20),
    plate: Color(0xffffffff),
  );
  static const _ivory = MushafPageColors(
    paper: Color(0xffe5d3af),
    ink: Color(0xff503b25),
    frame: Color(0xffc6a974),
    star: Color(0xffc6a974),
    digit: Color(0xff503b25),
    plate: Color(0xffe5d3af),
  );
  static const _emerald = MushafPageColors(
    paper: Color(0xff0d211a),
    ink: Color(0xfff1ebdd),
    frame: Color(0xff284b3c),
    star: Color(0xffc9a66b),
    digit: Color(0xff0d211a),
    plate: Color(0xff0d211a),
  );

  static MushafPageColors of(MushafAppearance appearance) =>
      switch (normalizeMushafAppearance(appearance)) {
        MushafAppearance.ivory => _ivory,
        MushafAppearance.emerald => _emerald,
        _ => _daytime,
      };
}

enum MushafPieceRole { frame, plate, star, digit, ink }

/// One printed shape that is no word, in points from the top left of the page.
class MushafPiece {
  MushafPiece(this.role, this.path, this.line) : bounds = path.getBounds();
  final MushafPieceRole role;
  final Path path;
  final Rect bounds;

  /// The printed line it moves with when the lines are set apart.
  final int line;

  Color colour(MushafPageColors colors) => switch (role) {
    MushafPieceRole.frame => colors.frame,
    MushafPieceRole.plate => colors.plate,
    MushafPieceRole.star => colors.star,
    MushafPieceRole.digit => colors.digit,
    MushafPieceRole.ink => colors.ink,
  };
}

/// Everything on a printed page but its words: the frame, the heads of the
/// surahs, the signs of the ayahs and the small signs between the words.
class MushafFurniturePage {
  const MushafFurniturePage(this.frame, this.pieces);

  /// The inner edge of the frame. The two opening pages have none.
  final Rect? frame;

  /// From the back to the front.
  final List<MushafPiece> pieces;
}

Map<String, dynamic> _decode(Uint8List bytes) =>
    jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;

/// Read from the file that tooling/mushaf_furniture.py takes out of the pages.
class MushafFurniture {
  MushafFurniture._(this._shapes, this._pages);

  final List<dynamic> _shapes;
  final Map<String, dynamic> _pages;

  static Future<MushafFurniture>? _loading;

  /// Reads it anew: a test cannot wait for what another one began.
  static void clear() => _loading = null;

  static Future<MushafFurniture> load() =>
      _loading ??= _read().onError<Object>((error, stack) {
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      });

  static Future<MushafFurniture> _read() async {
    final bytes = await rootBundle.load('assets/mushaf-furniture/pages.json.gz');
    final json = await compute(
      _decode,
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    if (json['version'] != 1) throw const FormatException('Invalid version');
    return MushafFurniture._(
      json['shapes'] as List,
      json['pages'] as Map<String, dynamic>,
    );
  }

  static final _command = RegExp('([mlcz])([-0-9 ]*)');
  static final _number = RegExp('-?[0-9]+');

  /// Each number tells how far it is from the one before it, in hundredths.
  static Path _path(String shape, int left, int top) {
    final path = Path()
      ..fillType = shape.startsWith('e')
          ? PathFillType.evenOdd
          : PathFillType.nonZero;
    var x = left, y = top;
    for (final part in _command.allMatches(shape, 1)) {
      final at = <double>[];
      for (final number in _number.allMatches(part[2]!)) {
        final step = int.parse(number[0]!);
        at.add((at.length.isEven ? x += step : y += step) / 100);
      }
      switch (part[1]) {
        case 'm':
          path.moveTo(at[0], at[1]);
        case 'l':
          path.lineTo(at[0], at[1]);
        case 'c':
          path.cubicTo(at[0], at[1], at[2], at[3], at[4], at[5]);
        default:
          path.close();
      }
    }
    return path;
  }

  MushafFurniturePage page(int number) {
    final page = _pages['$number'] as Map<String, dynamic>;
    final frame = (page['frame'] as List?)?.cast<int>();
    return MushafFurniturePage(
      frame == null
          ? null
          : Rect.fromLTRB(
              frame[0] / 100,
              frame[1] / 100,
              frame[2] / 100,
              frame[3] / 100,
            ),
      [
        for (final item in (page['items'] as List).cast<List<dynamic>>())
          MushafPiece(
            switch (item[0]) {
              'f' => MushafPieceRole.frame,
              'w' => MushafPieceRole.plate,
              's' => MushafPieceRole.star,
              'd' => MushafPieceRole.digit,
              'k' => MushafPieceRole.ink,
              _ => throw const FormatException('Unknown piece'),
            },
            _path(_shapes[item[1] as int] as String, item[2] as int, item[3] as int),
            item[4] as int,
          ),
      ],
    );
  }
}
