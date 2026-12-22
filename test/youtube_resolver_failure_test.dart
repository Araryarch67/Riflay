import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/services/connection.dart';
import 'package:riflay/services/youtube_stream.dart';

void main() {
  test('a dropped connection asks for the small visitor id again, not for the whole watch page', () async {
    final asked = <String>[];
    await http.runWithClient(
      () async {
        YoutubeStream.warmUp();
        expect(YoutubeStream.keepReady(), isFalse, reason: 'just warmed up');
        await expectLater(YoutubeStream.resolve('weak-signal'), throwsA(isA<http.ClientException>()));
      },
      () => MockClient((request) async {
        asked.add(request.url.pathSegments.last);
        throw http.ClientException('connection lost');
      }),
    );
    expect(asked.toSet(), {'visitor_id'});
  });

  test('an unavailable stream reports one awaited failure without an uncaught duplicate', () async {
    final unhandled = <Object>[];
    final complete = Completer<void>();
    await http.runWithClient(
      () async {
        runZonedGuarded(() async {
          try {
            await YoutubeStream.resolve('unavailable-test');
            fail('an unavailable stream must fail');
          } on StateError catch (_) {}
          await Future<void>.delayed(const Duration(milliseconds: 20));
          complete.complete();
        }, (error, stack) => unhandled.add(error));
        await complete.future;
      },
      () => MockClient(
        (request) async => http.Response(
          jsonEncode(
            request.url.path.contains('visitor_id')
                ? {
                    'responseContext': {'visitorData': 'test-visitor'},
                  }
                : {
                    'playabilityStatus': {'status': 'ERROR', 'reason': 'This station is not broadcasting.'},
                  },
          ),
          200,
        ),
      ),
    );
    expect(unhandled, isEmpty);
  });

  test('YouTube is connected to ahead, and a link made on another network is not used again', () async {
    final asked = <String>[];
    await http.runWithClient(
      () async {
        YoutubeStream.warmUp();
        await pumpEventQueue();
        expect(asked.last, 'generate_204');
        asked.clear();
        await YoutubeStream.resolve('two-networks');
        await YoutubeStream.resolve('two-networks');
        expect(asked, ['player']);
        Connection.instance.networkChanges++;
        await YoutubeStream.resolve('two-networks');
        expect(asked, ['player', 'player']);
      },
      () => MockClient((request) async {
        asked.add(request.url.pathSegments.last);
        return http.Response(
          jsonEncode({
            'responseContext': {'visitorData': 'test-visitor'},
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'adaptiveFormats': [
                {'itag': 251, 'mimeType': 'audio/webm; codecs="opus"', 'bitrate': 128000, 'url': 'https://a.example/s'},
              ],
            },
          }),
          200,
        );
      }),
    );
  });
}
