// StreamAudioSource/Response are just_audio's documented way to feed custom byte streams;
// they are flagged experimental but stable across 0.9-0.10.
// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../platform/network.dart';
import 'audio_stream_cache.dart';
import 'connection.dart';
import 'data_usage.dart';
import 'hedged.dart';
import 'playback_log.dart';
import 'kept_audio.dart';
import 'youtube_importer.dart';
import 'youtube_stream.dart';
import 'ytdlp.dart';
import 'cache_policy.dart';

/// How a YouTube song is being streamed, for Detail stats.
class StreamStats {
  /// What YouTube serves for it (null until resolved).
  ResolvedAudio? stream;

  /// Bytes received from YouTube for this song so far, the preloaded start included.
  int received = 0;

  /// Speed of the latest request, in bits per second. Time spent waiting for
  /// the player to read is left out, so this is the connection's speed.
  double? bitsPerSecond;

  void _count(int bytes, Duration took) {
    // A short read (the end of the file, a seek) says little about the connection.
    if (bytes >= 64 << 10 && took > Duration.zero) bitsPerSecond = bytes * 8 / (took.inMicroseconds / 1e6);
  }
}

/// Streams a YouTube video's audio track without downloading it first.
///
/// Stream URLs expire after a few hours, so nothing is resolved until the
/// player actually asks for bytes; a whole playlist can be queued up front.
/// Byte ranges are fetched in chunks because googlevideo rejects very large
/// single ranges.
class YoutubeAudioSource extends StreamAudioSource {
  YoutubeAudioSource(
    this.videoId, {
    required this.yt,
    this.aac = false,
    super.tag,
    this.client,
    this.resolveAudio,
    this.cacheAudio = true,
  });

  @visibleForTesting
  final http.Client? client;
  @visibleForTesting
  final Future<ResolvedAudio> Function()? resolveAudio;

  final bool cacheAudio;
  static final _cache = AudioStreamCache<ResolvedAudio>()..onComplete = _keepWhole;
  static void setCacheBudget(int bytes) => _cache.maxBytes = bytes;

  /// Songs downloaded whole, kept between sessions: one heard again plays from disk, without a lookup or the network.
  /// Off in tests, which would otherwise find each other's songs on the next run.
  static final kept = KeptAudio()..maxBytes = Platform.environment.containsKey('FLUTTER_TEST') ? 0 : 512 << 20;

  /// A song downloaded whole is kept for next time, on Wi-Fi and while the phone has room ([CachePolicy]).
  static void _keepWhole(String key, CachedAudio<ResolvedAudio> entry) {
    final policy = CachePolicy.instance;
    if (!policy.keepsSongs) return;
    policy
        .refreshFree()
        .then((_) => policy.keepsSongs ? kept.keep(key, entry.file, _keptMeta(entry.metadata, entry.length)) : null)
        .ignore();
  }

  static Map<String, dynamic> _keptMeta(ResolvedAudio r, int size) => {
    'size': size,
    'formatId': r.formatId,
    'ext': r.ext,
    'codec': r.codec,
    'kbps': r.kbps,
    'via': r.via,
    'loudness': r.loudness,
    'loudnessTarget': r.loudnessTarget,
    'url': r.url.toString(),
  };

  /// Downloads [videoId] whole into [kept] (Get ready for offline), apart from the player's own cache: true once it
  /// is kept, false when it already was or there is no room for songs. Throws when the download fails.
  static Future<bool> keepWhole(String videoId, {required YoutubeExplode yt}) async {
    await kept.warm();
    if (kept.maxBytes <= 0 || kept.fileOf(videoId) != null || CachePolicy.instance.lowSpace) return false;
    final source = YoutubeAudioSource(videoId, yt: yt);
    final info = await source._resolve();
    final size = info.size!;
    final dir = await Directory.systemTemp.createTemp('riflay-offline-');
    try {
      final file = File('${dir.path}${Platform.pathSeparator}song');
      final sink = file.openWrite();
      try {
        await sink.addStream(source._ranged(info, 0, size, size));
      } finally {
        await sink.close();
      }
      if (await file.length() != size) throw const HttpException('The song ended early');
      await kept.keep(videoId, file, _keptMeta(info, size));
      return kept.fileOf(videoId) != null;
    } finally {
      dir.delete(recursive: true).ignore();
    }
  }

