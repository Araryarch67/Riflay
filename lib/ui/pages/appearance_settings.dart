import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/app_icons.dart';
import '../../platform/features.dart';
import '../../platform/host.dart';
import '../../services/appearance.dart';
import '../../services/layout_prefs.dart';
import '../../services/color_tools.dart';
import '../../services/language.dart';
import '../../services/system_fonts.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_logo.dart';
import '../widgets/color_picker.dart';
import '../widgets/menus.dart';
import 'sound_settings.dart';
import '../widgets/skeleton.dart';
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

/// Settings › Look & feel › Theme & colours: theme (including Dynamic, which follows the playing
/// song's cover), light / dark mode, accent, cover-art colours and their
/// strength, high contrast, frosted glass and window opacity.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final look = Appearance.instance;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([look, LayoutPrefs.instance]),
      builder: (context, _) => SettingsCard(
        children: [
          if (Features.appIcon) const _LauncherIconTile(),
          ListTile(leading: const AppIcon(Icons.dark_mode_outlined), title: Text(tr.theme)),
          // The whole width, not under the tile's icon: two or more cards a row even on a phone.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: LayoutBuilder(
              builder: (context, c) {
                const gap = 10.0;
                final columns = ((c.maxWidth + gap) / (_ThemeCard.minWidth + gap)).floor().clamp(2, 8);
                final width = ((c.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final t in ThemeChoice.values.where(
                      (t) => t != ThemeChoice.standard && (t != ThemeChoice.matugen || Host.isLinux),
                    ))
                      _ThemeCard(choice: t, selected: look.theme == t, width: width),
                  ],
                );
              },
            ),
          ),
          if (Host.isLinux && look.theme == ThemeChoice.matugen)
            ListenableBuilder(
              listenable: look.matugen,
              builder: (context, _) => ListTile(
                leading: const AppIcon(Icons.wallpaper_rounded),
                title: Text(tr.matugenColors),
                subtitle: Text(
                  look.matugen.error ?? (look.matugen.path == null ? tr.matugenChoose : tr.matugenFollowing),
                  style: muted,
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (look.matugenPath != null)
                      IconButton(
                        tooltip: tr.matugenFind,
                        icon: const AppIcon(Icons.restart_alt_rounded),
                        onPressed: () => look.setMatugenPath(null),
                      ),
                    TextButton(
                      onPressed: () async {
                        final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
                        final path = result.firstOrNull?.path;
                        if (path != null) await look.setMatugenPath(path);
                      },
                      child: Text(tr.chooseFile),
                    ),
                  ],
                ),
              ),
            ),
          if (look.theme == ThemeChoice.dynamic)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(tr.coloursFromCover, style: muted),
            ),
          if (look.theme == ThemeChoice.custom) ...[
            ListTile(
              leading: const AppIcon(Icons.format_color_fill_rounded),
              title: Text(tr.backgroundColour),
              subtitle: Text(tr.backgroundColourSubtitle, style: muted),
              trailing: _ColorButton(
                color: look.customBackground,
                label: tr.backgroundColour,
                onTap: () async {
                  final c = await showColorPicker(context, title: tr.backgroundColour, initial: look.customBackground);
                  if (c != null) look.setCustomBackground(c);
                },
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.text_fields_rounded),
              title: Text(tr.textColour),
              subtitle: Text(look.customText == null ? tr.textColourAuto : tr.textColourAdjusted, style: muted),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (look.customText != null)
                    TextButton(onPressed: () => look.setCustomText(null), child: Text(tr.automatic)),
                  _ColorButton(
                    color: look.palette.textPrimary,
                    label: tr.textColour,
                    onTap: () async {
                      final c = await showColorPicker(context, title: tr.textColour, initial: look.palette.textPrimary);
                      if (c != null) look.setCustomText(c);
                    },
                  ),
                ],
              ),
            ),
          ],
          if (look.theme != ThemeChoice.custom)
            SettingTile(
              icon: Icons.brightness_6_outlined,
              title: Text(tr.mode),
              subtitle: Text(tr.modeSubtitle, style: muted),
              control: OptionPicker<ThemeBrightness>(
                value: look.brightness,
                onChanged: look.setBrightness,
                options: [for (final v in ThemeBrightness.values) (v, v.label)],
              ),
            ),
          ListTile(
            leading: const AppIcon(Icons.palette_outlined),
            title: Text(tr.accentColour),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final a in AccentChoice.values) _Swatch(choice: a, selected: look.accent == a)],
              ),
            ),
          ),
          if (look.theme != ThemeChoice.dynamic)
            SettingTile(
              icon: Icons.format_color_fill_rounded,
              title: Text(tr.coloursFromCoverArt),
              subtitle: Text(switch (look.coverMode) {
                CoverColorMode.off => tr.coverColorOffNote,
                CoverColorMode.player => tr.coverColorPlayerNote,
                CoverColorMode.app => tr.coverColorAppNote,
              }, style: muted),
              control: OptionPicker<CoverColorMode>(
                value: look.coverMode,
                onChanged: look.setCoverMode,
                options: [for (final v in CoverColorMode.values) (v, v.label)],
              ),
            ),
          if (look.followsCover)
            _SliderTile(
              icon: Icons.opacity_rounded,
              title: tr.colourStrength,
              subtitle: tr.colourStrengthSubtitle,
              value: look.coverStrength,
              min: 0,
              max: 1,
              label: (v) => v < 0.34 ? tr.strengthSubtle : (v < 0.67 ? tr.sizeMedium : tr.strengthStrong),
              onChanged: look.setCoverStrength,
            ),
          SwitchListTile(
            secondary: const AppIcon(Icons.contrast_rounded),
            title: Text(tr.highContrast),
            subtitle: Text(tr.highContrastSubtitle, style: muted),
            value: look.highContrast,
            onChanged: look.setHighContrast,
          ),
          for (final (label, automatic, value, change) in [
            (tr.glassTint, tr.followTheme, LayoutPrefs.instance.glassTint, LayoutPrefs.instance.setGlassTint),
            (
              tr.miniGlassTint,
              tr.followTheme,
              LayoutPrefs.instance.miniGlassTint,
              LayoutPrefs.instance.setMiniGlassTint,
            ),
            (
              tr.playerGlassTint,
              tr.followCover,
              LayoutPrefs.instance.playerGlassTint,
              LayoutPrefs.instance.setPlayerGlassTint,
            ),
          ])
            SettingTile(
              icon: Icons.tonality,
              title: Text(label),
              control: OptionPicker<GlassTint>(
                value: value,
                options: [
                  (GlassTint.theme, automatic),
                  (GlassTint.light, tr.accentWhite),
                  (GlassTint.black, tr.modeBlack),
                ],
                onChanged: change,
              ),
            ),
          SwitchListTile(
            secondary: const AppIcon(Icons.blur_on_rounded),
            title: Text(tr.frostedGlass),
            subtitle: Text(tr.frostedGlassSubtitle, style: muted),
            value: look.glass,
            onChanged: look.setGlass,
          ),
          SwitchListTile(
            secondary: const AppIcon(Icons.grain_rounded),
            title: Text(tr.grainTexture),
            subtitle: Text(tr.grainTextureSubtitle, style: muted),
            value: look.grain,
            onChanged: look.setGrain,
          ),
          if (Features.desktopLayout)
            SwitchListTile(
              secondary: const AppIcon(Icons.view_sidebar_outlined),
              title: Text(tr.coverGlassRails),
              subtitle: Text(
                LayoutPrefs.instance.coverGlass ? tr.coverGlassRailsOn : tr.coverGlassRailsOff,
                style: muted,
              ),
              value: LayoutPrefs.instance.coverGlass,
              onChanged: LayoutPrefs.instance.setCoverGlass,
            ),
          if (look.glass || LayoutPrefs.instance.coverGlass)
            _SliderTile(
              icon: Icons.lens_blur_rounded,
              title: tr.blurStrength,
              value: look.blur,
              min: 4,
              max: 48,
              label: (v) => v.round().toString(),
              onChanged: look.setBlur,
            ),
          if (Appearance.hasComponentOpacity)
            _SliderTile(
              icon: Icons.layers_outlined,
              title: tr.componentOpacity,
              subtitle: LayoutPrefs.instance.coverGlass && look.componentOpacity >= 0.99
                  ? 'Mode Rails memakai kaca transparan — geser untuk mengatur tingkat transparansi panel'
                  : tr.componentOpacitySubtitle,
              value: look.componentOpacity,
              min: 0.3,
              max: 1,
              label: (v) => '${(v * 100).round()}%',
              onChanged: look.setComponentOpacity,
            ),
          if (Appearance.hasWindowOpacity)
            _SliderTile(
              icon: Icons.opacity_rounded,
              title: tr.backgroundOpacity,
              subtitle: Host.isAndroid ? tr.backgroundOpacityAndroid : tr.backgroundOpacityDesktop,
              value: look.windowOpacity,
              min: 0.5,
              max: 1,
              label: (v) => '${(v * 100).round()}%',
              onChanged: look.setWindowOpacity,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextButton(onPressed: look.reset, child: Text(tr.resetToDefault)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings › Look & feel › Language & text: the language, the text size and the font.
class TextSettings extends StatelessWidget {
  const TextSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final look = Appearance.instance;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: look,
      builder: (context, _) => SettingsCard(
        children: [
          ListenableBuilder(
            listenable: Language.instance,
            builder: (context, _) => SettingTile(
              icon: Icons.translate_rounded,
              title: Text(tr.language),
              subtitle: Text(tr.languageSubtitle, style: muted),
              control: OptionPicker<AppLanguage>(
                value: Language.instance.choice,
                onChanged: Language.instance.set,
                maxWidth: 180,
                // Each in its own language, so it can be found from any other.
                options: [
                  for (final l in AppLanguage.values) (l, l == AppLanguage.system ? tr.languageSystem : l.ownName),
                ],
              ),
            ),
          ),
          SettingTile(
            icon: Icons.format_size_rounded,
            title: Text(tr.textSize),
            subtitle: Text(tr.textSizeSubtitle(Appearance.defaultTextSize.round()), style: muted),
            control: _Stepper(
              value: look.textSize.round(),
              min: Appearance.minTextSize.round(),
              max: Appearance.maxTextSize.round(),
              unit: 'px',
              onChanged: (v) => look.setTextSize(v.toDouble()),
            ),
          ),
          if (Appearance.hasComponentOpacity)
            SwitchListTile(
              secondary: const AppIcon(Icons.fit_screen_rounded),
              title: Text(tr.autoScale),
              subtitle: Text(tr.autoScaleSubtitle, style: muted),
              value: look.autoScale,
              onChanged: look.setAutoScale,
            ),
          ListTile(
            leading: const AppIcon(Icons.font_download_outlined),
            title: Text(tr.font),
            subtitle: Text(
              look.fontFamily ?? '${AppFont.ownName} (Riflay\'s own)',
              style: muted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: tr.openFontsFolder,
                  onPressed: () async {
                    final dir = await SystemFonts.appFontsDir();
                    await dir.create(recursive: true);
                    await launchUrl(Uri.directory(dir.path));
                  },
                  icon: const AppIcon(Icons.folder_open_rounded),
                ),
                TextButton(onPressed: () => _pickFont(context), child: Text(tr.change)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The app's own typeface, the default.
abstract final class AppFont {
  static const ownName = AppTypeface.defaultFamily;
}

Future<void> _pickFont(BuildContext context) async {
  final picked = await showDialog<(FontFamilyFiles?,)>(context: context, builder: (_) => const _FontDialog());
  if (picked == null) return;
  final ok = await Appearance.instance.setFont(picked.$1);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.couldntLoadFont('${picked.$1?.family}'))));
  }
}

/// Every font family in the device's font folders, searchable; Riflay's own first.
class _FontDialog extends StatefulWidget {
  const _FontDialog();

  @override
  State<_FontDialog> createState() => _FontDialogState();
}

class _FontDialogState extends State<_FontDialog> {
  late final Future<List<FontFamilyFiles>> _fonts = SystemFonts.scan();
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = Appearance.instance.fontFamily;
    final muted = settingsMuted(context);
    Widget row(String title, String subtitle, bool selected, VoidCallback onTap) => ListTile(
      dense: true,
      // In line with the dialog's title and search field.
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      title: Text(title),
      subtitle: Text(subtitle, style: muted),
      trailing: selected ? AppIcon(Icons.check_rounded, color: AppColors.accent) : null,
      onTap: onTap,
    );
    return AppDialog(
      title: Text(tr.font),
      // The list scrolls itself and runs edge to edge; the dialog keeps one height while the search narrows it.
      scrollable: false,
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        height: 460,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _query,
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: AppIcon(Icons.search_rounded),
                  hintText: tr.searchFonts,
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<FontFamilyFiles>>(
                future: _fonts,
                builder: (context, snap) {
                  final q = _query.text.trim().toLowerCase();
                  final fonts = [
                    for (final f in snap.data ?? const <FontFamilyFiles>[])
                      if (q.isEmpty || f.family.toLowerCase().contains(q)) f,
                  ];
                  return SmoothWheel(
                    builder: (_, wheel) => ListView(
                      controller: wheel,
                      children: [
                        if (q.isEmpty || AppFont.ownName.toLowerCase().contains(q))
                          row(
                            AppFont.ownName,
                            tr.riflaysOwnFont,
                            current == null,
                            () => Navigator.pop(context, (null,)),
                          ),
                        // The other typefaces in the app: no files to load.
                        for (final family in AppTypeface.bundled)
                          if (q.isEmpty || family.toLowerCase().contains(q))
                            row(
                              family,
                              tr.riflaysOwnFont,
                              current == family,
                              () => Navigator.pop(context, (FontFamilyFiles(family, const []),)),
                            ),
                        if (snap.connectionState != ConnectionState.done)
                          const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 6, rowSize: 28))
                        else
                          for (final f in fonts)
                            row(
                              f.family,
                              tr.fontFiles(f.files.length),
                              current == f.family,
                              () => Navigator.pop(context, (f,)),
                            ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel))],
    );
  }
}

class _LauncherIconTile extends StatefulWidget {
  const _LauncherIconTile();

  @override
  State<_LauncherIconTile> createState() => _LauncherIconTileState();
}

class _LauncherIconTileState extends State<_LauncherIconTile> {
  AppIconStyle? _current;
  bool _changing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final style = await AppIcons.current();
      if (mounted) setState(() => _current = style);
    } on PlatformException catch (error) {
      debugPrint('App icon setting unavailable: ${error.code}');
    } on MissingPluginException {
      // The running app may predate this channel after a Dart-only reload.
    }
  }

  Future<void> _choose(AppIconStyle style) async {
    if (_changing || _current == style) return;
    setState(() => _changing = true);
    try {
      await AppIcons.set(style);
      if (mounted) setState(() => _current = style);
    } on PlatformException catch (error) {
      debugPrint('App icon update failed: ${error.code}');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.appIconFailed)));
      await _load();
    } on MissingPluginException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.appIconFailed)));
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    if (current == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final options = [
      (AppIconStyle.original, tr.appIconOriginal),
      (AppIconStyle.violet, tr.appIconViolet),
      (AppIconStyle.midnight, tr.appIconMidnight),
      (AppIconStyle.jade, tr.appIconJade),
      (AppIconStyle.rose, tr.appIconRose),
      (AppIconStyle.amber, tr.appIconAmber),
      (AppIconStyle.plumPop, tr.appIconPlumPop),
      (AppIconStyle.creamMix, tr.appIconCreamMix),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(Icons.apps_rounded, size: 22, color: cs.onSurfaceVariant),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr.appIcon, style: text.bodyLarge),
                    const SizedBox(height: 2),
                    Text(tr.appIconSubtitle, style: settingsMuted(context)),
                  ],
                ),
              ),
              if (_changing)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: [
              for (final (style, label) in options)
                _AppIconPreviewCard(
                  style: style,
                  label: label,
                  selected: style == current,
                  enabled: !_changing,
                  onTap: () => _choose(style),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppIconPreviewCard extends StatelessWidget {
  const _AppIconPreviewCard({
    required this.style,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final AppIconStyle style;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accent = LauncherLogo.accentFor(style, AppLogo.accent);

    Widget preview() {
      if (style == AppIconStyle.original) {
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: const Color(0xFF141218), borderRadius: BorderRadius.circular(15)),
          alignment: Alignment.center,
          child: const AppLogo(size: 34, chevronColor: AppLogo.accent),
        );
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Image.asset(
          'assets/icon/launcher/${style.name}.png',
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: const Color(0xFF141218), borderRadius: BorderRadius.circular(15)),
            alignment: Alignment.center,
            child: LauncherLogo(style: style, size: 34),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 180)),
          curve: Curves.easeOut,
          width: 78,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? cs.primaryContainer.withValues(alpha: 0.45)
                : cs.surfaceContainerHigh.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant.withValues(alpha: 0.4),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: (selected ? accent : Colors.black).withValues(alpha: selected ? 0.35 : 0.22),
                          blurRadius: selected ? 10 : 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: preview(),
                  ),
                  if (selected)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.surface, width: 2),
                        ),
                        child: AppIcon(Icons.check_rounded, size: 12, color: cs.onPrimary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: text.labelSmall?.copyWith(
                  color: selected ? cs.primary : cs.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A theme, previewed in its own colours: a panel with a card, two lines of text and its accent.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.choice, required this.selected, required this.width});

  final ThemeChoice choice;
  final bool selected;
  final double width;

  /// Narrowest a card gets; the grid fits as many as this allows, at least two.
  static const minWidth = 132.0;

  @override
  Widget build(BuildContext context) {
    final p = Appearance.instance.paletteOf(choice);
    final dynamicTheme = choice == ThemeChoice.dynamic;
    final text = Theme.of(context).textTheme;
    Widget line(double width, Color color) => Container(
      width: width,
      height: 6,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: dynamicTheme ? tr.defaultThemeFollows : tr.themeNamed(choice.label),
      child: InkWell(
        onTap: () => Appearance.instance.setTheme(choice),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: width,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? AppColors.accent : AppColors.border, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 64,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(8)),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(6)),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(color: p.elevated, borderRadius: BorderRadius.circular(4)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [line(40, p.textPrimary), const SizedBox(height: 4), line(26, p.textMuted)],
                        ),
                      ),
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        choice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelMedium?.copyWith(
                          color: selected ? AppColors.textPrimary : AppColors.textSecondary,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (selected) AppIcon(Icons.check_circle_rounded, size: 16, color: AppColors.accent),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.choice, required this.selected});

  final AccentChoice choice;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    // "Theme" shows the current theme's own accent.
    final look = Appearance.instance;
    final palette = look.basePalette;
    final color = switch (choice) {
      AccentChoice.theme => palette.accent,
      AccentChoice.custom => look.customAccent,
      _ => choice.color,
    };
    final onColor = switch (choice) {
      AccentChoice.theme => palette.onAccent,
      AccentChoice.custom => onColorFor(look.customAccent),
      _ => choice.onColor,
    };
    return _swatch(context, color, onColor);
  }

  Widget _swatch(BuildContext context, Color color, Color onColor) => Tooltip(
    message: choice.label,
    child: Semantics(
      button: true,
      selected: selected,
      label: tr.accentNamed(choice.label),
      child: InkResponse(
        onTap: () async {
          if (choice != AccentChoice.custom) return Appearance.instance.setAccent(choice);
          final c = await showColorPicker(context, title: tr.accentColour, initial: Appearance.instance.customAccent);
          if (c != null) Appearance.instance.setCustomAccent(c);
        },
        radius: 22,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? AppColors.textPrimary : Colors.transparent, width: 2),
          ),
          child: selected
              ? AppIcon(Icons.check_rounded, size: 18, color: onColor)
              : choice == AccentChoice.theme
              ? AppIcon(Icons.auto_awesome_rounded, size: 14, color: onColor)
              : choice == AccentChoice.custom
              ? AppIcon(Icons.colorize_rounded, size: 16, color: onColor)
              : null,
        ),
      ),
    ),
  );
}

