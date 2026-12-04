import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/ui/pages/local_file_explorer.dart';

Track _localTrack(String path, {String? title, int? trackNumber}) => Track(
  id: Uri.file(path).toString(),
  uri: Uri.file(path),
  title: title ?? path.split('/').last,
  artist: 'Artist',
  trackNumber: trackNumber,
);

void main() {
  test('LocalExplorerTree builds hierarchical roots, subfolders, counts, and breadcrumbs', () {
    final tracks = [
      _localTrack('/storage/emulated/0/Music/JPop/Kobo/01.flac', title: 'Oh Asmara', trackNumber: 1),
      _localTrack('/storage/emulated/0/Music/JPop/Kobo/02.flac', title: 'Mantra Hujan', trackNumber: 2),
      _localTrack('/storage/emulated/0/Music/OST/track.mp3', title: 'Opening', trackNumber: 1),
      _localTrack('/storage/emulated/0/Download/loose.opus', title: 'Loose'),
    ];

    final tree = LocalExplorerTree.build(tracks, const ['/storage/emulated/0/Music']);
    expect(tree.roots.map((n) => n.name).toList(), ['Download', 'Music']);

    final music = tree.roots.firstWhere((n) => n.name == 'Music');
    expect(music.totalTrackCount, 3);
    expect(music.subfolders.map((n) => n.name).toList(), ['JPop', 'OST']);

    final jpop = music.subfolders.first;
    expect(jpop.subfolders.map((n) => n.name).toList(), ['Kobo']);
    final kobo = jpop.subfolders.first;
    expect(kobo.files.map((t) => t.title).toList(), ['Oh Asmara', 'Mantra Hujan']);

    final crumbs = tree.breadcrumbs(kobo.path);
    expect(crumbs.map((n) => n.name).toList(), ['Music', 'JPop', 'Kobo']);
  });

  test('LocalExplorerTree: album folders outside a home folder are roots, a folder inside one is not', () {
    final tree = LocalExplorerTree.build([
      _localTrack('/mnt/data/Music/A/1.flac'),
      _localTrack('/mnt/data/Music/B/1.flac'),
      _localTrack('/mnt/data/Music/B/Disc 2/1.flac'),
    ], const []);
    expect(tree.roots.map((n) => n.name).toList(), ['A', 'B']);
    final b = tree.roots.last;
    expect(b.subfolders.map((n) => n.name).toList(), ['Disc 2']);
    expect(b.totalTrackCount, 2);
    expect(tree.breadcrumbs(b.subfolders.single.path).map((n) => n.name).toList(), ['B', 'Disc 2']);
  });

  test('LocalExplorerTree ignores remote tracks and keeps empty watched folders visible', () {
    final remote = Track.youtube(videoId: 'abc123', title: 'Remote', artist: 'Artist');
    final tree = LocalExplorerTree.build([remote], const ['/storage/emulated/0/Music']);
    expect(tree.allLocalTracks, isEmpty);
    expect(tree.roots, hasLength(1));
    expect(tree.roots.first.name, 'Music');
    expect(tree.roots.first.totalTrackCount, 0);
  });
}
