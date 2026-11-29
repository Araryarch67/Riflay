import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/media_session/browse_tree.dart';

class _FakeBrowseLibrary extends BrowseLibrary {
  _FakeBrowseLibrary({this.library = const [], this.albums = const [], this.artists = const []});

  @override
  List<Collection> get playlists => const [];
  @override
  List<Track> get recent => const [];
  @override
  final List<Track> library;
  @override
  final List<Collection> albums;
  @override
  final List<Collection> artists;

  @override
  Future<List<Track>> liked() async => const [];
}

void main() {
  test('BrowseTree exposes albums, artists, songs, and resolves voice search', () async {
    final t1 = Track(id: 'local:1', uri: Uri.file('/a.flac'), title: 'Kyapi', artist: 'Houshou Marine', album: 'Ahoy');
    final t2 = Track(
      id: 'local:2',
      uri: Uri.file('/b.flac'),
      title: 'Stellar Stellar',
      artist: 'Suisei',
      album: 'Still Still Stellar',
    );

    final tree = BrowseTree(
      _FakeBrowseLibrary(
        library: [t1, t2],
        albums: [
          Collection(id: 'album:Ahoy', kind: CollectionKind.album, title: 'Ahoy', subtitle: '1', tracks: [t1]),
        ],
        artists: [
          Collection(id: 'artist:Suisei', kind: CollectionKind.artist, title: 'Suisei', subtitle: '1', tracks: [t2]),
        ],
      ),
    );

    final root = await tree.children(AudioService.browsableRootId);
    final rootIds = [for (final m in root) m.id];
    expect(
      rootIds,
      containsAll([BrowseTree.playlistsId, BrowseTree.albumsId, BrowseTree.artistsId, BrowseTree.songsId]),
    );

    final albumItems = await tree.children(BrowseTree.albumsId);
    expect(albumItems.length, 1);
    final albumTracks = await tree.children(albumItems.first.id);
    expect(albumTracks.single.title, 'Kyapi');

    final pick = await tree.resolve(albumTracks.single.id);
    expect(pick, isNotNull);
    expect(pick!.tracks.single.id, 'local:1');

    final searchHits = await tree.search('stellar');
    expect(searchHits.single.title, 'Stellar Stellar');

    final voicePick = await tree.resolveSearch('marine');
    expect(voicePick, isNotNull);
    expect(voicePick!.tracks.single.title, 'Kyapi');
  });
}
