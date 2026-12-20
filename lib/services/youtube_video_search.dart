import 'package:youtube_explode_dart/youtube_explode_dart.dart' show Video, VideoSearchList, YoutubeExplode;

import '../models/track.dart';

/// One page of videos from YouTube Music, and the token of the next one.
typedef MusicVideoPage = Future<({List<Track> tracks, String? next})> Function(String query, String? continuation);

/// Video search: YouTube Music's Videos first (one quick request a page), plain YouTube when that fails. Any
/// video can be played like a song. Holds the paging state of the latest [search]; use one instance per search box.
class YoutubeVideoSearch {
  YoutubeVideoSearch({YoutubeExplode? client, this.music, this.keepOrder = false})
    : _yt = client ?? YoutubeExplode(),
      _ownsClient = client == null;

  final YoutubeExplode _yt;
  final bool _ownsClient;

  /// YouTube Music's video pages; null searches plain YouTube only.
  final MusicVideoPage? music;

  /// Plain YouTube's results in YouTube's own order, not by likes ([toTracks]).
  final bool keepOrder;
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
      for (final t in toTracks(page, sort: !keepOrder))
        if (_seen.add(t.videoId!)) t,
    ];
  }

  /// The videos in a `WEB` client answer (`search`, `next`'s related videos, `browse` feeds, or their next pages),
  /// in YouTube's order and each once, and the first next-page token. Live streams and Shorts (no length, or
  /// tagged #shorts) are left out.
  /// What a WEB `next` answer says about a video's page: its channel (and whether the account follows it), whether it
  /// is live, and the token that starts its live chat.
  static WatchInfo parseWatchInfo(Map<String, dynamic> j) {
    final owner = _first(j, 'videoOwnerRenderer');
    final subscribe = _first(j, 'subscribeButtonRenderer');
    return (
      channelId: (subscribe?['channelId'] ?? _first(owner, 'browseEndpoint')?['browseId']) as String?,
      channel: (((owner?['title'] as Map?)?['runs'] as List?)?.firstOrNull as Map?)?['text'] as String?,
      subscribers: (owner?['subscriberCountText'] as Map?)?['simpleText'] as String?,
      subscribed: subscribe?['subscribed'] == true,
      live: _first(j, 'videoViewCountRenderer')?['isLive'] == true,
      chat: _first(_first(j, 'liveChatRenderer'), 'reloadContinuationData')?['continuation'] as String?,
    );
  }

  /// A channel's page (a WEB `browse` of its Videos tab, or a next page of it): its name, picture, banner and
  /// subscribers, whether the account subscribes, and its videos (newest first) with the token for more. Its own
  /// videos all get its name ([channel] on a next page, which doesn't repeat it): their cards' first line there
  /// is the views, not the channel.
  static ChannelPage parseChannel(Map<String, dynamic> j, {String? channel}) {
    final meta = _first(j, 'channelMetadataRenderer');
    final name = meta?['title'] as String? ?? channel ?? '';
    final page = parseWebVideos(j);
    String? url(Object? sources) => switch (sources) {
      final List l when l.isNotEmpty => (l.last as Map)['url'] as String?,
      _ => null,
    };
    // The newer header lists "@handle · 474K subscribers · 1.2K videos" as parts; the older one has a field.
    String? subscribers = (_first(j, 'subscriberCountText')?['simpleText']) as String?;
    final parts = (_first(_first(j, 'pageHeaderViewModel'), 'contentMetadataViewModel')?['metadataRows'] as List?)
        ?.expand((r) => (r as Map)['metadataParts'] as List? ?? const [])
        .map((p) => ((p as Map)['text'] as Map?)?['content'] as String?)
        .nonNulls
        .toList();
    final counts = parts?.where((p) => !p.startsWith('@')).toList() ?? const [];
    subscribers ??= counts.firstOrNull;
    return (
      name: name,
      handle: parts?.where((p) => p.startsWith('@')).firstOrNull,
      videoCount: counts.length > 1 ? counts[1] : null,
      avatar: url((meta?['avatar'] as Map?)?['thumbnails']),
      banner: url(_first(_first(j, 'imageBannerViewModel'), 'image')?['sources']),
      subscribers: subscribers,
      subscribed: _first(j, 'subscribeButtonRenderer')?['subscribed'] == true,
      videos: [for (final t in page.tracks) t.copyWith(artist: name)],
      next: page.next,
    );
  }

  /// A `live_chat/get_live_chat` answer: its new messages (paid ones too, their amount first), the token for the
  /// next ones, how long YouTube asks to wait before asking (one to ten seconds), and [send]: what posting a message
  /// needs, there only for a signed-in account that may write in this chat.
  static LiveChatPage parseLiveChat(Map<String, dynamic> j) {
    final chat = (j['continuationContents'] as Map?)?['liveChatContinuation'] as Map?;
    String runs(Object? message) => [
      for (final r in ((message as Map?)?['runs'] as List?) ?? const [])
        if (r is Map)
          r['text'] as String? ??
              switch (r['emoji']) {
                // A channel's own emoji is a picture: its :shortcut: stands for it.
                {'isCustomEmoji': true, 'shortcuts': [final String s, ...]} => s,
                {'emojiId': final String id} => id,
                _ => '',
              },
    ].join();
    final messages = <ChatMessage>[];
    for (final a in (chat?['actions'] as List?) ?? const []) {
      final item = ((a as Map)['addChatItemAction'] as Map?)?['item'] as Map?;
      final m = (item?['liveChatTextMessageRenderer'] ?? item?['liveChatPaidMessageRenderer']) as Map?;
      if (m == null || m['id'] is! String) continue;
      final paid = (m['purchaseAmountText'] as Map?)?['simpleText'] as String?;
      messages.add((
        id: m['id'] as String,
        author: (m['authorName'] as Map?)?['simpleText'] as String? ?? '',
        text: runs(m['message']),
        paid: paid,
        photo: ((((m['authorPhoto'] as Map?)?['thumbnails'] as List?)?.firstOrNull as Map?)?['url'] as String?),
      ));
    }
    // invalidation-, timed- or reloadContinuationData: each holds the token and the wait.
    final data = ((chat?['continuations'] as List?)?.firstOrNull as Map?)?.values.firstOrNull as Map?;
    final ms = int.tryParse('${data?['timeoutMs']}') ?? 5000;
    return (
      messages: messages,
      next: data?['continuation'] as String?,
      send: _first(chat?['actionPanel'], 'sendLiveChatMessageEndpoint')?['params'] as String?,
      wait: Duration(milliseconds: ms.clamp(1000, 10000)),
    );
  }

  /// Videos YouTube marked for a channel's members only, as lists of videos came in: their cards carry a badge.
  // shortcut: kept in memory by id, not on the Track; a members-only video saved in the library shows no badge.
  static final membersOnly = <String>{};

  /// What YouTube writes under a video in its lists ("20K views · 3 days ago"), by id, as they came in.
  // shortcut: in memory, as [membersOnly]; a video saved in the library shows none.
  static final facts = <String, String>{};

  /// Whether a video's renderer carries YouTube's members-only badge (BADGE_STYLE_TYPE_MEMBERS_ONLY, or the
  /// newer view models' MEMBERS_ONLY style), wherever in it.
  static bool _membersBadge(Object? n) => switch (n) {
    final String s => s.contains('MEMBERS_ONLY'),
    final Map m => m.values.any(_membersBadge),
    final List l => l.any(_membersBadge),
    _ => false,
  };

  static ({List<Track> tracks, String? next}) parseWebVideos(Map<String, dynamic> j) {
    final tracks = <Track>[];
    final seen = <String>{};
    String? next;
    String text(Object? t) => t is Map
        ? (t['simpleText'] as String? ??
              t['content'] as String? ??
              [for (final r in (t['runs'] as List? ?? const [])) (r as Map)['text']].join())
        : '';
    void add(Track? t, Map renderer, List<String> about) {
      if (t == null || !seen.add(t.videoId!)) return;
      tracks.add(t);
      if (_membersBadge(renderer)) membersOnly.add(t.videoId!);
      if (about.where((s) => s.isNotEmpty) case final f when f.isNotEmpty) facts[t.videoId!] = f.join(' · ');
    }

    void walk(Object? n) {
      if (n is List) {
        for (final e in n) {
          walk(e);
        }
      } else if (n is Map) {
        if (n['videoRenderer'] case final Map v) {
          final live =
              _first(v, 'thumbnailOverlayTimeStatusRenderer')?['style'] == 'LIVE' ||
              _first(v, 'metadataBadgeRenderer')?['style'] == 'BADGE_STYLE_TYPE_LIVE_NOW';
          final owner = _first(v['ownerText'], 'browseEndpoint')?['browseId'] as String?;
          add(_webTrack(v['videoId'], text(v['title']), text(v['ownerText']), text(v['lengthText']), live: live, channelId: owner), v, [
            text(v['shortViewCountText'] ?? v['viewCountText']),
            text(v['publishedTimeText']),
          ]);
          return;
        }
        if (n['lockupViewModel'] case final Map v when v['contentType'] == 'LOCKUP_CONTENT_TYPE_VIDEO') {
          final meta = (v['metadata'] as Map?)?['lockupMetadataViewModel'] as Map?;
          final rows = ((meta?['metadata'] as Map?)?['contentMetadataViewModel'] as Map?)?['metadataRows'] as List?;
          final channel = (((rows?.firstOrNull as Map?)?['metadataParts'] as List?)?.firstOrNull as Map?)?['text'];
          final badge = _first(v['contentImage'], 'thumbnailBadgeViewModel');
          final clock = badge?['text'] as String? ?? '';
          // Its last row is the views and when ("20K views", "3 days ago"); above it, in a feed, the channel.
          final about = [
            for (final p in ((rows?.lastOrNull as Map?)?['metadataParts'] as List?) ?? const [])
              text((p as Map)['text']),
          ];
          final owner = _first(meta, 'browseEndpoint')?['browseId'] as String?;
          add(
            _webTrack(v['contentId'], text(meta?['title']), text(channel), clock, live: clock == 'LIVE', channelId: owner),
            v,
            about,
          );
          return;
        }
        if (n['continuationCommand'] case {'token': final String token}) next ??= token;
        n.values.forEach(walk);
      }
    }

    walk(j);
    return (tracks: tracks, next: next);
  }

  static Map? _first(Object? n, String key) {
    if (n is Map) {
      if (n[key] case final Map m) return m;
      for (final v in n.values) {
        if (_first(v, key) case final m?) return m;
      }
    } else if (n is List) {
      for (final v in n) {
        if (_first(v, key) case final m?) return m;
      }
    }
    return null;
  }

  /// A [live] stream is kept, with no length; anything else without one (a premiere yet to come) is left out.
  static Track? _webTrack(Object? id, String title, String channel, String clock, {bool live = false, String? channelId}) {
    final length = _clock(clock);
    if (id is! String || length == null && !live) return null;
    if (length != null && length <= shortsMaxLength && _shortsTag.hasMatch(title)) return null;
    return Track.youtube(
      videoId: id,
      title: title,
      artist: channel,
      duration: length,
      artworkUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      channelId: channelId != null && channelId.startsWith('UC') ? channelId : null,
    );
  }

  /// "1:58:25" or "3:33" as a length; null for anything else (a live stream has none).
  static Duration? _clock(String s) {
    final parts = s.split(':').map(int.tryParse).toList();
    if (parts.length < 2 || parts.length > 3 || parts.contains(null)) return null;
    final secs = parts.fold(0, (sum, p) => sum * 60 + p!);
    return secs > 0 ? Duration(seconds: secs) : null;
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
  /// sorted by likes/views descending unless [sort] is off.
  static List<Track> toTracks(Iterable<Video> videos, {bool sort = true}) {
    final eligible = [
      for (final v in videos)
        if (!v.isLive && v.duration != null && v.duration! > Duration.zero && !isShort(v)) v,
    ];
    if (sort) {
      eligible.sort((a, b) {
        final pa = a.engagement.likeCount ?? a.engagement.viewCount;
        final pb = b.engagement.likeCount ?? b.engagement.viewCount;
        return pb.compareTo(pa);
      });
    }
    return [
      for (final v in eligible)
        Track.youtube(
          videoId: v.id.value,
          title: v.title,
          artist: v.author,
          duration: v.duration,
          artworkUrl: 'https://i.ytimg.com/vi/${v.id.value}/hqdefault.jpg',
          channelId: v.channelId.value,
        ),
    ];
  }
}

/// One live chat message ([YoutubeVideoSearch.parseLiveChat]); [paid] is a Super Chat's amount.
/// [photo]: the writer's picture (the smallest YouTube sends), for the round avatar beside each message.
typedef ChatMessage = ({String id, String author, String text, String? paid, String? photo});

/// See [YoutubeVideoSearch.parseLiveChat].
typedef LiveChatPage = ({List<ChatMessage> messages, String? next, Duration wait, String? send});

/// See [YoutubeVideoSearch.parseChannel].
typedef ChannelPage = ({
  String name,
  String? avatar,
  String? banner,
  String? subscribers,
  String? handle,
  String? videoCount,
  bool subscribed,
  List<Track> videos,
  String? next,
});

/// See [YoutubeVideoSearch.parseWatchInfo].
typedef WatchInfo = ({
  String? channelId,
  String? channel,
  String? subscribers,
  bool subscribed,
  bool live,
  String? chat,
});
