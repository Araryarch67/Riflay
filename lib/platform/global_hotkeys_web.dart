import 'package:flutter/services.dart';

/// Web stub: browsers do not expose OS-level global hotkeys.
abstract final class GlobalHotkeysPlatform {
  static bool get supported => false;

  static void setHandler(void Function(int id)? onPressed, {void Function(int id)? onRejected}) {}

  static Future<bool> isSupported() async => false;

  static Future<bool> register({
    required int id,
    required LogicalKeyboardKey key,
    required bool control,
    required bool alt,
    required bool shift,
    required bool meta,
    String label = '',
  }) async => false;

  static Future<void> unregister(int id) async {}

  static Future<void> unregisterAll() async {}
}
