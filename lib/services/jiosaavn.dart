import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/track.dart';
import 'sources/music_sources.dart';
import 'sources/song_source.dart';

/// JioSaavn music search and streaming client (official public API, disabled by default).
class JiosaavnClient extends SongSource {
  JiosaavnClient({super.client});

  static final instance = JiosaavnClient();

  static const _host = 'www.jiosaavn.com';

  @override
  String get name => 'JioSaavn';

  @override
  String get prefix => Track.jiosaavnPrefix;

  @override
  Future<List<Track>> search(String query, {int limit = 20}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final url = Uri.https(_host, '/api.php', {
      '__call': 'search.getResults',
      '_format': 'json',
      '_marker': '0',
      'cc': 'in',
      'includeMetaTags': '1',
      'q': trimmed,
      'p': '1',
      'n': '$limit',
    });
    final res = await get(url);
    final body = jsonDecode(res.body);
    final rawResults = body is Map ? body['results'] : null;
    if (rawResults is! List) return const [];

    final tracks = <Track>[];
    for (final item in rawResults) {
      if (item is! Map) continue;
      final track = _parseSong(item);
      if (track != null) tracks.add(track);
    }
    return tracks;
  }

  /// Resolves a fresh playable AAC MP4 stream URL for a JioSaavn song via `song.generateAuthToken`.
  Future<String> streamUrl(String songId, {String? encryptedMediaUrl, bool highQuality = true}) async {
    var encrypted = encryptedMediaUrl?.trim();
    if (encrypted == null || encrypted.isEmpty) {
      encrypted = await _fetchEncryptedUrl(songId);
    }
    if (encrypted == null || encrypted.isEmpty) {
      throw http.ClientException('JioSaavn: no stream available for $songId');
    }

    final wantHigh = highQuality && !MusicSources.instance.dataSaver;
    final bitrates = wantHigh ? const ['320', '160', '96'] : const ['160', '96'];
    Object? lastError;

    for (final bitrate in bitrates) {
      try {
        final url = Uri.https(_host, '/api.php', {
          '__call': 'song.generateAuthToken',
          'url': encrypted,
          'bitrate': bitrate,
          'api_version': '4',
          '_format': 'json',
          'ctx': 'web6dot0',
          '_marker': '0',
        });
        final res = await get(url);
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final authUrl = SongSource.webUrl(decoded['auth_url']);
          if (authUrl != null) return authUrl;
        }
      } catch (e) {
        lastError = e;
      }
    }

    throw lastError ?? http.ClientException('JioSaavn: failed to resolve stream URL for $songId');
  }

  Future<String?> _fetchEncryptedUrl(String songId) async {
    final url = Uri.https(_host, '/api.php', {
      '__call': 'song.getDetails',
      '_format': 'json',
      '_marker': '0',
      'cc': 'in',
      'pids': songId,
    });
    final res = await get(url);
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) return null;
    final raw = decoded[songId] ?? (decoded['songs'] is List && (decoded['songs'] as List).isNotEmpty ? decoded['songs'][0] : null);
    if (raw is! Map) return null;
    final more = raw['more_info'];
    return SongSource.text(raw['encrypted_media_url']) ??
        (more is Map ? SongSource.text(more['encrypted_media_url']) : null);
  }

  Track? _parseSong(Map<dynamic, dynamic> raw) {
    final id = SongSource.text(raw['id']);
    final title = _cleanText(raw['song'] ?? raw['title']);
    if (id == null || title == null) return null;

    final more = raw['more_info'] is Map ? raw['more_info'] as Map : const <dynamic, dynamic>{};
    final encryptedUrl =
        SongSource.text(raw['encrypted_media_url']) ?? SongSource.text(more['encrypted_media_url']);
    if (encryptedUrl == null) return null;

    final artist =
        _cleanText(raw['primary_artists']) ??
        _cleanText(raw['singers']) ??
        _cleanText(raw['music']) ??
        _cleanText(raw['subtitle']) ??
        'Unknown Artist';
    final album = _cleanText(raw['album']) ?? _cleanText(more['album']);
    final permaUrl = SongSource.webUrl(raw['perma_url']);
    final rawImage = SongSource.webUrl(raw['image']);
    final artworkUrl = rawImage?.replaceAll('-150x150.', '-500x500.').replaceAll('-50x50.', '-500x500.');

    final durRaw = raw['duration'] ?? more['duration'];
    final seconds = durRaw is int ? durRaw : int.tryParse('$durRaw');
    final duration = seconds != null && seconds > 0 ? Duration(seconds: seconds) : null;

    final has320 = '${raw['320kbps'] ?? more['320kbps']}'.toLowerCase() == 'true';

    return Track.jiosaavn(
      songId: id,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkUrl: artworkUrl,
      permaUrl: permaUrl,
      encryptedMediaUrl: encryptedUrl,
      has320kbps: has320,
    );
  }

  static String? _cleanText(Object? value) {
    final raw = SongSource.text(value);
    if (raw == null) return null;
    return raw
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }
}
