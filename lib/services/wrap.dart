import 'listening_stats.dart';
import 'listening_streak.dart';
import 'play_history.dart';
import 'language.dart';

/// A calendar month in local time: what one Wrap covers. Or a whole year ([WrapMonth.year], month 0): the
/// yearly Wrap, with the same cards over January to December.
class WrapMonth implements Comparable<WrapMonth> {
  const WrapMonth(this.year, this.month);

  /// The whole of [year].
  const WrapMonth.year(this.year) : month = 0;

  bool get isYear => month == 0;

  WrapMonth.of(DateTime t) : this(t.year, t.month);

  /// `2026-03`, as saved.
  static WrapMonth? parse(String? key) {
    if (RegExp(r'^\d{4}$').hasMatch(key ?? '')) return WrapMonth.year(int.parse(key!));
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key ?? '');
    if (m == null) return null;
    final month = int.parse(m.group(2)!);
    return month < 1 || month > 12 ? null : WrapMonth(int.parse(m.group(1)!), month);
  }

  final int year;
  final int month;

  String get key => isYear ? '$year' : '$year-${month.toString().padLeft(2, '0')}';

  /// "March"; "2026" for a year.
  String get name => isYear ? '$year' : ListeningStats.months[month - 1];

  /// "March 2026"; "2026" for a year.
  String get label => isYear ? '$year' : tr.monthYear(name, '$year');

  /// Midnight of the 1st (local), inclusive.
  DateTime get start => DateTime(year, isYear ? 1 : month);

  /// Midnight of the next month's (or year's) 1st (local), exclusive.
  DateTime get end => isYear ? DateTime(year + 1) : DateTime(year, month + 1);

  WrapMonth get previous => WrapMonth.of(DateTime(year, month - 1));
  WrapMonth get next => WrapMonth.of(DateTime(year, month + 1));

  @override
  int compareTo(WrapMonth other) => (year * 13 + month).compareTo(other.year * 13 + other.month);

  @override
  bool operator ==(Object other) => other is WrapMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}

/// One genre slice in a Wrap's Top Genres breakdown.
class WrapGenre {
  const WrapGenre({
    required this.name,
    required this.plays,
    required this.listened,
    required this.share,
  });

  final String name;
  final int plays;
  final Duration listened;

  /// Fraction of total plays in `0..1`.
  final double share;
}

/// Spotify-style "Listening Age" estimate derived from musical era, novelty & habits.
class WrapListeningAge {
  const WrapListeningAge({
    required this.age,
    required this.era,
    required this.tagline,
  });

  final int age;
  final String era;
  final String tagline;
}

/// Spotify-style Listening Personality, Audio Aura colors, and 24-hour clock.
class WrapPersonality {
  const WrapPersonality({
    required this.title,
    required this.subtitle,
    required this.traits,
    required this.auraColors,
    required this.peakHour,
    required this.hourlySeconds,
  });

  final String title;
  final String subtitle;
  final List<String> traits;
  final List<int> auraColors;
  final int peakHour;
  final List<int> hourlySeconds;
}

/// The numbers of one month's Wrap.
class WrapData {
  const WrapData({
    required this.month,
    required this.listened,
    required this.plays,
    required this.songs,
    required this.artists,
    required this.topSongs,
    required this.topArtists,
    required this.topAlbum,
    required this.busiestDay,
    required this.busiestDayListened,
    required this.mostReplayed,
    required this.mostReplayedCount,
    required this.mostReplayedDay,
    required this.newSongs,
    this.until,
    this.daysListened = 0,
    this.longestStreak = 0,
    this.streakNow = 0,
    this.topGenres = const [],
    this.listeningAge,
    this.personality,
    this.topArtistShare = 0,
  });

  final WrapMonth month;

  /// When the month is still running: the Wrap covers its start up to this moment. Null for a finished month.
  final DateTime? until;

  /// Whether the month is not over yet ("so far").
  bool get inProgress => until != null;

