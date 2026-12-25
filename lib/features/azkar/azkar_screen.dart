import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/prayer_notifications_service.dart';
import '../../core/services/prayer_times_service.dart';
import '../more/presentation/notification_settings_screen.dart';
import '../../core/constants/app_colors.dart';
import '../../widgets/app_design_widgets.dart';
import '../../widgets/app_share.dart';
import '../../widgets/text_size_choice.dart';
import '../../core/constants/adhkar_audio.dart';
import '../../data/models/surah_model.dart';
import 'adhkar_listen_card.dart';
import 'azkar_progress_store.dart';
import 'mulk_card.dart';
import 'sakinah_card.dart';
import '../../providers/player_provider.dart';
import '../../providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';

class Dhikr {
  const Dhikr(this.id, this.text, this.source, this.categories, {this.repetitions});
  final String id, text, source;
  final List<String> categories;
  final int? repetitions;

  Dhikr times(int count) => Dhikr(id, text, source, categories, repetitions: count);
}

/// After these two the last three surahs are read three times, and once after
/// the others.
const _thricePrayers = {PrayerName.fajr, PrayerName.maghrib};
const _thriceAdhkar = {'quran:prayer:112', 'quran:prayer:113', 'quran:prayer:114'};

// Short primary texts, with source references. The morning and evening sets and
// their wording follow the sheet of Dr. Mutlaq al-Jasir, as the owner decided.
const dhikrItems = <Dhikr>[
  Dhikr('protection', 'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 'سنن أبي داود ٥٠٨٨', ['الصباح'], repetitions: 3),
  Dhikr('protection_evening', 'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 'سنن أبي داود ٥٠٨٨', ['المساء'], repetitions: 3),
  Dhikr('sleep', 'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا', 'صحيح البخاري ٦٣٢٤', ['النوم']),
  Dhikr('wake', 'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَمَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ', 'صحيح البخاري ٦٣١٢', ['الاستيقاظ']),
  Dhikr('istighfar', 'أَسْتَغْفِرُ اللَّهَ', 'صحيح مسلم ٥٩١', ['بعد الصلاة'], repetitions: 3),
  Dhikr('guidance', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى', 'صحيح مسلم ٢٧٢١', ['أدعية السنة']),
  Dhikr('prayer_tasbih', 'سُبْحَانَ اللَّهِ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('prayer_hamd', 'الْحَمْدُ لِلَّهِ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('prayer_takbir', 'اللَّهُ أَكْبَرُ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة'], repetitions: 33),
  Dhikr('sleep_refuge', 'أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ', 'صحيح البخاري ٦١١٥', ['النوم']),
  Dhikr('sleep_tasbih', 'سُبْحَانَ اللَّهِ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 33),
  Dhikr('sleep_hamd', 'الْحَمْدُ لِلَّهِ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 33),
  Dhikr('sleep_takbir', 'اللَّهُ أَكْبَرُ', 'صحيح البخاري ٥٣٦١', ['النوم'], repetitions: 34),
  Dhikr('prayer_salam', 'اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ', 'صحيح مسلم ٥٩١', ['بعد الصلاة']),
  Dhikr('prayer_tahlil', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 'صحيح مسلم ٥٩٧', ['بعد الصلاة']),
  Dhikr('morning_alive', 'اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ', 'سنن أبي داود ٥٠٦٨', ['الصباح']),
  Dhikr('evening_alive', 'اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ', 'الأدب المفرد ١١٩٩', ['المساء']),
  Dhikr('morning_creation_praise', 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ', 'صحيح مسلم ٢٧٢٦', ['الصباح'], repetitions: 3),
  Dhikr('evening_creation_praise', 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ', 'صحيح مسلم ٢٧٢٦', ['المساء']),
  Dhikr('morning_knowledge_refuge', 'اللَّهُمَّ فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، لَا إِلَٰهَ إِلَّا أَنْتَ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَمِنْ شَرِّ الشَّيْطَانِ وَشِرْكِهِ، وَأَنْ أَقْتَرِفَ عَلَى نَفْسِي سُوءًا أَوْ أَجُرَّهُ إِلَى مُسْلِمٍ', 'سنن أبي داود ٥٠٦٧ · سنن الترمذي ٣٥٢٩', ['الصباح']),
  Dhikr('evening_knowledge_refuge', 'اللَّهُمَّ فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، لَا إِلَٰهَ إِلَّا أَنْتَ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَمِنْ شَرِّ الشَّيْطَانِ وَشِرْكِهِ، وَأَنْ أَقْتَرِفَ عَلَى نَفْسِي سُوءًا أَوْ أَجُرَّهُ إِلَى مُسْلِمٍ', 'سنن أبي داود ٥٠٦٧ · سنن الترمذي ٣٥٢٩', ['المساء']),
  Dhikr('morning_wellbeing', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي', 'سنن أبي داود ٥٠٧٤ · سنن ابن ماجه ٣٨٧١', ['الصباح']),
  Dhikr('evening_wellbeing', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي', 'سنن أبي داود ٥٠٧٤ · سنن ابن ماجه ٣٨٧١', ['المساء']),
  Dhikr('evening_refuge', 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ', 'صحيح مسلم ٢٧٠٩ · مسند أحمد ٧٨٩٨', ['المساء'], repetitions: 3),
  Dhikr('morning_master_forgiveness', 'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَٰهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي، فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ', 'صحيح البخاري ٦٣٠٦', ['الصباح']),
  Dhikr('evening_master_forgiveness', 'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَٰهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي، فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ', 'صحيح البخاري ٦٣٠٦', ['المساء']),
  Dhikr('morning_kingdom', 'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ', 'صحيح مسلم ٢٧٢٣', ['الصباح']),
  Dhikr('evening_kingdom', 'أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذِهِ اللَّيْلَةِ وَخَيْرَ مَا بَعْدَهَا، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذِهِ اللَّيْلَةِ وَشَرِّ مَا بَعْدَهَا، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ', 'صحيح مسلم ٢٧٢٣', ['المساء']),
  Dhikr('morning_witness', 'اللَّهُمَّ إِنِّي أَصْبَحْتُ أُشْهِدُكَ، وَأُشْهِدُ حَمَلَةَ عَرْشِكَ، وَمَلَائِكَتَكَ، وَجَمِيعَ خَلْقِكَ، أَنَّكَ أَنْتَ اللَّهُ لَا إِلَٰهَ إِلَّا أَنْتَ وَحْدَكَ لَا شَرِيكَ لَكَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ', 'سنن أبي داود ٥٠٧٨', ['الصباح'], repetitions: 4),
  Dhikr('evening_witness', 'اللَّهُمَّ إِنِّي أَمْسَيْتُ أُشْهِدُكَ، وَأُشْهِدُ حَمَلَةَ عَرْشِكَ، وَمَلَائِكَتَكَ، وَجَمِيعَ خَلْقِكَ، أَنَّكَ أَنْتَ اللَّهُ لَا إِلَٰهَ إِلَّا أَنْتَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ', 'سنن أبي داود ٥٠٧٨', ['المساء'], repetitions: 4),
  Dhikr('morning_blessing', 'اللَّهُمَّ مَا أَصْبَحَ بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ', 'سنن أبي داود ٥٠٧٣', ['الصباح']),
  Dhikr('evening_blessing', 'اللَّهُمَّ مَا أَمْسَى بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ', 'سنن أبي داود ٥٠٧٣', ['المساء']),
  Dhikr('morning_health', 'اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لَا إِلَٰهَ إِلَّا أَنْتَ، اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لَا إِلَٰهَ إِلَّا أَنْتَ', 'سنن أبي داود ٥٠٩٠', ['الصباح'], repetitions: 3),
  Dhikr('evening_health', 'اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لَا إِلَٰهَ إِلَّا أَنْتَ، اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لَا إِلَٰهَ إِلَّا أَنْتَ', 'سنن أبي داود ٥٠٩٠', ['المساء'], repetitions: 3),
  Dhikr('morning_sufficiency', 'حَسْبِيَ اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ، عَلَيْهِ تَوَكَّلْتُ، وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ', 'سنن أبي داود ٥٠٨١ · موقوفًا على أبي الدرداء', ['الصباح'], repetitions: 7),
  Dhikr('evening_sufficiency', 'حَسْبِيَ اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ، عَلَيْهِ تَوَكَّلْتُ، وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ', 'سنن أبي داود ٥٠٨١ · موقوفًا على أبي الدرداء', ['المساء'], repetitions: 7),
  Dhikr('morning_contentment', 'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا', 'سنن الترمذي ٣٣٨٩', ['الصباح'], repetitions: 3),
  Dhikr('evening_contentment', 'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا', 'سنن الترمذي ٣٣٨٩', ['المساء'], repetitions: 3),
  Dhikr('morning_ever_living', 'يَا حَيُّ يَا قَيُّومُ، بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ، وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ', 'المستدرك للحاكم ١/٥٤٥', ['الصباح']),
  Dhikr('evening_ever_living', 'يَا حَيُّ يَا قَيُّومُ، بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ، وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ', 'المستدرك للحاكم ١/٥٤٥', ['المساء']),
  Dhikr('morning_fitrah', 'أَصْبَحْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَكَلِمَةِ الْإِخْلَاصِ، وَدِينِ نَبِيِّنَا مُحَمَّدٍ ﷺ، وَمِلَّةِ أَبِينَا إِبْرَاهِيمَ، حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ', 'مسند أحمد ١٥٣٦٠', ['الصباح']),
  Dhikr('evening_fitrah', 'أَمْسَيْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَكَلِمَةِ الْإِخْلَاصِ، وَدِينِ نَبِيِّنَا مُحَمَّدٍ ﷺ، وَمِلَّةِ أَبِينَا إِبْرَاهِيمَ، حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ', 'مسند أحمد ١٥٣٦٠', ['المساء']),
  Dhikr('morning_knowledge', 'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا', 'سنن ابن ماجه ٩٢٥', ['الصباح']),
  Dhikr('morning_salawat', 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ', 'الطبراني · صحيح الترغيب والترهيب ١/٢٧٣', ['الصباح'], repetitions: 10),
  Dhikr('evening_salawat', 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ', 'الطبراني · صحيح الترغيب والترهيب ١/٢٧٣', ['المساء'], repetitions: 10),
  Dhikr('morning_tahlil', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 'عمل اليوم والليلة للنسائي ٢٤ · صحيح مسلم ٢٦٩١ · والزيادة إلى مئة مرة أفضل', ['الصباح'], repetitions: 10),
  Dhikr('evening_tahlil', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 'عمل اليوم والليلة للنسائي ٢٤ · صحيح مسلم ٢٦٩١ · والزيادة إلى مئة مرة أفضل', ['المساء'], repetitions: 10),
  Dhikr('morning_istighfar', 'أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ', 'صحيح البخاري ٦٣٠٧ · صحيح مسلم ٢٧٠٢', ['أدعية السنة'], repetitions: 100),
  Dhikr('sleep_punishment', 'اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ', 'سنن الترمذي ٣٣٩٨', ['النوم']),
  Dhikr('sleep_side', 'بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ', 'سنن الترمذي ٣٤٠١ · صحيح البخاري ٦٣٢٠', ['النوم']),
  Dhikr('sleep_soul', 'اللَّهُمَّ إِنَّكَ خَلَقْتَ نَفْسِي وَأَنْتَ تَوَفَّاهَا، لَكَ مَمَاتُهَا وَمَحْيَاهَا، إِنْ أَحْيَيْتَهَا فَاحْفَظْهَا، وَإِنْ أَمَتَّهَا فَاغْفِرْ لَهَا، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ', 'مسند أحمد ٥٥٠٢ · صحيح مسلم ٢٧١٢', ['النوم']),
  Dhikr('sleep_provision', 'الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنَا وَسَقَانَا، وَكَفَانَا وَآوَانَا، فَكَمْ مِمَّنْ لَا كَافِيَ لَهُ وَلَا مُؤْوِيَ', 'صحيح مسلم ٢٧١٥', ['النوم']),
  Dhikr('sleep_surrender', 'اللَّهُمَّ أَسْلَمْتُ نَفْسِي إِلَيْكَ، وَفَوَّضْتُ أَمْرِي إِلَيْكَ، وَوَجَّهْتُ وَجْهِي إِلَيْكَ، وَأَلْجَأْتُ ظَهْرِي إِلَيْكَ، رَغْبَةً وَرَهْبَةً إِلَيْكَ، لَا مَلْجَأَ وَلَا مَنْجَا مِنْكَ إِلَّا إِلَيْكَ، آمَنْتُ بِكِتَابِكَ الَّذِي أَنْزَلْتَ، وَبِنَبِيِّكَ الَّذِي أَرْسَلْتَ', 'صحيح البخاري ٦٣١٣', ['النوم']),
  Dhikr('night_waking', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، الْحَمْدُ لِلَّهِ، وَسُبْحَانَ اللَّهِ، وَلَا إِلَٰهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', 'صحيح البخاري ١١٥٤ · عند الاستيقاظ ليلًا', ['الاستيقاظ']),
  Dhikr('wake_wellness', 'الْحَمْدُ لِلَّهِ الَّذِي عَافَانِي فِي جَسَدِي، وَرَدَّ عَلَيَّ رُوحِي، وَأَذِنَ لِي بِذِكْرِهِ', 'سنن الترمذي ٣٤٠١ · صححه الألباني', ['الاستيقاظ']),
  Dhikr('prayer_favor', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ، لَا إِلَٰهَ إِلَّا اللَّهُ، وَلَا نَعْبُدُ إِلَّا إِيَّاهُ، لَهُ النِّعْمَةُ وَلَهُ الْفَضْلُ وَلَهُ الثَّنَاءُ الْحَسَنُ، لَا إِلَٰهَ إِلَّا اللَّهُ مُخْلِصِينَ لَهُ الدِّينَ وَلَوْ كَرِهَ الْكَافِرُونَ', 'صحيح مسلم ٥٩٤', ['بعد الصلاة']),
  Dhikr('prayer_help', 'اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ', 'سنن أبي داود ١٥٢٢', ['بعد الصلاة']),
  Dhikr('prayer_punishment', 'رَبِّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ', 'صحيح مسلم ٧٠٩', ['بعد الصلاة']),
  Dhikr('ruqyah_ask', 'أَسْأَلُ اللَّهَ الْعَظِيمَ رَبَّ الْعَرْشِ الْعَظِيمِ أَنْ يَشْفِيَكَ', 'سنن أبي داود ٣١٠٦', ['الرقية من السنة'], repetitions: 7),
  Dhikr('ruqyah_name', 'بِاسْمِ اللَّهِ', 'صحيح مسلم ٢٢٠٢', ['الرقية من السنة'], repetitions: 3),
  Dhikr('ruqyah_power', 'أَعُوذُ بِاللَّهِ وَقُدْرَتِهِ مِنْ شَرِّ مَا أَجِدُ وَأُحَاذِرُ', 'صحيح مسلم ٢٢٠٢', ['الرقية من السنة'], repetitions: 7),
  Dhikr('ruqyah_healer', 'اللَّهُمَّ رَبَّ النَّاسِ، أَذْهِبِ الْبَاسَ، وَاشْفِ أَنْتَ الشَّافِي، لَا شِفَاءَ إِلَّا شِفَاؤُكَ، شِفَاءً لَا يُغَادِرُ سَقَمًا', 'صحيح البخاري ٥٧٤٣ و٥٧٥٠', ['الرقية من السنة']),
  Dhikr('ruqyah_eye', 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّةِ، مِنْ كُلِّ شَيْطَانٍ وَهَامَّةٍ، وَمِنْ كُلِّ عَيْنٍ لَامَّةٍ', 'صحيح البخاري ٣٣٧١', ['الرقية من السنة']),
  Dhikr('ruqyah_created', 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ', 'صحيح مسلم ٢٧٠٨', ['الرقية من السنة']),
  Dhikr('ruqyah_anger', 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّةِ مِنْ غَضَبِهِ وَعِقَابِهِ، وَشَرِّ عِبَادِهِ، وَمِنْ هَمَزَاتِ الشَّيَاطِينِ وَأَنْ يَحْضُرُونِ', 'سنن الترمذي ٣٥٢٨', ['الرقية من السنة']),
  Dhikr('ruqyah_throne', 'اللَّهُمَّ رَبَّ السَّمَاوَاتِ السَّبْعِ، وَرَبَّ الْأَرْضِ، وَرَبَّ الْعَرْشِ الْعَظِيمِ، رَبَّنَا وَرَبَّ كُلِّ شَيْءٍ، فَالِقَ الْحَبِّ وَالنَّوَى، وَمُنْزِلَ التَّوْرَاةِ وَالْإِنْجِيلِ وَالْقُرْآنِ، أَعُوذُ بِكَ مِنْ شَرِّ كُلِّ شَيْءٍ أَنْتَ آخِذٌ بِنَاصِيَتِهِ، أَنْتَ الْأَوَّلُ فَلَيْسَ قَبْلَكَ شَيْءٌ، وَأَنْتَ الْآخِرُ فَلَيْسَ بَعْدَكَ شَيْءٌ، وَأَنْتَ الظَّاهِرُ فَلَيْسَ فَوْقَكَ شَيْءٌ، وَأَنْتَ الْبَاطِنُ فَلَيْسَ دُونَكَ شَيْءٌ', 'صحيح مسلم ٢٧١٣ · سنن أبي داود ٥٠٥١ · سنن ابن ماجه ٣٨٣١', ['الرقية من السنة']),
  Dhikr('ruqyah_jibril', 'بِاسْمِ اللَّهِ أَرْقِيكَ، مِنْ كُلِّ شَيْءٍ يُؤْذِيكَ، مِنْ شَرِّ كُلِّ نَفْسٍ أَوْ عَيْنِ حَاسِدٍ، اللَّهُ يَشْفِيكَ، بِاسْمِ اللَّهِ أَرْقِيكَ', 'صحيح مسلم ٢١٨٦', ['الرقية من السنة']),
  Dhikr('ruqyah_cure', 'بِاسْمِ اللَّهِ يُبْرِيكَ، وَمِنْ كُلِّ دَاءٍ يَشْفِيكَ، وَمِنْ شَرِّ حَاسِدٍ إِذَا حَسَدَ، وَشَرِّ كُلِّ ذِي عَيْنٍ', 'صحيح مسلم ٢١٨٥', ['الرقية من السنة']),
  Dhikr('ruqyah_envy', 'بِسْمِ اللَّهِ أَرْقِيكَ، مِنْ كُلِّ شَيْءٍ يُؤْذِيكَ، مِنْ حَسَدِ حَاسِدٍ، وَمِنْ كُلِّ عَيْنٍ، اللَّهُ يَشْفِيكَ', 'سنن ابن ماجه ٣٥٢٧', ['الرقية من السنة']),
  Dhikr('ruqyah_soil', 'بِسْمِ اللَّهِ، تُرْبَةُ أَرْضِنَا، بِرِيقَةِ بَعْضِنَا، يُشْفَى سَقِيمُنَا، بِإِذْنِ رَبِّنَا', 'صحيح البخاري ٥٧٤٥', ['الرقية من السنة']),
  Dhikr('ruqyah_heart', 'اللَّهُمَّ بَرِّدْ قَلْبِي بِالثَّلْجِ وَالْبَرَدِ وَالْمَاءِ الْبَارِدِ، اللَّهُمَّ نَقِّ قَلْبِي مِنَ الْخَطَايَا كَمَا نَقَّيْتَ الثَّوْبَ الْأَبْيَضَ مِنَ الدَّنَسِ', 'سنن الترمذي ٣٥٤٧', ['الرقية من السنة']),
  Dhikr('ruqyah_relief', 'أَذْهِبِ الْبَاسَ رَبَّ النَّاسِ، اشْفِ وَأَنْتَ الشَّافِي، لَا شِفَاءَ إِلَّا شِفَاؤُكَ، شِفَاءً لَا يُغَادِرُ سَقَمًا', 'صحيح البخاري ٥٦٧٥', ['الرقية من السنة']),
  Dhikr('ruqyah_servant', 'اللَّهُمَّ اشْفِ عَبْدَكَ يَنْكَأُ لَكَ عَدُوًّا، أَوْ يَمْشِي لَكَ إِلَى صَلَاةٍ', 'سنن أبي داود ٣١٠٧', ['الرقية من السنة']),
  Dhikr('prayer_grant', 'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ', 'صحيح البخاري ٨٤٤', ['بعد الصلاة']),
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

/// Reading order of each section. What has a recording follows it, as the
/// owner chose.
final dailyDhikrOrder = <String, List<String>>{
  'الصباح': [...kAdhkarStarts['adhkar_morning']!.keys],
  'المساء': [...kAdhkarStarts['adhkar_evening']!.keys],
  'بعد الصلاة': [...kAdhkarStarts['adhkar_prayer']!.keys],
  'النوم': [...kAdhkarStarts['adhkar_sleep']!.keys],
  'الرقية من القرآن': [...kAdhkarStarts['ruqyah_quran']!.keys],
  'الرقية من السنة': [...kAdhkarStarts['ruqyah_sunnah']!.keys],
  'الاستيقاظ': ['wake', 'wake_wellness', 'night_waking'],
  'أدعية السنة': [
    'dua_good',
    'guidance',
    'dua_reform',
    'dua_mercy',
    'dua_heart',
    'dua_steadfast',
    'dua_purify',
    'dua_forgive',
    'dua_pardon',
    'dua_anxiety',
    'morning_istighfar',
  ],
};

List<Dhikr> orderDailyAdhkar(List<Dhikr> items, String category) {
  final order = dailyDhikrOrder[category];
  if (order == null) return items;
  int rank(Dhikr item) { final i = order.indexOf(item.id); return i < 0 ? order.length : i; }
  return [...items]..sort((a, b) => rank(a).compareTo(rank(b)));
}

/// Amiri draws a stop sign far above its word, up on the line before. Here it
/// is drawn small beside the word, as in the Mushaf. Only the drawing changes:
/// copying and sharing keep the Tanzil text.
TextSpan dhikrDisplaySpan(Dhikr item, double size) {
  if (!item.id.startsWith('quran:')) return TextSpan(text: item.text);
  final parts = <InlineSpan>[];
  // The basmala opening a surah stands on a line of its own.
  final shown = RegExp(r':(109|11[234])$').hasMatch(item.id)
      ? item.text.replaceFirstMapped(RegExp(r'^((?:\S+ ){3}\S+) '), (match) => '${match[1]}\n')
      // The sign of a quarter belongs to the Mushaf page, and Amiri has none.
      : item.text.replaceFirst(RegExp('^\u06DE '), '');
  shown.splitMapJoin(
    RegExp(' ?([\u06D6-\u06DC])'),
    onMatch: (match) {
      parts.add(TextSpan(text: '\u00A0${match[1]}', style: TextStyle(fontSize: size * .62)));
      return '';
    },
    onNonMatch: (text) {
      parts.add(TextSpan(text: text));
      return '';
    },
  );
  return TextSpan(children: parts);
}

/// The book or the surah a dhikr is from, as the reader sees it. Its number
/// stays in the list above, for whoever checks the text.
String dhikrSourceName(Dhikr item) =>
    item.source.replaceAll(RegExp(r':? و?[٠-٩]+(?:[/–][٠-٩]+)?(?: و[٠-٩]+)*'), '');

/// What a section holds is called by its name, one of it and the word to
/// repeat it.
String _kindOf(Dhikr item) => item.categories.first.startsWith('أدعية') ? 'الدعاء'
    : item.categories.first.startsWith('الرقية') ? 'الرقية' : 'الذكر';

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

/// Reads Ayat al-Kursi and complete surahs verbatim from the bundled Tanzil text.
/// The verses said after the prayer and before sleeping, taken from the same
/// unmodified text as the daily ones.
List<Dhikr> sectionQuranAdhkar(String quran) {
  final text = {
    for (final item in dailyQuranAdhkar(quran))
      if (item.id.startsWith('quran:evening:')) item.id.substring(14): item.text,
  };
  final ending = [
    for (final line in const LineSplitter().convert(quran))
      if (line.startsWith('2|285|') || line.startsWith('2|286|')) line.split('|')[2],
  ];
  const names = {'112': 'سورة الإخلاص', '113': 'سورة الفلق', '114': 'سورة الناس'};
  return [
    for (final entry in names.entries)
      if (text[entry.key] case final verse?) ...[
        Dhikr('quran:prayer:${entry.key}', verse, '${entry.value} · سنن أبي داود ١٥٢٣', const ['بعد الصلاة']),
        Dhikr('quran:sleep:${entry.key}', verse, '${entry.value} · صحيح البخاري ٥٠١٧', const ['النوم'], repetitions: 3),
      ],
    if (text['2:255'] case final kursi?) ...[
      Dhikr('quran:prayer:2:255', kursi, 'آية الكرسي · البقرة ٢٥٥ · السنن الكبرى للنسائي · السلسلة الصحيحة ٩٧٢', const ['بعد الصلاة']),
      Dhikr('quran:sleep:2:255', kursi, 'آية الكرسي · البقرة ٢٥٥ · صحيح البخاري ٢٣١١', const ['النوم']),
    ],
    if (ending.length == 2)
      for (final (key, category) in const [('evening', 'المساء'), ('sleep', 'النوم')])
        Dhikr('quran:$key:2:285', ending.join('\n'), 'آخر آيتين من سورة البقرة ٢٨٥ و٢٨٦ · صحيح البخاري ٥٠٠٩', [category]),
  ];
}

/// The verses of the ruqyah, in the order of its recording, from the same text.
List<Dhikr> ruqyahQuranAdhkar(String quran) {
  const passages = <(String, int, int, int, String, int?)>[
    ('2:255', 2, 255, 255, 'آية الكرسي · البقرة ٢٥٥ · صحيح البخاري ٢٣١١', null),
    ('7:117', 7, 117, 122, 'الأعراف ١١٧–١٢٢', null),
    ('10:79', 10, 79, 82, 'يونس ٧٩–٨٢', null),
    ('20:65', 20, 65, 70, 'طه ٦٥–٧٠', null),
    ('109', 109, 1, 6, 'سورة الكافرون', null),
    ('112', 112, 1, 4, 'سورة الإخلاص · صحيح البخاري ٥٠١٧', 3),
    ('113', 113, 1, 5, 'سورة الفلق · صحيح البخاري ٥٠١٧', 3),
    ('114', 114, 1, 6, 'سورة الناس · صحيح البخاري ٥٠١٧', 3),
    ('1', 1, 1, 7, 'سورة الفاتحة · صحيح البخاري ٥٧٣٦', null),
    ('2:285', 2, 285, 286, 'آخر آيتين من سورة البقرة ٢٨٥ و٢٨٦ · صحيح البخاري ٥٠٠٩', null),
  ];
  final verses = <String, String>{};
  for (final line in const LineSplitter().convert(quran)) {
    final parts = line.split('|');
    if (parts.length == 3) verses['${parts[0]}:${parts[1]}'] = parts[2];
  }
  return [
    for (final (id, surah, first, last, source, times) in passages)
      if ([for (var ayah = first; ayah <= last; ayah++) verses['$surah:$ayah']] case final text when !text.contains(null))
        Dhikr('quran:ruqyah:$id', text.join('\n'), source, const ['الرقية من القرآن'], repetitions: times),
  ];
}

List<Dhikr> dailyQuranAdhkar(String quran) {
  const names = {112: 'الإخلاص', 113: 'الفلق', 114: 'الناس'};
  const lengths = {112: 4, 113: 5, 114: 6};
  final verses = <int, Map<int, String>>{};
  String? kursi;
  for (final line in const LineSplitter().convert(quran)) {
    final parts = line.split('|');
    if (parts.length != 3) continue;
    final surah = int.tryParse(parts[0]), ayah = int.tryParse(parts[1]);
    if (surah == 2 && ayah == 255) kursi = parts[2];
    if (surah == null || ayah == null || !names.containsKey(surah)) continue;
    verses.putIfAbsent(surah, () => {})[ayah] = parts[2];
  }
  final result = <Dhikr>[
    if (kursi != null)
      Dhikr('quran:evening:2:255', kursi, 'آية الكرسي · البقرة ٢٥٥ · صحيح الترغيب والترهيب ١/٢٧٣', const ['المساء']),
  ];
  for (final entry in names.entries) {
    final rows = verses[entry.key];
    final length = lengths[entry.key]!;
    if (rows == null || rows.length != length || List.generate(length, (i) => i + 1).any((i) => !rows.containsKey(i))) continue;
    final text = List.generate(length, (i) => rows[i + 1]!).join('\n');
    result.add(Dhikr('quran:evening:${entry.key}', text, 'سورة ${entry.value} · سنن أبي داود ٥٠٨٢', const ['المساء'], repetitions: 3));
  }
  return result;
}

/// Every dhikr and dua of the app. The verses come from the licensed text.
Future<List<Dhikr>> loadAllAdhkar() async {
  final quran = await rootBundle.loadString('assets/data/quran-uthmani.txt', cache: false);
  final verses = <Dhikr>[];
  for (final line in const LineSplitter().convert(quran)) {
    final parts = line.split('|');
    if (parts.length != 3) continue;
    final key = '${parts[0]}|${parts[1]}';
    final reference = quranPrayerReferences[key];
    if (reference != null) verses.add(Dhikr('quran:$key', parts[2], reference, const ['أدعية القرآن']));
  }
  return [...dhikrItems, ...dailyQuranAdhkar(quran), ...sectionQuranAdhkar(quran), ...ruqyahQuranAdhkar(quran), ...verses];
}

List<Dhikr> searchAdhkar(List<Dhikr> items, String query) {
  final wanted = normalizeDhikrSearch(query.trim());
  if (wanted.isEmpty) return const [];
  return [for (final item in items)
    if (normalizeDhikrSearch(item.text).contains(wanted) || normalizeDhikrSearch(item.source).contains(wanted)) item];
}

/// The prayer whose time it is at [now], from the times of [day], or about its
/// hour where they are not known.
PrayerName lastPrayerAt(DateTime now, PrayerDay? day) {
  if (day != null && DateUtils.isSameDay(day.date, now)) {
    return PrayerName.values.lastWhere((prayer) => !day.timeFor(prayer).isAfter(now),
        orElse: () => PrayerName.isha);
  }
  return switch (now.hour * 60 + now.minute) {
    < 4 * 60 + 30 => PrayerName.isha,
    < 12 * 60 => PrayerName.fajr,
    < 15 * 60 + 30 => PrayerName.dhuhr,
    < 18 * 60 => PrayerName.asr,
    < 19 * 60 + 30 => PrayerName.maghrib,
    _ => PrayerName.isha,
  };
}

/// The name of a section as its page shows it.
String dhikrSectionTitle(String category) => category.startsWith('أدعية') || category.startsWith('الرقية') ? category : 'أذكار $category';

class AzkarScreen extends StatefulWidget {
  const AzkarScreen({super.key, this.initialCategory, this.initialDhikr, @visibleForTesting this.clock = DateTime.now});

  /// Morning or evening, and the day that a reading is kept under.
  final DateTime Function() clock;
  final String? initialCategory;

  /// The dhikr of [initialCategory] to open at, by its id.
  final String? initialDhikr;
  @override State<AzkarScreen> createState() => _AzkarScreenState();
}

class _AzkarScreenState extends State<AzkarScreen> {
  SharedPreferences? _prefs;
  Set<String> _favorites = {};
  Map<String, int> _counts = {};

  /// The last dhikr where it has a number: reaching it completes the section,
  /// and whoever wants to count it still may.
  ({String id, int count})? _tail;
  int _countOf(String id) => _tail?.id == id ? _tail!.count : _counts[id] ?? 0;
  AzkarProgressStore? _progressStore;
  String? _sessionKey;

  /// The prayer that the section is read after.
  PrayerName? _prayer;
  Future<void> _pendingSave = Future.value();
  List<Dhikr> _items = dhikrItems;
  String _category = 'الكل', _query = '';
  final _search = TextEditingController();
  bool _searching = false;
  bool _reading = false, _moving = false;
  static const _textSize = 24.0;
  static const _hintKey = 'azkar_touch_hint_seen';
  bool _hinting = false;
  int _index = 0;

  /// The adhkar side by side. [_turning]: the app turns the page, not the
  /// reader, so nothing counts as read.
  PageController _pages = PageController();
  bool _turning = false;
  int _turns = 0;
  PlayerProvider? _player;

  /// The dhikr being recited now, while the recording of this section plays.
  String? _heard;

  /// Where the recording was when last looked at, to count what was heard
  /// since. Null while it is not playing.
  ({String audio, int at, Duration when})? _listened;
  final _clock = Stopwatch()..start();

  /// How many readings of each dhikr were heard, in the present hearing of it.
  final _heardTimes = <String, int>{};
  @override void initState() { super.initState(); _load(); }
  @override void didChangeDependencies() {
    super.didChangeDependencies();
    final player = Provider.of<PlayerProvider?>(context, listen: false);
    if (player == _player) return;
    _player?.removeListener(_followAudio);
    _player = player?..addListener(_followAudio);
  }
  /// Brings the dhikr just begun by the reciter. Until the next one the reader
  /// may look at any other.
  void _followAudio({bool move = true}) {
    _countHeard();
    final player = _player, audio = _audio;
    if (!mounted || !_reading || player == null || _calling) return;
    final heard = audio != null && player.isPlaying && player.currentSurah?.id == audio.id
        // A player may land a little before the place it was sent to.
        ? dhikrHeardAt(audio.id, player.position + const Duration(milliseconds: 60)) : null;
    if (heard == _heard) return;
    final at = heard == null ? -1 : _forCategory(_category).indexWhere((item) => item.id == heard);
    setState(() => _heard = heard);
    if (move && at >= 0 && at != _index) _goTo(at);
  }

  /// The reader moved a silent recording: its dhikr comes to the screen. While
  /// it plays, [_followAudio] does this.
  void _placed(Duration time) {
    final player = _player, audio = _audio;
    if (!mounted || player == null || audio == null || player.isPlaying) return;
    final heard = dhikrHeardAt(audio.id, time);
    final at = _forCategory(_category).indexWhere((item) => item.id == heard);
    if (at >= 0 && at != _index) _goTo(at);
  }

  /// The reciter is on his way to where the reader called him. Until he is
  /// there, what he passes turns no page.
  bool _calling = false;
  int _calls = 0;

  /// Takes the reciter, if he is reading, to the start of [item].
  void _reciteFrom(Dhikr item) {
    final player = _player, audio = _audio;
    final start = kAdhkarStarts[audio?.id]?[item.id];
    if (player != null && start != null && player.isPlaying && player.currentSurah?.id == audio!.id) {
      final call = ++_calls;
      _calling = true;
      unawaited(player.seek(Duration(milliseconds: start)).whenComplete(() {
        if (call != _calls) return;
        _calling = false;
        if (!mounted) return;
        _followAudio();
      }));
    }
  }

  /// Counts every reading that the reciter ended since the last look. Moving
  /// along the recording counts nothing.
  void _countHeard() {
    final player = _player, audio = _audio;
    if (!mounted || player == null || audio == null || !player.isPlaying || player.currentSurah?.id != audio.id) {
      _listened = null;
      return;
    }
    final last = _listened, when = _clock.elapsed, at = player.position.inMilliseconds;
    _listened = (audio: audio.id, at: at, when: when);
    if (last == null || last.audio != audio.id || at <= last.at) return;
    final most = (when - last.when).inMilliseconds * player.speed + 1500;
    if (at - last.at > most) return;
    final items = _forCategory(_category), readings = adhkarReadings(audio);
    for (final (:id, :nth, :end) in readings) {
      if (end <= last.at || end > at) continue;
      final times = _heardTimes[id] = nth == 1 ? 1 : (_heardTimes[id] ?? 0) + 1;
      final item = items.where((item) => item.id == id).firstOrNull;
      // Who touches along with the reciter has counted this reading already.
      if (item != null && _countOf(id) < math.min(times, item.repetitions ?? 1)) unawaited(_advance(item));
      // He said it to its number, also when he was joined on the way.
      if (item != null && !readings.any((other) => other.id == id && other.nth > nth)) unawaited(_finish(item));
    }
  }
  @override void dispose() { _player?.removeListener(_followAudio); _pages.dispose(); _search.dispose(); super.dispose(); }
  void _closeSearch() => setState(_clearSearch);
  void _clearSearch() { _search.clear(); _query = ''; _searching = false; }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final favorites = prefs.getStringList('azkar_favorites_v1') ?? [];
    final items = await loadAllAdhkar();
    final progress = await AzkarProgressStore.load();
    if (mounted) {
      setState(() { _prefs = prefs; _progressStore = progress; _favorites = favorites.toSet(); _items = items; });
      if (widget.initialCategory case final category? when _forCategory(category).isNotEmpty) {
        await _openCategory(category, dhikr: widget.initialDhikr);
      } else if (prefs.getBool('azkar_info_seen_v255') != true) {
        await prefs.setBool('azkar_info_seen_v255', true);
        if (mounted) await _showReminderInfo();
      }
    }
  }
  Future<void> _favorite(Dhikr item) async {
    setState(() { if (!_favorites.add(item.id)) _favorites.remove(item.id); });
    final left = _forCategory(_category).length;
    if (_category == 'المفضلة' && left > 0) _goTo(_index.clamp(0, left - 1));
    await _prefs?.setStringList('azkar_favorites_v1', _favorites.toList());
  }
  Future<void> _advance(Dhikr item) async {
    _rollSessionDay();
    final key = item.id;
    if (_tail?.id == key) {
      setState(() => _tail = (id: key, count: (_tail!.count + 1).clamp(0, item.repetitions ?? 1)));
      return;
    }
    setState(() => _counts[key] = ((_counts[key] ?? 0) + 1).clamp(0, item.repetitions ?? 1));
    await _saveSession();
    // The overview shows what is saved.
    if (mounted && !_reading) setState(() {});
    await _syncCompletion();
  }
  /// Going on from a dhikr is having read it, whatever its number: the count
  /// is there for whoever wants it.
  Future<void> _finish(Dhikr item) async {
    _rollSessionDay();
    final target = item.repetitions ?? 1;
    if (_tail?.id == item.id) setState(() => _tail = null);
    if ((_counts[item.id] ?? 0) >= target) return _saveSession();
    setState(() => _counts[item.id] = target);
    await _saveSession();
    if (mounted && !_reading) setState(() {});
    await _syncCompletion();
  }
  Future<void> _resetCount(Dhikr item) async {
    _rollSessionDay();
    _heardTimes.remove(item.id);
    if (_tail?.id == item.id) return setState(() => _tail = (id: item.id, count: 0));
    setState(() => _counts[item.id] = 0);
    _reciteFrom(item);
    await _saveSession();
    await _syncCompletion();
  }
  void _rollSessionDay() {
    if (_sessionKey == null) return;
    final todayKey = AzkarProgressStore.sessionKey(widget.clock(), _category, prayer: _prayer?.arabicName);
    if (_sessionKey != todayKey) { _sessionKey = todayKey; _tail = null; _counts = _progressStore?.counts(todayKey) ?? {}; _index = _progressStore?.index(todayKey) ?? 0; _showIndex(); }
  }
  Future<void> _syncCompletion() async {
    if ((_category != 'الصباح' && _category != 'المساء') || _sessionKey == null || _prefs == null) return;
    final completed = _progressStore!.completed(_sessionKey!, {for (final entry in _forCategory(_category)) entry.id: entry.repetitions ?? 1});
    final key = '${AzkarProgressStore.dayKey(widget.clock())}|$_category';
    final values = (_prefs!.getStringList('azkar_completed_v1') ?? []).toSet();
    final wasCompleted = values.contains(key);
    if (completed) { values.add(key); } else { values.remove(key); }
    await _prefs!.setStringList('azkar_completed_v1', values.toList());
    if (completed) {
      try { await prayerNotificationsService.cancelDhikrForDate(morning: _category == 'الصباح', date: widget.clock()); } catch (_) { /* The reading is saved all the same. */ }
    }
    if (completed != wasCompleted && mounted) {
      try { await context.read<PrayerTimesProvider>().rescheduleDhikrReminders(); } catch (_) { /* Retry on the next prayer refresh. */ }
    }
  }
  List<Dhikr> _forCategory(String category) => _forPrayer(category, orderDailyAdhkar(_items.where((item) => category == 'الكل' || (category == 'المفضلة' ? _favorites.contains(item.id) : item.categories.contains(category))).toList(), category));

  /// The number of a dhikr may differ from one prayer to another.
  bool get _thrice => _thricePrayers.contains(_prayer);
  List<Dhikr> _forPrayer(String category, List<Dhikr> items) => category != 'بعد الصلاة' || !_thrice
      ? items
      : [for (final item in items) _thriceAdhkar.contains(item.id) ? item.times(3) : item];
  Future<void> _saveSession() {
    final key = _sessionKey, store = _progressStore;
    if (key == null || store == null) return Future.value();
    final counts = Map<String, int>.from(_counts), index = _index;
    final result = _pendingSave.then((_) => store.save(key, counts, index));
    _pendingSave = result.catchError((Object _) {});
    return result;
  }
  Future<bool> _openCategory(String category, {String? dhikr}) async {
    await _pendingSave;
    if (!mounted) return false;
    // Each prayer has its own reading of the day, known by the hour.
    final now = widget.clock();
    final prayer = category == 'بعد الصلاة' ? lastPrayerAt(now, context.read<PrayerTimesProvider?>()?.today) : null;
    final key = AzkarProgressStore.sessionKey(now, category, prayer: prayer?.arabicName);
    setState(() { _category = category; _prayer = prayer; _sessionKey = key; _tail = null; _counts = _progressStore?.counts(key) ?? {}; _index = _progressStore?.index(key) ?? 0; _reading = true; _clearSearch(); });
    _index = _index.clamp(0, math.max(0, _forCategory(category).length - 1));
    _showIndex();
    final at = dhikr == null ? -1 : _forCategory(category).indexWhere((item) => item.id == dhikr);
    if (at >= 0) _goTo(at);
    _heard = null;
    _followAudio(move: at < 0);
    unawaited(_showTouchHint());
    return true;
  }
  Future<void> _showReminderInfo() => showDialog<void>(
    context: context,
    builder: (context) {
      final settings = context.read<PrayerTimesProvider?>() != null;
      Widget at(IconData icon, Color color, String title, String time) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppListCard(children: [AppListRow(icon: icon, color: color, title: title, subtitle: time, height: 58, oneLine: true, trailing: const SizedBox.shrink())]),
      );
      return AppDialog(
        icon: Icons.notifications_active_outlined,
        title: 'رفيقك في ذكر الله',
        stacked: true,
        content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          at(Icons.wb_twilight, AppColors.goldAccent, 'أذكار الصباح', 'بعد إقامة الفجر بساعة'),
          at(Icons.nightlight_outlined, AppColors.emerald, 'أذكار المساء', 'قبل المغرب بساعة'),
          at(Icons.bedtime_outlined, AppColors.emerald, 'أذكار النوم', 'الساعة 9:30 مساءً'),
          const SizedBox(height: 4),
          const Text('تصلك التذكيرات عند تفعيل الإشعارات، وتقرأ الأذكار في أي وقت دون إنترنت.'),
        ]),
        actions: [
          if (settings) FilledButton(
            onPressed: () {
              Navigator.pop(context);
              if (mounted) Navigator.of(this.context).push(MaterialPageRoute<void>(
                builder: (_) => const NotificationSettingsScreen(),
              ));
            },
            child: const Text('إشعارات الصلاة والأذكار'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسنًا')),
        ],
      );
    },
  );
  ({int done, int total}) _progressOf(String category) {
    final items = _forCategory(category);
    final counts = _progressStore?.counts(AzkarProgressStore.sessionKey(widget.clock(), category)) ?? {};
    return (done: items.where((item) => (counts[item.id] ?? 0) >= (item.repetitions ?? 1)).length, total: items.length);
  }

  Widget _tile(String title, String category, IconData icon, {bool gold = false, bool tight = false}) {
    return _ZadTile(
      tight: tight,
      icon: icon, color: gold ? AppColors.goldAccent : AppColors.emerald, title: title,
      onTap: () => _openCategory(category));
  }

  Widget _searchField() => TextField(
    controller: _search, autofocus: _searching,
    textInputAction: TextInputAction.search,
    onChanged: (v) => setState(() => _query = v.trim()),
    decoration: InputDecoration(
      isDense: true,
      fillColor: Theme.of(context).colorScheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: _query.isEmpty ? null : IconButton(tooltip: 'مسح', onPressed: () => setState(() { _search.clear(); _query = ''; }), icon: const Icon(Icons.cancel, size: 21)),
      hintText: 'ابحث في الأذكار والأدعية'));

  Widget _results() {
    final matches = searchAdhkar(_items, _query);
    if (matches.isEmpty) return const Center(child: Text('لا توجد نتائج'));
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + MediaQuery.paddingOf(context).bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: matches.length,
      itemBuilder: (context, i) => Card(child: ListTile(
        title: Text(matches[i].text, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${dhikrSectionTitle(matches[i].categories.first)} · ${dhikrSourceName(matches[i])}'),
        onTap: () => _openCategory(matches[i].categories.first, dhikr: matches[i].id))));
  }

  Widget _banner(bool tight) {
    final daily = widget.clock().hour < 12 ? 'الصباح' : 'المساء';
    final (:done, :total) = _progressOf(daily);
    final progress = total == 0 ? 0.0 : done / total;
    return _ZadBanner(
      tight: tight,
      leading: SizedBox.square(dimension: 54, child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 5, backgroundColor: Colors.white24, color: AppColors.softGold)),
        Text('${(progress * 100).round()}%', textScaler: TextScaler.noScaling, style: const TextStyle(color: Colors.white, fontSize: AppText.small, fontWeight: FontWeight.bold)),
      ])),
      title: 'أذكار $daily', subtitle: 'أكملت $done من $total',
      action: done == 0 ? 'ابدأ' : done < total ? 'أكمل' : 'افتح',
      onTap: () => _openCategory(daily));
  }

  /// Everything on one screen, with cards of one height: on a short phone they
  /// share what is left. Only when the text is very large does the page scroll.
  Widget _overview() {
    return LayoutBuilder(builder: (context, box) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final room = (box.maxHeight - bottom) / MediaQuery.textScalerOf(context).scale(1);
    // Smaller phones get lower cards.
    final tight = room < 650, least = room < 520;
    final gap = SizedBox(height: least ? 5 : tight ? 7 : 10);
    Widget pair(Widget a, Widget b) {
      final row = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
      return tight ? Expanded(child: row) : SizedBox(height: MediaQuery.textScalerOf(context).scale(67), child: row);
    }
    Widget heading(String text, IconData icon) => Padding(
      padding: EdgeInsets.symmetric(vertical: !tight ? 10 : room < 570 ? 4 : 7),
      child: _ZadHeading(text, icon: icon, fontSize: least ? AppText.row : AppText.card));
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, least ? 2 : 4, 16, (least ? 6 : 12) + bottom),
      child: ConstrainedBox(
        // Taller cards would only be emptier.
        constraints: BoxConstraints(minHeight: !tight ? 0 : math.min(box.maxHeight - (least ? 8 : 16) - bottom, MediaQuery.textScalerOf(context).scale(650))),
        child: IntrinsicHeight(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _banner(tight),
          heading('الأذكار اليومية', Icons.wb_twilight),
          pair(_tile('أذكار الصباح', 'الصباح', Icons.wb_twilight, gold: true, tight: tight), _tile('أذكار المساء', 'المساء', Icons.nightlight_outlined, tight: tight)),
          gap,
          pair(_tile('أذكار النوم', 'النوم', Icons.bedtime_outlined, tight: tight), _tile('أذكار الاستيقاظ', 'الاستيقاظ', Icons.wb_sunny_outlined, gold: true, tight: tight)),
          gap,
          pair(_tile('أذكار بعد الصلاة', 'بعد الصلاة', Icons.mosque_outlined, tight: tight),
            _ZadTile(icon: Icons.favorite_outline, color: AppColors.favoriteRed, title: 'المفضلة', tight: tight, onTap: () => _openCategory('المفضلة'))),
          // The green card parts the two halves where there is no room to say so.
          if (least) gap else heading('آيات وأدعية', Icons.auto_stories_outlined),
          SakinahCard(tight: tight),
          gap,
          pair(_tile('أدعية القرآن', 'أدعية القرآن', Icons.menu_book_outlined, tight: tight), _tile('أدعية السنة', 'أدعية السنة', Icons.auto_stories_outlined, gold: true, tight: tight)),
          gap,
          pair(_tile('رقية من القرآن', 'الرقية من القرآن', Icons.auto_awesome_outlined, tight: tight), _tile('رقية من السنة', 'الرقية من السنة', Icons.eco_outlined, gold: true, tight: tight)),
        ]))),
    );
    });
  }

  SurahModel? get _audio => switch (_category) {
    'الصباح' => kMorningAdhkarAudio,
    'المساء' => kEveningAdhkarAudio,
    'النوم' => kSleepAdhkarAudio,
    'بعد الصلاة' => _thrice ? kPrayerThriceAdhkarAudio : kPrayerAdhkarAudio,
    'الرقية من القرآن' => kRuqyahQuranAudio,
    'الرقية من السنة' => kRuqyahSunnahAudio,
    _ => null,
  };

  void _goTo(int index) {
    setState(() => _index = index);
    _showIndex();
    _saveSession();
    unawaited(_showTouchHint());
  }

  /// Brings the page of [_index]: the next one slides in, a far one is there.
  Future<void> _showIndex() async {
    if (!_pages.hasClients) {
      _pages.dispose();
      _pages = PageController(initialPage: _index);
      _turning = false;
      return;
    }
    final pages = _pages, at = pages.page ?? 0, turn = ++_turns;
    _turning = true;
    if ((at - _index).abs() > 1.5 || MediaQuery.disableAnimationsOf(context)) {
      pages.jumpToPage(_index);
    } else {
      await pages.animateToPage(_index, duration: const Duration(milliseconds: 320), curve: Curves.easeInOutCubic);
    }
    // A later turn may have begun meanwhile.
    if (!mounted || pages != _pages || turn != _turns) return;
    _turning = false;
    // The reader may have taken hold of the page on its way.
    final shown = pages.hasClients ? pages.page!.round() : _index;
    if (shown != _index) _turned(shown);
  }

  /// Says once, on the first dhikr ever opened, how reading is recorded.
  Future<void> _showTouchHint() async {
    final prefs = _prefs, items = _forCategory(_category);
    if (prefs == null || !_reading || _hinting || prefs.getBool(_hintKey) == true) return;
    if (_index >= items.length) return;
    _hinting = true;
    await showDialog<void>(context: context, barrierColor: const Color(0xE6040C08), builder: (_) => const _TouchHint());
    _hinting = false;
    await prefs.setBool(_hintKey, true);
  }

  /// The reader swiped: what is left behind is read, and so is the last one on
  /// reaching it. The reciter goes with the reader.
  void _turned(int index) {
    if (_turning) return;
    final items = _forCategory(_category);
    final from = _index;
    if (index == from || index >= items.length) return;
    setState(() => _index = index);
    unawaited(_showTouchHint());
    _reciteFrom(items[index]);
    if (index < from || from >= items.length) {
      _saveSession();
      return;
    }
    unawaited(_finish(items[from]));
    if (index + 1 == items.length) _reachedEnd(items[index]);
  }

  /// The last dhikr needs no touch, and no count.
  void _reachedEnd(Dhikr last) {
    if (_tail?.id == last.id) return;
    final target = last.repetitions ?? 1, read = _counts[last.id] ?? 0;
    unawaited(_finish(last));
    if (read < target && target > 1) setState(() => _tail = (id: last.id, count: read));
  }

  void _leave() {
    final items = _forCategory(_category);
    if (_index + 1 == items.length) unawaited(_finish(items.last));
    setState(() { _reading = false; _tail = null; _clearSearch(); });
  }

  /// Counts one reading, and goes to the next dhikr once this one is complete.
  /// The last one closes the page.
  Future<void> _read(Dhikr item, int index, int length) async {
    if (_moving || _turning) return;
    final target = item.repetitions ?? 1;
    final day = _sessionKey;
    final last = index + 1 == length;
    if (_countOf(item.id) < target) {
      unawaited(_advance(item));
      if (_sessionKey != day || _countOf(item.id) < target) return;
      // The reader may be tapping fast: show the full count before moving, so
      // that the next tap is not taken for the next dhikr.
      setState(() => _moving = true);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      setState(() => _moving = false);
      if (!_reading || _sessionKey != day || _index != index || last && target > 1) return;
    }
    if (last) return _leave();
    _goTo(index + 1);
    final items = _forCategory(_category);
    if (index + 1 >= items.length) return;
    // Whoever counts faster than the reciter takes him along.
    if (target > 1 && item.id == _heard) _reciteFrom(items[index + 1]);
    if (index + 2 == items.length) _reachedEnd(items[index + 1]);
  }

  Widget _reader() {
    final items = _forCategory(_category);
    if (items.isEmpty) return const Center(child: Text('لا توجد أذكار هنا'));
    final index = _index.clamp(0, items.length - 1), item = items[index];
    final done = items.where((entry) => (_counts[entry.id] ?? 0) >= (entry.repetitions ?? 1)).length;
    final kind = _kindOf(item);
    return Column(children: [
      if (_category.startsWith('الرقية')) Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: AppTabs<String>(
          tabs: const {'الرقية من القرآن': 'من القرآن', 'الرقية من السنة': 'من السنة'},
          selected: _category,
          onSelected: (category) { if (category != _category) unawaited(_openCategory(category)); })),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 6), child: Row(children: [
        Expanded(child: LinearProgressIndicator(value: done / items.length, minHeight: 5, borderRadius: BorderRadius.circular(9), backgroundColor: AppColors.emerald.withValues(alpha: .15), color: AppColors.emerald)),
        const SizedBox(width: 12),
        Text('$done من ${items.length}', key: const ValueKey('azkar_done'), style: const TextStyle(fontSize: AppText.small)),
      ])),
      if (_category == 'النوم') const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 6), child: MulkCard()),
      Expanded(child: PageView.builder(
        controller: _pages,
        onPageChanged: _turned,
        itemCount: items.length,
        itemBuilder: (context, i) => _page(items[i], i, items.length))),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 8 + math.max(0, MediaQuery.paddingOf(context).bottom - 12)),
        child: DhikrBar(
          audio: _audio,
          from: item.id,
          onPlaced: _placed,
          restartLabel: 'إعادة $kind',
          onRestart: () => _resetCount(item),
          onShare: (button) => shareFrom(button, text: '${item.text}\n${dhikrSourceName(item)}${item.id.startsWith('quran:') ? '\nالنص القرآني: Tanzil.net' : ''}'),
        ),
      ),
    ]);
  }

  /// One dhikr on its card. A touch anywhere but on a button is one reading.
  Widget _page(Dhikr item, int index, int length) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final favorite = _favorites.contains(item.id);
    final heard = item.id == _heard;
    final count = _countOf(item.id), target = item.repetitions ?? 1;
    final ring = MediaQuery.sizeOf(context).width < 350 ? 78.0 : 92.0;
    final note = heard ? 'يُقرأ الآن' : null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => _read(item, index, length),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Stack(alignment: Alignment.topCenter, children: [
        Positioned.fill(top: ring / 2 - 4, child: Card(
        key: ValueKey('azkar_card_${index + 1}_$length'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: note != null ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: AppColors.goldAccent, width: 1.5)) : null,
        child: Stack(children: [
          const PositionedDirectional(end: -40, bottom: -44, child: StarOrnament(color: AppColors.goldAccent, size: 130)),
          Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Column(children: [
            // The ring of the count stands between the two.
            SizedBox(height: ring / 2 + 8, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: note == null ? const SizedBox.shrink() : Align(alignment: AlignmentDirectional.topStart, child: Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(color: AppColors.goldAccent.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(note, maxLines: 1, style: TextStyle(fontSize: AppText.small, fontWeight: FontWeight.w700, color: dark ? AppColors.softGold : AppColors.goldAccent))),
              ))),
              SizedBox(width: ring),
              Expanded(child: Align(alignment: AlignmentDirectional.topEnd, child: IconButton(
                tooltip: 'المفضلة',
                isSelected: favorite,
                onPressed: () => _favorite(item),
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerEnd,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                icon: Icon(favorite ? Icons.favorite : Icons.favorite_border, size: 23,
                  color: favorite ? AppColors.favoriteRed : dark ? AppColors.softGold : AppColors.forestGreen)))),
            ])),
            Expanded(child: LayoutBuilder(builder: (context, room) {
              final style = theme.textTheme.headlineSmall!.copyWith(height: item.id.startsWith('quran:') ? 1.85 : 1.7, fontFamily: 'Amiri');
              final (size, width) = _fit(item, style, Size(room.maxWidth, room.maxHeight - 34), MediaQuery.textScalerOf(context));
              return Center(child: SingleChildScrollView(child: Column(children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width),
                  child: Text.rich(dhikrDisplaySpan(item, size), textAlign: TextAlign.center, style: style.copyWith(fontSize: size))),
                const SizedBox(height: 8),
                if (_category == 'بعد الصلاة' && _thriceAdhkar.contains(item.id)) ...[
                  Text(target == 3 ? 'ثلاث مرات بعد الفجر والمغرب' : 'مرة واحدة، وثلاث بعد الفجر والمغرب',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: dark ? AppColors.softGold : AppColors.goldAccent)),
                  const SizedBox(height: 4),
                ],
                Text(dhikrSourceName(item), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
              ])));
            })),
          ])),
        ]))),
        Container(
          width: ring,
          height: ring,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(shape: BoxShape.circle, color: theme.scaffoldBackgroundColor),
          child: _Count(
            key: ValueKey('azkar_read_${item.id}'),
            place: '${index + 1} من $length',
            count: count,
            target: target,
            // Nothing follows the last one: the next touch closes the page.
            done: count >= target && (target == 1 || index + 1 == length && !_moving),
            size: ring - 10,
            onTap: () => _read(item, index, length),
          ),
        ),
      ])));
  }

  final _fits = <(String, Size, double), (double, double)>{};

  /// The size of the letters and the width of the lines: a short dhikr is
  /// written larger, as far as its card has room, and no word is left alone on
  /// the last line.
  (double, double) _fit(Dhikr item, TextStyle style, Size room, TextScaler scaler) => _fits[(item.id, room, scaler.scale(_textSize))] ??= () {
    final words = TextPainter(textAlign: TextAlign.center, textDirection: TextDirection.rtl, textScaler: scaler);
    double lay(double size, double width) {
      words
        ..text = TextSpan(style: style.copyWith(fontSize: size), children: [dhikrDisplaySpan(item, size)])
        ..layout(maxWidth: width);
      return words.height;
    }
    bool lonely() {
      final text = words.text!.toPlainText();
      final line = words.getLineBoundary(TextPosition(offset: text.length - 1));
      return line.start > 0 && !text.substring(line.start, line.end).trim().contains(' ');
    }
    var size = _textSize;
    final height = lay(size, room.width);
    if (height > 0 && height < room.height) {
      size = math.min(_textSize * 1.17, _textSize * math.sqrt(room.height / height));
      while (size > _textSize && lay(size, room.width) > room.height) {
        size -= 1;
      }
      size = math.max(size, _textSize);
    }
    var width = room.width;
    final whole = lay(size, width);
    // Narrower lines hand the last one a second word.
    for (var less = width; lonely() && less > room.width * .7; ) {
      less -= 10;
      if (lay(size, less) > whole) break;
      if (!lonely()) width = less;
    }
    words.dispose();
    return (size, width);
  }();

  @override Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // On a short phone the search waits behind its icon, to leave its room.
    final short = media.size.height - media.viewPadding.vertical < 700;
    final busy = _searching || _query.isNotEmpty;
    void back() => _reading ? _leave() : _closeSearch();
    return PopScope(
      canPop: !_reading && !busy,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) back(); },
      child: Scaffold(
        appBar: AppBar(title: Text(!_reading ? 'زادك اليومي' : _category == 'المفضلة' ? _category : _category.startsWith('الرقية') ? 'الرقية الشرعية' : dhikrSectionTitle(_category)),
          leading: _reading || busy ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'رجوع', onPressed: back) : null,
          actions: [
            if (!_reading && short && !busy && _prefs != null) IconButton(tooltip: 'بحث', icon: const Icon(Icons.search_rounded), onPressed: () => setState(() => _searching = true)),
            if (_reading) IconButton(tooltip: 'حجم الخط', icon: TextSizeSign(color: Theme.of(context).brightness == Brightness.dark ? AppColors.softGold : AppColors.goldAccent), onPressed: () => showTextSizeChoice(context)),
            IconButton(tooltip: 'معلومات التذكيرات', icon: const Icon(Icons.info_outline), onPressed: _showReminderInfo),
          ]),
        body: _prefs == null ? const QuietLoading() : _reading ? _reader() : Column(children: [
          if (!short || busy) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: _searchField()),
          Expanded(child: _query.isEmpty ? _overview() : _results()),
        ])));
  }
}

