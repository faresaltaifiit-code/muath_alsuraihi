/// The app writes numbers with one set of digits outside the Mushaf page.
String westernDigits(String value) => value.replaceAllMapped(
  RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}');
