import 'package:timezone/timezone.dart' as tz;

Duration _phoneOffset(DateTime instant) => instant.toLocal().timeZoneOffset;

/// The zone whose clock agrees with this phone's all through the coming year,
/// so that a reminder which repeats every day keeps its hour for a traveller
/// and through summer time. Riyadh is tried first and is also the fallback.
tz.Location phoneTimeZone({
  Duration Function(DateTime instant) offsetAt = _phoneOffset,
  DateTime? now,
}) {
  final riyadh = tz.getLocation('Asia/Riyadh');
  final start = (now ?? DateTime.now()).toUtc();
  final samples = [
    for (var week = 0; week <= 52; week++) start.add(Duration(days: week * 7)),
  ];
  final offsets = [for (final sample in samples) offsetAt(sample)];
  bool agrees(tz.Location zone) {
    for (var i = 0; i < samples.length; i++) {
      if (tz.TZDateTime.from(samples[i], zone).timeZoneOffset != offsets[i]) {
        return false;
      }
    }
    return true;
  }

  if (agrees(riyadh)) return riyadh;
  for (final zone in tz.timeZoneDatabase.locations.values) {
    if (agrees(zone)) return zone;
  }
  return riyadh;
}
