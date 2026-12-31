# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Added `FlutterDefender.runSystemPrompt(...)`. Wrap calls that show Face ID, Touch ID, or the Android fingerprint sheet so guarded content behind the prompt is not concealed or replaced by the blocking screen. Screenshot, recording, overlay, and device-risk protection stay active. Normal concealment returns once the prompt closes, the app is backgrounded, the guards on screen change, or 60 seconds pass.
- Added `protectionStyle` and `blurSigma` to `FlutterDefender.init`. The `blur` style covers guarded content with a strong blur instead of a solid color, and iOS captures show a blurred copy of the screen instead of black. Android captures stay black. The default remains `solid`.
- Added `FlutterDefenderPlatform.setCaptureBackdrop`. Classes that `implement` the platform interface instead of extending it must add this method.

### Fixed

- `BlockingScreen` no longer shows yellow underlines and a fallback font when a guard wraps a whole page outside any `Material` or `Scaffold`.
- iOS VoiceOver can reach the content of guarded screens again. The secure surface no longer reports itself as a single accessibility element.

## [0.8.0] - 2026-11-04

### Added

- Added opt-in `ignoreScreenBlocking` initialization and `screenBlockingIgnored` state for QA and automated testing. The bypass disables concealment, blocking UI, and native hardening while retaining device-risk callbacks and session timeouts. It defaults to `false` in every build mode.

### Fixed

- Guard removal during build or disposal now defers listener notifications until the widget tree is unlocked.
- Android activity teardown checks the OS version before resolving the Android 14 screen-capture callback type, preventing a crash on older devices.
- Guard registration now applies route changes and disposal requested while native protection is still being enabled, without leaving stale guard tokens behind.
- Guards created inactive can register when they become active, and guards that leave and return during registration retain protection.
- Switching the bypass on or removing the last guard disables pending native enables. Failed native disables are retried on later protection synchronization.
- Restored the lifecycle regression tests to the test entry point after merging the guard changes.

### Tests

- Added regression coverage for guard registration races, inactive guard activation, bypass transitions, failed native-disable recovery, and pre-Android 14 callback compatibility.
- Expanded the example integration test to navigate sensitive and OTP routes and toggle the bypass on an active guarded screen, scrolling to lazy-built actions before using them.

### Development

- Pinned Java 17 for Android unit tests in CI and release verification.
- Release automation now dispatches publishing with the workflow token without requiring a personal access token.

## [0.7.0] - 2026-08-31

### Added

- Added server-verifiable Play Integrity standard-token preparation and request APIs for Android.
- Added App Attest availability, key generation, key attestation, and assertion APIs for iOS.
- Documented the backend verification boundary, challenge binding, platform configuration, retry behavior, and key lifecycle.

### Changed

- Reorganized the package documentation around a concise quick start with focused guides for Android launch protection, attestation, security boundaries, and release maintenance.
- Split the iOS plugin implementation into focused detector, secure-storage, secure-surface, attestation, and plugin-wiring files.
- Kept Pigeon outputs committed for package consumers, marked them as generated for code review, and added a reproducible generation command plus CI drift checks.

### Security

- Play Integrity request hashes are validated against Google's 500-byte limit, stale concurrent warm-ups cannot replace the latest provider, and invalid providers are discarded before reuse.
- App Attest inputs and returned keys, attestations, and assertions are validated before crossing the public API boundary.

### Tests

- Added Dart facade coverage and Android provider tests for validation, concurrent warm-ups, invalid-provider recovery, and empty artifacts.

## [0.6.2] - 2026-08-31

### Fixed

- Android emulator classification now recognizes MEmu identities exposed through `MEmu`, `Microvirt`, and `vbox86` build properties in both Kotlin and native detection paths.
- The Android launcher-guard setup now keeps the Flutter target activity non-exported and documents the direct-launch bypass risk.

### Tests

- Added Kotlin and native C++ regression coverage for MEmu, standard Android Virtual Device, and physical-device build identities.
- Configured the example app to exercise the native launcher guard with exactly one launcher activity.

## [0.6.1] - 2026-07-17

### Fixed

