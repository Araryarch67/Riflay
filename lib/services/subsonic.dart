import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// Saved connection settings for an OpenSubsonic / Navidrome / Gonic media server.
@immutable
class SubsonicConfig {
  const SubsonicConfig({
    required this.serverUrl,
    required this.username,
    required this.password,
    this.losslessRaw = true,
    this.serverType,
  });

  final String serverUrl;
  final String username;
  final String password;

  /// When true, streams with `format=raw` so FLAC/ALAC/DSD arrives untouched for bit-perfect playback.
  final bool losslessRaw;
  final String? serverType;

  String get normalizedBase {
    var url = serverUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url;
  }

  Map<String, dynamic> toJson() => {
    'url': serverUrl,
    'user': username,
    'pass': password,
    'raw': losslessRaw,
    if (serverType != null) 'type': serverType,
  };

  static SubsonicConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['url'];
    final user = raw['user'];
    final pass = raw['pass'];
    if (url is! String || url.isEmpty || user is! String || pass is! String) return null;
    return SubsonicConfig(
      serverUrl: url,
      username: user,
      password: pass,
      losslessRaw: raw['raw'] != false,
      serverType: raw['type'] as String?,
    );
  }
}

@immutable
class SubsonicAlbum {
  const SubsonicAlbum({
    required this.id,
    required this.name,
    required this.artist,
    this.year,
    this.songCount = 0,
    this.coverArtUrl,
  });

  final String id;
  final String name;
  final String artist;
  final int? year;
  final int songCount;
  final String? coverArtUrl;
}

@immutable
class SubsonicPlaylist {
  const SubsonicPlaylist({required this.id, required this.name, this.songCount = 0, this.coverArtUrl});

  final String id;
  final String name;
  final int songCount;
  final String? coverArtUrl;
}

/// Client for self-hosted OpenSubsonic / Navidrome / Gonic / Airsonic servers (Subsonic REST API v1.16.1).
class SubsonicClient extends ChangeNotifier {
  SubsonicClient._();

  static final instance = SubsonicClient._();

  static const _prefsKey = 'subsonic.config.v1';
  static const apiVersion = '1.16.1';
  static const clientName = 'Riflay';

  SubsonicConfig? _config;
  Future<void>? _loading;
  final _rng = Random.secure();

