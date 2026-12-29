import 'dart:math' as math;

/// A phone in a hand, and what its sensors would tell of it: the gyroscope and
/// gravity as Android and iOS give them, and a compass that metal may bend.
class SimulatedHand {
  /// Degrees: to the right of north, raised at the top, rolled to its right.
  double heading = 0, tilt = 0, roll = 0, time = 100;
  /// How many degrees a second the gyroscope strays, about each side.
  double stray = 0;
  List<List<double>>? _before;
  Map<String, Object> _felt = const {};

  static List<List<double>> _times(List<List<double>> a, List<List<double>> b) => [
        for (var i = 0; i < 3; i++)
          [for (var j = 0; j < 3; j++) a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j]],
      ];

  /// Its right, top and front as columns, seen from east, north and the sky.
  List<List<double>> get pose {
    const radians = math.pi / 180;
    final h = -heading * radians, t = tilt * radians, r = roll * radians;
    return _times(
      _times(
        [[math.cos(h), -math.sin(h), 0], [math.sin(h), math.cos(h), 0], [0, 0, 1]],
        [[1, 0, 0], [0, math.cos(t), -math.sin(t)], [0, math.sin(t), math.cos(t)]],
      ),
      [[math.cos(r), 0, math.sin(r)], [0, 1, 0], [-math.sin(r), 0, math.cos(r)]],
    );
  }

  void move({double heading = 0, double tilt = 0, double roll = 0, double seconds = .02}) {
    _before ??= pose;
    this.heading += heading;
    this.tilt += tilt;
    this.roll += roll;
    time += seconds;
    final now = pose, before = _before!;
    // The small rotation between the two, about the phone's own sides.
    final step = _times([for (var i = 0; i < 3; i++) [for (var j = 0; j < 3; j++) before[j][i]]], now);
    final bias = stray * math.pi / 180;
    _felt = {
      'rate': [
        (step[2][1] - step[1][2]) / 2 / seconds + bias,
        (step[0][2] - step[2][0]) / 2 / seconds + bias,
        (step[1][0] - step[0][1]) / 2 / seconds + bias,
      ],
      'up': [now[2][0] * 9.81, now[2][1] * 9.81, now[2][2] * 9.81],
      'time': time,
    };
    _before = now;
  }

  Map<String, Object> get felt {
    if (_felt.isEmpty) move();
    return _felt;
  }

  /// Where the top of the phone points; held upright, where its back faces.
  double get pointing {
    final now = pose;
    final rising = ((now[2][1] - .9) / .08).clamp(0.0, 1.0);
    final upright = rising * rising * (3 - 2 * rising);
    return (math.atan2((1 - upright) * now[0][1] - upright * now[0][2],
                    (1 - upright) * now[1][1] - upright * now[1][2]) * 180 / math.pi + 360) % 360;
  }

  /// What the bare magnet sensor reads, in microtesla: the field of the earth
  /// about Riyadh, with metal in the [room] (east, north, up) that bends it, and
  /// a magnet the phone [carries] (at its right, top and front).
  Map<String, Object> field({
    List<double> carries = const [0, 0, 0],
    List<double> room = const [0, 0, 0],
  }) {
    final now = pose, there = [room[0], 32 + room[1], -28 + room[2]];
    return {
      'field': [
        for (var i = 0; i < 3; i++)
          now[0][i] * there[0] + now[1][i] * there[1] + now[2][i] * there[2] + carries[i],
      ],
      'time': time,
    };
  }

  /// Where the top of the phone alone points, as an iPhone measures it.
  double get top {
    final now = pose;
    return (math.atan2(now[0][1], now[1][1]) * 180 / math.pi + 360) % 360;
  }

  Map<String, Object> compass({double wrong = 0, double accuracy = 8}) => {
        'ready': true,
        'heading': (pointing + wrong) % 360,
        'accuracy': accuracy,
        'time': time,
      };
}
