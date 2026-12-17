/// What the Mushaf prints in the margin of a page: the quarters of the hizb,
/// the prostrations and the light pauses. Read from the printed pages.
library;

import 'mushaf_catalog.dart';

/// The pages with the start of a quarter, in order. The first quarter starts
/// the Mushaf and has no mark.
const _quarters = [
  5, 7, 9, 11, 14, 17, 19, 22, 24, 27, 29, 32, 34, 37, 39,
  42, 44, 46, 49, 51, 54, 56, 59, 62, 64, 67, 69, 72, 74, 77,
  79, 82, 84, 87, 89, 92, 94, 97, 100, 102, 104, 106, 109, 112, 114,
  117, 119, 121, 124, 126, 129, 132, 134, 137, 140, 142, 144, 146, 148, 151,
  154, 156, 158, 162, 164, 167, 170, 173, 175, 177, 179, 182, 184, 187, 189,
  192, 194, 196, 199, 201, 204, 206, 209, 212, 214, 217, 219, 222, 224, 226,
  228, 231, 233, 236, 238, 242, 244, 247, 249, 252, 254, 256, 259, 262, 264,
  267, 270, 272, 275, 277, 280, 282, 284, 287, 289, 292, 295, 297, 299, 302,
  304, 306, 309, 312, 315, 317, 319, 322, 324, 326, 329, 332, 334, 336, 339,
  342, 344, 347, 350, 352, 354, 356, 359, 362, 364, 367, 369, 371, 374, 377,
  379, 382, 384, 386, 389, 392, 394, 396, 399, 402, 404, 407, 410, 413, 415,
  418, 420, 422, 425, 426, 429, 431, 433, 436, 439, 442, 444, 446, 449, 451,
  454, 456, 459, 462, 464, 467, 469, 472, 474, 477, 479, 482, 484, 486, 488,
  491, 493, 496, 499, 502, 505, 507, 510, 513, 515, 517, 519, 522, 524, 526,
  529, 531, 534, 536, 539, 542, 544, 547, 550, 553, 554, 558, 560, 562, 564,
  566, 569, 572, 575, 577, 579, 582, 585, 587, 589, 591, 594, 596, 600,
];

/// Where the second hizb of each juz opens, from the quarter signs of the
/// Tanzil text. The first one opens with its juz.
const _secondHizbStarts = <(int, int)>[
  (2, 75), (2, 203), (3, 15), (3, 171), (4, 88), (5, 27), (6, 36), (7, 1),
  (7, 171), (9, 34), (10, 26), (11, 84), (13, 19), (16, 51), (17, 99), (20, 1),
  (22, 1), (24, 21), (26, 111), (28, 51), (31, 22), (34, 24), (37, 145), (40, 41),
  (43, 24), (48, 18), (55, 1), (62, 1), (72, 1), (87, 1),
];

/// The surah and ayah that open a hizb, from 1 to 60.
(int, int) mushafHizbStart(int hizb) => hizb.isOdd
    ? mushafJuzStarts[hizb ~/ 2]
    : _secondHizbStarts[hizb ~/ 2 - 1];

/// The page of a quarter of a hizb: 0 is its start, 1 to 3 the marks after it.
int mushafQuarterPage(int hizb, int quarter) {
  final index = (hizb - 1) * 4 + quarter;
  return index == 0 ? 1 : _quarters[index - 1];
}

const _prostration = 'سجدة';
const _others = {
  176: _prostration, 251: _prostration, 272: _prostration, 309: _prostration,
  334: _prostration, 341: _prostration, 365: _prostration, 379: _prostration,
  416: _prostration, 454: _prostration, 480: _prostration, 528: _prostration,
  589: _prostration, 598: _prostration,
  293: '$_prostration · سكتة لطيفة على ألف عوجا',
  443: 'سكتة لطيفة على الألف',
  567: 'سكتة لطيفة على هاء ماليه',
  578: 'سكتة لطيفة على النون',
  588: 'سكتة لطيفة على اللام',
};

final _names = {
  for (final (index, page) in _quarters.indexed) page: _quarter(index + 1),
};

String _quarter(int number) {
  final hizb = number ~/ 4 + 1;
  return switch (number % 4) {
    1 => 'ربع الحزب ${arabicDigits(hizb)}',
    2 => 'نصف الحزب ${arabicDigits(hizb)}',
    3 => 'ثلاثة أرباع الحزب ${arabicDigits(hizb)}',
    _ when hizb.isOdd =>
      'الجزء ${arabicDigits(hizb ~/ 2 + 1)} · الحزب ${arabicDigits(hizb)}',
    _ => 'الحزب ${arabicDigits(hizb)}',
  };
}

/// Null for a page with nothing in its margin.
String? mushafSideMark(int page) {
  final parts = [?_names[page], ?_others[page]];
  return parts.isEmpty ? null : parts.join(' · ');
}

String arabicDigits(int number) => String.fromCharCodes(
    number.toString().codeUnits.map((digit) => digit + 0x630));
