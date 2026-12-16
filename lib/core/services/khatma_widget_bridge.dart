import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

const _channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_widget');

/// Gives the phone's Khatma widget its days. The plan itself never depends on it.
void publishKhatmaToWidget(List<Map<String, Object>> days) {
  if (!Platform.isIOS && !Platform.isAndroid) return;
  unawaited(_channel
      .invokeMethod<void>('saveKhatmaSnapshot', {'days': days})
      .catchError((Object _) {}, test: (error) => error is PlatformException || error is MissingPluginException));
}
