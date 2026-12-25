import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SingleActivator;
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/features.dart';
import '../platform/global_hotkeys.dart';
import 'language.dart';

/// What a keyboard shortcut or global hotkey does. The shell maps each to a callback.
enum AppAction {
  playPause,
  next,
  previous,
  seekForward,
  seekBackward,
  volumeUp,
  volumeDown,
  search,
  back,
  forward,
  pasteLink,
  fullScreen,
  showWindow,
  help;

  /// Whether this action makes sense as a system-wide global hotkey (when minimized to tray).
  bool get supportsGlobal => switch (this) {
    playPause || next || previous || seekForward || seekBackward || volumeUp || volumeDown || showWindow => true,
    search || back || forward || pasteLink || fullScreen || help => false,
  };

  /// Whether this action has an in-app shortcut entry.
  bool get supportsInApp => this != showWindow;
}

/// Human-readable label for an [AppAction] in the active language.
String actionLabel(AppAction action) => switch (action) {
  AppAction.playPause => tr.scPlayPause,
  AppAction.next => tr.scNext,
  AppAction.previous => tr.scPrevious,
  AppAction.seekBackward => tr.scSeekBackward,
  AppAction.seekForward => tr.scSeekForward,
  AppAction.volumeUp => tr.scVolumeUp,
  AppAction.volumeDown => tr.scVolumeDown,
  AppAction.search => tr.navSearch,
  AppAction.back => tr.scBack,
  AppAction.forward => tr.scForward,
  AppAction.pasteLink => tr.scPasteLink,
  AppAction.fullScreen => tr.scFullScreen,
  AppAction.showWindow => tr.scShowWindow,
  AppAction.help => tr.scHelp,
};

/// A serializable key combination (trigger key + modifiers).
@immutable
class KeyCombo {
  const KeyCombo(this.key, {this.control = false, this.alt = false, this.shift = false, this.meta = false});

  final LogicalKeyboardKey key;
  final bool control;
  final bool alt;
  final bool shift;
  final bool meta;

  bool get hasModifier => control || alt || shift || meta;

  /// Function keys (F1–F12) and dedicated media keys can safely be bound globally without modifiers.
  bool get isFunctionOrMediaKey =>
      (key.keyId >= LogicalKeyboardKey.f1.keyId && key.keyId <= LogicalKeyboardKey.f12.keyId) ||
      key == LogicalKeyboardKey.mediaPlayPause ||
      key == LogicalKeyboardKey.mediaStop ||
      key == LogicalKeyboardKey.mediaTrackNext ||
      key == LogicalKeyboardKey.mediaTrackPrevious ||
      key == LogicalKeyboardKey.audioVolumeUp ||
      key == LogicalKeyboardKey.audioVolumeDown ||
      key == LogicalKeyboardKey.audioVolumeMute;

  /// Global hotkeys must include a modifier (Ctrl/Alt/Shift/Win) unless they are a function or media key,
  /// preventing users from accidentally hijacking plain letter typing across the OS.
  bool get validForGlobal => hasModifier || isFunctionOrMediaKey;

  SingleActivator toActivator() => SingleActivator(key, control: control, alt: alt, shift: shift, meta: meta);

  /// Formats the combo for display (e.g. `Ctrl+Alt+→`, `⌘⇧P`, `Space`).
  String format({bool macOS = false, String spaceLabel = 'Space'}) {
    final parts = <String>[
      if (control) macOS ? '⌃' : 'Ctrl',
      if (alt) macOS ? '⌥' : 'Alt',
      if (shift) macOS ? '⇧' : 'Shift',
      if (meta) macOS ? '⌘' : 'Win',
      _keyLabel(key, spaceLabel: spaceLabel),
    ];
    return macOS ? parts.join() : parts.join('+');
  }

  Map<String, dynamic> toJson() => {
    'k': key.keyId,
    if (control) 'c': true,
    if (alt) 'a': true,
    if (shift) 's': true,
    if (meta) 'm': true,
  };

