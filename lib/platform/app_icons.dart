import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The launcher icons bundled with the Android and iOS app.
enum AppIconStyle { original, violet, midnight, jade, rose, amber, plumPop, creamMix }

/// Reads the active icon directly from the host so it stays in sync with the OS.
abstract final class AppIcons {
  static const _channel = MethodChannel('riflay/app_icons');

  /// Returns null on a device that does not support switching icons.
  static Future<AppIconStyle?> current() async {
    final name = await _channel.invokeMethod<String>('current');
    return AppIconStyle.values.asNameMap()[name];
  }

  /// Looks up the selected icon without holding up the launch if the host is unavailable.
  static Future<AppIconStyle> startupStyle() async {
    try {
      return await current().timeout(const Duration(milliseconds: 200)) ?? AppIconStyle.original;
    } on TimeoutException {
      return AppIconStyle.original;
    } on MissingPluginException {
      return AppIconStyle.original;
    } on PlatformException catch (error) {
      debugPrint('Startup icon unavailable: ${error.code}');
      return AppIconStyle.original;
    }
  }

  /// Makes the app's home-screen icon match [style].
  static Future<void> set(AppIconStyle style) => _channel.invokeMethod<void>('set', style.name);
}
