// Kinetic lyrics motion, shared by Crescent's lyrics stage and the Lyrics page.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

/// [child] at [opacity], blurred by [blur] and shifted down by [dy]; the blur only when it shows.
Widget kineticVeil(Widget child, {required double opacity, double blur = 0, double dy = 0}) {
  if (opacity <= 0.001) return const SizedBox.shrink();
  var out = child;
  if (blur > 0.05) out = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: out);
  if (dy != 0) out = Transform.translate(offset: Offset(0, dy), child: out);
  return Opacity(opacity: opacity.clamp(0.0, 1.0), child: out);
}

/// A timed word at [posMs]: [enter] ramps 0 to 1 over its first 150 ms; [active] is how lit it is now, easing up
/// as it starts and settling 320 ms after it ends.
({double enter, double active}) kineticWordEnvelope(int posMs, int startMs, int endMs) {
  final end = math.max(startMs + 180, endMs);
  final enter = ((posMs - startMs) / 150.0).clamp(0.0, 1.0);
  final active = posMs < startMs
      ? 0.0
      : posMs <= end
      ? Curves.easeOutQuart.transform(enter)
      : 1.0 - ((posMs - end) / 320.0).clamp(0.0, 1.0);
  return (enter: enter, active: active);
}