- Android overlay protection now clears a transient obscured-touch violation after the native window confirms an unobscured touch, so guarded content no longer remains blocked until its guard is closed and reopened. Confirmed obscured touches remain blocked.
- Full Android obscuration still blocks immediately, while transient partial obscuration from trusted system UI such as camera privacy indicators is silently rejected and escalates only if it remains present on a later gesture beyond the confirmation window.
- The default blocking screen now scrolls within short or otherwise constrained guards instead of overflowing vertically.

### Tests

- Added native and Flutter regressions for overlay-violation recovery, camera privacy indicator handling, persistent partial obscuration, and constrained blocking-screen layout.

## [0.6.0] - 2026-07-15

### Changed

- Advanced platform signals now return a fresh background-queue collection, native FFI probes run off the Dart UI isolate, and runtime/advanced state requests run concurrently.
- Regenerated Pigeon bindings with the locked generator version and declared their `meta` runtime dependency explicitly.
- Android encrypted preferences and iOS Keychain operations now run on native background queues.
- iOS Keychain updates now reapply `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` to existing entries.
- The current `authenticatedBackgroundTimeoutSeconds` option now takes precedence when the deprecated `pinBackgroundTimeoutSeconds` alias is also supplied.
- Kotlin and C++ Android root indicators now share KernelSU, APatch, and legacy `su` paths, with parity enforced in CI.
- Added opt-in `failClosedOnPlatformError` policy with a localized protection-unavailable blocking state; default behavior remains fail-open for compatibility. This adds `FlutterDefenderMessageId.protectionUnavailable`, so exhaustive `switch` statements over `FlutterDefenderMessageId` need a new case.
- Android window-focus loss while a guard is active now conceals guarded content through a dedicated focus signal instead of a synthetic foreground transition; it no longer starts background timeouts or shows the `foregroundRequired` blocking screen. Timeouts remain tied to actual activity pause/resume.

### Fixed

- Android trusted system prompts, including biometric authentication, no longer trigger the `foregroundRequired` blocking message or background timeouts when they only take window focus, including on guarded screens; guarded content is concealed until focus returns.
- Confirmed obscured-touch violations now retain the `overlaysBlocked` message even if the app also reports a foreground transition.
- Inactive lifecycle transitions no longer start authenticated or OTP background timeouts before the app is actually paused.
- The first guarded screen no longer consumes an initial all-false advanced-signal cache.
- OTP timeout callbacks no longer pop an unrelated route when the guarded route is not current, and disposed guards ignore delayed pop callbacks.

### Documentation

- Documented cold-start logout callback timing, native channel failure behavior, lifecycle snapshot storage, and request-signing replay requirements.
- Added public API dartdoc for initialization, guard widgets, secure storage, and request signing.

### Tests

- Added Android lifecycle tracking and Dart message-priority regressions for trusted system prompts, overlays, and actual background transitions.
- Added request-signer unit coverage and RFC 4231 HMAC-SHA256 known-answer tests enforced in CI.
- The publish workflow now reruns the full analyze/test gate and verifies the release tag matches `pubspec.yaml` before publishing to pub.dev.

## [0.5.0] - 2026-07-07

### Added

- Added `FlutterDefenderSecureContentGuard` for concealing bounded sensitive regions such as cards, panels, and containers without rendering a route-level blocking screen.
- Added `FlutterDefenderConcealmentPlaceholder` and `placeholderBuilder` support so guarded content can show themed replacement UI while concealed.
- Added native iOS secure-surface wiring so the Flutter root view is wrapped in a secure text-entry backed container while guarded content is active through `setProtectionState(secureActive:)`.
- Added iOS Swift Package Manager support while keeping CocoaPods support.
- Added localized `protectedContentHidden` blocking message text for English, Arabic, Spanish, and French.

### Changed

- `FlutterDefenderSensitiveGuard` now replaces concealed content with a `FlutterDefenderUiTheme`-styled placeholder when no explicit blocking overlay is active.
- Guarded children are now hidden behind all active blocking overlays, including custom blocking builders.
- Documentation now clarifies that native screenshot protection is window/root-surface level on Android and iOS, even when using the scoped Dart content guard.
- Documented that `enableRaspDetection` blocks guarded content when a debugger is attached, including during debug tooling sessions where the flag is forced on.
- `enableProxyVpnDetection` and `enableRaspDetection` now default to `false` in every build mode and must be enabled explicitly.
- Kept compatibility with Dart `>=3.10.1 <4.0.0` and Flutter `>=3.35.0`.

