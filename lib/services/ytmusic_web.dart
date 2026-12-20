import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:http/http.dart' as http;

import '../platform/background.dart';
import 'language.dart';
import 'request_gate.dart';

/// A song row as YouTube Music returns it.
class WebTrack {
  const WebTrack({
    required this.videoId,
    required this.title,
    required this.artist,
    this.duration,
    this.artworkUrl,
    this.setVideoId,
    this.artistId,
    this.channelId,
    this.popularityCount,
  });

  final String videoId;
  final String title;
  final String artist;
  final Duration? duration;
  final String? artworkUrl;

  /// The first artist's channel (`UC…`), when the row links to it.
  final String? artistId;

  /// The channel that uploaded a video with no artist linked (a cover, a fan upload).
  final String? channelId;

  /// This row's id inside a playlist (the same song can be in it twice);
  /// removing and moving songs refer to it.
  final String? setVideoId;

  /// Parsed play / view / like count from search metadata (e.g. "38M plays" → 38000000).
  final int? popularityCount;

  WebTrack withArtist(String name) => WebTrack(
    videoId: videoId,
    title: title,
    artist: name,
    duration: duration,
    artworkUrl: artworkUrl,
    setVideoId: setVideoId,
    artistId: artistId,
    channelId: channelId,
    popularityCount: popularityCount,
  );
}

/// A part of a song that a music video also has, at its own time in the video.
class VideoSegment {
  const VideoSegment({required this.songStart, required this.videoStart, required this.length});

  final Duration songStart;
  final Duration videoStart;
  final Duration length;
}

/// The music video that goes with a song: the song itself when it is a video
/// (YouTube Music's OMV / UGC), or its video counterpart, with the parts both
/// share.
class MusicVideo {
  const MusicVideo({
    required this.videoId,
    this.segments = const [],
    this.offset = Duration.zero,
    this.rate = 1,
    this.url,
  });

  /// A video played from this address, looping on its own instead of following the song (Spotify's Canvas).
  final Uri? url;

  /// Loops by itself ([url]): no seeking to the song.
  bool get loops => url != null;

  final String videoId;

  /// Where the song's parts are in the video. Empty: one timeline, the song's moved by [offset] and run at [rate]
  /// (measured from both soundtracks: another edit can start a little earlier or later, or run a little slower).
  final List<VideoSegment> segments;
  final Duration offset;
  final double rate;

  /// This video on the timeline measured against the song.
  MusicVideo shifted(Duration offset, double rate) => MusicVideo(videoId: videoId, offset: offset, rate: rate);

  /// The point in the video that goes with [song], or null when the video
  /// doesn't have that part (an intro or a scene that only the video has
  /// moves the rest along).
  Duration? videoTimeAt(Duration song) {
    if (segments.isEmpty) {
      if (offset == Duration.zero && rate == 1) return song;
      final at = Duration(microseconds: (song.inMicroseconds * rate).round()) + offset;
      return at.isNegative ? null : at;
    }
    for (final s in segments) {
      if (song >= s.songStart && song < s.songStart + s.length) return s.videoStart + (song - s.songStart);
    }
    return null;
  }
}

/// Who can see a playlist.
enum PlaylistPrivacy {
  public('PUBLIC'),
  unlisted('UNLISTED'),
  private('PRIVATE');

  const PlaylistPrivacy(this.api);
  final String api;
  String get label => switch (this) {
    public => tr.privacyPublicLabel,
    unlisted => tr.privacyUnlistedLabel,
    private => tr.privacyPrivateLabel,
  };

  static PlaylistPrivacy? parse(Object? s) => values.where((v) => v.api == s).firstOrNull;
}

/// A playlist page: its songs, and whether the signed-in account owns it.
class WebPlaylistPage {
  const WebPlaylistPage({
    required this.tracks,
    required this.owned,
    this.collaborative = false,
    this.privacy,
    this.description,
  });

  final List<WebTrack> tracks;
  final bool owned;

  /// Friends were invited to add songs (the header shows their faces).
  final bool collaborative;
  final PlaylistPrivacy? privacy;
  final String? description;
}

/// A playlist from the signed-in library.
class WebPlaylist {
  const WebPlaylist({required this.id, required this.title, required this.count, this.thumbnailUrl});

  final String id;
  final String title;
  final int count;
  final String? thumbnailUrl;
}

/// What a search hit opens.
enum WebResultKind { song, artist, album, playlist }

/// One search hit: a song (with [track]) or something to open ([browseId]).
class WebResult {
  const WebResult({
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.thumbnailUrl,
    this.browseId,
    this.track,
  });

  final WebResultKind kind;
  final String title;
  final String subtitle;
  final String? thumbnailUrl;

  /// `UC…` artist, `MPRE…` album, `VL…` playlist; opens with [YtMusicWeb.browseTracks].
  final String? browseId;
  final WebTrack? track;
}

/// YouTube Music's unfiltered search: the top hit, then a few of each kind.
class WebSearch {
  const WebSearch({
    this.top,
    this.songs = const [],
    this.artists = const [],
    this.albums = const [],
    this.playlists = const [],
  });

  final WebResult? top;
  final List<WebTrack> songs;
  final List<WebResult> artists;
  final List<WebResult> albums;
  final List<WebResult> playlists;
}

/// Suggestions while typing: completed searches, and direct hits.
class WebSuggestions {
  const WebSuggestions({this.queries = const [], this.items = const []});

  final List<String> queries;
  final List<WebResult> items;
}

/// An artist the signed-in account follows.
class WebArtist {
  const WebArtist({required this.browseId, required this.name, this.subtitle, this.thumbnailUrl});

  /// The artist's channel (`UC…`); opens with [YtMusicWeb.browseTracks].
  final String browseId;
  final String name;
  final String? subtitle;
  final String? thumbnailUrl;
}

/// An artist's page header: what the side panel's "About the artist" shows.
class WebArtistInfo {
  const WebArtistInfo({required this.name, this.subscribers, this.description, this.thumbnailUrl});

  final String name;

  /// "1.02M subscribers", as the page says it.
  final String? subscribers;
  final String? description;
  final String? thumbnailUrl;
}

/// The signed-in account, as YouTube Music's own menu shows it.
class WebProfile {
  const WebProfile({this.name, this.email, this.avatarUrl});

  final String? name;
  final String? email;
  final String? avatarUrl;
}

/// An album or playlist card on a public page (home, explore, charts).
class WebCard {
  const WebCard({required this.browseId, required this.title, required this.subtitle, this.thumbnailUrl});

  /// `VL…` for playlists, `MPRE…` for albums; both open with [YtMusicWeb.browseTracks].
  final String browseId;
  final String title;
  final String subtitle;
  final String? thumbnailUrl;
}

/// One carousel of a page: songs, or album / playlist cards.
class WebShelf {
  const WebShelf({required this.title, this.tracks = const [], this.cards = const []});

  final String title;
  final List<WebTrack> tracks;
  final List<WebCard> cards;
}

/// One mood or genre tile ("Chill", "Rock"); [params] opens its playlists.
class WebMood {
  const WebMood({required this.title, required this.params, this.color});

  final String title;
  final String params;

  /// The tile's stripe colour as YouTube Music sends it (ARGB).
  final int? color;
}

/// A titled group of [WebMood]s: "Moods & moments", "Genres".
class WebMoodGroup {
  const WebMoodGroup({required this.title, required this.moods});

  final String title;
  final List<WebMood> moods;
}

/// Whether an album or public playlist is in the signed-in library, and the
/// playlist id that saving it goes by (an album's is its `OLAK5uy_…` id).
class WebSaveState {
  const WebSaveState({required this.playlistId, required this.saved});

  final String playlistId;
  final bool saved;
}

/// A song's lyrics from YouTube Music's Lyrics tab (licensed from LyricFind,
/// Musixmatch...). Timed lines when YouTube has them, otherwise plain text.
class WebLyrics {
  const WebLyrics({this.lines = const [], this.plain, required this.source});

  final List<({Duration time, String text})> lines;
  final String? plain;

  /// The licensor, e.g. "LyricFind" (from "Source: LyricFind"), or "".
  final String source;
}

class YtMusicWebError implements Exception {
  const YtMusicWebError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// YouTube Music's own API (InnerTube), spoken with a browser session: the
/// cookies and page values a WebView login leaves behind. Without cookies
/// ([YtMusicWeb.anonymous]) the public pages and search still work.
///
/// Response shapes follow ytmusicapi (github.com/sigma67/ytmusicapi), which
/// every third-party client mirrors: the `WEB_REMIX` client, an `SAPISIDHASH`
/// authorization built from `__Secure-3PAPISID`, and browse ids such as
/// `FEmusic_liked_playlists`, `VLLM` (Liked music) and `FEmusic_history`.
class YtMusicWeb {
  YtMusicWeb({required this.cookies, required this.visitorData, this.authUser = '0', http.Client? client})
    : _http = client ?? http.Client();

  /// Signed out: home, explore, albums, public playlists and search.
  YtMusicWeb.anonymous() : this(cookies: '', visitorData: '');

  bool get signedIn => cookies.isNotEmpty;

  /// Everything a `Cookie:` header carries for music.youtube.com.
  final String cookies;

  /// `VISITOR_DATA` from the page's ytcfg.
  final String visitorData;

  /// `SESSION_INDEX`: which signed-in Google account this session belongs to.
  final String authUser;

  static const _base = 'https://music.youtube.com/youtubei/v1/';
  static const _origin = 'https://music.youtube.com';
  static const _ytWebBase = 'https://www.youtube.com/youtubei/v1/';
  static const _ytWebOrigin = 'https://www.youtube.com';

  static const _ua = 'Mozilla/5.0 (X11; Linux x86_64; rv:88.0) Gecko/20100101 Firefox/88.0';

  static final _jsonOfUtf8 = utf8.decoder.fuse(json.decoder);

  final http.Client _http;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _http.close();
  }

  Map<String, dynamic> get _context => {
    'context': {
      'client': {
        'clientName': 'WEB_REMIX',
        // ytmusicapi stamps the current date in; the web client does the same.
        'clientVersion': '1.${_today()}.01.00',
        'hl': 'en',
        if (visitorData.isNotEmpty) 'visitorData': visitorData,
      },
      'user': const <String, dynamic>{},
    },
  };

  static String _today() {
    final d = DateTime.now().toUtc();
    return '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
  }

  String get _sapisid {
    final m = RegExp(r'(?:^|;\s*)(?:__Secure-3PAPISID|__Secure-1PAPISID|SAPISID)=([^;]+)').firstMatch(cookies);
    final value = m?.group(1);
    if (value == null || value.isEmpty) {
      throw const YtMusicWebError('You\'re not signed in. Sign in with Google and try again.');
    }
    return value;
  }

  String get _authorization => _authorizationFor(_origin);

  String _authorizationFor(String origin) {
    final seconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final hash = sha1.convert(utf8.encode('$seconds $_sapisid $origin')).toString();
    return 'SAPISIDHASH ${seconds}_$hash';
  }

  Map<String, dynamic> get _ytWebContext => {
    'context': {
      'client': {
        'clientName': 'WEB',
        'clientVersion': '2.${_today()}.00.00',
        'hl': 'en',
        if (visitorData.isNotEmpty) 'visitorData': visitorData,
      },
      'user': const <String, dynamic>{},
    },
  };

