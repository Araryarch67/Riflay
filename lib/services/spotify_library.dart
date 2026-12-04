import 'language.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/track.dart';
import 'playlist_transfer.dart';

/// What Spotify's web player sends with every request, from its own sign-in.
typedef SpotifyAuth = ({String accessToken, String clientToken, String appVersion});

enum SpotifyItemKind { liked, playlist, album, artist }

/// One thing in the user's Spotify library: Liked Songs, a playlist, a saved
/// album or a followed artist.
class SpotifyItem {
  const SpotifyItem({
    required this.kind,
    required this.uri,
    required this.name,
    this.subtitle,
    this.imageUrl,
    this.count,
  });

  final SpotifyItemKind kind;

  /// `spotify:playlist:…`, `spotify:album:…`, `spotify:artist:…` or `spotify:collection:tracks`.
  final String uri;
  final String name;

  /// The owner of a playlist, the artists of an album.
  final String? subtitle;
  final String? imageUrl;

  /// How many songs it holds, when Spotify says.
  final int? count;
}

/// The Spotify sign-in is no longer valid and a fresh one didn't help.
class SpotifySignedOut implements Exception {
  const SpotifySignedOut();

  static String get message => tr.spotifySignInExpired;

  @override
  String toString() => message;
}

/// Reads the signed-in user's library through the web player's own GraphQL
/// ("pathfinder") API. Unofficial: Spotify can change it without notice, so
/// everything is parsed defensively and failures end as one calm sentence.
class SpotifyLibraryClient {
  SpotifyLibraryClient({required this.auth, http.Client? client})
    : _http = client ?? http.Client(),
      _ownsClient = client == null;

  /// Gives the current tokens; `force` asks for fresh ones after a 401.
  final Future<SpotifyAuth> Function({bool force}) auth;
  final http.Client _http;
  final bool _ownsClient;

  static const _ua = 'Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0';
  static const _endpoint = 'https://api-partner.spotify.com/pathfinder/v2/query';
  static const _timeout = Duration(seconds: 30);
  static PlaylistTransferError get _failure => PlaylistTransferError(tr.spotifyReadFailed);

  /// The query hashes of the web player at the time of writing; used when its
  /// bundle can't be read. profileAttributes has none: the name is optional.
  static const _fallbackHashes = {
    'libraryV3': '390c78e5b951029bad359785e69b07b536a509c581cbcd0aded5e5067f187455',
    'fetchLibraryTracks': '087278b20b743578a6262c2b0b4bcd20d879c503cc359a2285baf083ef944240',
    'fetchPlaylist': '21ea11a6ac75a5f3e01fd365d29c18e0a4a8b7dc09f89bbb5d73910190c6acaf',
    'getAlbum': '0b6ce3511e1b02e4a40fa95440f992acbe85080eb308af9194322d708fc1914f',
  };

  /// Hashes of the queries Canvas uses, for when the live bundle can't be read; not required in it.
  static const _canvasHashes = {
    'searchSuggestions': 'f244254b94c0e824d458ac216e0f8406a73f2f69a9ff52831a2f78fa774ff6ce',
    'canvas': '575138ab27cd5c1b3e54da54d0a7cc8d85485402de26340c2145f0f6bb5e7a9f',
  };

  Future<Map<String, String>>? _hashes;

  void close() {
    if (_ownsClient) _http.close();
  }

  /// The account's display name and avatar photo URL, or nulls when they can't be read.
  Future<({String? name, String? avatarUrl})> profileInfo() async {
    final data = await _query('profileAttributes', const {}, optional: true);
    if (data == null) return (name: null, avatarUrl: null);
    final rawName = _at(data, const ['data', 'me', 'profile', 'name']);
    final name = rawName is String && rawName.trim().isNotEmpty ? rawName.trim() : null;
    String? avatarUrl;
    final sources = _at(data, const ['data', 'me', 'profile', 'avatar', 'sources']);
    if (sources is List && sources.isNotEmpty) {
      for (final s in sources) {
        if (s is Map && s['url'] is String && (s['url'] as String).isNotEmpty) {
          avatarUrl = s['url'] as String;
          break;
        }
      }
    }
    return (name: name, avatarUrl: avatarUrl);
  }

  /// The account's display name, or null when it can't be read.
  Future<String?> profileName() async => (await profileInfo()).name;

