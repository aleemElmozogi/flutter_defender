import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'flutter_defender_localization_support.dart';
import 'flutter_defender_platform_interface.dart';
import 'l10n/flutter_defender_localizations.dart';
import 'src/core/flutter_defender_config.dart';
import 'src/core/flutter_defender_runtime_state.dart';
import 'src/native/flutter_defender_native.dart';
import 'src/platform/pigeon/defender_messages.g.dart' as pigeon;
import 'src/ui/blocking_screen.dart';
import 'src/ui/blur_scope.dart';
import 'src/ui/capture_backdrop.dart';
import 'src/ui/flutter_defender_message_id.dart';
import 'src/ui/flutter_defender_messages.dart';
import 'src/ui/flutter_defender_protection_style.dart';
import 'src/ui/flutter_defender_ui_theme.dart';

export 'flutter_defender_localization_support.dart';
export 'l10n/flutter_defender_localizations.dart';
export 'src/attestation/flutter_defender_attestation.dart';
export 'src/network/flutter_defender_request_signer.dart';
export 'src/ui/blocking_screen.dart';
export 'src/ui/flutter_defender_message_id.dart';
export 'src/ui/flutter_defender_messages.dart';
export 'src/ui/flutter_defender_protection_style.dart';
export 'src/ui/flutter_defender_ui_theme.dart';

part 'src/ui/flutter_defender_blocking_ui.dart';
part 'src/controller/flutter_defender_guard_management.dart';
part 'src/ui/flutter_defender_guard_widgets.dart';
part 'src/controller/flutter_defender_init.dart';
part 'src/controller/flutter_defender_platform_safety.dart';
part 'src/controller/flutter_defender_policy_blocking.dart';
part 'src/controller/flutter_defender_policy_sync.dart';
part 'src/controller/flutter_defender_system_prompt.dart';

class _GuardBinding {
  _GuardBinding({required this.type, required this.popRoute});

  final FlutterDefenderGuardType type;
  final VoidCallback popRoute;
}

class _DefenderNotifier extends ChangeNotifier {
  bool _notificationScheduled = false;

  void emit() {
    if (_notificationScheduled) {
      return;
    }
    // Guards can unregister during build or disposal. Keep policy/native
    // updates immediate, but rebuild listeners only after the tree is unlocked.
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _notificationScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notificationScheduled = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }
}

class _PendingInitRequest {
  _PendingInitRequest({
    required this.otpBackgroundTimeoutSeconds,
    required this.authenticatedBackgroundTimeoutSeconds,
    required this.enableForegroundCheck,
    required this.enableEmulatorDetectionRelease,
    required this.enableRootDetection,
    required this.enableProxyVpnDetection,
    required this.enableRaspDetection,
    required this.enableSecureStorageHelper,
    required this.clearSecureStorageOnLogout,
    required this.failClosedOnPlatformError,
    required this.ignoreScreenBlocking,
    required this.blockingScreenBuilder,
    required this.onLogoutRequested,
    required this.onRootDetected,
    required this.onProxyOrVpnDetected,
    required this.onTamperingDetected,
    required this.uiTheme,
    required this.protectionStyle,
    required this.blurSigma,
    required this.blockingLocale,
    required this.messageResolver,
    required this.blockingTitleResolver,
    required this.completer,
  });

  final int otpBackgroundTimeoutSeconds;
  final int authenticatedBackgroundTimeoutSeconds;
  final bool enableForegroundCheck;
  final bool enableEmulatorDetectionRelease;
  final bool enableRootDetection;
  final bool enableProxyVpnDetection;
  final bool enableRaspDetection;
  final bool enableSecureStorageHelper;
  final bool clearSecureStorageOnLogout;
  final bool failClosedOnPlatformError;
  final bool ignoreScreenBlocking;
  final Widget Function(String message)? blockingScreenBuilder;
  final VoidCallback? onLogoutRequested;
  final VoidCallback? onRootDetected;
  final VoidCallback? onProxyOrVpnDetected;
  final VoidCallback? onTamperingDetected;
  final FlutterDefenderUiTheme uiTheme;
  final FlutterDefenderProtectionStyle protectionStyle;
  final double blurSigma;
  final Locale? blockingLocale;
  final String Function(BuildContext context, FlutterDefenderMessageId id)?
  messageResolver;
  final String Function(BuildContext context)? blockingTitleResolver;
  final Completer<void> completer;
}

/// Coordinates native protection, runtime policy, and active guard widgets.
///
/// Call [init] once before `runApp`, then wrap sensitive UI in one of the guard
/// widgets. Calling [dispose] resets this singleton so it can be initialized
/// again, which is useful for tests and engine restarts.
class FlutterDefender with WidgetsBindingObserver implements Listenable {
  FlutterDefender._internal();

