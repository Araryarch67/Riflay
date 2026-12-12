import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:pointycastle/export.dart';
import 'package:typed_data/typed_data.dart' show Uint8Buffer;

import '../../platform/mqtt.dart';
import 'lan.dart';
import 'transport.dart';

/// Listen together over the internet, with no server of ours: a free public MQTT broker is only the meeting
/// point. Everything on it is end-to-end encrypted with a key made from the session code, so the broker sees
/// random bytes on a random-looking topic.
///
/// The code is 10 characters from [lanCodeAlphabet]. The first one picks the broker (its index in the alphabet
/// is an index into [internetBrokers]), the other nine are random. People see it as `ABCDE-FGHJK`.
///
/// Topics, all under `riflay/l1/<room>/`:
///  * `p`          retained presence, published by the host (an encrypted "open"), so a guest can tell the room
///                 exists. The host's last will, and a clean stop, replace it with an empty retained payload.
///  * `t/<peerId>` host → one guest.
///  * `g/<peerId>` one guest → host (the host subscribes to `g/+`).
///
/// Payload: 12-byte random nonce, then AES-256-GCM(ciphertext + tag) of `{"ts": <ms>, "m": "<message>"}` (and
/// `"id": <peerId>` on the `t/` and `g/` topics). The full topic is the GCM associated data, so a message can't
/// be replayed on another topic. Messages that fail to decrypt, or whose `ts` is more than two minutes off, are
/// dropped.

/// A public broker with TLS, on its MQTT [port] and (for the web build) as a secure WebSocket on [wssPort].
class InternetBroker {
  const InternetBroker(this.host, this.port, {required this.wssPort, this.keepsRetained = true});

  final String host;
  final int port;
  final int wssPort;

  /// Whether the broker hands a new subscriber the last retained message. Rooms are found without it (a guest
  /// knocks, the list asks), but a Riflay from before that finds only rooms on a broker that keeps them.
  final bool keepsRetained;
}

/// The index of a broker is part of every session code, so only ever append to this list. Checked against the
/// real brokers; test.mosquitto.org (8886) reset every connection when this was written, so it isn't here.
const internetBrokers = [
  // shortcut: broker.emqx.io stopped handing out retained messages (December 2026); hosts go to it only when the
  // others are down. Recheck it before letting rooms open there first again.
  InternetBroker('broker.emqx.io', 8883, wssPort: 8084, keepsRetained: false),
  InternetBroker('broker.hivemq.com', 8883, wssPort: 8884),
];

/// Where public rooms are listed (public_rooms.dart): `<prefix>/<room>`.
const publicListingPrefix = 'riflay/pub1';

/// Where the public rooms list asks "who's there?": every public host answers with its entry, on brokers that keep
/// no retained messages too.
const publicQueryTopic = 'riflay/pubq1';

/// Characters in a session code for the internet.
const internetCodeLength = 10;

/// Messages older or newer than this (against our clock) are dropped as replays.
const internetMaxSkew = Duration(minutes: 2);

/// Maximum encrypted payload size accepted from a public broker before AES-GCM decryption (anti-DoS).
const maxInternetCiphertextBytes = 128 * 1024;

/// PBKDF2 iteration count for stretched room keys (e.g. Blend codes).
const internetPbkdf2Iterations = 15000;

/// The host re-announces the room this often, so the retained presence never goes stale.
const internetPresenceEvery = Duration(seconds: 60);

/// A guest that has said nothing (the session layer pings every 30 s) for this long is dropped by the host.
const internetGuestIdle = Duration(seconds: 75);

