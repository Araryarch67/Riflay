import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import 'android_output.dart';
import 'language.dart';
import 'player_controller.dart';

/// How much of a safe week of sound on headphones has been heard, after the WHO's guide: 80 dB for 40 hours a
/// week, each 3 dB louder halving the safe time. Riflay can't measure the sound at the ear, so the level is
/// estimated from the volume: [maxDb] at full volume, the phone's volume steps spread over [stepRangeDb].
class HearingDose extends ChangeNotifier {
  HearingDose._();

  static final instance = HearingDose._();

  static const _key = 'hearingDose.v1';
  static const _enabledKey = 'hearingDose.enabled';

  /// Headphones at full volume, the most the EU lets a player reach.
  static const maxDb = 100.0;

  /// From the phone's lowest volume step to its highest (Android's media curve is roughly even in dB).
  static const stepRangeDb = 50.0;

  /// A safe week: 40 hours at 80 dB.
  static const safeHours = 40.0;

  /// Estimated level at the ear for the phone's volume [share] (0–1) and Riflay's own [appVolume] (0–1).
  static double levelDb(double share, double appVolume) =>
      maxDb - stepRangeDb * (1 - share.clamp(0, 1)) + 20 * math.log(math.max(appVolume, 1e-4)) / math.ln10;

  /// Share of a safe week (1 = all of it) that [duration] at [db] uses.
  static double doseOf(Duration duration, double db) =>
      duration.inSeconds / 3600 * math.pow(2, (db - 80) / 3) / safeHours;

  /// The week [at] is in, as the date of its Monday ("2026-12-14").
  static String weekOf(DateTime at) {
    final monday = DateTime(at.year, at.month, at.day).subtract(Duration(days: at.weekday - 1));
    return '${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
  }

  bool _enabled = true;
  bool get enabled => _enabled;

  String _week = '';
  double _dose = 0;
  bool _warned = false;

  /// This week's dose so far (1 = a whole safe week).
  double get dose => _week == weekOf(DateTime.now()) ? _dose : 0;

  /// Said once a week, when the dose passes a whole safe week.
  final warnings = StreamController<String>.broadcast();

  Timer? _timer;

  Future<void> attach(PlayerController c) async {
    if (!Host.isAndroid) return;
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? true;
    try {
      final saved = jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
      _week = saved['week'] as String? ?? '';
      _dose = (saved['dose'] as num?)?.toDouble() ?? 0;
      _warned = saved['warned'] as bool? ?? false;
    } catch (_) {}
    notifyListeners();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _tick(c).ignore());
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, value);
  }

  Future<void> _tick(PlayerController c) async {
    if (!_enabled || !c.player.playing || c.casting) return;
    final out = await AndroidOutput.read();
    final (volume, max) = (out?.volume, out?.maxVolume);
    if (out == null || !out.headphones || volume == null || max == null || max <= 0) return;
    add(const Duration(minutes: 1), levelDb(volume / max, c.volume), DateTime.now());
  }

  /// [duration] heard at [db] at [now]: the week rolls over, and the warning is given once the week is used up.
  @visibleForTesting
  void add(Duration duration, double db, DateTime now) {
    final week = weekOf(now);
    if (week != _week) {
      _week = week;
      _dose = 0;
      _warned = false;
    }
    _dose += doseOf(duration, db);
    if (_dose >= 1 && !_warned) {
      _warned = true;
      warnings.add(tr.hearingDoseWarning);
    }
    notifyListeners();
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, jsonEncode({'week': _week, 'dose': _dose, 'warned': _warned})))
        .ignore();
  }

  @visibleForTesting
  void resetForTest() {
    _week = '';
    _dose = 0;
    _warned = false;
    _enabled = true;
  }
}
