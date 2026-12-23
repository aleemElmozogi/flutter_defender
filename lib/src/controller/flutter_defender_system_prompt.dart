part of '../../flutter_defender.dart';

/// Time allowed for the app to become active again after a prompt closes, and
/// for a follow-up prompt (for example a Face ID retry) to appear.
const Duration _systemPromptSettleDuration = Duration(seconds: 1);

extension _FlutterDefenderSystemPrompt on FlutterDefender {
  /// Returns the epoch to pass to [_endSystemPrompt], so a prompt that outlives
  /// [FlutterDefender.dispose] cannot affect the next session.
  Object _beginSystemPrompt() {
    _cancelSystemPromptSettle();
    _runtime
      ..pendingSystemPrompts += 1
      ..systemPromptTrusted = true;
    return _systemPromptEpoch;
  }

  void _endSystemPrompt(Object epoch) {
    if (!identical(epoch, _systemPromptEpoch)) {
      return;
    }
    _runtime.pendingSystemPrompts -= 1;
    if (_runtime.pendingSystemPrompts > 0 || !_runtime.systemPromptTrusted) {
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
    _runtime.systemPromptTrusted = false;
    if (_runtime.isInterrupted) {
      _recomputeBlockingState();
      _notifyListeners();
    }
  }
}
