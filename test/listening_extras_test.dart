import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/hearing_dose.dart';
import 'package:riflay/services/on_this_day.dart';
import 'package:riflay/services/play_history.dart';
import 'package:riflay/services/private_session.dart';
import 'package:riflay/services/shuffle.dart';
import 'package:riflay/services/song_notes.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/ui/pages/lyrics_sync_editor.dart' show linesToLrc;
import 'package:riflay/ui/pages/search/hum_search_sheet.dart' show voiceQuery;
import 'package:shared_preferences/shared_preferences.dart';

int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

void main() {
  test('on this day: same day in earlier years, most played first', () {
    final now = DateTime(2026, 12, 20, 9);
    final songs = onThisDaySongs([
      (sec(DateTime(2025, 12, 20, 8)), 1),
      (sec(DateTime(2024, 12, 20, 8)), 2),
      (sec(DateTime(2025, 12, 20, 22)), 2),
      (sec(DateTime(2025, 12, 21, 8)), 3), // another day
      (sec(DateTime(2026, 12, 20, 8)), 4), // this year
    ], now);
    expect(songs, [2, 1]);
  });

  test('weighted shuffle puts often-skipped songs later', () {
    final skipped = Track(id: 's', uri: Uri.parse('file:///s'), title: 's', artist: 'a');
    final tracks = [
      skipped,
      for (var i = 0; i < 9; i++) Track(id: '$i', uri: Uri.parse('file:///$i'), title: '$i', artist: '$i'),
    ];
    final random = math.Random(1);
    var position = 0;
    for (var run = 0; run < 400; run++) {
      position += weightedShuffle(tracks, (t) => t.id == 's' ? skipWeight(9) : 1, random).indexOf(skipped);
    }
    // Unweighted it would average 4.5 of 9.
    expect(position / 400, greaterThan(7));
  });

  test('voice query drops "play" / "putar" and punctuation', () {
    expect(voiceQuery('Putar Despacito.'), 'Despacito');
    expect(voiceQuery('play never gonna give you up'), 'never gonna give you up');
    expect(voiceQuery('  Tulus  '), 'Tulus');
  });

  test('song notes are kept in order and survive a reload', () async {
    SharedPreferences.setMockInitialValues({});
    final notes = SongNotes.instance..resetForTest();
    await notes.add('v1', const Duration(seconds: 90), 'chorus');
    await notes.add('v1', const Duration(seconds: 10), ' intro ');
    await notes.add('v1', const Duration(seconds: 5), '   ');
    notes.resetForTest();
    await notes.load();
    expect([for (final n in notes.of('v1')) (n.at.inSeconds, n.text)], [(10, 'intro'), (90, 'chorus')]);
    await notes.remove('v1', notes.of('v1').first);
    expect(notes.of('v1').single.text, 'chorus');
  });

  test('a private session keeps nothing in the history', () async {
    final dir = await Directory.systemTemp.createTemp('private-');
    final history = PlayHistory(file: File('${dir.path}/h.jsonl'));
    final t = Track(id: 'p', uri: Uri.parse('file:///p'), title: 'p', artist: 'a');
    PrivateSession.instance.value = true;
    history.record(t, const Duration(minutes: 1));
    expect(history.length, 0);
    PrivateSession.instance.value = false;
    history.record(t, const Duration(minutes: 1));
    expect(history.length, 1);
  });

  test('a video upload keeps the channel that uploaded it', () {
    final t = Track.youtube(videoId: 'v', title: 'cover', artist: 'Fan', channelId: 'UCfan');
    expect(Track.fromJson(t.toJson()).channelId, 'UCfan');
    expect(t.copyWith(title: 'x').channelId, 'UCfan');
  });

  test('hearing dose: 40 hours at 80 dB is a safe week, warned once, new week starts over', () async {
    SharedPreferences.setMockInitialValues({});
    final h = HearingDose.instance..resetForTest();
    expect(HearingDose.levelDb(1, 1), 100);
    expect(HearingDose.levelDb(0.6, 1), 80);
    expect(HearingDose.doseOf(const Duration(hours: 40), 80), closeTo(1, 1e-9));
    expect(HearingDose.doseOf(const Duration(hours: 20), 83), closeTo(1, 1e-9));
    final warned = <String>[];
    final sub = h.warnings.stream.listen(warned.add);
    final monday = DateTime(2026, 12, 14, 9);
    h.add(const Duration(hours: 30), 80, monday);
    h.add(const Duration(hours: 20), 80, monday.add(const Duration(days: 2)));
    h.add(const Duration(hours: 5), 80, monday.add(const Duration(days: 3)));
    await Future<void>.delayed(Duration.zero);
    expect(warned, hasLength(1));
    h.add(const Duration(hours: 1), 80, monday.add(const Duration(days: 7)));
    expect(HearingDose.weekOf(monday.add(const Duration(days: 6))), '2026-12-14');
    expect(HearingDose.weekOf(monday.add(const Duration(days: 7))), '2026-12-21');
    await sub.cancel();
  });

  test('tapped lines become LRC that reads back the same', () {
    final lrc = linesToLrc([
      (const Duration(milliseconds: 1230), 'first'),
      (null, 'skipped'),
      (const Duration(minutes: 1, seconds: 5, milliseconds: 70), 'second'),
    ]);
    expect(lrc, '[00:01.23]first\n[01:05.07]second');
    final l = Lyrics.parse(lrc, source: 'test');
    expect([for (final line in l.lines) (line.time.inMilliseconds, line.text)], [(1230, 'first'), (65070, 'second')]);
  });
}