class InternetException implements Exception {
  const InternetException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// No broker could be reached.
class InternetUnreachable extends InternetException {
  const InternetUnreachable()
    : super('Couldn\'t reach the listening servers. Check your internet connection and try again.');
}

/// A broker answered, but nobody is hosting this code.
class InternetRoomNotFound extends InternetException {
  const InternetRoomNotFound() : super('Couldn\'t find that session. Check the code.');
}

/// A fresh code for a room on `internetBrokers[brokerIndex]`.
String newInternetCode(int brokerIndex, [Random? random]) {
  assert(brokerIndex >= 0 && brokerIndex < internetBrokers.length);
  final r = random ?? Random.secure();
  return String.fromCharCodes([
    lanCodeAlphabet.codeUnitAt(brokerIndex),
    for (var i = 1; i < internetCodeLength; i++) lanCodeAlphabet.codeUnitAt(r.nextInt(lanCodeAlphabet.length)),
  ]);
}

/// "ABCDE-FGHJK" for a 10-character code; anything else comes back unchanged.
String formatInternetCode(String code) =>
    code.length == internetCodeLength ? '${code.substring(0, 5)}-${code.substring(5)}' : code;

/// The broker a (normalized) internet code points to, or null when the code isn't one of ours.
InternetBroker? brokerForCode(String code) {
  if (code.length != internetCodeLength || code.split('').any((c) => !lanCodeAlphabet.contains(c))) return null;
  final index = lanCodeAlphabet.indexOf(code[0]);
  return index < internetBrokers.length ? internetBrokers[index] : null;
}

/// What someone typed or pasted, as the 6-character Wi-Fi code or the 10-character internet code: upper case,
/// without spaces and hyphens. Null when it is neither.
String? normalizeCode(String input) {
  final code = input.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();
  if (code.length == 6 && code.split('').every(lanCodeAlphabet.contains)) return code;
  if (brokerForCode(code) != null) return code;
  return null;
}

Uri internetJoinLink(String code) =>
    Uri(scheme: 'riflay', host: 'listen', queryParameters: {'code': code, 'via': 'internet'});

/// Everything derived from a code: where the room is and the key that opens its messages.
class InternetRoomKeys {
  InternetRoomKeys._(this.room, this.key, this._base);

  factory InternetRoomKeys.of(String code) => InternetRoomKeys.fromSecret(utf8.encode(code));

  /// The same derivation for any shared secret. [label] and [base] keep one feature's rooms and keys apart from
  /// another's even if a secret ever repeated; Riflay Connect uses its own.
  factory InternetRoomKeys.fromSecret(
    List<int> secret, {
    String label = 'riflay-listen-v1',
    String base = 'riflay/l1',
  }) {
    final room = crypto.sha256
        .convert([...utf8.encode('$label/topic/'), ...secret])
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .substring(0, 32);
    final kdf = HKDFKeyDerivator(SHA256Digest())
      ..init(HkdfParameters(Uint8List.fromList(secret), 32, utf8.encode(label), utf8.encode('key')));
    final key = Uint8List(32);
    kdf.deriveKey(null, 0, key, 0);
    return InternetRoomKeys._(room, key, '$base/$room');
  }

  /// Stretched key derivation using PBKDF2-HMAC-SHA256 ([iterations] rounds) so short human-typed codes
  /// are dramatically harder to brute-force offline even if traffic on a public broker is recorded.
  factory InternetRoomKeys.fromStretchedSecret(
    List<int> secret, {
    required String label,
    required String base,
    int iterations = internetPbkdf2Iterations,
  }) {
    final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(utf8.encode('$label/pbkdf2')), iterations, 64));
    final derived = pbkdf2.process(Uint8List.fromList(secret));
    final key = Uint8List.fromList(derived.sublist(0, 32));
    final room = crypto.sha256
        .convert([...utf8.encode('$label/topic/'), ...derived.sublist(32, 64)])
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .substring(0, 32);
    return InternetRoomKeys._(room, key, '$base/$room');
  }

  /// 32 hex characters, the random-looking part of every topic.
  final String room;

  /// AES-256 key.
  final Uint8List key;

  final String _base;

  /// `<base>/<suffix>`: Riflay Connect lays out its own topics under the same room prefix.
  String topic(String suffix) => '$_base/$suffix';
  String get presenceTopic => '$_base/p';

  /// A guest about to join knocks here; the host answers with its presence.
  String get knockTopic => '$_base/k';
  String toGuestTopic(String peerId) => '$_base/t/$peerId';
  String fromGuestTopic(String peerId) => '$_base/g/$peerId';
  String get fromGuestsFilter => '$_base/g/+';

  /// The peer id at the end of a `g/` topic, or null for any other topic.
  String? guestOf(String topic) {
    final prefix = '$_base/g/';
    if (!topic.startsWith(prefix)) return null;
    final id = topic.substring(prefix.length);
    return RegExp(r'^[a-z0-9]{12}$').hasMatch(id) ? id : null;
  }
}

/// One decrypted payload.
typedef InternetPayload = ({String message, String? id});

/// Tracks recently seen AES-GCM nonces per topic so replayed packets captured on a public broker
/// are rejected even within [internetMaxSkew].
class InternetReplayGuard {
  InternetReplayGuard({this.maxEntries = 2048});

