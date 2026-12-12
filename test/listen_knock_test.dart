import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/services/listen_together/listen_together.dart';
import 'package:riflay/services/listen_together/protocol.dart';
import 'package:riflay/services/listen_together/transport.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'listen_permissions_test.dart' show TestHost, TestPeer, TestPlayer;

/// A host that asks first: answers a Hello with Waiting, then with what [answer] says.
class KnockGuest implements ListenGuestConnection {
  KnockGuest(this.answer);
  final ListenMessage answer;
  final frames = StreamController<String>.broadcast(sync: true);
  final hello = Completer<void>();
  @override
  Stream<String> get incoming => frames.stream;
  @override
  void send(String message) {
    if (ListenMessage.decode(message) is Hello && !hello.isCompleted) {
      frames.add(const Waiting().encode());
      hello.complete();
    }
  }

  void answerNow() => frames.add(answer.encode());

  @override
  Future<void> close() => frames.close();
}

/// Playing until paused.
class PlayingPlayer extends TestPlayer {
  var playing = true;
  @override
  bool get isPlaying => playing;
  @override
  Future<void> pause() async => playing = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(ListenTogether, TestHost)> hosting() async {
    final transport = TestHost();
    final session = ListenTogether(TestPlayer(), hostTransport: (_, _) => transport);
    await session.host(mode: ListenMode.wifi, name: 'Host');
    addTearDown(session.leave);
    return (session, transport);
  }

  TestPeer knock(TestHost t, String name) {
    final peer = TestPeer();
    t.connections.add(peer);
    peer.frames.add(Hello(name: name, guestId: name).encode());
    return peer;
  }

  test('a room that asks first keeps a guest at the door until the host lets them in', () async {
    final (s, t) = await hosting();
    s.setAskToJoin(true);
    final ana = knock(t, 'Ana');
    expect(ana.sent.single, isA<Waiting>());
    expect(s.knocking.values, ['Ana']);
    expect(s.listeners, isEmpty);

    s.admit(s.knocking.keys.single);
    expect(ana.sent[1], isA<Welcome>());
    expect(s.knocking, isEmpty);
    expect(s.listeners, ['Ana']);

    final budi = knock(t, 'Budi');
    s.decline(s.knocking.keys.single);
    expect((budi.sent.last as Bye).reason, Bye.declined);
    expect(s.listeners, ['Ana']);
  });

  test('a full room turns the next guest away, and says why', () async {
    final (s, t) = await hosting();
    s.setCapacity(1);
    knock(t, 'Ana');
    final budi = knock(t, 'Budi');
    expect((budi.sent.single as Bye).reason, Bye.full);
    expect(s.listeners, ['Ana']);
  });

  test('switching asking off lets in whoever was waiting', () async {
    final (s, t) = await hosting();
    s.setAskToJoin(true);
    knock(t, 'Ana');
    s.setAskToJoin(false);
    expect(s.knocking, isEmpty);
    expect(s.listeners, ['Ana']);
  });

  test('a guest waits while the host decides, and hears a no as a no', () async {
    final conn = KnockGuest(const Bye(reason: Bye.declined));
    final s = ListenTogether(TestPlayer(), guestConnection: (_, _) async => conn);
    final joining = s.join(code: 'K7Q2XM', name: 'Ana');
    await conn.hello.future;
    await Future<void>.delayed(Duration.zero);
    expect(s.awaitingHost, isTrue);
    conn.answerNow();
    await expectLater(joining, throwsA(isA<ListenException>()));
    expect((s.awaitingHost, s.role, s.problem), (false, ListenRole.none, tr.joinDeclined));
  });

  test('a guest can stop waiting without an error', () async {
    final conn = KnockGuest(const Bye());
    final s = ListenTogether(TestPlayer(), guestConnection: (_, _) async => conn);
    final joining = s.join(code: 'K7Q2XM', name: 'Ana');
    await conn.hello.future;
    await Future<void>.delayed(Duration.zero);
    s.cancelJoin();
    await joining;
    expect(s.role, ListenRole.none);
    expect(s.problem, isNull);
  });

  test('leaving the room stops its music, as walking out of a room does', () async {
    final transport = TestHost();
    final host = PlayingPlayer();
    final s = ListenTogether(host, hostTransport: (_, _) => transport);
    await s.host(mode: ListenMode.wifi, name: 'Host');
    await s.leave();
    expect(host.playing, isFalse, reason: 'the host ended it');

    final guest = PlayingPlayer();
    final conn = KnockGuest(const Welcome(hostName: 'Host', guests: ['Ana'], suggestionsAllowed: false));
    final g = ListenTogether(guest, guestConnection: (_, _) async => conn);
    final joining = g.join(code: 'K7Q2XM', name: 'Ana');
    await conn.hello.future;
    conn.answerNow();
    await joining;
    expect(g.role, ListenRole.guest);
    guest.playing = true;
    await g.leave();
    expect(guest.playing, isFalse, reason: 'the guest left');
  });

  test('a join that never got in leaves what was playing alone', () async {
    final p = PlayingPlayer();
    final conn = KnockGuest(const Bye(reason: Bye.declined));
    final s = ListenTogether(p, guestConnection: (_, _) async => conn);
    final joining = s.join(code: 'K7Q2XM', name: 'Ana');
    await conn.hello.future;
    await Future<void>.delayed(Duration.zero);
    conn.answerNow();
    await expectLater(joining, throwsA(isA<ListenException>()));
    expect(p.playing, isTrue);
  });

  test('the host removes a guest, and a blocked one can\'t come back this session', () async {
    final (s, t) = await hosting();
    final ana = knock(t, 'Ana');
    knock(t, 'Budi');
    expect(s.listeners, ['Ana', 'Budi']);

    s.remove('Ana');
    expect((ana.sent.last as Bye).reason, Bye.removed);
    expect(s.listeners, ['Budi']);
    final back = knock(t, 'Ana');
    expect(back.sent.whereType<Welcome>(), hasLength(1), reason: 'removed, not blocked: may come back');

    s.remove('Budi', block: true);
    final again = knock(t, 'budi');
    expect((again.sent.single as Bye).reason, Bye.declined, reason: 'blocked by name, any case');
    expect(s.listeners, ['Ana']);
  });

  test('a removed guest hears it in words and is out of the room', () async {
    final guest = PlayingPlayer();
    final conn = KnockGuest(const Welcome(hostName: 'Host', guests: ['Ana'], suggestionsAllowed: false));
    final g = ListenTogether(guest, guestConnection: (_, _) async => conn);
    final joining = g.join(code: 'K7Q2XM', name: 'Ana');
    await conn.hello.future;
    conn.answerNow();
    await joining;
    conn.frames.add(const Bye(reason: Bye.removed).encode());
    await Future<void>.delayed(Duration.zero);
    expect(g.role, ListenRole.none);
    expect(g.problem, tr.removedFromRoom);
  });
}
