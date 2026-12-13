/// Paraphrased reminders based on authentic reports; no timed reward is claimed.
/// https://binbaz.org.sa/audios/1879/05
/// https://binbaz.org.sa/audios/2620/369
/// https://binbaz.org.sa/fatwas/20812
enum FridayMessageKind { firstAdhan, thursdayEvening, lastHour }

/// Times are derived from the user's calculated local prayer times.
({DateTime firstAdhan, DateTime thursdayEvening, DateTime lastHour}) fridayReminderTimes({required DateTime fridayDhuhr, required DateTime thursdayMaghrib, required DateTime fridayMaghrib, required int firstAdhanMinutes}) {
  if (fridayDhuhr.weekday != DateTime.friday || thursdayMaghrib.weekday != DateTime.thursday || fridayMaghrib.weekday != DateTime.friday || ![15, 30, 45, 60].contains(firstAdhanMinutes)) throw ArgumentError('Invalid Friday timetable');
  return (firstAdhan: fridayDhuhr.subtract(Duration(minutes: firstAdhanMinutes)), thursdayEvening: thursdayMaghrib.add(const Duration(minutes: 30)), lastHour: fridayMaghrib.subtract(const Duration(hours: 1)));
}

const fridayMessages = <FridayMessageKind, List<String>>{
  FridayMessageKind.firstAdhan: [
    'بكّر إلى الجمعة واغتنم وقتك بالذكر والقراءة.',
    'الملائكة تكتب القادمين إلى الجمعة الأول فالأول؛ فبادر.',
    'اغتسل للجمعة وتهيأ لها وتقدم إلى المسجد.',
    'تطيب للجمعة والبس من أحسن ثيابك.',
    'ابدأ استعدادك للجمعة مبكرًا، وأكثر من ذكر الله.',
    'عند خروج الإمام أنصت للخطبة واستمع.',
    'بكّر إلى المسجد وصلّ ما تيسر قبل الخطبة.',
    'تجنب تخطي الرقاب والتفريق بين المصلين.',
    'من سنن الجمعة الاغتسال والتطيب والإنصات.',
    'اغتنم انتظار الصلاة بالذكر وتلاوة القرآن.',
    'الصلاة على النبي ﷺ من الذكر المبارك يوم الجمعة.',
    'تهيأ للجمعة بسكينة واحتسب خطواتك إلى المسجد.',
  ],
  FridayMessageKind.thursdayEvening: [
    'أقبلت ليلة الجمعة؛ أكثر من الصلاة والسلام على النبي ﷺ.',
    'اللهم صل وسلم على نبينا محمد.',
    'استقبل ليلة الجمعة بذكر الله والصلاة على نبيه ﷺ.',
    'أكثر الليلة من الصلاة على النبي ﷺ.',
    'صل وسلم على رسول الله ﷺ في ليلة الجمعة.',
    'اجعل للصلاة على النبي ﷺ نصيبًا من ذكرك الليلة.',
    'ليلة الجمعة فرصة للإكثار من الصلاة على النبي ﷺ.',
    'اللهم صل على محمد وعلى آل محمد.',
    'اذكر الله وأكثر من الصلاة على رسوله ﷺ.',
    'صل على النبي ﷺ واسأل الله من فضله.',
    'املأ ليلتك بذكر الله والصلاة على نبيه ﷺ.',
    'صل وسلم على النبي الكريم ﷺ.',
  ],
  FridayMessageKind.lastHour: [
    'اقترب مغرب الجمعة؛ اغتنم الوقت بالدعاء والصلاة على النبي ﷺ.',
    'اسأل الله من فضله وأكثر من الدعاء قبل مغرب الجمعة.',
    'اختم يوم الجمعة بذكر الله والصلاة على نبيه ﷺ.',
    'قبل غروب الجمعة، ارفع حاجتك إلى الله بالدعاء.',
    'أكثر من الاستغفار والدعاء في آخر يوم الجمعة.',
    'اغتنم ما بقي من الجمعة بالدعاء والذكر.',
    'صل على النبي ﷺ واسأل الله خير الدنيا والآخرة.',
    'في آخر يوم الجمعة، ادع الله وأحسن الظن به.',
    'اقترب الغروب؛ استثمر الوقت في الدعاء والاستغفار.',
    'اسأل الله لك ولأهلك العفو والعافية.',
    'اختم جمعتك بالصلاة على النبي ﷺ والدعاء.',
    'لا تنس الدعاء وذكر الله قبل مغرب الجمعة.',
  ],
};

String fridayMessage(FridayMessageKind kind, DateTime friday) {
  final date = DateTime.utc(friday.year, friday.month, friday.day);
  final week = date.difference(DateTime.utc(2024, 1, 5)).inDays ~/ 7;
  final messages = fridayMessages[kind]!;
  return messages[week % messages.length];
}
