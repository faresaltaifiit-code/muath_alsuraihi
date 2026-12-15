import 'dart:convert';

import 'tasmee_quran.dart';

typedef WeakAyah = ({int surah, int ayah});

/// Ayahs whose most recent evidence in the saved sessions is a memorization
/// mistake. [entries] are the `tasmee_sessions_v1` records, newest first.
///
/// An ayah leaves the list once it is recited whole from memory without a
/// mistake. Sessions saved before Build 262 have no `clean` field, so they can
/// add an ayah but never clear one.
List<WeakAyah> weakAyahs(List<String> entries) {
  final seen = <WeakAyah>{};
  final weak = <WeakAyah>[];
  for (final entry in entries) {
    final session = jsonDecode(entry) as Map<String, dynamic>;
    final surah = session['surah'] as int;
    for (final error in session['errors'] as List) {
      final ref = (surah: surah, ayah: (error as Map)['ayah'] as int);
      if (seen.add(ref)) weak.add(ref);
    }
    for (final ayah in session['clean'] as List? ?? const []) {
      seen.add((surah: surah, ayah: ayah as int));
    }
  }
  return weak;
}

/// The date of the latest saved session of each surah.
Map<int, DateTime> lastSessions(List<String> entries) {
  final dates = <int, DateTime>{};
  for (final entry in entries) {
    final session = jsonDecode(entry) as Map<String, dynamic>;
    dates.putIfAbsent(
      session['surah'] as int,
      () => DateTime.parse(session['date'] as String).toLocal(),
    );
  }
  return dates;
}

extension TasmeeResult on TasmeeProgress {
  Set<({int ayah, int token})> get _mistaken => {
    for (final m in errors.values)
      if (!pronunciationLabels.containsKey(m.kind)) (ayah: m.ayah, token: m.token),
  };

  /// Share of the followed words without a memorization mistake, 0–100, or
  /// null when the engine followed nothing. Rounded down: 100 means no mistake.
  int? get score {
    final mistaken = _mistaken;
    final total = revealed.union(mistaken).length;
    return total == 0 ? null : (total - mistaken.length) * 100 ~/ total;
  }

  /// Ayahs followed to the last word without a memorization mistake.
  List<int> get cleanAyahs {
    final mistaken = {for (final m in _mistaken) m.ayah};
    return [
      for (var ayah = passage.fromAyah; ayah <= passage.toAyah; ayah++)
        if (!mistaken.contains(ayah) && _whole(ayah)) ayah,
    ];
  }

  bool _whole(int ayah) {
    final verse = quran.verse(passage.surah, ayah);
    return verse.verified &&
        (verse.mapping ?? List.generate(verse.tokens.length, (i) => i)).every(
          (token) => revealed.contains((ayah: ayah, token: token)),
        );
  }
}

String ayahCountLabel(int count) => switch (count) {
  1 => 'آية واحدة',
  2 => 'آيتان',
  _ when count % 100 >= 3 && count % 100 <= 10 => '$count آيات',
  _ => '$count آية',
};

String durationLabel(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
