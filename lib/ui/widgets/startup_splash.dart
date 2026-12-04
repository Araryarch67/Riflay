import 'dart:async';

import 'package:flutter/material.dart';

import '../../platform/app_icons.dart';
import '../../platform/host.dart';
import '../../services/layout_prefs.dart';
import '../../services/splash_window.dart';
import '../theme.dart';
import 'app_logo.dart';
import 'desktop_intro.dart';

/// Shows the app mark while the library loads, once per launch: on native apps with full motion the animated
/// [DesktopIntro] (in its own see-through window where [SplashWindow] made one), otherwise the plain mark briefly.
class StartupSplash extends StatefulWidget {
  const StartupSplash({
    super.key,
    required this.ready,
    required this.child,
    this.intro,
    this.iconStyle = AppIconStyle.original,
  });

  final Future<void> ready;
  final Widget child;
  final AppIconStyle iconStyle;

  /// Whether to play the animated intro; by default on native apps with full motion (Reduced, Off and
  /// Lightweight keep the plain mark).
  final bool? intro;

  /// True while the splash is on screen; the film grain stays off it.
  static final covering = ValueNotifier(false);

  static bool get _introByDefault => !Host.isWeb && LayoutPrefs.effectiveMotion == Motion.full;

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash> {
  // Decided once: a setting changing mid-launch mustn't swap one splash for the other.
  // The intro window always plays the intro: it is what turns the window back into the app's.
  late final bool _window = SplashWindow.active.value;
  late final bool _intro = _window || (widget.intro ?? StartupSplash._introByDefault);
  Timer? _timer;
  bool _loaded = false;
  bool _elapsed = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    // Safe in initState: the splash is the first route, built before GrainOverlay starts listening.
    StartupSplash.covering.value = true;
    if (_intro) return;
    widget.ready.then((_) {
      _loaded = true;
      _finish();
    }).ignore(); // The startup caller owns load errors.
    // Count from the first visible frame, including on a fast launch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(const Duration(milliseconds: 500), () {
        _elapsed = true;
        _finish();
      });
    });
  }

  void _finish() {
    if (mounted && _loaded && _elapsed && !_finished) {
      setState(() => _finished = true);
      StartupSplash.covering.value = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_intro) {
      return DesktopIntro(
        ready: widget.ready,
        iconStyle: widget.iconStyle,
        transparent: _window,
        onFirstFrame: _window ? SplashWindow.show : null,
        beforeApp: () async {
          if (_window) await SplashWindow.close();
          StartupSplash.covering.value = false;
        },
        afterApp: _window ? SplashWindow.reveal : null,
        child: widget.child,
      );
    }
    return _finished
        ? widget.child
        : ColoredBox(
            color: AppColors.of(context).background,
            child: Center(
              child: Semantics(
                label: 'Riflay',
                image: true,
                child: LauncherLogo(style: widget.iconStyle, size: 96),
              ),
            ),
          );
  }
}