class _ColorButton extends StatelessWidget {
  const _ColorButton({required this.color, required this.label, required this.onTap});

  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.textSecondary, width: 2),
        ),
      ),
    ),
  );
}

/// − value + : one step per press, disabled at either end.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      backgroundColor: AppColors.tile,
      fixedSize: const Size(32, 32),
      minimumSize: const Size(32, 32),
      padding: EdgeInsets.zero,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: tr.smaller,
          style: style,
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const AppIcon(Icons.remove_rounded, size: 18),
        ),
        SizedBox(
          width: 56,
          child: Text(
            '$value $unit',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: tr.larger,
          style: style,
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const AppIcon(Icons.add_rounded, size: 18),
        ),
      ],
    );
  }
}

/// A slider that previews while dragging and saves when let go, so a drag
/// doesn't restyle the whole app on every frame.
class _SliderTile extends StatefulWidget {
  const _SliderTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final String Function(double) label;
  final ValueChanged<double> onChanged;

  @override
  State<_SliderTile> createState() => _SliderTileState();
}

class _SliderTileState extends State<_SliderTile> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final v = _dragging ?? widget.value;
    final muted = settingsMuted(context);
    return ListTile(
      leading: AppIcon(widget.icon),
      title: Row(
        children: [
          Expanded(child: Text(widget.title)),
          Text(widget.label(v), style: muted),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.subtitle != null) Text(widget.subtitle!, style: muted),
          Slider(
            value: v,
            min: widget.min,
            max: widget.max,
            onChanged: (x) => setState(() => _dragging = x),
            onChangeEnd: (x) {
              setState(() => _dragging = null);
              widget.onChanged(x);
            },
          ),
        ],
      ),
    );
  }
}
