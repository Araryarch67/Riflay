import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../platform/host.dart';
import '../ui/player/mini_window.dart' show miniPlayer;
import 'appearance.dart';
import 'desktop_visibility.dart';
import 'splash_window.dart';

/// Linux: keeps the window from staying blank. On Hyprland it was once left empty, the wallpaper showing through, with
/// the app still running: a frame lost while the window changed size or was out of sight stays lost until something
/// on screen changes. So the page is drawn again each time the window comes back or changes, and the window has the
/// theme's own background behind it meanwhile, once the see-through intro is over.
///
/// Only meanwhile ([guardFor]): GTK fills that background on the processor, all of the window for every frame, under a
/// page that covers it anyway (7-10% of a core while a music video played on a 2560x1600 screen).
class WindowRedraw with WindowListener {
  WindowRedraw({void Function()? draw, void Function(int argb)? setBackdrop})
    : _draw = draw ?? _forceFrame,
      _setBackdrop = setBackdrop ?? _sendBackdrop;

  static final instance = WindowRedraw();
  static const _channel = MethodChannel('riflay/window');

  /// When to draw after the last event: at once, after the compositor's animation, and once more for a slow GPU.
  static const _after = [Duration(milliseconds: 60), Duration(milliseconds: 400), Duration(milliseconds: 1200)];

  /// How long the background stays after the window came back or changed: past the last redraw in [_after].
  static const guardFor = Duration(seconds: 3);

  final void Function() _draw;
  final void Function(int argb) _setBackdrop;
  Timer? _unguard;
  final _timers = <Timer>[];
  int? _backdrop;
  bool _started = false;

  void start() {
    if (_started || !Host.isLinux) return;
    _started = true;
    windowManager.addListener(this);
    _backdropSources.addListener(_applyBackdrop);
    SplashWindow.active.addListener(guard);
    DesktopVisibility.instance.addListener(guard);
    guard();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    windowManager.removeListener(this);
    _backdropSources.removeListener(_applyBackdrop);
    SplashWindow.active.removeListener(guard);
    DesktopVisibility.instance.removeListener(guard);
    _unguard?.cancel();
    _unguard = null;
    _cancel();
  }

  static final _backdropSources = Listenable.merge([SplashWindow.active, miniPlayer, Appearance.instance]);

  static void _forceFrame() {
    if (DesktopVisibility.instance.value) SchedulerBinding.instance.scheduleForcedFrame();
  }

  void _cancel() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  @override
  void onWindowEvent(String eventName) {
    switch (eventName) {
      case 'focus' ||
          'show' ||
          'restore' ||
          'resize' ||
          'maximize' ||
          'unmaximize' ||
          'enter-full-screen' ||
          'leave-full-screen':
        guard();
        _cancel();
        _timers.addAll([for (final after in _after) Timer(after, _draw)]);
    }
  }

  /// Puts the background behind the page for [guardFor]; for as long as the window is out of sight, so it is there
  /// already in the first frame when it comes back.
  void guard() {
    _unguard?.cancel();
    _unguard = Timer(guardFor, () {
      _unguard = null;
      if (DesktopVisibility.instance.value) _applyBackdrop();
    });
    _applyBackdrop();
  }

  bool get _guarding => _unguard != null || !DesktopVisibility.instance.value;

  static void _sendBackdrop(int argb) =>
      _channel.invokeMethod<void>('setBackdrop', argb).catchError((Object _) {}).ignore();

  /// The colour behind the page: clear while the intro or the mini player shows the desktop around it, or when
  /// Settings › Appearance lets the desktop through.
  static int backdrop({
    required bool intro,
    required bool mini,
    required double windowOpacity,
    required double componentOpacity,
    required int background,
  }) => intro || mini || windowOpacity < 1 || componentOpacity < 1 ? 0 : background | 0xFF000000;

  void _applyBackdrop() {
    final look = Appearance.instance;
    final argb = _guarding
        ? backdrop(
            intro: SplashWindow.active.value,
            mini: miniPlayer.value,
            windowOpacity: look.windowOpacity,
            componentOpacity: look.componentOpacity,
            background: look.palette.background.toARGB32(),
          )
        : 0;
    if (argb == _backdrop) return;
    _backdrop = argb;
    _setBackdrop(argb);
  }
}