  static final FlutterDefender instance = FlutterDefender._internal();

  factory FlutterDefender() => instance;

  final FlutterDefenderRuntimeState _runtime = FlutterDefenderRuntimeState();
  final LinkedHashMap<Object, _GuardBinding> _activeGuards =
      LinkedHashMap<Object, _GuardBinding>();
  final _DefenderNotifier _notifier = _DefenderNotifier();
  late final CaptureBackdropController _captureBackdrop =
      CaptureBackdropController(
        (Uint8List? rgba, int width, int height) => _platform
            .setCaptureBackdrop(rgba: rgba, width: width, height: height),
      );

  FlutterDefenderConfig _config = const FlutterDefenderConfig();
  Future<void>? _initFuture;
  bool _isDrainingInit = false;
  _PendingInitRequest? _pendingInitRequest;
  bool _observerRegistered = false;
  int _syncGeneration = 0;
  Object _systemPromptEpoch = Object();
  DateTime Function() _nowProvider = DateTime.now;

  FlutterDefenderPlatform get _platform => FlutterDefenderPlatform.instance;

  /// True when [init] was called with `ignoreScreenBlocking`, meaning guarded
  /// content is never concealed, no blocking overlay is drawn, and native
  /// hardening is off.
  bool get screenBlockingIgnored => _config.ignoreScreenBlocking;

  bool get hasBlockingOverlay =>
      !screenBlockingIgnored &&
      _activeGuards.isNotEmpty &&
      _runtime.blockingMessageId.value != null;

  bool get shouldConcealGuardedContent =>
      !screenBlockingIgnored && _runtime.shouldConcealGuardedContent;

  @visibleForTesting
  void debugSetNowProvider(DateTime Function() provider) =>
      _nowProvider = provider;

  @visibleForTesting
  void debugResetNowProvider() => _nowProvider = DateTime.now;

  /// Initializes the protection policy and restores any lifecycle snapshot.
  ///
  /// Advanced root detection defaults on only in release mode. Proxy/VPN and
  /// RASP detection are explicit opt-ins. [onLogoutRequested] can run during
  /// this future, before `runApp`, when a persisted background timeout has
  /// expired, so the callback must be safe before navigator state exists.
  ///
  /// [pinBackgroundTimeoutSeconds] is a deprecated alias. When both timeout
  /// names are supplied, [authenticatedBackgroundTimeoutSeconds] wins.
  /// Set [failClosedOnPlatformError] to keep guarded content blocked whenever
  /// required native protection or signal calls fail.
  /// Set [ignoreScreenBlocking] for QA and automated testing. It disables
  /// concealment, the blocking screen, and native hardening: FLAG_SECURE / the
  /// iOS secure surface and, on Android, overlay hiding and obscured-touch
  /// filtering. Guarded content stays visible and interactive and screenshots
  /// are not blocked. Root, proxy/VPN and tampering detection and their callbacks
  /// still run, but on Android overlay violations and window focus changes are
  /// not reported while it is on. It is opt-in, defaults to `false` in every
  /// build mode, and should not be enabled in production builds.
  /// Set [protectionStyle] to [FlutterDefenderProtectionStyle.blur] to cover
  /// guarded content with a blur instead of a solid color. [BlockingScreen]
  /// becomes translucent on top of it, also when returned from a custom builder;
  /// other custom builders must leave their background transparent. iOS captures
  /// then show a blurred copy of the screen; Android captures stay black. The
  /// strength is [blurSigma] in logical pixels, at least 15. Lower values throw
  /// an [ArgumentError]. A blur still shows rough shapes and colors, so keep the
  /// default solid style when the layout itself is sensitive.
  Future<void> init({
    int otpBackgroundTimeoutSeconds = 60,
    int? authenticatedBackgroundTimeoutSeconds,
    @Deprecated(
      'Use authenticatedBackgroundTimeoutSeconds instead. '
      'This timeout applies to the authenticated session, not a specific PIN page.',
    )
    int? pinBackgroundTimeoutSeconds,
    bool enableForegroundCheck = true,
    bool enableEmulatorDetectionRelease = true,
    bool? enableRootDetection,
    bool? enableProxyVpnDetection,
    bool? enableRaspDetection,
    bool enableSecureStorageHelper = false,
    bool clearSecureStorageOnLogout = false,
    bool failClosedOnPlatformError = false,
    bool ignoreScreenBlocking = false,
    Widget Function(String message)? blockingScreenBuilder,
    VoidCallback? onLogoutRequested,
    VoidCallback? onRootDetected,
    VoidCallback? onProxyOrVpnDetected,
    VoidCallback? onTamperingDetected,
    FlutterDefenderUiTheme uiTheme = FlutterDefenderUiTheme.defaults,
    FlutterDefenderProtectionStyle protectionStyle =
        FlutterDefenderProtectionStyle.solid,
    double blurSigma = FlutterDefenderConfig.defaultBlurSigma,
    Locale? blockingLocale,
    String Function(BuildContext context, FlutterDefenderMessageId id)?
    messageResolver,
    String Function(BuildContext context)? blockingTitleResolver,
  }) {
    final int resolvedAuthenticatedBackgroundTimeoutSeconds =
        authenticatedBackgroundTimeoutSeconds ??
        pinBackgroundTimeoutSeconds ??
        120;
    final bool releaseEnabledByDefault = kReleaseMode;
    final Completer<void> completer = Completer<void>();
    if (_pendingInitRequest != null &&
        !_pendingInitRequest!.completer.isCompleted) {
      _pendingInitRequest!.completer.complete();
    }
    _pendingInitRequest = _PendingInitRequest(
      otpBackgroundTimeoutSeconds: otpBackgroundTimeoutSeconds,
      authenticatedBackgroundTimeoutSeconds:
          resolvedAuthenticatedBackgroundTimeoutSeconds,
      enableForegroundCheck: enableForegroundCheck,
      enableEmulatorDetectionRelease: enableEmulatorDetectionRelease,
      enableRootDetection: enableRootDetection ?? releaseEnabledByDefault,
      enableProxyVpnDetection: enableProxyVpnDetection ?? false,
      enableRaspDetection: enableRaspDetection ?? false,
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
      completer: completer,
    );

    final Future<void> future = completer.future;
    unawaited(_scheduleInitDrain());
    _initFuture = future;
    return future;
  }

