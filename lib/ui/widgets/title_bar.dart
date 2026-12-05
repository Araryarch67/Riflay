import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../platform/host.dart';
import '../../services/layout_prefs.dart';
import '../theme.dart';
import 'app_logo.dart';
import '../../services/language.dart';
import 'app_icon.dart';

/// Desktop platforms draw their own title bar; mobile has none. The web build draws the same bar (Back / Forward,
/// Home and search along the top) in the browser tab, without what belongs to a window (dragging, its buttons).
@visibleForTesting
bool? debugCustomTitleBar;
bool get hasCustomTitleBar => debugCustomTitleBar ?? (hasNativeWindow || Host.isWeb);

/// A window of the app's own that `window_manager` sizes, drags and closes: the desktop apps, not a browser tab.
bool get hasNativeWindow => Host.isLinux || Host.isWindows || Host.isMacOS;

/// True while the desktop layout draws the title bar itself (with Back /
/// Forward, Home and search in it); the app frame then leaves its plain one out.
final titleBarInShell = ValueNotifier<bool>(false);

/// Draggable app-coloured title bar with window buttons.
/// macOS keeps its native traffic lights (TitleBarStyle.hidden overlays them),
/// so we only reserve room for them there.
///
/// [leading] and [center] fill it in the desktop layout; without them it shows
/// the app's name. The empty space around them drags the window.
class AppTitleBar extends StatefulWidget {
  const AppTitleBar({
    super.key,
    this.leading,
    this.center,
    this.height = AppTitleBar.plainHeight,
    this.pillControls = false,
  });

  static const plainHeight = 36.0;

  /// With Back / Forward and the search box in it.
  static const tallHeight = 64.0;

  /// Beside the full-height rail: Back / Forward only, the search being on its page.
  static const railHeight = 52.0;

  final Widget? leading;
  final Widget? center;
  final double height;

  /// Minimize, maximize and close grouped on a small pill, as beside the full-height rail.
  final bool pillControls;

  @override
  State<AppTitleBar> createState() => _AppTitleBarState();
}

class _AppTitleBarState extends State<AppTitleBar> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (!hasNativeWindow) return;
    windowManager.addListener(this);
    _sync();
  }

  @override
  void dispose() {
    if (hasNativeWindow) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _sync() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (mounted && maximized != _maximized) setState(() => _maximized = maximized);
    } catch (_) {
      // No window plugin (e.g. widget tests).
    }
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  void onWindowResized() => _sync();

  Future<void> _toggleMaximize() async =>
      await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget drag(Widget child) => !hasNativeWindow
        ? child
        : GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => windowManager.startDragging(),
            onDoubleTap: _toggleMaximize,
            child: child,
          );
    if (widget.center != null || widget.leading != null) {
      // The centre piece sits in the middle of the window, whatever the sides hold.
      return SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(child: drag(const SizedBox.expand())),
            Positioned.fill(
              child: Row(
                children: [
                  SizedBox(width: Host.isMacOS ? 80 : 12),
                  ?widget.leading,
                  const Spacer(),
                  if (hasNativeWindow && !Host.isMacOS)
                    widget.pillControls ? _pill(_windowControls()) : _windowControls()
                  else
                    const SizedBox(width: 12),
                ],
              ),
            ),
            if (widget.center != null)
              Center(
                child: FractionallySizedBox(widthFactor: 0.5, child: Center(child: widget.center)),
              ),
          ],
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => windowManager.startDragging(),
              onDoubleTap: _toggleMaximize,
              child: Padding(
                padding: EdgeInsets.only(left: Host.isMacOS ? 80 : 14),
                child: Row(
                  children: [
                    const AppLogo(size: 16),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Riflay',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: text.labelLarge?.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!Host.isMacOS) _windowControls(),
        ],
      ),
    );
  }

  Widget _pill(Widget controls) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
    child: DecoratedBox(
      decoration: BoxDecoration(color: AppColors.tile, borderRadius: LayoutPrefs.corner(6)),
      child: ClipRRect(borderRadius: LayoutPrefs.corner(6), child: controls),
    ),
  );

  /// Minimize, maximize and close; hidden with Settings › Pages & navigation › Window buttons (tiling window managers),
  /// leaving a little room at the edge.
  Widget _windowControls() => ListenableBuilder(
    listenable: LayoutPrefs.instance,
    builder: (context, _) => LayoutPrefs.instance.windowButtons
        ? Row(mainAxisSize: MainAxisSize.min, children: _windowButtons())
        : const SizedBox(width: 12),
  );

  List<Widget> _windowButtons() => [
    _WindowButton(tooltip: tr.minimize, icon: Icons.remove_rounded, onPressed: windowManager.minimize),
    _WindowButton(
      tooltip: _maximized ? tr.windowRestore : tr.maximize,
      icon: _maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
      iconSize: _maximized ? 13 : 15,
      onPressed: _toggleMaximize,
    ),
    _WindowButton(tooltip: tr.close, icon: Icons.close_rounded, onPressed: windowManager.close, danger: true),
  ];
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 16,
    this.danger = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconSize;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    // Semantics instead of Tooltip: the title bar lives above the Navigator's Overlay.
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Container(
            width: 46,
            height: AppTitleBar.plainHeight,
            color: _hover ? (widget.danger ? const Color(0xFFC42B1C) : AppColors.hover) : Colors.transparent,
            child: AppIcon(
              widget.icon,
              size: widget.iconSize,
              color: _hover ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
