import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'linux_hotkeys.dart';

/// System-wide global hotkeys: a native bridge on Windows, macOS and Linux with X11, and [LinuxHotkeys] on Wayland.
///
/// Uses the `riflay/global_hotkeys` MethodChannel hosted by the desktop runner so no third-party native plugin is
/// required. Modifier flags use the shared bitmask: 1 = Alt, 2 = Ctrl, 4 = Shift, 8 = Meta/Win/Cmd.
abstract final class GlobalHotkeysPlatform {
  static const _channel = MethodChannel('riflay/global_hotkeys');
  static void Function(int id)? _handler, _onRejected;
  static bool _initialized = false;

  /// A Wayland session's way to hotkeys; null everywhere the runner registers them.
  @visibleForTesting
  static LinuxHotkeys? wayland;

  /// Modifier bitmask matching Win32 `MOD_ALT | MOD_CONTROL | MOD_SHIFT | MOD_WIN`.
  static const int modAlt = 1;
  static const int modControl = 2;
  static const int modShift = 4;
  static const int modMeta = 8;

  static bool get supported => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  /// [onRejected]: the desktop turned down a hotkey after [register] had returned.
  static void setHandler(void Function(int id)? onPressed, {void Function(int id)? onRejected}) {
    _handler = onPressed;
    _onRejected = onRejected;
    if (!_initialized && supported) {
      _initialized = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onHotkey' && call.arguments is int) {
          _handler?.call(call.arguments as int);
        }
      });
    }
  }

  /// Queries the native runner whether global hotkeys are active in the current session
  /// (false on a Wayland desktop that has no way to them).
  static Future<bool> isSupported() async {
    if (!supported) return false;
    if (Platform.isLinux && (wayland ??= await LinuxHotkeys.find()) != null) {
      wayland!
        ..onPressed = ((id) => _handler?.call(id))
        ..onRejected = ((id) => _onRejected?.call(id));
      return true;
    }
    try {
      return (await _channel.invokeMethod<bool>('isSupported')) ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('GlobalHotkeysPlatform.isSupported failed: $e');
      return false;
    }
  }

  /// Registers a global hotkey with the OS. Returns true on success, false if the key is unsupported or already
  /// claimed by another application.
  static Future<bool> register({
    required int id,
    required LogicalKeyboardKey key,
    required bool control,
    required bool alt,
    required bool shift,
    required bool meta,
    String label = '',
  }) async {
    if (!supported) return false;
    if (wayland case final wayland?) {
      try {
        return await wayland.register(
          Hotkey(id, key, control: control, alt: alt, shift: shift, meta: meta, label: label),
        );
      } catch (e) {
        debugPrint('GlobalHotkeysPlatform.register($id) failed: $e');
        return false;
      }
    }
    final keyCode = _nativeKeyCode(key);
    if (keyCode == null) return false;
    final modifiers = (alt ? modAlt : 0) | (control ? modControl : 0) | (shift ? modShift : 0) | (meta ? modMeta : 0);
    try {
      return (await _channel.invokeMethod<bool>('register', {'id': id, 'keyCode': keyCode, 'modifiers': modifiers})) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('GlobalHotkeysPlatform.register($id) failed: $e');
      return false;
    }
  }

  static Future<void> unregister(int id) async {
    if (!supported) return;
    try {
      if (wayland case final wayland?) return await wayland.unregister(id);
      await _channel.invokeMethod<void>('unregister', {'id': id});
    } on MissingPluginException {
      // No native handler (e.g. unit tests).
    } catch (e) {
      debugPrint('GlobalHotkeysPlatform.unregister($id) failed: $e');
    }
  }

  static Future<void> unregisterAll() async {
    if (!supported) return;
    try {
      if (wayland case final wayland?) return await wayland.unregisterAll();
      await _channel.invokeMethod<void>('unregisterAll');
    } on MissingPluginException {
      // No native handler (e.g. unit tests).
    } catch (e) {
      debugPrint('GlobalHotkeysPlatform.unregisterAll failed: $e');
    }
  }

  static int? _nativeKeyCode(LogicalKeyboardKey key) {
    if (Platform.isWindows) return _windowsVk[key];
    if (Platform.isMacOS) return _macKeyCode[key];
    if (Platform.isLinux) return _x11KeySym[key];
    return null;
  }

  static final Map<LogicalKeyboardKey, int> _windowsVk = {
    LogicalKeyboardKey.keyA: 0x41,
    LogicalKeyboardKey.keyB: 0x42,
    LogicalKeyboardKey.keyC: 0x43,
    LogicalKeyboardKey.keyD: 0x44,
    LogicalKeyboardKey.keyE: 0x45,
    LogicalKeyboardKey.keyF: 0x46,
    LogicalKeyboardKey.keyG: 0x47,
    LogicalKeyboardKey.keyH: 0x48,
    LogicalKeyboardKey.keyI: 0x49,
    LogicalKeyboardKey.keyJ: 0x4A,
    LogicalKeyboardKey.keyK: 0x4B,
    LogicalKeyboardKey.keyL: 0x4C,
    LogicalKeyboardKey.keyM: 0x4D,
    LogicalKeyboardKey.keyN: 0x4E,
    LogicalKeyboardKey.keyO: 0x4F,
    LogicalKeyboardKey.keyP: 0x50,
    LogicalKeyboardKey.keyQ: 0x51,
    LogicalKeyboardKey.keyR: 0x52,
    LogicalKeyboardKey.keyS: 0x53,
    LogicalKeyboardKey.keyT: 0x54,
    LogicalKeyboardKey.keyU: 0x55,
    LogicalKeyboardKey.keyV: 0x56,
    LogicalKeyboardKey.keyW: 0x57,
    LogicalKeyboardKey.keyX: 0x58,
    LogicalKeyboardKey.keyY: 0x59,
    LogicalKeyboardKey.keyZ: 0x5A,
    LogicalKeyboardKey.digit0: 0x30,
    LogicalKeyboardKey.digit1: 0x31,
    LogicalKeyboardKey.digit2: 0x32,
    LogicalKeyboardKey.digit3: 0x33,
    LogicalKeyboardKey.digit4: 0x34,
    LogicalKeyboardKey.digit5: 0x35,
    LogicalKeyboardKey.digit6: 0x36,
    LogicalKeyboardKey.digit7: 0x37,
    LogicalKeyboardKey.digit8: 0x38,
    LogicalKeyboardKey.digit9: 0x39,
    LogicalKeyboardKey.f1: 0x70,
    LogicalKeyboardKey.f2: 0x71,
    LogicalKeyboardKey.f3: 0x72,
    LogicalKeyboardKey.f4: 0x73,
    LogicalKeyboardKey.f5: 0x74,
    LogicalKeyboardKey.f6: 0x75,
    LogicalKeyboardKey.f7: 0x76,
    LogicalKeyboardKey.f8: 0x77,
    LogicalKeyboardKey.f9: 0x78,
    LogicalKeyboardKey.f10: 0x79,
    LogicalKeyboardKey.f11: 0x7A,
    LogicalKeyboardKey.f12: 0x7B,
    LogicalKeyboardKey.space: 0x20,
    LogicalKeyboardKey.enter: 0x0D,
    LogicalKeyboardKey.tab: 0x09,
    LogicalKeyboardKey.backspace: 0x08,
    LogicalKeyboardKey.delete: 0x2E,
    LogicalKeyboardKey.insert: 0x2D,
    LogicalKeyboardKey.home: 0x24,
    LogicalKeyboardKey.end: 0x23,
    LogicalKeyboardKey.pageUp: 0x21,
    LogicalKeyboardKey.pageDown: 0x22,
    LogicalKeyboardKey.arrowLeft: 0x25,
    LogicalKeyboardKey.arrowUp: 0x26,
    LogicalKeyboardKey.arrowRight: 0x27,
    LogicalKeyboardKey.arrowDown: 0x28,
    LogicalKeyboardKey.minus: 0xBD,
    LogicalKeyboardKey.equal: 0xBB,
    LogicalKeyboardKey.bracketLeft: 0xDB,
    LogicalKeyboardKey.bracketRight: 0xDD,
    LogicalKeyboardKey.backslash: 0xDC,
    LogicalKeyboardKey.semicolon: 0xBA,
    LogicalKeyboardKey.quote: 0xDE,
    LogicalKeyboardKey.comma: 0xBC,
    LogicalKeyboardKey.period: 0xBE,
    LogicalKeyboardKey.slash: 0xBF,
    LogicalKeyboardKey.backquote: 0xC0,
    LogicalKeyboardKey.numpad0: 0x60,
    LogicalKeyboardKey.numpad1: 0x61,
    LogicalKeyboardKey.numpad2: 0x62,
    LogicalKeyboardKey.numpad3: 0x63,
    LogicalKeyboardKey.numpad4: 0x64,
    LogicalKeyboardKey.numpad5: 0x65,
    LogicalKeyboardKey.numpad6: 0x66,
    LogicalKeyboardKey.numpad7: 0x67,
    LogicalKeyboardKey.numpad8: 0x68,
    LogicalKeyboardKey.numpad9: 0x69,
    LogicalKeyboardKey.numpadMultiply: 0x6A,
    LogicalKeyboardKey.numpadAdd: 0x6B,
    LogicalKeyboardKey.numpadSubtract: 0x6D,
    LogicalKeyboardKey.numpadDecimal: 0x6E,
    LogicalKeyboardKey.numpadDivide: 0x6F,
    LogicalKeyboardKey.mediaPlayPause: 0xB3,
    LogicalKeyboardKey.mediaStop: 0xB2,
    LogicalKeyboardKey.mediaTrackNext: 0xB0,
    LogicalKeyboardKey.mediaTrackPrevious: 0xB1,
    LogicalKeyboardKey.audioVolumeUp: 0xAF,
    LogicalKeyboardKey.audioVolumeDown: 0xAE,
    LogicalKeyboardKey.audioVolumeMute: 0xAD,
  };

  static final Map<LogicalKeyboardKey, int> _macKeyCode = {
    LogicalKeyboardKey.keyA: 0x00,
    LogicalKeyboardKey.keyS: 0x01,
    LogicalKeyboardKey.keyD: 0x02,
    LogicalKeyboardKey.keyF: 0x03,
    LogicalKeyboardKey.keyH: 0x04,
    LogicalKeyboardKey.keyG: 0x05,
    LogicalKeyboardKey.keyZ: 0x06,
    LogicalKeyboardKey.keyX: 0x07,
    LogicalKeyboardKey.keyC: 0x08,
    LogicalKeyboardKey.keyV: 0x09,
    LogicalKeyboardKey.keyB: 0x0B,
    LogicalKeyboardKey.keyQ: 0x0C,
    LogicalKeyboardKey.keyW: 0x0D,
    LogicalKeyboardKey.keyE: 0x0E,
    LogicalKeyboardKey.keyR: 0x0F,
    LogicalKeyboardKey.keyY: 0x10,
    LogicalKeyboardKey.keyT: 0x11,
    LogicalKeyboardKey.digit1: 0x12,
    LogicalKeyboardKey.digit2: 0x13,
    LogicalKeyboardKey.digit3: 0x14,
    LogicalKeyboardKey.digit4: 0x15,
    LogicalKeyboardKey.digit6: 0x16,
    LogicalKeyboardKey.digit5: 0x17,
    LogicalKeyboardKey.equal: 0x18,
    LogicalKeyboardKey.digit9: 0x19,
    LogicalKeyboardKey.digit7: 0x1A,
    LogicalKeyboardKey.minus: 0x1B,
    LogicalKeyboardKey.digit8: 0x1C,
    LogicalKeyboardKey.digit0: 0x1D,
    LogicalKeyboardKey.bracketRight: 0x1E,
    LogicalKeyboardKey.keyO: 0x1F,
    LogicalKeyboardKey.keyU: 0x20,
    LogicalKeyboardKey.bracketLeft: 0x21,
    LogicalKeyboardKey.keyI: 0x22,
    LogicalKeyboardKey.keyP: 0x23,
    LogicalKeyboardKey.enter: 0x24,
    LogicalKeyboardKey.keyL: 0x25,
    LogicalKeyboardKey.keyJ: 0x26,
    LogicalKeyboardKey.quote: 0x27,
    LogicalKeyboardKey.keyK: 0x28,
    LogicalKeyboardKey.semicolon: 0x29,
    LogicalKeyboardKey.backslash: 0x2A,
    LogicalKeyboardKey.comma: 0x2B,
    LogicalKeyboardKey.slash: 0x2C,
    LogicalKeyboardKey.keyN: 0x2D,
    LogicalKeyboardKey.keyM: 0x2E,
    LogicalKeyboardKey.period: 0x2F,
    LogicalKeyboardKey.tab: 0x30,
    LogicalKeyboardKey.space: 0x31,
    LogicalKeyboardKey.backquote: 0x32,
    LogicalKeyboardKey.backspace: 0x33,
    LogicalKeyboardKey.delete: 0x75,
    LogicalKeyboardKey.home: 0x73,
    LogicalKeyboardKey.end: 0x77,
    LogicalKeyboardKey.pageUp: 0x74,
    LogicalKeyboardKey.pageDown: 0x79,
    LogicalKeyboardKey.arrowLeft: 0x7B,
    LogicalKeyboardKey.arrowRight: 0x7C,
    LogicalKeyboardKey.arrowDown: 0x7D,
    LogicalKeyboardKey.arrowUp: 0x7E,
    LogicalKeyboardKey.f1: 0x7A,
    LogicalKeyboardKey.f2: 0x78,
    LogicalKeyboardKey.f3: 0x63,
    LogicalKeyboardKey.f4: 0x76,
    LogicalKeyboardKey.f5: 0x60,
    LogicalKeyboardKey.f6: 0x61,
    LogicalKeyboardKey.f7: 0x62,
    LogicalKeyboardKey.f8: 0x64,
    LogicalKeyboardKey.f9: 0x65,
    LogicalKeyboardKey.f10: 0x6D,
    LogicalKeyboardKey.f11: 0x67,
    LogicalKeyboardKey.f12: 0x6F,
  };

  static final Map<LogicalKeyboardKey, int> _x11KeySym = {
    LogicalKeyboardKey.keyA: 0x0061,
    LogicalKeyboardKey.keyB: 0x0062,
    LogicalKeyboardKey.keyC: 0x0063,
    LogicalKeyboardKey.keyD: 0x0064,
    LogicalKeyboardKey.keyE: 0x0065,
    LogicalKeyboardKey.keyF: 0x0066,
    LogicalKeyboardKey.keyG: 0x0067,
    LogicalKeyboardKey.keyH: 0x0068,
    LogicalKeyboardKey.keyI: 0x0069,
    LogicalKeyboardKey.keyJ: 0x006A,
    LogicalKeyboardKey.keyK: 0x006B,
    LogicalKeyboardKey.keyL: 0x006C,
    LogicalKeyboardKey.keyM: 0x006D,
    LogicalKeyboardKey.keyN: 0x006E,
    LogicalKeyboardKey.keyO: 0x006F,
    LogicalKeyboardKey.keyP: 0x0070,
    LogicalKeyboardKey.keyQ: 0x0071,
    LogicalKeyboardKey.keyR: 0x0072,
    LogicalKeyboardKey.keyS: 0x0073,
    LogicalKeyboardKey.keyT: 0x0074,
    LogicalKeyboardKey.keyU: 0x0075,
    LogicalKeyboardKey.keyV: 0x0076,
    LogicalKeyboardKey.keyW: 0x0077,
    LogicalKeyboardKey.keyX: 0x0078,
    LogicalKeyboardKey.keyY: 0x0079,
    LogicalKeyboardKey.keyZ: 0x007A,
    LogicalKeyboardKey.digit0: 0x0030,
    LogicalKeyboardKey.digit1: 0x0031,
    LogicalKeyboardKey.digit2: 0x0032,
    LogicalKeyboardKey.digit3: 0x0033,
    LogicalKeyboardKey.digit4: 0x0034,
    LogicalKeyboardKey.digit5: 0x0035,
    LogicalKeyboardKey.digit6: 0x0036,
    LogicalKeyboardKey.digit7: 0x0037,
    LogicalKeyboardKey.digit8: 0x0038,
    LogicalKeyboardKey.digit9: 0x0039,
    LogicalKeyboardKey.f1: 0xFFBE,
    LogicalKeyboardKey.f2: 0xFFBF,
    LogicalKeyboardKey.f3: 0xFFC0,
    LogicalKeyboardKey.f4: 0xFFC1,
    LogicalKeyboardKey.f5: 0xFFC2,
    LogicalKeyboardKey.f6: 0xFFC3,
    LogicalKeyboardKey.f7: 0xFFC4,
    LogicalKeyboardKey.f8: 0xFFC5,
    LogicalKeyboardKey.f9: 0xFFC6,
    LogicalKeyboardKey.f10: 0xFFC7,
    LogicalKeyboardKey.f11: 0xFFC8,
    LogicalKeyboardKey.f12: 0xFFC9,
    LogicalKeyboardKey.space: 0x0020,
    LogicalKeyboardKey.enter: 0xFF0D,
    LogicalKeyboardKey.tab: 0xFF09,
    LogicalKeyboardKey.backspace: 0xFF08,
    LogicalKeyboardKey.delete: 0xFFFF,
    LogicalKeyboardKey.insert: 0xFF63,
    LogicalKeyboardKey.home: 0xFF50,
    LogicalKeyboardKey.end: 0xFF57,
    LogicalKeyboardKey.pageUp: 0xFF55,
    LogicalKeyboardKey.pageDown: 0xFF56,
    LogicalKeyboardKey.arrowLeft: 0xFF51,
    LogicalKeyboardKey.arrowUp: 0xFF52,
    LogicalKeyboardKey.arrowRight: 0xFF53,
    LogicalKeyboardKey.arrowDown: 0xFF54,
    LogicalKeyboardKey.minus: 0x002D,
    LogicalKeyboardKey.equal: 0x003D,
    LogicalKeyboardKey.bracketLeft: 0x005B,
    LogicalKeyboardKey.bracketRight: 0x005D,
    LogicalKeyboardKey.backslash: 0x005C,
    LogicalKeyboardKey.semicolon: 0x003B,
    LogicalKeyboardKey.quote: 0x0027,
    LogicalKeyboardKey.comma: 0x002C,
    LogicalKeyboardKey.period: 0x002E,
    LogicalKeyboardKey.slash: 0x002F,
    LogicalKeyboardKey.backquote: 0x0060,
    LogicalKeyboardKey.mediaPlayPause: 0x1008FF14,
    LogicalKeyboardKey.mediaStop: 0x1008FF15,
    LogicalKeyboardKey.mediaTrackNext: 0x1008FF17,
    LogicalKeyboardKey.mediaTrackPrevious: 0x1008FF16,
    LogicalKeyboardKey.audioVolumeUp: 0x1008FF13,
    LogicalKeyboardKey.audioVolumeDown: 0x1008FF11,
    LogicalKeyboardKey.audioVolumeMute: 0x1008FF12,
  };
}
