part of '../../flutter_defender.dart';

/// Time allowed for the app to become active again after a prompt closes, and
/// for a follow-up prompt (for example a Face ID retry) to appear.
const Duration _systemPromptSettleDuration = Duration(seconds: 1);

/// Longest time guarded content can stay visible behind a prompt. Counted from
/// the prompt's start; retries, focus changes, and overlapping prompts never
/// extend it.
const Duration _systemPromptMaxDuration = Duration(seconds: 60);

extension _FlutterDefenderSystemPrompt on FlutterDefender {
  /// Returns the epoch to pass to [_endSystemPrompt], so a prompt that outlives
  /// its trust, or [FlutterDefender.dispose], cannot affect a later prompt.
  Object _beginSystemPrompt() {
    _cancelSystemPromptSettle();
    _runtime
      ..pendingSystemPrompts += 1
      ..systemPromptTrusted = true
      ..systemPromptDeadlineTimer ??= Timer(
        _systemPromptMaxDuration,
        _revokeSystemPromptTrust,
      );
    return _systemPromptEpoch;
  }

  void _endSystemPrompt(Object epoch) {
    if (!identical(epoch, _systemPromptEpoch)) {
      return;
    }
    _runtime.pendingSystemPrompts -= 1;
    if (_runtime.pendingSystemPrompts > 0) {
      return;
    }
    if (_runtime.isInterrupted) {
      // The result usually arrives before the app is active again.
      _startSystemPromptSettle();
    } else {
      _revokeSystemPromptTrust();
    }
  }

  /// Call after any change to the inactive, focus, or foreground state.
  void _updateSystemPromptTrust() {
    if (!_runtime.systemPromptTrusted) {
      return;
    }
    if (!_runtime.isInterrupted) {
      _startSystemPromptSettle();
    } else if (_runtime.pendingSystemPrompts > 0) {
      _cancelSystemPromptSettle();
    }
  }

  /// Trust belongs to the guards that were on screen when the prompt started,
  /// so it ends when one of them leaves or another one appears.
  void _handleGuardedScreenChanged() => _revokeSystemPromptTrust();

  void _startSystemPromptSettle() {
    _cancelSystemPromptSettle();
    _runtime.systemPromptSettleTimer = Timer(
      _systemPromptSettleDuration,
      _revokeSystemPromptTrust,
    );
  }

  void _cancelSystemPromptSettle() {
    _runtime.systemPromptSettleTimer?.cancel();
    _runtime.systemPromptSettleTimer = null;
  }

  void _revokeSystemPromptTrust() {
    _cancelSystemPromptSettle();
    if (!_runtime.systemPromptTrusted) {
      return;
    }
    _runtime.systemPromptDeadlineTimer?.cancel();
    _runtime
      ..systemPromptDeadlineTimer = null
      ..pendingSystemPrompts = 0
      ..systemPromptTrusted = false;
    _systemPromptEpoch = Object();
    if (!_runtime.isForeground && _runtime.pausedAtMs == null) {
      // The prompt no longer explains why the app is inactive.
      _recordBackgrounded();
    }
    if (_runtime.isInterrupted) {
      _recomputeBlockingState();
      _notifyListeners();
    }
  }
}
