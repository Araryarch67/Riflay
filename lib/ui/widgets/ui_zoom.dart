import 'package:flutter/widgets.dart';

/// Lays [child] out for a smaller window and draws it scaled up, so on a big or full-screen window everything
/// (text, icons, cards, bars) grows together instead of the same small UI floating in empty space.
class UiZoom extends StatelessWidget {
  const UiZoom({super.key, required this.enabled, required this.child});

  /// Up to this width nothing changes.
  static const baseWidth = 1440.0;
  static const maxScale = 1.5;

  final bool enabled;
  final Widget child;

  static double scaleFor(double width) => (width / baseWidth).clamp(1.0, maxScale);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final s = enabled ? scaleFor(mq.size.width) : 1.0;
    if (s == 1) return child;
    final size = mq.size / s;
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: size.height,
        maxHeight: size.height,
        child: Transform.scale(
          scale: s,
          alignment: Alignment.topLeft,
          child: MediaQuery(
            data: mq.copyWith(
              size: size,
              // Images and covers decode for the pixels they end up on, so scaling up doesn't blur them.
              devicePixelRatio: mq.devicePixelRatio * s,
              padding: mq.padding / s,
              viewPadding: mq.viewPadding / s,
              viewInsets: mq.viewInsets / s,
              systemGestureInsets: mq.systemGestureInsets / s,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
