"""Builds the file that Google Play takes: python tooling/android/play_build.py NUMBER

As the small iPhone build, it leaves the Mushaf pages out of the app; they are
downloaded after the install. pubspec.yaml is put back as it was, whatever happens.
A trial for one phone: play_build.py NUMBER apk --target-platform=android-arm64
"""
import pathlib, shutil, subprocess, sys, zipfile

root = pathlib.Path(__file__).resolve().parents[2]
pubspec = root / 'pubspec.yaml'
PAGES = b'    - assets/mushaf-vector/'
DEFINES = {
    'MUSHAF_REMOTE_PILOT': 'true',
    'MUSHAF_REMOTE_APPEARANCES': 'true',
    'MUSHAF_MARKER_PREVIEW': 'true',
    'MUSHAF_AYAH_HIGHLIGHT': 'true',
    'MUSHAF_REVIEW_MARKS': 'true',
    'FEEDBACK_ENDPOINT': 'https://recitation-feedback.fares-altaifi-it.workers.dev',
    'VOICE_ENDPOINT': 'https://moeen-voice.fares-altaifi-it.workers.dev',
}

number = str(int(sys.argv[1]))
kind = sys.argv[2] if len(sys.argv) > 2 else 'appbundle'
signed = (root / 'android' / 'key.properties').exists()
print('Signed with', "the owner's key" if signed else 'the trial key: Google Play refuses it', flush=True)
kept = pubspec.read_bytes()
lines = kept.splitlines(keepends=True)
small = [line for line in lines if line.rstrip() != PAGES]
assert len(lines) - len(small) == 1, 'The Mushaf pages are not where they were in pubspec.yaml'
try:
    pubspec.write_bytes(b''.join(small))
    command = [shutil.which('flutter'), 'build', kind, '--release', '--build-number', number, *sys.argv[3:]]
    code = subprocess.run(command + [f'--dart-define={k}={v}' for k, v in DEFINES.items()], cwd=root).returncode
finally:
    pubspec.write_bytes(kept)
if kind != 'appbundle':
    sys.exit(code)

# Flutter ends with an error where the SDK has no apkanalyzer, though the file is
# whole. So what it would have looked at is looked at here, and the size with it.
with zipfile.ZipFile(root / 'build/app/outputs/bundle/release/app-release.aab') as bundle:
    assert bundle.testzip() is None
    sizes = {item.filename: item.compress_size for item in bundle.infolist()}
    built = bundle.read('base/manifest/AndroidManifest.xml')
assert number.encode() in built, 'This is the file of an earlier build'
assert not [name for name in sizes if name.endswith(('.aiz', '.mud'))], 'The Mushaf pages are inside'
for abi in ('arm64-v8a', 'armeabi-v7a', 'x86_64'):
    for library in ('libapp.so', 'libflutter.so'):
        assert f'BUNDLE-METADATA/com.android.tools.build.debugsymbols/{abi}/{library}.sym' in sizes, (abi, library)
    size = sum(size for name, size in sizes.items()
               if name.startswith('base/') and (not name.startswith('base/lib/') or f'/{abi}/' in name))
    assert size < 200_000_000, f'{abi}: {size} bytes, and Google Play takes 200 MB'
    print(f'{abi}: about {size / 1e6:.0f} MB to download')
print('READY FOR GOOGLE PLAY' if signed else 'WHOLE, BUT NOT SIGNED WITH THE OWNER\'S KEY')