  final int maxEntries;
  final _seen = <String, int>{};

  /// Returns true if this `(topic, nonce)` is fresh and records it; false if it was already seen.
  bool accept(String topic, Uint8List nonce, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - (internetMaxSkew.inMilliseconds * 2);
    if (_seen.length >= maxEntries) {
      _seen.removeWhere((_, seenAt) => seenAt < cutoff);
      while (_seen.length >= maxEntries) {
        _seen.remove(_seen.keys.first);
      }
    }
    final key = '$topic:${base64Url.encode(nonce)}';
    final previous = _seen[key];
    if (previous != null && previous >= cutoff) return false;
    _seen[key] = now;
    return true;
  }

  void clear() => _seen.clear();
}

abstract final class InternetCrypto {
  static const nonceLength = 12;

  static Uint8List encrypt(Uint8List key, String topic, String message, {String? id, int? nowMs, Random? random}) {
    final r = random ?? Random.secure();
    final nonce = Uint8List.fromList([for (var i = 0; i < nonceLength; i++) r.nextInt(256)]);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List.fromList(utf8.encode(topic))));
    final plain = utf8.encode(
      jsonEncode({'ts': nowMs ?? DateTime.now().millisecondsSinceEpoch, 'm': message, 'id': ?id}),
    );
    return Uint8List.fromList([...nonce, ...cipher.process(Uint8List.fromList(plain))]);
  }

  /// Null for anything that isn't ours, exceeds [maxInternetCiphertextBytes], was altered, is for another topic,
  /// is stale, or is a replayed nonce (when [replayGuard] is supplied). A null [maxSkew] takes a message of any age
  /// (one kept on the broker for days), for a caller that checks freshness itself.
  static InternetPayload? decrypt(
    Uint8List key,
    String topic,
    Uint8List data, {
    int? nowMs,
    InternetReplayGuard? replayGuard,
    Duration? maxSkew = internetMaxSkew,
  }) {
    if (data.length < nonceLength + 16 || data.length > maxInternetCiphertextBytes) return null;
    try {
      final nonce = Uint8List.sublistView(data, 0, nonceLength);
      final cipher = GCMBlockCipher(AESEngine())
        ..init(false, AEADParameters(KeyParameter(key), 128, nonce, Uint8List.fromList(utf8.encode(topic))));
      final plain = cipher.process(Uint8List.sublistView(data, nonceLength));
      final json = jsonDecode(utf8.decode(plain));
      if (json is! Map<String, dynamic>) return null;
      final ts = json['ts'], m = json['m'], id = json['id'];
      if (ts is! int || m is! String || (id != null && id is! String)) return null;
      final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
      if (maxSkew != null && (now - ts).abs() > maxSkew.inMilliseconds) return null;
      if (replayGuard != null && !replayGuard.accept(topic, nonce, nowMs: now)) return null;
      return (message: m, id: id as String?);
    } catch (_) {
      // Wrong key, tampered, malformed: all the same to us.
      return null;
    }
  }
}

String randomInternetId([int length = 12]) {
  final r = Random.secure();
  return [for (var i = 0; i < length; i++) r.nextInt(36).toRadixString(36)].join();
}

/// One TLS connection to a broker.
class InternetLink {
  InternetLink._(this._client);

  final MqttClient _client;
  final messages = StreamController<(String, Uint8List)>.broadcast();
  final _down = Completer<void>();
  var _closing = false;

  /// Completes when the connection is gone, however it ended.
  Future<void> get down => _down.future;

  bool get isUp => _client.connectionStatus?.state == MqttConnectionState.connected;

