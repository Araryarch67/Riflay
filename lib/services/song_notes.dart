import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A note at a moment of a song: "the best part", at 2:14.
typedef SongNote = ({Duration at, String text});

/// The listener's own notes on songs, at moments of them, kept on this device.
class SongNotes extends ChangeNotifier {
  SongNotes._();

  static final instance = SongNotes._();

  static const _key = 'songNotes.v1';

  /// Songs with notes kept at most; the ones noted longest ago go first.
  static const maxSongs = 500;

  final _notes = <String, List<SongNote>>{};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries) {
        _notes[key] = [
          for (final n in value as List) (at: Duration(milliseconds: (n as List)[0] as int), text: n[1] as String),
        ];
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Song notes unreadable: $e');
    }
  }

  /// [trackId]'s notes, earliest moment first.
  List<SongNote> of(String trackId) => _notes[trackId] ?? const [];

  bool has(String trackId) => _notes[trackId]?.isNotEmpty ?? false;

  Future<void> add(String trackId, Duration at, String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await load();
    final list = [...?_notes.remove(trackId), (at: at, text: t)]..sort((a, b) => a.at.compareTo(b.at));
    _notes[trackId] = list; // re-inserted: the most recently noted song is last
    while (_notes.length > maxSongs) {
      _notes.remove(_notes.keys.first);
    }
    await _save();
  }

  Future<void> remove(String trackId, SongNote note) async {
    final list = [...of(trackId)]..remove(note);
    if (list.isEmpty) {
      _notes.remove(trackId);
    } else {
      _notes[trackId] = list;
    }
    await _save();
  }

  Future<void> _save() async {
    notifyListeners();
    final json = {
      for (final MapEntry(:key, :value) in _notes.entries) key: [for (final n in value) [n.at.inMilliseconds, n.text]],
    };
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(json));
  }

  @visibleForTesting
  void resetForTest() {
    _notes.clear();
    _loaded = false;
  }
}
