import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Streamed songs kept whole between sessions, like a download manager's finished files: a song heard again opens
/// from disk at once, with no lookup and no network. Each is `<key>.audio` and its `<key>.json` (what the stream was);
/// the JSON is written last, so a song cut off mid-copy is never taken for a whole one.
///
/// Gentle on slow phones: the folder is listed once per session, in the background, the first time a song asks;
/// after that the index is kept in memory and only the files added or dropped are touched. The least recently played
/// go first past [maxBytes]. On Android the folder is in the app's cache, which the system empties itself when the
/// phone runs short of space.
class KeptAudio {
  KeptAudio({Future<Directory> Function()? directory}) : _directory = directory ?? _cacheFolder;

  final Future<Directory> Function() _directory;

  /// How much the kept songs may take; 0 keeps none.
  int maxBytes = 512 << 20;

  static Future<Directory> _cacheFolder() async =>
      Directory('${(await getApplicationCacheDirectory()).path}${Platform.pathSeparator}kept-audio');

  Future<Map<String, _Kept>>? _index;

  /// A key as a file name and back: keys are video ids (`[A-Za-z0-9_-]`), `aac:` before some.
  static String _name(String key) => key.replaceAll(':', '.');
  static String _keyOf(String name) => name.replaceAll('.', ':');

  Future<Map<String, _Kept>> _load() => _index ??= () async {
    final index = <String, _Kept>{};
    try {
      final dir = await _directory();
      if (!await dir.exists()) return _loaded = index;
      final files = <String, FileStat>{};
      await for (final e in dir.list()) {
        if (e is File) files[e.path] = await e.stat();
      }
      for (final MapEntry(key: path, value: stat) in files.entries) {
        if (!path.endsWith('.json')) continue;
        final audio = '${path.substring(0, path.length - 5)}.audio';
        final size = files[audio]?.size;
        if (size == null) continue;
        final name = audio.split(Platform.pathSeparator).last;
        index[name.substring(0, name.length - 6)] = _Kept(File(audio), File(path), size, stat.modified);
      }
      // A copy the app ended in the middle of, or a song whose JSON went while its audio was still read: deleted
      // without holding up the song that asked.
      for (final path in files.keys) {
        final whole = path.endsWith('.audio') && files.containsKey('${path.substring(0, path.length - 6)}.json');
        if (path.endsWith('.part') || path.endsWith('.audio') && !whole) {
          unawaited(File(path).delete().then<void>((_) {}, onError: (Object _) {}));
        }
      }
    } catch (e) {
      debugPrint('Kept audio unavailable: $e');
    }
    return _loaded = index;
  }();

  /// Reads the folder now (in the background, at a quiet moment), so [keys] and [fileOf] know the songs at once.
  Future<void> warm() => maxBytes <= 0 ? Future.value() : _load();

  /// [key]'s whole file and what it is, or null.
  Future<(File, Map<String, dynamic>)?> find(String key) async {
    if (maxBytes <= 0) return null;
    final kept = (await _load())[_name(key)];
    if (kept == null) return null;
    try {
      final meta = jsonDecode(await kept.meta.readAsString()) as Map<String, dynamic>;
      if (!await kept.audio.exists() || await kept.audio.length() != meta['size']) throw const FormatException();
      kept.used = DateTime.now();
      // The most recently played go last, across sessions too.
      unawaited(kept.meta.setLastModified(kept.used).catchError((_) {}));
      return (kept.audio, meta);
    } catch (_) {
      await _drop(_name(key));
      return null;
    }
  }

  Map<String, _Kept>? _loaded;

  /// [key]'s kept file, from the index alone (none before it is read: [warm]).
  File? fileOf(String key) => _loaded?[_name(key)]?.audio;

  /// The keys of every kept song, from the index alone.
  Iterable<String> get keys => _loaded?.keys.map(_keyOf) ?? const [];

  /// What the kept songs take on disk, from the index alone.
  int get bytes => _loaded?.values.fold<int>(0, (n, k) => n + k.size) ?? 0;

  /// Keeps a copy of [source], a whole song of `meta['size']` bytes, then lets the least recently played go.
  Future<void> keep(String key, File source, Map<String, dynamic> meta) async {
    if (maxBytes <= 0) return;
    final index = await _load();
    final name = _name(key);
    if (index.containsKey(name)) return;
    try {
      final dir = await _directory();
      await dir.create(recursive: true);
      final base = '${dir.path}${Platform.pathSeparator}$name';
      final part = await source.copy('$base.part');
      if (await part.length() != meta['size']) {
        await part.delete();
        return;
      }
      final audio = await part.rename('$base.audio');
      final json = await File('$base.json').writeAsString(jsonEncode(meta), flush: true);
      index[name] = _Kept(audio, json, meta['size'] as int, DateTime.now());
      await _trim(index, keep: name);
    } catch (e) {
      debugPrint('Kept audio: not kept ($e)');
    }
  }

  /// Every kept song with its size and when it was last played, from the index alone.
  List<({String key, int size, DateTime used})> get entries => [
    for (final MapEntry(:key, :value) in (_loaded ?? const <String, _Kept>{}).entries)
      (key: _keyOf(key), size: value.size, used: value.used),
  ];

  /// Lets the songs not played for [maxAge] go; how many went.
  Future<int> expire(Duration maxAge, {DateTime? now}) async {
    final index = await _load();
    final before = (now ?? DateTime.now()).subtract(maxAge);
    final old = [for (final MapEntry(:key, :value) in index.entries) if (value.used.isBefore(before)) key];
    for (final name in old) {
      await _drop(name);
    }
    return old.length;
  }

  /// Lets [key] go (Kept songs › delete).
  Future<void> remove(String key) => _drop(_name(key));

  /// Lets every kept song go.
  Future<void> clear() async {
    for (final name in (await _load()).keys.toList()) {
      await _drop(name);
    }
  }

  /// Lets the least recently played go until [bytes] are freed (the phone is running out of space).
  Future<int> freeUp(int bytes) async {
    final index = await _load();
    var freed = 0;
    final oldest = index.keys.toList()..sort((a, b) => index[a]!.used.compareTo(index[b]!.used));
    for (final name in oldest) {
      if (freed >= bytes) break;
      freed += index[name]!.size;
      await _drop(name);
    }
    return freed;
  }

  Future<void> _trim(Map<String, _Kept> index, {String? keep}) async {
    var total = index.values.fold<int>(0, (n, k) => n + k.size);
    if (total <= maxBytes) return;
    final oldest = index.keys.where((k) => k != keep).toList()
      ..sort((a, b) => index[a]!.used.compareTo(index[b]!.used));
    for (final name in oldest) {
      if (total <= maxBytes) break;
      total -= index[name]!.size;
      await _drop(name);
    }
  }

  Future<void> _drop(String name) async {
    final kept = (await _load()).remove(name);
    if (kept == null) return;
    // The JSON first: once it is gone the song is no longer taken for whole, even if its audio can't go yet (read
    // on Windows); the next listing cleans what is left.
    await kept.meta.delete().catchError((_) => kept.meta);
    await kept.audio.delete().catchError((_) => kept.audio);
  }

  /// A smaller limit (Settings) applies at once.
  Future<void> setMaxBytes(int bytes) async {
    maxBytes = bytes;
    await _trim(await _load());
  }

  /// The folder was emptied from outside (Clear cache): read it again next time.
  void forgetIndex() {
    _index = null;
    _loaded = null;
  }
}

class _Kept {
  _Kept(this.audio, this.meta, this.size, this.used);
  final File audio;
  final File meta;
  final int size;
  DateTime used;
}
