import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// Saved connection settings for a self-hosted Jellyfin media server.
@immutable
class JellyfinConfig {
  const JellyfinConfig({
    required this.serverUrl,
    required this.username,
    required this.userId,
    required this.accessToken,
    this.serverName,
    this.losslessStatic = true,
  });

  final String serverUrl;
  final String username;
  final String userId;
  final String accessToken;
  final String? serverName;

  /// Requests untouched original audio (`static=true`) for FLAC/ALAC/WAV/DSD playback.
  final bool losslessStatic;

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
    'userId': userId,
    'token': accessToken,
    if (serverName != null) 'name': serverName,
    'raw': losslessStatic,
  };

  static JellyfinConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['url'], user = raw['user'], uid = raw['userId'], token = raw['token'];
    if (url is! String || url.isEmpty || user is! String || uid is! String || token is! String) return null;
    return JellyfinConfig(
      serverUrl: url,
      username: user,
      userId: uid,
      accessToken: token,
      serverName: raw['name'] as String?,
      losslessStatic: raw['raw'] != false,
    );
  }
}

@immutable
class JellyfinCollection {
  const JellyfinCollection({required this.id, required this.name, required this.subtitle, this.coverUrl});

  final String id;
  final String name;
  final String subtitle;
  final String? coverUrl;
}

/// Client for self-hosted Jellyfin servers (REST API with MediaBrowser token authentication).
class JellyfinClient extends ChangeNotifier {
  JellyfinClient._();

  static final instance = JellyfinClient._();

  static const _prefsKey = 'jellyfin.config.v1';
  static const _deviceHeader = 'MediaBrowser Client="Riflay", Device="Riflay", DeviceId="riflay-client", Version="1.9"';

  JellyfinConfig? _config;
  Future<void>? _loading;

