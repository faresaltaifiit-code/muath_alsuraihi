import 'package:flutter/services.dart';

const _screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');

typedef PickedContact = ({String name, String? phone});

/// One contact out of the phone's own list. The app is given the one that was
/// touched and never sees the others, so it asks for no permission.
Future<PickedContact?> pickContact() async {
  final picked = await _screen.invokeMapMethod<String, String>('pickContact');
  final name = picked?['name']?.trim() ?? '';
  return picked == null ? null : (name: name, phone: picked['phone']);
}
