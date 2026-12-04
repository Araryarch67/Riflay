import 'package:flutter/material.dart';

import '../platform/host.dart';
import '../services/appearance.dart';
import '../services/layout_prefs.dart';
import 'debug_switches.dart';
import 'widgets/menus.dart' show menuShape;
import 'widgets/wavy_seek_track.dart' show pillSliderTheme, thinSliderTheme;

/// How bright the cover behind the glass is (0 dark, 1 white), measured by the backdrop: a bright cover gets
/// darker glass and a heavier veil, so white text and icons on it still read.
abstract final class GlassShade {
  static final brightness = ValueNotifier<double>(0);
}

/// Colour tokens of the theme picked in Settings › Look & feel › Theme & colours ([ThemeChoice]).
abstract final class AppColors {
  static AppPalette get _p => _themeOverride ?? Appearance.instance.palette;

  /// Set while [buildAppTheme] runs for a palette that is not the one in use (see [appThemeNow]).
  static AppPalette? _themeOverride;

  /// The colours for a widget that should be rebuilt when they change (and only then).
  static AppColorsView of(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<AppColorsScope>()?.colors) ?? AppColorsScope.current();

  /// Whether the theme is light (dark text on light surfaces).
  static bool get light => _p.light;

  /// Window and panel backgrounds; see-through when the window opacity
  /// setting is below 100%.
  static Color get background =>
      _glass ? Colors.transparent : _p.background.withValues(alpha: Appearance.instance.windowOpacity * _component);
  static Color get panel =>
      _glass ? glassFill(_p.light) : _p.panel.withValues(alpha: Appearance.instance.windowOpacity * _component);

  /// Settings › Glass over the cover: the window is the blurred cover ([CoverBackdrop]) and panels are glass on it.
  static bool get _glass => LayoutPrefs.instance.coverGlass;

  /// A glass panel's fill: neutral (no colour of its own, the cover gives it that), a little darker on a dark
  /// theme and lighter on a light one, so text on it reads while the cover shows through.
  static Color glassFill(bool light, [double? bright]) {
    final b = bright ?? GlassShade.brightness.value;
    return light
        ? Colors.white.withValues(alpha: 0.36 + 0.20 * (1 - b))
        : Colors.black.withValues(alpha: 0.22 + 0.30 * b);
  }

  /// Secondary and muted text on glass: firmer than on a solid panel, where the cover behind takes contrast away.
  static Color glassText(Color text, double alpha) => text.withValues(alpha: alpha);

  /// What floats over the window on glass and can't blur what is behind it (menus, the search popup): the theme's
  /// own surface, nearly solid, so it reads over anything and takes the theme's colour (not a neutral white or grey).
  static Color get glassSolid => _p.menu.withValues(alpha: 0.96);

  /// Sheets and dialogs on glass: the theme's surface, see-through over the page blurred behind it ([Frosted]).
  static Color get glassPopup => _p.menu.withValues(alpha: 0.72);

  /// Whether panels are glass over the cover (Settings › Glass over the cover).
  static bool get glass => _glass;

  /// A card on glass: a faint haze of the text colour instead of a solid surface.
  static Color glassCard(Color text) => text.withValues(alpha: 0.07);

  /// The desktop's component opacity: the fills of the window, panels, cards and menus, never what is on
  /// them. Below 100% the system's blurred backdrop (acrylic) shows through those fills while text,
  /// artwork and controls stay solid.
  static double get _component => Appearance.hasComponentOpacity ? Appearance.instance.componentOpacity : 1;

  /// [background] and [panel] without the window's opacity.
  static Color get solidBackground => _p.background;
  static Color get elevated =>
      _glass ? glassCard(_p.textPrimary) : _p.elevated.withValues(alpha: _p.elevated.a * _component);
  static Color get hover => _p.hover;