### Tests

- Added widget coverage for iOS inactive concealment placeholders and scoped secure-content concealment.
- Verified `flutter analyze`, `flutter test`, and iOS simulator debug build.

## [0.4.0] - 2026-05-24

### Added

- Added a native C++ FFI core for debugger, root/jailbreak, emulator, and hooking-artifact signals.
- Added native HMAC-SHA256 request signing through `FlutterDefenderRequestSigner`.
- Added Android CMake packaging for `libflutter_defender.so`.
- Added iOS Podspec source inclusion for the native C++ core.

### Changed

- RASP signals now merge native C++ checks with the existing platform detector fallback.
- Android native builds no longer pin a specific CMake patch version.

### Tests

- Verified `flutter analyze`, `flutter test`, Android debug APK build, Android release APK build, and the native HMAC-SHA256 test vector.

## [0.3.0] - 2026-05-16

### Added

- Added `ReleaseEmulatorGuardActivity` for Android apps that need non-debuggable release APKs blocked before Flutter starts on emulators.
- Added optional Android manifest metadata for native release-emulator blocker title, subtitle, message, and button text.
- Added package consumer keep rules for the Android release-emulator guard and detector classes, plus R8 warning suppression for annotation-only Tink references from `androidx.security:security-crypto`.
- Documented Android launch-guard setup, Android install-vs-launch enforcement, and iOS simulator release tooling prevention.
- Added iOS screen connect/disconnect observers so capture state is refreshed when mirrored or external screens are attached or removed.
- Added broader iOS jailbreak and runtime-tampering indicators for Frida/Gadget artifacts, injected DYLD environment variables, suspicious runtime classes, and known instrumentation dylibs.

### Changed

- Android release-emulator launch blocking is package-owned; host apps only need a launcher manifest handoff.
- Android guarded-screen overlay hardening now reports `supportsOverlayHardening: false` after `setHideOverlayWindows(...)` is unavailable.
- Android security signal refresh is isolated from detector exceptions and executor shutdown races.
- Android root `su` probing now has a timeout and cleans up its spawned process.
- iOS live capture detection now checks all connected screens instead of only `UIScreen.main`.
- iOS secure-storage writes now update existing Keychain items in place before adding new items.

### Fixed

- Fixed Android plugin registration so `Window.setHideOverlayWindows(...)` `SecurityException`s do not prevent `flutter_defender` registration.
- Fixed Android screenshot callback registration/unregistration so platform callback failures do not crash plugin setup or teardown.
- Fixed stale UI-thread protection updates from applying after an activity detach/rebind.
- Fixed Android release guard target-activity failures to show a native configuration error instead of crashing.
- Fixed iOS secure-storage writes so a failed add cannot remove an existing value first.

### Tests

- Verified `flutter analyze`, `flutter test`, Android release APK build, iOS simulator debug build, and Android release emulator launch blocking.

## [0.2.4] - 2026-05-12

### Fixed

- Fixed `authenticatedBackgroundTimeoutSeconds` and `otpBackgroundTimeoutSeconds` so timeout handling fires at the configured boundary instead of requiring an extra second.
- Fixed Android resume handling so `hidden -> inactive -> resumed` does not overwrite the original background timestamp and prevent authenticated logout or OTP dismissal.
- Fixed native foreground callback timeout handling so Android foreground/focus transitions apply the same background-timeout policy.
- Fixed Android VPN detection to avoid crashing host apps when network-state access is unavailable.

### Tests

- Added regression coverage for authenticated timeout, OTP timeout, Android resume lifecycle ordering, native foreground callbacks, and cold-start timeout behavior.

## [0.2.2] - 2026-04-20

### Added

- Test coverage for hardening behavior:
  - secure storage fail-fast error propagation
  - cold-start authenticated-timeout secure-clear parity
  - concurrent `init()` latest-wins behavior

### Changed

- Update `environment.sdk` constraint to include an upper bound (`>=3.10.1 <4.0.0`).
- `FlutterDefender.init()` is now serialized and deterministic under repeated calls (latest-wins).
- Init lifecycle handling is exception-safe (`initInFlight` reset via `finally`) and observer registration is idempotent.
- Advanced security detections (root/proxy-vpn/rasp) now run asynchronously on native background execution paths and return cached snapshots quickly to Dart.
- Secure storage operations now follow fail-fast semantics for platform failures (write/read/delete/clear).
- Authenticated-timeout logout handling now applies secure-storage clearing consistently across resume-time and cold-start paths.
- Android plugin lifecycle cleanup removed unused mutable context state and tightened detector/cache lifecycle.

