import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/host.dart';

/// Android's media volume (android/.../SystemVolume.kt): on a phone the player's slider is this, so it and the
/// volume keys are one control. Elsewhere (desktop, iOS) it is not [available] and the app keeps its own volume.
class SystemVolume {
  SystemVolume._();

  static final instance = SystemVolume._();

  static const _channel = MethodChannel('riflay/system_volume');
  static const _changes = EventChannel('riflay/system_volume/changes');

  /// The media volume, 0 to 1 in the phone's own steps; follows the volume keys and the system panel.
  final level = ValueNotifier<double>(1);

  /// Whether the phone's volume is the one to use: Android with a volume that can be changed.
  bool get available => _available;
  bool _available = false;

  /// Tests stand in for Android.
  @visibleForTesting
  static bool debugAndroid = false;

  StreamSubscription<Object?>? _listening;

  Future<void> start() async {
    if (!(Host.isAndroid || debugAndroid) || _listening != null) return;
    try {
      final read = await _channel.invokeMapMethod<String, Object?>('read');
      if (read == null || read['fixed'] == true) return;
      level.value = ((read['level'] as num?) ?? 1).toDouble().clamp(0, 1);
      _available = true;
      _listening = _changes.receiveBroadcastStream().listen((v) {
        if (v is num) level.value = v.toDouble().clamp(0, 1);
      }, onError: (_) {});
    } on MissingPluginException {
      // An engine without the channel (tests, an add-to-app host): the app keeps its own volume.
    } on PlatformException {
      // Unreadable: the app keeps its own volume.
    }
  }

  /// Sets the media volume; [level] moves to the step the phone landed on.
  Future<void> set(double v) async {
    v = v.clamp(0, 1);
    level.value = v; // the slider follows the finger now; the phone's step comes back below
    try {
      final landed = await _channel.invokeMethod<num>('set', v);
      if (landed != null) level.value = landed.toDouble().clamp(0, 1);
    } on PlatformException catch (e) {
      debugPrint('Setting the media volume failed: $e');
    }
  }

  @visibleForTesting
  Future<void> debugReset() async {
    await _listening?.cancel();
    _listening = null;
    _available = false;
    level.value = 1;
  }
}
