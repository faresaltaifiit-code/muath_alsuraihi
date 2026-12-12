import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/prayer_notifications_service.dart';

class Dhikr {
  const Dhikr(this.id, this.text, this.source, this.categories, {this.repetitions});
  final String id, text, source;
  final List<String> categories;
  final int? repetitions;
}

// Short primary texts, with source references; no third-party compilation is bundled.
const dhikrItems = <Dhikr>[
  Dhikr('protection', 'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 'سنن أبي داود ٥٠٨٨', ['الصباح'], repetitions: 3),
  Dhikr('protection_evening', 'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 'سنن أبي داود ٥٠٨٨', ['المساء'], repetitions: 3),
  Dhikr('sleep', 'بِاسْمِكَ أَمُوتُ وَأَحْيَا', 'صحيح البخاري ٦٣١٢', ['النوم']),
  Dhikr('wake', 'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَمَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ', 'صحيح البخاري ٦٣١٢', ['الاستيقاظ']),
  Dhikr('istighfar', 'أَسْتَغْفِرُ اللَّهَ', 'صحيح مسلم ٥٩١', ['بعد الصلاة'], repetitions: 3),
  Dhikr('guidance', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى', 'صحيح مسلم ٢٧٢١', ['أدعية السنة']),
  Dhikr('praise_daily', 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 'صحيح مسلم ٢٦٩٢', ['الصباح'], repetitions: 100),
  Dhikr('praise_evening', 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 'صحيح مسلم ٢٦٩٢', ['المساء'], repetitions: 100),
  Dhikr('prayer_tasbih', 'سُبْحَانَ اللَّهِ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('prayer_hamd', 'الْحَمْدُ لِلَّهِ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('prayer_takbir', 'اللَّهُ أَكْبَرُ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('sleep_tasbih', 'سُبْحَانَ اللَّهِ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 33),
  Dhikr('sleep_hamd', 'الْحَمْدُ لِلَّهِ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 33),
  Dhikr('sleep_takbir', 'اللَّهُ أَكْبَرُ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 34),
  Dhikr('prayer_salam', 'اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ', 'صحيح مسلم ٥٩١', ['بعد الصلاة']),
  Dhikr('prayer_tahlil', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة']),
  Dhikr('morning_alive', 'اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ', 'سنن أبي داود ٥٠٦٨', ['الصباح']),
  Dhikr('evening_alive', 'اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ', 'سنن أبي داود ٥٠٦٨', ['المساء']),
  Dhikr('morning_creation_praise', 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ', 'صحيح مسلم ٢٧٢٦', ['الصباح'], repetitions: 3),
  Dhikr('morning_knowledge_refuge', 'اللَّهُمَّ فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا أَنْتَ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَشَرِّ الشَّيْطَانِ وَشِرْكِهِ', 'سنن أبي داود ٥٠٦٧', ['الصباح']),
  Dhikr('evening_knowledge_refuge', 'اللَّهُمَّ فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا أَنْتَ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَشَرِّ الشَّيْطَانِ وَشِرْكِهِ', 'سنن أبي داود ٥٠٦٧', ['المساء']),
  Dhikr('morning_wellbeing', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي', 'سنن أبي داود ٥٠٧٤', ['الصباح']),
  Dhikr('evening_wellbeing', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي', 'سنن أبي داود ٥٠٧٤', ['المساء']),
  Dhikr('evening_refuge', 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ', 'صحيح مسلم ٢٧٠٩', ['المساء']),
  Dhikr('morning_master_forgiveness', 'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَٰهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي، فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ', 'صحيح البخاري ٦٣٠٦', ['الصباح']),
  Dhikr('evening_master_forgiveness', 'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَٰهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي، فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ', 'صحيح البخاري ٦٣٠٦', ['المساء']),
  Dhikr('sleep_punishment', 'اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ', 'سنن الترمذي ٣٣٩٨', ['النوم']),
  Dhikr('sleep_side', 'بِاسْمِكَ رَبِّ وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، إِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ', 'صحيح البخاري ٦٣٢٠', ['النوم']),
  Dhikr('night_waking', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، الْحَمْدُ لِلَّهِ، وَسُبْحَانَ اللَّهِ، وَلَا إِلَٰهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', 'صحيح البخاري ١١٥٤ · عند الاستيقاظ ليلًا', ['الاستيقاظ']),
  Dhikr('wake_wellness', 'الْحَمْدُ لِلَّهِ الَّذِي عَافَانِي فِي جَسَدِي، وَرَدَّ عَلَيَّ رُوحِي، وَأَذِنَ لِي بِذِكْرِهِ', 'سنن الترمذي ٣٤٠١ · صححه الألباني', ['الاستيقاظ']),
  Dhikr('prayer_grant', 'اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ', 'صحيح البخاري ٨٤٤', ['بعد الصلاة']),
  Dhikr('dua_heart', 'اللَّهُمَّ مُصَرِّفَ الْقُلُوبِ صَرِّفْ قُلُوبَنَا عَلَى طَاعَتِكَ', 'صحيح مسلم ٢٦٥٤', ['أدعية السنة']),
  Dhikr('dua_mercy', 'اللَّهُمَّ اغْفِرْ لِي، وَارْحَمْنِي، وَاهْدِنِي، وَعَافِنِي، وَارْزُقْنِي', 'صحيح مسلم ٢٦٩٧', ['أدعية السنة']),
  Dhikr('dua_anxiety', 'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ، وَالْعَجْزِ وَالْكَسَلِ، وَالْجُبْنِ وَالْبُخْلِ، وَضَلَعِ الدَّيْنِ وَغَلَبَةِ الرِّجَالِ', 'صحيح البخاري ٦٣٦٩', ['أدعية السنة']),
  Dhikr('dua_forgive', 'اللَّهُمَّ إِنِّي ظَلَمْتُ نَفْسِي ظُلْمًا كَثِيرًا، وَلَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ، فَاغْفِرْ لِي مَغْفِرَةً مِنْ عِنْدِكَ، وَارْحَمْنِي، إِنَّكَ أَنْتَ الْغَفُورُ الرَّحِيمُ', 'صحيح البخاري ٨٣٤', ['أدعية السنة']),
  Dhikr('dua_good', 'اللَّهُمَّ رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً، وَفِي الْآخِرَةِ حَسَنَةً، وَقِنَا عَذَابَ النَّارِ', 'صحيح البخاري ٦٣٨٩', ['أدعية السنة']),
  Dhikr('dua_steadfast', 'اللَّهُمَّ اهْدِنِي وَسَدِّدْنِي', 'صحيح مسلم ٢٧٢٥', ['أدعية السنة']),
  Dhikr('dua_purify', 'اللَّهُمَّ آتِ نَفْسِي تَقْوَاهَا، وَزَكِّهَا أَنْتَ خَيْرُ مَنْ زَكَّاهَا، أَنْتَ وَلِيُّهَا وَمَوْلَاهَا', 'صحيح مسلم ٢٧٢٢', ['أدعية السنة']),
  Dhikr('dua_pardon', 'اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي', 'سنن ابن ماجه ٣٨٥٠', ['أدعية السنة']),
  Dhikr('dua_reform', 'اللَّهُمَّ أَصْلِحْ لِي دِينِي الَّذِي هُوَ عِصْمَةُ أَمْرِي، وَأَصْلِحْ لِي دُنْيَايَ الَّتِي فِيهَا مَعَاشِي، وَأَصْلِحْ لِي آخِرَتِي الَّتِي فِيهَا مَعَادِي، وَاجْعَلِ الْحَيَاةَ زِيَادَةً لِي فِي كُلِّ خَيْرٍ، وَاجْعَلِ الْمَوْتَ رَاحَةً لِي مِنْ كُلِّ شَرٍّ', 'صحيح مسلم ٢٧٢٠', ['أدعية السنة']),
];

String normalizeDhikrSearch(String value) => value.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '').replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى', 'ي').toLowerCase();

const quranPrayerReferences = <String, String>{
  '2|127': 'البقرة: ١٢٧', '2|128': 'البقرة: ١٢٨', '2|201': 'البقرة: ٢٠١',
  '2|286': 'البقرة: ٢٨٦', '3|8': 'آل عمران: ٨', '3|9': 'آل عمران: ٩',
  '3|16': 'آل عمران: ١٦', '3|147': 'آل عمران: ١٤٧', '3|193': 'آل عمران: ١٩٣',
  '5|114': 'المائدة: ١١٤', '7|23': 'الأعراف: ٢٣', '14|40': 'إبراهيم: ٤٠',
  '14|41': 'إبراهيم: ٤١', '17|80': 'الإسراء: ٨٠', '20|114': 'طه: ١١٤',
  '23|118': 'المؤمنون: ١١٨', '25|74': 'الفرقان: ٧٤', '26|83': 'الشعراء: ٨٣',
  '40|7': 'غافر: ٧', '66|8': 'التحريم: ٨',
};

/// Reads complete surahs verbatim from the bundled Tanzil text.
List<Dhikr> dailyQuranAdhkar(String quran) {
  const names = {112: 'الإخلاص', 113: 'الفلق', 114: 'الناس'};
  const lengths = {112: 4, 113: 5, 114: 6};
  final verses = <int, Map<int, String>>{};
  for (final line in const LineSplitter().convert(quran)) {
    final parts = line.split('|');
    if (parts.length != 3) continue;
    final surah = int.tryParse(parts[0]), ayah = int.tryParse(parts[1]);
    if (surah == null || ayah == null || !names.containsKey(surah)) continue;
    verses.putIfAbsent(surah, () => {})[ayah] = parts[2];
  }
  final result = <Dhikr>[];
  for (final entry in names.entries) {
    final rows = verses[entry.key];
    final length = lengths[entry.key]!;
    if (rows == null || rows.length != length || List.generate(length, (i) => i + 1).any((i) => !rows.containsKey(i))) continue;
    final text = List.generate(length, (i) => rows[i + 1]!).join('\n');
    for (final period in ['الصباح', 'المساء']) {
      final key = period == 'الصباح' ? 'morning' : 'evening';
      result.add(Dhikr('quran:$key:${entry.key}', text, 'سورة ${entry.value} · سنن أبي داود ٥٠٨٢ · نص تنزِيل (tanzil.net)', [period], repetitions: 3));
    }
  }
  return result;
}

class AzkarScreen extends StatefulWidget {
  const AzkarScreen({super.key});
  @override State<AzkarScreen> createState() => _AzkarScreenState();
}

class _AzkarScreenState extends State<AzkarScreen> {
  static const _categories = ['الكل', 'الصباح', 'المساء', 'النوم', 'الاستيقاظ', 'بعد الصلاة', 'أدعية القرآن', 'أدعية السنة', 'المفضلة'];
  SharedPreferences? _prefs;
  Set<String> _favorites = {};
  Map<String, int> _counts = {};
  List<Dhikr> _items = dhikrItems;
  String _category = 'الكل', _query = '';
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final favorites = prefs.getStringList('azkar_favorites_v1') ?? [];
    final quran = await rootBundle.loadString('assets/data/quran-uthmani.txt');
    final verses = <Dhikr>[];
    for (final line in const LineSplitter().convert(quran)) {
      final parts = line.split('|');
      if (parts.length != 3) continue;
      final key = '${parts[0]}|${parts[1]}';
      final reference = quranPrayerReferences[key];
      if (reference != null) verses.add(Dhikr('quran:$key', parts[2], '$reference · نص تنزِيل (tanzil.net)', const ['أدعية القرآن']));
    }
    Map<String, int> counts = {};
    try { final raw = jsonDecode(prefs.getString('azkar_counts_v1') ?? '{}') as Map; counts = raw.map((k,v) => MapEntry(k.toString(), (v as num).toInt())); } catch (_) { /* Ignore corrupt stored progress. */ }
    for (final item in dhikrItems) {
      if (!counts.containsKey(item.id)) {
        final previous = counts.entries.where((entry) => entry.key.startsWith('${item.id}:')).map((entry) => entry.value);
        if (previous.isNotEmpty) counts[item.id] = previous.reduce((a, b) => a > b ? a : b);
      }
    }
    if (mounted) setState(() { _prefs = prefs; _favorites = favorites.toSet(); _counts = counts; _items = [...dhikrItems, ...dailyQuranAdhkar(quran), ...verses]; });
  }
  Future<void> _favorite(Dhikr item) async {
    setState(() { if (!_favorites.add(item.id)) _favorites.remove(item.id); });
    await _prefs?.setStringList('azkar_favorites_v1', _favorites.toList());
  }
  Future<void> _advance(Dhikr item) async {
    final key = item.id;
    setState(() => _counts[key] = ((_counts[key] ?? 0) + 1).clamp(0, item.repetitions!));
    await _prefs?.setString('azkar_counts_v1', jsonEncode(_counts));
  }
  Future<void> _reminder(bool morning) async {
    final action = await showModalBottomSheet<String>(context: context, builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(title: const Text('تحديد وقت التذكير'), onTap: () => Navigator.pop(context, 'set')),
      ListTile(title: const Text('إيقاف التذكير'), onTap: () => Navigator.pop(context, 'cancel')),
    ])));
    if (!mounted || action == null) return;
    try {
      if (action == 'cancel') { await prayerNotificationsService.setDhikrReminder(morning: morning); }
      else {
        final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: morning ? 7 : 17, minute: 0));
        if (time == null) return;
        if (!await prayerNotificationsService.requestPermission()) throw StateError('فعّل الإشعارات من إعدادات الجهاز');
        await prayerNotificationsService.setDhikrReminder(morning: morning, hour: time.hour, minute: time.minute);
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث التذكير')));
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر ضبط التذكير؛ تحقق من الإذن ومساحة الإشعارات'))); }
  }
  @override Widget build(BuildContext context) {
    final query = normalizeDhikrSearch(_query);
    final items = _items.where((item) => (_category == 'الكل' || (_category == 'المفضلة' ? _favorites.contains(item.id) : item.categories.contains(_category))) && (normalizeDhikrSearch(item.text).contains(query) || normalizeDhikrSearch(item.source).contains(query))).toList();
    return Scaffold(appBar: AppBar(title: const Text('زاد المسلم'), actions: [PopupMenuButton<bool>(tooltip: 'التذكيرات', onSelected: _reminder, itemBuilder: (_) => const [PopupMenuItem(value: true, child: Text('تذكير الصباح')), PopupMenuItem(value: false, child: Text('تذكير المساء'))])]),
      body: _prefs == null ? const Center(child: CircularProgressIndicator()) : Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: TextField(onChanged: (v) => setState(() => _query = v.trim()), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث في الأذكار والأدعية'))),
        SizedBox(height: 50, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [for (final category in _categories) Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: Text(category), selected: _category == category, onSelected: (_) => setState(() => _category = category)))])),
        Expanded(child: items.isEmpty ? const Center(child: Text('لا توجد نتائج')) : ListView.builder(padding: const EdgeInsets.all(12), itemCount: items.length, itemBuilder: (context, i) {
          final item = items[i]; final count = _counts[item.id] ?? 0;
          return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(item.text, textAlign: TextAlign.right, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (item.id.startsWith('quran:'))
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => launchUrl(Uri.parse('https://tanzil.net/'), mode: LaunchMode.externalApplication), child: Text(item.source)))
            else Text(item.source, textAlign: TextAlign.right, style: Theme.of(context).textTheme.bodySmall),
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (item.repetitions != null) TextButton.icon(onPressed: () async { if (count < item.repetitions!) { await _advance(item); } else { setState(() => _counts[item.id] = 0); await _prefs?.setString('azkar_counts_v1', jsonEncode(_counts)); } }, icon: Icon(count < item.repetitions! ? Icons.touch_app_outlined : Icons.refresh), label: Text('$count / ${item.repetitions}')),
              IconButton(tooltip: 'المفضلة', onPressed: () => _favorite(item), icon: Icon(_favorites.contains(item.id) ? Icons.favorite : Icons.favorite_border)),
              IconButton(tooltip: 'نسخ', onPressed: () => Clipboard.setData(ClipboardData(text: item.text)), icon: const Icon(Icons.copy)),
              IconButton(tooltip: 'مشاركة', onPressed: () => Share.share('${item.text}\n${item.source}'), icon: const Icon(Icons.share_outlined)),
            ])
          ])));
        }))
      ]));
  }
}
