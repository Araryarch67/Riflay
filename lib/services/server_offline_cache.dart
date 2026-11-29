import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';

/// Offline pin/download cache for self-hosted server tracks (OpenSubsonic / Navidrome / Jellyfin).
/// Downloads original streams to a dedicated local folder and transparently resolves pinned tracks to `file://` URIs
/// so they play offline without network access.
class ServerOfflineCache extends ChangeNotifier {
  ServerOfflineCache._();

  static final instance = ServerOfflineCache._();

  @visibleForTesting
  static Directory? dirOverride;

  final Set<String> _pinnedIds = {};
  final Set<String> _inProgress = {};
  bool _loaded = false;

  bool isPinned(String trackId) => _pinnedIds.contains(trackId);
  bool isDownloading(String trackId) => _inProgress.contains(trackId);
  int get pinnedCount => _pinnedIds.length;

  Future<Directory> _cacheDir() async {
    final base = dirOverride ?? await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'server-offline-cache'));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  static String _fileNameFor(String trackId) {
    final hash = sha256.convert(trackId.codeUnits).toString().substring(0, 24);
    return '$hash.audio';
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final dir = await _cacheDir();
      final idxFile = File(p.join(dir.path, 'index.txt'));
      if (idxFile.existsSync()) {
        for (final line in await idxFile.readAsLines()) {
          final id = line.trim();
          if (id.isNotEmpty && File(p.join(dir.path, _fileNameFor(id))).existsSync()) {
            _pinnedIds.add(id);
          }
        }
      }
    } catch (e) {
      debugPrint('ServerOfflineCache.load: $e');
    }
    notifyListeners();
  }

  /// Resolves [track] to its cached local file URI if pinned offline, otherwise returns [track] unchanged.
  Future<Track> resolve(Track track) async {
    await load();
    if (!_pinnedIds.contains(track.id)) return track;
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, _fileNameFor(track.id)));
    if (!file.existsSync()) return track;
    return Track(
      id: track.id,
      uri: file.uri,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
      trackNumber: track.trackNumber,
      discNumber: track.discNumber,
      tagged: true,
      artworkUrl: track.artworkUrl,
      audioQuality: track.audioQuality,
    );
  }

  /// Downloads and pins [tracks] (e.g. a server album or playlist) for offline listening.
  Future<int> pinTracks(List<Track> tracks, {http.Client? client}) async {
    await load();
    final dir = await _cacheDir();
    final httpClient = client ?? http.Client();
    var saved = 0;
    try {
      for (final track in tracks) {
        if (_pinnedIds.contains(track.id) || _inProgress.contains(track.id)) continue;
        _inProgress.add(track.id);
        notifyListeners();
        final target = File(p.join(dir.path, _fileNameFor(track.id)));
        final tmp = File('${target.path}.tmp');
        try {
          final res = await httpClient.get(track.uri).timeout(const Duration(seconds: 60));
          if (res.statusCode < 200 || res.statusCode >= 300) continue;
          await tmp.writeAsBytes(res.bodyBytes, flush: true);
          await tmp.rename(target.path);
          _pinnedIds.add(track.id);
          saved++;
        } catch (e) {
          debugPrint('ServerOfflineCache.pinTracks(${track.id}): $e');
          if (tmp.existsSync()) tmp.deleteSync();
        } finally {
          _inProgress.remove(track.id);
          notifyListeners();
        }
      }
      await _saveIndex(dir);
    } finally {
      if (client == null) httpClient.close();
    }
    return saved;
  }

  Future<void> clearAll() async {
    final dir = await _cacheDir();
    if (dir.existsSync()) await dir.delete(recursive: true);
    _pinnedIds.clear();
    _inProgress.clear();
    notifyListeners();
  }

  Future<void> _saveIndex(Directory dir) async {
    final idxFile = File(p.join(dir.path, 'index.txt'));
    await idxFile.writeAsString(_pinnedIds.join('\n'));
  }

  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _pinnedIds.clear();
    _inProgress.clear();
  }
}