  /// Throws when the broker can't be reached or refuses. [will] (topic) is cleared (empty, retained) if the
  /// connection dies without a goodbye.
  static Future<InternetLink> open(
    InternetBroker broker, {
    String? will,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final client =
        secureMqttClient(
            broker.host,
            tlsPort: broker.port,
            wssPort: broker.wssPort,
            clientId: 'riflay-${randomInternetId(16)}',
          )
          ..keepAlivePeriod = 20
          ..autoReconnect = false
          ..logging(on: false)
          ..setProtocolV311();
    var message = MqttConnectMessage().withClientIdentifier(client.clientIdentifier).startClean();
    if (will != null) {
      message = message.withWillTopic(will).withWillMessage('').withWillQos(MqttQos.atLeastOnce).withWillRetain();
    }
    client.connectionMessage = message;
    final link = InternetLink._(client);
    client.onDisconnected = link._onDown;
    try {
      await client.connect().timeout(timeout);
    } catch (_) {
      client.disconnect();
      rethrow;
    }
    if (!link.isUp) {
      client.disconnect();
      throw const InternetUnreachable();
    }
    client.updates!.listen((batch) {
      for (final m in batch) {
        final payload = m.payload;
        if (payload is! MqttPublishMessage) continue;
        if (!link.messages.isClosed) link.messages.add((m.topic, Uint8List.fromList(payload.payload.message)));
      }
    });
    return link;
  }

  void _onDown() {
    if (!_down.isCompleted) _down.complete();
    if (!messages.isClosed) unawaited(messages.close());
  }

  void subscribe(String topic) => _client.subscribe(topic, MqttQos.atLeastOnce);

  void publish(String topic, Uint8List data, {bool retain = false}) {
    if (!isUp) return;
    try {
      _client.publishMessage(topic, MqttQos.atLeastOnce, Uint8Buffer()..addAll(data), retain: retain);
    } catch (e) {
      debugPrint('Listen together (internet): publish: $e');
    }
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    // Let what was just published leave the socket first.
    if (isUp) await Future<void>.delayed(const Duration(milliseconds: 250));
    _client.disconnect();
    _onDown();
  }
}

class _InternetPeer implements ListenPeer {
  _InternetPeer(this.id, this._host) {
    _idle = Timer(internetGuestIdle, close);
  }

  @override
  final String id;
  final InternetHostTransport _host;
  final _in = StreamController<String>();
  late Timer _idle;

  @override
  Stream<String> get incoming => _in.stream;

  void heard(String text) {
    if (_in.isClosed) return;
    _idle.cancel();
    _idle = Timer(internetGuestIdle, close);
    _in.add(text);
  }

  @override
  void send(String message) => _host._sendTo(id, message);

  @override
  Future<void> close() async {
    _idle.cancel();
    _host._peerGone(id);
    if (!_in.isClosed) await _in.close();
  }
}

/// The host side over the internet, with transparent broker auto-reconnect and state resync.
class InternetHostTransport implements ListenHostTransport {
  InternetHostTransport({this.maxGuests = 16, Random? random, @visibleForTesting this.onlyBroker})
    : _random = random ?? Random.secure();

  final int maxGuests;

  /// The index of the one broker to host on, for a check against it.
  final int? onlyBroker;
  final Random _random;

  final _peers = StreamController<ListenPeer>.broadcast();
  final _open = <String, _InternetPeer>{};
  final _pendingPerPeer = <String, List<String>>{};
  final _replayGuard = InternetReplayGuard();
  InternetLink? _link;
  InternetRoomKeys? _keys;
  InternetBroker? _broker;
  String? _code;
  Timer? _presence;
  StreamSubscription<(String, Uint8List)>? _sub;
  var _stopped = false;
  var _reconnecting = false;

  /// Ten characters, e.g. "K7Q2XM9HTA". Known after [start].
  @override
  String get code => formatInternetCode(_code!);

  /// The code as the broker index is encoded in it, without the hyphen.
  String get rawCode => _code!;

  @override
  Uri get joinLink => internetJoinLink(_code!);

  @override
  Stream<ListenPeer> get peers => _peers.stream;

