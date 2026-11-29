import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// A live internet radio station (Icecast / Shoutcast / Radio Browser directory).
@immutable
class RadioStation {
  const RadioStation({
    required this.id,
    required this.name,
    required this.streamUrl,
    this.country = '',
    this.codec = '',
    this.bitrate = 0,
    this.faviconUrl,
    this.tags = '',
  });

  final String id;
  final String name;
  final String streamUrl;
  final String country;
  final String codec;
  final int bitrate;
  final String? faviconUrl;
  final String tags;

  bool get isLossless => codec.toUpperCase() == 'FLAC';

  String get qualityLabel {
    final c = codec.trim().toUpperCase();
    if (c == 'FLAC') return 'FLAC Lossless';
    if (c.isNotEmpty && bitrate > 0) return '$c $bitrate kbps';
    if (c.isNotEmpty) return c;
    return bitrate > 0 ? '$bitrate kbps' : 'Radio';
  }

  Track toTrack() => Track.radio(
    stationId: id,
    streamUri: Uri.parse(streamUrl),
    name: name,
    subtitle: [if (country.isNotEmpty) country, qualityLabel].join(' · '),
    artworkUrl: faviconUrl != null && faviconUrl!.startsWith('https://') ? faviconUrl : null,
    audioQuality: qualityLabel,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': streamUrl,
    'country': country,
    'codec': codec,
    'bitrate': bitrate,
    if (faviconUrl != null) 'icon': faviconUrl,
    'tags': tags,
  };

  static RadioStation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['stationuuid'] ?? raw['id'])?.toString();
    final name = (raw['name'])?.toString().trim();
    final url = (raw['url_resolved'] ?? raw['url'])?.toString().trim();
    if (id == null || id.isEmpty || name == null || name.isEmpty || url == null || url.isEmpty) return null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
    return RadioStation(
      id: id,
      name: name,
      streamUrl: url,
      country: (raw['country'] ?? '').toString(),
      codec: (raw['codec'] ?? '').toString(),
      bitrate: (raw['bitrate'] as num?)?.toInt() ?? 0,
      faviconUrl: (raw['favicon'] ?? raw['icon'])?.toString(),
      tags: (raw['tags'] ?? '').toString(),
    );
  }
}

/// Client for Radio Browser API (`de1.api.radio-browser.info`) + user-saved favorite stations.
class RadioBrowserClient extends ChangeNotifier {
  RadioBrowserClient._();

  static final instance = RadioBrowserClient._();

  static const _favKey = 'radio.favorites.v1';
  static const _apiHost = 'https://de1.api.radio-browser.info';

  final Map<String, RadioStation> _favorites = {};
  Future<void>? _loading;

  List<RadioStation> get favorites => List.unmodifiable(_favorites.values);
  bool isFavorite(String id) => _favorites.containsKey(id);

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_favKey);
    _favorites.clear();
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final s = RadioStation.fromJson(item);
            if (s != null) _favorites[s.id] = s;
          }
        }
      } catch (e) {
        debugPrint('RadioBrowserClient: failed to load favorites: $e');
      }
    }
    notifyListeners();
  }

  Future<void> toggleFavorite(RadioStation station) async {
    if (_favorites.containsKey(station.id)) {
      _favorites.remove(station.id);
    } else {
      _favorites[station.id] = station;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_favKey, jsonEncode([for (final s in _favorites.values) s.toJson()]));
  }

  /// Searches stations via Radio Browser API; set [losslessOnly] for FLAC hi-fi stations.
  Future<List<RadioStation>> search({
    String query = '',
    bool losslessOnly = false,
    int limit = 30,
    http.Client? client,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      'hidebroken': 'true',
      'order': 'votes',
      'reverse': 'true',
      if (query.trim().isNotEmpty) 'name': query.trim(),
      if (losslessOnly) 'codec': 'FLAC',
    };
    final uri = Uri.parse('$_apiHost/json/stations/search').replace(queryParameters: params);
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(uri, headers: const {'User-Agent': 'Riflay/1.9', 'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final list = jsonDecode(res.body);
      if (list is! List) return const [];
      return [for (final item in list) ?RadioStation.fromJson(item)];
    } finally {
      if (client == null) httpClient.close();
    }
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _favorites.clear();
  }
}
