import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/arabic_count.dart';

/// The three sections of «سِراج الودّ».
enum SirajSection { tree, unseen, departed }

/// Who someone is to the reader: alone, as the reader says it, and as it is
/// said to the reader.
enum Bond {
  father('أب', 'أبي', 'أبوك'),
  mother('أم', 'أمي', 'أمك', female: true),
  son('ابن', 'ابني', 'ابنك'),
  daughter('ابنة', 'ابنتي', 'ابنتك', female: true),
  brother('أخ', 'أخي', 'أخوك'),
  sister('أخت', 'أختي', 'أختك', female: true),
  grandfather('جد', 'جدي', 'جدك'),
  grandmother('جدة', 'جدتي', 'جدتك', female: true),
  uncle('عم', 'عمي', 'عمك'),
  aunt('عمة', 'عمتي', 'عمتك', female: true),
  maternalUncle('خال', 'خالي', 'خالك'),
  maternalAunt('خالة', 'خالتي', 'خالتك', female: true),
  friend('صديق', 'صديقي', 'صديقك'),
  otherMan('قريب', '', ''),
  otherWoman('قريبة', '', '', female: true);

  const Bond(this.word, this.mine, this.yours, {this.female = false});
  final String word, mine, yours;
  final bool female;

  /// Those a branch of the tree may be.
  static final kin = [for (final bond in values) if (bond != friend) bond];
}

/// Whom a supplication in absence is for.
enum Wish {
  parents('الوالدان'),
  ill('مريض'),
  any('دعاء عام');

  const Wish(this.word);
  final String word;
}

enum Every {
  day('كل يوم', 1),
  otherDay('يوم بعد يوم', 2),
  week('كل أسبوع', 7),
  month('كل شهر', 30),

  /// The two feasts alone.
  feasts('المناسبات', 180);

  const Every(this.word, this.days);
  final String word;
  final int days;
}

/// How a relative was reached.
enum Reach {
  call('اتصال'),
  message('رسالة'),
  visit('زيارة'),
  gift('هدية');

  const Reach(this.word);
  final String word;
}

/// Someone in «سِراج الودّ». It is kept on the phone alone.
class Dear {
  const Dear({
    required this.slot,
    required this.section,
    required this.name,
    required this.every,
    required this.since,
    this.bond = Bond.otherMan,
    this.wish = Wish.any,
    this.phone,
    this.weekday = DateTime.friday,
    this.monthDay = 1,
    this.minutes = 17 * 60,
    this.words,
    this.last,
    this.reach,
    this.friends,
    this.charity = false,
  });

  /// Its place among the requests of the phone, never shared with another.
  final int slot;
  final SirajSection section;
  final String name;
  final Bond bond;
  final Wish wish;
  final String? phone;
  final Every every;

  /// The day of the week, the day of the month and the hour they are told of.
  final int weekday, monthDay, minutes;

  /// The supplication the reader wrote for them.
  final String? words;

  /// The day they were added, and the last day they were reached or prayed for.
  final DateTime since;
  final DateTime? last;
  final Reach? reach;

  /// The friends of one who has died, as the reader wrote them.
  final String? friends;

  /// Whether the reader is told each month of giving charity for them.
  final bool charity;

  /// «خالي أحمد», and a parent by the bond alone.
  String get title => switch (section) {
        SirajSection.unseen => name,
        _ => _called(bond.mine),
      };

  /// «خالك أحمد».
  String get yours => _called(bond.yours);

  /// «خالك أحمد» after another noun, as in «غصن خالك أحمد».
  String get ofYours => _called(switch (bond) {
        Bond.father => 'أبيك',
        Bond.brother => 'أخيك',
        _ => bond.yours,
      });

  /// «خالك أحمد» as the one who is reached, as in «هل وصلت أباك؟».
  String get reachedYours => _called(switch (bond) {
        Bond.father => 'أباك',
        Bond.brother => 'أخاك',
        _ => bond.yours,
      });