  /// "March 2026", or "March so far" while the month runs.
  String get title => inProgress ? tr.wrapSoFar(month.name) : month.label;
  final Duration listened;
  final int plays;

  /// Different songs and artists heard.
  final int songs;
  final int artists;
  final List<RankedItem> topSongs;
  final List<RankedItem> topArtists;
  final RankedItem? topAlbum;

  /// The day (midnight, local) with the most listening, and how much.
  final DateTime busiestDay;
  final Duration busiestDayListened;

  /// The song played most times in one day (null when nothing was played twice in a day), how often, and the day.
  final SongInfo? mostReplayed;
  final int mostReplayedCount;
  final DateTime? mostReplayedDay;

  /// Songs whose first play ever was this month.
  final int newSongs;

  /// Days of the month with at least one play, and the most of them in a row.
  final int daysListened;
  final int longestStreak;

  /// The running month: the listening streak still going (days in a row up to today, counting days before the
  /// month began). 0 for a finished month.
  final int streakNow;

  /// Top genres breakdown (up to 5, sorted by plays descending).
  final List<WrapGenre> topGenres;

  /// Estimated "Listening Age" & musical era.
  final WrapListeningAge? listeningAge;

  /// Listening Personality archetype, Audio Aura colors & 24-hour clock.
  final WrapPersonality? personality;

  /// Share (`0..1`) of total plays belonging to the #1 top artist.
  final double topArtistShare;

  /// The streak to show off: the longer of [longestStreak] and [streakNow].
  int get bestStreak => streakNow > longestStreak ? streakNow : longestStreak;

  /// Days the Wrap covers: the whole month (or year), or up to today while it runs.
  int get days {
    final last = until ?? month.end.subtract(const Duration(days: 1));
    return DateTime(last.year, last.month, last.day).difference(month.start).inDays + 1;
  }

  /// This Wrap with [days] as [streakNow].
  WrapData withStreakNow(int days) => WrapData(
    month: month,
    listened: listened,
    plays: plays,
    songs: songs,
    artists: artists,
    topSongs: topSongs,
    topArtists: topArtists,
    topAlbum: topAlbum,
    busiestDay: busiestDay,
    busiestDayListened: busiestDayListened,
    mostReplayed: mostReplayed,
    mostReplayedCount: mostReplayedCount,
    mostReplayedDay: mostReplayedDay,
    newSongs: newSongs,
    until: until,
    daysListened: daysListened,
    longestStreak: longestStreak,
    streakNow: days,
    topGenres: topGenres,
    listeningAge: listeningAge,
    personality: personality,
    topArtistShare: topArtistShare,
  );

  RankedItem get topSong => topSongs.first;
  RankedItem get topArtist => topArtists.first;
}

/// Riflay Wrap: a recap of a month, once enough has been listened to. A finished month always has one to look
/// back on; the running month has one "so far" right away.
abstract final class MonthlyWrap {
  /// Plays a finished month needs to get a Wrap, and plays the running month needs to show one "so far" (low, so
  /// the cards are not empty).
  static const minPlays = 10;
  static const minPlaysSoFar = 3;

  /// Days of use before the monthly "ready" notice (not before viewing a Wrap): a brand-new user is not told about
  /// the month they had only just started.
  static const minDays = 30;

  /// Whether the person has used Riflay long enough for the notice: [minDays] since the earliest of their first
  /// recorded play and the day the app first ran ([firstSeen]).
  static bool unlocked({DateTime? firstPlay, DateTime? firstSeen, required DateTime now}) {
    final since = [?firstPlay, ?firstSeen].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    return since != null && now.difference(since) >= const Duration(days: minDays);
  }

  /// When the first play was, from the history (null when it is empty).
  static DateTime? firstPlayOf(PlayHistory h) {
    if (h.isEmpty) return null;
    var first = h.atSec(0);
    for (var i = 1; i < h.length; i++) {
      if (h.atSec(i) < first) first = h.atSec(i);
    }
    return DateTime.fromMillisecondsSinceEpoch(first * 1000);
  }

