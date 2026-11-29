import 'package:audio_service/audio_service.dart';

import '../../models/track.dart';
import '../language.dart' show tr;

/// What the car's browser can list. Riflay's is [_ControllerLibrary]; tests use a fake.
abstract class BrowseLibrary {
  List<Collection> get playlists;
  List<Track> get recent;

  /// Liked music; empty when YouTube Music is not signed in.
  Future<List<Track>> liked();

  /// Local library tracks; empty by default so existing test fakes stay compatible.
  List<Track> get library => const [];

  /// Local albums grouped by name.
  List<Collection> get albums => const [];

  /// Local artists grouped by name.
  List<Collection> get artists => const [];

  /// Searches library / remote tracks for Android Auto voice search (`playFromSearch` / `search`).
  Future<List<Track>> searchTracks(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return recent.isNotEmpty ? recent : library;
    final pool = <String, Track>{
      for (final t in [...recent, ...library]) t.id: t,
      for (final p in playlists)
        for (final t in p.tracks) t.id: t,
    };
    return [
      for (final t in pool.values)
        if (t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            (t.album?.toLowerCase().contains(q) ?? false))
          t,
    ];
  }
}

/// A song picked in the car: the list it was in and where, so playing it queues the whole list.
typedef BrowsePick = ({List<Track> tracks, int index, String from});

/// The folders Android Auto (and any other MediaBrowser client) shows under Riflay: Playlists, Albums, Artists,
/// Liked music, Recently played, and All songs, plus voice search resolution.
class BrowseTree {
  BrowseTree(this._lib);

  final BrowseLibrary _lib;

  static const playlistsId = 'playlists';
  static const albumsId = 'albums';
  static const artistsId = 'artists';
  static const songsId = 'songs';
  static const likedId = 'liked';

  /// audio_service's own id for the "last played" entry that cars ask for on start.
  static const recentId = AudioService.recentRootId;
  static const _playlistPrefix = 'playlist:';
  static const _albumPrefix = 'album:';
  static const _artistPrefix = 'artist:';
  static const _searchPrefix = 'search:';
  static const _sep = '\u001f';

  /// Cars show a few screens at most and drivers don't scroll; also keeps one reply well under Binder's 1 MB limit.
  static const maxItems = 100;

  Future<List<MediaItem>> children(String parentId) async {
    switch (parentId) {
      case AudioService.browsableRootId:
        return [
          _folder(playlistsId, tr.playlists),
          if (_lib.albums.isNotEmpty) _folder(albumsId, tr.albums),
          if (_lib.artists.isNotEmpty) _folder(artistsId, tr.artists),
          _folder(likedId, tr.likedMusic),
          _folder(recentId, tr.recentlyPlayed),
          if (_lib.library.isNotEmpty) _folder(songsId, tr.songs),
        ];
      case playlistsId:
        return [
          for (final p in _lib.playlists.take(maxItems))
            _folder('$_playlistPrefix${p.id}', p.title, subtitle: p.subtitle),
        ];
      case albumsId:
        return [
          for (final a in _lib.albums.take(maxItems)) _folder('$_albumPrefix${a.id}', a.title, subtitle: a.subtitle),
        ];
      case artistsId:
        return [
          for (final a in _lib.artists.take(maxItems)) _folder('$_artistPrefix${a.id}', a.title, subtitle: a.subtitle),
        ];
    }
    final tracks = await _tracks(parentId);
    return [for (final t in (tracks ?? const <Track>[]).take(maxItems)) _song(parentId, t)];
  }

  /// Android Auto search results for [query].
  Future<List<MediaItem>> search(String query) async {
    final hits = await _lib.searchTracks(query);
    final listId = '$_searchPrefix${query.trim()}';
    return [for (final t in hits.take(maxItems)) _song(listId, t)];
  }

  /// Resolves a voice search query (e.g. "Play Kyapi") into a playable queue.
  Future<BrowsePick?> resolveSearch(String query) async {
    final hits = await _lib.searchTracks(query);
    if (hits.isEmpty) return null;
    final label = query.trim().isEmpty ? tr.recentlyPlayed : query.trim();
    return (tracks: hits.take(maxItems).toList(), index: 0, from: label);
  }

  /// The list a song id from [children] or [search] was in, with the song's place in it; null when it is gone.
  Future<BrowsePick?> resolve(String mediaId) async {
    final cut = mediaId.indexOf(_sep);
    if (cut < 0) return null;
    final listId = mediaId.substring(0, cut), trackId = mediaId.substring(cut + 1);
    final tracks = await _tracks(listId);
    final i = tracks?.indexWhere((t) => t.id == trackId) ?? -1;
    if (tracks == null || i < 0) return null;
    return (tracks: tracks, index: i, from: _title(listId));
  }

  Future<List<Track>?> _tracks(String listId) async {
    if (listId == likedId) return _lib.liked();
    if (listId == recentId) return _lib.recent;
    if (listId == songsId) return _lib.library;
    if (listId.startsWith(_searchPrefix)) {
      return _lib.searchTracks(listId.substring(_searchPrefix.length));
    }
    if (listId.startsWith(_playlistPrefix)) {
      final id = listId.substring(_playlistPrefix.length);
      return _lib.playlists.where((p) => p.id == id).firstOrNull?.tracks;
    }
    if (listId.startsWith(_albumPrefix)) {
      final id = listId.substring(_albumPrefix.length);
      return _lib.albums.where((a) => a.id == id).firstOrNull?.tracks;
    }
    if (listId.startsWith(_artistPrefix)) {
      final id = listId.substring(_artistPrefix.length);
      return _lib.artists.where((a) => a.id == id).firstOrNull?.tracks;
    }
    return null;
  }

  String _title(String listId) {
    if (listId == likedId) return tr.likedMusic;
    if (listId == recentId) return tr.recentlyPlayed;
    if (listId == songsId) return tr.songs;
    if (listId.startsWith(_searchPrefix)) return listId.substring(_searchPrefix.length);
    if (listId.startsWith(_albumPrefix)) {
      return _lib.albums.where((a) => '$_albumPrefix${a.id}' == listId).firstOrNull?.title ?? tr.albums;
    }
    if (listId.startsWith(_artistPrefix)) {
      return _lib.artists.where((a) => '$_artistPrefix${a.id}' == listId).firstOrNull?.title ?? tr.artists;
    }
    return _lib.playlists.where((p) => '$_playlistPrefix${p.id}' == listId).firstOrNull?.title ?? tr.playlists;
  }

  static MediaItem _folder(String id, String title, {String? subtitle}) =>
      MediaItem(id: id, title: title, album: subtitle, playable: false);

  static MediaItem _song(String listId, Track t) => MediaItem(
    id: '$listId$_sep${t.id}',
    title: t.title,
    artist: t.artist,
    album: t.album,
    duration: t.duration,
    artUri: t.streams && t.artworkUrl != null ? Uri.tryParse(t.artworkUrl!) : null,
  );
}
