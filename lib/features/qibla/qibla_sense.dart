import 'dart:math' as math;

import 'own_compass.dart';
import 'qibla_steady.dart';

/// How far one compass can be believed: 0 good, 1 medium, 2 approximate, 3 not
/// to be shown.
typedef CompassLevel = int;

/// Puts together what the phone tells of its direction: the compass of the
/// system, its own turning, and the bare magnet sensor, by which the page makes
/// a compass of its own that no magnet in the case bends.
///
/// The compass of the system gives the direction at once. A small turn then
/// shows whether it was right, and from there on north is known.
class QiblaSense {
  final steady = SteadyHeading();
  final _felt = FeltHeading();
  final _own = OwnCompass();
  EarthField _earth = const (declination: 0, level: 32, down: 28);
  int _unfelt = 0;

  /// What the system says of its compass, and whether it cannot be asked now.
  CompassLevel? _said;
  bool _unsure = false, _carried = false;

  /// How far the own compass is to be believed, and nothing while it is not.
  CompassLevel? _ownLevel;

  /// Whether the field is not that of the earth, and since when it is so or no
  /// longer so: the page tells of metal only when that lasts.
  bool _bent = false, _metal = false;
  double? _otherwise;

  /// The compass measures from the top of the phone, which points at the sky.
  bool upright = false;

  void place(EarthField earth) => _earth = earth;

  void reset() {
    steady.reset();
    _felt.reset();
    _own.reset();
    _unfelt = 0;
    _said = _ownLevel = null;
    _unsure = _carried = _bent = _metal = upright = false;
    _otherwise = null;
  }

  /// Whether metal or a magnet near the phone bends the field of the earth.
  bool get metal => _metal && !steady.known;

  /// Whether the direction was shown to be right by turning the phone. One that
  /// does not feel its turning cannot tell, and is taken at its word.
  bool get proven => _felt.value == null || steady.proven;

  /// Whether the direction still stands though the compass has fallen silent.
  bool get stands => steady.known;

  CompassLevel? get level {
    if (steady.value == null) return null;
    final said = _said ?? 3;
    if (_carried) return math.max(said, 2);
    if (steady.known) return _ownLevel ?? 1;
    final worse = steady.doubted || _unsure || _bent ? 2 : proven ? 0 : 1;
    return math.max(said, worse);
  }

  /// The phone turns, see [FeltHeading.read].
  void turned(Direction rate, Direction up, double at) {
    _unfelt = 0;
    if (_felt.read(rate, up, at) case final felt?) steady.moved(felt, _felt.at);
  }

  /// The bare magnet sensor reads [field], in microtesla.
  void magnet(Direction field) {
    final frame = _felt.frame, turn = _felt.value, at = _felt.at;
    if (frame == null || turn == null || at == null) return;
    _own.read(field, frame, at);
    final strange = _own.strangeness(_earth), accuracy = _own.accuracy;
    // So far from the earth that no error of the sensor explains it.
    _bent = strange > .25;
    if (_bent == _metal) {
      _otherwise = null;
    } else if (at - (_otherwise ??= at) >= 1) {
      _metal = _bent;
      _otherwise = null;
    }
    if (accuracy > _enough || strange > .2 || !_own.calm) {
      _ownLevel = null;
      return;
    }
    _ownLevel = accuracy <= 9 && strange <= .12 ? 0 : 1;
    steady.know(_earth.declination - _own.north, turn: turn, at: at);
  }

  static const _enough = 15.0;

  /// The compass of the system reads [heading] from true north, right to within
  /// [accuracy], which counts as [level]. [fromTop]: it is measured from the top
  /// of the phone however upright that is. [carried]: in a car, where it may be
  /// the direction of the road. Tells whether there is a direction now.
  bool compass(double heading, {
    required double accuracy,
    required CompassLevel level,
    double? at,
    bool fromTop = false,
    bool carried = false,
  }) {
    // A feeling that has fallen silent would hold the dial still.
    if (_felt.value != null && ++_unfelt > 20) {
      _felt.reset();
      _own.reset();
      steady.reset();
      _bent = _metal = false;
      _otherwise = null;
      _ownLevel = null;
    }
    _said = level;
    _carried = carried;
    final turn = _felt.value, time = _felt.at ?? at;
    if (turn == null || time == null) {
      _unsure = upright = false;
      steady.read(heading);
      return true;
    }
    final top = _felt.top;
    upright = fromTop && top == null;
    _unsure = carried || fromTop && _felt.steep;
    // It would be the opposite direction as easily as the right one.
    if (upright && steady.value == null) return false;
    steady.follow(heading, turn: turn, measured: fromTop ? top : null, at: time, accuracy: accuracy, unsure: _unsure);
    return true;
  }
}