  static KeyCombo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['k'];
    if (id is! int) return null;
    final key = LogicalKeyboardKey.findKeyByKeyId(id) ?? LogicalKeyboardKey(id);
    return KeyCombo(
      key,
      control: raw['c'] == true,
      alt: raw['a'] == true,
      shift: raw['s'] == true,
      meta: raw['m'] == true,
    );
  }

  /// True for standalone modifier keys that cannot act as the main trigger of a shortcut.
  static bool isModifierKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.controlLeft ||
      key == LogicalKeyboardKey.controlRight ||
      key == LogicalKeyboardKey.control ||
      key == LogicalKeyboardKey.shiftLeft ||
      key == LogicalKeyboardKey.shiftRight ||
      key == LogicalKeyboardKey.shift ||
      key == LogicalKeyboardKey.altLeft ||
      key == LogicalKeyboardKey.altRight ||
      key == LogicalKeyboardKey.alt ||
      key == LogicalKeyboardKey.metaLeft ||
      key == LogicalKeyboardKey.metaRight ||
      key == LogicalKeyboardKey.meta ||
      key == LogicalKeyboardKey.capsLock ||
      key == LogicalKeyboardKey.numLock ||
      key == LogicalKeyboardKey.scrollLock;

  static String _keyLabel(LogicalKeyboardKey key, {required String spaceLabel}) {
    if (key == LogicalKeyboardKey.space) return spaceLabel;
    if (key == LogicalKeyboardKey.arrowLeft) return '←';
    if (key == LogicalKeyboardKey.arrowRight) return '→';
    if (key == LogicalKeyboardKey.arrowUp) return '↑';
    if (key == LogicalKeyboardKey.arrowDown) return '↓';
    if (key == LogicalKeyboardKey.enter) return 'Enter';
    if (key == LogicalKeyboardKey.backspace) return 'Backspace';
    if (key == LogicalKeyboardKey.delete) return 'Del';
    if (key == LogicalKeyboardKey.escape) return 'Esc';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.pageUp) return 'PgUp';
    if (key == LogicalKeyboardKey.pageDown) return 'PgDn';
    if (key == LogicalKeyboardKey.mediaPlayPause) return 'Media Play/Pause';
    if (key == LogicalKeyboardKey.mediaTrackNext) return 'Media Next';
    if (key == LogicalKeyboardKey.mediaTrackPrevious) return 'Media Prev';
    if (key == LogicalKeyboardKey.mediaStop) return 'Media Stop';
    if (key == LogicalKeyboardKey.audioVolumeUp) return 'Vol+';
    if (key == LogicalKeyboardKey.audioVolumeDown) return 'Vol-';
    if (key == LogicalKeyboardKey.audioVolumeMute) return 'Mute';
    final label = key.keyLabel;
    if (label.isEmpty) return key.debugName ?? 'Key';
    return label.length == 1 ? label.toUpperCase() : label;
  }

  @override
  bool operator ==(Object other) =>
      other is KeyCombo &&
      other.key == key &&
      other.control == control &&
      other.alt == alt &&
      other.shift == shift &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(key, control, alt, shift, meta);
}

/// Manages customizable in-app keyboard shortcuts and desktop system-wide global hotkeys.
class ShortcutsService extends ChangeNotifier {
  ShortcutsService._();

  static final instance = ShortcutsService._();

  static const _inAppKey = 'shortcuts.inApp.v1';
  static const _globalKey = 'shortcuts.global.v1';
  static const _globalEnabledKey = 'shortcuts.globalEnabled.v1';

  /// Default primary in-app shortcut for each action.
  static final Map<AppAction, KeyCombo> defaultInApp = {
    AppAction.playPause: const KeyCombo(LogicalKeyboardKey.space),
    AppAction.next: const KeyCombo(LogicalKeyboardKey.arrowRight, control: true),
    AppAction.previous: const KeyCombo(LogicalKeyboardKey.arrowLeft, control: true),
    AppAction.seekBackward: const KeyCombo(LogicalKeyboardKey.arrowLeft, shift: true),
    AppAction.seekForward: const KeyCombo(LogicalKeyboardKey.arrowRight, shift: true),
    AppAction.volumeUp: const KeyCombo(LogicalKeyboardKey.arrowUp, control: true),
    AppAction.volumeDown: const KeyCombo(LogicalKeyboardKey.arrowDown, control: true),
    AppAction.search: const KeyCombo(LogicalKeyboardKey.keyK, control: true),
    AppAction.back: const KeyCombo(LogicalKeyboardKey.arrowLeft, alt: true),
    AppAction.forward: const KeyCombo(LogicalKeyboardKey.arrowRight, alt: true),
    AppAction.pasteLink: const KeyCombo(LogicalKeyboardKey.keyV, control: true),
    AppAction.fullScreen: const KeyCombo(LogicalKeyboardKey.f11),
    AppAction.help: const KeyCombo(LogicalKeyboardKey.slash, control: true),
  };

