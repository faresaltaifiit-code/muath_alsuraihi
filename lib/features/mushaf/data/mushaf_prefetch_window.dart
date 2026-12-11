/// Chooses a bounded lookahead from measured download throughput.
int mushafPrefetchWindow(int bytes, Duration elapsed, {int previous = 6}) {
  if (bytes <= 0 || elapsed.inMilliseconds <= 0) return previous.clamp(2, 10);
  final rate = bytes * 1000 / elapsed.inMilliseconds;
  return rate < 100000 ? 2 : rate < 400000 ? 4 : rate < 1000000 ? 6 : rate < 2000000 ? 8 : 10;
}
