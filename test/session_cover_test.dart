// The cover Android's media session gets, which a car's display shows over Bluetooth.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/media_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('riflay-session-cover-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => directory.path,
    );
  });
  tearDownAll(() => directory.delete(recursive: true));

  /// A song whose cover is [bytes]: a track that is itself a picture is its own cover.
  Future<Track> song(String name, List<int> bytes) async {
    final file = File('${directory.path}/$name');
    await file.writeAsBytes(bytes);
    return Track.fromUri(file.uri);
  }

  Future<img.Image> decoded(Uri? uri) async => img.decodeJpg(await File.fromUri(uri!).readAsBytes())!;

  test('a wide, large cover becomes a 512 px square cut from its middle', () async {
    final wide = img.Image(width: 1600, height: 1200);
    img.fill(wide, color: img.ColorRgb8(255, 0, 0));
    img.fillRect(wide, x1: 200, y1: 0, x2: 1399, y2: 1199, color: img.ColorRgb8(0, 0, 255));
    final track = await song('wide.png', img.encodePng(wide));
    final cover = await decoded(await MediaSession.sessionCover(track));
    expect((cover.width, cover.height), (512, 512));
    expect(cover.getPixel(5, 256).b, greaterThan(200), reason: 'the sides are cut off, not squeezed in');
    expect(await MediaSession.sessionCover(track), await MediaSession.sessionCover(track));
  });

  test('a song without a cover, or with an unreadable one, gets the default', () async {
    final none = Track.fromUri(Uri.file('${directory.path}/no-such-song.flac'));
    final fallback = await MediaSession.sessionCover(none);
    expect((await decoded(fallback)).width, 450, reason: 'the app icon, as large as it is bundled');
    expect(await MediaSession.sessionCover(await song('broken.jpg', [1, 2, 3])), fallback);
  });

  test('a cover online that did not load is not replaced by the default', () async {
    // Every request in a widget test is answered with HTTP 400.
    final track = Track.youtube(videoId: 'abcdefghijk', title: 'Song', artist: 'Artist');
    expect(await MediaSession.sessionCover(track), isNull);
  });
}