  /// User overrides for in-app shortcuts. Present key with `null` value means explicitly unbound;
  /// absent key means use [defaultInApp].
  final Map<AppAction, KeyCombo?> _inAppOverrides = {};

  /// Configured global hotkeys (desktop only).
  final Map<AppAction, KeyCombo> _globalBindings = {};

  /// Actions whose global hotkey could not be registered with the OS (e.g. conflict with another app).
  final Set<AppAction> _globalConflicts = {};

  bool _globalEnabled = true;
  bool _globalSupported = false;
  bool _recording = false;
  Future<void>? _loading;

  /// Callback invoked when a registered global hotkey is pressed outside (or inside) the app.
  void Function(AppAction action)? onGlobalAction;

  bool get globalEnabled => _globalEnabled;
  bool get globalSupported => _globalSupported;
  bool get recording => _recording;
  Set<AppAction> get globalConflicts => Set.unmodifiable(_globalConflicts);

  bool get hasCustomizations => _inAppOverrides.isNotEmpty || _globalBindings.isNotEmpty;

  /// Temporarily pauses shortcut execution while the user is recording a new key combination.
  void setRecording(bool value) {
    if (_recording == value) return;
    _recording = value;
  }

  /// Active in-app combo for [action], or null if the user explicitly unbound it.
  KeyCombo? inAppCombo(AppAction action) {
    if (_inAppOverrides.containsKey(action)) return _inAppOverrides[action];
    return defaultInApp[action];
  }

  /// Whether [action]'s in-app shortcut differs from its default.
  bool isInAppCustomized(AppAction action) => _inAppOverrides.containsKey(action);

  /// Configured global hotkey for [action], or null if unset.
  KeyCombo? globalCombo(AppAction action) => _globalBindings[action];

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    _globalEnabled = prefs.getBool(_globalEnabledKey) ?? true;

