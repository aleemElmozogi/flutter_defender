part of '../../flutter_defender.dart';

extension _FlutterDefenderInit on FlutterDefender {
  Future<void> _performInit({
    required int otpBackgroundTimeoutSeconds,
    required int authenticatedBackgroundTimeoutSeconds,
    required bool enableForegroundCheck,
    required bool enableEmulatorDetectionRelease,
    required bool enableRootDetection,
    required bool enableProxyVpnDetection,
    required bool enableRaspDetection,
    required bool enableSecureStorageHelper,
    required bool clearSecureStorageOnLogout,
    required bool failClosedOnPlatformError,
    required bool ignoreScreenBlocking,
    required Widget Function(String message)? blockingScreenBuilder,
    required VoidCallback? onLogoutRequested,
    required VoidCallback? onRootDetected,
    required VoidCallback? onProxyOrVpnDetected,
    required VoidCallback? onTamperingDetected,
    required FlutterDefenderUiTheme uiTheme,
    required FlutterDefenderProtectionStyle protectionStyle,
    required double blurSigma,
    required Locale? blockingLocale,
    required String Function(BuildContext context, FlutterDefenderMessageId id)?
    messageResolver,
    required String Function(BuildContext context)? blockingTitleResolver,
  }) async {
    _runtime.initInFlight = true;
    try {
      _config = FlutterDefenderConfig.fromInit(
        otpBackgroundTimeoutSeconds: otpBackgroundTimeoutSeconds,
        authenticatedBackgroundTimeoutSeconds:
            authenticatedBackgroundTimeoutSeconds,
        enableForegroundCheck: enableForegroundCheck,
        enableEmulatorDetectionRelease: enableEmulatorDetectionRelease,
        enableRootDetection: enableRootDetection,
        enableProxyVpnDetection: enableProxyVpnDetection,
        enableRaspDetection: enableRaspDetection,
        enableSecureStorageHelper: enableSecureStorageHelper,
        clearSecureStorageOnLogout: clearSecureStorageOnLogout,
        failClosedOnPlatformError: failClosedOnPlatformError,
        ignoreScreenBlocking: ignoreScreenBlocking,
        blockingScreenBuilder: blockingScreenBuilder,
        onLogoutRequested: onLogoutRequested,
        onRootDetected: onRootDetected,
        onProxyOrVpnDetected: onProxyOrVpnDetected,
        onTamperingDetected: onTamperingDetected,
        uiTheme: uiTheme,
        protectionStyle: protectionStyle,
        blurSigma: blurSigma,
        blockingLocale: blockingLocale,
        messageResolver: messageResolver,
        blockingTitleResolver: blockingTitleResolver,
      );

      _platform.setCallbacks(
        FlutterDefenderPlatformCallbacks(
          onScreenshotDetected: _handleScreenshotDetected,
          onScreenCaptureChanged: _handleScreenCaptureChanged,
          onOverlayViolation: _handleOverlayViolation,
          onOverlayCleared: _handleOverlayCleared,
          onForegroundStateChanged: _handleForegroundStateChanged,
          onWindowFocusChanged: _handleWindowFocusChanged,
        ),
      );

      if (!_observerRegistered) {
        WidgetsBinding.instance.addObserver(this);
        _observerRegistered = true;
      }

      final pigeon.LifecycleSnapshot snapshot =
          await _safeLoadLifecycleSnapshot();
      final _PlatformResult<pigeon.NativeRuntimeState> runtimeStateResult =
          await _safeGetRuntimeState();

      _applyRuntimeState(runtimeStateResult.value);
      await _applyColdStartSnapshot(snapshot);
      _runtime.initialized = true;

      await _safeClearLifecycleSnapshot();
      await _syncProtection();
    } finally {
      _runtime.initInFlight = false;
    }
  }
}
