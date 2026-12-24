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
/// theme's own background behind it once the see-through intro is over.
class WindowRedraw with WindowListener {
  WindowRedraw({void Function()? draw}) : _draw = draw ?? _forceFrame;

  static final instance = WindowRedraw();
  static const _channel = MethodChannel('riflay/window');

  /// When to draw after the last event: at once, after the compositor's animation, and once more for a slow GPU.
  static const _after = [Duration(milliseconds: 60), Duration(milliseconds: 400), Duration(milliseconds: 1200)];

  final void Function() _draw;
  final _timers = <Timer>[];
  int? _backdrop;
  bool _started = false;

  void start() {
    if (_started || !Host.isLinux) return;
    _started = true;
    windowManager.addListener(this);
    _backdropSources.addListener(_applyBackdrop);
    _applyBackdrop();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    windowManager.removeListener(this);
    _backdropSources.removeListener(_applyBackdrop);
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
        _cancel();
        _timers.addAll([for (final after in _after) Timer(after, _draw)]);
    }
  }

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
    final argb = backdrop(
      intro: SplashWindow.active.value,
      mini: miniPlayer.value,
      windowOpacity: look.windowOpacity,
      componentOpacity: look.componentOpacity,
      background: look.palette.background.toARGB32(),
    );
    if (argb == _backdrop) return;
    _backdrop = argb;
    _channel.invokeMethod<void>('setBackdrop', argb).catchError((Object _) {});
  }
}
