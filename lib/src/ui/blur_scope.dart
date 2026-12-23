import 'package:flutter/widgets.dart';

/// Marks widgets drawn on top of the blur style's backdrop.
///
/// The default screens read it to replace their opaque background with a tint,
/// including when a host app returns them from its own builder.
class BlurScope extends InheritedWidget {
  const BlurScope({required super.child, super.key});

  /// Enough tint to keep the message readable over the blurred page.
  static const double tintOpacity = 0.5;

  static Color backgroundOf(BuildContext context, Color color) {
    final bool blurred =
        context.dependOnInheritedWidgetOfExactType<BlurScope>() != null;
    return blurred ? color.withValues(alpha: color.a * tintOpacity) : color;
  }

  @override
  bool updateShouldNotify(BlurScope oldWidget) => false;
}
