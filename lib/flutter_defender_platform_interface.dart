import 'package:flutter/foundation.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'src/platform/pigeon/defender_messages.g.dart';
import 'src/platform/pigeon_flutter_defender_platform.dart';

typedef FlutterDefenderBoolCallback = void Function(bool value);

class FlutterDefenderPlatformCallbacks {
  const FlutterDefenderPlatformCallbacks({
    this.onScreenshotDetected,
    this.onScreenCaptureChanged,
    this.onOverlayViolation,
    this.onOverlayCleared,
    this.onForegroundStateChanged,
    this.onWindowFocusChanged,
  });

  final VoidCallback? onScreenshotDetected;
  final FlutterDefenderBoolCallback? onScreenCaptureChanged;
  final VoidCallback? onOverlayViolation;
  final VoidCallback? onOverlayCleared;
  final FlutterDefenderBoolCallback? onForegroundStateChanged;

  /// Focus-only interruptions reported while a guard is active, such as a
  /// biometric prompt window taking focus without pausing the activity.
  final FlutterDefenderBoolCallback? onWindowFocusChanged;
}

abstract class FlutterDefenderPlatform extends PlatformInterface {
  FlutterDefenderPlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterDefenderPlatform _instance = PigeonFlutterDefenderPlatform();

  static FlutterDefenderPlatform get instance => _instance;

  static set instance(FlutterDefenderPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> setProtectionState({
    required bool secureActive,
    required bool overlayHardeningActive,
  });

  /// Sets the image iOS shows in captures in place of secured content, as raw
  /// RGBA bytes. Null clears it. Platforms without support ignore the call.
  Future<void> setCaptureBackdrop({
    required Uint8List? rgba,
    required int width,
    required int height,
  }) async {}

  Future<NativeRuntimeState> getRuntimeState();

  Future<AdvancedSecuritySignals> getAdvancedSecuritySignals();

  Future<void> preparePlayIntegrity(int cloudProjectNumber);

  Future<String> requestPlayIntegrityToken(String requestHash);

  Future<bool> isAppAttestSupported();

  Future<String> generateAppAttestKey();

  Future<Uint8List> attestAppAttestKey({
    required String keyId,
    required Uint8List clientDataHash,
  });

  Future<Uint8List> generateAppAttestAssertion({
    required String keyId,
    required Uint8List clientDataHash,
  });

  Future<void> secureWrite({required String key, required String value});

  Future<String?> secureRead(String key);

  Future<void> secureDelete(String key);

  Future<void> secureClearAll();

  Future<void> saveLifecycleSnapshot(LifecycleSnapshot snapshot);

  Future<LifecycleSnapshot> loadLifecycleSnapshot();

  Future<void> clearLifecycleSnapshot();

  void setCallbacks(FlutterDefenderPlatformCallbacks? callbacks);
}
