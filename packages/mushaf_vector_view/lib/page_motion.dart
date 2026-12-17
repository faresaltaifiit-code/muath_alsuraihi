import 'package:flutter/foundation.dart';

/// True while the reader turns or scrolls the pages. Nearby pages keep their
/// finished pictures back until the movement ends, so it stays even.
final ValueNotifier<bool> mushafPagesMoving = ValueNotifier(false);