/// The count of a dhikr, in a ring that has a part for each reading, or ten
/// that fill little by little where there are more.
class _Count extends StatelessWidget {
  const _Count({super.key, required this.place, required this.count, required this.target, required this.done, required this.size, required this.onTap});
  final int count, target;

  /// Which one it is of its section, for whoever hears the page.
  final String place;
  final bool done;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).brightness == Brightness.dark ? AppColors.darkBorder : AppColors.lightBorder;
    final ring = size * .055;
    return Semantics(
      button: true,
      label: '$place، ${done ? 'تم' : target == 1 ? 'مرة واحدة' : 'اضغط للعد، $count من $target'}',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: SizedBox.square(dimension: size, child: TweenAnimationBuilder<double>(
        tween: Tween(end: count.toDouble()),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        builder: (context, read, child) => CustomPaint(painter: _Ring(read, target, ring, line), child: child),
        child: Padding(padding: EdgeInsets.all(ring * 1.9), child: DecoratedBox(
          decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.forestGreen),
          child: Padding(padding: EdgeInsets.all(size * .12), child: FittedBox(child: MediaQuery.withNoTextScaling(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (done) ...[
                const Icon(Icons.check_rounded, size: 40, color: Colors.white),
                const Text('تم', style: TextStyle(fontSize: 16, color: AppColors.softGold)),
              ] else if (target == 1) ...[
                const Text('مرة', style: TextStyle(fontSize: 22, height: 1.2, color: Colors.white, fontWeight: FontWeight.w700)),
                const Text('واحدة', style: TextStyle(fontSize: 15, height: 1.2, color: AppColors.softGold)),
              ] else ...[
                Text('$count', style: const TextStyle(fontSize: 40, height: 1.15, color: Colors.white, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                Text('من $target', style: const TextStyle(fontSize: 16, color: AppColors.softGold)),
              ],
            ])))))),
      ))),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.read, this.target, this.width, this.line);
  final double read, width;
  final int target;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final parts = math.min(target, 10);
    final gap = parts == 1 ? 0.0 : width * 3.8 / rect.width;
    final each = math.pi * 2 / parts;
    final pen = Paint()..style = PaintingStyle.stroke..strokeWidth = width..strokeCap = StrokeCap.round;
    for (var i = 0; i < parts; i++) {
      final start = -math.pi / 2 + i * each + gap / 2;
      canvas.drawArc(rect, start, each - gap, false, pen..color = line);
      final part = (read * parts / target - i).clamp(0.0, 1.0);
      if (part > 0) canvas.drawArc(rect, start, (each - gap) * part, false, pen..color = AppColors.goldAccent);
    }
  }

  @override
  bool shouldRepaint(_Ring old) => read != old.read || target != old.target || width != old.width || line != old.line;
}

