import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../platform/app_icons.dart';
import '../theme.dart';

/// Riflay's mark, drawn from the same shapes as the app icon
/// (assets/icon/riflay-transparent.svg). The light parts take the theme's
/// text colour, while the right chevron uses the build's brand accent.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 16, this.monochromeColor, this.chevronColor});

  final double size;
  final Color? monochromeColor;

  /// The right chevron's colour instead of the brand accent (a recoloured launcher icon).
  final Color? chevronColor;

  static const accent = bool.fromEnvironment('RIFLAY_NIGHTLY') ? Color(0xFFA878F7) : Color(0xFFFF7A1A);

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _LogoPainter(monochromeColor ?? AppColors.textPrimary, monochromeColor ?? chevronColor ?? accent),
    ),
  );
}

/// The chosen home-screen icon, used as the mark inside the app's startup sequence.
class LauncherLogo extends StatelessWidget {
  const LauncherLogo({super.key, required this.style, required this.size});

  final AppIconStyle style;
  final double size;

  /// Keeps the impact ring in the chosen icon's chevron colour (tool/recolour_launcher_icons.py), even on a cover-driven theme.
  static Color accentFor(AppIconStyle style, Color original) => switch (style) {
    AppIconStyle.original => original,
    AppIconStyle.violet => const Color(0xFF9B6BFF),
    AppIconStyle.midnight => const Color(0xFF3B8EFF),
    AppIconStyle.jade => const Color(0xFF1FC98E),
    AppIconStyle.rose => const Color(0xFFFF4F86),
    AppIconStyle.amber => const Color(0xFFFFC41F),
    AppIconStyle.plumPop => const Color(0xFFD6B8FF),
    AppIconStyle.creamMix => const Color(0xFFFFC9D6),
  };

  /// The chevron's colour for an icon that is the mark recoloured, so it is drawn (and animated) like the original;
  /// null for an illustrated icon, shown as its picture.
  static Color? chevronFor(AppIconStyle style) => switch (style) {
    AppIconStyle.original => AppLogo.accent,
    AppIconStyle.plumPop || AppIconStyle.creamMix => null,
    _ => accentFor(style, AppLogo.accent),
  };

  @override
  Widget build(BuildContext context) {
    if (chevronFor(style) case final chevron?) return AppLogo(size: size, chevronColor: chevron);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .19),
      child: Image.asset(
        'assets/icon/launcher/${style.name}.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => AppLogo(size: size),
      ),
    );
  }
}

/// The mark's four pieces in the design's 1440-unit square, for painters that
/// move them on their own (the desktop intro). The mark spans [bounds].
abstract final class LogoMark {
  static const bounds = Rect.fromLTRB(368, 328, 1111, 1111);
  static const _radius = 94.0; // the left chevron's rounded tip

  static final top = _poly(const [Offset(720, 328), Offset(831, 439.5), Offset(720, 551), Offset(609, 439.5)]);
  static final bottom = _poly(const [Offset(720, 888), Offset(831, 999.5), Offset(720, 1111), Offset(609, 999.5)]);

  /// Left chevron: its outer corner (328.5, 719.5) rounded off.
  static final left = () {
    final t = _radius / math.sqrt2;
    final cx = 328.5 + _radius * math.sqrt2;
    return Path()
      ..moveTo(580, 468)
      ..lineTo(691, 579.5)
      ..lineTo(552, 719.5)
      ..lineTo(691, 859.5)
      ..lineTo(580, 971)
      ..lineTo(cx - t, 719.5 + t)
      ..arcToPoint(Offset(cx - t, 719.5 - t), radius: const Radius.circular(_radius))
      ..close();
  }();

  /// The accent chevron.
  static final right = _poly(const [
    Offset(859, 468),
    Offset(1111, 719.5),
    Offset(859, 971),
    Offset(748, 859.5),
    Offset(887, 719.5),
    Offset(748, 579.5),
  ]);

  static Path _poly(List<Offset> points) => Path()..addPolygon(points, true);

  /// Scales and centres [canvas] so the mark fits [size].
  static void fit(Canvas canvas, Size size) {
    final k = math.min(size.width / bounds.width, size.height / bounds.height);
    canvas
      ..translate((size.width - bounds.width * k) / 2, (size.height - bounds.height * k) / 2)
      ..scale(k)
      ..translate(-bounds.left, -bounds.top);
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.light, this.accent);

  final Color light;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    LogoMark.fit(canvas, size);
    final white = Paint()..color = light;
    canvas
      ..drawPath(LogoMark.top, white)
      ..drawPath(LogoMark.bottom, white)
      ..drawPath(LogoMark.left, white)
      ..drawPath(LogoMark.right, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.light != light || old.accent != accent;
}