  /// Popup menus and pickers.
  // On glass: the neutral solid of what floats over the window, instead of the palette's tinted surface.
  static Color get menu => _glass ? glassSolid : _p.menu.withValues(alpha: _p.menu.a * _component);
  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _glass ? glassText(_p.textPrimary, 0.82) : _p.textSecondary;
  static Color get textMuted => _glass ? glassText(_p.textPrimary, 0.62) : _p.textMuted;

  /// A faint fill over any surface (search box, cards on hover).
  static Color get tile => _p.textPrimary.withValues(alpha: 0.08);

  /// Hairline borders and dividers.
  static Color get border => _p.textPrimary.withValues(alpha: Appearance.instance.highContrast ? 0.28 : 0.10);
  static Color get divider => _p.textPrimary.withValues(alpha: Appearance.instance.highContrast ? 0.18 : 0.06);

  /// The strongest contrast: a filled button or the phone's search box (white on dark themes).
  static Color get inverse => _p.textPrimary;
  static Color get onInverse => _p.light ? _p.panel : _p.background;

  static Color get accent => _p.accent;
  static Color get onAccent => _p.onAccent;

  /// A cover's colour as a page header wash: strong on dark themes, soft on light ones
  /// (where the text over it is dark).
  static double get washStrength => _p.light ? 0.4 : 1;

  /// [color] darkened toward the theme's background by [amount] (lightened on light themes).
  static Color sink(Color color, double amount) => Color.lerp(color, _p.background, _p.light ? 0.75 : amount)!;
}

/// The colours as one snapshot, read through a context ([AppColors.of]) so the widget rebuilds when they change
/// and only then. The static [AppColors] getters give the same values to code that has no context.
@immutable
class AppColorsView {
  const AppColorsView(
    this.palette,
    this.windowOpacity,
    this.highContrast, {
    this.componentOpacity = 1,
    this.glass = false,
    this.bright = 0,
  });

  /// [GlassShade.brightness] when this was taken.
  final double bright;

  /// Settings › Glass over the cover (see [AppColors.panel]).
  final bool glass;

  final AppPalette palette;
  final double windowOpacity;
  final bool highContrast;

  /// Applies to the fills of the window, panels, cards and menus only; text, artwork and controls stay solid.
  final double componentOpacity;

  bool get light => palette.light;
  Color get background =>
      glass ? Colors.transparent : palette.background.withValues(alpha: windowOpacity * componentOpacity);
  Color get panel => glass
      ? AppColors.glassFill(palette.light, bright)
      : palette.panel.withValues(alpha: windowOpacity * componentOpacity);
  Color get solidBackground => palette.background;

  /// A solid surface a shade off the background, never see-through: the Floating tab bar and its mini player.
  Color get raised => Color.alphaBlend(palette.textPrimary.withValues(alpha: palette.light ? 0.05 : 0.08), palette.background);
  Color get elevated => glass
      ? AppColors.glassCard(palette.textPrimary)
      : palette.elevated.withValues(alpha: palette.elevated.a * componentOpacity);
  Color get hover => palette.hover;
  Color get menu => glass
      ? (palette.light ? const Color(0xF5F3F3F5) : const Color(0xF51C1C1F))
      : palette.menu.withValues(alpha: palette.menu.a * componentOpacity);
  Color get textPrimary => palette.textPrimary;
  Color get textSecondary => glass ? AppColors.glassText(palette.textPrimary, 0.82) : palette.textSecondary;
  Color get textMuted => glass ? AppColors.glassText(palette.textPrimary, 0.62) : palette.textMuted;
  Color get tile => palette.textPrimary.withValues(alpha: 0.08);
  Color get border => palette.textPrimary.withValues(alpha: highContrast ? 0.28 : 0.10);
  Color get divider => palette.textPrimary.withValues(alpha: highContrast ? 0.18 : 0.06);
  Color get inverse => palette.textPrimary;
  Color get onInverse => palette.light ? palette.panel : palette.background;
  Color get accent => palette.accent;
  Color get onAccent => palette.onAccent;