  @override
  Future<void> start() async {
    final order = onlyBroker != null
        ? [onlyBroker!]
        : (List<int>.generate(internetBrokers.length, (i) => i)..shuffle(_random));
    // A broker that keeps retained messages first: a guest on an older Riflay can find the room there.
    mergeSort(
      order,
      compare: (a, b) => (internetBrokers[a].keepsRetained ? 0 : 1) - (internetBrokers[b].keepsRetained ? 0 : 1),
    );
    for (final index in order) {
      final code = newInternetCode(index, _random);
      final keys = InternetRoomKeys.of(code);
      try {
        _link = await InternetLink.open(internetBrokers[index], will: keys.presenceTopic);
        _broker = internetBrokers[index];
        _code = code;
        _keys = keys;
        break;
      } catch (e) {
        debugPrint('Listen together (internet): ${internetBrokers[index].host}: $e');
      }
    }
    final link = _link;
    if (link == null) throw const InternetUnreachable();
    _attachHostLink(link);
    // Re-publish retained presence shortly after room creation so guests joining immediately always see it.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        if (!_stopped) _announce();
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (!_stopped) _announce();
      }),
    );
    _presence?.cancel();
    _presence = Timer.periodic(internetPresenceEvery, (_) => _announce());
  }

  void _attachHostLink(InternetLink link) {
    _sub?.cancel();
    _sub = link.messages.stream.listen(_onMessage);
    link.subscribe(_keys!.fromGuestsFilter);
    link.subscribe(_keys!.knockTopic);
    link.subscribe(publicQueryTopic);
    _announce();
    // Flush any state messages queued while reconnecting.
    for (final entry in _pendingPerPeer.entries.toList()) {
      for (final msg in entry.value) {
        _publishTo(entry.key, msg);
      }
    }
    _pendingPerPeer.clear();
    unawaited(
      link.down.then((_) {
        if (!_stopped && identical(_link, link)) {
          unawaited(_reconnectHost());
        }
      }),
    );
  }

  Future<void> _reconnectHost() async {
    if (_reconnecting || _stopped || _broker == null || _keys == null) return;
    _reconnecting = true;
    const delays = [1, 2, 3, 5, 8, 12, 15, 20];
    try {
      for (var i = 0; i < delays.length && !_stopped; i++) {
        debugPrint('Listen together (internet) host reconnecting (${i + 1}/${delays.length})...');
        await Future<void>.delayed(Duration(seconds: delays[i]));
        if (_stopped) return;
        try {
          final fresh = await InternetLink.open(_broker!, will: _keys!.presenceTopic);
          if (_stopped) {
            await fresh.close();
            return;
          }
          _link = fresh;
          // Refresh guest idle timers so guests aren't falsely expired during the broker blip.
          for (final peer in _open.values) {
            peer._idle.cancel();
            peer._idle = Timer(internetGuestIdle, peer.close);
          }
          _attachHostLink(fresh);
          debugPrint('Listen together (internet) host reconnected & presence restored');
          return;
        } catch (e) {
          debugPrint('Listen together (internet) host reconnect failed: $e');
        }
      }
      if (!_stopped) unawaited(stop());
    } finally {
      _reconnecting = false;
    }
  }

  void _announce() {
    final keys = _keys!;
    _link?.publish(keys.presenceTopic, InternetCrypto.encrypt(keys.key, keys.presenceTopic, 'open'), retain: true);
    announceListing();
  }

  /// The room's public entry (public_rooms.dart), or null for a private room. Asked on every announcement.
  Uint8List? Function()? listing;
  String? _listedTopic;

  /// Publishes the public entry now (and with every presence), or takes it down once [listing] is gone. The broker keeps it (retained), so whoever opens the list sees the room at once.
  void announceListing() {
    final code = _code, link = _link;
    if (code == null || link == null || _stopped) return;
    final entry = listing?.call();
    final topic = '$publicListingPrefix/${_keys!.room}';
    if (entry == null) {
      if (_listedTopic != null) link.publish(_listedTopic!, Uint8List(0), retain: true);
      _listedTopic = null;
      return;
    }
    link.publish(topic, entry, retain: true);
    _listedTopic = topic;
  }

  DateTime? _answeredAt;

  /// Presence (and the public entry) again, at once, for someone who just arrived: a broker that keeps no retained
  /// message never shows them the last one. At most every two seconds, whoever asks.
  void _answer() {
    final now = DateTime.now();
    if (_answeredAt != null && now.difference(_answeredAt!) < const Duration(seconds: 2)) return;
    _answeredAt = now;
    _announce();
  }

  void _onMessage((String, Uint8List) event) {
    final keys = _keys!;
    if (event.$1 == keys.knockTopic) {
      // Only someone with the code can make the host answer.
      if (InternetCrypto.decrypt(keys.key, event.$1, event.$2)?.message == 'knock') _answer();
      return;
    }
    if (event.$1 == publicQueryTopic) {
      if (listing != null) _answer();
      return;
    }
    final id = keys.guestOf(event.$1);
    if (id == null || event.$2.isEmpty) return;
    final payload = InternetCrypto.decrypt(keys.key, event.$1, event.$2, replayGuard: _replayGuard);
    if (payload == null || payload.id != id) return;
    var peer = _open[id];
    if (peer == null) {
      if (_open.length >= maxGuests || _peers.isClosed) return;
      peer = _open[id] = _InternetPeer(id, this);
      _peers.add(peer);
    }
    peer.heard(payload.message);
  }

  void _publishTo(String id, String message) {
    final keys = _keys;
    if (keys == null || _stopped) return;
    final topic = keys.toGuestTopic(id);
    _link?.publish(topic, InternetCrypto.encrypt(keys.key, topic, message, id: id));
  }

  void _sendTo(String id, String message) {
    if (_stopped || _keys == null) return;
    if (_link?.isUp == true) {
      _publishTo(id, message);
    } else {
      // Keep the latest few state packets so guests immediately resync once the broker link returns.
      final q = _pendingPerPeer.putIfAbsent(id, () => <String>[]);
      q.add(message);
      if (q.length > 6) q.removeAt(0);
    }
  }

  void _peerGone(String id) {
    _open.remove(id);
    _pendingPerPeer.remove(id);
  }

  @override
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _presence?.cancel();
    final keys = _keys, link = _link;
    if (keys != null) link?.publish(keys.presenceTopic, Uint8List(0), retain: true);
    if (_listedTopic case final topic?) link?.publish(topic, Uint8List(0), retain: true);
    await _sub?.cancel();
    for (final p in _open.values.toList()) {
      unawaited(p.close());
    }
    _open.clear();
    _pendingPerPeer.clear();
    if (!_peers.isClosed) await _peers.close();
    await link?.close();
  }
}

