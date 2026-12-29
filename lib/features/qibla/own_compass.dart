import 'dart:math' as math;

import 'qibla_steady.dart';

/// The magnetic field of the earth at a place, in microtesla: along the ground
/// and downwards.
typedef EarthField = ({double declination, double level, double down});

/// Finds north from the bare readings of the magnet sensor.
///
/// A magnet in the case, or in the phone itself, turns round with the phone,
/// while the field of the earth stands still. As the phone knows its own
/// turning, a small turn is enough to tell the two apart and to take the magnet
/// away, whatever its strength. What is left has the strength of the field of
/// the earth here, or else there is metal near, and then no compass can tell.
class OwnCompass {
  /// The field in the frame of [FeltHeading] (its north, its east, the sky),
  /// then what the phone carries with it (its right, its top, its front).
  final _state = List.filled(6, 0.0);
  final _doubt = List.generate(6, (_) => List.filled(6, 0.0));
  double? _at, _strangeSince, _calmSince;

  /// How far the readings are from what was found, on the average, squared.
  double _misfit = 0;
  Direction? _north, _sky;

  /// One reading is off by so much, mostly in the same way as the one beside
  /// it: only another way of holding the phone tells something new.
  static const _error = 2.0, _step = 3.0;

  /// How fast the field may change around the phone, and what it carries.
  static const _wander = .7, _shift = .12;

  OwnCompass() {
    reset();
  }

  void reset() {
    for (var i = 0; i < 6; i++) {
      _state[i] = 0;
      for (var j = 0; j < 6; j++) {
        _doubt[i][j] = i != j ? 0 : i < 3 ? 80.0 * 80 : 800.0 * 800;
      }
    }
    _at = _strangeSince = _calmSince = null;
    _north = _sky = null;
    _misfit = 0;
  }

