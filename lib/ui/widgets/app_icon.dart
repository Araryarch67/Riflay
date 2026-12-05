import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import 'icon_themes.dart';

/// [Icon], drawn in the icon theme picked in Settings ([LayoutPrefs.icons]); the app draws every icon with it.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size, this.color, this.shadows, this.semanticLabel});

  final IconData? icon;
  final double? size;
  final Color? color;
  final List<Shadow>? shadows;
  final String? semanticLabel;

  /// [icon] as [style] draws it; one the theme has no match for stays as it is.
  static IconData? themed(IconData? icon, IconStyle style) {
    if (icon == null || icon.fontFamily != 'MaterialIcons') return icon;
    final map = switch (style) {
      IconStyle.rounded => const <int, IconData>{},
      IconStyle.outlined => outlinedIcons,
      IconStyle.sharp => sharpIcons,
      IconStyle.filled => filledIcons,
      IconStyle.symbols => symbolsIcons,
    };
    return map[icon.codePoint] ?? icon;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: LayoutPrefs.iconStyle,
    builder: (_, style, _) => Icon(
      themed(icon, style),
      size: size,
      color: color,
      shadows: shadows,
      semanticLabel: semanticLabel,
      // Material Symbols draw hollow by default: filled like the Rounded set, unless the icon was an outline one.
      fill: style == IconStyle.symbols && !symbolsHollow.contains(icon?.codePoint) ? 1 : null,
    ),
  );
}
