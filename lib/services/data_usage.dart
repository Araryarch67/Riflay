import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connection.dart';

/// This month's streamed songs: bytes over mobile data, over Wi-Fi, and the bytes of songs played from the
/// phone's own copy instead (Settings › Sound › Streaming & Bandwidth). Starts over each calendar month.
class DataUsage extends ChangeNotifier {
  DataUsage({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final instance = DataUsage();
  static const _key = 'dataUsage.v1';

  final DateTime Function() _now;
  String _month = '';
  int cellular = 0;
  int wifi = 0;
  int saved = 0;
  bool _loaded = false;
  Timer? _save;

  String get _thisMonth {
    final n = _now();
    return '${n.year}-${n.month}';
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final j = jsonDecode((await SharedPreferences.getInstance()).getString(_key) ?? '{}') as Map<String, dynamic>;
      if (j['month'] == _thisMonth) {
        _month = _thisMonth;
        cellular += (j['cellular'] as num?)?.toInt() ?? 0;
        wifi += (j['wifi'] as num?)?.toInt() ?? 0;
        saved += (j['saved'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    notifyListeners();
  }

  void _rollOver() {
    if (_month == _thisMonth) return;
    _month = _thisMonth;
    cellular = wifi = saved = 0;
  }

  /// Bytes a song downloaded, counted as mobile data when that is the only connection.
  void streamed(int bytes, {bool? onCellular}) {
    _rollOver();
    if (onCellular ?? Connection.instance.cellularOnly) {
      cellular += bytes;
    } else {
      wifi += bytes;
    }
    _changed();
  }

  /// A whole song played from its kept copy: bytes it didn't download.
  void played(int bytes) {
    _rollOver();
    saved += bytes;
    _changed();
  }

  void _changed() {
    notifyListeners();
    if (!_loaded) return; // not read yet (tests, or before the app's start): nothing to write over
    // Once every few seconds at most: a song adds a chunk at a time.
    _save ??= Timer(const Duration(seconds: 5), () async {
      _save = null;
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({'month': _month, 'cellular': cellular, 'wifi': wifi, 'saved': saved}),
      );
    });
  }
}
