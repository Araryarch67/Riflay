import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/track.dart';

/// Batch-downloads synced `.lrc` sidecar files from LRCLIB for local audio tracks so lyrics are available offline.
class BatchLyricsDownloader extends ChangeNotifier {
  bool _running = false;
  bool _cancelled = false;
  int _total = 0;
  int _processed = 0;
  int _downloaded = 0;
  int _skipped = 0;
  int _notFound = 0;
  String? _currentTitle;

  bool get running => _running;
  int get total => _total;
  int get processed => _processed;
  int get downloaded => _downloaded;
  int get skipped => _skipped;
  int get notFound => _notFound;
  String? get currentTitle => _currentTitle;

  /// Sidecar `.lrc` path next to [audioPath] (e.g. `/music/song.flac` -> `/music/song.lrc`).
  static String sidecarPathFor(String audioPath) =>
      p.join(p.dirname(audioPath), '${p.basenameWithoutExtension(audioPath)}.lrc');

  void cancel() {
    if (_running) {
      _cancelled = true;
      notifyListeners();
    }
  }

  Future<void> run(List<Track> tracks, {bool overwriteExisting = false, http.Client? client}) async {
    if (_running) return;
    final eligible = [
      for (final t in tracks)
        if (!t.isRemote && t.path != null && File(t.path!).existsSync()) t,
    ];
    _running = true;
    _cancelled = false;
    _total = eligible.length;
    _processed = 0;
    _downloaded = 0;
    _skipped = 0;
    _notFound = 0;
    _currentTitle = null;
    notifyListeners();

    final httpClient = client ?? http.Client();
    try {
      for (final track in eligible) {
        if (_cancelled) break;
        _currentTitle = track.title;
        notifyListeners();

        final lrcFile = File(sidecarPathFor(track.path!));
        if (!overwriteExisting && lrcFile.existsSync()) {
          _skipped++;
          _processed++;
          notifyListeners();
          continue;
        }

        try {
          final lrc = await fetchSyncedLrc(track, client: httpClient);
          if (lrc != null && lrc.trim().isNotEmpty) {
            await lrcFile.writeAsString(lrc, flush: true);
            _downloaded++;
          } else {
            _notFound++;
          }
        } catch (e) {
          debugPrint('BatchLyricsDownloader(${track.title}): $e');
          _notFound++;
        }
        _processed++;
        notifyListeners();
      }
    } finally {
      if (client == null) httpClient.close();
      _currentTitle = null;
      _running = false;
      notifyListeners();
    }
  }

  static Future<String?> fetchSyncedLrc(Track track, {required http.Client client}) async {
    final params = <String, String>{
      'track_name': track.title,
      'artist_name': track.artist,
      if (track.album != null && track.album!.isNotEmpty) 'album_name': track.album!,
      if (track.duration != null && track.duration!.inSeconds > 0) 'duration': '${track.duration!.inSeconds}',
    };
    final uri = Uri.https('lrclib.net', '/api/get', params);
    final res = await client
        .get(uri, headers: const {'User-Agent': 'Riflay/1.9 (https://www.riflay.my.id)', 'Accept': 'application/json'})
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body);
    if (body is! Map) return null;
    final synced = body['syncedLyrics'] as String?;
    if (synced != null && synced.trim().isNotEmpty) return synced;
    final plain = body['plainLyrics'] as String?;
    return plain != null && plain.trim().isNotEmpty ? plain : null;
  }
}
