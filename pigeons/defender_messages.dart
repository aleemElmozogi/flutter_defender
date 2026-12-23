import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/platform/pigeon/defender_messages.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/src/main/kotlin/aleem/flutter/defender/DefenderMessages.g.kt',
    kotlinOptions: KotlinOptions(package: 'aleem.flutter.defender'),
    swiftOut:
        'ios/flutter_defender/Sources/flutter_defender/DefenderMessages.g.swift',
    swiftOptions: SwiftOptions(),
  ),
)
enum DefenderGuardKind { none, sensitive, otp }

class NativeRuntimeState {
  bool? isForeground;
  bool? isScreenCaptured;
  bool? isEmulator;
  bool? supportsOverlayHardening;
}

class LifecycleSnapshot {
  int? lastBackgroundedAtMs;
  bool? wasAuthenticated;
  DefenderGuardKind? activeGuardKind;
}

class AdvancedSecuritySignals {
  bool? rootedOrJailbroken;
  bool? proxyEnabled;
  bool? vpnEnabled;
  bool? debuggerAttached;
  bool? tamperingDetected;
  String? tamperingDetails;
}

@HostApi()
abstract class DefenderHostApi {
  void setProtectionState(bool secureActive, bool overlayHardeningActive);

  void setCaptureBackdrop(Uint8List? rgba, int width, int height);

  NativeRuntimeState getRuntimeState();

  @async
  AdvancedSecuritySignals getAdvancedSecuritySignals();

  @async
  void preparePlayIntegrity(int cloudProjectNumber);

  @async
  String requestPlayIntegrityToken(String requestHash);

  bool isAppAttestSupported();

  @async
  String generateAppAttestKey();

  @async
  Uint8List attestAppAttestKey(String keyId, Uint8List clientDataHash);

  @async
  Uint8List generateAppAttestAssertion(String keyId, Uint8List clientDataHash);

  @async
  void secureWrite(String key, String value);

  @async
  String? secureRead(String key);

  @async
  void secureDelete(String key);

  @async
  void secureClearAll();

  void saveLifecycleSnapshot(LifecycleSnapshot snapshot);

  LifecycleSnapshot loadLifecycleSnapshot();

  void clearLifecycleSnapshot();
}

@FlutterApi()
abstract class DefenderFlutterApi {
  void onScreenshotDetected();

  void onScreenCaptureChanged(bool active);

  void onOverlayViolation();

  void onOverlayCleared();

  void onForegroundStateChanged(bool active);

  void onWindowFocusChanged(bool hasFocus);
}