class InternetGuestConnection implements ListenGuestConnection {
  InternetGuestConnection._(this._broker, this._link, this._keys, this._peerId) {
    _attachGuestLink(_link);
  }

  final InternetBroker _broker;
  InternetLink _link;
  final InternetRoomKeys _keys;
  final String _peerId;
  final _in = StreamController<String>();
  final _replayGuard = InternetReplayGuard();
  final _pendingOut = <String>[];
  String? _lastHello;
  StreamSubscription<(String, Uint8List)>? _sub;
  Timer? _presenceGrace;
  var _closed = false;
  var _reconnecting = false;

  @override
  Stream<String> get incoming => _in.stream;

  void _attachGuestLink(InternetLink link) {
    _sub?.cancel();
    _sub = link.messages.stream.listen(_onMessage);
    link.subscribe(_keys.toGuestTopic(_peerId));
    link.subscribe(_keys.presenceTopic);
    // Flush queued messages; if reconnecting, re-send the initial hello so the host pushes a fresh state resync!
    if (_pendingOut.isNotEmpty) {
      for (final msg in _pendingOut.toList()) {
        _publish(msg);
      }
      _pendingOut.clear();
    }
    unawaited(
      link.down.then((_) {
        if (!_closed && identical(_link, link)) {
          unawaited(_reconnectGuest());
        }
      }),
    );
  }

  Future<void> _reconnectGuest() async {
    if (_reconnecting || _closed) return;
    _reconnecting = true;
    const delays = [1, 2, 3, 5, 8, 12, 15, 20];
    try {
      for (var i = 0; i < delays.length && !_closed; i++) {
        debugPrint('Listen together (internet) guest reconnecting (${i + 1}/${delays.length})...');
        await Future<void>.delayed(Duration(seconds: delays[i]));
        if (_closed) return;
        try {
          final fresh = await InternetLink.open(_broker, timeout: const Duration(seconds: 10));
          if (_closed) {
            await fresh.close();
            return;
          }
          _link = fresh;
          _attachGuestLink(fresh);
          // Trigger immediate host state resync by re-sending hello/ping after reconnect.
          if (_lastHello != null) {
            _publish(_lastHello!);
          }
          debugPrint('Listen together (internet) guest reconnected & requested resync');
          return;
        } catch (e) {
          debugPrint('Listen together (internet) guest reconnect failed: $e');
        }
      }
      _end();
    } finally {
      _reconnecting = false;
    }
  }

