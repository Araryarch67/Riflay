import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/data_usage.dart';
import 'package:riflay/services/music_alarm.dart';
import 'package:riflay/services/offline_prep.dart';
import 'package:riflay/services/play_history.dart';
import 'package:riflay/services/playback_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

SongInfo _yt(String id) => SongInfo(key: 'yt:$id', title: id, artist: 'a', videoId: id);

void main() {
  test('offline prep wants the alarms\' songs first, then the most played YouTube songs', () {
    final ids = OfflinePrep.pick(
      alarms: const [
        MusicAlarmConfig(enabled: true, trackId: 'song'),
        MusicAlarmConfig(enabled: true, playlistId: 'pl'),
        MusicAlarmConfig(trackId: 'off'),
      ],
      videoOfTrack: (id) => {'song': 'alarmSong01', 'off': 'offSong0001'}[id],
      videosOfPlaylist: (_) => ['plSong00001', 'plSong00002', 'plSong00003', 'plSong00004'],
      played: [
        (_yt('once0000001'), 1, 9),
        (_yt('often000001'), 9, 1),
        (const SongInfo(key: '/music/file.flac', title: 'f', artist: 'a'), 50, 1),
        (_yt('plSong00001'), 7, 1),
        (_yt('newer000001'), 3, 8),
        (_yt('older000001'), 3, 2),
      ],
      limit: 7,
    );
    expect(ids, [
      'alarmSong01',
      'plSong00001',
      'plSong00002',
      'plSong00003',
      'often000001',
      'newer000001',
      'older000001',
    ]);
  });

  test('data used is counted by connection and starts over each month', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 20);
    final usage = DataUsage(now: () => now);
    await usage.load();
    usage
      ..streamed(100, onCellular: true)
      ..streamed(50, onCellular: false)
      ..played(4000);
    expect((usage.cellular, usage.wifi, usage.saved), (100, 50, 4000));
    now = DateTime(2027, 1, 1);
    usage.streamed(7, onCellular: true);
    expect((usage.cellular, usage.wifi, usage.saved), (7, 0, 0));
  });

  test('a stall repeated on the same song is one line, newest first', () {
    final log = PlaybackLog.instance..clear();
    log
      ..add('a', PlaybackProblem.noData)
      ..add('a', PlaybackProblem.noData)
      ..add('a', PlaybackProblem.linkRefused)
      ..add('b', PlaybackProblem.noData);
    expect(
      [for (final e in log.entries) (e.song, e.problem)],
      [('b', PlaybackProblem.noData), ('a', PlaybackProblem.linkRefused), ('a', PlaybackProblem.noData)],
    );
  });

  test('an alarm\'s challenge survives a restart', () {
    final a = MusicAlarmConfig.fromJson(const MusicAlarmConfig(id: 'x').copyWith(challenge: true).toJson());
    expect(a.challenge, isTrue);
    expect(MusicAlarmConfig.fromJson(const MusicAlarmConfig(id: 'x').toJson()).challenge, isFalse);
  });
}