  JellyfinConfig? get config => _config;
  bool get connected => _config != null;

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        _config = JellyfinConfig.fromJson(jsonDecode(raw));
      } catch (e) {
        debugPrint('JellyfinClient: failed to load config: $e');
      }
    }
    notifyListeners();
  }

  static Map<String, String> authHeaders({String? token}) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'X-Emby-Authorization': token == null ? _deviceHeader : '$_deviceHeader, Token="$token"',
  };

  static Uri streamUri(JellyfinConfig cfg, String itemId) {
    final base = Uri.parse('${cfg.normalizedBase}/Audio/$itemId/stream');
    return base.replace(
      queryParameters: {
        if (cfg.losslessStatic) 'static': 'true' else 'audioBitRate': '320000',
        'api_key': cfg.accessToken,
      },
    );
  }

  static String? imageUrl(JellyfinConfig cfg, String? itemId) {
    if (itemId == null || itemId.isEmpty) return null;
    return '${cfg.normalizedBase}/Items/$itemId/Images/Primary?maxWidth=512&api_key=${Uri.encodeQueryComponent(cfg.accessToken)}';
  }

  /// Authenticates with username & password via `/Users/AuthenticateByName` and persists the session token.
  Future<String> connect({
    required String serverUrl,
    required String username,
    required String password,
    bool losslessStatic = true,
    http.Client? client,
  }) async {
    final temp = JellyfinConfig(
      serverUrl: serverUrl,
      username: username.trim(),
      userId: '',
      accessToken: '',
      losslessStatic: losslessStatic,
    );
    final uri = Uri.parse('${temp.normalizedBase}/Users/AuthenticateByName');
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .post(uri, headers: authHeaders(), body: jsonEncode({'Username': username.trim(), 'Pw': password}))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final token = body['AccessToken'] as String?;
      final user = body['User'] as Map<String, dynamic>?;
      final userId = user?['Id'] as String?;
      if (token == null || userId == null) throw Exception('Invalid Jellyfin auth response');

      final serverName = (body['ServerId'] as String?) ?? 'Jellyfin';
      final saved = JellyfinConfig(
        serverUrl: temp.normalizedBase,
        username: username.trim(),
        userId: userId,
        accessToken: token,
        serverName: serverName,
        losslessStatic: losslessStatic,
      );
      _config = saved;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(saved.toJson()));
      return saved.username;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<void> disconnect() async {
    _config = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  Future<List<JellyfinCollection>> recentAlbums({int limit = 24, http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, '/Users/${cfg.userId}/Items', {
      'IncludeItemTypes': 'MusicAlbum',
      'Recursive': 'true',
      'SortBy': 'DateCreated',
      'SortOrder': 'Descending',
      'Limit': '$limit',
    }, client: client);
    return parseCollections(cfg, body['Items']);
  }

  Future<List<JellyfinCollection>> playlists({int limit = 24, http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, '/Users/${cfg.userId}/Items', {
      'IncludeItemTypes': 'Playlist',
      'Recursive': 'true',
      'Limit': '$limit',
    }, client: client);
    return parseCollections(cfg, body['Items']);
  }

  Future<List<Track>> parentTracks(String parentId, {http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, '/Users/${cfg.userId}/Items', {
      'ParentId': parentId,
      'IncludeItemTypes': 'Audio',
      'Recursive': 'true',
      'SortBy': 'ParentIndexNumber,IndexNumber,SortName',
      'Fields': 'MediaSources',
    }, client: client);
    return parseTracks(cfg, body['Items']);
  }

  Future<List<Track>> searchSongs(String query, {int limit = 40, http.Client? client}) async {
    final cfg = _requireConfig();
    final body = await _getJson(cfg, '/Users/${cfg.userId}/Items', {
      'SearchTerm': query,
      'IncludeItemTypes': 'Audio',
      'Recursive': 'true',
      'Limit': '$limit',
      'Fields': 'MediaSources',
    }, client: client);
    return parseTracks(cfg, body['Items']);
  }

  static List<JellyfinCollection> parseCollections(JellyfinConfig cfg, Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map && item['Id'] != null)
          JellyfinCollection(
            id: '${item['Id']}',
            name: (item['Name'] ?? 'Collection').toString(),
            subtitle: ((item['AlbumArtist'] ?? item['ProductionYear'] ?? '')).toString(),
            coverUrl: imageUrl(cfg, '${item['Id']}'),
          ),
    ];
  }

  static List<Track> parseTracks(JellyfinConfig cfg, Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map && item['Id'] != null) _parseOneTrack(cfg, item),
    ];
  }

  static Track _parseOneTrack(JellyfinConfig cfg, Map<dynamic, dynamic> item) {
    final id = '${item['Id']}';
    final artists = item['Artists'];
    final artist = artists is List && artists.isNotEmpty
        ? artists.join(', ')
        : (item['AlbumArtist']?.toString() ?? 'Unknown artist');
    final ticks = item['RunTimeTicks'];
    // Jellyfin RunTimeTicks is in 100-nanosecond units (10,000 ticks = 1 ms).
    final duration = ticks is num && ticks > 0 ? Duration(milliseconds: (ticks / 10000).round()) : null;
    final artId = (item['AlbumId'] ?? item['Id'])?.toString();
    return Track.jellyfin(
      itemId: id,
      streamUri: streamUri(cfg, id),
      title: (item['Name'] ?? 'Unknown').toString(),
      artist: artist,
      album: item['Album']?.toString(),
      duration: duration,
      trackNumber: (item['IndexNumber'] as num?)?.toInt(),
      discNumber: (item['ParentIndexNumber'] as num?)?.toInt(),
      artworkUrl: imageUrl(cfg, artId),
      audioQuality: _qualityFromItem(item),
    );
  }

  static String? _qualityFromItem(Map<dynamic, dynamic> item) {
    final sources = item['MediaSources'];
    if (sources is! List || sources.isEmpty || sources.first is! Map) return null;
    final first = sources.first as Map;
    final container = (first['Container'] as String?)?.trim().toUpperCase();
    final bitrate = (first['Bitrate'] as num?)?.toInt();
    if (container == null || container.isEmpty) return null;
    if (container == 'FLAC' || container == 'ALAC' || container == 'WAV' || container == 'DSF') {
      return container;
    }
    if (bitrate != null && bitrate > 0) {
      return '$container ${(bitrate / 1000).round()} kbps';
    }
    return container;
  }

  JellyfinConfig _requireConfig() {
    final cfg = _config;
    if (cfg == null) throw StateError('No Jellyfin server configured');
    return cfg;
  }

  Future<Map<String, dynamic>> _getJson(
    JellyfinConfig cfg,
    String path,
    Map<String, String> query, {
    http.Client? client,
  }) async {
    final uri = Uri.parse('${cfg.normalizedBase}$path').replace(queryParameters: query);
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(uri, headers: authHeaders(token: cfg.accessToken))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }
      return jsonDecode(res.body) as Map<String, dynamic>;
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
