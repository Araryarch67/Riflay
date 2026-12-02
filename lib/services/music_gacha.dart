import 'dart:math';

import '../models/track.dart';
import 'smart_playlists.dart';

/// What landing on a space draws.
enum GachaSpaceKind {
  start,
  randomSong,
  artist,
  album,
  forgotten,
  favorite,
  chance,
  shortSongs,
  longSongs,
  lossless,
  recentlyAdded,
}

/// The cards a chance space deals.
enum GachaChance { threeRandom, recentlyAdded, wholeAlbum, artistTrio, rollAgain }

/// One space on the board. [group] colours spaces of a set alike (null: a corner or a card space).
typedef GachaSpace = ({GachaSpaceKind kind, int? group});

/// What a turn came to: songs to play, or a bonus roll.
class GachaOutcome {
  const GachaOutcome({
    required this.space,
    this.chance,
    this.tracks = const [],
    this.label,
    this.rollAgain = false,
    this.fallback = false,
  });

  final GachaSpaceKind space;
  final GachaChance? chance;
  final List<Track> tracks;

  /// The artist or album drawn, when the space picks one.
  final String? label;
  final bool rollAgain;

  /// The space's own kind of song wasn't in the library, so a random song stands in.
  final bool fallback;
}

/// Music Gacha: a ring board, two dice and spaces that each draw music from the library.
/// No widgets here: the page animates what these functions decide.
abstract final class MusicGacha {
  /// 20 spaces round a 6 × 6 ring, clockwise from the top-left corner.
  static const List<GachaSpace> board = [
    (kind: GachaSpaceKind.start, group: null),
    (kind: GachaSpaceKind.randomSong, group: 0),
    (kind: GachaSpaceKind.artist, group: 0),
    (kind: GachaSpaceKind.chance, group: null),
    (kind: GachaSpaceKind.album, group: 0),
    (kind: GachaSpaceKind.favorite, group: null),
    (kind: GachaSpaceKind.shortSongs, group: 1),
    (kind: GachaSpaceKind.longSongs, group: 1),
    (kind: GachaSpaceKind.lossless, group: 1),
    (kind: GachaSpaceKind.randomSong, group: 1),
    (kind: GachaSpaceKind.forgotten, group: null),
    (kind: GachaSpaceKind.recentlyAdded, group: 2),
    (kind: GachaSpaceKind.chance, group: null),
    (kind: GachaSpaceKind.artist, group: 2),
    (kind: GachaSpaceKind.album, group: 2),
    (kind: GachaSpaceKind.chance, group: null),
    (kind: GachaSpaceKind.forgotten, group: 3),
    (kind: GachaSpaceKind.randomSong, group: 3),
    (kind: GachaSpaceKind.favorite, group: 3),
    (kind: GachaSpaceKind.shortSongs, group: 3),
  ];

  /// Ring cell (column, row) of space [index] on a [side] × [side] grid, clockwise from the top-left.
  static (int, int) cellOf(int index, {int side = 6}) {
    final edge = side - 1;
    final i = index % (edge * 4);
    if (i < edge) return (i, 0);
    if (i < edge * 2) return (edge, i - edge);
    if (i < edge * 3) return (edge - (i - edge * 2), edge);
    return (0, edge - (i - edge * 3));
  }

  static (int, int) roll(Random random) => (random.nextInt(6) + 1, random.nextInt(6) + 1);

  /// The spaces the pawn hops through from [from], one per step, the last being where it lands.
  static List<int> path(int from, int steps) => [for (var i = 1; i <= steps; i++) (from + i) % board.length];

  /// Songs shorter than this are "quick" ones.
  static const short = Duration(minutes: 3);

  /// Songs at least this long are "long" ones.
  static const long = Duration(minutes: 6);