  /// Liked Songs first, then the playlists (folders are flattened away).
  Future<List<SpotifyItem>> playlists() async {
    final items = await _library('Playlists');
    final liked = items.where((i) => i.kind == SpotifyItemKind.liked);
    return [...liked, ...items.where((i) => i.kind == SpotifyItemKind.playlist)];
  }

  Future<List<SpotifyItem>> albums() => _library('Albums');

  Future<List<SpotifyItem>> artists() => _library('Artists');

  Future<List<SpotifyItem>> _library(String filter) async {
    final out = <SpotifyItem>[];
    final seen = <String>{};
    var offset = 0;
    int? total;
    while (total == null || offset < total) {
      final data = await _query('libraryV3', {
        'filters': [filter],
        'order': null,
        'textFilter': null,
        'features': const ['LIKED_SONGS'],
        'limit': 50,
        'offset': offset,
        'flatten': true,
        'includeFoldersWhenFlattening': true,
        'folderUri': null,
      });
      final page = _at(data, const ['data', 'me', 'libraryV3']);
      final raw = _at(page, const ['items']);
      if (raw is! List) throw _bad('libraryV3 had no items');
      total = _at(page, const ['totalCount']) as int? ?? raw.length;
      for (final entry in raw) {
        final item = _libraryItem(_at(entry, const ['item']), filter);
        if (item != null && seen.add(item.uri)) out.add(item);
      }
      // Advance by what Spotify sent, not by what parsed, so pages stay aligned.
      if (raw.isEmpty) break;
      offset += raw.length;
    }
    return out;
  }

