import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/audio_stream_cache.dart';

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue);
}

void main() {
  test('a fully consumed audio stream releases cancellation callbacks', () async {
    late StreamCancellation cancellation;
    var released = false;
    final stream = cancellableAudio((signal) {
      cancellation = signal;
      signal.whenCancelled.then((_) => released = true);
      return Stream.value([1, 2, 3]);
    });
    expect(await stream.expand((chunk) => chunk).toList(), [1, 2, 3]);
    expect(cancellation.cancelled, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(released, isTrue);
  });

  late Directory dir;
  late AudioStreamCache<String> cache;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('riflay-cache-test');
    cache = AudioStreamCache<String>(maxBytes: 100, maxSongBytes: 80, directory: () async => dir);
  });
  tearDown(() async {
    await cache.clear();
  });

  test('a single progressive download feeds playback and replays offline', () async {
    final network = StreamController<List<int>>();
    var downloads = 0;
    final first = await cache.open(
      'song',
      metadata: 'opus',
      length: 6,
      download: (_, _) {
        downloads++;
        return network.stream;
      },
    );
    final second = await cache.open(
      'song',
      metadata: 'opus',
      length: 6,
      download: (_, _) => throw StateError('duplicate download'),
    );
    expect(identical(first, second), isTrue);
    final received = <int>[];
    var ended = false;
    final sub = first!.read(0, 6).listen(received.addAll, onDone: () => ended = true);
    printOnFailure('cache phase: first bytes');
    network.add([1, 2, 3]);
    await until(() => received.length == 3);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ended, isFalse, reason: 'an offline gap must stay buffering, not become EOF');
    network.add([4, 5, 6]);
    printOnFailure('cache phase: closing network');
    await network.close();
    await until(() => ended);
    expect(received, [1, 2, 3, 4, 5, 6]);
    printOnFailure('cache phase: offline replay');
    final replay = await first.read(1, 5).expand((bytes) => bytes).toList();
    expect(replay, [2, 3, 4, 5]);
    expect(downloads, 1);
    await sub.cancel();
    cache.retain({});
    printOnFailure('cache phase: deletion');
    await first.deleted;
    expect(await first.file.exists(), isFalse, reason: 'the song is deleted after it leaves the queue');
  });

  test('concurrent downloads cannot exceed the disk budget', () async {
    Stream<List<int>> bytes(Future<void> _, int _) => Stream.value(List.filled(60, 1));
    final results = await Future.wait([
      cache.open('one', metadata: 'one', length: 60, download: bytes),
      cache.open('two', metadata: 'two', length: 60, download: bytes),
    ]);
    expect(results.whereType<CachedAudio<String>>(), hasLength(1));
    expect(await cache.open('huge', metadata: 'huge', length: 81, download: bytes), isNull);
  });

  test('a dropped download resumes where it stopped, so the song keeps buffering instead of ending', () async {
    final starts = <int>[];
    final entry = await cache.open(
      'flaky',
      metadata: 'opus',
      length: 6,
      download: (_, from) async* {
        starts.add(from);
        yield [for (var i = from; i < from + 2; i++) i];
        if (from + 2 < 6) throw const SocketException('connection dropped');
      },
    );
    expect(await entry!.read(0, 6).expand((bytes) => bytes).toList(), [0, 1, 2, 3, 4, 5]);
    expect(starts, [0, 2, 4]);
  });

  test('a long song that drops many times keeps resuming as long as each try brings bytes', () async {
    var tries = 0;
    final entry = await cache.open(
      'long',
      metadata: 'opus',
      length: 10,
      download: (_, from) async* {
        tries++;
        yield [from];
        if (from + 1 < 10) throw const SocketException('connection dropped');
      },
    );
    expect(await entry!.read(0, 10).expand((bytes) => bytes).toList(), List.generate(10, (i) => i));
    expect(tries, greaterThan(CachedAudio.maxResumes + 1));
  });

  test('a download that gave up on the network resumes from its cached bytes at the next play', () async {
    final starts = <int>[];
    var offline = true;
    Stream<List<int>> flaky(Future<void> _, int from) async* {
      starts.add(from);
      if (from == 0) yield [1, 2];
      if (offline) throw const SocketException('offline');
      yield [3, 4, 5].sublist(from - 2);
    }

    final broken = await cache.open('song', metadata: 'opus', length: 5, download: flaky);
    await expectLater(broken!.read(0, 5).toList(), throwsA(isA<SocketException>()));
    expect(starts.length, CachedAudio.maxResumes + 1, reason: 'resuming is bounded');
    offline = false;
    final again = cache.find('song');
    expect(identical(again, broken), isTrue, reason: 'the bytes already on disk are kept');
    expect(await again!.read(0, 5).expand((bytes) => bytes).toList(), [1, 2, 3, 4, 5]);
    expect(starts.last, 2, reason: 'the revived download starts where the cached bytes end');
  });

  test('a download whose bytes are wrong is dropped, never played again', () async {
    final broken = await cache.open('song', metadata: 'opus', length: 2, download: (_, _) => Stream.value([1, 2, 3]));
    await expectLater(broken!.read(0, 2).toList(), throwsA(isA<HttpException>()));
    expect(cache.find('song'), isNull);
  });

  test('the next song waits for the song being played to finish downloading', () async {
    final playing = StreamController<List<int>>();
    final current = await cache.open('now', metadata: 'opus', length: 4, download: (_, _) => playing.stream);
    await cache.open('next', metadata: 'opus', length: 4, download: (_, _) => Stream.value([5, 6, 7, 8]));
    final sub = current!.read(0, 4).listen((_) {});
    await Future<void>.delayed(Duration.zero); // the reader has started
    var waited = true;
    cache.turnOf('next', Completer<void>().future).then((_) => waited = false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(waited, isTrue, reason: 'the prefetch holds back while the song being heard downloads');
    playing.add([1, 2, 3, 4]);
    await playing.close();
    await until(() => !waited);
    await sub.cancel();
    expect(await cache.turnOf('now', Completer<void>().future).then((_) => true), isTrue);
  });

  test('leaving an offline song cancels its reader and background request', () async {
    var cancelled = false;
    final entry = await cache.open(
      'offline',
      metadata: 'offline',
      length: 10,
      download: (abort, _) async* {
        await abort;
        cancelled = true;
      },
    );
    final sub = entry!.read(0, 10).listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cache.retain({});
    await sub.cancel().timeout(const Duration(seconds: 1));
    await entry.deleted.timeout(const Duration(seconds: 1));
    expect(cancelled, isTrue);
    expect(await entry.file.exists(), isFalse);
  });
}