  SubsonicConfig? get config => _config;
  bool get connected => _config != null;

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        _config = SubsonicConfig.fromJson(jsonDecode(raw));
      } catch (e) {
        debugPrint('SubsonicClient: failed to load config: $e');
      }
    }
    notifyListeners();
  }

  /// Generates Subsonic salted MD5 auth query parameters (`u`, `t`, `s`, `v`, `c`, `f`).
  Map<String, String> authParams(SubsonicConfig cfg, {String? fixedSalt}) {
    final salt = fixedSalt ?? _randomSalt();
    final token = md5.convert(utf8.encode('${cfg.password}$salt')).toString();
    return {'u': cfg.username, 't': token, 's': salt, 'v': apiVersion, 'c': clientName, 'f': 'json'};
  }

  String _randomSalt() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(12, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  Uri endpointUri(SubsonicConfig cfg, String endpoint, [Map<String, String>? extra, String? fixedSalt]) {
    final base = Uri.parse('${cfg.normalizedBase}/rest/$endpoint');
    return base.replace(
      queryParameters: {
        ...authParams(cfg, fixedSalt: fixedSalt),
        ...?extra,
      },
    );
  }

  Uri streamUri(SubsonicConfig cfg, String songId, {String? fixedSalt}) => endpointUri(cfg, 'stream', {
    'id': songId,
    if (cfg.losslessRaw) 'format': 'raw' else 'maxBitRate': '320',
  }, fixedSalt);

  String? coverArtUrl(SubsonicConfig cfg, String? coverArtId, {String? fixedSalt}) {
    if (coverArtId == null || coverArtId.isEmpty) return null;
    return endpointUri(cfg, 'getCoverArt', {'id': coverArtId, 'size': '512'}, fixedSalt).toString();
  }

  /// Verifies connectivity with `ping` and saves [cfg] on success. Returns server label (e.g. "Navidrome 0.54.0").
  Future<String> connect(SubsonicConfig cfg, {http.Client? client}) async {
    final body = await _getJson(cfg, 'ping', client: client);
    final type = (body['type'] as String?)?.trim();
    final version = (body['serverVersion'] as String?)?.trim() ?? (body['version'] as String?)?.trim();
    final label = [
      if (type != null && type.isNotEmpty) type,
      if (version != null && version.isNotEmpty) version,
    ].join(' ');
    final saved = SubsonicConfig(
      serverUrl: cfg.normalizedBase,
      username: cfg.username.trim(),
      password: cfg.password,
      losslessRaw: cfg.losslessRaw,
      serverType: label.isEmpty ? 'OpenSubsonic' : label,
    );
    _config = saved;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(saved.toJson()));
    return saved.serverType!;
  }

  Future<void> disconnect() async {
    _config = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  Future<List<SubsonicAlbum>> newestAlbums({int size = 24, http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, 'getAlbumList2', extra: {'type': 'newest', 'size': '$size'}, client: client);
    final list = (body['albumList2'] as Map?)?['album'];
    return parseAlbums(cfg, list);
  }

  Future<List<SubsonicPlaylist>> playlists({http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, 'getPlaylists', client: client);
    final list = (body['playlists'] as Map?)?['playlist'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map)
          SubsonicPlaylist(
            id: '${item['id']}',
            name: (item['name'] as String?) ?? 'Playlist',
            songCount: (item['songCount'] as num?)?.toInt() ?? 0,
            coverArtUrl: coverArtUrl(cfg, item['coverArt']?.toString()),
          ),
    ];
  }

  Future<List<Track>> albumTracks(String albumId, {http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, 'getAlbum', extra: {'id': albumId}, client: client);
    final songs = (body['album'] as Map?)?['song'];
    return parseSongs(cfg, songs);
  }

  Future<List<Track>> playlistTracks(String playlistId, {http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, 'getPlaylist', extra: {'id': playlistId}, client: client);
    final songs = (body['playlist'] as Map?)?['entry'];
    return parseSongs(cfg, songs);
  }

  Future<List<Track>> starredTracks({http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, 'getStarred2', client: client);
    final songs = (body['starred2'] as Map?)?['song'];
    return parseSongs(cfg, songs);
  }

  Future<({List<Track> songs, List<SubsonicAlbum> albums})> search(String query, {http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(
      cfg,
      'search3',
      extra: {'query': query, 'songCount': '40', 'albumCount': '16', 'artistCount': '0'},
      client: client,
    );
    final res = body['searchResult3'] as Map?;
    return (songs: parseSongs(cfg, res?['song']), albums: parseAlbums(cfg, res?['album']));
  }

  List<SubsonicAlbum> parseAlbums(SubsonicConfig cfg, Object? raw, {String? fixedSalt}) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map && item['id'] != null)
          SubsonicAlbum(
            id: '${item['id']}',
            name: (item['name'] ?? item['title'] ?? 'Album').toString(),
            artist: (item['artist'] ?? '').toString(),
            year: (item['year'] as num?)?.toInt(),
            songCount: (item['songCount'] as num?)?.toInt() ?? 0,
            coverArtUrl: coverArtUrl(cfg, item['coverArt']?.toString(), fixedSalt: fixedSalt),
          ),
    ];
  }

  List<Track> parseSongs(SubsonicConfig cfg, Object? raw, {String? fixedSalt}) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map && item['id'] != null)
          Track.subsonic(
            songId: '${item['id']}',
            streamUri: streamUri(cfg, '${item['id']}', fixedSalt: fixedSalt),
            title: (item['title'] ?? 'Unknown').toString(),
            artist: (item['artist'] ?? '').toString(),
            album: item['album']?.toString(),
            duration: item['duration'] is num ? Duration(seconds: (item['duration'] as num).toInt()) : null,
            trackNumber: (item['track'] as num?)?.toInt(),
            discNumber: (item['discNumber'] as num?)?.toInt(),
            artworkUrl: coverArtUrl(cfg, item['coverArt']?.toString(), fixedSalt: fixedSalt),
            audioQuality: formatQualityLabel(item),
          ),
    ];
  }

  /// Builds a concise quality badge from OpenSubsonic song metadata (e.g. `FLAC 24-bit / 96 kHz` or `MP3 320 kbps`).
  static String? formatQualityLabel(Map<dynamic, dynamic> song) {
    final suffix = (song['suffix'] as String?)?.trim().toUpperCase();
    final bitDepth = (song['bitDepth'] as num?)?.toInt();
    final sampleRate = (song['samplingRate'] as num?)?.toInt();
    final bitRate = (song['bitRate'] as num?)?.toInt();
    if (suffix == null || suffix.isEmpty) return null;
    if (bitDepth != null && sampleRate != null && sampleRate > 0) {
      final khz = sampleRate % 1000 == 0 ? '${sampleRate ~/ 1000}' : (sampleRate / 1000).toStringAsFixed(1);
      return '$suffix $bitDepth-bit / $khz kHz';
    }
    if (bitRate != null && bitRate > 0 && suffix != 'FLAC' && suffix != 'ALAC' && suffix != 'WAV') {
      return '$suffix $bitRate kbps';
    }
    return suffix;
  }

  SubsonicConfig _requireConfig() {
    final cfg = _config;
    if (cfg == null) throw StateError('No OpenSubsonic server configured');
    return cfg;
  }

  Future<Map<String, dynamic>> _getJson(
    SubsonicConfig cfg,
    String endpoint, {
    Map<String, String>? extra,
    http.Client? client,
  }) async {
    final uri = endpointUri(cfg, endpoint, extra);
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final decoded = jsonDecode(res.body);
      final root = decoded is Map ? decoded['subsonic-response'] : null;
      if (root is! Map<String, dynamic>) {
        throw Exception('Invalid OpenSubsonic response');
      }
      if (root['status'] != 'ok') {
        final err = root['error'];
        final msg = err is Map ? (err['message']?.toString() ?? 'Server error') : 'Server error';
        throw Exception(msg);
      }
      return root;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _config = null;
  }
}