  static ResolvedAudio _keptInfo(Map<String, dynamic> m) => ResolvedAudio(
    // Long expired: only asked for again (a fresh lookup) if the file can't be read.
    url: Uri.parse(m['url'] as String),
    formatId: m['formatId'] as String,
    ext: m['ext'] as String,
    codec: m['codec'] as String,
    kbps: m['kbps'] as int?,
    size: m['size'] as int,
    resolvedAt: DateTime(0),
    via: 'kept',
    loudness: (m['loudness'] as num?)?.toDouble(),
    loudnessTarget: (m['loudnessTarget'] as num?)?.toDouble(),
  );

  static String _key(String id, bool aac) => aac ? 'aac:$id' : id;
  static void retainCache(Set<String> ids) => _cache.retain({
    for (final id in ids) ...[id, 'aac:$id'],
  });
  static Future<void> clearCache() => _cache.clear();

  /// Forgets [videoId]'s looked-up stream (its link may have expired), so playing it again resolves a new one.
  static void forget(String videoId) {
    _cache.forget(videoId);
    _cache.forget('aac:$videoId');
    _fresh
      ..remove(videoId)
      ..remove('aac:$videoId');
  }

  /// The newest working URL of a song whose first one was replaced mid-song: a download that resumes (or a seek
  /// past the cached bytes) starts from it rather than from the link that already failed.
  static final _fresh = <String, Uri>{};

