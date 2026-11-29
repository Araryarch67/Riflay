import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_engine.dart';

/// A saved DSP & output snapshot bound to one audio output device (e.g. a USB DAC, Bluetooth headphones, or speakers).
@immutable
class DeviceAudioProfile {
  const DeviceAudioProfile({
    required this.deviceId,
    required this.deviceName,
    required this.eqEnabled,
    required this.eqPreset,
    this.eqProfile,
    required this.bands,
    required this.crossfeed,
    required this.virtualSpeakers,
    required this.bitPerfect,
    required this.exclusive,
  });

  final String deviceId;
  final String deviceName;
  final bool eqEnabled;
  final String eqPreset;
  final String? eqProfile;
  final List<EqBand> bands;
  final double crossfeed;
  final bool virtualSpeakers;
  final bool bitPerfect;
  final bool exclusive;

  factory DeviceAudioProfile.fromEngine(AudioEngine audio, {required String deviceId, required String deviceName}) =>
      DeviceAudioProfile(
        deviceId: deviceId,
        deviceName: deviceName,
        eqEnabled: audio.eqEnabled,
        eqPreset: audio.eqPreset,
        eqProfile: audio.eqProfile,
        bands: List<EqBand>.unmodifiable(audio.bands),
        crossfeed: audio.crossfeed,
        virtualSpeakers: audio.virtualSpeakers,
        bitPerfect: audio.bitPerfectWanted,
        exclusive: audio.exclusive,
      );

  /// Short human-readable summary of the key active settings in this profile.
  String summary() {
    final parts = <String>[
      if (bitPerfect) 'Bit-perfect',
      if (exclusive && !bitPerfect) 'Exclusive',
      if (eqEnabled) eqProfile ?? eqPreset,
      if (crossfeed > 0) 'Crossfeed ${(crossfeed * 100).round()}%',
      if (virtualSpeakers) 'Virtual speakers',
    ];
    return parts.isEmpty ? 'Flat' : parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
    'id': deviceId,
    'name': deviceName,
    'eqEnabled': eqEnabled,
    'eqPreset': eqPreset,
    if (eqProfile != null) 'eqProfile': eqProfile,
    'bands': [for (final b in bands) b.toJson()],
    'crossfeed': crossfeed,
    'virtualSpeakers': virtualSpeakers,
    'bitPerfect': bitPerfect,
    'exclusive': exclusive,
  };

  static DeviceAudioProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    final rawBands = raw['bands'];
    final bands = <EqBand>[
      if (rawBands is List)
        for (final item in rawBands)
          if (item is Map) EqBand.fromJson(item.cast<String, dynamic>()),
    ];
    return DeviceAudioProfile(
      deviceId: id,
      deviceName: name,
      eqEnabled: raw['eqEnabled'] == true,
      eqPreset: (raw['eqPreset'] as String?) ?? 'Flat',
      eqProfile: raw['eqProfile'] as String?,
      bands: bands,
      crossfeed: ((raw['crossfeed'] as num?) ?? 0).toDouble().clamp(0, 1),
      virtualSpeakers: raw['virtualSpeakers'] == true,
      bitPerfect: raw['bitPerfect'] == true,
      exclusive: raw['exclusive'] == true,
    );
  }
}

/// Manages automatic per-device audio profiles (EQ / AutoEQ / Crossfeed / Virtual speakers / Bit-perfect / Exclusive).
class DeviceAudioProfiles extends ChangeNotifier {
  DeviceAudioProfiles._();

  static final instance = DeviceAudioProfiles._();

  static const _profilesKey = 'audio.deviceProfiles.v1';
  static const _autoKey = 'audio.deviceProfilesAuto.v1';

  final Map<String, DeviceAudioProfile> _profiles = {};
  bool _autoSwitch = true;
  Future<void>? _loading;

  bool get autoSwitch => _autoSwitch;
  List<DeviceAudioProfile> get all => List.unmodifiable(_profiles.values);
  DeviceAudioProfile? profileFor(String deviceId) => _profiles[deviceId];

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    _autoSwitch = prefs.getBool(_autoKey) ?? true;
    _profiles.clear();
    final raw = prefs.getString(_profilesKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final p = DeviceAudioProfile.fromJson(item);
            if (p != null) _profiles[p.deviceId] = p;
          }
        }
      } catch (e) {
        debugPrint('DeviceAudioProfiles: failed to parse saved profiles: $e');
      }
    }
    notifyListeners();
  }

  Future<void> setAutoSwitch(bool value) async {
    if (_autoSwitch == value) return;
    _autoSwitch = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_autoKey, value);
  }

  Future<void> saveProfile(DeviceAudioProfile profile) async {
    _profiles[profile.deviceId] = profile;
    notifyListeners();
    await _persist();
  }

  Future<void> captureFrom(AudioEngine audio, {required String deviceId, required String deviceName}) =>
      saveProfile(DeviceAudioProfile.fromEngine(audio, deviceId: deviceId, deviceName: deviceName));

  Future<void> removeProfile(String deviceId) async {
    if (_profiles.remove(deviceId) == null) return;
    notifyListeners();
    await _persist();
  }

  /// Applies the saved profile for [deviceId] to [audio] if [autoSwitch] is enabled and a matching profile exists.
  /// Returns true when a profile was applied.
  Future<bool> applyIfMatched(AudioEngine audio, String deviceId) async {
    await load();
    if (!_autoSwitch) return false;
    final profile = _profiles[deviceId];
    if (profile == null) return false;
    await audio.applyDeviceProfile(profile);
    return true;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_profiles.isEmpty) {
      await prefs.remove(_profilesKey);
      return;
    }
    await prefs.setString(_profilesKey, jsonEncode([for (final p in _profiles.values) p.toJson()]));
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _profiles.clear();
    _autoSwitch = true;
  }
}
