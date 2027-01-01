import 'dear.dart';

/// A supplication and where it is from.
typedef SirajWords = ({String text, String source});

/// The supplications proposed for [dear]; the first is the one in its
/// reminder, unless the reader wrote another.
List<SirajWords> proposedWords(Dear dear) => switch (dear) {
      Dear(section: SirajSection.departed) => [_gone(dear.bond.female)],
      Dear(wish: Wish.parents) => const [
          (text: 'رَّبِّ ٱرْحَمْهُمَا كَمَا رَبَّيَانِى صَغِيرًا', source: 'سورة الإسراء 24'),
        ],
      Dear(wish: Wish.ill) => const [
          (
            text: 'اللَّهُمَّ رَبَّ النَّاسِ، أَذْهِبِ الْبَاسَ، وَاشْفِ أَنْتَ الشَّافِي، لَا شِفَاءَ إِلَّا شِفَاؤُكَ، شِفَاءً لَا يُغَادِرُ سَقَمًا',
            source: 'صحيح البخاري 5743',
          ),
          (
            text: 'أَسْأَلُ اللَّهَ الْعَظِيمَ رَبَّ الْعَرْشِ الْعَظِيمِ أَنْ يَشْفِيَكَ',
            source: 'سنن أبي داود 3106 · يُقال عند زيارته 7 مرات',
          ),
        ],
      _ => const [
          (text: 'رَبَّنَا ٱغْفِرْ لِى وَلِوَٰلِدَىَّ وَلِلْمُؤْمِنِينَ يَوْمَ يَقُومُ ٱلْحِسَابُ', source: 'سورة إبراهيم 41'),
        ],
    };

SirajWords _gone(bool female) => (
      text: female
          ? 'اللَّهُمَّ اغْفِرْ لَهَا وَارْحَمْهَا، وَعَافِهَا وَاعْفُ عَنْهَا، وَأَكْرِمْ نُزُلَهَا، وَوَسِّعْ مُدْخَلَهَا'
          : 'اللَّهُمَّ اغْفِرْ لَهُ وَارْحَمْهُ، وَعَافِهِ وَاعْفُ عَنْهُ، وَأَكْرِمْ نُزُلَهُ، وَوَسِّعْ مُدْخَلَهُ',
      source: 'من دعاء النبي ﷺ على جنازة · صحيح مسلم 963',
    );

/// What the reminder of [dear] says.
String reminderWords(Dear dear) => dear.words ?? proposedWords(dear).first.text;
