# Add the CarPlay scene without changing the Flutter phone scene.
import plistlib
from pathlib import Path

path = Path('ios/Runner/Info.plist')
with path.open('rb') as source:
    info = plistlib.load(source)
manifest = info.setdefault('UIApplicationSceneManifest', {})
manifest.setdefault('UIApplicationSupportsMultipleScenes', False)
scenes = manifest.setdefault('UISceneConfigurations', {})
phone_scenes = scenes.setdefault('UIWindowSceneSessionRoleApplication', [])
phone = next((scene for scene in phone_scenes if scene.get('UISceneConfigurationName') == 'flutter'), None)
if phone is None:
    phone = {'UISceneClassName': 'UIWindowScene', 'UISceneConfigurationName': 'flutter'}
    phone_scenes.append(phone)
phone['UISceneDelegateClassName'] = '$(PRODUCT_MODULE_NAME).MuathSceneDelegate'
phone.pop('UISceneStoryboardFile', None)
scenes['CPTemplateApplicationSceneSessionRoleApplication'] = [{
    'UISceneClassName': 'CPTemplateApplicationScene',
    'UISceneConfigurationName': 'CarPlay',
    'UISceneDelegateClassName': '$(PRODUCT_MODULE_NAME).CarPlaySceneDelegate',
}]
# A widget tap is handled by MuathSceneDelegate. Flutter must not also push its
# address as a page.
info['FlutterDeepLinkingEnabled'] = False
with path.open('wb') as destination:
    plistlib.dump(info, destination, sort_keys=False)
