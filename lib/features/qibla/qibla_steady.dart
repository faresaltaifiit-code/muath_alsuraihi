import 'dart:async';
import 'dart:math' as math;

double _turn(double to, double from) => (to - from + 540) % 360 - 180;

/// The heading as a steady hand would hold it. A sensor trembles by a few
/// degrees and at times jumps: the tremor is smoothed away while the phone is
/// still, and a real turn is followed at once.
///
/// A compass alone also swings to another side beside metal, though the phone
/// has not moved. Where the phone feels its own turning, [follow] and [moved]
/// go by that, which no metal bends, and the compass only tells where north is:
/// little by little, and against what it said before only when it insists.
class SteadyHeading {
  double? _value, _target, _doubtful;
  double _doubtAge = 0, _drift = 0;

  /// North as the phone's own turning counts it, and for how many seconds the
  /// compass has agreed with it, at best to within how many degrees.
  double? _north;
  double _agreed = 0, _trusted = 180;

  /// Where the compass says north is instead, and since when. And since when it
  /// has not agreed, wherever it pointed.
  double? _other;
  double _otherSince = 0, _doubtSince = 0;
  double? _readAt, _readTurn;

  /// Whether north is known only from a phone held upright, where a compass
  /// may point the other way round.
  bool _fromSteep = false;

  /// What is left of a correction, so that the dial glides and never jumps.
  double _glide = 0;

  double? get value => _value;

  /// Whether the compass has been saying something else for a while.
  bool get doubted =>
      _other != null && (_readAt ?? 0) - _doubtSince >= .5;

  void reset() {
    _value = _target = _doubtful = _north = _other = null;
    _readAt = _readTurn = null;
    _doubtAge = _drift = _agreed = _glide = 0;
    _trusted = 180;
    _fromSteep = false;
  }

  /// The compass reads [heading], right to within [accuracy], [at] so many
  /// seconds, when the phone has [turn]ed so many degrees to the right in all.
  /// [steep]: it is held upright.
  void follow(
    double heading, {
    required double turn,
    required double at,
    required double accuracy,
    bool steep = false,
  }) {
    final said = (heading - turn) % 360;
    final north = _north;
    final past = math.max(0.0, at - (_readAt ?? at));
    final quick =
        past > 0 && (turn - (_readTurn ?? turn)).abs() / past > _tooQuick;
    _readAt = at;
    _readTurn = turn;
    if (north == null) {
      _north = said;
      _trusted = accuracy;
      _fromSteep = steep;
      _target = _value = heading % 360;
      return;
    }
    moved(turn);
    // The compass comes late in a quick turn, and upright it may be reversed.
    if (quick) return;
    if (steep && !_fromSteep) {
      _other = null;
      return;
    }
    if (_fromSteep && !steep) {
      // Now it can be known: what was taken before counts for nothing.
      _fromSteep = false;
      _agreed = 0;
      _trusted = accuracy;
    }
    final off = _turn(said, north);
    if (off.abs() <= _near) {
      _other = null;
      final step = math.min(past, .5);
      final slowness = _agreed < _settling ? .3 : 4.0;
      _agreed += step;
      _trusted = math.min(_trusted, accuracy);
      _correct(off * (1 - math.exp(-step / slowness)), turn);
      return;
    }
    final other = _other;
    if (other == null || _turn(said, other).abs() > _near) {
      if (other == null) _doubtSince = at;
      _other = said;
      _otherSince = at;
      return;
    }
    _other = (other + _turn(said, other) * .1) % 360;
    final wait = _agreed < _settling
        ? .5
        : accuracy <= _trusted + 5
        ? 3.0
        : 8.0;
    if (at - _otherSince < wait) return;
    _correct(_turn(_other!, north), turn);
    _other = null;
    _agreed = _settling;
    _trusted = accuracy;
  }

  static const _near = 12.0, _settling = 1.5, _tooQuick = 40.0;

  void _correct(double by, double turn) {
    _north = (_north! + by) % 360;
    _glide -= by;
    moved(turn);
  }

  /// The phone has turned, [turn] degrees to the right in all.
  void moved(double turn) {
    if (_north case final north?) _target = (north + turn) % 360;
  }

  /// Whether there is something for [advance] to do.
  bool get waiting =>
      _target != null &&
      (_glide.abs() >= .05 || _turn(_target!, _value!).abs() >= .05);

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
    if (_north != null) {
      _glide *= math.exp(-seconds / .5);
      if (_glide.abs() < .02) _glide = 0;
      final error = _turn(target + _glide, value);
      _value = (value + error * (1 - math.exp(-seconds / .07)) + 360) % 360;
      return waiting;
    }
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
