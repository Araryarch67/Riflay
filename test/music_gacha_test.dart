import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/music_gacha.dart';

Track song(String id, {String artist = 'A', String? album, int seconds = 200, int addedAt = 0, String ext = 'mp3'}) =>
    Track(
      id: id,
      uri: Uri.file('/music/$id.$ext'),
      title: id,
      artist: artist,
      album: album,
      duration: Duration(seconds: seconds),
      addedAt: addedAt,
    );

void main() {
  final now = DateTime(2026, 11, 29);
  final nowMs = now.millisecondsSinceEpoch;

  test('board is a closed ring of 20 with Start first and every kind present', () {
    expect(MusicGacha.board, hasLength(20));
    expect(MusicGacha.board.first.kind, GachaSpaceKind.start);
    expect(MusicGacha.board.map((s) => s.kind).toSet(), GachaSpaceKind.values.toSet());
    final cells = {for (var i = 0; i < 20; i++) MusicGacha.cellOf(i)};
    expect(cells, hasLength(20));
    expect(cells.every((c) => c.$1 == 0 || c.$1 == 5 || c.$2 == 0 || c.$2 == 5), isTrue);
    expect(MusicGacha.cellOf(0), (0, 0));
    expect(MusicGacha.cellOf(5), (5, 0));
    expect(MusicGacha.cellOf(10), (5, 5));
    expect(MusicGacha.cellOf(15), (0, 5));
  });

  test('dice stay in 1..6 and the pawn wraps past Start', () {
    final random = Random(1);
    for (var i = 0; i < 200; i++) {
      final (a, b) = MusicGacha.roll(random);
      expect(a, inInclusiveRange(1, 6));
      expect(b, inInclusiveRange(1, 6));
    }
    expect(MusicGacha.path(17, 5), [18, 19, 0, 1, 2]);
    expect(MusicGacha.path(0, 2), [1, 2]);
  });

  test('Start rolls again; an empty library draws nothing', () {
    final start = MusicGacha.draw(GachaSpaceKind.start, const [], Random(0));
    expect(start.rollAgain, isTrue);
    for (final kind in GachaSpaceKind.values.where((k) => k != GachaSpaceKind.start)) {
      expect(MusicGacha.draw(kind, const [], Random(0)).tracks, isEmpty, reason: kind.name);
    }
  });

  test('each space draws its own kind of song', () {
    final quick = song('quick', seconds: 120);
    final epic = song('epic', seconds: 420);
    final flac = song('flac', ext: 'flac');
    final fresh = song('fresh', addedAt: nowMs);
    final old = song('old', addedAt: nowMs - const Duration(days: 400).inMilliseconds);
    final library = [quick, epic, flac, fresh, old];
    GachaOutcome draw(GachaSpaceKind kind, {int seed = 0}) => MusicGacha.draw(
      kind,
      library,
      Random(seed),
      playsOf: (id) => id == 'epic' ? 9 : 0,
      lastPlayedSec: (id) => id == 'fresh' ? nowMs ~/ 1000 : null,
      now: now,
    );

    expect(draw(GachaSpaceKind.shortSongs).tracks, [quick]);
    expect(draw(GachaSpaceKind.longSongs).tracks, [epic]);
    expect(draw(GachaSpaceKind.lossless).tracks, [flac]);
    expect(draw(GachaSpaceKind.favorite).tracks, [epic]);
    expect(draw(GachaSpaceKind.recentlyAdded).tracks.single, isIn(library));
    for (var seed = 0; seed < 20; seed++) {
      expect(draw(GachaSpaceKind.forgotten, seed: seed).tracks.single, isNot(fresh));
    }
    expect(draw(GachaSpaceKind.randomSong).tracks.single, isIn(library));
  });

  test('a space whose kind is missing falls back to a random song', () {
    final library = [song('mid', seconds: 240)];
    final out = MusicGacha.draw(GachaSpaceKind.lossless, library, Random(0));
    expect(out.fallback, isTrue);
    expect(out.tracks, library);
    expect(MusicGacha.draw(GachaSpaceKind.favorite, library, Random(0)).fallback, isTrue);
  });

  test('artist and album spaces draw one group, albums in track order', () {
    final library = [
      Track(id: 'b2', uri: Uri.file('/b2.mp3'), title: 'Two', artist: 'B', album: 'Blue', trackNumber: 2),
      Track(id: 'b1', uri: Uri.file('/b1.mp3'), title: 'One', artist: 'B', album: 'Blue', trackNumber: 1),
      song('c1', artist: 'C'),
    ];
    for (var seed = 0; seed < 10; seed++) {
      final artist = MusicGacha.draw(GachaSpaceKind.artist, library, Random(seed));
      expect(artist.tracks.every((t) => t.artist == artist.label), isTrue);
    }
    final album = MusicGacha.draw(GachaSpaceKind.album, library, Random(0));
    expect(album.label, 'Blue');
    expect(album.tracks.map((t) => t.id), ['b1', 'b2']);
  });

  test('chance spaces deal every card over time', () {
    final library = [for (var i = 0; i < 10; i++) song('s$i', artist: 'X$i', album: 'Al$i', addedAt: i)];
    final dealt = <GachaChance>{};
    for (var seed = 0; seed < 100; seed++) {
      final out = MusicGacha.draw(GachaSpaceKind.chance, library, Random(seed));
      dealt.add(out.chance!);
      if (out.chance == GachaChance.rollAgain) {
        expect(out.rollAgain, isTrue);
      } else {
        expect(out.tracks, isNotEmpty);
      }
      if (out.chance == GachaChance.threeRandom) expect(out.tracks, hasLength(3));
    }
    expect(dealt, GachaChance.values.toSet());
  });
}