class _TouchHint extends StatelessWidget {
  const _TouchHint();

  @override
  Widget build(BuildContext context) => Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Material(type: MaterialType.transparency, child: Column(mainAxisSize: MainAxisSize.min, children: [
      const DecoratedBox(decoration: BoxDecoration(color: AppColors.forestGreen, shape: BoxShape.circle),
        child: SizedBox.square(dimension: 92, child: Icon(Icons.touch_app_outlined, color: AppColors.softGold, size: 48))),
      const SizedBox(height: 18),
      const Text('المس أي مكان للعد', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Amiri', fontSize: 27, height: 1.5, fontWeight: FontWeight.w700, color: Colors.white)),
      const Text('كل لمسة تُحسب مرة\nواسحب للذكر التالي', textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.row, height: 1.7, color: AppColors.softGold)),
      const SizedBox(height: 22),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.forestGreen, foregroundColor: Colors.white, minimumSize: const Size(150, 52), shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: AppText.row, fontWeight: FontWeight.w700)),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('فهمت')),
    ])),
  ));
}

/// A section of this page: its icon and its name.
class _ZadTile extends StatelessWidget {
  const _ZadTile({required this.icon, required this.color, required this.title, required this.onTap, this.tight = false});
  final bool tight;
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Stack(fit: StackFit.passthrough, children: [
      PositionedDirectional(end: -28, bottom: -32, child: StarOrnament(color: color, size: 84)),
      Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: EdgeInsets.symmetric(horizontal: tight ? 9 : 12),
        child: Row(children: [
          TintedIconTile(icon: icon, color: color, size: tight ? 34 : 42),
          SizedBox(width: tight ? 8 : 10),
          Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: TileTitle(title))),
        ]),
      ),
    ])));
}