  /// What landing on [kind] draws from [library]. [playsOf] and [lastPlayedSec] read the listening history.
  /// [excludeIds] and [excludeArtists] avoid repeating recently drawn songs/artists until the pool is exhausted.
  static GachaOutcome draw(
    GachaSpaceKind kind,
    List<Track> library,
    Random random, {
    int Function(String id)? playsOf,
    int? Function(String id)? lastPlayedSec,
    DateTime? now,
    Set<String> excludeIds = const {},
    Set<String> excludeArtists = const {},
  }) {
    if (kind == GachaSpaceKind.start) return const GachaOutcome(space: GachaSpaceKind.start, rollAgain: true);
    if (library.isEmpty) return GachaOutcome(space: kind);
    List<Track> fresh(List<Track> pool) {
      if (excludeIds.isEmpty && excludeArtists.isEmpty) return pool;
      final both = [
        for (final t in pool)
          if (!excludeIds.contains(t.id) &&
              !excludeArtists.contains((t.artists.firstOrNull ?? '').trim().toLowerCase()))
            t,
      ];
      if (both.isNotEmpty) return both;
      final byId = [
        for (final t in pool)
          if (!excludeIds.contains(t.id)) t,
      ];
      return byId.isNotEmpty ? byId : pool;
    }

    T pick<T>(List<T> list) => list[random.nextInt(list.length)];
    Track pickTrack(List<Track> pool) {
      final f = List.of(fresh(pool))..shuffle(random);
      return pick(f);
    }

    GachaOutcome one(List<Track> pool) => pool.isEmpty
        ? GachaOutcome(space: kind, tracks: [pickTrack(library)], fallback: true)
        : GachaOutcome(space: kind, tracks: [pickTrack(pool)]);

    switch (kind) {
      case GachaSpaceKind.start:
      case GachaSpaceKind.randomSong:
        return GachaOutcome(space: kind, tracks: [pickTrack(library)]);
      case GachaSpaceKind.artist:
        final (name, songs) = _pickGroup(fresh(library), (t) => t.artists.firstOrNull?.trim(), random);
        return GachaOutcome(space: kind, label: name, tracks: (songs..shuffle(random)).take(5).toList());
      case GachaSpaceKind.album:
        final (name, songs) = _pickGroup(fresh(library), (t) => t.albumKey, random);
        if (name == null) return one(const []);
        songs.sort(compareAlbumOrder);
        return GachaOutcome(space: kind, label: songs.first.album, tracks: songs);
      case GachaSpaceKind.forgotten:
        final nowSec = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
        final cutoff = nowSec - SmartPlaylists.stale.inSeconds;
        return one([
          for (final t in library)
            if (max(lastPlayedSec?.call(t.id) ?? 0, t.addedAt ~/ 1000) < cutoff) t,
        ]);
      case GachaSpaceKind.favorite:
        final played = [
          for (final t in library)
            if ((playsOf?.call(t.id) ?? 0) > 0) t,
        ]..sort((a, b) => playsOf!(b.id).compareTo(playsOf(a.id)));
        return one(played.take(60).toList());
      case GachaSpaceKind.shortSongs:
        return one([
          for (final t in library)
            if (t.duration != null && t.duration! > Duration.zero && t.duration! < short) t,
        ]);
      case GachaSpaceKind.longSongs:
        return one([
          for (final t in library)
            if (t.duration != null && t.duration! >= long) t,
        ]);
      case GachaSpaceKind.lossless:
        return one(library.where(SmartPlaylists.isLossless).toList());
      case GachaSpaceKind.recentlyAdded:
        return one(_newest(library, 50));
      case GachaSpaceKind.chance:
        return _chance(GachaChance.values[random.nextInt(GachaChance.values.length)], fresh(library), random);
    }
  }

  static GachaOutcome _chance(GachaChance card, List<Track> library, Random random) {
    const kind = GachaSpaceKind.chance;
    switch (card) {
      case GachaChance.rollAgain:
        return const GachaOutcome(space: kind, chance: GachaChance.rollAgain, rollAgain: true);
      case GachaChance.threeRandom:
        final shuffled = List.of(library)..shuffle(random);
        final picked = <Track>[];
        final seenArtists = <String>{};
        // Prefer 3 distinct artists for maximum variety, then fill if library has fewer artists.
        for (final t in shuffled) {
          final artist = (t.artists.firstOrNull ?? '').trim().toLowerCase();
          if (artist.isEmpty || seenArtists.add(artist)) {
            picked.add(t);
            if (picked.length == 3) break;
          }
        }
        for (final t in shuffled) {
          if (picked.length == 3) break;
          if (!picked.any((p) => p.id == t.id)) picked.add(t);
        }
        return GachaOutcome(space: kind, chance: card, tracks: picked);
      case GachaChance.recentlyAdded:
        return GachaOutcome(
          space: kind,
          chance: card,
          tracks: (_newest(library, 50)..shuffle(random)).take(3).toList(),
        );
      case GachaChance.artistTrio:
        final (name, songs) = _pickGroup(library, (t) => t.artists.firstOrNull?.trim(), random);
        return GachaOutcome(space: kind, chance: card, label: name, tracks: (songs..shuffle(random)).take(3).toList());
      case GachaChance.wholeAlbum:
        final (name, songs) = _pickGroup(library, (t) => t.albumKey, random);
        if (name == null) return _chance(GachaChance.threeRandom, library, random);
        songs.sort(compareAlbumOrder);
        return GachaOutcome(space: kind, chance: card, label: songs.first.album, tracks: songs);
    }
  }

  /// The [count] songs added last (songs with no date count as oldest).
  static List<Track> _newest(List<Track> library, int count) =>
      (List.of(library)..sort((a, b) => b.addedAt.compareTo(a.addedAt))).take(count).toList();

  /// A random group of songs sharing [keyOf] (an artist, an album). Every group is as likely, however many songs it
  /// has. With no song having a key: (null, a random song).
  static (String?, List<Track>) _pickGroup(List<Track> library, String? Function(Track) keyOf, Random random) {
    final groups = <String, List<Track>>{};
    for (final t in library) {
      final key = keyOf(t);
      if (key != null && key.isNotEmpty) (groups[key.toLowerCase()] ??= []).add(t);
    }
    if (groups.isEmpty) return (null, [library[random.nextInt(library.length)]]);
    final keys = groups.keys.toList()..sort();
    final songs = groups[keys[random.nextInt(keys.length)]]!;
    return (keyOf(songs.first), List.of(songs));
  }
}
