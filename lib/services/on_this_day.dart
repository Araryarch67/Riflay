import 'play_history.dart';

/// Songs played on [now]'s calendar day in earlier years, most played that day first (ties: the most recent year).
/// [plays] are (when in seconds since 1970, song index) pairs. Pure.
List<int> onThisDaySongs(Iterable<(int, int)> plays, DateTime now, {int limit = 20}) {
  final count = <int, int>{}, latest = <int, int>{};
  for (final (at, song) in plays) {
    final d = DateTime.fromMillisecondsSinceEpoch(at * 1000);
    if (d.month != now.month || d.day != now.day || d.year >= now.year) continue;
    count[song] = (count[song] ?? 0) + 1;
    if (at > (latest[song] ?? 0)) latest[song] = at;
  }
  final songs = count.keys.toList()
    ..sort((a, b) {
      final byCount = count[b]!.compareTo(count[a]!);
      return byCount != 0 ? byCount : latest[b]!.compareTo(latest[a]!);
    });
  return songs.take(limit).toList();
}

/// [onThisDaySongs] of [history], kept until the history or the day changes.
List<SongInfo> onThisDay(PlayHistory history, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final key = (history.revision, today.year, today.month, today.day);
  if (key == _key) return _songs;
  _key = key;
  _songs = [
    for (final s in onThisDaySongs([for (var i = 0; i < history.length; i++) (history.atSec(i), history.songIndex(i))], today))
      history.songInfo(s),
  ];
  return _songs;
}

Object? _key;
List<SongInfo> _songs = const [];
