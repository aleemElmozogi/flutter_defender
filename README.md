# flutter_defender

Defense-in-depth security controls for sensitive Flutter screens on Android and
iOS.

Use `flutter_defender` to conceal guarded content, enforce lifecycle timeouts,
detect common device risks, and request server-verifiable platform attestation.
It is designed for finance, healthcare, identity, enterprise, and other apps
that handle sensitive data.

## Features

| Capability | Android | iOS |
| --- | --- | --- |
| Screenshot and recent-app protection | `FLAG_SECURE` | Secure native surface |
| Capture and focus-loss handling | Screenshot and lifecycle events | Screenshot, live capture, and immediate concealment |
| Guarded screens and scoped content | Yes | Yes |
| OTP and authenticated-session timeouts | Yes | Yes |
| Root / jailbreak, proxy / VPN, and RASP signals | Yes | Yes |
| Release emulator / simulator policy | Yes | Yes |
| Server-verifiable integrity | Play Integrity | App Attest |
| Optional secure storage | Keystore-backed | Keychain-backed |

> `flutter_defender` is a client-side security layer, not an authorization
> system. Runtime signals can be bypassed on a controlled device. Sensitive
> operations must still be authorized by a trusted backend; see
> [Platform attestation](doc/attestation.md).

## Installation

```yaml
dependencies:
  flutter_defender: ^0.8.0
```

Then run:

```bash
flutter pub get
```

## Quick start

