import '../../../core/services/notification_plan.dart';
import '../../../core/services/umm_al_qura.dart';
import 'dear.dart';
import 'dear_words.dart';

const _first = 48000, _tree = 48900, _feast = 48950;

/// The days ahead that are told of, where a reminder cannot simply repeat.
const _ahead = 7, _dated = 3;

/// All that «سِراج الودّ» tells of: one relative a day, and a supplication for
/// each of the others at its own time, with its words.
List<NotificationCandidate> sirajCandidates(Siraj siraj, HijriCalendar calendar, DateTime now) {
  final result = <NotificationCandidate>[];
  void add(int id, DateTime time, String title, String body, String page, {String? recurrence}) {
    if (!time.isAfter(now)) return;
    result.add(NotificationCandidate(id: id, time: time, title: title, body: body, payload: page,
        family: NotificationFamily.siraj, repeats: recurrence != null, recurrence: recurrence));
  }
  DateTime at(int ahead, int minutes) =>
      DateTime(now.year, now.month, now.day + ahead, minutes ~/ 60, minutes % 60);

  final tree = siraj.of(SirajSection.tree);
  if (siraj.treeReminds && tree.isNotEmpty) {
    for (var day = 0; day < _ahead; day++) {
      final time = at(day, siraj.treeMinutes);
      if (kinOfDay(tree, time) case final dear?) {
        add(_tree + day, time, 'صلة اليوم: ${dear.yours}', kinLine(dear, time), 'open_rahm');
      }
    }
    // The second day of each feast: it is one even if the month began a day late.
    final feast = [for (final dear in tree) if (dear.every == Every.feasts) dear];
    if (feast.isNotEmpty) {
      for (final (index, month, day) in const [(0, 10, 2), (1, 12, 11)]) {
        final left = calendar.daysTo(now, month, day);
        if (left == null) continue;
        add(_feast + index, at(left, siraj.treeMinutes), 'العيد فرصة للصلة',
            '${[for (final dear in feast.take(3)) dear.yours].join('، ')}. دقيقتان تكفيان', 'open_rahm');
      }
    }
  }

  for (final dear in siraj.people) {
    if (dear.section == SirajSection.tree) continue;
    final gone = dear.section == SirajSection.departed, id = _first + dear.slot * 5;
    final title = dear.parents ? 'ادعُ لوالديك' : gone ? 'ادعُ لـ ${dear.title} ${dear.mercy}' : 'ادعُ لـ ${dear.title}';
    final body = reminderWords(dear), page = gone ? 'open_qandil' : 'open_ghayb';
    void dated(int id, int step, int minutes, String title, String body) {
      // A day out of every [step], counted from the day they were added.
      final into = daysBetween(dear.since, now) % step;
      for (var turn = 0, day = (step - into) % step; turn < _dated; day += step) {
        if (!at(day, minutes).isAfter(now)) continue;
        add(id + turn, at(day, minutes), title, body, page);
        turn++;
      }
    }
    switch (dear.every) {
      case Every.day:
        final today = at(0, dear.minutes);
        add(id, today.isAfter(now) ? today : at(1, dear.minutes), title, body, page, recurrence: 'daily');
      case Every.week:
        var day = (dear.weekday - now.weekday) % 7;
        if (!at(day, dear.minutes).isAfter(now)) day += 7;
        add(id, at(day, dear.minutes), title, body, page, recurrence: 'weekly');
      case final every:
        dated(id, every.days, dear.minutes, title, body);
    }
    if (gone && dear.charity) {
      // One is enough: it is counted again each time the app is opened.
      var day = (30 - daysBetween(dear.since, now) % 30) % 30;
      if (!at(day, dear.minutes).isAfter(now)) day += 30;
      add(id + 4, at(day, dear.minutes), 'صدقة عن ${dear.title}', 'تذكير طلبته لنفسك، ولو بالقليل.', page);
    }
  }
  return result;
}

/// The nearest of [all] that fit in [room]: one for everyone first, then the
/// second of each, so that nobody is left out for another's three.
List<NotificationCandidate> nearestOfSiraj(Iterable<NotificationCandidate> all, int room) {
  final streams = <int, List<NotificationCandidate>>{};
  for (final item in all.toList()..sort((a, b) => a.time.compareTo(b.time))) {
    final stream = item.id >= _tree ? _tree : (item.id - _first) ~/ 5;
    (streams[stream] ??= []).add(item);
  }
  final result = <NotificationCandidate>[];
  for (var turn = 0; result.length < room; turn++) {
    final heads = [for (final list in streams.values) if (turn < list.length) list[turn]];
    if (heads.isEmpty) break;
    result.addAll(heads.take(room - result.length));
  }
  return result;
}