  static int playsIn(PlayHistory h, WrapMonth month) {
    final from = month.start.millisecondsSinceEpoch ~/ 1000;
    final to = month.end.millisecondsSinceEpoch ~/ 1000;
    var n = 0;
    for (var i = 0; i < h.length; i++) {
      if (h.atSec(i) >= from && h.atSec(i) < to) n++;
    }
    return n;
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Whether [month] (or year) is still running at [now].
  static bool isRunning(WrapMonth month, DateTime now) =>
      month.isYear ? now.year == month.year : WrapMonth.of(now) == month;

  /// The years with a yearly Wrap as of [now], newest first: the running one from December (its Wrap up to now),
  /// and every finished year with at least [minPlaysYear] plays.
  static List<WrapMonth> yearsAvailable(PlayHistory h, {required DateTime now}) {
    final counts = <int, int>{};
    for (var i = 0; i < h.length; i++) {
      final y = DateTime.fromMillisecondsSinceEpoch(h.atSec(i) * 1000).year;
      counts[y] = (counts[y] ?? 0) + 1;
    }
    return [
      for (final MapEntry(key: y, value: n) in counts.entries)
        if (n >= minPlaysYear && (y < now.year || (y == now.year && now.month == 12))) WrapMonth.year(y),
    ]..sort((a, b) => b.compareTo(a));
  }

  /// Plays a year needs for its Wrap.
  static const minPlaysYear = 50;

  /// The Wrap of [month], or null when it had too few plays ([minPlays]; [minPlaysSoFar] for the running month).
  /// Pass [now] to get the running month's Wrap up to that moment.
  static WrapData? compute(PlayHistory h, WrapMonth month, {DateTime? now}) {
    final until = now != null && isRunning(month, now) ? now : null;
    final from = month.start.millisecondsSinceEpoch ~/ 1000;
    final to = until != null ? until.millisecondsSinceEpoch ~/ 1000 + 1 : month.end.millisecondsSinceEpoch ~/ 1000;
    final firstOf = List<int>.filled(h.songCount, 1 << 60);
    for (var i = 0; i < h.length; i++) {
      final s = h.songIndex(i);
      if (h.atSec(i) < firstOf[s]) firstOf[s] = h.atSec(i);
    }
    final plays = <(int, SongInfo, int)>[];
    final seenSongs = <int>{};
    for (var i = 0; i < h.length; i++) {
      final at = h.atSec(i);
      if (at >= from && at < to) {
        plays.add((at, h.songInfo(h.songIndex(i)), h.heardSec(i)));
        seenSongs.add(h.songIndex(i));
      }
    }
    final data = fromPlays(
      plays,
      month,
      newSongs: seenSongs.where((s) => firstOf[s] >= from && firstOf[s] < to).length,
      until: until,
    );
    if (data == null || until == null) return data;
    // The streak still going reaches back past the month's start: the whole history up to now counts.
    final upToNow = [
      for (var i = 0; i < h.length; i++)
        if (h.atSec(i) < to) h.atSec(i),
    ];
    final streak = ListeningStreak.compute(upToNow, today: ListeningStreak.dayNumberOf(until));
    return data.withStreakNow(streak.current);
  }

  /// [compute] over plays already limited to [month] ((when in seconds, song, seconds heard)).
  static WrapData? fromPlays(
    List<(int, SongInfo, int)> plays,
    WrapMonth month, {
    required int newSongs,
    DateTime? until,
  }) {
    if (plays.length < (until != null ? minPlaysSoFar : minPlays)) return null;
    final stats = ListeningStats.fromPlays(plays, StatsPeriod.ofYear(month.year), now: month.start, top: 5);
    final artists = {
      for (final p in plays)
        if (ListeningStats.artistOf(p.$2) != 'Unknown artist') ListeningStats.artistOf(p.$2).toLowerCase(),
    };

    final perDay = <DateTime, int>{};
    final perDaySong = <(DateTime, String), (int, int, SongInfo)>{};
    final hourlySec = List<int>.filled(24, 0);
    final genrePlays = <String, int>{};
    final genreSec = <String, int>{};
    var ageWeightedSum = 0.0;
    var ageWeightTotal = 0.0;

    for (final (at, s, heard) in plays) {
      final dt = DateTime.fromMillisecondsSinceEpoch(at * 1000);
      final day = _day(dt);
      perDay[day] = (perDay[day] ?? 0) + heard;
      hourlySec[dt.hour] += heard;
      final old = perDaySong[(day, s.key)];
      perDaySong[(day, s.key)] = ((old?.$1 ?? 0) + 1, (old?.$2 ?? 0) + heard, s);

      final (genre, eraAge) = _classifyGenreAndEra(s);
      genrePlays[genre] = (genrePlays[genre] ?? 0) + 1;
      genreSec[genre] = (genreSec[genre] ?? 0) + heard;
      final w = heard > 0 ? heard.toDouble() : 60.0;
      ageWeightedSum += eraAge * w;
      ageWeightTotal += w;
    }

    final totalPlays = plays.length;
    final sortedGenres = genrePlays.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : (genreSec[b.key] ?? 0).compareTo(genreSec[a.key] ?? 0);
      });
    final topGenres = [
      for (final e in sortedGenres.take(5))
        WrapGenre(
          name: e.key,
          plays: e.value,
          listened: Duration(seconds: genreSec[e.key] ?? 0),
          share: totalPlays > 0 ? e.value / totalPlays : 0,
        ),
    ];