    _inAppOverrides.clear();
    final rawInApp = prefs.getString(_inAppKey);
    if (rawInApp != null) {
      try {
        final decoded = jsonDecode(rawInApp);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final action = _actionByName(entry.key.toString());
            if (action == null || !action.supportsInApp) continue;
            _inAppOverrides[action] = entry.value == null ? null : KeyCombo.fromJson(entry.value);
          }
        }
      } catch (e) {
        debugPrint('ShortcutsService: failed to parse in-app overrides: $e');
      }
    }

    _globalBindings.clear();
    final rawGlobal = prefs.getString(_globalKey);
    if (rawGlobal != null) {
      try {
        final decoded = jsonDecode(rawGlobal);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final action = _actionByName(entry.key.toString());
            final combo = KeyCombo.fromJson(entry.value);
            if (action == null || !action.supportsGlobal || combo == null) continue;
            _globalBindings[action] = combo;
          }
        }
      } catch (e) {
        debugPrint('ShortcutsService: failed to parse global hotkeys: $e');
      }
    }

    if (Features.globalHotkeys) {
      GlobalHotkeysPlatform.setHandler(_handleNativeHotkey, onRejected: _handleRejected);
      _globalSupported = await GlobalHotkeysPlatform.isSupported();
      await _syncAllGlobal();
    }
    notifyListeners();
  }

  void _handleNativeHotkey(int id) {
    if (_recording || !_globalEnabled) return;
    final action = _actionFromId(id);
    if (action != null && _globalBindings.containsKey(action)) {
      onGlobalAction?.call(action);
    }
  }

  void _handleRejected(int id) {
    final action = _actionFromId(id);
    if (action == null || !_globalBindings.containsKey(action)) return;
    _globalConflicts.add(action);
    notifyListeners();
  }

  /// Gives the global hotkeys back as the app quits: some desktops would keep them from other apps after it is gone.
  Future<void> releaseGlobal() async {
    if (!_globalSupported || _globalBindings.isEmpty) return;
    await GlobalHotkeysPlatform.unregisterAll().timeout(const Duration(seconds: 1), onTimeout: () {});
  }

  Future<void> setInAppCombo(AppAction action, KeyCombo? combo) async {
    if (!action.supportsInApp) return;
    if (combo == defaultInApp[action]) {
      _inAppOverrides.remove(action);
    } else {
      _inAppOverrides[action] = combo;
    }
    notifyListeners();
    await _saveInApp();
  }

  Future<void> resetInAppCombo(AppAction action) async {
    if (!_inAppOverrides.containsKey(action)) return;
    _inAppOverrides.remove(action);
    notifyListeners();
    await _saveInApp();
  }

  Future<void> setGlobalEnabled(bool enabled) async {
    if (_globalEnabled == enabled) return;
    _globalEnabled = enabled;
    await _syncAllGlobal();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_globalEnabledKey, enabled);
  }

  /// Sets or clears a global hotkey for [action]. Returns true if cleared, disabled, or registered cleanly with the OS;
  /// returns false if OS registration failed (conflict or unsupported key).
  Future<bool> setGlobalCombo(AppAction action, KeyCombo? combo) async {
    if (!action.supportsGlobal) return false;
    final id = _idForAction(action);

    if (combo == null) {
      _globalBindings.remove(action);
      _globalConflicts.remove(action);
      if (_globalSupported) await GlobalHotkeysPlatform.unregister(id);
      notifyListeners();
      await _saveGlobal();
      return true;
    }

    if (!combo.validForGlobal) return false;

    // Remove the same combo from any other global action to prevent self-conflicts.
    final duplicate = _globalBindings.entries
        .where((e) => e.key != action && e.value == combo)
        .map((e) => e.key)
        .toList();
    for (final other in duplicate) {
      _globalBindings.remove(other);
      _globalConflicts.remove(other);
      if (_globalSupported) await GlobalHotkeysPlatform.unregister(_idForAction(other));
    }

    if (_globalSupported) await GlobalHotkeysPlatform.unregister(id);
    _globalBindings[action] = combo;

    var ok = true;
    if (_globalEnabled && _globalSupported) {
      ok = await GlobalHotkeysPlatform.register(
        id: id,
        key: combo.key,
        control: combo.control,
        alt: combo.alt,
        shift: combo.shift,
        meta: combo.meta,
        label: actionLabel(action),
      );
      if (ok) {
        _globalConflicts.remove(action);
      } else {
        _globalConflicts.add(action);
      }
    } else {
      _globalConflicts.remove(action);
    }

    notifyListeners();
    await _saveGlobal();
    return ok;
  }

  Future<void> resetAll() async {
    _inAppOverrides.clear();
    _globalBindings.clear();
    _globalConflicts.clear();
    if (_globalSupported) await GlobalHotkeysPlatform.unregisterAll();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_inAppKey);
    await prefs.remove(_globalKey);
  }

  Future<void> _syncAllGlobal() async {
    _globalConflicts.clear();
    if (!_globalSupported) return;
    await GlobalHotkeysPlatform.unregisterAll();
    if (!_globalEnabled) return;
    for (final entry in _globalBindings.entries) {
      final ok = await GlobalHotkeysPlatform.register(
        id: _idForAction(entry.key),
        key: entry.value.key,
        control: entry.value.control,
        alt: entry.value.alt,
        shift: entry.value.shift,
        meta: entry.value.meta,
        label: actionLabel(entry.key),
      );
      if (!ok) _globalConflicts.add(entry.key);
    }
  }

  Future<void> _saveInApp() async {
    final prefs = await SharedPreferences.getInstance();
    if (_inAppOverrides.isEmpty) {
      await prefs.remove(_inAppKey);
      return;
    }
    final map = {for (final e in _inAppOverrides.entries) e.key.name: e.value?.toJson()};
    await prefs.setString(_inAppKey, jsonEncode(map));
  }

  Future<void> _saveGlobal() async {
    final prefs = await SharedPreferences.getInstance();
    if (_globalBindings.isEmpty) {
      await prefs.remove(_globalKey);
      return;
    }
    final map = {for (final e in _globalBindings.entries) e.key.name: e.value.toJson()};
    await prefs.setString(_globalKey, jsonEncode(map));
  }

  static int _idForAction(AppAction action) => 0x5246 + action.index;

  static AppAction? _actionFromId(int id) {
    final idx = id - 0x5246;
    if (idx < 0 || idx >= AppAction.values.length) return null;
    return AppAction.values[idx];
  }

  static AppAction? _actionByName(String name) {
    for (final a in AppAction.values) {
      if (a.name == name) return a;
    }
    return null;
  }

  @visibleForTesting
  void resetForTest({bool globalSupported = false}) {
    _loading = null;
    _inAppOverrides.clear();
    _globalBindings.clear();
    _globalConflicts.clear();
    _globalEnabled = true;
    _globalSupported = globalSupported;
    _recording = false;
    onGlobalAction = null;
  }
}
