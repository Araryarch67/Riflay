import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/services/youtube_audio_source.dart';
import 'package:riflay/services/youtube_stream.dart';
import 'package:riflay/services/ytdlp.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => Directory.systemTemp.path,
  );
  var id = 0;
  YoutubeAudioSource source(int size, http.Client client) {
    final yt = YoutubeExplode();
    addTearDown(yt.close);
    addTearDown(client.close);
    return YoutubeAudioSource(
      'range-test-${id++}',
      yt: yt,
      client: client,
      cacheAudio: false,
      resolveAudio: () async => ResolvedAudio(
        url: Uri.parse('https://audio.example/song'),
        formatId: '251',
        ext: 'webm',
        codec: 'opus',
        kbps: 128,
        size: size,
        resolvedAt: DateTime.now(),
        via: 'test',
      ),
    );
  }

  Future<List<int>> read(YoutubeAudioSource audio, [int? start, int? end]) async {
    final response = await audio.request(start, end);
    final out = <int>[];
    await for (final bytes in response.stream) {
      out.addAll(bytes);
    }
    expect(out.length, response.contentLength, reason: 'the proxy must receive all promised bytes');
    return out;
  }

  test('a complete disk cache replays offline in bounded chunks without another download', () async {
    const size = 2 << 20;
    const chunkSize = 64 << 10;
    var requests = 0;
    var offline = false;
    final yt = YoutubeExplode();
    final client = MockClient.streaming((request, _) async {
      if (offline) throw const SocketException('airplane mode');
      requests++;
      final range = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers['Range']!)!;
      final from = int.parse(range[1]!), to = int.parse(range[2]!);
      final chunk = Uint8List(chunkSize)..fillRange(0, chunkSize, 42);
      return http.StreamedResponse(
        Stream.fromIterable(Iterable.generate((to + 1 - from) ~/ chunkSize, (_) => chunk)),
        206,
        headers: {'content-range': 'bytes $from-$to/$size'},
      );
    });
    addTearDown(yt.close);
    addTearDown(client.close);
    addTearDown(YoutubeAudioSource.clearCache);
    const key = 'offline-disk-memory-test';
    YoutubeAudioSource.retainCache({key});
    final audio = YoutubeAudioSource(
      key,
      yt: yt,
      client: client,
      resolveAudio: () async => ResolvedAudio(
        url: Uri.parse('https://audio.example/song'),
        formatId: '251',
        ext: 'webm',
        codec: 'opus',
        kbps: 128,
        size: size,
        resolvedAt: DateTime.now(),
        via: 'test',
      ),
    );
    var bytesRead = 0;
    await for (final bytes in (await audio.request()).stream) {
      expect(bytes.length, lessThanOrEqualTo(chunkSize));
      bytesRead += bytes.length;
    }
    expect(bytesRead, size);
    expect(YoutubeAudioSource.cacheCompleteFor(key), isTrue);
    final downloaded = requests;
    offline = true;
    bytesRead = 0;
    await for (final bytes in (await audio.request(size ~/ 2, size)).stream) {
      expect(bytes.length, lessThanOrEqualTo(chunkSize));
      expect(bytes, everyElement(42));
      bytesRead += bytes.length;
    }
    expect(bytesRead, size ~/ 2);
    expect(requests, downloaded);
  });

  test('a short successful response resumes from the last delivered byte', () async {
    final data = List<int>.generate(1000, (i) => i % 251);
    final ranges = <String>[];
    final client = MockClient((request) async {
      final range = request.headers['Range']!;
      ranges.add(range);
      final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
      final to = from == 0 ? 99 : data.length - 1;
      return http.Response.bytes(
        data.sublist(from, to + 1),
        206,
        headers: {'content-range': 'bytes $from-$to/${data.length}'},
      );
    });
    final received = await read(source(data.length, client));
    expect(received, data);
    expect(ranges, ['bytes=0-999', 'bytes=100-999']);
  });

  test('a server ignoring Range cannot duplicate the start after a seek', () async {
    final data = List<int>.generate(1000, (i) => i % 251);
    final client = MockClient((_) async => http.Response.bytes(data, 200));
    expect(await read(source(data.length, client), 500, 800), data.sublist(500, 800));
  });

  test('a link that keeps dropping with nothing sent is looked up again, and the song carries on', () async {
    final yt = YoutubeExplode();
    addTearDown(yt.close);
    var lookups = 0;
    final hosts = <String>[];
    final client = MockClient.streaming((request, _) async {
      hosts.add(request.url.host);
      if (request.url.host == 'dead.example') throw const SocketException('connection reset');
      return http.StreamedResponse(Stream.value([7, 8, 9]), 206, headers: {'content-range': 'bytes 0-2/3'});
    });
    addTearDown(client.close);
    final audio = YoutubeAudioSource(
      'stalled-link-test',
      yt: yt,
      client: client,
      cacheAudio: false,
      resolveAudio: () async => ResolvedAudio(
        url: Uri.parse(lookups++ == 0 ? 'https://dead.example/song' : 'https://fresh.example/song'),
        formatId: '251',
        ext: 'webm',
        codec: 'opus',
        kbps: 128,
        size: 3,
        resolvedAt: DateTime.now(),
        via: 'test',
      ),
    );
    expect(await read(audio), [7, 8, 9]);
    expect(hosts, ['dead.example', 'dead.example', 'fresh.example']);
    expect(lookups, 2);
  });

  test('chunks ahead download side by side, and one that fails is streamed again in order', () async {
    final data = List<int>.generate((3 << 20) + 77, (i) => i % 253);
    var open = 0, most = 0;
    final failedOnce = <int>{};
    final client = MockClient.streaming((request, _) async {
      final m = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers['Range']!)!;
      final from = int.parse(m[1]!), end = int.parse(m[2]!);
      // Every chunk after the first fails on its first try.
      if (from > 0 && failedOnce.add(from)) throw const SocketException('reset');
      open++;
      most = open > most ? open : most;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      open--;
      return http.StreamedResponse(
        Stream.value(data.sublist(from, end + 1)),
        206,
        headers: {'content-range': 'bytes $from-$end/${data.length}'},
      );
    });
    expect(await read(source(data.length, client)), data);
    expect(failedOnce, hasLength(3));
    final calm = MockClient.streaming((request, _) async {
      final m = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers['Range']!)!;
      final from = int.parse(m[1]!), end = int.parse(m[2]!);
      open++;
      most = open > most ? open : most;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      open--;
      return http.StreamedResponse(
        Stream.value(data.sublist(from, end + 1)),
        206,
        headers: {'content-range': 'bytes $from-$end/${data.length}'},
      );
    });
    most = 0;
    expect(await read(source(data.length, calm)), data);
    expect(most, greaterThan(1), reason: 'the chunks after the first are fetched at the same time');
  });

  test('chunks ahead leave the connection to the first one until the song has a start on it', () async {
    const size = 3 << 20;
    final asked = <int>[];
    final first = StreamController<List<int>>();
    final client = MockClient.streaming((request, _) async {
      final m = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers['Range']!)!;
      final from = int.parse(m[1]!), end = int.parse(m[2]!);
      asked.add(from);
      return http.StreamedResponse(
        from == 0 ? first.stream : Stream.value(Uint8List(end + 1 - from)),
        206,
        headers: {'content-range': 'bytes $from-$end/$size'},
      );
    });
    final received = read(source(size, client));
    first.add(Uint8List(200 << 10));
    await pumpEventQueue();
    expect(asked, [0]);
    first.add(Uint8List(100 << 10));
    await pumpEventQueue();
    expect(asked, [0, 1 << 20, 2 << 20]);
    first.add(Uint8List(size ~/ 3 - (300 << 10)));
    unawaited(first.close());
    expect(await received, hasLength(size));
  });

  test('the next song is looked up only once the one being played has a start', () async {
    const size = 1 << 20;
    final lookups = <String>[];
    final bytes = StreamController<List<int>>();
    addTearDown(YoutubeAudioSource.clearCache);
    YoutubeAudioSource.retainCache({'playing-now', 'up-next'});
    final yt = YoutubeExplode();
    addTearDown(yt.close);
    final playing = YoutubeAudioSource(
      'playing-now',
      yt: yt,
      client: MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(bytes.stream, 206, headers: {'content-range': 'bytes 0-${size - 1}/$size'}),
      ),
      resolveAudio: () async => ResolvedAudio(
        url: Uri.parse('https://audio.example/song'),
        formatId: '251',
        ext: 'webm',
        codec: 'opus',
        kbps: 128,
        size: size,
        resolvedAt: DateTime.now(),
        via: 'test',
      ),
    );
    await http.runWithClient(
      () async {
        YoutubeStream.warmUp();
        final next = YoutubeAudioSource.preload('up-next', yt: yt, after: 'playing-now');
        final heard = (await playing.request()).stream.listen((_) {});
        bytes.add(Uint8List(32 << 10));
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(lookups, isEmpty);
        bytes.add(Uint8List(size - (32 << 10)));
        unawaited(bytes.close());
        await next;
        expect(lookups, ['up-next']);
        await heard.cancel();
      },
      () => MockClient((request) async {
        if (request.url.path.endsWith('visitor_id')) {
          return http.Response('{"responseContext":{"visitorData":"v"}}', 200);
        }
        if (request.url.path.endsWith('player')) {
          lookups.add((jsonDecode(request.body) as Map)['videoId'] as String);
          return http.Response(
            jsonEncode({
              'playabilityStatus': {'status': 'OK'},
              'streamingData': {
                'adaptiveFormats': [
                  {
                    'itag': 251,
                    'mimeType': 'audio/webm; codecs="opus"',
                    'bitrate': 128000,
                    'contentLength': '3',
                    'url': 'https://audio.example/next',
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('', 204);
      }),
    );
  });

  test('a song whose connection stays silent opens on another one', () async {
    final data = List<int>.generate(1000, (i) => i % 251);
    var asked = 0;
    final client = MockClient.streaming((request, body) {
      if (asked++ == 0) return Completer<http.StreamedResponse>().future;
      return Future.value(
        http.StreamedResponse(Stream.value(data), 206, headers: {'content-range': 'bytes 0-999/1000'}),
      );
    });
    final took = Stopwatch()..start();
    expect(await read(source(data.length, client)), data);
    expect(asked, 2);
    expect(took.elapsed, lessThan(const Duration(seconds: 6)));
  });

  test('a connection error resumes without losing or duplicating bytes', () async {
    final data = List<int>.generate(1000, (i) => i % 251);
    final ranges = <String>[];
    final client = MockClient.streaming((request, body) async {
      ranges.add(request.headers['Range']!);
      final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(request.headers['Range']!)![1]!);
      Stream<List<int>> chunks() async* {
        if (from == 0) {
          yield data.sublist(0, 123);
          throw const SocketException('connection lost');
        }
        yield data.sublist(from);
      }

      return http.StreamedResponse(chunks(), 206, headers: {'content-range': 'bytes $from-999/1000'});
    });
    expect(await read(source(data.length, client)), data);
    expect(ranges, ['bytes=0-999', 'bytes=123-999']);
  });

  test('repeated disconnects that make progress still deliver the whole song', () async {
    final data = List<int>.generate(500, (i) => i % 251);
    final client = MockClient.streaming((request, body) async {
      final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(request.headers['Range']!)![1]!);
      Stream<List<int>> chunks() async* {
        yield data.sublist(from, (from + 100).clamp(0, data.length));
        throw const SocketException('connection lost');
      }

      return http.StreamedResponse(chunks(), 206, headers: {'content-range': 'bytes $from-499/500'});
    });
    expect(await read(source(data.length, client)), data);
  });

  test('an empty response retries the same position instead of ending the song', () async {
    final ranges = <String>[];
    final client = MockClient((request) async {
      ranges.add(request.headers['Range']!);
      return http.Response.bytes(
        ranges.length == 1 ? <int>[] : [10, 20, 30],
        206,
        headers: {'content-range': 'bytes 0-2/3'},
      );
    });
    expect(await read(source(3, client)), [10, 20, 30]);
    expect(ranges, ['bytes=0-2', 'bytes=0-2']);
  });

  test('a temporary server error retries without dropping the current chunk', () async {
    var requests = 0;
    final client = MockClient((request) async {
      if (++requests == 1) return http.Response('Temporarily unavailable', 503);
      return http.Response.bytes([1, 2, 3], 206, headers: {'content-range': 'bytes 0-2/3'});
    });
    expect(await read(source(3, client)), [1, 2, 3]);
    expect(requests, 2);
  });

  test('a permanently rejected refreshed URL fails promptly instead of buffering forever', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('Forbidden', 403);
    });
    final response = await source(100, client).request();
    await expectLater(
      response.stream.toList().timeout(const Duration(seconds: 2)),
      throwsA(isA<http.ClientException>().having((e) => e.message, 'reason', contains('HTTP 403'))),
    );
    expect(requests, 2, reason: 'refresh the URL once, then report the refusal');
  });

  test('a mismatched partial range never gets appended to the song', () async {
    final client = MockClient(
      (_) async => http.Response.bytes([1, 2, 3], 206, headers: {'content-range': 'bytes 0-2/100'}),
    );
    final response = await source(100, client).request(50, 53);
    await expectLater(response.stream.toList(), throwsA(isA<HttpException>()));
  });

  test('multi-chunk streams deliver an exact byte-for-byte copy through the last byte', () async {
    final data = Uint8List.fromList(List<int>.generate((1 << 20) + 1337, (i) => i % 251));
    final client = MockClient((request) async {
      final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers['Range']!)!;
      final from = int.parse(match[1]!);
      final requestedEnd = int.parse(match[2]!);
      final to = (from + 65535).clamp(from, requestedEnd);
      return http.Response.bytes(
        data.sublist(from, to + 1),
        206,
        headers: {'content-range': 'bytes $from-$to/${data.length}'},
      );
    });
    final received = await read(source(data.length, client));
    expect(sha256.convert(received), sha256.convert(data));
  });
}
