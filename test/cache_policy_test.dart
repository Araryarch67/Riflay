import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/cache_policy.dart';
import 'package:riflay/services/connection.dart';
import 'package:riflay/services/youtube_stream.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final policy = CachePolicy.instance;
  setUp(() {
    policy.resetForTest();
    Connection.instance.cellularOnly = false;
    YoutubeStream.saver = false;
  });
  tearDown(() {
    Connection.instance.cellularOnly = false;
    YoutubeStream.saver = false;
  });

  test('Wi-Fi keeps songs and gets the ones around this one ready', () {
    expect(policy.mode, CacheMode.full);
    expect(policy.keepsSongs, isTrue);
    expect(policy.keepsPrevious, isTrue);
    expect(policy.songsAhead, 2);
  });

  test('mobile data holds this song and the next at most, and keeps nothing', () {
    Connection.instance.cellularOnly = true;
    expect(policy.mode, CacheMode.cellular);
    expect(policy.keepsSongs, isFalse);
    expect(policy.keepsPrevious, isFalse);
    expect(policy.songsAhead, 1);
    policy.cellularSongs = 1;
    expect(policy.songsAhead, 0);
  });

  test('data saver holds this song only, whatever the network', () {
    YoutubeStream.saver = true;
    expect(policy.mode, CacheMode.saver);
    expect(policy.songsAhead, 0);
    expect(policy.keepsSongs, isFalse);
  });

  test('a phone short of space keeps nothing more, even on Wi-Fi', () {
    policy.minFreeMb = 1024;
    policy.freeBytes = 2048 << 20;
    expect(policy.lowSpace, isFalse);
    expect(policy.keepsSongs, isTrue);
    policy.freeBytes = 300 << 20;
    expect(policy.lowSpace, isTrue);
    expect(policy.keepsSongs, isFalse);
  });

  test('settings are saved and clamped', () async {
    SharedPreferences.setMockInitialValues({'cache.cellularSongs': 5, 'cache.minFreeMb': 2048});
    await policy.load();
    expect(policy.cellularSongs, 2);
    expect(policy.minFreeMb, 2048);
    await policy.setCellularSongs(1);
    expect((await SharedPreferences.getInstance()).getInt('cache.cellularSongs'), 1);
  });
}