  /// Sends an InnerTube request to `www.youtube.com` using the desktop `WEB`
  /// client (reusing the signed-in Google session cookies + origin-matched
  /// `SAPISIDHASH`). Required for comments (`next` + `comment/create_comment`),
  /// which YouTube Music's `WEB_REMIX` client often omits.
  Future<Map<String, dynamic>> _sendYoutubeWeb(String endpoint, Map<String, dynamic> body) async {
    return youtubeWeb(endpoint, body);
  }

  /// An InnerTube request to `www.youtube.com` as its `WEB` client: what the Video tab reads plain YouTube with.
  Future<Map<String, dynamic>> youtubeWeb(String endpoint, Map<String, dynamic> body) async {
    final gate = RequestGate.of('www.youtube.com');
    await gate.turn(urgent: true);
    final res = await _http
        .post(
          Uri.parse('$_ytWebBase$endpoint?prettyPrint=false'),
          headers: {
            'content-type': 'application/json',
            'user-agent': _ua,
            'origin': _ytWebOrigin,
            'x-origin': _ytWebOrigin,
            if (signedIn) ...{
              'cookie': cookies,
              'authorization': _authorizationFor(_ytWebOrigin),
              'x-goog-authuser': authUser,
            },
            if (visitorData.isNotEmpty) 'x-goog-visitor-id': visitorData,
            'accept-language': 'en-US,en;q=0.9',
          },
          body: jsonEncode({..._ytWebContext, ...body}),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      if (res.statusCode == 429 || res.statusCode == 503) {
        gate.limited(RequestGate.retryAfter(res.headers['retry-after']));
      }
      debugPrint('YouTube Web $endpoint: HTTP ${res.statusCode}');
      throw YtMusicWebError(switch (res.statusCode) {
        401 || 403 => tr.ytSignInAgain,
        429 || 503 => tr.ytBusy,
        _ => tr.ytNotAnswering,
      });
    }
    gate.ok();
    final bytes = res.bodyBytes;
    final decoded = bytes.length < 32 << 10
        ? _jsonOfUtf8.convert(bytes)
        : await inBackground(() => _jsonOfUtf8.convert(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw YtMusicWebError(tr.ytNotAnswering);
    }
    return decoded;
  }

  /// YouTube Music's Android app: the only client it sends timed lyrics to.
  /// Never with the session's cookies, which belong to the web client.
  static const _android = {
    'context': {
      'client': {'clientName': 'ANDROID_MUSIC', 'clientVersion': '7.21.50', 'androidSdkVersion': 34, 'hl': 'en'},
      'user': <String, dynamic>{},
    },
  };
  static const _androidUa = 'com.google.android.apps.youtube.music/7.21.50 (Linux; U; Android 14) gzip';

  Future<Map<String, dynamic>> _send(String endpoint, Map<String, dynamic> body, {bool android = false}) async {
    final gate = RequestGate.of('music.youtube.com');
    // Playback and account actions stay responsive, but share any server cooldown.
    await gate.turn(urgent: true);
    final res = await _http
        .post(
          Uri.parse('$_base$endpoint?prettyPrint=false'),
          headers: {
            'content-type': 'application/json',
            'user-agent': android ? _androidUa : _ua,
            if (!android) ...{
              'origin': _origin,
              'x-origin': _origin,
              if (signedIn) ...{'cookie': cookies, 'authorization': _authorization, 'x-goog-authuser': authUser},
              if (visitorData.isNotEmpty) 'x-goog-visitor-id': visitorData,
            },
            'accept-language': 'en-US,en;q=0.9',
          },
          body: jsonEncode({...android ? _android : _context, ...body}),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      if (res.statusCode == 429 || res.statusCode == 503) {
        gate.limited(RequestGate.retryAfter(res.headers['retry-after']));
      }
      debugPrint('YouTube Music $endpoint: HTTP ${res.statusCode}');
      throw YtMusicWebError(switch (res.statusCode) {
        401 || 403 => tr.ytSignInAgain,
        429 || 503 => tr.ytBusy,
        _ => tr.ytNotAnswering,
      });
    }
    gate.ok();
    final bytes = res.bodyBytes;
    // Pages run to a megabyte or two of JSON: decoded on the UI thread, that dropped frames.
    // Fused, the bytes are parsed without first building the whole page as one big string.
    final decoded = bytes.length < 32 << 10
        ? _jsonOfUtf8.convert(bytes)
        : await inBackground(() => _jsonOfUtf8.convert(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw YtMusicWebError(tr.ytNotAnswering);
    }
    return decoded;
  }

  /// The account menu: proves the session works and names the account.
  Future<WebProfile> accountMenu() async {
    final res = await _send('account/account_menu', const {});
    final header = _asMap(_deepFind(res, 'activeAccountHeaderRenderer'));
    if (header == null) {
      throw YtMusicWebError(_signedIn(res) ? tr.couldntFinishSignIn : tr.signInDidntFinish);
    }
    return WebProfile(
      name: _text(header['accountName']),
      email: _text(header['email']),
      avatarUrl: _lastThumb(_asMap(header['accountPhoto'])?['thumbnails']),
    );
  }

  /// YouTube's own `logged_in` flag from the response context.
  static bool _signedIn(Map<String, dynamic> response) {
    for (final service in _list(
      _asMap(response['responseContext'])?['serviceTrackingParams'],
    ).whereType<Map<String, dynamic>>()) {
      if (service['service'] != 'GFEEDBACK') continue;
      for (final param in _list(service['params']).whereType<Map<String, dynamic>>()) {
        if (param['key'] == 'logged_in') return param['value'] == '1';
      }
    }
    return false;
  }

  /// Playlists in the user's library. "Liked music" is left out on purpose;
  /// the app shows it as its own collection.
  Future<List<WebPlaylist>> libraryPlaylists({int limit = 200}) async {
    final res = await _send('browse', const {'browseId': 'FEmusic_liked_playlists'});
    final grid = _asMap(_deepFind(res, 'gridRenderer'));
    if (grid == null) return const [];
    return _allPages(grid, grid['items'], limit, (item) {
      final row = _asMap(item['musicTwoRowItemRenderer']);
      final playlist = row == null ? null : _playlistOf(row);
      // Liked music has its own collection; "Episodes for later" (SE) can't hold songs.
      return playlist?.id == 'LM' || playlist?.id == 'SE' ? null : playlist;
    });
  }

  /// Every item of a paged list, read with [read]: the first page's [items],
  /// then one continuation after another until [limit] are read or none are left.
  Future<List<T>> _allPages<T>(
    Map<String, dynamic> renderer,
    Object? items,
    int? limit,
    T? Function(Map<String, dynamic> item) read,
  ) async {
    final out = <T>[];
    void take(Object? items) {
      for (final item in _list(items)) {
        if (_asMap(item) case final m?) {
          if (read(m) case final T value) out.add(value);
        }
      }
    }

    take(items);
    var token = _nextToken(renderer);
    final seen = <String>{};
    while (token != null && (limit == null || out.length < limit) && seen.add(token)) {
      final page = await _send('browse', {'continuation': token});
      final (items, next) = _continuationPage(page);
      if (items.isEmpty) break;
      take(items);
      token = next;
    }
    return out;
  }

  /// Every song of a playlist (playlist ids like `LM` for Liked music).
  Future<List<WebTrack>> playlistTracks(String playlistId, {int limit = 500}) =>
      browseTracks('VL$playlistId', limit: limit);

  /// A playlist with what's needed to edit it (ownership, privacy, row ids).
  Future<WebPlaylistPage> playlistPage(String playlistId, {int limit = 500}) async {
    final res = await _send('browse', {'browseId': 'VL$playlistId'});
    final editable = _asMap(_deepFind(res, 'musicEditablePlaylistDetailHeaderRenderer'));
    final edit = _asMap(_deepFind(editable, 'musicPlaylistEditHeaderRenderer'));
    return WebPlaylistPage(
      tracks: await _tracksOf(res, limit),
      owned: editable != null,
      // ytmusicapi tells collaborators from an author by this panel id.
      collaborative: jsonEncode(_deepFind(res, 'avatarStackViewModel') ?? '').contains('PAplaylist_collaborate'),
      privacy: PlaylistPrivacy.parse(edit?['privacy']),
      description: _text(edit?['description']),
    );
  }

  // Request shapes follow ytmusicapi's create_playlist / edit_playlist /
  // add_playlist_items / remove_playlist_items / delete_playlist / rate_song.

  /// Creates a playlist and returns its id.
  Future<String> createPlaylist(
    String title, {
    String description = '',
    PlaylistPrivacy privacy = PlaylistPrivacy.private,
    List<String> videoIds = const [],
  }) async {
    final res = await _send('playlist/create', {
      'title': title,
      'description': description,
      'privacyStatus': privacy.api,
      if (videoIds.isNotEmpty) 'videoIds': videoIds,
    });
    final id = res['playlistId'];
    if (id is! String) throw YtMusicWebError(tr.ytDidntCreatePlaylist);
    return id;
  }

  Future<Map<String, dynamic>> _edit(String playlistId, List<Map<String, dynamic>> actions) async {
    final res = await _send('browse/edit_playlist', {
      'playlistId': playlistId.startsWith('VL') ? playlistId.substring(2) : playlistId,
      'actions': actions,
    });
    final status = res['status'];
    if (status is String && !status.contains('SUCCEEDED')) {
      debugPrint('YouTube Music edit: $status');
      throw YtMusicWebError(tr.ytDidntTakeChange);
    }
    return res;
  }

  Future<void> renamePlaylist(String playlistId, String title) => _edit(playlistId, [
    {'action': 'ACTION_SET_PLAYLIST_NAME', 'playlistName': title},
  ]);

  Future<void> setPlaylistPrivacy(String playlistId, PlaylistPrivacy privacy) => _edit(playlistId, [
    {'action': 'ACTION_SET_PLAYLIST_PRIVACY', 'playlistPrivacy': privacy.api},
  ]);

  /// Adds songs to the end; ones already in the playlist are skipped. Returns
  /// the rows made, as far as the reply lists them (ytmusicapi reads them the
  /// same way), so they can be removed again without reloading the playlist.
  Future<List<({String videoId, String setVideoId})>> addToPlaylist(String playlistId, List<String> videoIds) async {
    final res = await _edit(playlistId, [
      for (final id in videoIds)
        {'action': 'ACTION_ADD_VIDEO', 'addedVideoId': id, 'dedupeOption': 'DEDUPE_OPTION_SKIP'},
    ]);
    return [
      for (final r in _list(res['playlistEditResults']))
        if (_asMap(_asMap(r)?['playlistEditVideoAddedResultData']) case final d?)
          if ((d['videoId'], d['setVideoId']) case (final String videoId, final String setVideoId))
            (videoId: videoId, setVideoId: setVideoId),
    ];
  }

  /// Removes rows (see [WebTrack.setVideoId]).
  Future<void> removeFromPlaylist(String playlistId, List<({String videoId, String setVideoId})> rows) => _edit(
    playlistId,
    [
      for (final r in rows) {'action': 'ACTION_REMOVE_VIDEO', 'setVideoId': r.setVideoId, 'removedVideoId': r.videoId},
    ],
  );

  /// Moves a row so it sits right before [beforeSetVideoId] (null: to the end).
  Future<void> movePlaylistItem(String playlistId, String setVideoId, String? beforeSetVideoId) => _edit(playlistId, [
    {'action': 'ACTION_MOVE_VIDEO_BEFORE', 'setVideoId': setVideoId, 'movedSetVideoIdSuccessor': ?beforeSetVideoId},
  ]);

  // Collaboration follows ytmusicapi's edit_playlist(collaboration=…) and
  // join_collaborative_playlist. Only unlisted or public playlists take
  // collaborators.

  /// Lets friends add songs and returns the link that invites them (a new
  /// one each time). Anyone holding it can join until [stopCollaboration].
  Future<String> collaborationLink(String playlistId) async {
    final res = await _edit(playlistId, [
      {'action': 'ACTION_CREATE_COLLABORATION_INVITE_LINK'},
    ]);
    final link = res['collaborationInviteLink'];
    if (link is! String || parseInvite(link) == null) {
      throw YtMusicWebError(tr.ytDidntMakeInvite);
    }
    return link;
  }

  /// Closes the playlist to contributions; every collaborator is removed.
  Future<void> stopCollaboration(String playlistId) => _edit(playlistId, [
    {'action': 'ACTION_SET_CLOSED_TO_CONTRIBUTIONS', 'closedToContributions': true},
  ]);

  /// Joins a friend's playlist from an invite (see [parseInvite]); it then
  /// shows up in the library.
  Future<void> joinCollaboration(String playlistId, String token) => _edit(playlistId, [
    {'action': 'ACTION_JOIN_COLLABORATION', 'joinCollaborationToken': token},
  ]);

  /// The playlist and join token of an invite link
  /// (`music.youtube.com/playlist?list=PL…&jct=…`), or null for anything else.
  static ({String playlistId, String token})? parseInvite(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || !(uri.host == 'youtube.com' || uri.host.endsWith('.youtube.com'))) return null;
    final list = uri.queryParameters['list'], token = uri.queryParameters['jct'];
    if (list == null || list.isEmpty || token == null || token.isEmpty) return null;
    return (playlistId: list.startsWith('VL') ? list.substring(2) : list, token: token);
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _send('playlist/delete', {'playlistId': playlistId.startsWith('VL') ? playlistId.substring(2) : playlistId});
  }

  /// Follows (subscribes to) an artist's channel, or stops following it.
  Future<void> setFollowing(String channelId, {required bool following}) async {
    await _send(following ? 'subscription/subscribe' : 'subscription/unsubscribe', {
      'channelIds': [channelId],
    });
  }

  /// Likes a song (it lands in "Liked music"), or clears the rating.
  Future<void> rate(String videoId, {required bool liked}) async {
    await _send(liked ? 'like/like' : 'like/removelike', {
      'target': {'videoId': videoId},
    });
  }

  /// Dislikes a song on YouTube Music, or clears the dislike rating.
  Future<void> rateDislike(String videoId, {required bool disliked}) async {
    await _send(disliked ? 'like/dislike' : 'like/removelike', {
      'target': {'videoId': videoId},
    });
  }

  /// Fetches "About this song" metadata (views, release/publish date, description,
  /// like count, and comment continuation / createCommentParams when available).
  Future<WebSongDetails?> songDetails(String videoId) async {
    final results = await Future.wait<Map<String, dynamic>?>([
      _send('player', {'videoId': videoId}).then<Map<String, dynamic>?>((v) => v, onError: (Object _) => null),
      _sendYoutubeWeb('next', {'videoId': videoId}).then<Map<String, dynamic>?>((v) => v, onError: (Object _) => null),
    ]);
    final player = results[0];
    final next = results[1];
    if (player == null && next == null) return null;

    final vd = player?['videoDetails'] as Map<String, dynamic>?;
    final mf = (player?['microformat'] as Map<String, dynamic>?)?['microformatDataRenderer'] as Map<String, dynamic>?;

    final title = (vd?['title'] as String?) ?? '';
    final author = (vd?['author'] as String?) ?? '';
    final rawViews = vd?['viewCount'] as String?;
    final viewCount = rawViews != null ? _formatCompactNumber(int.tryParse(rawViews)) : null;
    final rawDate = (mf?['publishDate'] as String?) ?? (mf?['uploadDate'] as String?);
    final publishDate = _formatPublishDate(rawDate);
    final description = (vd?['shortDescription'] as String?)?.trim();

    String? commentContinuation;
    String? createCommentParams;
    String? likeCount;

    if (next != null) {
      String? findFirstToken(Object? node) {
        if (node is Map) {
          final cont = node['continuationCommand'];
          if (cont is Map && cont['token'] is String) return cont['token'] as String;
          for (final v in node.values) {
            final t = findFirstToken(v);
            if (t != null) return t;
          }
        } else if (node is List) {
          for (final v in node) {
            final t = findFirstToken(v);
            if (t != null) return t;
          }
        }
        return null;
      }

      // Walk InnerTube WEB `next` response to find comments continuation,
      // createCommentParams, and like count.
      void walk(Object? node) {
        if (node is Map) {
          if (commentContinuation == null &&
              (node['targetId'] == 'comments-section' ||
                  node['panelIdentifier'] == 'engagement-panel-comments-section')) {
            commentContinuation = findFirstToken(node);
          }
          final cont = node['continuationCommand'];
          if (commentContinuation == null && cont is Map && cont['token'] is String) {
            final token = cont['token'] as String;
            if (token.startsWith('Eg0SC')) {
              commentContinuation = token;
            }
          }
          final create = node['createCommentEndpoint'];
          if (create is Map && create['createCommentParams'] is String) {
            createCommentParams ??= create['createCommentParams'] as String;
          }
          final likeBtn = node['segmentedLikeDislikeButtonViewModel'] ?? node['likeButtonViewModel'];
          if (likeBtn is Map && likeCount == null) {
            final str = _findFirstText(likeBtn);
            if (str != null && RegExp(r'\d').hasMatch(str)) likeCount = str;
          }
          for (final v in node.values) {
            walk(v);
          }
        } else if (node is List) {
          for (final v in node) {
            walk(v);
          }
        }
      }

      walk(next);
    }

    return WebSongDetails(
      videoId: videoId,
      title: title,
      author: author,
      viewCount: viewCount,
      publishDate: publishDate,
      description: description != null && description.isNotEmpty ? description : null,
      likeCount: likeCount,
      commentContinuation: commentContinuation,
      createCommentParams: createCommentParams,
    );
  }

  /// Fetches a page of comments for a song using its InnerTube [continuation] token.
  Future<({List<WebSongComment> comments, String? createCommentParams})> songComments(String continuation) async {
    final res = await _sendYoutubeWeb('next', {'continuation': continuation});
    final out = <WebSongComment>[];
    String? createParams;

    void walk(Object? node) {
      if (node is Map) {
        final create = node['createCommentEndpoint'];
        if (create is Map && create['createCommentParams'] is String) {
          createParams ??= create['createCommentParams'] as String;
        }
        // Modern YouTube InnerTube commentEntityPayload
        final entity = node['commentEntityPayload'];
        if (entity is Map) {
          final props = entity['properties'] as Map?;
          final authorMap = entity['author'] as Map?;
          final toolbar = entity['toolbar'] as Map?;
          final content = (props?['content'] as Map?)?['content'] as String?;
          final author = (authorMap?['displayName'] as String?) ?? 'User';
          final avatar = authorMap?['avatarThumbnailUrl'] as String?;
          final published = props?['publishedTime'] as String?;
          final likes = toolbar?['likeCountNotliked'] as String?;
          if (content != null && content.trim().isNotEmpty) {
            out.add(
              WebSongComment(
                author: author,
                avatarUrl: avatar,
                text: content.trim(),
                publishedTime: published,
                likeCount: likes != null && likes.trim().isNotEmpty ? likes.trim() : null,
              ),
            );
          }
          return;
        }
        // Classic commentRenderer fallback
        final cr = node['commentRenderer'];
        if (cr is Map) {
          final author = _runsText(cr['authorText']) ?? 'User';
          final text = _runsText(cr['contentText']);
          final published = _runsText(cr['publishedTimeText']);
          final likes = _runsText(cr['voteCount']);
          final thumbs = (cr['authorThumbnail'] as Map?)?['thumbnails'];
          final avatar = thumbs is List && thumbs.isNotEmpty && thumbs.first is Map
              ? thumbs.first['url'] as String?
              : null;
          if (text != null && text.trim().isNotEmpty) {
            out.add(
              WebSongComment(
                author: author,
                avatarUrl: avatar,
                text: text.trim(),
                publishedTime: published,
                likeCount: likes,
              ),
            );
          }
          return;
        }
        for (final v in node.values) {
          walk(v);
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v);
        }
      }
    }

    walk(res);
    return (comments: out, createCommentParams: createParams);
  }

