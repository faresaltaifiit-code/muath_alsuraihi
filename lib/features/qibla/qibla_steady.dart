import 'dart:async';
import 'dart:math' as math;

double _turn(double to, double from) => (to - from + 540) % 360 - 180;

/// The heading as a steady hand would hold it. A sensor trembles by a few
/// degrees and at times jumps: the tremor is smoothed away while the phone is
/// still, and a real turn is followed at once.
class SteadyHeading {
  double? _value, _target, _doubtful;
  double _doubtAge = 0, _drift = 0;

  double? get value => _value;

  void reset() {
    _value = _target = _doubtful = null;
    _doubtAge = _drift = 0;
  }

  void read(double heading) {
    final target = _target;
    if (target == null) {
      _value = _target = heading;
      return;
    }
    // A far jump counts once a second reading agrees, or none denies it.
    final doubtful = _doubtful;
    if (_turn(heading, target).abs() > 25 &&
        (doubtful == null || _turn(heading, doubtful).abs() > 25)) {
      _doubtful = heading;
      _doubtAge = 0;
      return;
    }
    _doubtful = null;
    _target = heading;
  }

  /// Moves on by [seconds], and tells whether there is more to move.
  bool advance(double seconds) {
    var target = _target;
    final value = _value;
    if (target == null || value == null) return false;
    if (_doubtful case final doubtful?) {
      _doubtAge += seconds;
      if (_doubtAge >= .25) {
        _target = target = doubtful;
        _doubtful = null;
      }
    }
    final error = _turn(target, value);
    _drift += (error - _drift) * (1 - math.exp(-seconds / .15));
    if (_doubtful == null && error.abs() < .05 && _drift.abs() < .05) {
      return false;
    }
    // Slow for a tremor of two degrees, quick for a turn of fifteen.
    final turning = ((_drift.abs() - 2) / 13).clamp(0.0, 1.0);
    final slowness = .6 - .52 * turning;
    _value =
        (value + error * (1 - math.exp(-seconds / slowness)) + 360) % 360;
    return true;
  }
}

/// How far the compass can be trusted, without flickering between two levels.
/// A better level is taken after half a second, a worse one after two.
class SteadyLevel {
  SteadyLevel(this.onChanged);
  final void Function() onChanged;
  int? _level, _next;
  Timer? _timer;

  int? get value => _level;

  void reset() {
    _timer?.cancel();
    _timer = null;
    _level = _next = null;
  }

  void read(int level) {
    final current = _level;
    if (current == null) {
      _level = level;
      return;
    }
    if (level == current) {
      _timer?.cancel();
      _timer = null;
      _next = null;
      return;
    }
    final next = _next, worse = level > current;
    _next = level;
    if (next != null && (next > current) == worse) return;
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: worse ? 2000 : 500), () {
      _timer = null;
      _level = _next;
      _next = null;
      onChanged();
    });
  }
}