  static SpotifyItem? _libraryItem(Object? item, String filter) {
    if (item is! Map) return null;
    final data = _at(item, const ['data']);
    final type = _at(data, const ['__typename']) as String? ?? '';
    final uri = (item['_uri'] ?? _at(data, const ['uri'])) as Object?;
    if (uri is! String || uri.isEmpty || type.contains('Folder') || uri.contains(':folder:')) return null;
    String? text(List<Object> path) {
      final v = _at(data, path);
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    String? image(List<Object> path) => text([...path, 'sources', 0, 'url']);
    String names(List<Object> path) => _names(_at(data, path));

    if (uri == 'spotify:collection:tracks') {
      if (filter != 'Playlists') return null;
      return SpotifyItem(
        kind: SpotifyItemKind.liked,
        uri: uri,
        name: text(const ['name']) ?? 'Liked Songs',
        count: _at(data, const ['count']) as int?,
      );
    }
    final name = text(const ['name']) ?? text(const ['profile', 'name']);
    if (name == null) return null;
    switch (filter) {
      case 'Playlists':
        if (!uri.startsWith('spotify:playlist:')) return null;
        return SpotifyItem(
          kind: SpotifyItemKind.playlist,
          uri: uri,
          name: name,
          subtitle: text(const ['ownerV2', 'data', 'name']),
          imageUrl: image(const ['images', 'items', 0]),
          count: _at(data, const ['content', 'totalCount']) as int?,
        );
      case 'Albums':
        if (!uri.startsWith('spotify:album:')) return null;
        final artists = names(const ['artists', 'items']);
        return SpotifyItem(
          kind: SpotifyItemKind.album,
          uri: uri,
          name: name,
          subtitle: artists.isEmpty ? null : artists,
          imageUrl: image(const ['coverArt']),
        );
      default:
        if (!uri.startsWith('spotify:artist:')) return null;
        return SpotifyItem(
          kind: SpotifyItemKind.artist,
          uri: uri,
          name: name,
          imageUrl: image(const ['visuals', 'avatarImage']),
        );
    }
  }

  /// The songs of Liked Songs, a playlist or an album, at most [max]. The
  /// result's `total` is the real size. Artists aren't imported as songs.
  Future<ForeignPlaylist> songs(SpotifyItem item, {int max = 5000}) async {
    if (item.kind == SpotifyItemKind.artist) throw ArgumentError('Artists have no songs to import.');
    final (operation, pageSize) = switch (item.kind) {
      SpotifyItemKind.liked => ('fetchLibraryTracks', 50),
      SpotifyItemKind.playlist => ('fetchPlaylist', 100),
      _ => ('getAlbum', 50),
    };
    final songs = <ForeignSong>[];
    var offset = 0;
    int? total;
    while (songs.length < max && (total == null || offset < total)) {
      final data = await _query(operation, switch (item.kind) {
        SpotifyItemKind.liked => {'offset': offset, 'limit': pageSize},
        SpotifyItemKind.playlist => {
          'uri': item.uri,
          'offset': offset,
          'limit': pageSize,
          'enableWatchFeedEntrypoint': false,
        },
        _ => {'uri': item.uri, 'locale': '', 'offset': offset, 'limit': pageSize},
      });
      final (page, tracks) = switch (item.kind) {
        SpotifyItemKind.liked => _pair(data, const ['data', 'me', 'library', 'tracks'], (e) => _at(e, const ['track'])),
        SpotifyItemKind.playlist => _pair(
          data,
          const ['data', 'playlistV2', 'content'],
          (e) => _at(e, const ['itemV2', 'data']),
          tracksOnly: true,
        ),
        // An album's songs don't repeat its name and cover.
        _ => _pair(
          data,
          const ['data', 'albumUnion', 'tracksV2'],
          (e) => _at(e, const ['track']),
          album: item.name,
          artwork: item.imageUrl,
        ),
      };
      final raw = _at(page, const ['items']);
      if (raw is! List) throw _bad('$operation had no items');
      total = _at(page, const ['totalCount']) as int? ?? raw.length;
      for (final t in tracks) {
        if (songs.length >= max) break;
        songs.add(t);
      }
      if (raw.isEmpty) break;
      offset += raw.length;
    }
    return ForeignPlaylist(title: item.name, service: 'Spotify', songs: songs, total: total ?? songs.length);
  }

  /// A page of [path] in [data] and the songs on it. Liked Songs wrap the
  /// track one level deeper (`track.data`), so [pick] may return either shape.
  static (Object?, List<ForeignSong>) _pair(
    Object? data,
    List<Object> path,
    Object? Function(Object?) pick, {
    bool tracksOnly = false,
    String? album,
    String? artwork,
  }) {
    final page = _at(data, path);
    final raw = _at(page, const ['items']);
    final out = <ForeignSong>[];
    if (raw is List) {
      for (final entry in raw) {
        var t = pick(entry);
        // Liked Songs: track{_uri, data{…}}.
        final outer = t is Map ? t['_uri'] : null;
        if (t is Map && t['data'] is Map && t['name'] == null) t = t['data'];
        final song = _song(t, tracksOnly: tracksOnly, uri: outer, album: album, artwork: artwork);
        if (song != null) out.add(song);
      }
    }
    return (page, out);
  }

  /// Skips episodes, local files and anything without a name.
  static ForeignSong? _song(Object? t, {bool tracksOnly = false, Object? uri, String? album, String? artwork}) {
    if (t is! Map) return null;
    final type = t['__typename'];
    if (tracksOnly ? type != 'Track' : (type != null && type != 'Track')) return null;
    final title = t['name'];
    if (title is! String || title.trim().isEmpty) return null;
    final ms = _at(t, const ['trackDuration', 'totalMilliseconds']) ?? _at(t, const ['duration', 'totalMilliseconds']);
    final artist = _names(_at(t, const ['artists', 'items']));
    final duration = ms is int && ms > 0 ? Duration(milliseconds: ms) : null;
    final id = trackIdOf(t['uri'] ?? uri);
    return ForeignSong(
      title: title.trim(),
      artist: artist,
      duration: duration,
      native: id == null
          ? null
          : Track.spotify(
              trackId: id,
              title: title.trim(),
              artist: artist.isEmpty ? Track.unknownArtist : artist,
              album: switch (_at(t, const ['albumOfTrack', 'name'])) {
                final String name when name.trim().isNotEmpty => name.trim(),
                _ => album,
              },
              duration: duration,
              artworkUrl: _cover(_at(t, const ['albumOfTrack', 'coverArt', 'sources'])) ?? artwork,
            ),
    );
  }

  /// The id in `spotify:track:<id>` (22 letters and digits); null for anything else (a local file, an episode).
  @visibleForTesting
  static String? trackIdOf(Object? uri) {
    if (uri is! String) return null;
    return RegExp(r'^spotify:track:([0-9A-Za-z]{22})$').firstMatch(uri)?.group(1);
  }

  /// The largest of a cover's sizes (Spotify lists 64, 300 and 640 px).
  static String? _cover(Object? sources) {
    if (sources is! List) return null;
    String? best;
    var width = -1;
    for (final s in sources) {
      if (s is! Map || s['url'] is! String) continue;
      final w = s['width'] is int ? s['width'] as int : 0;
      if (w > width) (best, width) = (s['url'] as String, w);
    }
    return best;
  }

  static String _names(Object? artists) {
    if (artists is! List) return '';
    return [
      for (final a in artists)
        if (_at(a, const ['profile', 'name']) case final String n when n.trim().isNotEmpty) n.trim(),
    ].join(', ');
  }

  /// The persisted-query hashes of the live web player, scanned once.
  Future<Map<String, String>> _operationHashes({bool rescan = false}) {
    if (rescan) _hashes = null;
    return _hashes ??= _scanHashes();
  }

  Future<Map<String, String>> _scanHashes() async {
    try {
      final headers = {'user-agent': _ua, 'accept-language': 'en'};
      final page = await _http.get(Uri.parse('https://open.spotify.com/'), headers: headers).timeout(_timeout);
      if (page.statusCode != 200) throw 'web player page answered ${page.statusCode}';
      // The main bundle only; vendor~ and encore~ bundles carry no queries.
      final bundle = RegExp(r'https://open\.spotifycdn\.com/cdn/build/web-player/web-player\.[0-9a-f]+\.js');
      final url = bundle.firstMatch(page.body)?.group(0);
      if (url == null) throw 'no web player bundle in the page';
      final js = await _http.get(Uri.parse(url), headers: headers).timeout(_timeout);
      if (js.statusCode != 200) throw 'bundle answered ${js.statusCode}';
      final found = <String, String>{};
      for (final m in RegExp(r'"(\w+)","(?:query|mutation)","([0-9a-f]{64})"').allMatches(js.body)) {
        found[m.group(1)!] = m.group(2)!;
      }
      if (!_fallbackHashes.keys.every(found.containsKey)) throw 'bundle lacks some library queries';
      return {..._canvasHashes, ...found};
    } catch (e) {
      debugPrint('Spotify: reading the query hashes failed, using the built-in ones: $e');
      return {..._fallbackHashes, ..._canvasHashes};
    }
  }

  /// The Spotify track that is [title] by [artist] (the web player's own search), or null.
  Future<String?> findTrack(String title, String artist, {Duration? duration}) async {
    final r = await _query('searchSuggestions', {
      'query': '$artist $title'.trim(),
      'limit': 10,
      'numberOfTopResults': 10,
      'offset': 0,
      'includeAuthors': false,
      'includeAlbumPreReleases': false,
      'includeEpisodeContentRatingsV2': false,
    }, optional: true);
    return bestTrack(tracksIn(r), title, artist, duration: duration);
  }

  /// Every track named in a search answer, wherever the answer puts it: uri, name, artists, length.
  @visibleForTesting
  static List<({String uri, String name, List<String> artists, Duration? duration})> tracksIn(Object? node) {
    final out = <({String uri, String name, List<String> artists, Duration? duration})>[];
    final seen = <String>{};
    void walk(Object? n) {
      if (n is List) {
        for (final e in n) {
          walk(e);
        }
      } else if (n is Map) {
        final uri = n['uri'];
        if (uri is String && uri.startsWith('spotify:track:') && n['name'] is String && seen.add(uri)) {
          final artists = [
            for (final a in (_at(n, const ['artists', 'items']) as List? ?? const []).whereType<Map>())
              if (_at(a, const ['profile', 'name']) case final String name) name,
          ];
          final ms =
              _at(n, const ['duration', 'totalMilliseconds']) ?? _at(n, const ['trackDuration', 'totalMilliseconds']);
          out.add((
            uri: uri,
            name: n['name'] as String,
            artists: artists,
            duration: ms is int ? Duration(milliseconds: ms) : null,
          ));
        }
        for (final v in n.values) {
          walk(v);
        }
      }
    }

    walk(node);
    return out;
  }

  /// The candidate that is the same song: its name holds the title (or the other way round), one of its artists
  /// is in [artist], and its length (when both are known) is within ten seconds.
  @visibleForTesting
  static String? bestTrack(
    List<({String uri, String name, List<String> artists, Duration? duration})> found,
    String title,
    String artist, {
    Duration? duration,
  }) {
    String norm(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]|feat\..*|ft\..*'), '')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .trim();
    final t = norm(title), a = norm(artist);
    for (final f in found) {
      final n = norm(f.name);
      if (n.isEmpty || !(n.contains(t) || t.contains(n))) continue;
      if (f.artists.isNotEmpty && !f.artists.any((x) => a.contains(norm(x)) || norm(x).contains(a))) continue;
      if (duration != null && f.duration != null && (f.duration! - duration).abs() > const Duration(seconds: 10)) {
        continue;
      }
      return f.uri;
    }
    return null;
  }

  /// The looping video Spotify shows with [trackUri] (its Canvas), or null when it has none, or only a still.
  Future<Uri?> canvasUrl(String trackUri) async {
    final r = await _query('canvas', {'trackUri': trackUri}, optional: true);
    return canvasIn(r);
  }

  @visibleForTesting
  static Uri? canvasIn(Object? answer) {
    final c = _at(answer, const ['data', 'trackUnion', 'canvas']);
    if (c is! Map || c['url'] is! String) return null;
    final url = Uri.tryParse(c['url'] as String);
    final type = '${c['type'] ?? ''}'.toUpperCase();
    if (url == null || !url.hasScheme || type.contains('IMAGE') || type.contains('GIF')) return null;
    return url;
  }

  /// Runs a persisted query and returns the decoded body. With [optional], a
  /// missing hash or a failure gives null instead of an error.
  Future<Map<String, Object?>?> _query(
    String operation,
    Map<String, Object?> variables, {
    bool optional = false,
  }) async {
    var refreshed = false;
    var rescanned = false;
    var throttled = 0;
    var dropped = 0;
    var forceAuth = false;
    while (true) {
      final hash = (await _operationHashes())[operation];
      if (hash == null) {
        if (optional) return null;
        throw _bad('no hash for $operation');
      }
      final http.Response res;
      try {
        final tokens = await auth(force: forceAuth);
        forceAuth = false;
        res = await _http
            .post(
              Uri.parse(_endpoint),
              headers: {
                'authorization': 'Bearer ${tokens.accessToken}',
                'client-token': tokens.clientToken,
                'app-platform': 'WebPlayer',
                if (tokens.appVersion.isNotEmpty) 'spotify-app-version': tokens.appVersion,
                'content-type': 'application/json;charset=UTF-8',
                'accept': 'application/json',
                'accept-language': 'en',
                // Spotify answers 403 to a non-browser user agent.
                'user-agent': _ua,
              },
              body: jsonEncode({
                'variables': variables,
                'operationName': operation,
                'extensions': {
                  'persistedQuery': {'version': 1, 'sha256Hash': hash},
                },
              }),
            )
            .timeout(_timeout);
      } on SpotifySignedOut {
        rethrow;
      } catch (e) {
        // A dropped connection or a timeout is often gone a moment later.
        if (dropped < 2) {
          await Future<void>.delayed(Duration(milliseconds: 500 * ++dropped));
          continue;
        }
        if (optional) return null;
        throw _bad('$operation request failed: $e');
      }
      if (res.statusCode == 401) {
        if (refreshed) throw const SpotifySignedOut();
        refreshed = true;
        forceAuth = true;
        continue;
      }
      if (res.statusCode == 429 && throttled < 3) {
        throttled++;
        final secs = int.tryParse(res.headers['retry-after'] ?? '') ?? 2;
        await Future<void>.delayed(Duration(seconds: secs.clamp(0, 10)));
        continue;
      }
      // Spotify's servers answer 5xx now and then under load; the same request usually goes through next time.
      if (res.statusCode >= 500 && dropped < 2) {
        await Future<void>.delayed(Duration(milliseconds: 500 * ++dropped));
        continue;
      }
      Object? body;
      try {
        body = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
      // Spotify answers an unknown hash with an error, whatever the status.
      if (!rescanned && res.body.contains('PersistedQueryNotFound')) {
        rescanned = true;
        await _operationHashes(rescan: true);
        continue;
      }
      if (res.statusCode != 200 || body is! Map<String, Object?> || body['data'] == null) {
        if (optional) return null;
        throw _bad(
          '$operation answered ${res.statusCode}: ${res.body.length > 300 ? res.body.substring(0, 300) : res.body}',
        );
      }
      return body;
    }
  }

  static PlaylistTransferError _bad(String why) {
    debugPrint('Spotify library: $why');
    return _failure;
  }

  static Object? _at(Object? node, List<Object> path) {
    for (final key in path) {
      node = switch ((node, key)) {
        (final Map m, final String k) => m[k],
        (final List l, final int i) when i >= 0 && i < l.length => l[i],
        _ => null,
      };
    }
    return node;
  }
}