  @override
  bool operator ==(Object other) =>
      other is AppColorsView &&
      other.palette == palette &&
      other.windowOpacity == windowOpacity &&
      other.highContrast == highContrast &&
      other.componentOpacity == componentOpacity &&
      other.glass == glass &&
      other.bright == bright;

  @override
  int get hashCode => Object.hash(palette, windowOpacity, highContrast, componentOpacity, glass, bright);
}

/// Hands [AppColorsView] down the tree. Widgets that read it through [AppColors.of] are rebuilt when the
/// colours change, nothing else is.
class AppColorsScope extends InheritedWidget {
  const AppColorsScope({super.key, required this.colors, required super.child});

  final AppColorsView colors;

  /// The colours now in use, from [Appearance].
  static AppColorsView current() {
    final a = Appearance.instance;
    return AppColorsView(
      a.palette,
      a.windowOpacity,
      a.highContrast,
      componentOpacity: Appearance.hasComponentOpacity ? a.componentOpacity : 1,
      glass: LayoutPrefs.instance.coverGlass,
      bright: GlassShade.brightness.value,
    );
  }

  @override
  bool updateShouldNotify(AppColorsScope old) => old.colors != colors;
}

/// Marks a widget that [restyleTree] has no use for. Implement [ColorFreeSubtree] on a widget whose whole subtree
/// shows no colour read statically (anything coloured inside follows [AppColors.of] or [Theme] instead), or
/// [ColorFreeSelf] on one whose own `build` reads none while its children may.
abstract interface class ColorFreeSubtree {}

abstract interface class ColorFreeSelf {}

