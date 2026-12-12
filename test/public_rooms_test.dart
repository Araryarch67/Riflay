import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riflay/services/listen_together/internet.dart';
import 'package:riflay/services/listen_together/public_rooms.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final broker = internetBrokers[0];
  final code = newInternetCode(0);
  final topic = PublicRoom.topicFor(code);

  PublicRoom room({String name = 'Ayu', int listeners = 2, DateTime? at, String c = ''}) => PublicRoom(
    code: c.isEmpty ? code : c,
    name: name,
    title: 'Song',
    artist: 'Band',
    listeners: listeners,
    at: at ?? DateTime.now(),
  );

  Uint8List raw(Map<String, Object?> j) => Uint8List.fromList(utf8.encode(jsonEncode(j)));

  /// The room's host answers on its presence topic, as a live host's retained 'open' does.
  void answers(PublicRoomBrowser b, String c) {
    final t = InternetRoomKeys.of(c).presenceTopic;
    b.heard(broker, t, InternetCrypto.encrypt(InternetRoomKeys.of(c).key, t, 'open'));
  }

  test('an entry comes back as it went out', () {
    final back = PublicRoom.parse(topic, room().encode(), broker, DateTime.now())!;
    expect((back.code, back.name, back.title, back.artist, back.listeners), (code, 'Ayu', 'Song', 'Band', 2));
  });

  test('nothing in an entry is trusted: a public broker is anyone\'s to write to', () {
    final now = DateTime.now();
    expect(
      PublicRoom.parse(topic, room(at: now.subtract(const Duration(minutes: 4))).encode(), broker, now),
      isNull,
      reason: 'a host gone without goodbye',
    );
    expect(
      PublicRoom.parse(topic, room(at: now.add(const Duration(minutes: 5))).encode(), broker, now),
      isNull,
      reason: 'from the future',
    );
    expect(
      PublicRoom.parse(topic, room().encode(), internetBrokers[1], now),
      isNull,
      reason: 'its code points at another broker',
    );
    expect(
      PublicRoom.parse('$publicRoomsPrefix/elsewhere', room().encode(), broker, now),
      isNull,
      reason: 'on a topic that is not its own',
    );
    expect(PublicRoom.parse(topic, Uint8List.fromList(utf8.encode('not json')), broker, now), isNull);
    expect(PublicRoom.parse(topic, room(name: '   ').encode(), broker, now), isNull, reason: 'a room needs a name');
    final long = PublicRoom.parse(
      topic,
      raw({
        'v': 1,
        'c': code,
        'n': 'A\u202E${'x' * 300}',
        't': 1,
        'a': null,
        'l': 9999,
        'ts': now.millisecondsSinceEpoch,
      }),
      broker,
      now,
    )!;
    expect(long.name.length, PublicRoom.maxText);
    expect(long.name.contains('\u202E'), isFalse, reason: 'no text-direction tricks');
    expect((long.title, long.artist, long.listeners), ('', '', 99));
  });

  test('the list adds rooms, refreshes them, and drops one whose host stopped', () {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    // Kept on the broker since a minute ago: maybe a host long gone.
    final kept = DateTime.now().subtract(const Duration(minutes: 1));
    browser.heard(broker, topic, room(listeners: 1, at: kept).encode());
    final other = newInternetCode(0);
    browser.heard(broker, PublicRoom.topicFor(other), room(c: other, name: 'Budi', listeners: 5, at: kept).encode());
    expect(browser.rooms, isEmpty, reason: 'shown only once its host answers');
    answers(browser, code);
    answers(browser, other);
    expect(browser.rooms.map((r) => r.name), ['Budi', 'Ayu'], reason: 'the fullest first');

    browser.heard(broker, topic, room(listeners: 7).encode());
    expect(browser.rooms.map((r) => r.name), ['Ayu', 'Budi']);

    browser.heard(broker, topic, Uint8List(0));
    expect(browser.rooms.map((r) => r.name), ['Budi']);
  });

  test('a flood of entries stops at the cap', () {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    for (var i = 0; i < publicRoomsMax + 20; i++) {
      final c = newInternetCode(0);
      browser.heard(broker, PublicRoom.topicFor(c), room(c: c).encode());
      answers(browser, c);
    }
    expect(browser.rooms, hasLength(publicRoomsMax));
  });

  test('a room whose host is gone drops off, and its limits come along', () {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    final entry = PublicRoom(
      code: code,
      name: 'Ayu',
      title: '',
      artist: '',
      listeners: 4,
      capacity: 4,
      ask: true,
      at: DateTime.now(),
    );
    browser.heard(broker, topic, entry.encode());
    answers(browser, code);
    final r = browser.rooms.single;
    expect((r.capacity, r.ask, r.full), (4, true, true));
    // The host's app was killed: the broker empties its presence (its last will).
    browser.heard(broker, InternetRoomKeys.of(code).presenceTopic, Uint8List(0));
    expect(browser.rooms, isEmpty);
  });

  test('an entry from an older Riflay, without limits, still parses', () {
    final now = DateTime.now();
    final r = PublicRoom.parse(
      topic,
      raw({'v': 1, 'c': code, 'n': 'Ayu', 't': '', 'a': '', 'l': 2, 'ts': now.millisecondsSinceEpoch}),
      broker,
      now,
    )!;
    expect((r.capacity, r.ask, r.full), (0, false, false));
  });

  test('an entry just written is its host answering, with no presence needed (a broker that keeps none)', () {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    browser.heard(broker, topic, room().encode());
    expect(browser.rooms.single.code, code);
  });

  test('a hidden room stays off the list, and so does its host\'s next room', () async {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    browser.heard(broker, topic, room().encode());
    await browser.hide(browser.rooms.single);
    expect(browser.rooms, isEmpty);
    final next = newInternetCode(0);
    browser.heard(broker, PublicRoom.topicFor(next), room(c: next).encode());
    expect(browser.rooms, isEmpty, reason: 'the same host name, a new code');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('listen.hiddenRooms'), contains(code));
  });
}
