import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/listen_together/listen_together.dart';
import 'package:riflay/services/listen_together/protocol.dart';
import 'package:riflay/services/listen_together/transport.dart';
import 'package:riflay/ui/pages/listen_together_page.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestPlayer extends PlayerController {
  final song = Track.youtube(
    videoId: 'current',
    title: 'Current',
    artist: 'Artist',
    duration: const Duration(minutes: 10),
  );
  final requested = <Track>[];
  final seeks = <Duration>[];
  @override
  Track get currentTrack => song;
  @override
  List<Track> get queue => [song, ...requested];

  /// What [queueAfter] was told to queue after, each time.
  final afters = <Set<String>>[];
  @override
  Future<void> queueAfter(List<Track> tracks, {required Set<String> after}) async {
    afters.add({...after});
    requested.addAll(tracks);
  }

  @override
  Future<void> seek(Duration to) async {
    seeks.add(to);
  }
}

class TestPeer implements ListenPeer {
  final frames = StreamController<String>.broadcast(sync: true);
  final sent = <ListenMessage>[];
  @override
  String get id => 'peer';
  @override
  Stream<String> get incoming => frames.stream;
  @override
  void send(String message) => sent.add(ListenMessage.decode(message)!);
  @override
  Future<void> close() async {
    await frames.close();
  }
}

class TestHost implements ListenHostTransport {
  final connections = StreamController<ListenPeer>.broadcast(sync: true);
  @override
  String get code => 'K7Q2XM';
  @override
  Uri get joinLink => Uri.parse('riflay://listen?code=$code');
  @override
  Stream<ListenPeer> get peers => connections.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {
    await connections.close();
  }
}

class TestGuest implements ListenGuestConnection {
  final frames = StreamController<String>.broadcast(sync: true);
  final sent = <ListenMessage>[];
  @override
  Stream<String> get incoming => frames.stream;
  @override
  void send(String message) {
    final decoded = ListenMessage.decode(message)!;
    sent.add(decoded);
    if (decoded is Hello) {
      frames.add(const Welcome(hostName: 'Host', guests: ['Guest'], suggestionsAllowed: true).encode());
      // Hosts send the initial state right after Welcome, before join() resumes.
      frames.add(
        const PlaybackState(
          track: SharedTrack(videoId: 'current', title: 'Current', artist: 'Artist'),
          playing: false,
          positionMs: 0,
          sentAtMs: 0,
        ).encode(),
      );
    }
  }

