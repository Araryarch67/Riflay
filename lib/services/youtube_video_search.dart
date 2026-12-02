import 'package:youtube_explode_dart/youtube_explode_dart.dart' show Video, VideoSearchList, YoutubeExplode;

import '../models/track.dart';

/// One page of videos from YouTube Music, and the token of the next one.
typedef MusicVideoPage = Future<({List<Track> tracks, String? next})> Function(String query, String? continuation);

/// Video search: YouTube Music's Videos first (one quick request a page), plain YouTube when that fails. Any
/// video can be played like a song. Holds the paging state of the latest [search]; use one instance per search box.
class YoutubeVideoSearch {
  YoutubeVideoSearch({YoutubeExplode? client, this.music})
    : _yt = client ?? YoutubeExplode(),
      _ownsClient = client == null;

  final YoutubeExplode _yt;
  final bool _ownsClient;

  /// YouTube Music's video pages; null searches plain YouTube only.
  final MusicVideoPage? music;
  VideoSearchList? _page;
  final _seen = <String>{};
  int _generation = 0;

  /// While the results come from YouTube Music: the query and its next page's token.
  String? _musicQuery;
  String? _musicNext;

  /// Shorts are at most this long.
  static const shortsMaxLength = Duration(seconds: 60);

  static final _shortsTag = RegExp(r'#\s?(shorts?|ytshorts?|youtubeshorts?)\b', caseSensitive: false);

  /// Whether [v] is a Short. youtube_explode's search results carry no real signal (no URL, badge or true
  /// thumbnail: its thumbnails are built from the id, and a "SHORTS" length label comes out as no length), so a
  /// Short is a result of at most [shortsMaxLength] that tags itself #shorts in its title or description. Other
  /// short results, real short songs, are kept.
  static bool isShort(Video v) {
    final d = v.duration;
    if (d == null || d > shortsMaxLength) return false;
    return _shortsTag.hasMatch(v.title) || _shortsTag.hasMatch(v.description);
  }

  /// Pages skipped over while looking for something playable, so a page of only Shorts or live streams isn't the end.
  static const _maxEmptyPages = 3;

  /// Whether [more] may have something.
  bool get hasMore => _musicQuery != null ? _musicNext != null : _page != null;

  /// First page of results for [query]; resets paging.
  Future<List<Track>> search(String query) async {
    final generation = ++_generation;
    _seen.clear();
    _page = null;
    _musicQuery = _musicNext = null;
    if (music case final music?) {
      try {
        final page = await music(query, null);
        if (generation != _generation) return const [];
        if (page.tracks.isNotEmpty) {
          _musicQuery = query;
          _musicNext = page.next;
          return [
            for (final t in page.tracks)
              if (_seen.add(t.videoId ?? t.id)) t,
          ];
        }
      } catch (_) {
        // Plain YouTube below.
      }
      if (generation != _generation) return const [];
    }
    final first = await _yt.search.search(query);
    if (generation != _generation) return const [];
    return _take(first);
  }

  /// The next page, or empty when there are no more (or a newer [search] began meanwhile).
  Future<List<Track>> more() async {
    final generation = _generation;
    if (_musicQuery case final query?) {
      final token = _musicNext;
      if (token == null) return const [];
      for (var i = 0; i < _maxEmptyPages; i++) {
        final page = await music!(query, token);
        if (generation != _generation) return const [];
        _musicNext = page.next;
        final fresh = [
          for (final t in page.tracks)
            if (_seen.add(t.videoId ?? t.id)) t,
        ];
        if (fresh.isNotEmpty || _musicNext == null) return fresh;
      }
      return const [];
    }
    var page = _page;
    for (var i = 0; i < _maxEmptyPages && page != null; i++) {
      final next = await page.nextPage();
      if (generation != _generation) return const [];
      if (next == null) {
        _page = null;
        return const [];
      }
      final tracks = _take(next);
      if (tracks.isNotEmpty) return tracks;
      page = next;
    }
    return const [];
  }

  List<Track> _take(VideoSearchList page) {
    _page = page;
    return [
      for (final t in toTracks(page))
        if (_seen.add(t.videoId!)) t,
    ];
  }

  /// What YouTube suggests while typing [query].
  Future<List<String>> suggestions(String query) async {
    try {
      return await _yt.search.getQuerySuggestions(query);
    } catch (_) {
      return const [];
    }
  }

  void dispose() {
    _generation++;
    if (_ownsClient) _yt.close();
  }

  /// Search hits as songs: live streams, Shorts ([isShort]) and anything without a length are dropped,
  /// sorted by likes/views descending by default.
  static List<Track> toTracks(Iterable<Video> videos) {
    final eligible = [
      for (final v in videos)
        if (!v.isLive && v.duration != null && v.duration! > Duration.zero && !isShort(v)) v,
    ];
    eligible.sort((a, b) {
      final pa = a.engagement.likeCount ?? a.engagement.viewCount;
      final pb = b.engagement.likeCount ?? b.engagement.viewCount;
      return pb.compareTo(pa);
    });
    return [
      for (final v in eligible)
        Track.youtube(
          videoId: v.id.value,
          title: v.title,
          artist: v.author,
          duration: v.duration,
          artworkUrl: 'https://i.ytimg.com/vi/${v.id.value}/hqdefault.jpg',
        ),
    ];
  }
}
