part of '../../flutter_defender.dart';

extension _FlutterDefenderBlockingUi on FlutterDefender {
  bool get _usesBlur =>
      _config.protectionStyle == FlutterDefenderProtectionStyle.blur;

  Widget _withBlur(Widget child, {bool compact = false}) {
    if (!_usesBlur) {
      return child;
    }
    return ClipRRect(
      borderRadius: compact
          ? BorderRadius.circular(_config.uiTheme.logoCardBorderRadius)
          : BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: _config.blurSigma,
          sigmaY: _config.blurSigma,
        ),
        child: BlurScope(child: child),
      ),
    );
  }

  Widget buildConcealmentPlaceholder(
    BuildContext context, {
    required bool compact,
    WidgetBuilder? builder,
  }) {
    if (builder != null) {
      return _withBlur(builder(context), compact: compact);
    }

    return _withBlur(
      compact: compact,
      _wrapBlockingLocalizationScope(
        context,
        Builder(
          builder: (BuildContext innerContext) {
            return FlutterDefenderConcealmentPlaceholder(
              title: _resolveBlockingTitle(innerContext),
              message: _resolveBlockingMessage(
                innerContext,
                FlutterDefenderMessageId.protectedContentHidden,
              ),
              theme: _config.uiTheme,
              compact: compact,
            );
          },
        ),
      ),
    );
  }

  Widget buildBlockingOverlay(BuildContext context) {
    final FlutterDefenderMessageId? messageId =
        _runtime.blockingMessageId.value;
    if (messageId == null) {
      return const SizedBox.shrink();
    }

    return _withBlur(
      _wrapBlockingLocalizationScope(
        context,
        Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const ModalBarrier(dismissible: false, color: Colors.transparent),
            Builder(
              builder: (BuildContext innerContext) {
                final String message = _resolveBlockingMessage(
                  innerContext,
                  messageId,
                );
                final Widget Function(String message)? customBuilder =
                    _config.blockingScreenBuilder;
                if (customBuilder != null) {
                  return AbsorbPointer(child: customBuilder(message));
                }
                final String? explicitTitle =
                    _config.blockingTitleResolver != null
                    ? _resolveBlockingTitle(innerContext)
                    : null;
                return BlockingScreen(
                  title: explicitTitle,
                  message: message,
                  theme: _config.uiTheme,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _wrapBlockingLocalizationScope(
    BuildContext overlayContext,
    Widget child,
  ) {
    final Locale? forced = _config.blockingLocale;
    if (forced == null) {
      return child;
    }
    return Localizations.override(
      context: overlayContext,
      locale: forced,
      delegates: FlutterDefenderLocalizations.localizationsDelegates,
      child: Directionality(
        textDirection: flutterDefenderTextDirectionForLocale(forced),
        child: child,
      ),
    );
  }

  String _resolveBlockingMessage(
    BuildContext context,
    FlutterDefenderMessageId messageId,
  ) {
    final String Function(BuildContext, FlutterDefenderMessageId)? resolver =
        _config.messageResolver;
    if (resolver != null) {
      return resolver(context, messageId);
    }
    return FlutterDefenderMessages.resolved(context, messageId);
  }

  String _resolveBlockingTitle(BuildContext context) {
    final String Function(BuildContext)? resolver =
        _config.blockingTitleResolver;
    if (resolver != null) {
      return resolver(context);
    }
    return FlutterDefenderMessages.blockingTitleFor(context);
  }
}
