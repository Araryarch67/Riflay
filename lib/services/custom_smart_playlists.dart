import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

enum SmartRuleField { artist, album, title, format, lossless, durationSec, addedWithinDays }

enum SmartRuleOp { contains, equals, greaterOrEqual, lessOrEqual }

@immutable
class SmartRule {
  const SmartRule({required this.field, required this.op, required this.value});

  final SmartRuleField field;
  final SmartRuleOp op;
  final String value;

  bool matches(Track track, {DateTime? now}) {
    final v = value.trim().toLowerCase();
    switch (field) {
      case SmartRuleField.artist:
        return _matchText(track.artist.toLowerCase(), v);
      case SmartRuleField.album:
        return _matchText((track.album ?? '').toLowerCase(), v);
      case SmartRuleField.title:
        return _matchText(track.title.toLowerCase(), v);
      case SmartRuleField.format:
        return _matchText((track.qualityLabel ?? '').toLowerCase(), v);
      case SmartRuleField.lossless:
        final isLossless = _isLossless(track);
        final want = v != 'false' && v != '0';
        return isLossless == want;
      case SmartRuleField.durationSec:
        final target = int.tryParse(v);
        final dur = track.duration?.inSeconds;
        if (target == null || dur == null) return false;
        return _matchNum(dur, target);
      case SmartRuleField.addedWithinDays:
        final days = int.tryParse(v);
        if (days == null || track.addedAt <= 0) return false;
        final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days)).millisecondsSinceEpoch;
        return track.addedAt >= cutoff;
    }
  }

  bool _matchText(String actual, String target) => switch (op) {
    SmartRuleOp.equals => actual == target,
    _ => actual.contains(target),
  };

  bool _matchNum(int actual, int target) => switch (op) {
    SmartRuleOp.equals => actual == target,
    SmartRuleOp.lessOrEqual => actual <= target,
    _ => actual >= target,
  };

  static bool _isLossless(Track t) {
    final q = (t.qualityLabel ?? '').toUpperCase();
    return q.contains('FLAC') ||
        q.contains('ALAC') ||
        q.contains('WAV') ||
        q.contains('AIFF') ||
        q.contains('DSD') ||
        q.contains('APE') ||
        q.contains('WV');
  }

  Map<String, dynamic> toJson() => {'f': field.name, 'o': op.name, 'v': value};

  static SmartRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final f = SmartRuleField.values.where((e) => e.name == raw['f']).firstOrNull;
    final o = SmartRuleOp.values.where((e) => e.name == raw['o']).firstOrNull;
    final v = raw['v'];
    if (f == null || o == null || v is! String) return null;
    return SmartRule(field: f, op: o, value: v);
  }
}

@immutable
class CustomSmartPlaylist {
  const CustomSmartPlaylist({required this.id, required this.name, required this.rules, this.matchAll = true});

  final String id;
  final String name;
  final List<SmartRule> rules;
  final bool matchAll;

  List<Track> evaluate(List<Track> library, {DateTime? now}) {
    if (rules.isEmpty) return const [];
    return [
      for (final track in library)
        if (matchAll ? rules.every((r) => r.matches(track, now: now)) : rules.any((r) => r.matches(track, now: now)))
          track,
    ];
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'all': matchAll,
    'rules': [for (final r in rules) r.toJson()],
  };

  static CustomSmartPlaylist? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'], rules = raw['rules'];
    if (id is! String || name is! String || rules is! List) return null;
    return CustomSmartPlaylist(
      id: id,
      name: name,
      matchAll: raw['all'] != false,
      rules: [for (final r in rules) ?SmartRule.fromJson(r)],
    );
  }
}

/// Persists user-created rule-based smart playlists.
class CustomSmartPlaylists extends ChangeNotifier {
  CustomSmartPlaylists._();

  static final instance = CustomSmartPlaylists._();

  static const _prefsKey = 'smartPlaylists.custom.v1';

  final List<CustomSmartPlaylist> _items = [];
  Future<void>? _loading;

  List<CustomSmartPlaylist> get all => List.unmodifiable(_items);

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    _items.clear();
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final pl = CustomSmartPlaylist.fromJson(item);
            if (pl != null) _items.add(pl);
          }
        }
      } catch (e) {
        debugPrint('CustomSmartPlaylists: failed to parse: $e');
      }
    }
    notifyListeners();
  }

  Future<void> save(CustomSmartPlaylist playlist) async {
    final idx = _items.indexWhere((p) => p.id == playlist.id);
    if (idx >= 0) {
      _items[idx] = playlist;
    } else {
      _items.add(playlist);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((p) => p.id == id);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode([for (final p in _items) p.toJson()]));
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _items.clear();
  }
}
