import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/listen_together/internet.dart';
import 'package:riflay/services/listen_together/public_rooms.dart';

void main() {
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
      raw({'v': 1, 'c': code, 'n': 'A‮${'x' * 300}', 't': 1, 'a': null, 'l': 9999, 'ts': now.millisecondsSinceEpoch}),
      broker,
      now,
    )!;
    expect(long.name.length, PublicRoom.maxText);
    expect(long.name.contains('‮'), isFalse, reason: 'no text-direction tricks');
    expect((long.title, long.artist, long.listeners), ('', '', 99));
  });

  test('the list adds rooms, refreshes them, and drops one whose host stopped', () {
    final browser = PublicRoomBrowser();
    addTearDown(browser.dispose);
    browser.heard(broker, topic, room(listeners: 1).encode());
    final other = newInternetCode(0);
    browser.heard(broker, PublicRoom.topicFor(other), room(c: other, name: 'Budi', listeners: 5).encode());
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
    }
    expect(browser.rooms, hasLength(publicRoomsMax));
  });
}