  static double _dot(Direction a, Direction b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

  /// The sensor reads [field] with the phone held as [frame] tells.
  void read(Direction field, FeltFrame frame, double at) {
    if (!_dot(field, field).isFinite || !at.isFinite) return;
    final before = _at, past = before == null ? 0.0 : at - before;
    if (past < 0 || past > 2) {
      reset();
    } else if (before != null && past < .05) {
      return;
    }
    // By how much the phone is held otherwise than at the last reading.
    var turned = 180.0;
    if ((_north, _sky) case (final north?, final sky?)) {
      double apart(Direction a, Direction b) => math.acos(_dot(a, b).clamp(-1.0, 1.0)) * 180 / math.pi;
      turned = math.max(apart(north, frame.north), apart(sky, frame.sky));
    }
    // The magnet sensor comes a little late: in a quick turn it is not asked.
    if (_at != null && past > 0 && turned / past > 150) {
      _north = frame.north;
      _sky = frame.sky;
      _at = at;
      return;
    }
    _at = at;
    _north = frame.north;
    _sky = frame.sky;
    for (var i = 0; i < 6; i++) {
      _doubt[i][i] += (i < 3 ? _wander * _wander : _shift * _shift) * past;
    }
    final east = frame.east;
    final rows = [
      ([frame.north.$1, east.$1, frame.sky.$1, 1.0, 0.0, 0.0], field.$1),
      ([frame.north.$2, east.$2, frame.sky.$2, 0.0, 1.0, 0.0], field.$2),
      ([frame.north.$3, east.$3, frame.sky.$3, 0.0, 0.0, 1.0], field.$3),
    ];
    final noise = _error * _error * math.max(1, _step / math.max(turned, .3));
    // A field that is suddenly another: the phone came near metal, or left it.
    var strange = 0.0;
    for (final (row, value) in rows) {
      final off = value - _said(row), spread = _spread(row) + _error * _error;
      strange = math.max(strange, off * off / spread);
    }
    if (strange > 16) {
      _calmSince = null;
      final since = _strangeSince ??= at;
      var most = 0.0;
      for (final (row, value) in rows) {
        most = math.max(most, (value - _said(row)).abs());
      }
      for (var i = 0; i < 3; i++) {
        _doubt[i][i] += most * most;
      }
      // It does not settle: what the phone carries has changed as well.
      if (at - since > 3) {
        for (var i = 3; i < 6; i++) {
          _doubt[i][i] += most * most;
        }
      }
    } else {
      _calmSince ??= at;
      if (at - _calmSince! > 1) _strangeSince = null;
    }
    for (final (row, value) in rows) {
      _learn(row, value, noise);
    }
    var left = 0.0;
    for (final (row, value) in rows) {
      final off = value - _said(row);
      left += off * off / 3;
    }
    _misfit += (left - _misfit) * (turned / 30).clamp(0.0, .2);
  }

  double _said(List<double> row) {
    var sum = 0.0;
    for (var i = 0; i < 6; i++) {
      sum += row[i] * _state[i];
    }
    return sum;
  }

  double _spread(List<double> row) {
    var sum = 0.0;
    for (var i = 0; i < 6; i++) {
      for (var j = 0; j < 6; j++) {
        sum += row[i] * _doubt[i][j] * row[j];
      }
    }
    return sum;
  }

  void _learn(List<double> row, double value, double noise) {
    final gain = List.filled(6, 0.0);
    for (var i = 0; i < 6; i++) {
      for (var j = 0; j < 6; j++) {
        gain[i] += _doubt[i][j] * row[j];
      }
    }
    var spread = noise;
    for (var i = 0; i < 6; i++) {
      spread += row[i] * gain[i];
    }
    final off = value - _said(row);
    for (var i = 0; i < 6; i++) {
      _state[i] += gain[i] * off / spread;
    }
    for (var i = 0; i < 6; i++) {
      for (var j = i; j < 6; j++) {
        _doubt[i][j] = _doubt[j][i] = _doubt[i][j] - gain[i] * gain[j] / spread;
      }
    }
  }

  /// Magnetic north, in degrees to the right of the north of [FeltHeading].
  double get north => (math.atan2(_state[1], _state[0]) * 180 / math.pi + 360) % 360;

  /// How strong the level field is, and how strong the one that points down.
  double get level => math.sqrt(_state[0] * _state[0] + _state[1] * _state[1]);
  double get down => -_state[2];

  /// How strong a magnet the phone carries, with its own.
  double get carried => math.sqrt(_state[3] * _state[3] + _state[4] * _state[4] + _state[5] * _state[5]);

  /// By how many degrees [north] may be off, as far as the turning and the
  /// readings that do not fit tell.
  double get accuracy {
    final size = level;
    if (size < 1) return 180;
    final a = -_state[1] / size, b = _state[0] / size;
    final across = a * a * _doubt[0][0] + 2 * a * b * _doubt[0][1] + b * b * _doubt[1][1];
    final worse = math.max(1.0, math.sqrt(_misfit) / _error);
    return math.atan(2 * worse * math.sqrt(math.max(0, across)) / size) * 180 / math.pi;
  }

  /// How far the field is from that of the earth, as a share of it: nothing
  /// where the phone has not been held in enough ways to tell.
  double strangeness(EarthField earth) {
    final size = level;
    if (size < 1) return 0;
    final a = _state[0] / size, b = _state[1] / size;
    final along = math.sqrt(math.max(0, a * a * _doubt[0][0] + 2 * a * b * _doubt[0][1] + b * b * _doubt[1][1]));
    final whole = math.sqrt(earth.level * earth.level + earth.down * earth.down);
    final byLevel = math.max(0.0, (size - earth.level).abs() - along) / earth.level;
    final byDown = math.max(0.0, (down - earth.down).abs() - 2 * math.sqrt(math.max(0, _doubt[2][2]))) / whole;
    return math.max(byLevel, byDown);
  }

  /// Whether the field has stood still for a while.
  bool get calm => _strangeSince == null;
}
