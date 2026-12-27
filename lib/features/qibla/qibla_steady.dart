import 'dart:async';
import 'dart:math' as math;

double _turn(double to, double from) => (to - from + 540) % 360 - 180;

/// A direction as seen from the screen: to its right, to its top, out of it.
typedef Direction = (double, double, double);

double _along(Direction a, Direction b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

Direction _across(Direction a, Direction b) => (
      a.$2 * b.$3 - a.$3 * b.$2,
      a.$3 * b.$1 - a.$1 * b.$3,
      a.$1 * b.$2 - a.$2 * b.$1,
    );

Direction _sum(Direction a, double times, Direction b) =>
    (a.$1 + times * b.$1, a.$2 + times * b.$2, a.$3 + times * b.$3);

Direction? _unit(Direction a) {
  final length = math.sqrt(_along(a, a));
  return length.isFinite && length > 1e-6 ? _sum((0, 0, 0), 1 / length, a) : null;
}

/// Where the phone points by its own feeling alone, in degrees from a north of
/// its own. It keeps hold of one level direction while the phone turns, tilts
/// and rolls around it, so a movement of the wrist is not taken for a turn.
class FeltHeading {
  Direction? _north, _rate;
  double? _at, _value;
  bool _steep = false;

  double? get value => _value;

  /// Held upright or face down, where a compass that measures from the top of
  /// the phone cannot tell, or points the other way round.
  bool get steep => _steep;

  void reset() {
    _north = _rate = null;
    _at = _value = null;
    _steep = false;
  }

  /// The phone turns at [rate], in radians a second about each direction of the
  /// screen by the right hand, with [up] pointing at the sky, [at] so many seconds.
  double? read(Direction rate, Direction up, double at) {
    final sky = _unit(up);
    if (sky == null || !at.isFinite || !_along(rate, rate).isFinite) return _value;
    final passed = at - (_at ?? at), before = _rate ?? rate;
    var north = _north ?? (sky.$1.abs() < .9 ? (1.0, 0.0, 0.0) : (0.0, 1.0, 0.0));
    if (passed > 0 && passed < .5) {
      // What stands still turns the other way round for the phone.
      final turn = _sum(_sum((0, 0, 0), .5, before), .5, rate);
      final angle = -math.sqrt(_along(turn, turn)) * passed;
      if (_unit(turn) case final axis?) {
        final (sine, cosine) = (math.sin(angle), math.cos(angle));
        north = _sum(
          _sum(_sum((0, 0, 0), cosine, north), sine, _across(axis, north)),
          _along(axis, north) * (1 - cosine),
          axis,
        );
      }
    }
    final level = _unit(_sum(north, -_along(north, sky), sky));
    if (level == null) return _value;
    _north = level;
    _rate = rate;
    _at = at;
    _steep = sky.$2 > .9 || sky.$3 < .1;
    // Held upright, the top of the phone points at the sky, so the direction
    // its back faces is used, and the one passes into the other.
    final rising = ((sky.$2 - .9) / .08).clamp(0.0, 1.0);
    final upright = rising * rising * (3 - 2 * rising);
    final Direction pointing = (0, 1 - upright, -upright);
    final east = _across(level, sky);
    return _value =
        (math.atan2(_along(pointing, east), _along(pointing, level)) * 180 / math.pi + 360) % 360;
  }
}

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

  /// Whether north is known only from a compass that could not be sure.
  bool _fromUnsure = false;

  /// Since when no compass that could be sure was heard.
  double? _heardAt;

  /// What is left of a correction, so that the dial glides and never jumps.
  double _glide = 0;

  double? get value => _value;

  /// Whether the compass has been saying something else for a while, or could
  /// not be asked for so long that the feeling may have strayed.
  bool get doubted {
    final now = _readAt;
    if (now == null) return false;
    return _other != null && now - _doubtSince >= .5 ||
        now - (_heardAt ?? now) >= 120;
  }

  /// Whether the compass agrees, and has for a while: only then is the
  /// direction to be confirmed.
  bool get settled => _north == null || _agreed >= _settling && _other == null;

  void reset() {
    _value = _target = _doubtful = _north = _other = null;
    _readAt = _readTurn = _heardAt = null;
    _doubtAge = _drift = _agreed = _glide = 0;
    _trusted = 180;
    _fromUnsure = false;
  }

  /// The compass reads [heading], right to within [accuracy], [at] so many
  /// seconds, when the phone points to [turn] by its own feeling.
  /// [unsure]: the compass is not to be asked as the phone is held or carried.
  void follow(
    double heading, {
    required double turn,
    required double at,
    required double accuracy,
    bool unsure = false,
  }) {
    final said = (heading - turn) % 360;
    final north = _north;
    final past = math.max(0.0, at - (_readAt ?? at));
    final quick =
        past > 0 && _turn(turn, _readTurn ?? turn).abs() / past > _tooQuick;
    _readAt = at;
    _readTurn = turn;
    if (north == null) {
      _north = said;
      _trusted = accuracy;
      _fromUnsure = unsure;
      _heardAt = at;
      _target = _value = heading % 360;
      return;
    }
    moved(turn);
    // The compass comes late in a quick turn.
    if (quick) return;
    if (unsure && !_fromUnsure) {
      _other = null;
      return;
    }
    _heardAt = at;
    if (_fromUnsure && !unsure) {
      // Now it can be known: what was taken before counts for nothing.
      _fromUnsure = false;
      _agreed = 0;
      _trusted = accuracy;
    }
    final off = _turn(said, north);
    if (off.abs() <= _near) {
      _other = null;
      final step = math.min(past, .5);
      // The longer they agree, the less one reading moves it.
      final slowness = _agreed < _settling ? .3 : (_agreed / 2).clamp(1.0, 6.0);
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
    // What held for long is not given up in a moment, and still less for a
    // reading that is itself less sure; for one clearly more sure it is.
    final wait = _agreed < _settling
        ? .5
        : accuracy < _trusted - 5
        ? 1.5
        : _agreed.clamp(3.0, 10.0) * (accuracy <= _trusted + 5 ? 1 : 2.5);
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

  /// The phone points to [turn] by its own feeling.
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