  /// «لخالك أحمد», and «لـ خالد» where there is only a name.
  String get forYours => switch (this) {
        Dear(parents: true) => 'لوالديك',
        Dear(section: SirajSection.unseen) => 'لـ $name',
        _ => bond.yours.isEmpty ? 'لـ $name' : 'ل$ofYours',
      };

  String _called(String bond) => name.isEmpty ? bond : bond.isEmpty ? name : '$bond $name';

  bool get parents => section == SirajSection.unseen && wish == Wish.parents;

  /// «دعوت له», as the one it is for requires.
  String get prayed => switch (this) {
        Dear(parents: true) => 'دعوت لهما',
        Dear(section: SirajSection.unseen) => 'دعوت',
        _ => bond.female ? 'دعوت لها' : 'دعوت له',
      };

  /// The number as the telephone takes it, empty where none was written.
  String get dialled => [
        for (final rune in (phone ?? '').runes)
          if ('٠١٢٣٤٥٦٧٨٩'.runes.toList().indexOf(rune) case final digit when digit >= 0) '$digit'
          else if ('0123456789+'.runes.contains(rune)) String.fromCharCode(rune),
      ].join();

  String get mercy => bond.female ? 'رحمها الله' : 'رحمه الله';

  /// Nobody is asked for a name where the bond or the kind says enough.
  bool get named => name.isNotEmpty || parents || (bond.mine.isNotEmpty && section != SirajSection.unseen);

  Dear copyWith({
    String? name,
    Bond? bond,
    Wish? wish,
    String? Function()? phone,
    Every? every,
    int? weekday,
    int? monthDay,
    int? minutes,
    String? Function()? words,
    DateTime? Function()? last,
    Reach? Function()? reach,
    String? Function()? friends,
    bool? charity,
  }) =>
      Dear(
        slot: slot,
        section: section,
        since: since,
        name: name ?? this.name,
        bond: bond ?? this.bond,
        wish: wish ?? this.wish,
        phone: phone == null ? this.phone : phone(),
        every: every ?? this.every,
        weekday: weekday ?? this.weekday,
        monthDay: monthDay ?? this.monthDay,
        minutes: minutes ?? this.minutes,
        words: words == null ? this.words : words(),
        last: last == null ? this.last : last(),
        reach: reach == null ? this.reach : reach(),
        friends: friends == null ? this.friends : friends(),
        charity: charity ?? this.charity,
      );

  Map<String, Object?> toJson() => {
        'slot': slot,
        'section': section.name,
        'name': name,
        'bond': bond.name,
        'wish': wish.name,
        'phone': ?phone,
        'every': every.name,
        'weekday': weekday,
        'monthDay': monthDay,
        'minutes': minutes,
        'words': ?words,
        'since': _day(since),
        'last': ?_dayOrNull(last),
        'reach': ?reach?.name,
        'friends': ?friends,
        'charity': charity,
      };

  /// Null for what cannot be read.
  static Dear? fromJson(Object? row) {
    if (row is! Map) return null;
    T? named<T extends Enum>(List<T> values, String key) => values.asNameMap()[row[key]];
    String? text(String key) => row[key] is String ? row[key] as String : null;
    final slot = row['slot'], section = named(SirajSection.values, 'section'), every = named(Every.values, 'every');
    final since = DateTime.tryParse(text('since') ?? '');
    if (slot is! int || section == null || every == null || since == null) return null;
    final weekday = row['weekday'], monthDay = row['monthDay'], minutes = row['minutes'];
    return Dear(
      slot: slot,
      section: section,
      name: text('name') ?? '',
      bond: named(Bond.values, 'bond') ?? Bond.otherMan,
      wish: named(Wish.values, 'wish') ?? Wish.any,
      phone: text('phone'),
      every: every,
      weekday: weekday is int && weekday >= 1 && weekday <= 7 ? weekday : DateTime.friday,
      monthDay: monthDay is int && monthDay >= 1 && monthDay <= 31 ? monthDay : 1,
      minutes: minutes is int && minutes >= 0 && minutes < 1440 ? minutes : 17 * 60,
      words: text('words'),
      since: since,
      last: DateTime.tryParse(text('last') ?? ''),
      reach: named(Reach.values, 'reach'),
      friends: text('friends'),
      charity: row['charity'] == true,
    );
  }
}

