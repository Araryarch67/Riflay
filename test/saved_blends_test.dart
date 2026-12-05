import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

import 'package:riflay/models/track.dart';
import 'package:riflay/services/blend_session.dart';
import 'package:riflay/services/listen_together/protocol.dart';
import 'package:riflay/services/play_history.dart';
import 'package:riflay/services/saved_blends.dart';
import 'package:riflay/ui/pages/blend_story.dart';
import 'package:riflay/ui/widgets/blend_art.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<SharedTrack> _side(String prefix, int n) => [
  for (var i = 0; i < n; i++)
    SharedTrack(
      videoId: '$prefix${i.toString().padLeft(10, '0')}',
      title: '$prefix song $i',
      artist: '$prefix artist ${i % 20}',
    ),
];

SavedBlend _blend({String partner = 'Asta', String id = 'b1'}) {
  final shared = SharedTrack(videoId: 'shared00001', title: 'Together', artist: 'Both');
  return SavedBlend(
    id: id,
    mine: BlendPlaylistPayload(userName: 'Ararya', playlistName: 'Mine', tracks: [shared, ..._side('m', 70)]),
    partner: BlendPlaylistPayload(userName: partner, playlistName: 'Theirs', tracks: [shared, ..._side('p', 70)]),
    mySources: const [blendTasteSourceId],
    mode: BlendMode.smart,
    syncedAt: DateTime(2026, 12, 1),
  );
}

Set<String> _ids(BlendResult r) => {for (final e in r.entries) e.track.videoId!};

