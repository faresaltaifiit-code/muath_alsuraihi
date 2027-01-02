import '../../../core/services/notification_plan.dart';
import '../../../core/services/umm_al_qura.dart';
import 'dear.dart';
import 'dear_words.dart';

const _first = 48000, _later = 48800, _feast = 48950;

/// How many are set ahead, where a reminder cannot simply repeat.
const _dated = 3;

const _question = 'open_siraj|', _again = '|again';

/// The reminder that asks about the one at [slot] when it is tapped.
String sirajPayload(int slot, {bool again = false}) => '$_question$slot${again ? _again : ''}';

/// Who a tapped reminder asks about, and whether it is the second time.
({int slot, bool again})? sirajQuestionOf(String? payload) {
  if (payload == null || !payload.startsWith(_question)) return null;
  final again = payload.endsWith(_again);
  final slot = int.tryParse(payload.substring(_question.length, payload.length - (again ? _again.length : 0)));
  return slot == null ? null : (slot: slot, again: again);
}

String _titleOf(Dear dear) => switch (dear) {
      Dear(section: SirajSection.tree) => 'صلة اليوم: ${dear.yours}',
      Dear(parents: true) => 'ادعُ لوالديك',
      Dear(section: SirajSection.departed) => 'ادعُ لـ ${dear.title} ${dear.mercy}',
      _ => 'ادعُ لـ ${dear.title}',
    };

/// All that «سِراج الودّ» tells of: each at the time
/// that was chosen for them, and a supplication with its words.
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
    for (final dear in tree) {
      final id = _first + dear.slot * 5, page = sirajPayload(dear.slot);
      const words = 'دقيقتان تكفيان، ابدأ بسلام';
      final reached = dear.last != null && daysBetween(dear.last!, now) == 0;
      final times = [
        // Whoever was reached today is not called to again before tomorrow.
        for (var day = reached ? 1 : 0; day < 160; day++)
          if (at(day, dear.minutes) case final time when time.isAfter(now) && isDayOf(dear, time)) time,
      ];
      if (times.isEmpty) continue;
      // One that repeats lasts however long the app stays closed. It cannot
      // leave out today, so the next ones are set by their dates.
      final skips = reached && at(0, dear.minutes).isAfter(now) && isDayOf(dear, now);
      if (dear.every == Every.month || skips) {
        for (final (turn, time) in times.take(_dated).indexed) {
          add(id + turn, time, _titleOf(dear), words, page);
        }
      } else {
        add(id, times.first, _titleOf(dear), words, page,
            recurrence: dear.every == Every.day ? 'daily' : 'weekly');
      }
    }
    // The second day of each feast: it is one even if the month began a day late.
    final feast = [for (final dear in tree) if (dear.every == Every.feasts) dear];
    if (feast.isNotEmpty) {
      for (final (index, month, day) in const [(0, 10, 2), (1, 12, 11)]) {
        final left = calendar.daysTo(now, month, day);
        if (left == null) continue;
        add(_feast + index, at(left, feast.first.minutes), 'العيد فرصة للصلة',
            '${[for (final dear in feast.take(3)) dear.yours].join('، ')}. دقيقتان تكفيان', 'open_rahm');
      }
    }
  }

  for (final dear in siraj.people) {
    if (dear.section == SirajSection.tree) continue;
    final gone = dear.section == SirajSection.departed, id = _first + dear.slot * 5;
    final title = _titleOf(dear), body = reminderWords(dear), page = sirajPayload(dear.slot);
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
      add(id + 4, at(day, dear.minutes), 'صدقة عن ${dear.title}', 'تذكير طلبته لنفسك، ولو بالقليل.', 'open_qandil');
    }
  }
  for (final dear in siraj.people) {
    final stopped = dear.section == SirajSection.tree && !siraj.treeReminds;
    if (siraj.later[dear.slot] case final time? when !stopped) {
      add(_later + dear.slot, time, _titleOf(dear),
          dear.section == SirajSection.tree ? kinLine(dear, time) : reminderWords(dear),
          sirajPayload(dear.slot, again: true));
    }
  }
  return result;
}

/// The nearest of [all] that fit in [room]: one for everyone first, then the
/// second of each, so that nobody is left out for another's three.
List<NotificationCandidate> nearestOfSiraj(Iterable<NotificationCandidate> all, int room) {
  final streams = <int, List<NotificationCandidate>>{};
  for (final item in all.toList()..sort((a, b) => a.time.compareTo(b.time))) {
    final stream = item.id >= _feast ? _feast : item.id >= _later ? item.id : (item.id - _first) ~/ 5;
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
