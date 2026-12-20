import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/audio_stream_cache.dart';
import 'package:riflay/services/kept_audio.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('kept-audio-test-'));
  tearDown(() => dir.delete(recursive: true));

  Future<File> song(String name, int size) => File('${dir.path}/$name').writeAsBytes(List.filled(size, 7));
  KeptAudio kept() => KeptAudio(directory: () async => Directory('${dir.path}/kept'))..maxBytes = 100;

  test(
    'a whole song is kept, found again by the next session, and the least recently played goes past the limit',
    () async {
      final first = kept();
      await first.keep('aaaaaaaaaaa', await song('a', 40), {'size': 40, 'formatId': '251'});
      await first.keep('aac:bbbbbbbbbbb', await song('b', 40), {'size': 40});
      expect(first.keys, unorderedEquals(['aaaaaaaaaaa', 'aac:bbbbbbbbbbb']));
      expect(first.bytes, 80);

      final next = kept();
      final (file, meta) = (await next.find('aaaaaaaaaaa'))!;
      expect(await file.length(), 40);
      expect(meta['formatId'], '251');
      // 'aaaaaaaaaaa' was just played: the other one goes.
      await next.keep('ccccccccccc', await song('c', 40), {'size': 40});
      expect(next.keys, unorderedEquals(['aaaaaaaaaaa', 'ccccccccccc']));
      expect(await next.find('aac:bbbbbbbbbbb'), isNull);
    },
  );

  test('freeing space lets the least recently played go until enough is freed', () async {
    final k = kept()..maxBytes = 1000;
    await k.keep('aaaaaaaaaaa', await song('a', 40), {'size': 40});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await k.keep('bbbbbbbbbbb', await song('b', 40), {'size': 40});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await k.keep('ccccccccccc', await song('c', 40), {'size': 40});
    expect(await k.freeUp(50), 80);
    expect(k.keys, ['ccccccccccc']);
  });

  test('songs not played for the limit go, one played since stays; one or all can be deleted', () async {
    final first = kept()..maxBytes = 1000;
    for (final id in ['aaaaaaaaaaa', 'bbbbbbbbbbb', 'ccccccccccc']) {
      await first.keep(id, await song(id, 40), {'size': 40});
    }
    // 'a' and 'c' were last played 20 days ago; 'b' just now.
    final old = DateTime.now().subtract(const Duration(days: 20));
    for (final id in ['aaaaaaaaaaa', 'ccccccccccc']) {
      await File('${dir.path}/kept/$id.json').setLastModified(old);
    }
    final k = kept()..maxBytes = 1000;
    await k.warm();
    expect(await k.expire(const Duration(days: 30)), 0);
    expect(await k.expire(const Duration(days: 7)), 2);
    expect(k.keys, ['bbbbbbbbbbb']);
    await k.keep('ddddddddddd', await song('d', 40), {'size': 40});
    await k.remove('bbbbbbbbbbb');
    expect(k.keys, ['ddddddddddd']);
    await k.clear();
    expect(k.keys, isEmpty);
    expect(k.bytes, 0);
  });

  test('a copy cut off, or a file of the wrong length, is never taken for a whole song', () async {
    final first = kept();
    await first.keep('aaaaaaaaaaa', await song('a', 40), {'size': 40});
    await File('${dir.path}/kept/ddddddddddd.part').writeAsBytes([1, 2]);
    await File('${dir.path}/kept/aaaaaaaaaaa.audio').writeAsBytes([1, 2, 3]);

    final next = kept();
    expect(await next.find('aaaaaaaaaaa'), isNull);
    expect(await next.find('ddddddddddd'), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(File('${dir.path}/kept/ddddddddddd.part').existsSync(), isFalse);
    expect(File('${dir.path}/kept/aaaaaaaaaaa.json').existsSync(), isFalse);
  });

  test('none is kept at a limit of 0', () async {
    final none = kept()..maxBytes = 0;
    await none.keep('aaaaaaaaaaa', await song('a', 40), {'size': 40});
    expect(await none.find('aaaaaaaaaaa'), isNull);
    expect(Directory('${dir.path}/kept').existsSync(), isFalse);
  });

  test('a kept song plays from its own file, which the session cache never deletes', () async {
    final file = await song('kept', 64);
    final cache = AudioStreamCache<String>(directory: () async => dir);
    final entry = cache.adopt('aaaaaaaaaaa', file, 64, 'meta');
    expect(entry.complete, isTrue);
    final bytes = <int>[];
    await for (final b in entry.read(0, 64)) {
      bytes.addAll(b);
    }
    expect(bytes.length, 64);
    cache.retain({});
    await entry.deleted;
    expect(file.existsSync(), isTrue);
    expect(cache.completedBytes, 0);
  });

  test('a finished download is announced once its file is closed', () async {
    final cache = AudioStreamCache<String>(directory: () async => dir);
    String? done;
    cache.onComplete = (key, entry) => done = '$key ${entry.file.lengthSync()}';
    final entry = await cache.open(
      'aaaaaaaaaaa',
      metadata: 'meta',
      length: 6,
      download: (_, from) => Stream.value(List.filled(6 - from, 1)),
    );
    await for (final _ in entry!.read(0, 6)) {}
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(done, 'aaaaaaaaaaa 6');
  });
}
