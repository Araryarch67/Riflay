import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/track.dart';

/// A metadata match returned by MusicBrainz + Cover Art Archive.
@immutable
class MusicBrainzMatch {
  const MusicBrainzMatch({
    required this.recordingId,
    required this.title,
    required this.artist,
    this.album,
    this.year,
    this.releaseId,
  });

  final String recordingId;
  final String title;
  final String artist;
  final String? album;
  final int? year;
  final String? releaseId;

  String? get coverArtUrl => releaseId == null ? null : 'https://coverartarchive.org/release/$releaseId/front-500';
}

/// Looks up song metadata from the public MusicBrainz API (rate-limited, requires User-Agent).
abstract final class MusicBrainzTagger {
  static Future<List<MusicBrainzMatch>> lookup({
    required String title,
    String artist = '',
    int limit = 5,
    http.Client? client,
  }) async {
    final parts = <String>[
      if (title.trim().isNotEmpty) 'recording:"${title.trim()}"',
      if (artist.trim().isNotEmpty) 'artist:"${artist.trim()}"',
    ];
    if (parts.isEmpty) return const [];
    final uri = Uri.https('musicbrainz.org', '/ws/2/recording/', {
      'query': parts.join(' AND '),
      'fmt': 'json',
      'limit': '$limit',
    });
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(
            uri,
            headers: const {'User-Agent': 'Riflay/1.9 (https://www.riflay.my.id)', 'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('MusicBrainz HTTP ${res.statusCode}');
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return parseRecordings(body['recordings']);
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static List<MusicBrainzMatch> parseRecordings(Object? raw) {
    if (raw is! List) return const [];
    final out = <MusicBrainzMatch>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final id = item['id']?.toString();
      final title = item['title']?.toString().trim();
      if (id == null || title == null || title.isEmpty) continue;
      final credits = item['artist-credit'];
      final artist = credits is List && credits.isNotEmpty && credits.first is Map
          ? (credits.first['name'] ?? '').toString()
          : '';
      final releases = item['releases'];
      String? album;
      String? releaseId;
      int? year;
      if (releases is List && releases.isNotEmpty && releases.first is Map) {
        final r = releases.first as Map;
        album = r['title']?.toString();
        releaseId = r['id']?.toString();
        final date = r['date']?.toString() ?? '';
        if (date.length >= 4) year = int.tryParse(date.substring(0, 4));
      }
      out.add(
        MusicBrainzMatch(recordingId: id, title: title, artist: artist, album: album, year: year, releaseId: releaseId),
      );
    }
    return out;
  }
}

/// Auto-organizes local audio files into a clean folder structure based on a naming pattern such as
/// `{Artist}/{Album}/{Track} - {Title}`.
abstract final class LibraryOrganizer {
  static const defaultPattern = '{Artist}/{Album}/{Track} - {Title}';

  static String sanitizeSegment(String value, {String fallback = 'Unknown'}) {
    final cleaned = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\.+$'), '');
    return cleaned.isEmpty ? fallback : cleaned;
  }

  /// Computes the target path for [track] under [rootDir] using [pattern].
  static String targetPathFor(Track track, {required String rootDir, String pattern = defaultPattern}) {
    final src = track.path ?? '';
    final ext = p.extension(src);
    final trackNum = track.trackNumber != null ? track.trackNumber!.toString().padLeft(2, '0') : '00';
    final rendered = pattern
        .replaceAll('{Artist}', sanitizeSegment(track.artist))
        .replaceAll('{Album}', sanitizeSegment(track.album ?? 'Single'))
        .replaceAll('{Title}', sanitizeSegment(track.title))
        .replaceAll('{Track}', trackNum);
    final segments = [
      for (final seg in rendered.split(RegExp(r'[/\\]')))
        if (seg.trim().isNotEmpty) sanitizeSegment(seg),
    ];
    if (segments.isEmpty) segments.add(sanitizeSegment(track.title));
    segments[segments.length - 1] = '${segments.last}$ext';
    return p.joinAll([rootDir, ...segments]);
  }

  /// Moves/copies [tracks] into [rootDir] according to [pattern]. Returns count of moved files.
  static Future<int> organize(
    List<Track> tracks, {
    required String rootDir,
    String pattern = defaultPattern,
    bool copyOnly = false,
  }) async {
    var count = 0;
    for (final t in tracks) {
      final srcPath = t.path;
      if (t.isRemote || srcPath == null) continue;
      final src = File(srcPath);
      if (!src.existsSync()) continue;
      final dstPath = targetPathFor(t, rootDir: rootDir, pattern: pattern);
      if (p.equals(srcPath, dstPath)) continue;
      final dst = File(dstPath);
      if (dst.existsSync()) continue;
      await dst.parent.create(recursive: true);
      if (copyOnly) {
        await src.copy(dst.path);
      } else {
        try {
          await src.rename(dst.path);
        } on FileSystemException {
          // Cross-volume move: copy then delete.
          await src.copy(dst.path);
          await src.delete();
        }
      }
      count++;
    }
    return count;
  }
}

/// Exports playlists to standard `.m3u8` and `.xspf` formats.
abstract final class PlaylistExporter {
  static String toM3u8(String title, List<Track> tracks) {
    final buf = StringBuffer()
      ..writeln('#EXTM3U')
      ..writeln('#PLAYLIST:$title');
    for (final t in tracks) {
      final secs = t.duration?.inSeconds ?? -1;
      buf.writeln('#EXTINF:$secs,${t.artist} - ${t.title}');
      buf.writeln(t.path ?? t.sourceUrl ?? t.uri.toString());
    }
    return buf.toString();
  }

  static String toXspf(String title, List<Track> tracks) {
    String esc(String s) => s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');

    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<playlist version="1" xmlns="http://xspf.org/ns/0/">')
      ..writeln('  <title>${esc(title)}</title>')
      ..writeln('  <trackList>');
    for (final t in tracks) {
      final loc = t.path != null ? Uri.file(t.path!).toString() : (t.sourceUrl ?? t.uri.toString());
      buf
        ..writeln('    <track>')
        ..writeln('      <location>${esc(loc)}</location>')
        ..writeln('      <title>${esc(t.title)}</title>')
        ..writeln('      <creator>${esc(t.artist)}</creator>');
      if (t.album != null && t.album!.isNotEmpty) {
        buf.writeln('      <album>${esc(t.album!)}</album>');
      }
      if (t.duration != null) {
        buf.writeln('      <duration>${t.duration!.inMilliseconds}</duration>');
      }
      buf.writeln('    </track>');
    }
    buf
      ..writeln('  </trackList>')
      ..writeln('</playlist>');
    return buf.toString();
  }
}
