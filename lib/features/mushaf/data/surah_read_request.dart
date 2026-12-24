import 'package:flutter/foundation.dart';

/// A page of the Mushaf that another service asks to read. The main screen
/// opens it over that service, so that leaving it returns there.
final surahReadRequest = ValueNotifier<int?>(null);
