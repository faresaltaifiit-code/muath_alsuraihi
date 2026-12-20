import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CarPlay scene is installed idempotently while the phone scene is preserved', () async {
    final temp = await Directory.systemTemp.createTemp('carplay_plist_');
    addTearDown(() => temp.delete(recursive: true));
    final runner = Directory('${temp.path}/ios/Runner')..createSync(recursive: true);
    final plist = File('${runner.path}/Info.plist');
    await plist.writeAsString('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDisplayName</key><string>Existing app</string>
<key>UIApplicationSceneManifest</key><dict>
<key>UISceneConfigurations</key><dict>
<key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneDelegateClassName</key><string>ExistingPhoneDelegate</string>
<key>UISceneConfigurationName</key><string>ExistingConfiguration</string>
</dict><dict><key>UISceneConfigurationName</key><string>flutter</string>
<key>TestProperty</key><string>preserved</string></dict></array></dict></dict></dict></plist>''');
    final python = Platform.isWindows ? 'python' : 'python3';
    final script = File('tooling/ios/configure_carplay.py').absolute.path;
    for (var i = 0; i < 2; i++) {
      final result = await Process.run(python, [script], workingDirectory: temp.path);
      expect(result.exitCode, 0, reason: result.stderr.toString());
    }
    final result = await Process.run(python, ['-c', 'import plistlib,json,sys;print(json.dumps(plistlib.load(open(sys.argv[1],"rb"))))', plist.path]);
    expect(result.exitCode, 0, reason: result.stderr.toString());
    final info = jsonDecode(result.stdout as String) as Map<String, dynamic>;
    final manifest = info['UIApplicationSceneManifest'] as Map<String, dynamic>;
    final scenes = manifest['UISceneConfigurations'] as Map<String, dynamic>;
    expect(info['CFBundleDisplayName'], 'Existing app');
    expect(scenes['UIWindowSceneSessionRoleApplication'][0]['UISceneDelegateClassName'], 'ExistingPhoneDelegate');
    expect(scenes['UIWindowSceneSessionRoleApplication'][1]['UISceneDelegateClassName'], contains('MuathSceneDelegate'));
    expect(scenes['UIWindowSceneSessionRoleApplication'][1]['TestProperty'], 'preserved');
    expect(scenes['CPTemplateApplicationSceneSessionRoleApplication'], hasLength(1));
    expect(scenes['CPTemplateApplicationSceneSessionRoleApplication'][0]['UISceneDelegateClassName'], contains('CarPlaySceneDelegate'));
  });

  test('iOS regeneration includes CarPlay sources, configuration and existing app groups', () {
    final ruby = File('tooling/ios/add_prayer_widget.rb').readAsStringSync();
    final workflow = File('.github/workflows/ios-ipa.yml').readAsStringSync();
    final entitlements = File('tooling/ios/PrayerWidget/Runner.entitlements').readAsStringSync();
    expect(workflow, contains('flutter create --platforms=ios'));
    expect(workflow, contains('tooling/ios/add_prayer_widget.rb'));
    // The app and its widgets are for the iPhone only.
    expect(RegExp("TARGETED_DEVICE_FAMILY'\\S* (=|=>) '1'").allMatches(ruby), hasLength(2));
    expect(workflow, contains('IPHONE ONLY VERIFIED'));
    expect(workflow, contains('tooling/ios/configure_carplay.py'));
    expect(ruby, contains('CarPlayCatalog.swift'));
    expect(ruby, contains('CarPlaySceneDelegate.swift'));
    expect(ruby, contains('source_build_phase'));
    expect(entitlements, contains('com.apple.developer.carplay-audio'));
    expect(entitlements, contains('com.apple.security.application-groups'));
  });
}
