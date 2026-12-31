part of '../../flutter_defender.dart';

/// Builds the replacement content shown while a guarded subtree is concealed.
typedef FlutterDefenderConcealmentBuilder =
    Widget Function(BuildContext context);

/// Default replacement UI shown while protected content is concealed.
class FlutterDefenderConcealmentPlaceholder extends StatelessWidget {
  const FlutterDefenderConcealmentPlaceholder({
    required this.message,
    super.key,
    this.title,
    this.theme = FlutterDefenderUiTheme.defaults,
    this.compact = false,
  });

  final String message;
  final String? title;
  final FlutterDefenderUiTheme theme;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      return BlockingScreen(message: message, title: title, theme: theme);
    }

    final Color foregroundColor =
        theme.bodyStyle.color ?? const Color(0xFFD0D8E3);
    final TextStyle titleStyle = theme.titleStyle.copyWith(
      fontSize: (theme.titleStyle.fontSize ?? 22).clamp(14, 17).toDouble(),
    );
    final TextStyle bodyStyle = theme.bodyStyle.copyWith(
      fontSize: (theme.bodyStyle.fontSize ?? 16).clamp(12, 14).toDouble(),
      height: 1.35,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: BlurScope.backgroundOf(context, theme.cardColor),
        borderRadius: BorderRadius.circular(theme.logoCardBorderRadius),
        border: Border.all(color: theme.cardBorderColor),
      ),
      child: Padding(
        padding: EdgeInsets.all(theme.cardPadding),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.visibility_off_outlined,
                    color: foregroundColor,
                    size: 28,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title ?? FlutterDefenderMessages.blockingTitleFor(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: titleStyle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: bodyStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

abstract class _FlutterDefenderGuardState<T extends StatefulWidget>
    extends State<T> {
  final Object _token = Object();
  bool _registrationReady = false;
  bool _guardRegistered = false;
  bool _guardWanted = false;
  Future<void>? _guardSync;
  bool? _lastShouldGuard;

  /// Always shown; its child is empty until the screen has to be covered, as
  /// the controller must not change during build.
  final OverlayPortalController _fullScreenCover = OverlayPortalController()
    ..show();

  FlutterDefender get defender => FlutterDefender.instance;

  FlutterDefenderGuardType get guardType;

  Widget get guardedChild;

  FlutterDefenderConcealmentBuilder? get concealmentBuilder => null;

  bool get showsBlockingOverlay => true;

  void _requestGuard(bool wanted) {
    if (_guardWanted != wanted) {
      _guardWanted = wanted;
      defender._handleGuardedScreenChanged();
    }
    // A drain with nothing to do finishes synchronously, so starting one here
    // would leave its completed future in _guardSync and block later drains.
    if (_guardSync == null && _guardRegistered != _guardWanted) {
      _guardSync = _drainGuardRequests();
    }
  }

  /// Runs register/unregister calls one at a time until the defender matches
  /// the latest request, so a dispose or route change made while a
  /// registration is still pending is applied once it completes.
  Future<void> _drainGuardRequests() async {
    try {
      while (_guardRegistered != _guardWanted) {
        if (_guardWanted) {
          await defender.registerGuard(
            token: _token,
            type: guardType,
            popRoute: _popCurrentRoute,
          );
          _guardRegistered = true;
        } else {
          _guardRegistered = false;
          await defender.unregisterGuard(_token);
        }
        if (mounted) {
          setState(() {
            _registrationReady = _guardRegistered;
          });
        }
      }
    } finally {
      _guardSync = null;
    }
  }

  void _popCurrentRoute() {
    if (!mounted) {
      return;
    }
    final ModalRoute<dynamic>? route = ModalRoute.of(context);
    if (route == null) {
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.maybePop();
      return;
    }
    navigator.removeRoute(route);
  }

  @override
  void dispose() {
    _requestGuard(false);
    super.dispose();
  }

  void _syncGuardRegistration(bool shouldGuard) {
    if (_lastShouldGuard == shouldGuard) {
      return;
    }
    _lastShouldGuard = shouldGuard;
    _requestGuard(shouldGuard);
  }

  @override
  Widget build(BuildContext context) {
    final ValueListenable<TickerModeData> tickerModeNotifier =
        TickerMode.getValuesNotifier(context);

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[defender, tickerModeNotifier]),
      builder: (BuildContext context, Widget? child) {
        final bool isRouteCurrent = ModalRoute.isCurrentOf(context) ?? true;
        final bool isRouteActiveInTree = tickerModeNotifier.value.enabled;
        final bool shouldGuard = isRouteCurrent && isRouteActiveInTree;
        _syncGuardRegistration(shouldGuard);
        final bool concealContent =
            !defender.screenBlockingIgnored &&
            shouldGuard &&
            (!_registrationReady ||
                defender.shouldConcealGuardedContent ||
                defender.hasBlockingOverlay);
        final bool blurContent = _registrationReady && defender._canBlurContent;
        final Widget protectedChild = AbsorbPointer(
          absorbing: concealContent,
          child: ExcludeSemantics(
            excluding: concealContent,
            child: Opacity(
              // The blur is drawn from the content below it.
              opacity: concealContent && !blurContent ? 0 : 1,
              child: guardedChild,
            ),
          ),
        );
        final bool showPlaceholder =
            concealContent &&
            (!showsBlockingOverlay || !defender.hasBlockingOverlay);
        final Widget? cover = showPlaceholder
            ? AbsorbPointer(
                child: defender.buildConcealmentPlaceholder(
                  context,
                  compact: !showsBlockingOverlay,
                  blurContent: blurContent,
                  builder: concealmentBuilder,
                ),
              )
            : showsBlockingOverlay && defender.hasBlockingOverlay
            ? defender.buildBlockingOverlay(context, blurContent: blurContent)
            : null;
        // A blur that ends at the guard's edges leaves a visible frame when the
        // guard sits inside page padding or below an app bar. Covering the
        // screen while protection is still starting would flash over the route
        // transition, so that short step, like the solid style, stays within the
        // guard.
        final bool canCoverScreen =
            defender._usesBlur &&
            showsBlockingOverlay &&
            Overlay.maybeOf(context, rootOverlay: true) != null;
        final bool coverScreen = canCoverScreen && blurContent;
        return Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            protectedChild,
            if (cover != null && !coverScreen) Positioned.fill(child: cover),
            if (canCoverScreen)
              Positioned.fill(
                key: const ValueKey<String>('fullScreenCover'),
                child: OverlayPortal(
                  overlayLocation: OverlayChildLocation.rootOverlay,
                  controller: _fullScreenCover,
                  overlayChildBuilder: (_) => coverScreen && cover != null
                      ? cover
                      : const SizedBox.shrink(),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Protects a sensitive route and can display a full blocking overlay.
class FlutterDefenderSensitiveGuard extends StatefulWidget {
  const FlutterDefenderSensitiveGuard({
    required this.child,
    super.key,
    this.placeholderBuilder,
  });

  final Widget child;
  final FlutterDefenderConcealmentBuilder? placeholderBuilder;

  @override
  State<FlutterDefenderSensitiveGuard> createState() =>
      _FlutterDefenderSensitiveGuardState();
}

class _FlutterDefenderSensitiveGuardState
    extends _FlutterDefenderGuardState<FlutterDefenderSensitiveGuard> {
  @override
  FlutterDefenderGuardType get guardType => FlutterDefenderGuardType.sensitive;

  @override
  Widget get guardedChild => widget.child;

  @override
  FlutterDefenderConcealmentBuilder? get concealmentBuilder =>
      widget.placeholderBuilder;
}

/// Conceals only its child bounds while native protection remains active.
///
/// Nothing is concealed while [FlutterDefender.screenBlockingIgnored] is true.
class FlutterDefenderSecureContentGuard extends StatefulWidget {
  const FlutterDefenderSecureContentGuard({
    required this.child,
    super.key,
    this.placeholderBuilder,
  });

  final Widget child;
  final FlutterDefenderConcealmentBuilder? placeholderBuilder;

  @override
  State<FlutterDefenderSecureContentGuard> createState() =>
      _FlutterDefenderSecureContentGuardState();
}

class _FlutterDefenderSecureContentGuardState
    extends _FlutterDefenderGuardState<FlutterDefenderSecureContentGuard> {
  @override
  FlutterDefenderGuardType get guardType => FlutterDefenderGuardType.sensitive;

  @override
  Widget get guardedChild => widget.child;

  @override
  FlutterDefenderConcealmentBuilder? get concealmentBuilder =>
      widget.placeholderBuilder;

  @override
  bool get showsBlockingOverlay => false;
}

/// Protects an OTP route and removes that route after its background timeout.
class FlutterDefenderOtpGuard extends StatefulWidget {
  const FlutterDefenderOtpGuard({required this.child, super.key});

  final Widget child;

  @override
  State<FlutterDefenderOtpGuard> createState() =>
      _FlutterDefenderOtpGuardState();
}

class _FlutterDefenderOtpGuardState
    extends _FlutterDefenderGuardState<FlutterDefenderOtpGuard> {
  @override
  FlutterDefenderGuardType get guardType => FlutterDefenderGuardType.otp;

  @override
  Widget get guardedChild => widget.child;
}
