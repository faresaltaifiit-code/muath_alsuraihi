import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// What a question of fasting comes to. [advice] is told in words alone.
enum FastingVerdict { no, yes, depends, disputed, advice }

/// A question of today about fasting: its answer in a line, and what each of the
/// three scholars said of it, shortened. The texts were approved as they stand.
class FastingRuling {
  const FastingRuling(this.title, this.verdict, this.summary,
      {this.qaimi, this.khathlan, this.sakakir, this.words = ''});
  final String title;
  final FastingVerdict verdict;
  final String summary;
  final String? qaimi;
  final String? khathlan;
  final String? sakakir;

  /// Other words it is asked with.
  final String words;
}

class FastingSection {
  const FastingSection(this.title, this.icon, this.color, this.rulings);
  final String title;
  final IconData icon;
  final Color color;
  final List<FastingRuling> rulings;
}

const fastingSections = [
  FastingSection('الإبر والدم', Icons.vaccines_outlined, AppColors.goldAccent, [
    FastingRuling('التبرع بالدم', FastingVerdict.disputed,
        'لا يفطّر عند الحنابلة، وأفتى ابن باز وابن عثيمين بأنه يفطّر.',
        qaimi: 'لا يفطّر على المذهب، لأن الفطر بالحجامة تعبّدي، فلا يُقاس عليه الفصد والشرط والتبرع بالدم. والمفتى به عند الشيخين ابن باز وابن عثيمين أن التبرع يفطّر.',
        words: 'متبرع'),
    FastingRuling('الإبر المغذّية', FastingVerdict.yes,
        'لأنها تقوم مقام الأكل والشرب.',
        qaimi: 'تفطّر على رأي الشيخين ابن باز وابن عثيمين، وهو قياس المذهب.',
        khathlan: 'تفسد الصيام، لأنها تقوم مقام الأكل والشرب، وفيها الجلوكوز والأملاح والفيتامينات.',
        words: 'إبرة حقنة مغذي محلول'),
    FastingRuling('الإبر غير المغذّية', FastingVerdict.disputed,
        'لا تفطّر في اليد والفخذ والرجل. والخلاف في إبر البطن والصدر والظهر إذا وصل منها شيء إلى المعدة.',
        qaimi: 'التي في اليد أو الفخذ أو الرجل لا تفطّر، لأنه ليس بينها وبين المعدة منفذ مفتوح. والتي في البطن أو الصدر أو الظهر تفطّر إن تحقق وصول شيء منها إلى المعدة، وإلا فلا.',
        khathlan: 'لا تفسد الصيام بكل أنواعها، ومنها الأنسولين، لأنها ليست أكلًا ولا شربًا ولا في معناهما.',
        words: 'إبرة حقنة أنسولين'),
    FastingRuling('الحجامة', FastingVerdict.yes,
        'لحديث «أفطر الحاجم والمحجوم».',
        qaimi: 'الفطر بالحجامة تعبّدي على المذهب.',
        khathlan: 'تفسد الصيام على الراجح، وهو مذهب الحنابلة واختيار ابن تيمية. وجمهور الفقهاء على أنها لا تفطّر.'),
    FastingRuling('تحليل الدم', FastingVerdict.depends,
        'الدم اليسير لا يفطّر، والكثير يفطّر.',
        khathlan: 'اليسير مثل قطرة أو قطرتين أو أنبوب صغير واحد لا يفسد الصيام. فإن كان كثيرًا مثل دم الحجامة، كثلاثة أنابيب طويلة أو أربعة، فإنه يفسده.',
        words: 'سحب عينة تحاليل'),
    FastingRuling('خلع الضرس والجرح اليسير', FastingVerdict.no,
        'الدم اليسير لا يضر الصائم.',
        sakakir: 'أخذ كمية يسيرة من الدم لا يضر الصائم، ومثله خلع الضرس والجرح اليسير، لأنه لا يُنهك البدن كما ينهكه التبرع بالدم.',
        words: 'سن أسنان نزيف'),
  ]),
  FastingSection('في المستشفى', Icons.local_hospital_outlined, AppColors.emerald, [
    FastingRuling('غسيل الكلى', FastingVerdict.yes,
        'يفطّر بنوعيه: الدموي والبريتوني.',
        qaimi: 'رأي الشيخين ابن باز وابن عثيمين أنه يفطّر، أما حكمه على المذهب فيحتاج إلى تحرير ونظر.',
        khathlan: 'يفسد الصيام بنوعيه، لأن فيه إدخال مواد مغذّية إلى الجسم. فإن استطعت القضاء بعد رمضان فاقضِ، وإلا فأطعم عن كل يوم مسكينًا.',
        words: 'كلية'),
    FastingRuling('المنظار', FastingVerdict.disputed,
        'يفطّر عند الحنابلة إذا وصل إلى الحلق، وقيل: لا يفطّر إلا إذا كان معه دهن أو ماء.',
        qaimi: 'الظاهر أنه يفطّر على المذهب إن كان عن طريق الحلق ووصل إليه، وإن لم يكن عليه دهن ونحوه. وبعض المشايخ يرى أنه إن كان عليه شيء كزيت ونحوه فإنه يفطّر، وإلا فلا.',
        khathlan: 'منظار المعدة في أصله لا يفسد الصيام، لكن الغالب أن معه دهنًا وماءً، فيفطّر بهذا الاعتبار. فإن خلا منهما لم يفسد الصيام.'),
    FastingRuling('القسطرة', FastingVerdict.depends,
        'لا تفطّر إذا كانت من غير الحلق ولم تصل إلى المعدة.',
        qaimi: 'القسطرة كالمنظار، لكنها إن كانت من غير الحلق ولم تصل إلى المعدة فالأظهر أنها لا تفطّر.'),
    FastingRuling('البنج', FastingVerdict.depends,
        'بالإبرة لا يفطّر، وبالاستنشاق يفطّر إذا وصل إلى الحلق.',
        qaimi: 'إن كان بالاستنشاق عن طريق الأنف أو الفم فإنه يفطّر إن وصل إلى الحلق، والأصل فيه أنه يمر بالحلق. وإن كان بالإبرة في اليد أو الورك فالأظهر أنه لا يفطّر.',
        words: 'مخدر تخدير إبرة'),
    FastingRuling('التخدير الكامل', FastingVerdict.depends,
        'إن أفقت جزءًا من النهار فصومك صحيح، وإن استغرق النهار كله فلا يصح.',
        sakakir: 'إن فقد الوعي من طلوع الفجر إلى غروب الشمس لم يصح صومه، لأن الصيام إمساك بنيّة، وهو قول الجمهور. وإن كان التخدير في أثناء النهار ثم أفاق فالصحيح أن صومه لا يفسد.',
        words: 'بنج عملية إغماء'),
  ]),
  FastingSection('تحاميل وفحوصات', Icons.medical_services_outlined, AppColors.emerald, [
    FastingRuling('التحاميل والحقن الشرجية', FastingVerdict.yes,
        'تفطّر عند الحنابلة.',
        qaimi: 'كلاهما مفطّر على المذهب، لأن الدبر منفذ إلى المعدة عندهم، وقد صرّحوا به.',
        words: 'تحميلة حقنة'),
    FastingRuling('منظار البطن', FastingVerdict.no,
        'لأنه لا يصل إلى المعدة.',
        sakakir: 'يدخل من فتحة صغيرة في جدار البطن، ولا يصل إلى المعدة، وليس طعامًا ولا شرابًا، فلا يفطّر. وهو قرار مجمع الفقه الإسلامي. فإن أُعطي المريض معه محاليل مغذّية فلها حكمها.'),
    FastingRuling('المنظار الشرجي', FastingVerdict.depends,
        'يفطّر إذا أُدخل معه سائل أو دهن، وإلا فلا.',
        sakakir: 'حكمه كمنظار المعدة: إن وصل إلى الأمعاء ومعه سوائل أو محاليل أو مواد دهنية فإنه يفطّر. وإن خلا منها، أو لم يصل إلى موضع الامتصاص، فلا يفطّر.'),
    FastingRuling('الغسول وفحص النساء', FastingVerdict.no,
        'ومثله التحاميل المهبلية والمنظار المهبلي.',
        sakakir: 'الغسول المهبلي والتحاميل المهبلية والمنظار وأدوات الفحص لا تفطّر، لأنه ليس بين هذا الموضع والمعدة منفذ. وهو قرار مجمع الفقه الإسلامي.',
        words: 'مهبل تحاميل مهبلية'),
    FastingRuling('ما يدخل مجرى البول', FastingVerdict.no,
        'منظار أو دواء أو غسيل، فهو لا يصل إلى المعدة.',
        sakakir: 'المنظار والأدوية ومحاليل غسيل المثانة ومواد الأشعة لا تفطّر على الراجح، للرجال والنساء، لأن مسالك البول لا تتصل بالجهاز الهضمي.',
        words: 'مثانة'),
  ]),
  FastingSection('البخاخ والبخور', Icons.air_rounded, AppColors.goldAccent, [
    FastingRuling('بخاخ الربو', FastingVerdict.disputed,
        'يفطّر عند الحنابلة قياسًا على البخور، والقول الآخر أنه لا يفطّر.',
        qaimi: 'يفطّر على المذهب قياسًا على البخور، لأنه سيصل إلى الحلق.',
        khathlan: 'لا يفسد الصيام على الراجح، لأن معظمه يذهب إلى مجاري النفس، وما يصل إلى المعدة يسير جدًا معفو عنه. وقال به ابن باز وابن عثيمين.',
        words: 'بخاخة'),
    FastingRuling('كبسولات الربو', FastingVerdict.yes,
        'فيها دقيق يختلط بالريق ويُبلع.',
        khathlan: 'تفطّر عند عامة أهل العلم، لأن فيها دقيقًا يختلط بالريق ثم يبتلعه الصائم.',
        words: 'كبسولة'),
    FastingRuling('الأكسجين', FastingVerdict.no,
        'التنفس بأنبوبة الأكسجين لا يفسد الصيام.',
        khathlan: 'أنبوبة الأكسجين مثل بخاخ الربو، لا تفسد الصيام على الراجح.'),
    FastingRuling('التطيّب بالبخور', FastingVerdict.depends,
        'يفطّر إذا تعمّدت استنشاقه ووصل إلى حلقك، وإلا فلا.',
        qaimi: 'إن تعمّد استنشاقه ووصل إلى حلقه فإنه يفطّر، وإلا فلا.',
        words: 'عود طيب'),
  ]),
  FastingSection('القطرات والجلد', Icons.water_drop_outlined, AppColors.goldAccent, [
    FastingRuling('قطرة العين والأذن', FastingVerdict.disputed,
        'تفطّر عند الحنابلة إذا وصلت إلى الحلق أو الدماغ، والقول الآخر أنها لا تفطّر.',
        qaimi: 'إن وصل شيء منها إلى الحلق أو الدماغ بطل الصوم، وإلا فلا. وللأطباء طريقة في التقطير لا يصل معها شيء إلى الحلق.',
        khathlan: 'لا تفسد الصيام، لأن العين والأذن ليستا منفذًا معتادًا للطعام والشراب، والطعم الذي يجده في حلقه معفو عنه. والأولى تأجيل قطرة العين إلى الليل إن أمكن.',
        words: 'قطرات'),
    FastingRuling('قطرة الأنف', FastingVerdict.depends,
        'تفطّر إذا وصلت إلى الحلق أو الجوف، وإلا فلا.',
        qaimi: 'إن وصل شيء منها إلى الحلق أو الدماغ بطل الصوم، وإلا فلا.',
        khathlan: 'تفسد الصيام إذا وصل ماؤها إلى الجوف، لأن الأنف منفذ يُلجأ إليه للطعام والشراب عند الحاجة. فإن لم يصل فلا تفطّر.',
        words: 'قطرات'),
    FastingRuling('غسيل الأذن', FastingVerdict.depends,
        'لا يفطّر إذا كانت الطبلة سليمة، ويفطّر إذا كانت مثقوبة والماء كثيرًا.',
        sakakir: 'إن كانت طبلة الأذن سليمة لم يفطّر، لأنه لا يصل شيء إلى الحلق. وإن كانت مثقوبة وغُسلت بماء كثير فإنه يفطّر، والشيء اليسير له حكم القطرة فلا يفطّر.'),
    FastingRuling('الكحل', FastingVerdict.no,
        'الصحيح أنه لا يفطّر.',
        sakakir: 'أهل العلم مختلفون في الكحل، والصحيح أن الصائم لا يفطّر به.'),
    FastingRuling('الكريمات واللصقات', FastingVerdict.no,
        'ومثلها المراهم والدهون على الجلد.',
        sakakir: 'لا تفطّر ولو امتصها الجلد، ولو كانت علاجية. وهو قرار مجمع الفقه الإسلامي بالإجماع.',
        words: 'كريم مرهم لصقة دهان'),
  ]),
  FastingSection('الفم والبلع', Icons.medication_outlined, AppColors.emerald, [
    FastingRuling('معجون الأسنان', FastingVerdict.depends,
        'لا يفطّر إلا إذا وصل طعمه إلى الحلق.',
        qaimi: 'الذي يظهر له من المذهب تحريم المعجون للصائم قياسًا على العلك المتحلل، لكنه لا يفطّر إلا إذا وصل طعمه إلى الحلق. والفرشاة بدون معجون مباحة، والظاهر كراهتها بعد الزوال.',
        words: 'فرشاة'),
    FastingRuling('دواء الغرغرة', FastingVerdict.disputed,
        'يفطّر إذا وصل إلى الحلق، وقد يقال: هو كالمضمضة فلا يفطّر.',
        qaimi: 'يقال فيه ما قيل في القطرة: إن وصل شيء منه إلى الحلق أفطر به الصائم، وإلا فلا. وقد يقال: هو كالمضمضة، فلا يفطّر.',
        words: 'مضمضة'),
    FastingRuling('حبة تحت اللسان', FastingVerdict.no,
        'بشرط ألا تبلع ما يذوب منها.',
        sakakir: 'الأقراص التي توضع تحت اللسان لمرضى القلب لا تفطّر، لأن الدم يمتصها ولا تصل إلى المعدة. والشرط ألا يبتلع ما يتحلل منها في فمه، فإن ابتلعه أفطر.',
        words: 'أقراص قلب حبوب'),
    FastingRuling('بلع حصاة أو قطعة معدن', FastingVerdict.disputed,
        'أكثر العلماء أنه يفطّر، ومنهم من يرى أنه لا يفطّر.',
        sakakir: 'جماهير أهل العلم على أن من ابتلعها عمدًا أفطر. والقول الثاني أنه لا يفطّر إلا بما ينتفع به البدن، وهو اختيار ابن تيمية، وهو الأظهر عنده.'),
  ]),
  FastingSection('السفر والطائرة', Icons.flight_rounded, AppColors.emerald, [
    FastingRuling('سافرت إلى بلد يختلف صومه', FastingVerdict.advice,
        'صم معهم وأفطر معهم، ولو صمت 31 يومًا.',
        sakakir: 'من انتقل إلى بلد آخر تبع أهله في الصوم والفطر، ولو زاد صومه على ثلاثين يومًا، لحديث «الصوم يوم تصومون والفطر يوم تفطرون». وبه أفتى ابن باز وابن عثيمين.',
        words: 'سفر مسافر'),
    FastingRuling('جاء العيد ولم أصم إلا 28 يومًا', FastingVerdict.advice,
        'أفطر معهم، ثم اقضِ يومًا بعد العيد.',
        sakakir: 'يفطر مع أهل البلد الذي هو فيه إذا رأوا الهلال، ثم يقضي يومًا، لأن الشهر لا يكون أقل من تسعة وعشرين يومًا.',
        words: 'قضاء'),
    FastingRuling('أفطرت ثم رأيت الشمس من الطائرة', FastingVerdict.advice,
        'صومك صحيح، ولا يلزمك الإمساك.',
        sakakir: 'من غربت عليه الشمس في بلده فأفطر، ثم ركب الطائرة فرآها، فقد تم صومه بدليل شرعي، ولا يجب عليه الإمساك مرة أخرى.',
        words: 'سفر مسافر'),
    FastingRuling('أقلعت الطائرة قبل المغرب', FastingVerdict.advice,
        'لا تفطر حتى تغيب الشمس عنك، ولو طال النهار.',
        sakakir: 'لا يفطر حتى تغرب عليه الشمس ولو زاد النهار ساعات. وهو بالخيار: إما أن يتم صومه إلى الغروب، وإما أن يأخذ برخصة السفر فيفطر ويقضي يومًا مكانه.',
        words: 'سفر مسافر رحلة'),
  ]),
];

final _marks = RegExp(r'[\u064B-\u065F\u0670\u0640]');

String _plain(String text) => text
    .replaceAll(_marks, '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

/// The rulings that have every word of [query], with or without «ال»: first those
/// named by it, then those that speak of it.
List<FastingRuling> findFastingRulings(String query) {
  final wanted = [
    for (final word in _plain(query).split(RegExp(r'\s+')))
      if (word.isNotEmpty) word.length > 4 && word.startsWith('ال') ? word.substring(2) : word,
  ];
  if (wanted.isEmpty) return const [];
  bool has(String text) => wanted.every(_plain(text).contains);
  final named = <FastingRuling>[], spoken = <FastingRuling>[];
  for (final section in fastingSections) {
    for (final ruling in section.rulings) {
      if (has('${ruling.title} ${ruling.words}')) {
        named.add(ruling);
      } else if (has([ruling.title, ruling.words, ruling.summary, ruling.qaimi, ruling.khathlan,
          ruling.sakakir].nonNulls.join(' '))) {
        spoken.add(ruling);
      }
    }
  }
  return [...named, ...spoken];
}
