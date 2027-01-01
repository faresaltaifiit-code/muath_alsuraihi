import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/features/siraj/data/dear.dart';
import 'package:muath_alsuraihi/features/siraj/data/dear_words.dart';
import 'package:muath_alsuraihi/features/siraj/data/siraj_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2027, 1, 2, 16, 30);
DateTime _ago(int days) => DateTime(2027, 1, 2 - days);

Dear _dear(int slot, SirajSection section, {String name = 'أحمد', Bond bond = Bond.maternalUncle,
        Every every = Every.month, Wish wish = Wish.any, int? last, int since = 60, int minutes = 17 * 60,
        int weekday = 6, String? words, bool charity = false}) =>
    Dear(slot: slot, section: section, name: name, bond: bond, every: every, wish: wish, minutes: minutes,
        weekday: weekday, words: words, charity: charity, since: _ago(since), last: last == null ? null : _ago(last));

void main() {
  const tree = SirajSection.tree, unseen = SirajSection.unseen, departed = SirajSection.departed;
  const calendar = HijriCalendar();

  test('a branch is green, then near, then waits, and never dies', () {
    Leaves of(int? last, Every every) => leavesOf(_dear(0, tree, last: last, every: every), _now);
    expect(of(null, Every.month), Leaves.waiting);
    expect(of(0, Every.month), Leaves.green);
    expect(of(22, Every.month), Leaves.green);
    expect(of(23, Every.month), Leaves.soon);
    expect(of(30, Every.month), Leaves.waiting);
    expect(of(900, Every.month), Leaves.waiting);
    expect(of(0, Every.day), Leaves.green);
    expect(of(1, Every.day), Leaves.waiting);
    expect(of(5, Every.week), Leaves.green);
    expect(of(6, Every.week), Leaves.soon);
  });

  test('one relative a day, in turns, and none once someone was reached', () {
    final kin = [for (var slot = 0; slot < 3; slot++) _dear(slot, tree, last: slot == 2 ? 40 : null)];
    final days = [for (var day = 0; day < 6; day++) kinOfDay(kin, _now.add(Duration(days: day)))!.slot];
    expect(days.take(3).toSet(), {0, 1, 2});
    expect(days.skip(3), days.take(3));
    expect(kinOfDay([...kin, _dear(3, tree, last: 0)], _now), isNull);
    expect(kinOfDay([_dear(0, tree, last: 3)], _now), isNull);
    expect(kinOfDay([_dear(0, tree, every: Every.feasts)], _now), isNull);
  });

  test('names are said as Arabic says them', () {
    final father = _dear(0, tree, name: '', bond: Bond.father), brother = _dear(1, tree, name: 'فهد', bond: Bond.brother);
    expect([father.title, father.yours, father.ofYours], ['أبي', 'أبوك', 'أبيك']);
    expect([brother.title, brother.yours, brother.ofYours], ['أخي فهد', 'أخوك فهد', 'أخيك فهد']);
    expect(_dear(2, departed, bond: Bond.grandmother).mercy, 'رحمها الله');
    expect(_dear(2, departed, bond: Bond.grandmother).prayed, 'دعوت لها');
    expect(_dear(2, unseen, name: '').named, isFalse);
    expect(_dear(2, unseen, name: '', wish: Wish.parents).named, isTrue);
  });

  test('all is written and read back, and what is broken is left out', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final siraj = Siraj(treeMinutes: 1000, treeReminds: false, people: [
      _dear(0, tree, last: 3).copyWith(phone: () => '0500000000', reach: () => Reach.gift),
      _dear(1, unseen, wish: Wish.ill, words: 'اللهم اشفه'),
      _dear(4, departed, charity: true).copyWith(friends: () => 'ناصر'),
    ]);
    await siraj.write(prefs);
    final read = Siraj.read(prefs);
    expect([for (final dear in read.people) dear.toJson()], [for (final dear in siraj.people) dear.toJson()]);
    expect((read.treeMinutes, read.treeReminds, read.freeSlot), (1000, false, 2));

    await prefs.setString('siraj_v1', '[{"slot":1},7,{"slot":2,"section":"tree","every":"week","since":"2027-01-01","minutes":9999}]');
    expect(Siraj.read(prefs).people.single.minutes, 17 * 60);
    await prefs.setString('siraj_v1', 'broken');
    expect(Siraj.read(prefs).people, isEmpty);
  });

  test('every reminder is ahead, has its own number, and carries the words', () {
    final siraj = Siraj(people: [
      _dear(0, tree),
      _dear(1, tree, name: 'سارة', bond: Bond.sister, every: Every.feasts),
      _dear(2, unseen, name: 'والداي', wish: Wish.parents, every: Every.day, minutes: 9 * 60),
      _dear(3, unseen, name: 'خالد', wish: Wish.ill, every: Every.otherDay),
      _dear(4, unseen, name: 'سعد', every: Every.week, weekday: 6, minutes: 9 * 60, words: 'اللهم وفقه'),
      _dear(5, departed, every: Every.month, charity: true),
    ]);
    final all = sirajCandidates(siraj, calendar, _now);
    expect(all.every((item) => item.time.isAfter(_now)), isTrue);
    expect({for (final item in all) item.id}.length, all.length);
    expect(all.every((item) => item.id >= 48000 && item.id < 49000), isTrue);
    Iterable<DateTime> of(int slot) => [for (final item in all) if (item.id >= 48000 + slot * 5 && item.id < 48004 + slot * 5) item.time];
    expect(of(2), [DateTime(2027, 1, 3, 9)]);
    expect(of(3), [DateTime(2027, 1, 2, 17), DateTime(2027, 1, 4, 17), DateTime(2027, 1, 6, 17)]);
    // Its own day, but its hour has passed.
    expect(of(4), [DateTime(2027, 1, 9, 9)]);
    expect(all.singleWhere((item) => item.id == 48020).body, 'اللهم وفقه');
    expect(all.singleWhere((item) => item.id == 48010).body, contains('كَمَا'));
    expect(all.where((item) => item.id == 48029), hasLength(1));
    expect(all.where((item) => item.id >= 48900 && item.id < 48950), hasLength(7));
    expect(all.singleWhere((item) => item.id == 48950).body, 'أختك سارة. دقيقتان تكفيان');
    expect({for (final item in all) item.payload}, {'open_rahm', 'open_ghayb', 'open_qandil'});

    expect(sirajCandidates(siraj.copyWith(treeReminds: false), calendar, _now)
        .where((item) => item.id >= 48900), isEmpty);
    expect(sirajCandidates(const Siraj(), calendar, _now), isEmpty);
  });

  test('where the room is small, everyone is told of once before anyone twice', () {
    final siraj = Siraj(people: [
      for (var slot = 0; slot < 6; slot++) _dear(slot, unseen, every: Every.otherDay),
      _dear(9, tree),
    ]);
    final all = sirajCandidates(siraj, calendar, _now), near = nearestOfSiraj(all, 7);
    expect({for (final item in near) item.id >= 48900 ? -1 : (item.id - 48000) ~/ 5}, {0, 1, 2, 3, 4, 5, -1});
    expect(nearestOfSiraj(all, 500), hasLength(all.length));
  });

  test('the two supplications of the Quran are as the Mushaf has them', () {
    final lines = File('assets/data/quran-uthmani.txt').readAsLinesSync();
    for (final (start, dear) in [
      ('17|24|', _dear(0, unseen, wish: Wish.parents)), ('14|41|', _dear(0, unseen)),
    ]) {
      final ayah = lines.singleWhere((line) => line.startsWith(start)).substring(start.length);
      final words = proposedWords(dear).first.text.replaceAll(RegExp('[﴿﴾«»]'), '').trim();
      expect(ayah, contains(words));
    }
  });
}