/// The name of a part of the page, in a box of its own.
class _ZadHeading extends StatelessWidget {
  const _ZadHeading(this.text, {required this.icon, required this.fontSize});
  final String text;
  final IconData icon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: AppColors.goldAccent.withValues(alpha: theme.brightness == Brightness.dark ? .16 : .13),
        border: Border.all(color: AppColors.goldAccent.withValues(alpha: .35))),
      child: Row(children: [
        Icon(icon, size: 19, color: AppColors.goldAccent),
        const SizedBox(width: 9),
        // Amiri sits high on its line.
        Expanded(child: Padding(padding: const EdgeInsets.only(top: 4),
          child: Text(text, style: theme.textTheme.titleLarge?.copyWith(fontSize: fontSize, height: 1.35)))),
      ]));
  }
}

class _ZadBanner extends StatelessWidget {
  const _ZadBanner({required this.leading, required this.title, required this.subtitle, required this.action, required this.onTap, this.tight = false});
  final bool tight;
  final Widget leading;
  final String title, subtitle, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GreenBanner(
    padding: EdgeInsets.symmetric(horizontal: 14, vertical: tight ? 4 : 8),
    child: Row(children: [
      leading,
      const SizedBox(width: 12),
      Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(title, style: const TextStyle(fontFamily: 'Amiri', fontSize: AppText.section, height: 1.45, fontWeight: FontWeight.w700, color: Colors.white))),
        Text(subtitle, style: const TextStyle(color: AppColors.softGold, fontSize: AppText.small)),
      ])),
      const SizedBox(width: 8),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.softGold, foregroundColor: AppColors.forestGreen, minimumSize: const Size(72, 44), padding: const EdgeInsets.symmetric(horizontal: 16), shape: const StadiumBorder()),
        onPressed: onTap,
        child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700))),
    ]));
}