void main() {
  test("a saved Blend shows the day's 50 songs, the same all day and different the next day", () {
    final b = _blend();
    final monday = b.today(DateTime(2026, 12, 7, 8));
    expect(monday.entries, hasLength(blendDailySize));
    expect(_ids(b.today(DateTime(2026, 12, 7, 23))), _ids(monday));
    expect(_ids(b.today(DateTime(2026, 12, 8, 8))), isNot(_ids(monday)));
    // The song you both have is always in it, and both sides get a fair share.
    expect(_ids(monday), contains('shared00001'));
    final mine = monday.entries.where((e) => e.owner == BlendOwner.mine).length;
    final theirs = monday.entries.where((e) => e.owner == BlendOwner.partner).length;
    expect((mine - theirs).abs(), lessThanOrEqualTo(2));
    // A mode change or reshuffle keeps the daily size.
    expect(monday.remix(mode: BlendMode.discovery).entries, hasLength(blendDailySize));
  });

  test('a saved Blend survives a round trip through JSON', () {
    final b = _blend().copyWith(mode: BlendMode.harmony, refreshedDay: 42);
    final back = SavedBlend.fromJson(b.toJson())!;
    expect(back.id, b.id);
    expect(back.partnerName, 'Asta');
    expect(back.mine.tracks.length, b.mine.tracks.length);
    expect(back.mode, BlendMode.harmony);
    expect(back.refreshedDay, 42);
    expect(back.mySources, [blendTasteSourceId]);
    expect(SavedBlend.fromJson({'id': 'x'}), isNull);
  });

  test('keeping a Blend with the same friend updates it instead of adding another', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SavedBlends.instance..resetForTest();
    await store.load();
    final first = await store.keep(_blend().today(DateTime(2026, 12, 7)), mySources: const []);
    final again = await store.keep(_blend(partner: ' asta ').today(DateTime(2026, 12, 8)), mySources: const []);
    expect(again, first);
    expect(store.all, hasLength(1));
    // A sync names the Blend it updates, even when the friend changed their name.
    final synced = await store.keep(
      _blend(partner: 'Asta K').today(DateTime(2026, 12, 9)),
      mySources: const [],
      id: first,
    );
    expect(synced, first);
    expect(store.all.single.partnerName, 'Asta K');

    store.resetForTest();
    await store.load();
    expect(store.all.single.id, first);
  });

  test('your taste is your most played streamed songs of late', () {
    final h = PlayHistory(maxPlays: 1000);
    final now = DateTime(2026, 12, 5);
    Track yt(String id) => Track.youtube(videoId: id, title: 'Song $id', artist: 'Artist');
    for (var i = 0; i < 25; i++) {
      final id = 'v${i.toString().padLeft(10, '0')}';
      for (var n = 0; n <= i % 3; n++) {
        h.record(yt(id), const Duration(seconds: 120), at: now.subtract(Duration(days: 2, minutes: i * 10 + n)));
      }
    }
    final local = Track(id: 'file:///a.mp3', uri: Uri.parse('file:///a.mp3'), title: 'Local', artist: 'Artist');
    h.record(local, const Duration(minutes: 30), at: now.subtract(const Duration(days: 1)));

    final taste = tasteTracks(h, now: now);
    expect(taste, hasLength(25));
    expect(taste.every((t) => t.videoId != null), isTrue);
    expect(taste.first.videoId, isIn(['v0000000002', 'v0000000005', 'v0000000008']));
  });

  testWidgets('the story taps through to Play, with the song that brings you together', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final res = _blend().today(DateTime(2026, 12, 7));
    expect(blendBridgeSong(res)?.title, 'Together');
    var played = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                BlendCover(myName: 'Ararya', partnerName: 'Asta', size: 48),
                const BlendOwnerAvatars(owner: BlendOwner.both, myName: 'Ararya', partnerName: 'Asta'),
                TextButton(
                  onPressed: () => showBlendStory(context, res, onPlay: () => played++),
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('A'), findsWidgets);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ararya × Asta'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(400, 450));
      await tester.pumpAndSettle();
    }
    expect(find.text('Together'), findsNothing);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(played, 1);
    expect(find.text('Ararya × Asta'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('a pair message from days ago is taken once, and never an older or forged one', () {
    final key = Uint8List.fromList(List.filled(32, 7));
    const topic = 'riflay/bp1/room/g';
    final day = DateTime(2026, 12, 1).millisecondsSinceEpoch;
    final theirs = _blend().partner;
    final msg = pairMessage(key, topic, theirs, day);
    final threeDaysLater = day + 3 * Duration.millisecondsPerDay;

    final got = readPairMessage(key, topic, msg, partnerAt: 0, nowMs: threeDaysLater);
    expect(got?.$1.userName, 'Asta');
    expect(got?.$2, day);
    // Already taken, or older than what we have: the broker can't roll the Blend back.
    expect(readPairMessage(key, topic, msg, partnerAt: day, nowMs: threeDaysLater), isNull);
    // Another key, another topic, or nothing at all.
    expect(readPairMessage(Uint8List(32), topic, msg, partnerAt: 0, nowMs: threeDaysLater), isNull);
    expect(readPairMessage(key, 'riflay/bp1/room/h', msg, partnerAt: 0, nowMs: threeDaysLater), isNull);
    expect(readPairMessage(key, topic, Uint8List(0), partnerAt: 0, nowMs: threeDaysLater), isNull);
  });

  test('a saved Blend keeps its pair, and a broken one is dropped', () {
    const pair = BlendPair(secret: 'c2VjcmV0c2VjcmV0c2VjcmV0c2VjcmV0c2VjcmV0cw==', broker: 0, host: true);
    final b = SavedBlend.fromJson({..._blend().toJson(), 'pair': pair.toJson(), 'partnerAt': 5, 'autoDay': 9})!;
    expect(b.pair, pair);
    expect(b.partnerAt, 5);
    expect(b.autoDay, 9);
    expect(SavedBlend.fromJson(b.copyWith(partnerAt: 6).toJson())!.pair, pair);
    expect(
      SavedBlend.fromJson({
        ..._blend().toJson(),
        'pair': {'s': 'x', 'b': 99, 'h': true},
      })!.pair,
      isNull,
    );
    // An older save, made before pairs existed, still loads.
    expect(SavedBlend.fromJson(_blend().toJson())!.pair, isNull);
  });
}
