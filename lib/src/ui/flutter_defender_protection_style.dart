/// How guarded content is covered while it is concealed or blocked.
enum FlutterDefenderProtectionStyle {
  /// Covers guarded content with the opaque colors of the UI theme.
  solid,

  /// Covers guarded content with a strong blur and a tint of the UI theme.
  ///
  /// On iOS, screenshots and recordings show a blurred copy of the screen
  /// instead of black. Android screenshots stay black, because `FLAG_SECURE`
  /// makes the system blank the window.
  blur,
}