  Future<void> _scheduleInitDrain() async {
    if (_isDrainingInit) {
      return;
    }
    _isDrainingInit = true;
    await _drainInitQueue();
  }

  Future<void> _drainInitQueue() async {
    try {
      while (_pendingInitRequest != null) {
        final _PendingInitRequest request = _pendingInitRequest!;
        _pendingInitRequest = null;
        try {
          await _performInit(
            otpBackgroundTimeoutSeconds: request.otpBackgroundTimeoutSeconds,
            authenticatedBackgroundTimeoutSeconds:
                request.authenticatedBackgroundTimeoutSeconds,
            enableForegroundCheck: request.enableForegroundCheck,
            enableEmulatorDetectionRelease:
                request.enableEmulatorDetectionRelease,
            enableRootDetection: request.enableRootDetection,
            enableProxyVpnDetection: request.enableProxyVpnDetection,
            enableRaspDetection: request.enableRaspDetection,
            enableSecureStorageHelper: request.enableSecureStorageHelper,
            clearSecureStorageOnLogout: request.clearSecureStorageOnLogout,
            failClosedOnPlatformError: request.failClosedOnPlatformError,
            ignoreScreenBlocking: request.ignoreScreenBlocking,
            blockingScreenBuilder: request.blockingScreenBuilder,
            onLogoutRequested: request.onLogoutRequested,
            onRootDetected: request.onRootDetected,
            onProxyOrVpnDetected: request.onProxyOrVpnDetected,
            onTamperingDetected: request.onTamperingDetected,
            uiTheme: request.uiTheme,
            protectionStyle: request.protectionStyle,
            blurSigma: request.blurSigma,
            blockingLocale: request.blockingLocale,
            messageResolver: request.messageResolver,
            blockingTitleResolver: request.blockingTitleResolver,
          );
          if (!request.completer.isCompleted) {
            request.completer.complete();
          }
        } catch (error, stackTrace) {
          if (!request.completer.isCompleted) {
            request.completer.completeError(error, stackTrace);
          }
        }
      }
    } finally {
      _isDrainingInit = false;
      if (_pendingInitRequest != null) {
        unawaited(_scheduleInitDrain());
      }
    }
  }

  /// Updates whether authenticated-session background timeout policy applies.
  void setAuthenticated(bool authenticated) {
    _runtime
      ..isAuthenticated = authenticated
      ..logoutTriggeredForCurrentBackground = false;
    if (!authenticated) {
      _runtime.pausedAtMs = null;
      if (_config.enableSecureStorageHelper &&
          _config.clearSecureStorageOnLogout) {
        unawaited(
          _safeSecureClearAll().catchError((Object _, StackTrace _) {
            // Keep setter signature synchronous; fail-fast semantics are enforced
            // in async timeout/logout paths and direct storage API calls.
          }),
        );
      }
    }
    unawaited(
      _persistLifecycleSnapshot(lastBackgroundedAtMs: _runtime.pausedAtMs),
    );
  }

