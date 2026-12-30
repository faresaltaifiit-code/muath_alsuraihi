import '../../azkar/azkar_screen.dart' show dhikrItems, dailyDhikrOrder;

/// A supplication, when it is said, and where it is narrated.
typedef RamadanDua = ({String when, String text, String source});

enum RamadanDuas {
  qunut('القنوت', 'دعاء القنوت'),
  iftar('الإفطار', 'عند الإفطار'),
  qadr('ليلة القدر', 'ليلة القدر'),
  general('جامعة', 'أدعية جامعة');

  const RamadanDuas(this.tab, this.title);
  final String tab, title;

  List<RamadanDua> get duas => switch (this) {
        qunut => _qunut,
        iftar => _iftar,
        qadr => [_of('dua_pardon', 'أكثر منه في ليالي العشر')],
        // The same words as «أدعية السنة» of the adhkar, never a second copy.
        general => [
            for (final id in dailyDhikrOrder['أدعية السنة']!)
              if (id.startsWith('dua_') || id == 'guidance')
                if (id != 'dua_pardon') _of(id, 'من جوامع الدعاء'),
          ],
      };
}

RamadanDua _of(String id, String when) {
  final item = dhikrItems.firstWhere((item) => item.id == id);
  return (when: when, text: item.text, source: item.source);
}

const _qunut = <RamadanDua>[
  (
    when: 'في قنوت الوتر',
    text: 'اللَّهُمَّ اهْدِنِي فِيمَنْ هَدَيْتَ، وَعَافِنِي فِيمَنْ عَافَيْتَ، وَتَوَلَّنِي فِيمَنْ تَوَلَّيْتَ، '
        'وَبَارِكْ لِي فِيمَا أَعْطَيْتَ، وَقِنِي شَرَّ مَا قَضَيْتَ، فَإِنَّكَ تَقْضِي وَلَا يُقْضَى عَلَيْكَ، '
        'وَإِنَّهُ لَا يَذِلُّ مَنْ وَالَيْتَ، تَبَارَكْتَ رَبَّنَا وَتَعَالَيْتَ',
    source: 'سنن أبي داود ١٤٢٥ · سنن الترمذي ٤٦٤',
  ),
  (
    when: 'في آخر الوتر',
    text: 'اللَّهُمَّ إِنِّي أَعُوذُ بِرِضَاكَ مِنْ سَخَطِكَ، وَبِمُعَافَاتِكَ مِنْ عُقُوبَتِكَ، '
        'وَأَعُوذُ بِكَ مِنْكَ، لَا أُحْصِي ثَنَاءً عَلَيْكَ، أَنْتَ كَمَا أَثْنَيْتَ عَلَى نَفْسِكَ',
    source: 'سنن أبي داود ١٤٢٧',
  ),
  (
    when: 'بعد السلام من الوتر، ثلاث مرات',
    text: 'سُبْحَانَ الْمَلِكِ الْقُدُّوسِ',
    source: 'سنن أبي داود ١٤٣٠ · سنن النسائي ١٦٩٩',
  ),
];

const _iftar = <RamadanDua>[
  (
    when: 'إذا أفطرت',
    text: 'ذَهَبَ الظَّمَأُ، وَابْتَلَّتِ الْعُرُوقُ، وَثَبَتَ الْأَجْرُ إِنْ شَاءَ اللَّهُ',
    source: 'سنن أبي داود ٢٣٥٧',
  ),
];