    var peakHour = 0;
    for (var h = 1; h < 24; h++) {
      if (hourlySec[h] > hourlySec[peakHour]) peakHour = h;
    }

    final noveltyRatio = stats.songs > 0 ? (newSongs / stats.songs).clamp(0.0, 1.0) : 0.0;
    final diversityRatio = totalPlays > 0 ? (artists.length / totalPlays).clamp(0.0, 1.0) : 0.0;
    final topArtistShare = stats.topArtists.isNotEmpty && totalPlays > 0
        ? (stats.topArtists.first.plays / totalPlays).clamp(0.0, 1.0)
        : 0.0;

    final listeningAge = _computeListeningAge(
      baseEraAge: ageWeightTotal > 0 ? ageWeightedSum / ageWeightTotal : 23.0,
      noveltyRatio: noveltyRatio,
      diversityRatio: diversityRatio,
      peakHour: peakHour,
      topGenre: topGenres.firstOrNull?.name ?? 'Pop',
    );

    final personality = _computePersonality(
      peakHour: peakHour,
      hourlySeconds: hourlySec,
      noveltyRatio: noveltyRatio,
      diversityRatio: diversityRatio,
      topArtistShare: topArtistShare,
      genreCount: sortedGenres.length,
      topGenre: topGenres.firstOrNull?.name ?? 'Pop',
    );

    final days = perDay.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    final again = perDaySong.entries.toList()
      ..sort((a, b) {
        final c = b.value.$1.compareTo(a.value.$1);
        if (c != 0) return c;
        final byTime = b.value.$2.compareTo(a.value.$2);
        return byTime != 0 ? byTime : a.key.$1.compareTo(b.key.$1);
      });
    final replay = again.first.value.$1 >= 2 ? again.first : null;

