import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'play_history.dart';

/// Custom user tags per song (e.g. `#coding`, `#gym`, `#hujan`) stored locally in SharedPreferences.
class SongTags extends ChangeNotifier {
  SongTags._();
  static final instance = SongTags._();

  static const _tagsKey = 'riflay.song_tags.v1';
  static const _metaKey = 'riflay.song_tags.meta.v1';

  static const presetTags = ['coding', 'gym', 'chill', 'hujan', 'late-night', 'focus', 'anime', 'roadtrip'];

  final Map<String, Set<String>> _byTrack = {};
  final Map<String, SongInfo> _meta = {};
  bool _loaded = false;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawTags = prefs.getString(_tagsKey);
      if (rawTags != null) {
        final decoded = jsonDecode(rawTags) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final list = (entry.value as List<dynamic>).map((e) => normalize(e.toString())).where((e) => e.isNotEmpty);
          if (list.isNotEmpty) _byTrack[entry.key] = list.toSet();
        }
      }
      final rawMeta = prefs.getString(_metaKey);
      if (rawMeta != null) {
        final decoded = jsonDecode(rawMeta) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final m = entry.value as Map<String, dynamic>;
          _meta[entry.key] = SongInfo(
            key: entry.key,
            title: m['t'] as String? ?? '',
            artist: m['a'] as String? ?? '',
            album: m['al'] as String?,
            videoId: m['v'] as String?,
            artworkUrl: m['art'] as String?,
          );
        }
      }
    } catch (e) {
      debugPrint('SongTags load: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tagsKey, jsonEncode({for (final e in _byTrack.entries) e.key: e.value.toList()..sort()}));
      await prefs.setString(
        _metaKey,
        jsonEncode({
          for (final e in _meta.entries)
            if (_byTrack.containsKey(e.key))
              e.key: {
                't': e.value.title,
                'a': e.value.artist,
                if (e.value.album != null) 'al': e.value.album,
                if (e.value.videoId != null) 'v': e.value.videoId,
                if (e.value.artworkUrl != null) 'art': e.value.artworkUrl,
              },
        }),
      );
    } catch (e) {
      debugPrint('SongTags save: $e');
    }
  }

  static String normalize(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^#+'), '').replaceAll(RegExp(r'\s+'), '-');

  Set<String> tagsFor(String trackId) => _byTrack[trackId] ?? const {};

  bool hasTag(String trackId, String tag) => _byTrack[trackId]?.contains(normalize(tag)) ?? false;

  int get taggedSongCount => _byTrack.length;

  /// All distinct tags sorted by number of songs using them (descending).
  List<({String tag, int count})> get allTags {
    final counts = <String, int>{};
    for (final set in _byTrack.values) {
      for (final tag in set) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final list = [for (final e in counts.entries) (tag: e.key, count: e.value)];
    list.sort((a, b) {
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : a.tag.compareTo(b.tag);
    });
    return list;
  }

  Future<void> toggleTag(Track track, String rawTag) async {
    await load();
    final tag = normalize(rawTag);
    if (tag.isEmpty) return;
    final set = _byTrack.putIfAbsent(track.id, () => <String>{});
    if (!set.remove(tag)) {
      set.add(tag);
      _meta[track.id] = SongInfo.of(track);
    } else if (set.isEmpty) {
      _byTrack.remove(track.id);
      _meta.remove(track.id);
    }
    notifyListeners();
    await _save();
  }

  Future<void> addTag(Track track, String rawTag) async {
    await load();
    final tag = normalize(rawTag);
    if (tag.isEmpty) return;
    final set = _byTrack.putIfAbsent(track.id, () => <String>{});
    if (set.add(tag)) {
      _meta[track.id] = SongInfo.of(track);
      notifyListeners();
      await _save();
    }
  }

  Future<void> removeTag(String trackId, String rawTag) async {
    await load();
    final tag = normalize(rawTag);
    final set = _byTrack[trackId];
    if (set == null || !set.remove(tag)) return;
    if (set.isEmpty) {
      _byTrack.remove(trackId);
      _meta.remove(trackId);
    }
    notifyListeners();
    await _save();
  }

  /// Resolves all tagged tracks matching ALL [selectedTags] (or all tagged tracks when empty).
  List<Track> tracksMatching(Set<String> selectedTags, Iterable<Track> libraryPool) {
    final byId = {for (final t in libraryPool) t.id: t};
    final out = <Track>[];
    for (final entry in _byTrack.entries) {
      if (selectedTags.isNotEmpty && !selectedTags.every(entry.value.contains)) continue;
      final track = byId[entry.key] ?? _meta[entry.key]?.toTrack();
      if (track != null) out.add(track);
    }
    return out;
  }
}
