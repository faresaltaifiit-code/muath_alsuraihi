# Tasmee sources

- Tilawa SDK 2.4.0, MIT: https://pub.dev/packages/tilawa_sdk/versions/2.4.0
- Tilawa V3 Lite weights by Tilawa, CC BY 4.0, downloaded by the SDK without alteration.
  Model card and training attributions: https://github.com/yazinsai/tilawa/blob/main/docs/model-card.md
  License: https://creativecommons.org/licenses/by/4.0/
- The locally displayed text is the original bundled Tanzil Uthmani text (Tanzil Project, https://tanzil.net).
  The generated JSON contains token positions and hashes only. Its input is the SDK's Tanzil-based ref-v3,
  attributed to Tanzil and quran-transcript in https://github.com/yazinsai/tilawa/blob/main/NOTICE.md.
- Regenerate from the verified official reference with
  python tooling/generate_tasmee_word_index.py path/to/ref-v3.json.
  Reference URL: https://tilawa.dev/v3/reference/ref-v3.json
- The SDK's optional telemetry is disabled. The app uses its live microphone session and stores only
  passage, timestamp, progress and confirmed review positions in local preferences.