    return WrapData(
      month: month,
      listened: stats.listened,
      plays: stats.plays,
      songs: stats.songs,
      artists: artists.length,
      topSongs: stats.topSongs,
      topArtists: stats.topArtists,
      topAlbum: stats.topAlbums.firstOrNull,
      busiestDay: days.first.key,
      busiestDayListened: Duration(seconds: days.first.value),
      mostReplayed: replay?.value.$3,
      mostReplayedCount: replay?.value.$1 ?? 0,
      mostReplayedDay: replay?.key.$1,
      newSongs: newSongs,
      until: until,
      daysListened: perDay.length,
      longestStreak: ListeningStreak.compute([
        for (final (at, _, _) in plays) at,
      ], today: ListeningStreak.dayNumberOf(month.start)).longest,
      topGenres: topGenres,
      listeningAge: listeningAge,
      personality: personality,
      topArtistShare: topArtistShare,
    );
  }

  static final _cjkRe = RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]');
  static final _hangulRe = RegExp(r'[\uAC00-\uD7AF]');
  static final _jpopRe = RegExp(
    r'\b(yoasobi|ado|kenshi yonezu|radwimps|vestia zeta|hololive|kobo kanaeru|suisei|eve|lisa|vaundy|fujii kaze|aimyon|official hige|king gnu|aimer|milet|mrs\.?\s*green apple|natori|imase|creepy nuts|yorushika|zutomayo|kenshi|babymetal|one ok rock|anime|opening|ending)\b',
    caseSensitive: false,
  );
  static final _kpopRe = RegExp(
    r'\b(newjeans|bts|blackpink|twice|aespa|ive|le sserafim|seventeen|stray kids|exo|nct|illit|day6|red velvet|txt|enhypen|itzy|g-idle|babymonster|jungkook|jimin|taeyeon|iu)\b',
    caseSensitive: false,
  );
  static final _indoRe = RegExp(
    r'(\.feast|\bhindia\b|\bnadin amizah\b|\bpamungkas\b|\btulus\b|\bbernadya\b|\bjuicy luicy\b|\breality club\b|\bperunggu\b|\bsal priadi\b|\bmahalini\b|\btiara andini\b|\blyodra\b|\brizky febian\b|\bsheila on 7\b|\bdewa 19\b|\bpayung teduh\b|\bfourtwnty\b|\befek rumah kaca\b|\bbarasuara\b|\blomba sihir\b|\bfeby putri\b|\bfiersa besari\b|\bbudi doremi\b|\bdenny caknan\b|\baku\b|\bkamu\b|\bcinta\b|\brindu\b|\bhati\b|\bsenja\b|\bhujan\b|\bmalam\b|\bterakhir\b|\bselamanya\b|\btak\b|\buntuk\b|\bjangan\b)',
    caseSensitive: false,
  );
  static final _rockAltRe = RegExp(
    r'\b(arctic monkeys|radiohead|oasis|coldplay|linkin park|green day|my chemical romance|nirvana|paramore|the 1975|the strokes|bring me the horizon|queen|metallica|muse|gorillaz|tame impala|djo|cigarettes after sex|rex orange county|clairo|beabadoobee|mac demarco|men i trust|pink floyd|beatles|led zeppelin|rock|punk|metal|grunge)\b',
    caseSensitive: false,
  );
  static final _rnbDreamRe = RegExp(
    r'\b(frank ocean|sza|the weeknd|daniel caesar|keshi|joji|niki|rich brian|dhruv|giveon|brent faiyaz|laufey|bruno major|jeremy zuker|jeremy zucker|malcolm todd|wave to earth|ricky montgomery|jvke|billie eilish|lana del rey|mitski|r&b|soul|jazz)\b',
    caseSensitive: false,
  );
  static final _hiphopRe = RegExp(
    r'\b(kendrick lamar|drake|travis scott|kanye west|tyler,?\s*the creator|eminem|metro boomin|playboi carti|21 savage|j\.?\s*cole|post malone|future|lil |young thug|rap|hip[\s-]?hop|freestyle|cypher)\b',
    caseSensitive: false,
  );
  static final _edmRe = RegExp(
    r'\b(avicii|martin garrix|daft punk|alan walker|marshmello|calvin harris|kygo|illenium|porter robinson|fred again|skrillex|phonk|sped up|slowed|synthwave|remix|edm|house|techno|dubstep)\b',
    caseSensitive: false,
  );
  static final _lofiOstRe = RegExp(
    r'\b(lo[\s-]?fi|chillhop|soundtrack|ost|piano|instrumental|ambient|study beats|sleep|ghibli|hans zimmer|acoustic)\b',
    caseSensitive: false,
  );
  static final _classicEraRe = RegExp(
    r'\b(queen|beatles|pink floyd|led zeppelin|nirvana|oasis|dewa 19|sheila on 7|michael jackson|elton john|fleetwood mac|abba|metallica|guns n|bon jovi|linkin park|coldplay|radiohead)\b',
    caseSensitive: false,
  );

  static (String, double) _classifyGenreAndEra(SongInfo s) {
    final hay = '${s.artist} ${s.title} ${s.album ?? ''}';
    final classic = _classicEraRe.hasMatch(hay);
    if (_cjkRe.hasMatch(hay) || _jpopRe.hasMatch(hay)) {
      return ('J-Pop & Anime', classic ? 28.0 : 20.5);
    }
    if (_hangulRe.hasMatch(hay) || _kpopRe.hasMatch(hay)) {
      return ('K-Pop', 19.5);
    }
    if (_indoRe.hasMatch(hay)) {
      return ('Indo Indie & Pop', classic ? 31.0 : 22.0);
    }
    if (_lofiOstRe.hasMatch(hay)) {
      return ('Lo-Fi & OST', 25.0);
    }
    if (_edmRe.hasMatch(hay)) {
      return ('Electronic & EDM', 21.0);
    }
    if (_hiphopRe.hasMatch(hay)) {
      return ('Hip-Hop & Rap', classic ? 32.0 : 22.5);
    }
    if (_rnbDreamRe.hasMatch(hay)) {
      return ('R&B & Dream Pop', 23.0);
    }
    if (_rockAltRe.hasMatch(hay)) {
      return ('Indie & Alt Rock', classic ? 35.0 : 24.5);
    }
    return ('Pop', classic ? 34.0 : 23.5);
  }

  static WrapListeningAge _computeListeningAge({
    required double baseEraAge,
    required double noveltyRatio,
    required double diversityRatio,
    required int peakHour,
    required String topGenre,
  }) {
    var age = baseEraAge;
    // High discovery skews younger; high repeat loyalty skews classic.
    age += (0.45 - noveltyRatio) * 8.0;
    // Late-night sessions skew slightly younger; early morning skews classic.
    if (peakHour >= 22 || peakHour <= 3) {
      age -= 1.8;
    } else if (peakHour >= 6 && peakHour <= 10) {
      age += 2.5;
    }
    if (diversityRatio > 0.45) age -= 1.0;

    final rounded = age.round().clamp(16, 56);
    final era = switch (rounded) {
      <= 21 => '2020s Gen-Z Pulse',
      <= 26 => 'Late-2010s Indie Soul',
      <= 32 => '2010s Golden Era',
      <= 40 => '2000s Classic Throwback',
      _ => 'Timeless Old Soul',
    };
    final hourLabel = _formatHour(peakHour);
    final pctNew = (noveltyRatio * 100).round();
    final tagline = 'Driven by $topGenre, $pctNew% fresh tracks, and peak energy around $hourLabel.';
    return WrapListeningAge(age: rounded, era: era, tagline: tagline);
  }

  static WrapPersonality _computePersonality({
    required int peakHour,
    required List<int> hourlySeconds,
    required double noveltyRatio,
    required double diversityRatio,
    required double topArtistShare,
    required int genreCount,
    required String topGenre,
  }) {
    final isNightOwl = peakHour >= 22 || peakHour <= 3;
    final isMorning = peakHour >= 5 && peakHour <= 11;
    final isExplorer = noveltyRatio >= 0.45 || diversityRatio >= 0.40;
    final isLoyalist = topArtistShare >= 0.25;

    final String title;
    final String subtitle;
    final List<int> auraColors;
    if (isNightOwl && isExplorer) {
      title = 'The Midnight Explorer';
      subtitle = 'You come alive after dark, hunting fresh $topGenre gems while the rest of the world sleeps.';
      auraColors = const [0xFF7C4DFF, 0xFF00E5FF];
    } else if (isNightOwl) {
      title = 'The Velvet Night Owl';
      subtitle = 'Late-night atmosphere is your sanctuary—deep $topGenre sessions on repeat past midnight.';
      auraColors = const [0xFF651FFF, 0xFFFF4081];
    } else if (isLoyalist) {
      title = 'The Devoted Superfan';
      subtitle = 'When an artist clicks with you, you go all in—no skips, pure loyalty, maximum replay value.';
      auraColors = const [0xFFFF5252, 0xFFFFAB40];
    } else if (isMorning) {
      title = 'The Morning Ritualist';
      subtitle = 'You set the tone before noon, fueling every morning with crisp $topGenre rhythms.';
      auraColors = const [0xFFFFD740, 0xFFFF6E40];
    } else if (genreCount >= 4 && isExplorer) {
      title = 'The Sonic Nomad';
      subtitle = 'No single box can hold your queue—you surf effortlessly across $genreCount distinct worlds.';
      auraColors = const [0xFF00E676, 0xFF2979FF];
    } else {
      title = 'The Golden Hour Dreamer';
      subtitle = 'Balanced, curated, and deeply vibey—your $topGenre rotation turns ordinary hours into cinema.';
      auraColors = const [0xFFE040FB, 0xFFFFAB40];
    }

    final traits = <String>[
      if (isNightOwl) 'Night Owl' else if (isMorning) 'Early Bird' else 'Golden Hour',
      if (isExplorer) 'Taste Explorer' else 'Comfort Loyalist',
      if (genreCount >= 4) 'Genre Hopper' else '$topGenre Core',
    ];

    return WrapPersonality(
      title: title,
      subtitle: subtitle,
      traits: traits,
      auraColors: auraColors,
      peakHour: peakHour,
      hourlySeconds: hourlySeconds,
    );
  }

  static String _formatHour(int h) {
    final normalized = h % 24;
    if (normalized == 0) return '12 AM';
    if (normalized < 12) return '$normalized AM';
    if (normalized == 12) return '12 PM';
    return '${normalized - 12} PM';
  }

  /// The finished months with a Wrap to look back on as of [now]: enough plays ([minPlays]), newest first. The
  /// running month is not here; its Wrap "so far" comes from [compute] with [now].
  static List<WrapMonth> available(PlayHistory h, {required DateTime now}) {
    final counts = <WrapMonth, int>{};
    for (var i = 0; i < h.length; i++) {
      final m = WrapMonth.of(DateTime.fromMillisecondsSinceEpoch(h.atSec(i) * 1000));
      counts[m] = (counts[m] ?? 0) + 1;
    }
    final current = WrapMonth.of(now);
    return [
      for (final e in counts.entries)
        if (e.value >= minPlays && e.key.compareTo(current) < 0) e.key,
    ]..sort((a, b) => b.compareTo(a));
  }

  /// The next 1st of a month, 10:00 local, that is still ahead of [now].
  static DateTime nextRelease(DateTime now) {
    final thisMonth = DateTime(now.year, now.month, 1, 10);
    return now.isBefore(thisMonth) ? thisMonth : DateTime(now.year, now.month + 1, 1, 10);
  }

  /// Which month to announce now, or null. [lastNotified] is the latest month already announced: a month is never
  /// announced twice, nor one older than that.
  static WrapMonth? dueNotice({
    required bool enabled,
    required List<WrapMonth> available,
    required WrapMonth? lastNotified,
    required DateTime now,
  }) {
    if (!enabled) return null;
    final previous = WrapMonth.of(now).previous;
    if (!available.contains(previous)) return null;
    if (lastNotified != null && lastNotified.compareTo(previous) >= 0) return null;
    return previous;
  }
}
