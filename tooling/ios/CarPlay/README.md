# Build 257-B — native CarPlay foundation (not enabled)

Baseline: `6817cbfc2cb1aaf5d23b10d853d32715006e01d8` (Build 256).

Only new source files are introduced. No Info.plist, entitlements, CI, AppDelegate,
Dart player or phone interface has changed. Do not release or start a build from
this stage. The native files are deliberately not included in the Xcode target yet.

The scene declares four Arabic tabs using Apple list/tab templates. It accepts a
versioned snapshot with stable track identifiers (not display names), title without
recitation year, collection memberships, current/resume IDs and seconds. The list
view does not create its own audio player. Commands carry the selected collection,
so the future integration can retain the correct queue (especially offline).

Stage C must wire the single shared Flutter engine and PlayerProvider before
registering the native scene. The current app registers plugins only in
`didInitializeImplicitFlutterEngine`; creating an independent engine in the car
would risk duplicate plugin registration and audio players. The correct cold
launch/phone-scene coexistence must be validated with the actual Flutter SDK.
Use a readiness handshake and bounded, cancellable commands; only acknowledge
successful current requests; no delayed autoplay after a command expires. Publish
local catalog first; resolve real local downloads and bundled audio before remote
sources; preserve resume position and favorites. No request on connection alone.
Do not publish raw audio URLs or internal filenames to the vehicle's UI. Source
of truth for displayed titles remains SurahModel.displayName. Test reconnect,
notification taps, lock-screen commands, phone player, offline and cold launch.

Stage D adds duration suggestions and any further approved home shortcuts.
Stage E adds iOS SDK build, signing and end-to-end regression checks. Enable the
CarPlay scene and entitlement only after the integration is in place, keeping the
existing Flutter phone scene and widget group. No CI/commit/push without approval.

Portable data-contract tests (31 checks, including 114-item pagination):

```
swiftc tooling/ios/CarPlay/CarPlayCatalog.swift tooling/ios/CarPlay/tests/CarPlayCatalogTests.swift -o /tmp/muath-carplay-tests
/tmp/muath-carplay-tests
```

Linux Swift parsing is not an iOS SDK compilation or CarPlay simulator test.