  @override
  Future<void> close() async {
    await frames.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('room chat aligns own bubbles to the right and sends from the composer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(500, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final player = TestPlayer();
    final transport = TestHost();
    final session = ListenTogether(player, hostTransport: (_, _) => transport);
    ListenTogether.use(player, session);
    await tester.runAsync(() => session.host(mode: ListenMode.wifi, name: 'Host'));
    final peer = TestPeer();
    transport.connections.add(peer);
    peer.frames.add(const Hello(name: 'Host', guestId: 'other').encode());
    peer.frames.add(const ChatSend('Incoming bubble').encode());
    session.sendChat('Outgoing bubble');
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerScope(
          controller: player,
          child: ShellScope(
            compact: true,
            width: 500,
            open: (_, {location}) {},
            openCollection: (_) {},
            openQueue: () {},
            openNowPlaying: () {},
            openLyrics: () {},
            openDownloads: () {},
            importFromYoutube: () {},
            addFiles: () {},
            addFolder: null,
            child: const Scaffold(body: ListenTogetherPage()),
          ),
        ),
      ),
    );
    await tester.pump();
    // Open the dedicated Room Chat page from ListenTogetherPage.
    await tester.tap(find.text(tr.roomChat));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Incoming bubble')).dx,
      lessThan(tester.getCenter(find.text('Outgoing bubble')).dx),
    );
    final send = find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == tr.roomChatSend);
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    final composer = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == tr.roomChatHint,
    );
    await tester.enterText(composer, 'From the composer');
    await tester.pump();
    await tester.tap(send);
    await tester.pump();
    expect(session.chat.last.text, 'From the composer');
    expect(tester.widget<TextField>(composer).controller!.text, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    player.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the host copies the session code with one tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final player = TestPlayer();
    final transport = TestHost();
    final session = ListenTogether(player, hostTransport: (_, _) => transport);
    ListenTogether.use(player, session);
    await tester.runAsync(() => session.host(mode: ListenMode.internet, name: 'Host'));
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerScope(
          controller: player,
          child: ShellScope(
            compact: true,
            width: 500,
            open: (_, {location}) {},
            openCollection: (_) {},
            openQueue: () {},
            openNowPlaying: () {},
            openLyrics: () {},
            openDownloads: () {},
            importFromYoutube: () {},
            addFiles: () {},
            addFolder: null,
            child: const Scaffold(body: ListenTogetherPage()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(tr.copy));
    await tester.pump();
    expect(copied, session.code);
    expect(find.text(tr.copied), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    player.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  test('room chat is host-confirmed, attributed to the peer and cleared on leave', () async {
    final player = TestPlayer();
    final transport = TestHost();
    final session = ListenTogether(player, hostTransport: (_, _) => transport);
    await session.host(mode: ListenMode.wifi, name: 'Host');
    final peer = TestPeer();
    transport.connections.add(peer);
    peer.frames.add(const ChatSend('before hello').encode());
    expect(session.chat, isEmpty);
    peer.frames.add(const Hello(name: 'Host', guestId: 'guest').encode());
    peer.frames.add(const ChatSend('hello everyone').encode());
    expect(session.chat.single.name, 'Host');
    expect(session.isOwnChat(session.chat.single), isFalse, reason: 'two participants can share a name');
    expect(peer.sent.whereType<RoomChat>().single.text, 'hello everyone');
    session.sendChat('welcome');
    expect(session.chat.last.name, 'Host');
    expect(session.isOwnChat(session.chat.last), isTrue);
    expect(player.requested, isEmpty);
    expect(player.seeks, isEmpty);
    await session.leave();
    expect(session.chat, isEmpty);
    await player.player.dispose();
    player.dispose();
  });

  test('host enforces suggestions and seek permissions on incoming messages', () async {
    final player = TestPlayer();
    final transport = TestHost();
    final session = ListenTogether(player, hostTransport: (_, _) => transport);
    await session.host(mode: ListenMode.wifi, name: 'Host');
    final peer = TestPeer();
    transport.connections.add(peer);
    const suggestion = Suggest(
      SharedTrack(videoId: 'next', title: 'Next', artist: 'Artist'),
      from: 'Spoofed',
    );
    // A connected peer must identify itself before requesting anything.
    peer.frames.add(suggestion.encode());
    expect(player.requested, isEmpty);
    peer.frames.add(const Hello(name: 'Guest', guestId: 'guest').encode());
    expect(peer.sent.whereType<Welcome>().last.seekingAllowed, isFalse);
    peer.frames.add(suggestion.encode());
    expect(player.requested.single.videoId, 'next');
    await session.setSuggestionsAllowed(false);
    peer.frames.add(suggestion.encode());
    expect(player.requested, hasLength(1));
    peer.frames.add(const SeekRequest(480000, videoId: 'current').encode());
    expect(player.seeks, isEmpty);
    await session.setSeekingAllowed(true);
    expect(peer.sent.whereType<Welcome>().last.seekingAllowed, isTrue);
    expect(peer.sent.whereType<Welcome>().last.suggestionsAllowed, isFalse);
    peer.frames.add(const SeekRequest(480000, videoId: 'current').encode());
    expect(player.seeks, [const Duration(minutes: 8)]);
    peer.frames.add(const SeekRequest(480000, videoId: 'previous-song').encode());
    peer.frames.add(const SeekRequest(900000, videoId: 'current').encode());
    peer.frames.add('{"t":"seek","pos":-1,"videoId":"current"}');
    expect(player.seeks, hasLength(1));
    await session.setSeekingAllowed(false);
    peer.frames.add(const SeekRequest(0, videoId: 'current').encode());
    expect(player.seeks, hasLength(1));
    await session.leave();
    session.dispose();
  });

  test('guest receives host-confirmed chat once and sends text without changing playback', () async {
    final player = TestPlayer();
    final connection = TestGuest();
    final session = ListenTogether(player, guestConnection: (_, _) async => connection);
    await session.join(mode: ListenMode.wifi, code: 'K7Q2XM', name: 'Guest');
    await Future<void>.delayed(Duration.zero);
    final initialSeeks = player.seeks.length;
    const message = RoomChat(id: 'host-1', name: 'Host', text: 'Welcome', at: 100);
    connection.frames.add(message.encode());
    connection.frames.add(message.encode());
    expect(session.chat, hasLength(1));
    expect(session.chat.single.text, 'Welcome');
    expect(session.isOwnChat(session.chat.single), isFalse, reason: 'messages from older hosts have no sender ID');
    session.sendChat('Hello');
    expect(connection.sent.whereType<ChatSend>().single.text, 'Hello');
    expect(session.chat, hasLength(1), reason: 'The host confirms messages for everyone');
    final hello = connection.sent.whereType<Hello>().single;
    connection.frames.add(
      RoomChat(id: 'host-2', name: 'Guest', text: 'Hello', at: 110, sender: 'guest:${hello.guestId}').encode(),
    );
    expect(session.isOwnChat(session.chat.last), isTrue);
    expect(player.seeks.length, initialSeeks);
    await session.leave();
    expect(session.chat, isEmpty);
    await player.player.dispose();
    player.dispose();
  });

  test('guest sends next-song and seek requests and receives live permission changes', () async {
    final player = TestPlayer();
    final connection = TestGuest();
    final session = ListenTogether(player, guestConnection: (_, _) async => connection);
    await session.join(code: 'K7Q2XM', name: 'Guest');
    await Future<void>.delayed(Duration.zero);
    expect(session.hostTrack?.videoId, 'current', reason: 'initial state must survive the welcome handshake');
    expect(session.role, ListenRole.guest);
    await session.suggest(Track.youtube(videoId: 'next', title: 'Next', artist: 'Artist'));
    expect(connection.sent.whereType<Suggest>().single.track.videoId, 'next');
    expect(session.requestSeek(const Duration(minutes: 8)), isTrue);
    expect(connection.sent.whereType<SeekRequest>(), isEmpty);
    connection.frames.add(
      const Welcome(hostName: 'Host', guests: ['Guest'], suggestionsAllowed: false, seekingAllowed: true).encode(),
    );
    expect(session.suggestionsAllowed, isFalse);
    expect(session.seekingAllowed, isTrue);
    await session.suggest(player.song);
    expect(connection.sent.whereType<Suggest>(), hasLength(1));
    session.requestSeek(const Duration(minutes: 8));
    final seek = connection.sent.whereType<SeekRequest>().single;
    expect(seek.positionMs, 480000);
    expect(seek.videoId, 'current');
    connection.frames.add(const Welcome(hostName: 'Host', guests: [], suggestionsAllowed: true).encode());
    session.requestSeek(const Duration(seconds: 2));
    expect(connection.sent.whereType<SeekRequest>(), hasLength(1));
    await session.leave();
    expect(session.requestSeek(const Duration(seconds: 2)), isFalse);
    session.dispose();
  });

  test('songs friends add go into the host\'s queue in the order they came', () async {
    final player = TestPlayer();
    final transport = TestHost();
    final session = ListenTogether(player, hostTransport: (_, _) => transport);
    await session.host(mode: ListenMode.wifi, name: 'Host');
    final ana = TestPeer(), budi = TestPeer();
    for (final (peer, name) in [(ana, 'Ana'), (budi, 'Budi')]) {
      transport.connections.add(peer);
      peer.frames.add(Hello(name: name, guestId: name).encode());
    }
    expect(session.listeners, ['Ana', 'Budi'], reason: 'the host sees who joined, by name');
    ana.frames.add(
      const Suggest(
        SharedTrack(videoId: 'a', title: 'A', artist: 'X'),
        from: 'Ana',
      ).encode(),
    );
    budi.frames.add(
      const Suggest(
        SharedTrack(videoId: 'b', title: 'B', artist: 'X'),
        from: 'Budi',
      ).encode(),
    );
    expect(player.requested.map((t) => t.videoId), ['a', 'b']);
    expect(player.afters.first, isEmpty, reason: 'the first goes right after the current song');
    expect(player.afters.last, contains(player.requested.first.id), reason: 'the second goes after the first');
    await session.leave();
    session.dispose();
  });

  test('a guest picking a song adds it to the host\'s queue and stays in the session', () async {
    final player = TestPlayer();
    final connection = TestGuest();
    final session = ListenTogether(player, guestConnection: (_, _) async => connection);
    ListenTogether.use(player, session);
    await session.join(code: 'K7Q2XM', name: 'Guest');
    await Future<void>.delayed(Duration.zero);
    final events = <String>[];
    final sub = session.events.listen(events.add);
    await player.playList([Track.youtube(videoId: 'mine', title: 'Mine', artist: 'Artist')], 0);
    await Future<void>.delayed(Duration.zero);
    expect(connection.sent.whereType<Suggest>().single.track.videoId, 'mine');
    expect(session.role, ListenRole.guest, reason: 'picking a song no longer leaves the session');
    expect(events, ['Added Mine to Host\'s queue']);
    // The host turned adding songs off: nothing is sent, and the guest is told why.
    connection.frames.add(const Welcome(hostName: 'Host', guests: ['Guest'], suggestionsAllowed: false).encode());
    await player.playList([Track.youtube(videoId: 'other', title: 'Other', artist: 'Artist')], 0);
    await Future<void>.delayed(Duration.zero);
    expect(connection.sent.whereType<Suggest>(), hasLength(1));
    expect(events.last, 'Host isn\'t taking songs right now.');
    await sub.cancel();
    await session.leave();
    session.dispose();
  });

  test('old hosts deny guest seeks by default; invalid requests are discarded', () {
    final legacy = ListenMessage.decode('{"t":"welcome","name":"Host","guests":[],"suggest":true}') as Welcome;
    expect(legacy.seekingAllowed, isFalse);
    for (final pos in ['-1', '1.5', '"480000"', 'null']) {
      expect(ListenMessage.decode('{"t":"seek","pos":$pos,"videoId":"current"}'), isNull);
    }
    const request = SeekRequest(480000, videoId: 'current');
    expect(ListenMessage.decode(request.encode())!.encode(), request.encode());
  });

  test('Tebak Lagu mystery clip on guest does not spam Suggest or Added ??? toast', () async {
    final player = _GameClipTestPlayer();
    final connection = TestGuest();
    final session = ListenTogether(player, guestConnection: (_, _) async => connection);
    ListenTogether.use(player, session);
    await session.join(code: 'K7Q2XM', name: 'Guest');
    await Future<void>.delayed(Duration.zero);
    final events = <String>[];
    final sub = session.events.listen(events.add);

    connection.frames.add(
      GameStateMsg({
        'phase': 'playingClip',
        'round': 1,
        'totalRounds': 5,
        'guessSeconds': 15,
        'stage': 0,
        'clipVideoId': 'secret12345',
        'clipStartedAtMs': 1000,
        'clipDurationSec': 1,
        'scores': const {'Host': 0, 'Guest': 0},
        'recentGuesses': const <Object>[],
        'catalog': const <String>[],
      }).encode(),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(player.playedDuringFollow, ['secret12345']);
    expect(connection.sent.whereType<Suggest>(), isEmpty);
    expect(events.where((e) => e.contains('???')), isEmpty);
    // Also verify manual suggest of a mystery clip or during active game is blocked
    await session.suggest(Track.youtube(videoId: 'secret12345', title: '???', artist: 'Tebak Lagu'), announce: true);
    expect(connection.sent.whereType<Suggest>(), isEmpty);
    expect(events.where((e) => e.contains('???')), isEmpty);

    await sub.cancel();
    await session.leave();
    session.dispose();
  });
}

class _GameClipTestPlayer extends TestPlayer {
  final playedDuringFollow = <String>[];

  @override
  Future<void> playList(List<Track> tracks, int index, {String? from, bool shuffled = false}) async {
    final session = ListenTogether.of(this);
    if (session.role == ListenRole.guest && !session.followingHost) {
      return session.suggest(tracks[index], announce: true);
    }
    playedDuringFollow.add(tracks[index].videoId!);
  }
}