### Fixed

- Eliminated silent secure-storage failure paths where operations previously appeared successful despite native errors.
- Removed timeout-behavior drift between cold-start and resume-time authenticated logout flows.

## [0.2.1] - 2026-04-19

### Added

- Optional root/jailbreak detection layer with `enableRootDetection` and `onRootDetected`.
- Optional proxy/VPN detection layer with `enableProxyVpnDetection` and `onProxyOrVpnDetected`.
- Optional basic RASP checks (debugger/hooking) with `enableRaspDetection` and `onTamperingDetected`.
- Optional secure storage helper (`secureWrite`, `secureRead`, `secureDelete`, `secureClearAll`) with `enableSecureStorageHelper`.
- Optional secure-storage lifecycle cleanup via `clearSecureStorageOnLogout`.
- New blocking message IDs and localized strings for root/jailbreak, proxy/VPN, and tampering detections.

### Changed

- Moved the package to explicit guarded screens with `FlutterDefenderSensitiveGuard` and `FlutterDefenderOtpGuard`.
- Replaced the old ad hoc channel API with generated Pigeon messages.
- Reworked Android overlay handling to use window hardening and obscured-touch interception instead of overlay-permission checks.
- Persisted OTP/session background timeout state across process death.
- Rebuilt the example app and README around the new guard-based API.
- Added iOS privacy concealment while guarded routes are inactive, and documented it separately from true overlay protection.
- Expanded the example app into a configuration profile lab for UI customization and policy toggles.
- Added GitHub Actions workflows for PR/main CI, release tag creation on version bumps, and tag-triggered pub.dev publishing.

## [0.2.0] - 2026-04-19

### Added

- `FlutterDefenderSensitiveGuard` for secure guarded routes.
- `FlutterDefenderOtpGuard` for OTP-only timeout popping.
- Pigeon-generated Dart, Kotlin, and Swift platform bridge.
- Native lifecycle snapshot persistence on Android and iOS.
- Full-screen barrier enforcement for all blocking states, including custom builders.

### Changed

- **Breaking:** Removed route-observer based protection and route-name configuration.
- **Breaking:** `FlutterDefender.init` now configures policy only; guarded screens are declared with widgets.
- **Breaking:** Removed the old method-channel query API from the public surface.
- Android now applies overlay hardening instead of checking `Settings.canDrawOverlays`.
- Documentation now explicitly describes iOS screenshot and overlay limitations.

### Fixed

- Closed the first-frame leak where secure-window protection used to apply after navigation.
- Stopped custom blocking builders from accidentally allowing interaction with the guarded UI.
- Ensured background timeout state is enforced after cold launch.
- Fixed guard registration so covered routes stop leaking protection onto later non-guarded screens.
- Fixed guard layout so protected content can be used inside bottom sheets and other unconstrained containers.

## [0.0.1] - 2026-04-12

### Added

- Flutter plugin `flutter_defender` for Android and iOS with method-channel bridge.
- Route-aware Android `FLAG_SECURE` toggling for configured sensitive routes.
- `FlutterDefenderNavigatorObserver` and `FlutterDefender.init` / `dispose` lifecycle.
- Blocking overlay for policy violations (overlay permission, screen capture, foreground check, release-mode emulator) and temporary overlay for screenshot attempts where supported.
- Background timeout handling: OTP route pop and optional authenticated-route logout callback.
- Generated localizations (ARB): English, Spanish, French, Arabic; `flutter gen-l10n` via `l10n.yaml`.
- `FlutterDefenderUiTheme` for default `BlockingScreen` styling; optional `blockingScreenBuilder`.
- Localization integration helpers: `mergeFlutterDefenderSupportedLocales`, optional `blockingLocale` (`Localizations.override`), optional `messageResolver` / `blockingTitleResolver`.
- Example app with locale switching and blocking UI preview.
- `README.md`, `LICENSE` (Apache-2.0), and `.gitignore` coverage for package and example.
- GitHub Actions workflow to run package and example `flutter test` on pull requests and pushes to `main` / `master`.