String _day(DateTime date) => date.toIso8601String().substring(0, 10);
String? _dayOrNull(DateTime? date) => date == null ? null : _day(date);

const _dearKey = 'siraj_v1', _hourKey = 'siraj_tree_minutes', _askKey = 'siraj_tree_reminds', _laterKey = 'siraj_later';

/// Everyone in the three sections, and whether the tree calls to its own.
class Siraj {
  const Siraj({this.people = const [], this.treeReminds = true, this.later = const {}});
  final List<Dear> people;

  /// When to ask once more about someone, by their place.
  final Map<int, DateTime> later;
  final bool treeReminds;

  List<Dear> of(SirajSection section) => [for (final dear in people) if (dear.section == section) dear];

  /// What a page shows at once, and the phone has room to tell of.
  static const most = {SirajSection.tree: 12, SirajSection.unseen: 12, SirajSection.departed: 9};

  bool isFull(SirajSection section) => of(section).length >= most[section]!;

  /// The first place that nobody has.
  int get freeSlot {
    final taken = {for (final dear in people) dear.slot};
    var slot = 0;
    while (taken.contains(slot)) {
      slot++;
    }
    return slot;
  }

  Siraj copyWith({List<Dear>? people, bool? treeReminds, Map<int, DateTime>? later}) => Siraj(
      later: later ?? this.later,
      people: people ?? this.people,
      treeReminds: treeReminds ?? this.treeReminds);

  /// Adds [dear], or puts it in the place of the one it was.
  Siraj withDear(Dear dear) {
    final before = people.where((other) => other.slot == dear.slot).firstOrNull;
    return copyWith(
      // Who was just reached or prayed for is not asked about again.
      later: before?.last == dear.last ? null : _laterBut(dear.slot),
      people: [
        for (final other in people) other.slot == dear.slot ? dear : other,
        if (before == null) dear,
      ],
    );
  }

  Siraj without(int slot) => copyWith(
      later: _laterBut(slot), people: [for (final dear in people) if (dear.slot != slot) dear]);

  Map<int, DateTime> _laterBut(int slot) =>
      {for (final MapEntry(:key, :value) in later.entries) if (key != slot) key: value};

  static Siraj read(SharedPreferences prefs) {
    var rows = const <Object?>[];
    try {
      if (jsonDecode(prefs.getString(_dearKey) ?? '[]') case final List<Object?> saved) rows = saved;
    } on FormatException {
      // What cannot be read is left out.
    }
    final later = <int, DateTime>{};
    try {
      if (jsonDecode(prefs.getString(_laterKey) ?? '{}') case final Map<String, Object?> saved) {
        for (final MapEntry(:key, :value) in saved.entries) {
          if ((int.tryParse(key), DateTime.tryParse('$value')) case (final slot?, final time?)) later[slot] = time;
        }
      }
    } on FormatException {
      // As above.
    }
    // The tree had one hour for all of them, until each had a time of its own.
    final shared = prefs.getInt(_hourKey);
    final seen = <int>{};
    return Siraj(
      people: [
        for (final row in rows)
          if (Dear.fromJson(row) case final dear? when seen.add(dear.slot))
            shared == null || dear.section != SirajSection.tree ? dear : spread(dear, minutes: shared % 1440),
      ],
      treeReminds: prefs.getBool(_askKey) ?? true,
      later: later,
    );
  }

  Future<void> write(SharedPreferences prefs) async {
    await prefs.setString(_dearKey, jsonEncode([for (final dear in people) dear.toJson()]));
    await prefs.remove(_hourKey);
    await prefs.setBool(_askKey, treeReminds);
    await prefs.setString(_laterKey, jsonEncode(
        {for (final MapEntry(:key, :value) in later.entries) '$key': value.toIso8601String()}));
  }
}