/// Marks a subtree that reads no colour, neither through [AppColors] nor statically: a palette change skips it
/// (see [restyleTree]). Wrap pure artwork or lists of pictures.
class ColorFree extends StatelessWidget implements ColorFreeSubtree {
  const ColorFree({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Text and icons over a picture (the cover behind Now Playing or the lyrics) get a soft shadow, so light text
/// still reads on a bright patch of the cover without changing colour. Dark text (a light palette) is left alone.
class OverPicture extends StatelessWidget {
  const OverPicture({super.key, this.enabled = true, required this.child});

  final bool enabled;
  final Widget child;

  static const shadows = [
    Shadow(color: Color(0x59000000), blurRadius: 12),
    Shadow(color: Color(0x33000000), blurRadius: 3),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (!enabled || colors.textPrimary.computeLuminance() < 0.5) return child;
    final theme = Theme.of(context);
    TextStyle? lift(TextStyle? s) => s?.copyWith(shadows: shadows);
    final t = theme.textTheme;
    return Theme(
      data: theme.copyWith(
        textTheme: t.copyWith(
          displayLarge: lift(t.displayLarge),
          displayMedium: lift(t.displayMedium),
          displaySmall: lift(t.displaySmall),
          headlineLarge: lift(t.headlineLarge),
          headlineMedium: lift(t.headlineMedium),
          headlineSmall: lift(t.headlineSmall),
          titleLarge: lift(t.titleLarge),
          titleMedium: lift(t.titleMedium),
          titleSmall: lift(t.titleSmall),
          bodyLarge: lift(t.bodyLarge),
          bodyMedium: lift(t.bodyMedium),
          bodySmall: lift(t.bodySmall),
          labelLarge: lift(t.labelLarge),
          labelMedium: lift(t.labelMedium),
          labelSmall: lift(t.labelSmall),
        ),
        iconTheme: theme.iconTheme.copyWith(shadows: shadows),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(shadows: shadows),
        child: IconTheme.merge(
          data: IconThemeData(shadows: shadows),
          child: child,
        ),
      ),
    );
  }
}

/// Content on a light fill under [OverPicture] (a white button): without its shadow, which shows there as a dark
/// halo round dark icons and words.
class OffPicture extends StatelessWidget {
  const OffPicture({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = theme.textTheme;
    if (IconTheme.of(context).shadows == null && t.bodyMedium?.shadows == null) return child;
    TextStyle? clear(TextStyle? s) => s?.copyWith(shadows: const []);
    return Theme(
      data: theme.copyWith(
        textTheme: t.copyWith(
          displayLarge: clear(t.displayLarge),
          displayMedium: clear(t.displayMedium),
          displaySmall: clear(t.displaySmall),
          headlineLarge: clear(t.headlineLarge),
          headlineMedium: clear(t.headlineMedium),
          headlineSmall: clear(t.headlineSmall),
          titleLarge: clear(t.titleLarge),
          titleMedium: clear(t.titleMedium),
          titleSmall: clear(t.titleSmall),
          bodyLarge: clear(t.bodyLarge),
          bodyMedium: clear(t.bodyMedium),
          bodySmall: clear(t.bodySmall),
          labelLarge: clear(t.labelLarge),
          labelMedium: clear(t.labelMedium),
          labelSmall: clear(t.labelSmall),
        ),
        iconTheme: theme.iconTheme.copyWith(shadows: const []),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(shadows: []),
        child: IconTheme.merge(
          data: const IconThemeData(shadows: []),
          child: child,
        ),
      ),
    );
  }
}

/// Rebuilds what may read [AppColors] statically after a palette change. Only widgets that run a `build`
/// (stateless, stateful, builders) can have a colour in their output; render objects, inherited and proxy
/// widgets hold the same configuration and gain nothing from a rebuild, so they are left alone, as is
/// anything under a [ColorFree]. Widgets that read colours through a context are rebuilt by the framework.
/// Returns how many elements were marked.
int restyleTree(Element root) {
  var marked = 0;
  // Every skip below can be turned off at once, to find a widget that is skipped but shows a colour.
  final all = DebugSwitches.restyleAll;
  void visit(Element e, Type? parent, Type? grand) {
    final w = e.widget;
    if (!all && w is ColorFreeSubtree) return;
    final t = w.runtimeType;
    if ((e is StatelessElement || e is StatefulElement) && (all || w is! ColorFreeSelf && !_frameworkOnly(t))) {
      // The Builder inside every InkWell (Focus > Semantics > MouseRegion > Builder) runs no Riflay code.
      if (all || !(identical(t, Builder) && identical(parent, MouseRegion) && identical(grand, Semantics))) {
        e.markNeedsBuild();
        marked++;
      }
    }
    e.visitChildren((c) => visit(c, t, parent));
  }

  root.visitChildren((c) => visit(c, null, null));
  DebugSwitches.log(() => 'rebuilt $marked widgets${all ? ' (RIFLAY_RESTYLE_ALL)' : ''}');
  return marked;
}

/// Widgets of Flutter itself that take their colours from [Theme]/[DefaultTextStyle]/[IconTheme] (which the
/// framework updates by dependency) and run no Riflay code: a colour handed to them in a constructor comes
/// from a parent's `build`, and that parent is rebuilt. Rebuilding them again is the bulk of a whole-tree sweep.
const _frameworkWidgets = {
  'Material',
  'InkWell',
  'InkResponse',
  'Ink',
  'Text',
  'Icon',
  'IconButton',
  'Focus',
  'GestureDetector',
  'RawGestureDetector',
  'Actions',
  'DefaultTextStyle',
  'AnimatedDefaultTextStyle',
  'DefaultSelectionStyle',
  'IconTheme',
  'Theme',
  'AnimatedTheme',
  'CupertinoTheme',
  'Tooltip',
  'RawTooltip',
  'ListTile',
  'Scaffold',
  'AppBar',
  'TextButton',
  'FilledButton',
  'ElevatedButton',
  'OutlinedButton',
  'MouseRegion',
  'Semantics',
  'FocusTraversalGroup',
  'Scrollable',
  'Scrollbar',
  'Switch',
  'Slider',
  'Checkbox',
  'Radio',
  'TextField',
  'EditableText',
  'Container',
  'OverlayPortal',
  'AnimatedSwitcher',
  'KeyedSubtree',
  'SlideTransition',
  'ScaleTransition',
  'FadeTransition',
  'RotationTransition',
  'SizeTransition',
  'AnimatedPhysicalModel',
  'AutomaticKeepAlive',
  'TickerMode',
  'Shortcuts',
  'RestorationScope',
  'RawChip',
  'FilterChip',
  'Chip',
  'ActionChip',
  'ChoiceChip',
  'InputChip',
  'PopupMenuButton',
  'Card',
  'Divider',
  'Dialog',
  'AlertDialog',
  'SwitchListTile',
  'CheckboxListTile',
  'RadioListTile',
  'ExpansionTile',
  'CircleAvatar',
  'Image',
  'SelectionArea',
  'AnimatedContainer',
  'AnimatedScale',
  'AnimatedSlide',
  'AnimatedOpacity',
  'AnimatedPadding',
  'AnimatedAlign',
  'AnimatedSize',
  'Hero',
  'Visibility',
  'ListView',
  'GridView',
  'CustomScrollView',
  'SingleChildScrollView',
  'ScrollConfiguration',
  'Overlay',
  'Navigator',
  'SafeArea',
  'Title',
  '_InkResponseStateWidget',
  '_ParentInkResponseProvider',
  '_ShapeBorderPaint',
  '_MaterialInterior',
  '_SelectableIconButton',
  '_IconButtonM3',
  '_SelectionKeepAlive',
  '_OverlayEntryWidget',
  '_OutlinedButtonWithIconChild',
  '_FilledButtonWithIconChild',
  '_TextButtonWithIconChild',
  '_ElevatedButtonWithIconChild',
};
final _frameworkTypes = <Type, bool>{};
bool _frameworkOnly(Type t) => _frameworkTypes[t] ??= _frameworkWidgets.contains(t.toString().split('<').first);

/// What [buildAppTheme] was last asked for, so a repeat (a palette that comes back, a restyle that changed
/// nothing a theme reads) is answered without building [ThemeData] again.
@immutable
class _ThemeKey {
  const _ThemeKey(
    this.palette,
    this.opacity,
    this.highContrast,
    this.wholeApp,
    this.font,
    this.corners,
    this.motion,
    this.pageMotion,
    this.pageSpeed,
    this.slider,
    this.glass,
  );

  final bool glass;

  final AppPalette palette;
  final double opacity;
  final bool highContrast;
  final bool wholeApp;
  final String? font;
  final CornerStyle corners;
  final Motion motion;
  final PageMotionStyle pageMotion;
  final PageMotionSpeed pageSpeed;
  final VolumeSliderShape slider;

  @override
  bool operator ==(Object other) =>
      other is _ThemeKey &&
      other.palette == palette &&
      other.opacity == opacity &&
      other.highContrast == highContrast &&
      other.wholeApp == wholeApp &&
      other.font == font &&
      other.corners == corners &&
      other.motion == motion &&
      other.pageMotion == pageMotion &&
      other.pageSpeed == pageSpeed &&
      other.slider == slider &&
      other.glass == glass;

  @override
  int get hashCode => Object.hash(
    palette,
    opacity,
    highContrast,
    wholeApp,
    font,
    corners,
    motion,
    pageMotion,
    pageSpeed,
    slider,
    glass,
  );
}

final _themes = <_ThemeKey, ThemeData>{};

/// How many themes were built and how many answered from the cache (for tests).
({int built, int cached}) get themeCacheStats => (built: _themesBuilt, cached: _themesCached);
int _themesBuilt = 0;
int _themesCached = 0;

/// The corners of every text field (see `inputDecorationTheme`): Search's pill.
const _field = BorderRadius.all(Radius.circular(24));

ThemeData _sliderLook(ThemeData t, VolumeSliderShape look) => switch (look) {
  VolumeSliderShape.classic => t,
  VolumeSliderShape.thin => t.copyWith(sliderTheme: thinSliderTheme(t.sliderTheme, AppColors.textPrimary)),
  VolumeSliderShape.pill => t.copyWith(
    sliderTheme: pillSliderTheme(t.sliderTheme, AppColors.inverse, height: 12, thumb: 28),
  ),
};

/// The app's theme for the colours, font and layout settings now in use, built once per combination.
/// [desktopFrame]: the window paints the background, so pages are see-through.
ThemeData appThemeNow({bool desktopFrame = false}) {
  final a = Appearance.instance;
  final l = LayoutPrefs.instance;
  final palette = _themePalette(a);
  final key = _ThemeKey(
    palette,
    a.windowOpacity,
    a.highContrast,
    a.followsCover,
    a.fontFamily,
    l.corners,
    LayoutPrefs.effectiveMotion,
    l.pageMotion,
    l.pageSpeed,
    l.volumeSlider,
    l.coverGlass,
  );
  final hit = _themes.remove(key);
  if (hit != null) {
    _themes[key] = hit; // most recent last
    _themesCached++;
    return desktopFrame ? _transparent(hit) : hit;
  }
  _themesBuilt++;
  DebugSwitches.log(() => 'theme #$_themesBuilt built${a.fading ? ' at fade step ${a.fadeStep}' : ''}');
  AppColors._themeOverride = palette;
  final ThemeData built;
  try {
    built = _sliderLook(l.themed(buildAppTheme(fontFamily: a.fontFamily)), l.volumeSlider);
  } finally {
    AppColors._themeOverride = null;
  }
  // A fade passes through a dozen colours it never returns to: keep a few.
  if (_themes.length >= 8) _themes.remove(_themes.keys.first);
  _themes[key] = built;
  return desktopFrame ? _transparent(built) : built;
}

// Changing the theme rebuilds everything that asks Theme.of (every ink well, button and tile), far more than the
// widgets that follow AppColors. While the Dynamic theme (or the "Whole app" wash) eases, the theme therefore
// moves every third step and the colours the app reads itself every step; text and Material surfaces differ by
// a few shades between two steps, so the ease looks the same.
AppPalette? _heldPalette;
int _heldStep = 0;
const _themeEvery = 3;

AppPalette _themePalette(Appearance a) {
  final now = a.palette;
  if (!a.fading || DebugSwitches.themeEveryStep) {
    _heldPalette = null;
    return now;
  }
  final held = _heldPalette;
  if (held == null || held.light != now.light || a.fadeStep - _heldStep >= _themeEvery) {
    _heldPalette = now;
    _heldStep = a.fadeStep;
    return now;
  }
  return held;
}

final _transparentOf = Expando<ThemeData>('transparent theme');
ThemeData _transparent(ThemeData t) => _transparentOf[t] ??= t.copyWith(scaffoldBackgroundColor: Colors.transparent);

bool get _desktop => Host.isLinux || Host.isWindows || Host.isMacOS;

ThemeData buildAppTheme({String? fontFamily}) {
  final brightness = AppColors.light ? Brightness.light : Brightness.dark;
  final base = ThemeData(
    brightness: brightness,
    colorScheme:
        (AppColors._p.materialScheme ??
                ColorScheme.fromSeed(
                  seedColor: AppColors.accent,
                  brightness: brightness,
                  primary: AppColors.accent,
                  onPrimary: AppColors.onAccent,
                  surface: AppColors.panel,
                  onSurface: AppColors.textPrimary,
                  onSurfaceVariant: AppColors.textSecondary,
                ))
            .copyWith(
              primary: AppColors.accent,
              onPrimary: AppColors.onAccent,
              surface: AppColors.panel,
              onSurface: AppColors.textPrimary,
              onSurfaceVariant: AppColors.textSecondary,
              surfaceContainerLowest: AppColors.solidBackground,
              surfaceContainerLow: AppColors.panel,
              surfaceContainer: AppColors.elevated,
              surfaceContainerHigh: AppColors.menu,
              surfaceContainerHighest: AppColors.hover,
              outline: AppColors.textMuted,
              outlineVariant: AppColors.border,
            ),
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: InkSparkle.splashFactory,
    // Riflay's own typeface is bundled (assets/fonts); a font picked in Settings comes from the device.
    fontFamily: fontFamily ?? AppTypeface.defaultFamily,
  );
  final text = base.textTheme.apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary);
  final cs = base.colorScheme;
  // Material 3 menus: a tonal container at elevation level 2, 112–280 dp wide, 48 dp rows of a 24 dp icon and a
  // labelLarge label, and a light state layer on hover and focus. Glass keeps its own frosted surface.
  final menuSurface = AppColors.glass ? AppColors.menu : cs.surfaceContainer;
  final menuStyle = MenuStyle(
    backgroundColor: WidgetStatePropertyAll(menuSurface),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(3),
    shadowColor: WidgetStatePropertyAll(cs.shadow),
    shape: WidgetStatePropertyAll(menuShape),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
    minimumSize: const WidgetStatePropertyAll(Size(112, 0)),
    maximumSize: const WidgetStatePropertyAll(Size(280, double.infinity)),
  );
  final menuLabel = text.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: cs.onSurface);
  return base.copyWith(
    textTheme: text,
    iconTheme: IconThemeData(color: AppColors.textSecondary),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      // Whole-app cover colours: sliders take the cover's accent too.
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: AppColors.textPrimary.withValues(alpha: 0.3),
      thumbColor: AppColors.accent,
      overlayColor: AppColors.accent.withValues(alpha: 0.12),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6, elevation: 0),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
    // Material 3 chips: a tonal surface, the secondary container once picked.
    chipTheme: ChipThemeData(
      backgroundColor: cs.surfaceContainerHigh,
      selectedColor: cs.secondaryContainer,
      checkmarkColor: cs.onSecondaryContainer,
      iconTheme: IconThemeData(size: 18, color: cs.onSurfaceVariant),
      // Material 3 ignores secondaryLabelStyle: the selected chip needs its label from a state colour.
      labelStyle: text.labelLarge?.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? cs.onSecondaryContainer : cs.onSurface,
        ),
      ),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    // Menus: a dark rounded card with a hairline border (see widgets/menus.dart).
    popupMenuTheme: PopupMenuThemeData(
      color: menuSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shadowColor: cs.shadow,
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
      shape: menuShape,
      textStyle: menuLabel,
      labelTextStyle: WidgetStatePropertyAll(menuLabel),
      iconColor: cs.onSurfaceVariant,
      iconSize: 24,
    ),
    // A small card floating over the bottom of the page: centred and
    // narrow on desktop, inset from the edges on phones.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: _desktop ? 440 : null,
      insetPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      // Material 3: the inverse surface, so it stands apart from the page under it.
      backgroundColor: cs.inverseSurface,
      elevation: 3,
      contentTextStyle: text.bodyMedium?.copyWith(color: cs.onInverseSurface),
      actionTextColor: cs.inversePrimary,
      closeIconColor: cs.onInverseSurface,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(8)),
    ),
    // Material 3 plain tooltip: the inverse surface, 4 dp corners.
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: BorderRadius.circular(4)),
      textStyle: text.bodySmall?.copyWith(color: cs.onInverseSurface),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
    dividerTheme: DividerThemeData(color: AppColors.hover, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: cs.onSurfaceVariant),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.menu,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
      titleTextStyle: text.headlineSmall?.copyWith(color: cs.onSurface),
      contentTextStyle: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      iconColor: cs.secondary,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.menu,
      modalBackgroundColor: AppColors.menu,
      surfaceTintColor: Colors.transparent,
      elevation: 1,
      modalElevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: LayoutPrefs.corner(28).topLeft)),
      dragHandleColor: cs.onSurfaceVariant.withValues(alpha: .4),
      dragHandleSize: const Size(32, 4),
    ),
    // Flat tonal cards: on a dark page a shadow only drew a black rim.
    cardTheme: CardThemeData(
      color: AppColors.elevated,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(12)),
    ),
    // The search bar as Search's field: a tonal pill with no shadow.
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHigh),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      hintStyle: WidgetStatePropertyAll(text.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
    ),
    // Every field looks like Search's: a filled pill with no outline, a light ring while typing. These win over a
    // field's own `border`, so one written with `OutlineInputBorder()` gets them too. 24: a pill at a field's
    // height, soft corners on a field of several lines.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.tile,
      hoverColor: AppColors.hover,
      hintStyle: text.bodyMedium?.copyWith(color: AppColors.textMuted),
      labelStyle: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      border: const OutlineInputBorder(borderRadius: _field, borderSide: BorderSide.none),
      enabledBorder: const OutlineInputBorder(borderRadius: _field, borderSide: BorderSide.none),
      disabledBorder: const OutlineInputBorder(borderRadius: _field, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: _field,
        borderSide: BorderSide(color: AppColors.textPrimary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: _field,
        borderSide: BorderSide(color: Colors.redAccent.withValues(alpha: 0.8)),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: _field,
        borderSide: BorderSide(color: Colors.redAccent, width: 2),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Icon(Icons.check_rounded, size: 14, color: AppColors.accent)
            : Icon(Icons.close_rounded, size: 14, color: cs.surfaceContainerHighest),
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? AppColors.textMuted
            : states.contains(WidgetState.selected)
            ? AppColors.onAccent
            : cs.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? AppColors.tile
            : states.contains(WidgetState.selected)
            ? AppColors.accent
            : cs.surfaceContainerHighest,
      ),
      // Material 3: an outlined track while off, none once on.
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.transparent : cs.outline,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.elevated,
        foregroundColor: AppColors.accent,
        surfaceTintColor: Colors.transparent,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.accent, side: BorderSide(color: cs.outline)),
    ),
    // Material 3 FAB: primary container, 16 dp corners, a low shadow (a black one at 6 read as a border on dark).
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: cs.primaryContainer,
      foregroundColor: cs.onPrimaryContainer,
      elevation: 3,
      focusElevation: 3,
      hoverElevation: 4,
      highlightElevation: 3,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(16)),
      extendedTextStyle: text.labelLarge,
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: AppColors.accent)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.panel,
      indicatorColor: cs.secondaryContainer,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? cs.onSecondaryContainer : cs.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected) ? cs.onSurface : cs.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: cs.secondaryContainer,
      selectedIconTheme: IconThemeData(color: cs.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: cs.primary,
      unselectedLabelColor: cs.onSurfaceVariant,
      indicatorColor: cs.primary,
      dividerColor: cs.outlineVariant,
      labelStyle: text.titleSmall,
      unselectedLabelStyle: text.titleSmall,
    ),
    menuTheme: MenuThemeData(style: menuStyle),
    dropdownMenuTheme: DropdownMenuThemeData(menuStyle: menuStyle, textStyle: menuLabel),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(112, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        textStyle: WidgetStatePropertyAll(menuLabel),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? cs.onSurface.withValues(alpha: .38) : cs.onSurface,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? cs.onSurface.withValues(alpha: .38) : cs.onSurfaceVariant,
        ),
        iconSize: const WidgetStatePropertyAll(24),
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed) || states.contains(WidgetState.focused)
              ? cs.onSurface.withValues(alpha: .10)
              : states.contains(WidgetState.hovered)
              ? cs.onSurface.withValues(alpha: .08)
              : null,
        ),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accent,
      selectionColor: AppColors.accent.withValues(alpha: 0.35),
      selectionHandleColor: AppColors.accent,
    ),
    // The 2024 Material 3 indicators: a rounded track beside the active part, a gap between them.
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.accent,
      // ignore: deprecated_member_use
      year2023: false,
    ),
  );
}

/// Riflay's bundled typefaces: the default, and the others offered beside the computer's fonts in Settings.
abstract final class AppTypeface {
  static const defaultFamily = 'Space Grotesk';
  static const bundled = ['Figtree'];
}
