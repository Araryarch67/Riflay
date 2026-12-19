import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// A cancellation signal shared by a reader, its retries and HTTP requests.
class StreamCancellation {
  final _done = Completer<void>();
  bool get cancelled => _done.isCompleted;
  Future<void> get whenCancelled => _done.future;
  void cancel() {
    if (!cancelled) _done.complete();
  }

  Future<void> wait(Duration delay) async {
    final wake = Completer<void>();
    final timer = Timer(delay, wake.complete);
    try {
      await Future.any([wake.future, whenCancelled]);
    } finally {
      timer.cancel();
    }
  }
}

/// Unlike an async* awaiting a retry, this cancels immediately when its reader leaves.
Stream<List<int>> cancellableAudio(Stream<List<int>> Function(StreamCancellation) create) {
  final cancellation = StreamCancellation();
  StreamSubscription<List<int>>? subscription;
  var finished = false;
  late final StreamController<List<int>> output;
  output = StreamController<List<int>>(
    onListen: () {
      subscription = create(cancellation).listen(
        output.add,
        onError: output.addError,
        onDone: () {
          finished = true;
          // Release abort/wait callbacks even when playback consumed the whole
          // stream and never explicitly cancelled its subscription.
          cancellation.cancel();
          output.close();
        },
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () {
      cancellation.cancel();
      return finished ? null : subscription?.cancel();
    },
  );
  return output.stream;
}

/// Session-only disk cache. One download feeds every reader; only complete-file
/// prefixes are exposed, so a network interruption stays buffering, not EOF.
class AudioStreamCache<T> {
  AudioStreamCache({this.maxBytes = 64 << 20, this.maxSongBytes = 32 << 20, Future<Directory> Function()? directory})
    : _directory = directory ?? _temporary;
  int maxBytes;
  final int maxSongBytes;
  final Future<Directory> Function() _directory;
  Future<Directory>? _folder;
  final _entries = <String, CachedAudio<T>>{};
  final _opening = <String, Future<CachedAudio<T>?>>{};
  final _all = <CachedAudio<T>>{};
  Set<String>? _wanted;
  int _serial = 0;
  int _reserved = 0;

  static Future<Directory> _temporary() async =>
      Directory((await getTemporaryDirectory()).path).createTemp('riflay-stream-');

  /// Keys whose cached audio file is complete on disk and playable without internet.
  Iterable<String> get completedKeys => [
    for (final e in _entries.entries)
      if (e.value.complete) e.key,
  ];

  /// Total bytes of complete cached audio files currently on disk.
  int get completedBytes => completedBytesWhere((_) => true);

  /// [completedBytes] of the keys [include] takes; a song kept elsewhere ([adopt]) is not this cache's.
  int completedBytesWhere(bool Function(String key) include) => _entries.entries.fold<int>(
    0,
    (sum, e) => e.value.complete && !e.value._adopted && include(e.key) ? sum + e.value.length : sum,
  );

  /// The folder this session's songs are in, once one was opened.
  Future<String?> folderPath() async => (await _folder)?.path;

  CachedAudio<T>? find(String key) {
    final entry = _entries[key];
    if (entry == null || entry._error == null) return entry;
    // A download that ran out of reconnects (a long outage) picks up where its bytes end; one whose bytes can't be
    // trusted (too long, the format changed) is dropped, so it never feeds the player again.
    if (entry._revive()) return entry;
    forget(key);
    return null;
  }

  /// Told each time a song's download finishes whole, with its file (still this cache's: copy it, don't move it).
  void Function(String key, CachedAudio<T> entry)? onComplete;

  /// A song kept whole elsewhere ([file], `length` bytes), read as it is: never downloaded, and never deleted here.
  CachedAudio<T> adopt(String key, File file, int length, T metadata) {
    final entry = CachedAudio<T>._(file, length, metadata, (_, _) => const Stream.empty(), () {})
      ..available = length
      ..complete = true
      .._adopted = true;
    entry._done = Future.value();
    entry._onDeleted = () => _all.remove(entry);
    _entries.remove(key)?.retire();
    _entries[key] = entry;
    _all.add(entry);
    return entry;
  }

  /// Drops [key] (a stream that wouldn't play), so the next request looks it up afresh.
  void forget(String key) => _entries.remove(key)?.retire();

  Future<CachedAudio<T>?> open(
    String key, {
    required T metadata,
    required int length,
    required Stream<List<int>> Function(Future<void> cancelled, int from) download,
  }) {
    if (find(key) case final entry?) return Future.value(entry);
    if (length <= 0 || length > maxSongBytes || (_wanted != null && !_wanted!.contains(key))) return Future.value();
    return _opening[key] ??= _open(key, metadata, length, download).whenComplete(() {
      _opening.remove(key);
    });
  }

  Future<CachedAudio<T>?> _open(
    String key,
    T metadata,
    int length,
    Stream<List<int>> Function(Future<void>, int) download,
  ) async {
    final folder = await (_folder ??= _directory());
    if (_wanted != null && !_wanted!.contains(key)) return null;
    if (_reserved + length > maxBytes) return null;
    _reserved += length;
    final File file;
    try {
      file = await File('${folder.path}/song-${_serial++}').create();
    } catch (_) {
      _reserved -= length;
      rethrow;
    }
    final entry = CachedAudio<T>._(file, length, metadata, download, () {});
    entry._onDeleted = () {
      _all.remove(entry);
      _reserved -= length;
    };
    entry._completed = () => onComplete?.call(key, entry);
    _entries[key] = entry;
    _all.add(entry);
    entry._done = entry._write();
    if (_wanted != null && !_wanted!.contains(key)) {
      _entries.remove(key);
      entry.retire();
      return null;
    }
    return entry;
  }

  /// Waits while another song that is being listened to still downloads, so the one playing gets the connection
  /// first and the next song's prefetch takes what is left. Returns at once for a song someone is reading.
  Future<void> turnOf(String key, Future<void> cancelled) async {
    var stop = false;
    cancelled.then((_) => stop = true);
    while (!stop) {
      final self = _entries[key];
      if (self == null || self._readers > 0) return;
      if (!_entries.values.any((e) => !identical(e, self) && e._readers > 0 && !e.complete && e._error == null)) {
        return;
      }
      // shortcut: looks twice a second rather than being woken by each download; plenty for one prefetch.
      await Future.any([Future<void>.delayed(const Duration(milliseconds: 500)), cancelled]);
    }
  }

  /// Retires completed/abandoned songs as the queue moves. Active readers finish
  /// or cancel first, so a crossfade/seek cannot read a file while it is deleted.
  void retain(Set<String> keys) {
    _wanted = Set.of(keys);
    for (final key in _entries.keys.where((key) => !keys.contains(key)).toList()) {
      _entries.remove(key)!.retire();
    }
  }

  Future<void> clear() async {
    await Future.wait(_opening.values.toList());
    retain({});
    await Future.wait(_all.toList().map((entry) => entry.deleted));
    final folder = await _folder;
    if (folder != null && await folder.exists()) await folder.delete();
    _folder = null;
    _wanted = null;
  }
}

class CachedAudio<T> {
  CachedAudio._(this.file, this.length, this.metadata, this._download, this._onDeleted);
  final File file;
  final int length;
  final T metadata;
  final Stream<List<int>> Function(Future<void>, int) _download;

  /// How many times in a row a download that dropped resumes where it stopped before it gives up. Each try has the
  /// downloader's own reconnects and backoff, so a longer outage keeps the song buffering instead of ending it.
  static int maxResumes = 3;
  int _resumes = 0;
  void Function() _onDeleted;
  final _abort = Completer<void>();
  final _deleted = Completer<void>();
  late Future<void> _done;
  Completer<void> _changed = Completer<void>();
  int available = 0;
  int _readers = 0;
  bool complete = false;
  bool _retired = false;
  bool _deleting = false;
  Object? _error;

  /// Kept elsewhere ([AudioStreamCache.adopt]): its file is not this cache's to delete.
  bool _adopted = false;
  void Function()? _completed;
  Future<void> get deleted => _deleted.future;

  void _notify() {
    final changed = _changed;
    _changed = Completer<void>();
    changed.complete();
  }

  /// Starts a download that gave up on the network again, from the bytes already on disk. False when its bytes are
  /// wrong, or it is being deleted.
  bool _revive() {
    // HttpException is what wrong bytes raise (a different range or format, too long); the rest is the network.
    if (_retired || _error is HttpException) return false;
    _error = null;
    _resumes = 0;
    _done = _write();
    return true;
  }

  Future<void> _write() async {
    RandomAccessFile? writer;
    Object? failure;
    try {
      // A revived download keeps what is on disk and adds to it.
      writer = await file.open(mode: available == 0 ? FileMode.write : FileMode.append);
      while (true) {
        try {
          await for (final bytes in _download(_abort.future, available)) {
            if (_abort.isCompleted) break;
            if (bytes.length > length - available) {
              failure = const HttpException('Audio exceeds its advertised length');
              return;
            }
            await writer.writeFrom(bytes);
            available += bytes.length;
            _resumes = 0; // the limit is drops in a row, not per song
            _notify();
          }
          if (!_abort.isCompleted && available != length) throw StateError('Audio ended before its advertised length');
          complete = available == length;
          return;
        } catch (e) {
          if (_abort.isCompleted || _resumes >= maxResumes) rethrow;
          _resumes++;
        }
      }
    } catch (e) {
      failure = e;
    } finally {
      await writer?.close();
      // Only once the file is closed: a revive opens it again.
      _error = failure;
      _notify();
      // Closed first, so it can be copied (Windows).
      if (complete && failure == null) _completed?.call();
    }
  }

  Stream<List<int>> read(int from, int to) => cancellableAudio((cancel) async* {
    _readers++;
    // Register once per reader, rather than leaving one Future.any callback on
    // the cancellation future for every progressive download chunk.
    cancel.whenCancelled.then((_) => _notify());
    RandomAccessFile? reader;
    try {
      reader = await file.open();
      var position = from;
      while (position < to && !cancel.cancelled) {
        if (position >= available) {
          if (_error case final error?) throw error;
          if (complete) break;
          await _changed.future;
          continue;
        }
        await reader.setPosition(position);
        final end = available < to ? available : to;
        final bytes = await reader.read((end - position).clamp(0, 64 << 10));
        if (bytes.isEmpty) throw StateError('Cached audio could not be read');
        position += bytes.length;
        yield bytes;
      }
    } finally {
      await reader?.close();
      _readers--;
      _disposeWhenUnused();
    }
  });

  void retire() {
    _retired = true;
    _disposeWhenUnused();
  }

  void _disposeWhenUnused() {
    if (!_retired || _readers != 0 || _deleting) return;
    _deleting = true;
    if (!_abort.isCompleted) _abort.complete();
    () async {
      try {
        await _done;
        if (!_adopted && await file.exists()) await file.delete();
      } finally {
        _onDeleted();
        if (!_deleted.isCompleted) _deleted.complete();
      }
    }();
  }
}