  /// Session folders that earlier runs left (the app ended without closing the player: the system closed it, or an
  /// alarm's engine went) are deleted, and the kept songs listed. Once, a while after the app opened, one folder at
  /// a time with a pause between, so a slow phone's start and its first song never wait on the disk. A folder used
  /// in the last hour is left: another Riflay window (desktop) may still be playing from it.
  static Future<void> tidyUp({Duration after = const Duration(seconds: 30)}) async {
    if (Platform.environment.containsKey('FLUTTER_TEST') && after > Duration.zero) return;
    await Future<void>.delayed(after);
    await kept.warm();
    try {
      final mine = await cacheFolder();
      final temp = await getTemporaryDirectory();
      final old = DateTime.now().subtract(const Duration(hours: 1));
      await for (final e in temp.list()) {
        if (e is! Directory ||
            e.path == mine ||
            !e.path.split(Platform.pathSeparator).last.startsWith('riflay-stream-')) {
          continue;
        }
        if ((await e.stat()).modified.isAfter(old)) continue;
        try {
          await e.delete(recursive: true);
        } catch (_) {
          // A file still open (Windows): next time.
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    } catch (e) {
      debugPrint('Stream cache tidy-up: $e');
    }
  }

  /// This session's folder of streamed songs, which Clear cache leaves to the player.
  static Future<String?> cacheFolder() => _cache.folderPath();
  @visibleForTesting
  static bool cacheCompleteFor(String id) => _cache.find(id)?.complete ?? false;

  /// Whether [videoId] has a complete cached audio file on disk playable without internet.
  static bool isCachedOffline(String videoId) => cachedFilePath(videoId) != null;

  /// Path to [videoId]'s complete cached audio file on disk, or null if not fully cached yet.
  static String? cachedFilePath(String videoId) {
    for (final key in [videoId, 'aac:$videoId']) {
      final entry = _cache.find(key);
      if (entry != null && entry.complete && entry.file.existsSync()) return entry.file.path;
      if (kept.fileOf(key) case final file?) return file.path;
    }
    return null;
  }

  /// All YouTube video IDs whose audio is completely cached on disk right now.
  static Set<String> cachedVideoIds() => {
    for (final key in [..._cache.completedKeys, ...kept.keys]) key.startsWith('aac:') ? key.substring(4) : key,
  };

  /// Total bytes of complete cached YouTube audio files currently on disk (a song both kept and in this session's
  /// folder counted once).
  static int cachedBytes() => kept.bytes + _cache.completedBytesWhere((key) => kept.fileOf(key) == null);

  static const _chunkSize = 1 << 20;
  static const _maxFailedAttempts = 6;

  /// The chunks ahead wait until this much of the first one is here (about 13 s of sound): on a weak signal they took
  /// most of the connection from the very bytes the song was starting with.
  static const _aheadAfter = 256 << 10;

  /// The next song is looked up once this much of the playing one is here (about 3 s of sound).
  static const _startedAfter = 64 << 10;

  static final _preloads = <String, Future<void>>{};

  static final _stats = <String, StreamStats>{};

  /// How [videoId] is being streamed, if it has been this session.
  static StreamStats? statsOf(String videoId) => _stats[videoId];

  static StreamStats _statsFor(String videoId) {
    final s = _stats.remove(videoId) ?? StreamStats();
    _stats[videoId] = s; // newest last
    while (_stats.length > 8) {
      _stats.remove(_stats.keys.first);
    }
    return s;
  }

  /// Start one temporary background download of the next song. Playback reads
  /// that same growing file, so prefetch and playback never download it twice.
  /// [after] is the song being played: this one waits until that has a start on it ([_started]).
  static Future<void> preload(String videoId, {required YoutubeExplode yt, String? after}) {
    if (_cache.find(videoId) != null) return Future.value();
    return _preloads[videoId] ??=
        () async {
          if (after != null) await _started(after);
          await YoutubeAudioSource(videoId, yt: yt)._entry();
        }().whenComplete(() {
          _preloads.remove(videoId);
        });
  }

  /// Waits until [videoId] has enough sound to play on from ([_startedAfter]), so the next song's lookup doesn't take
  /// the open connection, and its download the bandwidth, from a song still starting. At most 20 s: a song too big
  /// for the cache, or one that failed, never gets there.
  static Future<void> _started(String videoId) async {
    // shortcut: looks ten times a second rather than being woken by the download; it is over within a second or so.
    for (var n = 0; n < 200; n++) {
      if (_cache.find(videoId) case final entry? when entry.complete || entry.available >= _startedAfter) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Looks the stream's address up and connects to its server without fetching any sound, so Play on it only has to
  /// ask for the bytes.
  Future<void> lookUp() async {
    await kept.warm();
    if (kept.fileOf(_key(videoId, aac)) != null) return;
    final info = await YoutubeStream.resolve(videoId, aac: aac);
    await _http.head(info.url).timeout(const Duration(seconds: 15));
  }

  Future<CachedAudio<ResolvedAudio>?> _entry() async {
    final key = _key(videoId, aac);
    if (_cache.find(key) case final entry?) return entry;
    if (await kept.find(key) case (final file, final meta)?) {
      final info = _keptInfo(meta);
      // Volume leveling reads YouTube's loudness from here, as for a song looked up.
      _statsFor(videoId).stream = info;
      _resolved.add(videoId);
      DataUsage.instance.played(info.size!);
      return _cache.adopt(key, file, info.size!, info);
    }
    final info = await _resolve();
    if (info.size == null) return null;
    try {
      return await _cache.open(
        key,
        metadata: info,
        length: info.size!,
        download: (cancelled, from) => _ranged(
          info,
          from,
          info.size!,
          info.size!,
          aborted: cancelled,
          waitTurn: () => _cache.turnOf(key, cancelled),
        ),
      );
    } on FileSystemException catch (e) {
      debugPrint('Temporary audio cache unavailable: $e');
      return null;
    }
  }

  final String videoId;
  final YoutubeExplode yt;

  /// AAC instead of Opus (casting: most network players can't decode Opus).
  final bool aac;

  /// One connection pool for every song, not one per queued song that was
  /// never closed: a whole playlist is queued at once.
  static final _http = lingeringClient();

  /// YouTube's player API (yt-dlp on desktop if refused), with
  /// youtube_explode as a last resort on phones. Always has a size.
  Future<ResolvedAudio> _resolve() async {
    final r = _statsFor(videoId).stream = await (resolveAudio?.call() ?? _find());
    _resolved.add(videoId);
    return r;
  }

  static final _resolved = StreamController<String>.broadcast();

  /// A video whose stream (and with it YouTube's loudness for it) was just looked up.
  static Stream<String> get resolved => _resolved.stream;

  /// Volume leveling's gain for [videoId] (dB, ReplayGain's −18 LUFS reference) from YouTube's own loudness
  /// measurement, once its stream has been looked up; null before, or when YouTube gave none.
  static double? gainOf(String videoId) => switch (_stats[videoId]?.stream?.loudness) {
    final lufs? => (-18 - lufs).clamp(-24.0, 12.0),
    null => null,
  };

  Future<ResolvedAudio> _find() async {
    try {
      final r = await YoutubeStream.best(videoId, aac: aac);
      if ((r.size ?? 0) > 0) return r;
      // Some valid streams omit clen/contentLength in metadata: probe Content-Length via HEAD before giving up.
      try {
        final head = await _http.head(r.url).timeout(const Duration(seconds: 6));
        final probed = int.tryParse(head.headers['content-length'] ?? '');
        if (probed != null && probed > 0) {
          return ResolvedAudio(
            url: r.url,
            formatId: r.formatId,
            ext: r.ext,
            codec: r.codec,
            kbps: r.kbps,
            size: probed,
            resolvedAt: r.resolvedAt,
            via: r.via,
            loudness: r.loudness,
            loudnessTarget: r.loudnessTarget,
          );
        }
      } catch (_) {}
      debugPrint('YouTube stream size unknown for $videoId, trying youtube_explode');
    } catch (e) {
      debugPrint('YouTube stream lookup failed for $videoId, trying youtube_explode: $e');
    }
    final manifest = await yt.videos.streams.getManifest(videoId).timeout(const Duration(seconds: 20));
    final best = YoutubeImporter.pickBestAudio(manifest.audioOnly, aacOnly: aac);
    if (best == null) throw StateError('No audio stream for $videoId');
    return ResolvedAudio(
      url: best.url,
      formatId: '${best.tag}',
      ext: best.container == StreamContainer.webM ? 'webm' : 'm4a',
      codec: best.audioCodec,
      kbps: best.bitrate.kiloBitsPerSecond.round(),
      size: best.size.totalBytes,
      resolvedAt: DateTime.now(),
      via: 'youtube_explode',
    );
  }

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final clock = Stopwatch()..start();
    final cached = cacheAudio ? await _entry() : null;
    final info = cached?.metadata ?? await _resolve();
    // Where a slow start went, in the log.
    if ((start ?? 0) == 0) debugPrint('Song start: $videoId address after ${clock.elapsedMilliseconds} ms');
    final total = info.size!;
    final from = start ?? 0;
    final to = (end ?? total).clamp(from, total);
    return StreamAudioResponse(
      sourceLength: total,
      contentLength: to - from,
      offset: from,
      contentType: info.mimeType,
      stream: cached != null && (cached.complete || from <= cached.available + _chunkSize)
          ? _fromCache(cached, info, from, to, total)
          : _ranged(info, from, to, total),
    );
  }

  Stream<List<int>> _fromCache(
    CachedAudio<ResolvedAudio> cached,
    ResolvedAudio info,
    int from,
    int to,
    int total,
  ) async* {
    var position = from;
    try {
      await for (final bytes in cached.read(from, to)) {
        position += bytes.length;
        yield bytes;
      }
    } on FileSystemException catch (e) {
      debugPrint('Audio cache read failed; resuming from network: $e');
      yield* _ranged(info, position, to, total);
    }
  }

  Future<http.StreamedResponse> _send(Uri uri, StreamCancellation cancel, {String? range, http.Client? on}) async {
    final timeout = Completer<void>();
    final abort = Future.any([cancel.whenCancelled, timeout.future]);
    final request = http.AbortableRequest('GET', uri, abortTrigger: abort);
    if (range != null) request.headers['Range'] = range;
    return (client ?? on ?? _http)
        .send(request)
        .timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            if (!timeout.isCompleted) timeout.complete();
            throw TimeoutException('Timed out waiting for audio headers');
          },
        );
  }

  /// just_audio's proxy drops stream errors without a word (playback just
  /// stops), so say what went wrong here.
  Stream<List<int>> _ranged(
    ResolvedAudio info,
    int from,
    int to,
    int total, {
    Future<void>? aborted,
    Future<void> Function()? waitTurn,
  }) => cancellableAudio((cancel) async* {
    aborted?.then((_) => cancel.cancel());
    try {
      yield* _fetchRange(info, from, to, total, cancel, waitTurn: waitTurn);
    } catch (e) {
      debugPrint('Audio stream failed: $videoId: ${e is http.ClientException ? e.message : e.runtimeType}');
      rethrow;
    }
  });

  /// How many chunks after the one streaming in are fetched at the same time, like a download manager's
  /// connections. One connection to googlevideo waits for each chunk's first byte and is held to about the song's
  /// own speed; a few side by side fill a song several times faster: 4 on Wi-Fi, 2 on mobile data, 1 with Data saver.
  static int get parallelChunks =>
      debugParallelChunks ?? (YoutubeStream.saver ? 1 : (Connection.instance.cellularOnly ? 2 : 4));
  @visibleForTesting
  static int? debugParallelChunks;

  Stream<List<int>> _fetchRange(
    ResolvedAudio info,
    int from,
    int to,
    int total,
    StreamCancellation cancel, {
    Future<void> Function()? waitTurn,
  }) async* {
    final key = _key(videoId, aac);
    var source = _fresh[key] ?? info.url;
    var retried = false;
    var refreshedForStall = false;
    // A fresh link of the same encoding, or an error that says why there is none.
    Future<void> refresh() async {
      YoutubeStream.invalidateEverywhere(videoId);
      final ResolvedAudio refreshed;
      try {
        refreshed = await _resolve();
      } catch (_) {
        throw http.ClientException('Temporary failure refreshing the stream URL', source);
      }
      // Resuming a different encoding mid-file corrupts the decoder's stream.
      if (refreshed.size != total || refreshed.formatId != info.formatId || refreshed.ext != info.ext) {
        throw const HttpException('The audio format changed while resuming');
      }
      source = _fresh[key] = refreshed.url;
    }

    var pos = from;
    var dropped = 0;
    final stats = _statsFor(videoId);

    // Whole chunks fetched ahead, by first byte. One that fails is null: the chunk is then streamed as usual, with
    // its retries and link refresh, so a side connection can only save time, never lose or reorder bytes.
    final ahead = <int, Future<List<int>?>>{};
    Future<List<int>?> whole(int at, int end) async {
      try {
        final res = await _send(source, cancel, range: 'bytes=$at-$end');
        final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(res.headers['content-range'] ?? '');
        if (res.statusCode != 206 ||
            range == null ||
            int.parse(range[1]!) != at ||
            int.parse(range[2]!) != end ||
            int.parse(range[3]!) != total) {
          await res.stream.drain<void>();
          return null;
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in res.stream.timeout(const Duration(seconds: 10))) {
          bytes.add(chunk);
          if (bytes.length > end + 1 - at) return null;
        }
        return bytes.length == end + 1 - at ? bytes.takeBytes() : null;
      } catch (_) {
        return null;
      }
    }

    void fetchAhead(int at) {
      for (var n = 0; n < parallelChunks && at < to; n++, at += _chunkSize) {
        ahead[at] ??= whole(at, (at + _chunkSize).clamp(0, to) - 1);
      }
    }

    while (pos < to && !cancel.cancelled) {
      final last = (pos + _chunkSize).clamp(0, to) - 1;
      final before = pos;
      try {
        // A prefetch waits while the song being played still downloads: that one gets the connection first.
        await waitTurn?.call();
        if (cancel.cancelled) return;
        if (ahead.remove(pos) case final next?) {
          final bytes = await next;
          if (bytes != null && !cancel.cancelled) {
            stats.received += bytes.length;
            DataUsage.instance.streamed(bytes.length);
            pos += bytes.length;
            dropped = 0;
            fetchAhead(pos);
            yield bytes;
            continue;
          }
        }
        // Chunks ahead that no longer line up (a short response resumed mid-chunk) are let go.
        // shortcut: their requests run to the end unread; bounded by parallelChunks, fine at 1 MiB each.
        if (ahead.keys.any((at) => (at - pos) % _chunkSize != 0 || at < pos)) ahead.clear();
        // Runs only while waiting for the network, not while the player isn't reading.
        final took = Stopwatch()..start();
        var got = 0;
        // Nothing to play yet: a connection that stays silent gets another beside it, not its whole timeout.
        final opening = pos == from;
        final res = opening
            ? await hedged(
                (attempt) => _send(source, cancel, range: 'bytes=$pos-$last', on: attempt == 0 ? null : http.Client()),
                retryFailed: false,
                unused: (late) => late.stream.listen(null, onError: (_) {}).cancel().ignore(),
              )
            : await _send(source, cancel, range: 'bytes=$pos-$last');
        if (from == 0 && opening) {
          debugPrint('Song start: $videoId server answered after ${took.elapsedMilliseconds} ms');
        }
        if (res.statusCode != 200 && res.statusCode != 206) {
          await res.stream.drain<void>();
          if (res.statusCode == 408 || res.statusCode == 429 || res.statusCode >= 500) {
            PlaybackLog.instance.add(videoId, PlaybackProblem.serverBusy);
            throw http.ClientException('Temporary server response ${res.statusCode}', source);
          }
          // Usually an expired or throttled URL: resolve a fresh one and retry once.
          PlaybackLog.instance.add(videoId, PlaybackProblem.linkRefused);
          if (!retried) {
            retried = true;
            try {
              await refresh();
            } on http.ClientException {
              retried = false;
              rethrow;
            }
            continue;
          }
          throw http.ClientException('HTTP ${res.statusCode}: YouTube rejected the refreshed audio stream', source);
        }
        if (res.statusCode == 206) {
          final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(res.headers['content-range'] ?? '');
          if (range == null ||
              int.parse(range[1]!) != pos ||
              int.parse(range[3]!) != total ||
              int.parse(range[2]!) < pos ||
              int.parse(range[2]!) >= total) {
            await res.stream.drain<void>();
            throw const HttpException('The server returned a different byte range');
          }
        }
        // A 200 response ignores Range and starts at byte zero. Discard its
        // prefix and stop at the requested end, rather than duplicate audio.
        var discard = res.statusCode == 200 ? pos : 0;
        // A connection that stops sending is dropped soon enough to resume before the player's read-ahead runs out.
        // Sooner still while there is hardly any.
        await for (final bytes in res.stream.timeout(Duration(seconds: opening ? 4 : 10))) {
          if (discard >= bytes.length) {
            discard -= bytes.length;
            continue;
          }
          final begin = discard;
          discard = 0;
          final length = (bytes.length - begin).clamp(0, last + 1 - pos);
          if (length == 0) break;
          final chunk = begin == 0 && length == bytes.length ? bytes : bytes.sublist(begin, begin + length);
          got += length;
          stats.received += length;
          DataUsage.instance.streamed(length);
          pos += length;
          if (res.statusCode == 206 && (pos - from >= _aheadAfter || pos > last)) fetchAhead(last + 1);
          took.stop();
          yield chunk;
          took.start();
          if (pos > last) break;
        }
        stats._count(got, took.elapsed);
        // A response can end cleanly before the range is complete. Resume at
        // the last byte actually delivered; jumping to last + 1 drops audio.
        if (got == 0) throw http.ClientException('Empty audio response', source);
        dropped = 0;
        retried = false;
        refreshedForStall = false;
      } catch (e) {
        if (cancel.cancelled) return;
        if (e is http.ClientException && e.message.startsWith('HTTP ')) rethrow;
        if (e is! http.ClientException && e is! SocketException && e is! TimeoutException) rethrow;
        // Only consecutive attempts with no progress exhaust the retry budget.
        // Several short-lived connections can still deliver the complete song.
        if (pos > before) dropped = 0;
        dropped++;
        PlaybackLog.instance.add(videoId, PlaybackProblem.noData);
        if (dropped >= _maxFailedAttempts) {
          throw http.ClientException('Audio connection failed after $dropped attempts without receiving data', source);
        }
        // Twice in a row with nothing: the link itself may be throttled or dying without saying so (googlevideo
        // can hold a connection open and send nothing). A new one, once per stall, before backing off further.
        if (dropped == 2 && !refreshedForStall) {
          refreshedForStall = true;
          try {
            await refresh();
          } on http.ClientException {
            // Still offline: the backoff below waits for it.
          }
        }
        final delay = Duration(milliseconds: (300 * (1 << dropped.clamp(0, 5))).clamp(300, 8000));
        debugPrint(
          'Audio reconnect: $videoId at byte $pos (attempt $dropped): ${e is http.ClientException ? e.message : e.runtimeType}',
        );
        await cancel.wait(delay);
      }
    }
  }
}