  /// Posts a new top-level comment to YouTube using the signed-in session.
  Future<void> postComment(String createCommentParams, String text) async {
    await _sendYoutubeWeb('comment/create_comment', {
      'createCommentParams': createCommentParams,
      'commentText': text.trim(),
    });
  }

  static String? _formatPublishDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final dt = DateTime.tryParse(raw.trim());
    if (dt == null) return raw.trim();
    // A live stream that hasn't one gets the epoch ("1 Jan 1970"): no date then, YouTube is younger.
    if (dt.year < 2005) return null;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String? _formatCompactNumber(int? n) {
    if (n == null || n <= 0) return null;
    if (n >= 1000000000) return '${(n / 1000000000).toStringAsFixed(1)}B';
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  static String? _runsText(Object? node) {
    if (node is! Map) return null;
    if (node['simpleText'] is String) return node['simpleText'] as String;
    final runs = node['runs'];
    if (runs is List) {
      final buf = StringBuffer();
      for (final r in runs) {
        if (r is Map && r['text'] is String) buf.write(r['text']);
      }
      final s = buf.toString();
      return s.isEmpty ? null : s;
    }
    return null;
  }

  static String? _findFirstText(Object? node) {
    if (node is Map) {
      if (node['title'] is String && (node['title'] as String).isNotEmpty) return node['title'] as String;
      for (final v in node.values) {
        final hit = _findFirstText(v);
        if (hit != null) return hit;
      }
    } else if (node is List) {
      for (final v in node) {
        final hit = _findFirstText(v);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  /// YouTube Music's "Up next" radio for a song: what the app itself queues
  /// after it (personalised when signed in). `RDAMVM<id>` is the song's radio
  /// playlist; the first entry is the seed song itself.
  Future<List<WebTrack>> radio(String videoId, {bool includeRelated = true}) async {
    final res = await _send('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
      'enablePersistentPlaylistPanel': true,
      'tunerSettingValue': 'AUTOMIX_SETTING_NORMAL',
      'watchEndpointMusicSupportedConfigs': {
        'watchEndpointMusicConfig': {'hasPersistentPlaylistPanel': true, 'musicVideoType': 'MUSIC_VIDEO_TYPE_ATV'},
      },
    });
    final panel = _asMap(_deepFind(res, 'playlistPanelRenderer'));
    final queued = [
      for (final item in _list(panel?['contents']))
        if (_asMap(_deepFind(item, 'playlistPanelVideoRenderer')) case final row?) ?_panelSong(row),
    ];
    if (!includeRelated || queued.any((song) => song.videoId != videoId)) return _withArtists(queued);

    // Some public sessions return an empty "Your Queue" panel. The same
    // response can include the provider's Related page for this exact song.
    for (final node in _deepFindAll(res, 'tabRenderer')) {
      final endpoint = _asMap(_at(node, const ['endpoint', 'browseEndpoint']));
      final id = endpoint?['browseId'];
      if (id is! String || !id.startsWith('MPTR')) continue;
      final shelvesForSong = await shelves(id, params: endpoint?['params'] as String?);
      final seen = {videoId};
      final related = [
        for (final shelf in shelvesForSong)
          for (final song in shelf.tracks)
            if (seen.add(song.videoId)) song,
      ];
      if (related.isNotEmpty) return related;
      break;
    }
    return _withArtists(queued);
  }

  /// The music video of [videoId], or null when it has none: the song is a
  /// video itself, or YouTube Music pairs it with one (the Song / Video
  /// switch; signed-in accounts get those pairs).
  ///
  /// YouTube Music doesn't pair every song: an audio track (`ATV`) may come with no counterpart even though its
  /// official video is right there (signed out, often). Then the videos found by its title are searched for that
  /// video: the same title, an artist of the song, and nearly its length ([matchMusicVideo]). Off with
  /// `RIFLAY_NO_MV_SEARCH`.
  Future<MusicVideo?> musicVideo(String videoId) async {
    final next = await _send('next', {'videoId': videoId, 'isAudioOnly': true});
    final paired = parseMusicVideo(next, videoId);
    if (paired != null || !_searchForVideo) return paired;
    final song = songOf(next, videoId);
    if (song == null || song.title.isEmpty) return null;
    final id = matchMusicVideo(song, await searchVideos('${song.title} ${song.artist}'));
    return id == null ? null : MusicVideo(videoId: id);
  }

  static const _searchForVideo = !bool.fromEnvironment('RIFLAY_NO_MV_SEARCH');

  /// Words that mark a video as another take of a song: a cover, a remix, a live or dance video.
  static final _otherTake = RegExp(
    r'cover|karaoke|remix|live|instrumental|acoustic|nightcore|sped up|slowed|8d|dance|practice|mirror|lyric video|'
    r'歌ってみた|踊ってみた|弾いてみた|叩いてみた|カバー|ライブ',
  );

  /// The song's own row in a `next` response, as an audio track (`ATV`) only: a video is its own music video.
  @visibleForTesting
  static WebTrack? songOf(Map<String, dynamic> next, String videoId) {
    for (final item in _list(_asMap(_deepFind(next, 'playlistPanelRenderer'))?['contents'])) {
      final row = _asMap(_deepFind(item, 'playlistPanelVideoRenderer'));
      if (row?['videoId'] != videoId) continue;
      if (_deepFind(row?['navigationEndpoint'], 'musicVideoType') != 'MUSIC_VIDEO_TYPE_ATV') return null;
      return _panelSong(row!);
    }
    return null;
  }

  /// The official video of [song] among [videos]: the same title (or the same main title, the part before a
  /// " - " or a bracket, so a translation or a typo after it doesn't matter), by one of the song's artists (by name,
  /// or uploaded by the artist's own channel, which also matches 宝鐘マリン to Houshou Marine), within four seconds of
  /// its length so the picture keeps time with the sound (it plays from the same point). Covers, dance videos and
  /// fan edits differ in uploader or length; none of them is taken.
  @visibleForTesting
  static String? matchMusicVideo(WebTrack song, List<WebTrack> videos) {
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    String main(String s) => plain(s.split(RegExp(r' - |[(\[【（]')).first);
    final title = plain(song.title), mainTitle = main(song.title);
    final artists = [
      for (final a in song.artist.split(RegExp(r',|&| x | feat\.? ', caseSensitive: false)))
        if (plain(a).isNotEmpty) plain(a),
    ];
    final length = song.duration;
    for (final v in videos) {
      if (v.videoId == song.videoId) continue;
      final t = plain(v.title);
      if (t != title && (mainTitle.length < 2 || main(v.title) != mainTitle)) continue;
      // Another take of the song under its title: a word the video's title has and the song's doesn't.
      if (_otherTake.allMatches(t).any((m) => !title.contains(m[0]!))) continue;
      final by = plain(v.artist);
      final sameChannel = song.artistId != null && song.artistId == v.artistId;
      if (!sameChannel && !artists.any(by.contains)) continue;
      final d = v.duration;
      if (length == null || d == null || (d - length).abs() > const Duration(seconds: 4)) continue;
      return v.videoId;
    }
    return null;
  }

  /// The header of the artist page [channelId] (`UC…`): name, subscribers, about text and photo; null when the
  /// page has none.
  Future<WebArtistInfo?> artistInfo(String channelId) async =>
      parseArtistInfo(await _send('browse', {'browseId': channelId}));

  @visibleForTesting
  static WebArtistInfo? parseArtistInfo(Map<String, dynamic> page) {
    final header =
        _asMap(_deepFind(page, 'musicImmersiveHeaderRenderer')) ?? _asMap(_deepFind(page, 'musicVisualHeaderRenderer'));
    final name = _text(header?['title'])?.trim();
    if (header == null || name == null || name.isEmpty) return null;
    final subscribers =
        _text(_deepFind(header, 'longSubscriberCountText')) ?? _text(_deepFind(header, 'subscriberCountText'));
    final description = _text(header['description'])?.trim();
    return WebArtistInfo(
      name: name,
      subscribers: subscribers == null || subscribers.isEmpty
          ? null
          : (RegExp(r'[a-zA-Z]').hasMatch(subscribers) ? subscribers : '$subscribers subscribers'),
      description: description == null || description.isEmpty ? null : description,
      thumbnailUrl: _lastThumb(_deepFind(header, 'thumbnails')),
    );
  }

  /// Kinds of rows that are videos (official videos, uploads, official
  /// visualisers), not a song's audio with its cover (`ATV`).
  static const _videoTypes = {'MUSIC_VIDEO_TYPE_OMV', 'MUSIC_VIDEO_TYPE_UGC', 'MUSIC_VIDEO_TYPE_OFFICIAL_SOURCE_MUSIC'};

  /// [musicVideo] from a `next` response.
  @visibleForTesting
  static MusicVideo? parseMusicVideo(Map<String, dynamic> next, String videoId) {
    for (final item in _list(_asMap(_deepFind(next, 'playlistPanelRenderer'))?['contents'])) {
      final wrapper = _asMap(_asMap(item)?['playlistPanelVideoWrapperRenderer']);
      final row = _asMap(_deepFind(wrapper?['primaryRenderer'] ?? item, 'playlistPanelVideoRenderer'));
      if (row?['videoId'] != videoId) continue;
      if (_videoTypes.contains(_deepFind(row?['navigationEndpoint'], 'musicVideoType'))) {
        return MusicVideo(videoId: videoId);
      }
      final counterpart = _asMap(_list(wrapper?['counterpart']).firstOrNull);
      final video = _asMap(_deepFind(counterpart?['counterpartRenderer'], 'playlistPanelVideoRenderer'))?['videoId'];
      if (video is! String) return null;
      Duration ms(Object? v) => Duration(milliseconds: int.tryParse('${v ?? ''}') ?? 0);
      return MusicVideo(
        videoId: video,
        segments: [
          for (final s in _list(_asMap(counterpart?['segmentMap'])?['segment']))
            if (_asMap(s) case final s?)
              VideoSegment(
                songStart: ms(s['primaryVideoStartTimeMilliseconds']),
                videoStart: ms(s['counterpartVideoStartTimeMilliseconds']),
                length: ms(s['durationMilliseconds']),
              ),
        ],
      );
    }
    return null;
  }

  /// A queue row: "Artist • Album • Year" under the title.
  static WebTrack? _panelSong(Map<String, dynamic> row) {
    if (isLive(row)) return null;
    final id = row['videoId'];
    final title = _text(row['title']);
    if (id is! String || title == null) return null;
    final by = _byline(_runs(row['longBylineText'] ?? row['shortBylineText']));
    return WebTrack(
      videoId: id,
      title: title,
      artist: by.names.join(', '),
      artistId: by.id,
      channelId: by.channel,
      duration: _duration(_text(row['lengthText'])),
      artworkUrl: _lastThumb(_at(row, const ['thumbnail', 'thumbnails'])),
    );
  }

  /// The lyrics of [videoId], or null when YouTube Music has none. The watch
  /// page links a Lyrics tab (`MPLY…`); the Android client gets that page with
  /// timed lines, the web client only as text.
  Future<WebLyrics?> lyrics(String videoId) async {
    final next = await _send('next', {'videoId': videoId, 'isAudioOnly': true});
    String? browseId;
    for (final id in _deepFindAll(next, 'browseId')) {
      if (id is String && id.startsWith('MPLY')) {
        browseId = id;
        break;
      }
    }
    if (browseId == null) return null;

    // Timed lines from the Android client; when it's refused (an old client
    // version, a rate limit), the web page's plain text still has the words.
    Map<String, dynamic> timed;
    try {
      timed = await _send('browse', {'browseId': browseId}, android: true);
    } catch (e) {
      debugPrint('Timed lyrics refused, using the plain ones: $e');
      timed = const {};
    }
    final source = _lyricsSource(timed);
    final lines = [
      for (final line in _list(_deepFind(timed, 'timedLyricsData')))
        if (_asMap(line) case final l?)
          if ((l['lyricLine'], _at(l, const ['cueRange', 'startTimeMilliseconds'])) case (
            final String text,
            final String ms,
          ))
            if (int.tryParse(ms) case final start?)
              // "♪" marks the instrumental parts; the page shows nothing there.
              (time: Duration(milliseconds: start), text: text.trim() == '♪' ? '' : text.trim()),
    ];
    if (lines.isNotEmpty) return WebLyrics(lines: lines, source: source ?? '');

    final web = await _send('browse', {'browseId': browseId});
    final shelf = _asMap(_deepFind(web, 'musicDescriptionShelfRenderer'));
    final plain = _text(shelf?['description'])?.trim();
    if (plain == null || plain.isEmpty) return null;
    return WebLyrics(plain: plain, source: _lyricsSource(web) ?? '');
  }

  /// "Source: LyricFind" → "LyricFind".
  static String? _lyricsSource(Map<String, dynamic> page) {
    for (final node in [..._deepFindAll(page, 'footer'), ..._deepFindAll(page, 'sourceMessage')]) {
      final text = node is String ? node : _text(node);
      if (text != null && text.trim().isNotEmpty) return text.replaceFirst(RegExp(r'^\s*Source:\s*'), '').trim();
    }
    return null;
  }

  /// Every song of a playlist (`VL…`) or album (`MPRE…`) page. Album rows carry
  /// neither artist nor artwork; both come from the page header instead.
  Future<List<WebTrack>> browseTracks(String browseId, {int limit = 500}) async {
    // A show opens on its newest episodes, one page (a second page of a long show took two seconds more).
    if (browseId.startsWith('MPSP')) return podcastEpisodes(browseId, limit: 20);
    final res = await _send('browse', {'browseId': browseId});
    // An artist page shows a few top songs; "Show all" opens the full list.
    if (browseId.startsWith('UC')) {
      final all = _at(_deepFind(res, 'musicShelfRenderer'), const [
        'bottomEndpoint', 'browseEndpoint', 'browseId', //
      ]);
      if (all is String) return browseTracks(all, limit: limit);
    }
    return _tracksOf(res, limit);
  }

  /// A podcast show's episodes (`MPSP…`), newest first, read page by page up to [limit]. The show is each
  /// episode's artist.
  Future<List<WebTrack>> podcastEpisodes(String browseId, {int limit = 200}) async {
    final res = await _send('browse', {'browseId': browseId});
    final show = _text(_asMap(_deepFind(res, 'musicResponsiveHeaderRenderer'))?['title']) ?? '';
    final shelf = _asMap(_deepFind(res, 'musicShelfRenderer'));
    if (shelf == null) return const [];
    return _allPages(shelf, shelf['contents'], limit, (item) {
      final row = _asMap(item['musicMultiRowListItemRenderer']);
      return row == null ? null : episodeRowOf(row, show: show);
    });
  }

  /// One page of a show's episodes: its first (newest) page, or the one [continuation] (from the page before)
  /// points at. [next] is null on the oldest page.
  Future<({List<WebTrack> episodes, String? next, String show})> podcastEpisodePage(
    String browseId, {
    String? continuation,
    String show = '',
  }) async {
    List<Object?> items;
    String? next;
    if (continuation == null) {
      final res = await _send('browse', {'browseId': browseId});
      show = _text(_asMap(_deepFind(res, 'musicResponsiveHeaderRenderer'))?['title']) ?? show;
      final shelf = _asMap(_deepFind(res, 'musicShelfRenderer'));
      items = _list(shelf?['contents']);
      next = _nextToken(shelf);
    } else {
      (items, next) = _continuationPage(await _send('browse', {'continuation': continuation}));
    }
    return (
      episodes: [
        for (final item in items)
          if (_asMap(_asMap(item)?['musicMultiRowListItemRenderer']) case final row?) ?episodeRowOf(row, show: show),
      ],
      next: items.isEmpty ? null : next,
      show: show,
    );
  }

  /// One episode on a show's page (a multi-row item: title, date, description and length).
  @visibleForTesting
  static WebTrack? episodeRowOf(Map<String, dynamic> row, {String show = ''}) {
    final videoId = _at(row, const ['onTap', 'watchEndpoint', 'videoId']);
    final title = _text(row['title']);
    if (videoId is! String || title == null) return null;
    return WebTrack(
      videoId: videoId,
      title: title.trim(),
      artist: show,
      duration: spokenDuration(
        _text(_at(row, const ['playbackProgress', 'musicPlaybackProgressRenderer', 'playbackProgressText'])),
      ),
      artworkUrl: _lastThumb(_at(row, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'])),
    );
  }

  /// "2 hr 42 min", "45 min", "1 hr", "30 sec" (an episode's length, perhaps after a "•").
  @visibleForTesting
  static Duration? spokenDuration(String? text) {
    if (text == null) return null;
    var total = Duration.zero;
    var any = false;
    for (final m in RegExp(r'(\d+)\s*(hr|hour|min|sec)', caseSensitive: false).allMatches(text)) {
      final n = int.parse(m.group(1)!);
      any = true;
      total += switch (m.group(2)!.toLowerCase()) {
        'hr' || 'hour' => Duration(hours: n),
        'min' => Duration(minutes: n),
        _ => Duration(seconds: n),
      };
    }
    return any ? total : null;
  }

  /// An artist's song list plus the verified music videos on their channel page.
  Future<({List<WebTrack> songs, List<WebTrack> videos})> browseArtist(String channelId, {int limit = 500}) async {
    final page = await _send('browse', {'browseId': channelId});
    final all = _at(_deepFind(page, 'musicShelfRenderer'), const ['bottomEndpoint', 'browseEndpoint', 'browseId']);
    final videos = artistVideosOf(page);
    final songs = all is String && all != channelId
        ? await browseTracks(all, limit: limit).catchError((Object error) {
            debugPrint('Artist full song list: $error');
            return _tracksOf(page, limit);
          })
        : await _tracksOf(page, limit);
    final videoIds = videos.map((video) => video.videoId).toSet();
    return (songs: songs.where((song) => !videoIds.contains(song.videoId)).toList(), videos: videos);
  }

  @visibleForTesting
  static List<WebTrack> artistVideosOf(Map<String, dynamic> page) {
    final videos = <String, WebTrack>{};
    void add(Object? node, bool twoRow) {
      final row = _asMap(node);
      if (row == null) return;
      final endpoint = row['navigationEndpoint'] ?? _at(row, const ['playButton', 'playNavigationEndpoint']);
      if (!_videoTypes.contains(_deepFind(endpoint, 'musicVideoType'))) return;
      final id = _at(endpoint, const ['watchEndpoint', 'videoId']);
      final video = twoRow ? (id is String ? _twoRowSong(row, id) : null) : _songOf(row);
      if (video != null) videos.putIfAbsent(video.videoId, () => video);
    }

    for (final node in _deepFindAll(page, 'musicTwoRowItemRenderer')) {
      add(node, true);
    }
    for (final node in _deepFindAll(page, 'musicResponsiveListItemRenderer')) {
      add(node, false);
    }
    return videos.values.toList();
  }

  static final _albumYears = <String, int?>{};

  /// The year an album (`MPRE…`) came out, from its page header ("Album • 2019"); null when it can't be told.
  /// Remembered for the run: an album's songs are queued together.
  Future<int?> albumYear(String browseId) async {
    if (_albumYears.containsKey(browseId)) return _albumYears[browseId];
    int? year;
    try {
      year = albumYearOf(await _send('browse', {'browseId': browseId}));
    } catch (e) {
      debugPrint('Album year: $e');
      return null;
    }
    return _albumYears[browseId] = year;
  }

  /// The release year of the album named [album] by [artist]: the best matching search hit, then its page.
  Future<int?> albumYearFor(String album, String artist) async {
    final key = '${album.toLowerCase()}|${artist.toLowerCase()}';
    if (_albumYears.containsKey(key)) return _albumYears[key];
    int? year;
    try {
      final hits = await searchOnly('$album $artist', WebResultKind.album);
      final named = hits.where((h) => h.title.toLowerCase() == album.toLowerCase());
      final hit = named.where((h) => h.subtitle.toLowerCase().contains(artist.toLowerCase())).firstOrNull;
      if (hit?.browseId case final id?) year = await albumYear(id);
    } catch (e) {
      debugPrint('Album year: $e');
      return null;
    }
    return _albumYears[key] = year;
  }

  /// The year in an album page's header subtitle, or null.
  @visibleForTesting
  static int? albumYearOf(Map<String, dynamic> res) {
    final header =
        _asMap(_deepFind(res, 'musicResponsiveHeaderRenderer')) ?? _asMap(_deepFind(res, 'musicDetailHeaderRenderer'));
    final subtitle = _text(header?['subtitle']);
    final m = subtitle == null ? null : RegExp(r'\b(19|20)\d{2}\b').firstMatch(subtitle);
    return m == null ? null : int.parse(m.group(0)!);
  }

  /// Artists the account follows (YouTube Music's library "Subscriptions").
  Future<List<WebArtist>> followedArtists({int? limit}) async {
    final res = await _send('browse', const {'browseId': 'FEmusic_library_corpus_artists'});
    final shelf = _asMap(_deepFind(res, 'musicShelfRenderer'));
    if (shelf == null) return const [];
    return _allPages(shelf, shelf['contents'], limit, (item) {
      final row = _asMap(item['musicResponsiveListItemRenderer']);
      return row == null ? null : artistOf(row);
    });
  }

  /// One row of the subscriptions list: name, channel id, "N subscribers".
  @visibleForTesting
  static WebArtist? artistOf(Map<String, dynamic> row) {
    final browseId = _at(row, const ['navigationEndpoint', 'browseEndpoint', 'browseId']);
    final name = _firstRunText(_list(row['flexColumns']).firstOrNull);
    if (browseId is! String || !browseId.startsWith('UC') || name == null) return null;
    final columns = _list(row['flexColumns']);
    return WebArtist(
      browseId: browseId,
      name: name,
      subtitle: columns.length > 1
          ? _text(_at(columns[1], const ['musicResponsiveListItemFlexColumnRenderer', 'text']))
          : null,
      thumbnailUrl: _lastThumb(_at(row, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'])),
    );
  }

  Future<List<WebTrack>> _tracksOf(Map<String, dynamic> res, int limit) async {
    final shelf = _asMap(_deepFind(res, 'musicPlaylistShelfRenderer')) ?? _asMap(_deepFind(res, 'musicShelfRenderer'));
    if (shelf == null) return const [];
    final header = _asMap(_deepFind(res, 'musicResponsiveHeaderRenderer'));
    final headerArtist = _text(header?['straplineTextOne']) ?? '';
    final headerArt = _lastThumb(_at(header, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']));
    return _withArtists(
      await _allPages(shelf, shelf['contents'] ?? shelf['items'], limit, (item) {
        final row = _asMap(item['musicResponsiveListItemRenderer']);
        final track = row == null ? null : _songOf(row);
        if (track == null) return null;
        return WebTrack(
          videoId: track.videoId,
          title: track.title,
          artist: track.artist.isEmpty ? headerArtist : track.artist,
          duration: track.duration,
          artworkUrl: track.artworkUrl ?? headerArt,
          setVideoId: _at(row, const ['playlistItemData', 'playlistSetVideoId']) as String?,
          artistId: track.artistId,
          channelId: track.channelId,
        );
      }),
    );
  }

  /// The carousels of a browse page: `FEmusic_home` (personal when signed in),
  /// `FEmusic_explore`, `FEmusic_charts`, `FEmusic_new_releases`, or a mood's
  /// page (`FEmusic_moods_and_genres_category` with its [params]). Only songs,
  /// albums and playlists are kept; mood tiles and artist carousels are left
  /// out (moods have [moodsAndGenres]).
  Future<List<WebShelf>> shelves(String browseId, {String? params}) async {
    final res = await _send('browse', {'browseId': browseId, 'params': ?params});
    final out = <WebShelf>[];
    for (final node in _deepFindAll(res, 'musicCarouselShelfRenderer')) {
      final shelf = _asMap(node);
      final title = _text(_at(shelf, const ['header', 'musicCarouselShelfBasicHeaderRenderer', 'title']));
      if (shelf == null || title == null) continue;
      final tracks = <WebTrack>[];
      final cards = <WebCard>[];
      for (final item in _list(shelf['contents'])) {
        final row = _asMap(_asMap(item)?['musicResponsiveListItemRenderer']);
        final two = _asMap(_asMap(item)?['musicTwoRowItemRenderer']);
        if (row != null) {
          final t = _songOf(row);
          if (t != null) tracks.add(t);
        } else if (two != null) {
          final watch = _at(two, const ['navigationEndpoint', 'watchEndpoint', 'videoId']);
          if (watch is String) {
            final t = _twoRowSong(two, watch);
            if (t != null) tracks.add(t);
          } else {
            final card = _cardOf(two);
            if (card != null) cards.add(card);
          }
        }
      }
      if (tracks.isNotEmpty || cards.isNotEmpty) {
        out.add(WebShelf(title: title, tracks: await _withArtists(tracks), cards: cards));
      }
    }
    return out;
  }

  /// Moods and genres, as `FEmusic_moods_and_genres` groups them.
  Future<List<WebMoodGroup>> moodsAndGenres() async =>
      moodsOf(await _send('browse', const {'browseId': 'FEmusic_moods_and_genres'}));

  @visibleForTesting
  static List<WebMoodGroup> moodsOf(Map<String, dynamic> res) {
    final out = <WebMoodGroup>[];
    for (final node in _deepFindAll(res, 'gridRenderer')) {
      final grid = _asMap(node);
      final moods = <WebMood>[];
      for (final item in _list(grid?['items'])) {
        final b = _asMap(_asMap(item)?['musicNavigationButtonRenderer']);
        final title = _text(b?['buttonText']);
        final endpoint = _asMap(_at(b, const ['clickCommand', 'browseEndpoint']));
        final params = endpoint?['params'];
        if (title == null || endpoint?['browseId'] != 'FEmusic_moods_and_genres_category' || params is! String) {
          continue;
        }
        final color = _at(b, const ['solid', 'leftStripeColor']);
        moods.add(WebMood(title: title, params: params, color: color is int ? color : null));
      }
      if (moods.isEmpty) continue;
      final title = _text(_at(grid, const ['header', 'gridHeaderRenderer', 'title']));
      out.add(WebMoodGroup(title: title ?? tr.moodsAndGenres, moods: moods));
    }
    return out;
  }

  /// A mood's page: its playlists, in shelves.
  Future<List<WebShelf>> moodShelves(String params) => shelves('FEmusic_moods_and_genres_category', params: params);

  // Follows ytmusicapi's rate_playlist: `like/like` or `like/removelike` with
  // `target: {playlistId}`; an album goes by its audioPlaylistId.

  /// Whether the album or public playlist at [browseId] is saved, or null when
  /// it can't be (the account's own playlists, artist pages).
  Future<WebSaveState?> saveState(String browseId) async =>
      saveStateOf(await _send('browse', {'browseId': browseId}), browseId);

  @visibleForTesting
  static WebSaveState? saveStateOf(Map<String, dynamic> res, String browseId) {
    if (_deepFind(res, 'musicEditablePlaylistDetailHeaderRenderer') != null) return null;
    final header = _asMap(_deepFind(res, 'musicResponsiveHeaderRenderer'));
    if (header == null) return null;
    // The bookmark button is the one with the BOOKMARK icons.
    final toggle = _list(header['buttons'])
        .map((b) => _asMap(_asMap(b)?['toggleButtonRenderer']))
        .whereType<Map<String, dynamic>>()
        .where((t) => '${_at(t, const ['defaultIcon', 'iconType'])}'.startsWith('BOOKMARK'))
        .firstOrNull;
    String? id;
    for (final key in const ['defaultServiceEndpoint', 'toggledServiceEndpoint']) {
      final target = _at(toggle, [key, 'likeEndpoint', 'target', 'playlistId']);
      if (target is String && target.isNotEmpty) id = target;
    }
    id ??= browseId.startsWith('VL')
        ? browseId.substring(2)
        : _deepFindAll(header, 'playlistId').whereType<String>().where((p) => p.startsWith('OLAK5uy_')).firstOrNull;
    if (id == null) return null;
    return WebSaveState(playlistId: id, saved: toggle?['isToggled'] == true);
  }

  /// Saves an album or playlist to the library, or removes it.
  Future<void> saveToLibrary(String playlistId, {required bool saved}) async {
    await _send(saved ? 'like/like' : 'like/removelike', {
      'target': {'playlistId': playlistId},
    });
  }

  static const _cpnAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  /// A random 16-character client playback nonce, as the web player makes.
  @visibleForTesting
  static String newCpn([math.Random? random]) {
    final r = random ?? math.Random.secure();
    return String.fromCharCodes([for (var i = 0; i < 16; i++) _cpnAlphabet.codeUnitAt(r.nextInt(64))]);
  }

  /// Adds [videoId] to the account's YouTube Music history, like ytmusicapi's
  /// add_history_item: the signed-in `player` reply names a stats URL, and
  /// fetching it with `ver=2`, `c=WEB_REMIX` and a random `cpn` counts a play.
  Future<void> reportPlay(String videoId) async {
    final player = await _send('player', {'videoId': videoId});
    final base = _at(player, const ['playbackTracking', 'videostatsPlaybackUrl', 'baseUrl']);
    if (base is! String || !base.startsWith('https://')) throw const YtMusicWebError('No play report address.');
    final url = Uri.parse(base)
        .replace(queryParameters: {...Uri.parse(base).queryParameters, 'ver': '2', 'c': 'WEB_REMIX', 'cpn': newCpn()});
    final res = await _http
        .get(
          url,
          headers: {
            'user-agent': _ua,
            'origin': _origin,
            'x-origin': _origin,
            'cookie': cookies,
            'authorization': _authorization,
            'x-goog-authuser': authUser,
            if (visitorData.isNotEmpty) 'x-goog-visitor-id': visitorData,
          },
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode >= 400) throw YtMusicWebError('Play report: HTTP ${res.statusCode}');
  }

  /// Everything matching [query]: the top result and a few songs, artists,
  /// albums and playlists (YouTube Music's "All" tab).
  Future<WebSearch> search(String query) async {
    final res = await _send('search', {'query': query});
    WebResult? top;
    final card = _asMap(_deepFind(res, 'musicCardShelfRenderer'));
    if (card != null) top = _topResultOf(card);
    final songs = <WebTrack>[], artists = <WebResult>[], albums = <WebResult>[], playlists = <WebResult>[];
    // Rows sit in shelves or item sections depending on the layout YouTube
    // serves; take every result row wherever it is, once.
    final seen = <String>{};
    // Songs listed under an artist's top result leave the artist out ("Song • 2:13").
    final underArtist = {
      if (top?.kind == WebResultKind.artist)
        for (final node in _deepFindAll(card, 'musicResponsiveListItemRenderer'))
          if (_asMap(node) case final row?) ?_songOf(row)?.videoId,
    };
    for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer')) {
      final hit = _asMap(node) == null ? null : resultOf(_asMap(node)!);
      if (hit == null || !seen.add(hit.browseId ?? hit.track!.videoId)) continue;
      switch (hit.kind) {
        case WebResultKind.song:
          final t = hit.track!;
          songs.add(
            t.artist.isEmpty && underArtist.contains(t.videoId)
                ? WebTrack(
                    videoId: t.videoId,
                    title: t.title,
                    artist: top!.title,
                    duration: t.duration,
                    artworkUrl: t.artworkUrl,
                    artistId: top.browseId,
                    popularityCount: t.popularityCount,
                  )
                : t,
          );
        case WebResultKind.artist:
          artists.add(hit);
        case WebResultKind.album:
          albums.add(hit);
        case WebResultKind.playlist:
          playlists.add(hit);
      }
    }
    return WebSearch(
      top: await _withArtist(top),
      songs: _sortByPopularity(await _withArtists(songs)),
      artists: artists,
      albums: albums,
      playlists: playlists,
    );
  }

  /// Search params per filter chip, as ytmusicapi builds them.
  static const _filterParams = {
    WebResultKind.song: 'EgWKAQIIAWoKEAoQCRADEAQQBQ%3D%3D',
    WebResultKind.artist: 'EgWKAQIgAWoKEAoQCRADEAQQBQ%3D%3D',
    WebResultKind.album: 'EgWKAQIYAWoKEAoQCRADEAQQBQ%3D%3D',
    WebResultKind.playlist: 'EgWKAQIoAWoKEAoQCRADEAQQBQ%3D%3D',
  };

  /// Only artists, albums or playlists matching [query] (one filter chip).
  Future<List<WebResult>> searchOnly(String query, WebResultKind kind) async {
    final res = await _send('search', {'query': query, 'params': _filterParams[kind]});
    return [
      for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?)
          if (resultOf(row) case final hit? when hit.kind == kind) hit,
    ];
  }

  /// What the search box offers while typing.
  Future<WebSuggestions> suggestions(String input) async {
    final res = await _send('music/get_search_suggestions', {'input': input});
    final queries = <String>[];
    for (final node in _deepFindAll(res, 'searchSuggestionRenderer')) {
      final q =
          _at(node, const ['navigationEndpoint', 'searchEndpoint', 'query']) ?? _text(_asMap(node)?['suggestion']);
      if (q is String && q.isNotEmpty) queries.add(q);
    }
    final items = [
      for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?) ?resultOf(row),
    ];
    // A video here comes as "Video • 36M views", without who uploaded it.
    return WebSuggestions(queries: queries, items: [for (final i in items) (await _withArtist(i))!]);
  }

  /// One result row of any kind. Songs and videos play; the rest open.
  @visibleForTesting
  static WebResult? resultOf(Map<String, dynamic> row) {
    final thumb = _lastThumb(_at(row, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']));
    final endpoint = _asMap(_at(row, const ['navigationEndpoint', 'browseEndpoint']));
    if (endpoint != null) {
      final kind = _kindOf(endpoint);
      final browseId = endpoint['browseId'];
      final title = _firstRunText(_list(row['flexColumns']).firstOrNull);
      if (kind == null || browseId is! String || title == null) return null;
      final columns = _list(row['flexColumns']);
      return WebResult(
        kind: kind,
        title: title,
        subtitle: columns.length > 1
            ? _text(_at(columns[1], const ['musicResponsiveListItemFlexColumnRenderer', 'text'])) ?? ''
            : '',
        thumbnailUrl: thumb,
        browseId: browseId,
      );
    }
    final song = _songOf(row);
    if (song == null) return null;
    final columns = _list(row['flexColumns']);
    return WebResult(
      kind: WebResultKind.song,
      title: song.title,
      subtitle: columns.length > 1
          ? _text(_at(columns[1], const ['musicResponsiveListItemFlexColumnRenderer', 'text'])) ?? song.artist
          : song.artist,
      thumbnailUrl: thumb,
      track: song,
    );
  }

  static WebResultKind? _kindOf(Map<String, dynamic> browseEndpoint) => switch (_at(browseEndpoint, const [
    'browseEndpointContextSupportedConfigs',
    'browseEndpointContextMusicConfig',
    'pageType',
  ])) {
    'MUSIC_PAGE_TYPE_ARTIST' => WebResultKind.artist,
    'MUSIC_PAGE_TYPE_ALBUM' => WebResultKind.album,
    'MUSIC_PAGE_TYPE_PLAYLIST' => WebResultKind.playlist,
    _ => null,
  };

  /// The big "Top result" card.
  static WebResult? _topResultOf(Map<String, dynamic> card) {
    final title = _text(card['title']);
    final run = _asMap(_list(_asMap(card['title'])?['runs']).firstOrNull);
    if (title == null || run == null) return null;
    final thumb = _lastThumb(_at(card, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']));
    final subtitle = _text(card['subtitle']) ?? '';
    final browse = _asMap(_at(run, const ['navigationEndpoint', 'browseEndpoint']));
    if (browse != null) {
      final kind = _kindOf(browse);
      final id = browse['browseId'];
      if (kind == null || id is! String) return null;
      return WebResult(kind: kind, title: title, subtitle: subtitle, thumbnailUrl: thumb, browseId: id);
    }
    final videoId = _at(run, const ['navigationEndpoint', 'watchEndpoint', 'videoId']);
    if (videoId is! String) return null;
    final by = _byline(_runs(card['subtitle']));
    return WebResult(
      kind: WebResultKind.song,
      title: title,
      subtitle: subtitle,
      thumbnailUrl: thumb,
      track: WebTrack(
        videoId: videoId,
        title: title,
        artist: by.names.join(', '),
        artworkUrl: thumb,
        artistId: by.id,
        channelId: by.channel,
      ),
    );
  }

  /// Songs matching [query], using YouTube Music's own "Songs" filter.
  Future<List<WebTrack>> searchSongs(String query) => _searchRows(query, 'EgWKAQIIAWoKEAoQCRADEAQQBQ%3D%3D');

  /// Music videos matching [query] ("Videos" filter): official videos and
  /// uploads of songs that aren't in the Songs catalogue.
  Future<List<WebTrack>> searchVideos(String query) => _searchRows(query, _videoParams);

  // Filter chips, as ytmusicapi builds them: "EgWKAQ" + the filter + the rest of its options.
  static const _videoParams = 'EgWKAQIQAWoKEAoQCRADEAQQBQ%3D%3D';
  static const _podcastParams = 'EgWKAQJQAWoKEAoQCRADEAQQBQ%3D%3D';
  static const _episodeParams = 'EgWKAQJIAWoKEAoQCRADEAQQBQ%3D%3D';

  /// One page of videos matching [query], and the token of the next ([continuation] from the previous page).
  Future<({List<WebTrack> tracks, String? next})> searchVideoPage(String query, {String? continuation}) async {
    final List<Object?> rows;
    final String? next;
    if (continuation == null) {
      final res = await _send('search', {'query': query, 'params': _videoParams});
      final shelf = _asMap(_deepFind(res, 'musicShelfRenderer'));
      rows = _list(shelf?['contents']);
      next = _nextToken(shelf);
    } else {
      final res = await _send('search', {'continuation': continuation});
      (rows, next) = _continuationPage(res);
    }
    final tracks = [
      for (final node in _deepFindAll(rows, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?) ?_songOf(row),
    ];
    return (tracks: _sortByPopularity(await _withArtists(tracks)), next: next);
  }

  /// Podcast shows matching [query]. Each opens as the playlist of its episodes.
  Future<List<WebResult>> searchPodcasts(String query) async {
    final res = await _send('search', {'query': query, 'params': _podcastParams});
    return [
      for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?) ?podcastOf(row),
    ];
  }

  /// Podcast episodes matching [query]: they play like songs, the show standing for the artist.
  Future<List<WebTrack>> searchEpisodes(String query) async {
    final res = await _send('search', {'query': query, 'params': _episodeParams});
    return [
      for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?) ?episodeOf(row),
    ];
  }

  /// A show row (`MPSP…`): it opens as a list of its episodes ([podcastEpisodes]).
  @visibleForTesting
  static WebResult? podcastOf(Map<String, dynamic> row) {
    final browse = _asMap(_at(row, const ['navigationEndpoint', 'browseEndpoint']));
    final id = browse?['browseId'];
    final columns = _list(row['flexColumns']);
    final title = _firstRunText(columns.firstOrNull);
    if (id is! String || !id.startsWith('MPSP') || title == null) return null;
    final author = columns.length > 1
        ? _text(_at(columns[1], const ['musicResponsiveListItemFlexColumnRenderer', 'text'])) ?? ''
        : '';
    return WebResult(
      kind: WebResultKind.playlist,
      title: title,
      subtitle: author,
      thumbnailUrl: _lastThumb(_at(row, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'])),
      browseId: id,
    );
  }

  /// An episode row ("Title" / "Nov 11 • Show"): its video on the play button, the show as who made it.
  @visibleForTesting
  static WebTrack? episodeOf(Map<String, dynamic> row) {
    if (isLive(row)) return null;
    final videoId =
        _at(row, const [
          'overlay',
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'playNavigationEndpoint',
          'watchEndpoint',
          'videoId',
        ]) ??
        _at(row, const ['playButton', 'playNavigationEndpoint', 'watchEndpoint', 'videoId']) ??
        _at(row, const ['navigationEndpoint', 'watchEndpoint', 'videoId']);
    final columns = _list(row['flexColumns']);
    final title = _firstRunText(columns.firstOrNull);
    if (videoId is! String || title == null) return null;
    final runs = columns.length > 1
        ? _list(_at(columns[1], const ['musicResponsiveListItemFlexColumnRenderer', 'text', 'runs']))
              .whereType<Map<String, dynamic>>()
              .toList()
        : const <Map<String, dynamic>>[];
    // The show is the linked run; the date before it is not a name.
    final show = runs.lastWhere((r) => r['navigationEndpoint'] != null, orElse: () => const {})['text'];
    return WebTrack(
      videoId: videoId,
      title: title.trim(),
      artist: show is String ? show.trim() : '',
      duration: _flexDuration(row),
      artworkUrl: _lastThumb(_at(row, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'])),
    );
  }

  Future<List<WebTrack>> _searchRows(String query, String params) async {
    // The params values are the filter chips, as ytmusicapi sends them.
    final res = await _send('search', {'query': query, 'params': params});
    final tracks = await _withArtists([
      for (final node in _deepFindAll(res, 'musicResponsiveListItemRenderer'))
        if (_asMap(node) case final row?) ?_songOf(row),
    ]);
    return _sortByPopularity(tracks);
  }

  /// Sorts search results by popularity (likes / plays / views) descending by default,
  /// preserving YouTube Music's relevance order as tie-breaker.
  static List<WebTrack> _sortByPopularity(List<WebTrack> tracks) {
    if (tracks.length < 2) return tracks;
    final indexed = tracks.indexed.toList();
    indexed.sort((a, b) {
      final pa = a.$2.popularityCount ?? -1;
      final pb = b.$2.popularityCount ?? -1;
      if (pa != pb) return pb.compareTo(pa);
      return a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  static WebTrack? _twoRowSong(Map<String, dynamic> data, String videoId) {
    if (isLive(data)) return null;
    final title = _text(data['title']);
    if (title == null) return null;
    final by = _byline(_runs(data['subtitle']));
    return WebTrack(
      videoId: videoId,
      title: title,
      artist: by.names.join(', '),
      artistId: by.id,
      channelId: by.channel,
      artworkUrl: _lastThumb(
        _at(data, const ['thumbnailRenderer', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']),
      ),
    );
  }

  static WebCard? _cardOf(Map<String, dynamic> data) {
    final endpoint = _asMap(_at(data, const ['navigationEndpoint', 'browseEndpoint']));
    final browseId = endpoint?['browseId'];
    final pageType = _at(endpoint, const [
      'browseEndpointContextSupportedConfigs',
      'browseEndpointContextMusicConfig',
      'pageType',
    ]);
    final title = _text(data['title']);
    if (browseId is! String || title == null) return null;
    if (pageType != 'MUSIC_PAGE_TYPE_ALBUM' && pageType != 'MUSIC_PAGE_TYPE_PLAYLIST') return null;
    return WebCard(
      browseId: browseId,
      title: title,
      subtitle: _text(data['subtitle']) ?? '',
      // The usual place, else any list of thumbnails under the card's picture (some shelves wrap it differently).
      thumbnailUrl: _lastThumb(
        _at(data, const ['thumbnailRenderer', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']) ??
            _deepFind(data['thumbnailRenderer'], 'thumbnails'),
      ),
    );
  }

  /// The account's play history, newest first. The page groups it into shelves
  /// ("Today", "Yesterday", ...); the shelves are read in that order.
  Future<List<WebTrack>> history({int limit = 30}) async {
    final res = await _send('browse', const {'browseId': 'FEmusic_history'});
    final sections = _list(_asMap(_deepFind(res, 'sectionListRenderer'))?['contents']);
    final out = <WebTrack>[];
    for (final section in sections) {
      final shelf = _asMap(_asMap(section)?['musicShelfRenderer']);
      if (shelf == null) continue;
      for (final item in _list(shelf['contents'])) {
        final row = _asMap(_asMap(item)?['musicResponsiveListItemRenderer']);
        final track = row == null ? null : _songOf(row);
        if (track != null) out.add(track);
        if (out.length >= limit) return _withArtists(out);
      }
    }
    return _withArtists(out);
  }

  // Some rows have no artist at all: videos in the search suggestions, fans'
  // uploads in playlists. They're named after the channel that uploaded them
  // (not the song's real artist, but a name), never "Unknown artist".

  static final _uploaders = <String, Future<String?>>{};

  /// The channel that uploaded [videoId], from YouTube's oEmbed: one small
  /// request, remembered. "Artist - Topic" channels give the artist's name.
  Future<String?> uploaderOf(String videoId) => _uploaders[videoId] ??= () async {
    try {
      final res = await _http
          .get(
            Uri.https('www.youtube.com', '/oembed', {
              'format': 'json',
              'url': 'https://www.youtube.com/watch?v=$videoId',
            }),
          )
          .timeout(const Duration(seconds: 5));
      final name = res.statusCode == 200 ? (jsonDecode(res.body) as Map)['author_name'] : null;
      if (name is! String || name.trim().isEmpty) return null;
      return name.trim().replaceFirst(RegExp(r' - Topic$'), '');
    } catch (e) {
      _uploaders.remove(videoId); // offline: ask again next time
      return null;
    }
  }();

  /// [tracks] with every missing artist filled in by [uploaderOf], a few at a
  /// time (a playlist of fans' uploads can miss hundreds).
  Future<List<WebTrack>> _withArtists(List<WebTrack> tracks) async {
    final missing = {
      for (final t in tracks)
        if (t.artist.isEmpty) t.videoId,
    }.toList();
    if (missing.isEmpty) return tracks;
    final names = <String, String>{};
    for (var i = 0; i < missing.length; i += 8) {
      final chunk = missing.skip(i).take(8).toList();
      final found = await Future.wait(chunk.map(uploaderOf));
      for (var j = 0; j < chunk.length; j++) {
        if (found[j] case final name?) names[chunk[j]] = name;
      }
    }
    return [for (final t in tracks) t.artist.isEmpty && names[t.videoId] != null ? t.withArtist(names[t.videoId]!) : t];
  }

  /// [r] with its song's artist filled in, when it's a song without one.
  Future<WebResult?> _withArtist(WebResult? r) async {
    final t = r?.track;
    if (r == null || t == null || t.artist.isNotEmpty) return r;
    final name = await uploaderOf(t.videoId);
    if (name == null) return r;
    return WebResult(
      kind: r.kind,
      title: r.title,
      subtitle: r.subtitle,
      thumbnailUrl: r.thumbnailUrl,
      browseId: r.browseId,
      track: t.withArtist(name),
    );
  }

  /// One song row. Playlists, albums and history order their columns
  /// differently, so title and artist come from the navigation endpoints (the
  /// way ytmusicapi does it) instead of fixed column numbers.
  static WebTrack? _songOf(Map<String, dynamic> data) {
    if (isLive(data)) return null;
    var videoId = _at(data, const ['playButton', 'playNavigationEndpoint', 'watchEndpoint', 'videoId']);
    videoId ??= _at(data, const ['navigationEndpoint', 'watchEndpoint', 'videoId']);

    String? title;
    var by = (names: const <String>[], id: null as String?, channel: null as String?);
    for (final (i, column) in _list(data['flexColumns']).indexed) {
      final runs = _list(_at(column, const ['musicResponsiveListItemFlexColumnRenderer', 'text', 'runs']))
          .whereType<Map<String, dynamic>>()
          .toList();
      if (runs.isEmpty) continue;
      final first = runs.first;
      if (title == null && _asMap(first['navigationEndpoint'])?['watchEndpoint'] != null) {
        title = first['text'] as String?;
        videoId ??= _at(first, const ['navigationEndpoint', 'watchEndpoint', 'videoId']);
        continue;
      }
      // The first column is the title even when it links nowhere.
      if (i > 0 && by.names.isEmpty) by = _byline(runs);
    }
    title ??= _firstRunText(_list(data['flexColumns']).firstOrNull);
    if (title == null || videoId is! String) return null;
    return WebTrack(
      videoId: videoId,
      title: title.trim(),
      artist: by.names.join(', '),
      duration:
          _duration(
            _text(_at(data, const ['fixedColumns', 0, 'musicResponsiveListItemFixedColumnRenderer', 'text'])),
          ) ??
          _flexDuration(data),
      artworkUrl: _lastThumb(_at(data, const ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'])),
      artistId: by.id,
      channelId: by.channel,
      popularityCount: _flexPopularity(data),
    );
  }

  /// A live stream (a 24/7 radio, a premiere on air): YouTube offers it only as a video stream with no end,
  /// which Riflay can't play as a song, so it isn't listed. YouTube Music marks it with a live badge or icon,
  /// or counts people "watching" instead of views.
  @visibleForTesting
  static bool isLive(Object? item) {
    var live = false;
    void visit(Object? node) {
      if (live) return;
      if (node is Map) {
        if (node.containsKey('liveBadgeRenderer') || node['iconType'] == 'LIVE') {
          live = true;
          return;
        }
        final text = node['text'];
        if (text is String && RegExp(r'^[\d.,]+\s?[KMB]?\s+watching$', caseSensitive: false).hasMatch(text.trim())) {
          live = true;
          return;
        }
        node.values.forEach(visit);
      } else if (node is List) {
        node.forEach(visit);
      }
    }

    visit(item);
    return live;
  }

  /// Search rows put the length in a subtitle run ("Artist • Album • 3:45").
  static Duration? _flexDuration(Map<String, dynamic> data) {
    for (final column in _list(data['flexColumns'])) {
      for (final run in _list(_at(column, const ['musicResponsiveListItemFlexColumnRenderer', 'text', 'runs']))) {
        final text = _asMap(run)?['text'];
        if (text is String && RegExp(r'^\d+(:\d\d){1,2}$').hasMatch(text.trim())) return _duration(text.trim());
      }
    }
    return null;
  }

  static final _popularityRe = RegExp(r'^([\d.,]+)\s*([KMB])?\s+(?:likes?|plays?|views?)$', caseSensitive: false);

  /// Extracts a numeric popularity count from search subtitle runs such as
  /// "38M plays", "4.1M views", or "1.6K likes".
  static int? _flexPopularity(Map<String, dynamic> data) {
    for (final column in _list(data['flexColumns'])) {
      for (final run in _list(_at(column, const ['musicResponsiveListItemFlexColumnRenderer', 'text', 'runs']))) {
        final text = _asMap(run)?['text'];
        if (text is! String) continue;
        final m = _popularityRe.firstMatch(text.trim());
        if (m == null) continue;
        final rawNum = double.tryParse(m.group(1)!.replaceAll(',', ''));
        if (rawNum == null) continue;
        final mult = switch (m.group(2)?.toUpperCase()) {
          'B' => 1000000000,
          'M' => 1000000,
          'K' => 1000,
          _ => 1,
        };
        return (rawNum * mult).round();
      }
    }
    return null;
  }

  /// The word a subtitle starts with to say what the row is.
  static const _kinds = {
    'Song', 'Video', 'Episode', 'Podcast', 'Single', 'EP', 'Album', 'Playlist', 'Artist', 'Profile', 'Station', //
  };

  /// "38M plays", "4.1M views", "1.6K likes", "11.7K subscribers"; "2019"; "3:45".
  static final _notAName = RegExp(
    r'^([\d.,]+\s?[KMB]?\s+(views?|plays?|likes?|subscribers?|watching)|\d{4}|\d+(:\d\d){1,2})$',
    caseSensitive: false,
  );

  /// Who made a song, from one subtitle line ("Song • A & B • Album • 3:45").
  /// The "•" separate fields and the artists are the first field with names
  /// in it: linked artists, the channel that uploaded a video, and names
  /// YouTube Music left unlinked. The kind of row, the album, counts, the
  /// year and the length are not names. [id] is the first artist with a page
  /// of songs (an uploader's channel has none in YouTube Music).
  static ({List<String> names, String? id, String? channel}) _byline(List<Map<String, dynamic>> runs) {
    final names = <String>[];
    String? id, channel;
    var field = 0;
    for (final run in runs) {
      final text = run['text'];
      if (text is! String) continue;
      final name = text.trim();
      if (name == '•') {
        if (names.isNotEmpty) break;
        field++;
        continue;
      }
      final link = _asMap(run['navigationEndpoint']);
      if (link == null) {
        if (name.isEmpty || RegExp(r'^[·&,]$').hasMatch(name) || _notAName.hasMatch(name)) continue;
        if (field == 0 && _kinds.contains(name)) continue;
        names.add(name);
        continue;
      }
      final browse = _asMap(link['browseEndpoint']);
      final browseId = browse?['browseId'];
      final page = _at(browse, const [
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]);
      if (browseId is! String || browseId.startsWith('MPRE') || (page is String && page.contains('ALBUM'))) continue;
      names.add(name);
      if (page == 'MUSIC_PAGE_TYPE_ARTIST' || page == 'MUSIC_PAGE_TYPE_UNKNOWN') id ??= browseId;
      // An uploader's own channel (a cover, a fan upload): no artist page, but a channel page on YouTube.
      if (page == 'MUSIC_PAGE_TYPE_USER_CHANNEL') channel ??= browseId;
    }
    return (names: names, id: id, channel: id == null ? channel : null);
  }

  static List<Map<String, dynamic>> _runs(Object? text) =>
      _list(_asMap(text)?['runs']).whereType<Map<String, dynamic>>().toList();

  /// One playlist card from the library grid.
  static WebPlaylist? _playlistOf(Map<String, dynamic> data) {
    final browseId = _at(data, const ['title', 'runs', 0, 'navigationEndpoint', 'browseEndpoint', 'browseId']);
    final title = _text(data['title']);
    if (browseId is! String || title == null || browseId.isEmpty) return null;
    final count = int.tryParse(RegExp(r'\d+').firstMatch(_text(data['subtitle']) ?? '')?.group(0) ?? '') ?? 0;
    return WebPlaylist(
      id: browseId.startsWith('VL') ? browseId.substring(2) : browseId,
      title: title,
      count: count,
      // The usual place, else any list of thumbnails under the card's picture (some shelves wrap it differently).
      thumbnailUrl: _lastThumb(
        _at(data, const ['thumbnailRenderer', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']) ??
            _deepFind(data['thumbnailRenderer'], 'thumbnails'),
      ),
    );
  }

  /// The token for the next page, if there is one. Newer replies hang it on a
  /// trailing continuation item, older ones on a `continuations` list.
  static String? _nextToken(Object? renderer) {
    final map = _asMap(renderer);
    final legacy = _at(map, const ['continuations', 0, 'nextContinuationData', 'continuation']);
    if (legacy is String && legacy.isNotEmpty) return legacy;
    final token = _at(_asMap(_list(map?['contents'] ?? map?['items']).lastOrNull), const [
      'continuationItemRenderer',
      'continuationEndpoint',
      'continuationCommand',
      'token',
    ]);
    return token is String && token.isNotEmpty ? token : null;
  }

  /// Items and next token from a continuation reply, in either of the two shapes YouTube
  /// Music uses: `continuationContents` or appended actions.
  static (List<Object?>, String?) _continuationPage(Map<String, dynamic> response) {
    final contents = _asMap(response['continuationContents']);
    if (contents != null && contents.isNotEmpty) {
      final sub = contents.values.first;
      final items = _at(sub, const ['items']) ?? _at(sub, const ['contents']);
      if (items is List) return (items, _nextToken(sub));
    }
    final items = _list(
      _at(response, const ['onResponseReceivedActions', 0, 'appendContinuationItemsAction', 'continuationItems']),
    );
    return (items, _nextToken({'items': items}));
  }

  static Duration? _duration(String? text) {
    final parts = text?.split(':').map(int.tryParse).toList();
    if (parts == null || parts.length < 2 || parts.length > 3 || parts.any((p) => p == null)) return null;
    return parts.length == 2
        ? Duration(minutes: parts[0]!, seconds: parts[1]!)
        : Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!);
  }

  static String? _text(Object? node) {
    final map = _asMap(node);
    if (map == null) return null;
    final simple = map['simpleText'];
    if (simple is String) return simple;
    final runs = _list(map['runs']);
    if (runs.isEmpty) return null;
    return runs.whereType<Map<String, dynamic>>().map((run) => run['text']).whereType<String>().join();
  }

  static String? _firstRunText(Object? column) {
    final runs = _list(_at(column, const ['musicResponsiveListItemFlexColumnRenderer', 'text', 'runs']));
    final first = _asMap(runs.firstOrNull);
    return first?['text'] as String?;
  }

  static String? _lastThumb(Object? list) {
    if (list is! List) return null;
    String? url;
    for (final item in list) {
      final value = _asMap(item)?['url'];
      if (value is String) url = value;
    }
    // Song rows only list 60/120px sizes; googleusercontent serves any size on request.
    return url?.split('?').first.replaceFirst(RegExp(r'=w\d+-h\d+'), '=w544-h544');
  }

  static Object? _at(Object? node, List<Object> path) {
    var current = node;
    for (final key in path) {
      if (current is Map) {
        current = current[key];
      } else if (current is List && key is int && key >= 0 && key < current.length) {
        current = current[key];
      } else {
        return null;
      }
      if (current == null) return null;
    }
    return current;
  }

  /// First value stored under [key] anywhere in the tree.
  static Object? _deepFind(Object? node, String key) {
    if (node is Map) {
      if (node.containsKey(key)) return node[key];
      for (final value in node.values) {
        final hit = _deepFind(value, key);
        if (hit != null) return hit;
      }
    } else if (node is List) {
      for (final value in node) {
        final hit = _deepFind(value, key);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  /// Every value stored under [key], in document order, not descending into hits.
  static List<Object?> _deepFindAll(Object? node, String key, [List<Object?>? out]) {
    out ??= [];
    if (node is Map) {
      for (final entry in node.entries) {
        if (entry.key == key) {
          out.add(entry.value);
        } else {
          _deepFindAll(entry.value, key, out);
        }
      }
    } else if (node is List) {
      for (final value in node) {
        _deepFindAll(value, key, out);
      }
    }
    return out;
  }

  static Map<String, dynamic>? _asMap(Object? node) => node is Map<String, dynamic> ? node : null;

  static List<Object?> _list(Object? node) => node is List ? node : const [];
}

/// "About this song" metadata returned by [YtMusicWeb.songDetails].
class WebSongDetails {
  const WebSongDetails({
    required this.videoId,
    required this.title,
    required this.author,
    this.viewCount,
    this.publishDate,
    this.description,
    this.likeCount,
    this.commentContinuation,
    this.createCommentParams,
  });

  final String videoId;
  final String title;
  final String author;
  final String? viewCount;
  final String? publishDate;
  final String? description;
  final String? likeCount;
  final String? commentContinuation;
  final String? createCommentParams;
}

/// One YouTube Music comment parsed by [YtMusicWeb.songComments].
class WebSongComment {
  const WebSongComment({required this.author, required this.text, this.avatarUrl, this.publishedTime, this.likeCount});

  final String author;
  final String text;
  final String? avatarUrl;
  final String? publishedTime;
  final String? likeCount;
}
