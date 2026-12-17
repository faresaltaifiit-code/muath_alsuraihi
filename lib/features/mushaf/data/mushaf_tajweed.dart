import 'package:flutter/widgets.dart';

/// The tajweed colours, in the order used by the page files. The page itself
/// is coloured by the native renderer, which holds the same values.
enum MushafTajweedRule {
  silent('إدغام، وما لا يُلفظ', Color(0xffa3a5a5), Color(0xff7c8a84)),
  madd2('مدّ حركتان', Color(0xffce9e00), Color(0xffe8be3c)),
  madd246('مدّ ٢ أو ٤ أو ٦ جوازًا', Color(0xffff7b00), Color(0xffff9842)),
  madd45('مدّ واجب ٤ أو ٥ حركات', Color(0xfff40000), Color(0xffff6a60)),
  madd6('مدّ ٦ حركات لزومًا', Color(0xffb50000), Color(0xffe23e4a)),
  ghunnah('إخفاء، ومواضع الغُنّة', Color(0xff09b000), Color(0xff48cf5c)),
  qalqalah('قلقلة', Color(0xff2fadff), Color(0xff60c6ff)),
  tafkheem('تفخيم', Color(0xff3f48e6), Color(0xff848eff));

  const MushafTajweedRule(this.label, this.onLight, this.onDark);

  final String label;
  final Color onLight;
  final Color onDark;
}

const mushafTajweedKey = 'mushaf_tajweed_colours';