  /// Runs [prompt], which shows a system prompt such as Face ID, Touch ID, or
  /// the Android fingerprint sheet, without blocking guarded content behind it.
  ///
  /// System prompts make the app inactive (iOS) or take its window focus
  /// (Android), which otherwise conceals guarded content. Wrap the call that
  /// shows the prompt:
  ///
  /// ```dart
  /// final bool ok = await FlutterDefender.instance.runSystemPrompt(
  ///   () => LocalAuthentication().authenticate(localizedReason: 'Sign in'),
  /// );
  /// ```
  ///
  /// Only the inactive, focus, and foreground checks are relaxed. Screenshot
  /// and recording protection, overlay hardening, and device-risk checks stay
  /// active. Normal concealment returns shortly after the prompt closes, even
  /// if [prompt] is still running, or at once if the app is backgrounded.
  ///
  /// The exception covers only the guards on screen when the call starts, so
  /// call it once the guarded screen is built. It ends when one of those guards
  /// leaves or another one appears, and at the latest 60 seconds after the
  /// prompt starts. On Android, session timeouts still count from an activity
  /// pause.
  ///
  /// While the prompt is showing, content is also not concealed for other
  /// inactive states, such as the iOS app switcher, so wrap only calls that
  /// actually show a system prompt.
  Future<T> runSystemPrompt<T>(Future<T> Function() prompt) async {
    final Object session = _beginSystemPrompt();
    try {
      return await prompt();
    } finally {
      _endSystemPrompt(session);
    }
  }

  /// Writes a value using the optional native secure-storage helper.
  Future<void> secureWrite({required String key, required String value}) async {
    if (!_config.enableSecureStorageHelper) {
      throw StateError(
        'Secure storage helper is disabled. Enable it with '
        'enableSecureStorageHelper: true in FlutterDefender.init().',
      );
    }
    await _safeSecureWrite(key: key, value: value);
  }

  /// Reads a value using the optional native secure-storage helper.
  Future<String?> secureRead(String key) async {
    if (!_config.enableSecureStorageHelper) {
      throw StateError(
        'Secure storage helper is disabled. Enable it with '
        'enableSecureStorageHelper: true in FlutterDefender.init().',
      );
    }
    return _safeSecureRead(key);
  }

  /// Deletes one value from the optional native secure-storage helper.
  Future<void> secureDelete(String key) async {
    if (!_config.enableSecureStorageHelper) {
      throw StateError(
        'Secure storage helper is disabled. Enable it with '
        'enableSecureStorageHelper: true in FlutterDefender.init().',
      );
    }
    await _safeSecureDelete(key);
  }

  /// Deletes every value owned by the native secure-storage helper.
  Future<void> secureClearAll() async {
    if (!_config.enableSecureStorageHelper) {
      throw StateError(
        'Secure storage helper is disabled. Enable it with '
        'enableSecureStorageHelper: true in FlutterDefender.init().',
      );
    }
    await _safeSecureClearAll();
  }

  @override
  void addListener(VoidCallback listener) => _notifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _notifier.removeListener(listener);

  /// Resets protection and lifecycle state while keeping the singleton reusable.
  void dispose() {
    if (_observerRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _observerRegistered = false;
    }
    _platform.setCallbacks(null);
    _activeGuards.clear();
    unawaited(
      _safeSetProtectionState(
        secureActive: false,
        overlayHardeningActive: false,
      ),
    );
    unawaited(_safeClearLifecycleSnapshot());
    _runtime.reset();
    _systemPromptEpoch = Object();
    _initFuture = null;
    _isDrainingInit = false;
    _pendingInitRequest = null;
    _nowProvider = DateTime.now;
    _notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_runtime.initialized) {
      return;
    }
    switch (state) {
      case AppLifecycleState.inactive:
        _setInactivePrivacyShield(active: _shouldShieldOnInactive);
        break;
      case AppLifecycleState.hidden:
        _revokeSystemPromptTrust();
        break;
      case AppLifecycleState.paused:
        _revokeSystemPromptTrust();
        _setInactivePrivacyShield(active: false);
        _recordBackgrounded();
        break;
      case AppLifecycleState.resumed:
        _setInactivePrivacyShield(active: false);
        unawaited(_handleAppResumed());
        break;
      case AppLifecycleState.detached:
        break;
    }
  }

  bool get _shouldShieldOnInactive =>
      defaultTargetPlatform == TargetPlatform.iOS;

  void _setInactivePrivacyShield({required bool active}) {
    if (_runtime.inactivePrivacyShieldActive == active) {
      return;
    }
    _runtime.inactivePrivacyShieldActive = active;
    _updateSystemPromptTrust();
    _notifyListeners();
  }

  /// Only iOS can show something other than black in place of secured content.
  void _syncCaptureBackdrop() {
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        _usesBlur &&
        _runtime.nativeProtectionActive) {
      _captureBackdrop.start(blurSigma: _config.blurSigma);
    } else {
      _captureBackdrop.stop();
    }
  }

  void _notifyListeners() {
    _syncCaptureBackdrop();
    _notifier.emit();
  }
}
