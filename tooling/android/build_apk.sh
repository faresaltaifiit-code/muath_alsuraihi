#!/usr/bin/env bash
# Trial APK with the same options as the iPhone build. Usage: build_apk.sh BUILD_NUMBER [platforms]
set -euo pipefail
cd "$(dirname "$0")/../.."
# Java cannot open its internal sockets under a shortened Windows temp path.
if command -v cygpath >/dev/null; then
  mkdir -p build/jtmp
  export JAVA_TOOL_OPTIONS="-Djdk.net.unixdomain.tmpdir=$(cygpath -w "$PWD/build/jtmp")"
fi
python tooling/android/generate_mushaf_tables.py
cp pubspec.yaml pubspec.yaml.full
trap 'mv -f pubspec.yaml.full pubspec.yaml' EXIT
# Pages are downloaded and verified inside the app, as on the iPhone.
python -c 'from pathlib import Path; p=Path("pubspec.yaml"); s=p.read_bytes(); n=s.replace(b"    - assets/mushaf-vector/\r\n",b"").replace(b"    - assets/mushaf-vector/\n",b""); assert len(n)<len(s); p.write_bytes(n)'
flutter build apk --release --build-number "$1" --target-platform "${2:-android-arm64,android-arm}" \
  --dart-define=MUSHAF_REMOTE_PILOT=true --dart-define=MUSHAF_REMOTE_APPEARANCES=true \
  --dart-define=MUSHAF_MARKER_PREVIEW=true --dart-define=MUSHAF_AYAH_HIGHLIGHT=true --dart-define=MUSHAF_REVIEW_MARKS=true \
  --dart-define=FEEDBACK_ENDPOINT=https://recitation-feedback.fares-altaifi-it.workers.dev --dart-define=VOICE_ENDPOINT=https://moeen-voice.fares-altaifi-it.workers.dev
