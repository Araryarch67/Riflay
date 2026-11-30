import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class VocabCard {
  const VocabCard({
    required this.id,
    required this.word,
    required this.meaning,
    this.reading,
    required this.songTitle,
    required this.artist,
    required this.createdAtMs,
  });

  final String id;
  final String word;
  final String meaning;
  final String? reading;
  final String songTitle;
  final String artist;
  final int createdAtMs;

  Map<String, dynamic> toJson() => {
    'id': id,
    'w': word,
    'm': meaning,
    if (reading != null && reading!.isNotEmpty) 'r': reading,
    's': songTitle,
    'a': artist,
    't': createdAtMs,
  };

  factory VocabCard.fromJson(Map<String, dynamic> m) => VocabCard(
    id: m['id'] as String? ?? '${m['w']}_${m['t']}',
    word: m['w'] as String? ?? '',
    meaning: m['m'] as String? ?? '',
    reading: m['r'] as String?,
    songTitle: m['s'] as String? ?? '',
    artist: m['a'] as String? ?? '',
    createdAtMs: (m['t'] as num?)?.toInt() ?? 0,
  );
}

/// Persistent vocabulary flashcard store for words saved from song lyrics.
class VocabStore extends ChangeNotifier {
  VocabStore._();
  static final instance = VocabStore._();

  static const _key = 'riflay.lyrics_vocab.v1';

  final List<VocabCard> _cards = [];
  bool _loaded = false;
  Future<void>? _loading;

  List<VocabCard> get cards => List.unmodifiable(_cards);

  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _cards
          ..clear()
          ..addAll(decoded.map((e) => VocabCard.fromJson(e as Map<String, dynamic>)));
      }
    } catch (e) {
      debugPrint('VocabStore load: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode([for (final c in _cards) c.toJson()]));
    } catch (e) {
      debugPrint('VocabStore save: $e');
    }
  }

  Future<void> add({
    required String word,
    required String meaning,
    String? reading,
    required String songTitle,
    required String artist,
  }) async {
    await load();
    final trimmedWord = word.trim();
    final trimmedMeaning = meaning.trim();
    if (trimmedWord.isEmpty || trimmedMeaning.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _cards.insert(
      0,
      VocabCard(
        id: '${trimmedWord.toLowerCase()}_$now',
        word: trimmedWord,
        meaning: trimmedMeaning,
        reading: reading?.trim().isEmpty == true ? null : reading?.trim(),
        songTitle: songTitle,
        artist: artist,
        createdAtMs: now,
      ),
    );
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    await load();
    _cards.removeWhere((c) => c.id == id);
    notifyListeners();
    await _save();
  }
}