Initialize the package once before `runApp`:

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_defender/flutter_defender.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FlutterDefender.instance.init(
    otpBackgroundTimeoutSeconds: 60,
    authenticatedBackgroundTimeoutSeconds: 120,
    onLogoutRequested: () {
      // Clear the session and return to a safe route.
    },
  );

  runApp(const MyApp());
}
```

Wrap sensitive UI directly—no route observer is required:

```dart
class StatementPage extends StatelessWidget {
  const StatementPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const FlutterDefenderSensitiveGuard(
      child: StatementView(),
    );
  }
}
```

Choose the guard that matches the content:

| Guard | Use it for |
| --- | --- |
| `FlutterDefenderSensitiveGuard` | A complete screen that should block on policy violations |
| `FlutterDefenderSecureContentGuard` | A sensitive region while the rest of the screen remains usable |
| `FlutterDefenderOtpGuard` | An OTP route that should close after its background timeout |

Both sensitive-content guards accept `placeholderBuilder` for a custom
concealment state. Native screenshot protection applies to the Android window
or shared iOS Flutter surface, even when only one Dart region is replaced.

Tell the package when authentication changes:

```dart
FlutterDefender.instance.setAuthenticated(true);  // After login.
FlutterDefender.instance.setAuthenticated(false); // During logout.
```

### Biometric prompts

Face ID, Touch ID, and the Android fingerprint sheet make the app inactive or
take its window focus, which conceals guarded content. To keep a guarded login
screen visible behind the prompt, wrap the call that shows it:

```dart
final bool ok = await FlutterDefender.instance.runSystemPrompt(
  () => LocalAuthentication().authenticate(localizedReason: 'Sign in'),
);
```

Screenshots and recordings stay blocked while the prompt is open. Normal
concealment returns about a second after the prompt closes, or at once if the
app is backgrounded. Until then, content is also visible in the iOS app
switcher, so wrap only calls that actually show a system prompt.

The exception covers only the guards on screen when the call starts. It ends as
soon as one of them leaves or another one appears, and at the latest 60 seconds
after the prompt starts, even if the call is still running.

## Configuration

Common `init` options:

| Option | Purpose | Default |
| --- | --- | --- |
| `otpBackgroundTimeoutSeconds` | Close an active OTP route after backgrounding | `60` |
| `authenticatedBackgroundTimeoutSeconds` | Request logout after an authenticated background timeout | `120` |
| `enableEmulatorDetectionRelease` | Block guarded release builds on emulators or simulators | `true` |
| `enableRootDetection` | Enable root or jailbreak indicators | Release: on; debug/profile: off |
| `enableProxyVpnDetection` | Block on proxy or VPN signals | `false` |
| `enableRaspDetection` | Block on debugger or hooking signals | `false` |
| `enableSecureStorageHelper` | Enable the optional storage API | `false` |
| `failClosedOnPlatformError` | Keep guarded content blocked after native protection errors | `false` |
| `protectionStyle` | Cover guarded content with a `solid` color or a strong `blur` | `solid` |
| `blurSigma` | Blur strength in logical pixels, at least `15` | `30` |
| `ignoreScreenBlocking` | Bypass concealment, blocking UI, and native hardening for QA/testing | `false` in every build mode |

Use `ignoreScreenBlocking: true` only for QA or automated testing. It allows
screenshots and disables Android overlay hiding and obscured-touch filtering.
Root, proxy/VPN, and tampering checks and their callbacks still run, as do
session timeouts. Android overlay and window-focus events are not reported
while native hardening is disabled. Keep this option off in production.

With `FlutterDefenderProtectionStyle.blur`, the blocking screen and the hidden
content placeholder blur the whole screen behind them;
`FlutterDefenderSecureContentGuard` blurs only its own area. `BlockingScreen` turns
translucent by itself, also inside your own builders; other custom widgets need
a transparent background for the blur to show. iOS screenshots and recordings
show a blurred copy of the page instead of black. Android screenshots stay
black, because `FLAG_SECURE` makes the system blank the window. A blur still
shows rough shapes and colors, so keep `solid` where the layout is sensitive.
Until native protection is active, or if it fails, content is hidden behind an
opaque cover instead of the blur.

```dart
await FlutterDefender.instance.init(
  protectionStyle: FlutterDefenderProtectionStyle.blur,
);
```

Callbacks such as `onRootDetected`, `onProxyOrVpnDetected`, and
`onTamperingDetected` let the host app record or react to policy events. UI can
be customized with `blockingScreenBuilder`, `uiTheme`, locale, and message
resolvers.

For every option and its behavior, see the
[API reference](https://pub.dev/documentation/flutter_defender/latest/).

## Platform setup

### Android release launch guard

Guarded widgets can block an emulator after Flutter starts. For stricter
release-only enforcement before Flutter starts, configure
`ReleaseEmulatorGuardActivity` as the app's only launcher activity.

This manifest edit must leave exactly one `MAIN`/`LAUNCHER` activity. Do not add
a second `.MainActivity` declaration—the merged manifest can otherwise produce
two app icons or leave a bypassable exported activity.

Follow the complete [Android release launch guard setup](doc/android-release-guard.md).

### Platform attestation

Use `FlutterDefenderAttestation` when a backend needs stronger evidence for a
sensitive operation:

- Android: Play Integrity standard tokens.
- iOS: App Attest key enrollment and assertions.
- Backend: verify the artifact, request binding, app identity, freshness, and
  platform verdict before authorizing the operation.

Follow the complete [platform attestation guide](doc/attestation.md).

## Optional security layers

Root/jailbreak detection, proxy/VPN detection, RASP, request signing, and secure
storage are opt-in or policy-driven layers. Their results have different trust
boundaries and failure behavior.

Read [Security layers and limitations](doc/security.md) before enabling them in
production.

## Blocking UI

The built-in blocking UI is full-screen and absorbs interaction. You may
replace its visible content while the package retains the modal barrier:

```dart
await FlutterDefender.instance.init(
  blockingScreenBuilder: (message) {
    return Center(child: Text(message));
  },
);
```

## Localization

Register the package delegates in the host app:

```dart
MaterialApp(
  localizationsDelegates: const [
    ...FlutterDefenderLocalizations.localizationsDelegates,
  ],
  supportedLocales: mergeFlutterDefenderSupportedLocales(
    const [Locale('en')],
  ),
);
```

Built-in locales: English, Arabic, French, and Spanish.

## Example

The [`example/`](example/) app demonstrates guards, lifecycle timeouts, policy
profiles, UI customization, advanced signals, and manual platform checks.

```bash
cd example
flutter run
```

## Documentation

- [Android release launch guard](doc/android-release-guard.md)
- [Platform attestation](doc/attestation.md)
- [Security layers and limitations](doc/security.md)
- [Development and release workflow](doc/development.md)
- [Changelog](CHANGELOG.md)

## License

Apache-2.0
