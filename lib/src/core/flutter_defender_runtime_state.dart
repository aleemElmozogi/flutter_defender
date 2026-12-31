import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ui/flutter_defender_message_id.dart';

enum DefenderBlockingSource {
  platformUnavailable,
  emulator,
  root,
  proxyVpn,
  tampering,
  overlay,
  screenCapture,
  screenshot,
  foreground,
}

enum FlutterDefenderGuardType { sensitive, otp }

class FlutterDefenderRuntimeState {
  final ValueNotifier<FlutterDefenderMessageId?> blockingMessageId =
      ValueNotifier<FlutterDefenderMessageId?>(null);

  bool initialized = false;
  bool initInFlight = false;
  bool isForeground = true;
  bool screenCaptureActive = false;
  bool emulatorBlocked = false;
  bool platformUnavailableBlocked = false;
  bool rootBlocked = false;
  bool proxyOrVpnBlocked = false;
  bool tamperingBlocked = false;
  bool rootCallbackEmitted = false;
  bool proxyVpnCallbackEmitted = false;
  bool tamperingCallbackEmitted = false;
  bool overlayViolationActive = false;
  bool isAuthenticated = false;
  bool protectionReady = false;
  bool nativeProtectionActive = false;

  /// Whether native protection may still be enabled. Set before enabling and
  /// cleared only after a successful disable so failed cleanup can be retried.
  bool nativeProtectionRequested = false;
  bool pendingColdStartOtpPop = false;
  bool inactivePrivacyShieldActive = false;
  bool windowFocusConcealActive = false;

  /// Number of trusted `runSystemPrompt` calls that have not completed.
  int pendingSystemPrompts = 0;

  /// Whether an app-requested system prompt currently explains a loss of
  /// active state or window focus.
  bool systemPromptTrusted = false;
  Timer? systemPromptSettleTimer;
  Timer? systemPromptDeadlineTimer;
  bool logoutTriggeredForCurrentBackground = false;
  int? pausedAtMs;
  Timer? temporaryBlockingTimer;
  DefenderBlockingSource? blockingSource;

  bool get hasPersistentBlockingSource =>
      blockingSource == DefenderBlockingSource.platformUnavailable ||
      blockingSource == DefenderBlockingSource.emulator ||
      blockingSource == DefenderBlockingSource.root ||
      blockingSource == DefenderBlockingSource.proxyVpn ||
      blockingSource == DefenderBlockingSource.tampering ||
      blockingSource == DefenderBlockingSource.overlay ||
      blockingSource == DefenderBlockingSource.screenCapture ||
      blockingSource == DefenderBlockingSource.foreground;

  bool get shouldConcealGuardedContent =>
      !protectionReady ||
      pendingColdStartOtpPop ||
      (!systemPromptTrusted &&
          (inactivePrivacyShieldActive || windowFocusConcealActive)) ||
      hasPersistentBlockingSource;

  /// Whether the app is inactive, unfocused, or out of the foreground.
  bool get isInterrupted =>
      inactivePrivacyShieldActive || windowFocusConcealActive || !isForeground;

  void cancelTimers() {
    temporaryBlockingTimer?.cancel();
    temporaryBlockingTimer = null;
  }

  void reset() {
    cancelTimers();
    systemPromptSettleTimer?.cancel();
    systemPromptSettleTimer = null;
    systemPromptDeadlineTimer?.cancel();
    systemPromptDeadlineTimer = null;
    pendingSystemPrompts = 0;
    systemPromptTrusted = false;
    initialized = false;
    initInFlight = false;
    isForeground = true;
    screenCaptureActive = false;
    emulatorBlocked = false;
    platformUnavailableBlocked = false;
    rootBlocked = false;
    proxyOrVpnBlocked = false;
    tamperingBlocked = false;
    rootCallbackEmitted = false;
    proxyVpnCallbackEmitted = false;
    tamperingCallbackEmitted = false;
    overlayViolationActive = false;
    isAuthenticated = false;
    protectionReady = false;
    nativeProtectionActive = false;
    nativeProtectionRequested = false;
    pendingColdStartOtpPop = false;
    inactivePrivacyShieldActive = false;
    windowFocusConcealActive = false;
    logoutTriggeredForCurrentBackground = false;
    pausedAtMs = null;
    blockingSource = null;
    blockingMessageId.value = null;
  }
}