  /// Joins the room [code] (a normalized 10-character code), automatically retrying transient broker delays
  /// when a room was just created. Throws [InternetUnreachable] when the broker can't be reached and
  /// [InternetRoomNotFound] when nobody hosts the code after retries.
  static Future<InternetGuestConnection> connect(
    String code, {
    Duration timeout = const Duration(seconds: 12),
    int maxAttempts = 3,
  }) async {
    final broker = brokerForCode(code);
    if (broker == null) throw const InternetRoomNotFound();
    final keys = InternetRoomKeys.of(code);
    final perAttempt = Duration(milliseconds: (timeout.inMilliseconds / maxAttempts).round().clamp(4000, 12000));
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await _connectOnce(broker, keys, timeout: perAttempt);
      } catch (e) {
        lastError = e;
        debugPrint('Listen together (internet) join attempt $attempt/$maxAttempts failed: $e');
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 900 * attempt));
        }
      }
    }
    if (lastError is InternetException) throw lastError;
    throw const InternetRoomNotFound();
  }

  static Future<InternetGuestConnection> _connectOnce(
    InternetBroker broker,
    InternetRoomKeys keys, {
    required Duration timeout,
  }) async {
    final peerId = randomInternetId();
    final InternetLink link;
    try {
      link = await InternetLink.open(broker, timeout: timeout);
    } catch (e) {
      debugPrint('Listen together (internet): ${broker.host}: $e');
      throw const InternetUnreachable();
    }
    final present = Completer<void>();
    final toMe = <String>[];
    final sub = link.messages.stream.listen((event) {
      if (event.$1 == keys.presenceTopic) {
        if (!present.isCompleted && InternetCrypto.decrypt(keys.key, event.$1, event.$2)?.message == 'open') {
          present.complete();
        }
      } else if (event.$1 == keys.toGuestTopic(peerId)) {
        // Can't happen before our Hello, but never lose one.
        final p = InternetCrypto.decrypt(keys.key, event.$1, event.$2);
        if (p != null && p.id == peerId) toMe.add(p.message);
      }
    });
    link.subscribe(keys.toGuestTopic(peerId));
    link.subscribe(keys.presenceTopic);
    // Knock, and again until the host answers: its retained presence may never come (a broker that keeps none).
    void knock() => link.publish(keys.knockTopic, InternetCrypto.encrypt(keys.key, keys.knockTopic, 'knock'));
    knock();
    final knocking = Timer.periodic(const Duration(milliseconds: 1500), (_) => knock());
    unawaited(present.future.whenComplete(knocking.cancel));
    try {
      await Future.any([present.future, link.down.then((_) => throw const InternetUnreachable())]).timeout(timeout);
    } on TimeoutException {
      knocking.cancel();
      await sub.cancel();
      await link.close();
      throw const InternetRoomNotFound();
    } catch (_) {
      knocking.cancel();
      await sub.cancel();
      await link.close();
      rethrow;
    }
    await sub.cancel();
    final conn = InternetGuestConnection._(broker, link, keys, peerId);
    for (final m in toMe) {
      conn._in.add(m);
    }
    return conn;
  }

  void _onMessage((String, Uint8List) event) {
    if (event.$1 == _keys.presenceTopic) {
      if (event.$2.isEmpty) {
        // Grace period before closing: if the host's broker connection blipped and fired its
        // Last Will, wait 8s for the host to reconnect and re-announce 'open' instead of dropping immediately.
        _presenceGrace ??= Timer(const Duration(seconds: 8), _end);
      } else {
        final p = InternetCrypto.decrypt(_keys.key, event.$1, event.$2);
        if (p?.message == 'open') {
          _presenceGrace?.cancel();
          _presenceGrace = null;
          // Host just re-announced after a reconnect: request a fresh playback state resync.
          if (_lastHello != null) _publish(_lastHello!);
        }
      }
      return;
    }
    if (event.$1 != _keys.toGuestTopic(_peerId)) return;
    final payload = InternetCrypto.decrypt(_keys.key, event.$1, event.$2, replayGuard: _replayGuard);
    if (payload == null || payload.id != _peerId || _in.isClosed) return;
    _presenceGrace?.cancel();
    _presenceGrace = null;
    _in.add(payload.message);
  }

  void _end() {
    _closed = true;
    _presenceGrace?.cancel();
    _presenceGrace = null;
    if (!_in.isClosed) unawaited(_in.close());
  }

  void _publish(String message) {
    final topic = _keys.fromGuestTopic(_peerId);
    _link.publish(topic, InternetCrypto.encrypt(_keys.key, topic, message, id: _peerId));
  }

  @override
  void send(String message) {
    if (_closed) return;
    // Remember the first hello message so we can re-send it to trigger an instant host resync after reconnect.
    _lastHello ??= message;
    if (_link.isUp) {
      _publish(message);
    } else {
      _pendingOut.add(message);
      if (_pendingOut.length > 8) _pendingOut.removeAt(0);
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _presenceGrace?.cancel();
    await _sub?.cancel();
    _end();
    await _link.close();
  }
}