/// [dear] on a day that few others of the tree have, so that they are not all
/// told of at once.
Dear spread(Dear dear, {int? minutes}) => dear.copyWith(
    weekday: (DateTime.friday - 1 + dear.slot) % 7 + 1, monthDay: dear.slot * 5 % 28 + 1, minutes: minutes);

/// Whether [day] is one that the reader chose for a relative.
bool isDayOf(Dear dear, DateTime day) => switch (dear.every) {
      Every.day => true,
      Every.week => day.weekday == dear.weekday,
      // The last day, where the month is shorter.
      Every.month => day.day == dear.monthDay ||
          (day.day < dear.monthDay && DateTime(day.year, day.month, day.day + 1).day == 1),
      _ => false,
    };

/// When to ask once more: in an hour, and in the morning where that is late.
DateTime laterThan(DateTime now) {
  final hour = DateTime(now.year, now.month, now.day, now.hour + 1, now.minute);
  if (hour.hour >= 6 && hour.hour < 23) return hour;
  return DateTime(now.year, now.month, now.day + (now.hour < 6 ? 0 : 1), 10);
}

/// The whole days from [from] to [to], whatever the hour of either.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// How a branch of the tree looks. None of them withers for good.
enum Leaves { waiting, soon, green }

Leaves leavesOf(Dear dear, DateTime now) {
  final last = dear.last;
  if (last == null) return Leaves.waiting;
  final gone = daysBetween(last, now);
  if (gone >= dear.every.days) return Leaves.waiting;
  // The last quarter of its time; a day alone has none.
  return dear.every.days >= 7 && gone >= dear.every.days * .75 ? Leaves.soon : Leaves.green;
}

/// Whether the lamp of one who has died is lit: they were prayed for in the
/// time the reader chose. It says nothing of them.
bool lampIsLit(Dear dear, DateTime now) =>
    dear.last != null && daysBetween(dear.last!, now) < dear.every.days;

/// The relative that the tree calls to on [day]: one of those who have waited
/// for their time, first whoever that day was chosen for. The others take
/// turns, and are left for another day once someone was reached.
Dear? kinOfDay(List<Dear> tree, DateTime day) {
  final all = [
    for (final dear in tree)
      if (dear.every != Every.feasts && leavesOf(dear, day) == Leaves.waiting) dear,
  ]..sort((a, b) => a.slot.compareTo(b.slot));
  final chosen = [for (final dear in all) if (isDayOf(dear, day)) dear];
  if (chosen.isEmpty && tree.any((dear) => dear.last != null && daysBetween(dear.last!, day) == 0)) return null;
  final waiting = chosen.isEmpty ? all : chosen;
  return waiting.isEmpty ? null : waiting[daysBetween(DateTime(2027), day).abs() % waiting.length];
}

/// «أمس», «قبل أسبوع», «قبل 3 أشهر».
String agoWords(int days) => switch (days) {
      <= 0 => 'اليوم',
      1 => 'أمس',
      < 7 => 'قبل ${daysCount(days, two: 'يومين')}',
      < 30 => 'قبل ${arabicCount(days ~/ 7, one: 'أسبوع', two: 'أسبوعين', few: 'أسابيع', many: 'أسبوعًا')}',
      < 360 => 'قبل ${arabicCount(days ~/ 30, one: 'شهر', two: 'شهرين', few: 'أشهر', many: 'شهرًا')}',
      _ => 'قبل أكثر من سنة',
    };

/// How long it is since a relative was reached, and that it takes little.
String kinLine(Dear dear, DateTime now) {
  final last = dear.last;
  if (last == null) return 'الغصن ينتظرك، ابدأ بسلام';
  final gone = daysBetween(last, now);
  return switch (gone) {
    0 => dear.bond.female ? 'وصلتها اليوم' : 'وصلته اليوم',
    >= 7 && < 14 => 'مضى أسبوع على آخر صلة. دقيقتان تكفيان',
    >= 30 && < 60 => 'مضى شهر على آخر صلة. دقيقتان تكفيان',
    _ => 'آخر صلة ${agoWords(gone)}. دقيقتان تكفيان',
  };
}
