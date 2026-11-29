import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../listen_together/internet.dart';
import '../listen_together/protocol.dart' show SharedTrack;
import 'connect_channel.dart';
import 'connect_protocol.dart';
import 'connect_rtc.dart';
import 'connect_share.dart';
import 'connect_store.dart';

enum ConnectLinkState { disconnected, connecting, connected }

/// Why pairing didn't work, for the screen to say in words.
enum ConnectPairProblem { badCode, unreachable, notFound, denied }

class ConnectPairException implements Exception {
  const ConnectPairException(this.problem);
  final ConnectPairProblem problem;
  @override
  String toString() => 'ConnectPairException($problem)';
}

/// The controller's side of Riflay Connect: pairs with a desktop, then keeps one connection to the room of that
/// pairing, sends commands and shows the state the desktop reports. It never plays anything itself.
///
/// When the connection drops, or the desktop goes quiet, [state] becomes [ConnectLinkState.disconnected] and it
/// tries again after a growing wait ([connectBackoff]) until [disconnect] is called.
class ConnectController extends ChangeNotifier {
  ConnectController({
    Future<ConnectStore> Function()? openStore,
    ConnectLinkOpener? opener,
    this.deviceName = 'Riflay',
    Random? random,
    int Function()? clock,
    this.pairTimeout = connectPairingWindow,
    this.hostSilence = connectHostSilence,
    this.syncEvery = connectSyncEvery,
    Duration Function(int attempt)? backoff,
  }) : _openStore = openStore ?? ConnectStore.open,
       _open = opener ?? openConnectLink,
       _random = random ?? Random.secure(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _backoff = backoff ?? connectBackoff;

  static final instance = ConnectController(deviceName: defaultConnectDeviceName());

  final Future<ConnectStore> Function() _openStore;
  final ConnectLinkOpener _open;
  final Random _random;
  final int Function() _clock;
  final Duration Function(int) _backoff;
  final Duration pairTimeout;
  final Duration hostSilence;
  final Duration syncEvery;

  /// What this device calls itself when it asks to pair (the OS name and a few characters, never an account).
  final String deviceName;

  /// Sharing collections over the same room; the screen sets it (it needs the player).
  ConnectShare? share;

  /// Playing shared songs from the desktop over a direct connection; the screen sets it too.
  ConnectRtc? rtc;

  ConnectStore? _store;
  var _loaded = false;
  var _hosts = <ConnectPeer>[];
  ConnectPeer? _active;
  var _state = ConnectLinkState.disconnected;
  ConnectState? _remote;
  int _remoteAt = 0;
  int _n = 0;
  int _attempts = 0;
  int _session = 0;
  ConnectLink? _link;
  ConnectChannel? _channel;
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _retry, _keepAlive, _silence;

  /// Tracks optimistic overrides sent to the desktop: `{fieldKey: (seqN, expiresAtMs)}` so in-flight stale
  /// states from before the desktop processed our command never snap the UI backwards.
  final Map<String, ({int n, int untilMs})> _pending = {};

  static const _optimisticHoldMs = 2000;

  bool get loaded => _loaded;

  /// Desktops this device is paired with.
  List<ConnectPeer> get hosts => List.unmodifiable(_hosts);

  /// The desktop being controlled (or being reached), if any.
  ConnectPeer? get active => _active;

  ConnectLinkState get state => _state;

  /// The last state the desktop reported; kept while disconnected so the screen doesn't empty.
  ConnectState? get remote => _remote;

  /// How far the current song is now, counted on from the last report.
  Duration get position => _remote?.positionAt(_clock(), _remoteAt) ?? Duration.zero;

  Future<void> load() async {
    if (_loaded) return;
    final store = _store = await _openStore();
    _hosts = store.hosts;
    _loaded = true;
    notifyListeners();
  }

  // --- Pairing -----------------------------------------------------------------------------------------------

  /// Pairs with the desktop showing [input] (a typed code or a scanned link) and starts controlling it. Throws
  /// [ConnectPairException]; waits for the desktop's owner to confirm, up to [pairTimeout].
  Future<void> pair(String input) async {
    if (!_loaded) await load();
    final code = connectCodeFrom(input);
    final broker = code == null ? null : brokerForCode(code);
    if (code == null || broker == null) throw const ConnectPairException(ConnectPairProblem.badCode);
    final keys = ConnectKeys.pairing(code);
    final peerId = newConnectPeerId();
    final mine = ConnectPairingKey.generate(_random);
    final ConnectLink link;
    try {
      link = await _open(broker);
    } catch (e) {
      debugPrint('Riflay Connect: ${broker.host}: $e');
      throw const ConnectPairException(ConnectPairProblem.unreachable);
    }
    final reply = Completer<Map<String, dynamic>>();
    final listening = link.messages.listen((e) {
      if (e.$1 != keys.pairingTo(peerId) || reply.isCompleted) return;
      final m = ConnectChannel.decode(keys.key, e.$1, e.$2);
      if (m != null) reply.complete(m);
    });
    try {
      link.subscribe(keys.pairingTo(peerId));
      final topic = keys.pairingFrom(peerId);
      link.publish(
        topic,
        ConnectChannel.encode(keys.key, topic, {
          't': 'hello',
          'v': connectProtocolVersion,
          'name': deviceName,
          'pub': base64Of(mine.publicKey),
        }),
      );
      final Map<String, dynamic> answer;
      try {
        answer = await Future.any([
          reply.future,
          link.down.then<Map<String, dynamic>>((_) => throw const ConnectPairException(ConnectPairProblem.unreachable)),
        ]).timeout(pairTimeout);
      } on TimeoutException {
        throw const ConnectPairException(ConnectPairProblem.notFound);
      }
      if (answer['t'] == 'deny') throw const ConnectPairException(ConnectPairProblem.denied);
      final secret = _openGrant(answer, mine, code);
      if (secret == null) throw const ConnectPairException(ConnectPairProblem.notFound);
      final name = cleanConnectName(answer['name']);
      final host = ConnectPeer(
        id: newConnectPeerId(),
        name: name,
        secret: secret,
        broker: internetBrokers.indexOf(broker),
        addedAtMs: _clock(),
      );
      _hosts = [..._hosts, host];
      await _store!.saveHosts(_hosts);
      notifyListeners();
      await connect(host);
    } finally {
      await listening.cancel();
      await link.close();
    }
  }

  Uint8List? _openGrant(Map<String, dynamic> m, ConnectPairingKey mine, String code) {
    if (m['t'] != 'grant') return null;
    final theirs = bytesOfBase64(m['pub']), box = bytesOfBase64(m['box']);
    if (theirs == null || box == null) return null;
    final shared = mine.agree(theirs, code);
    if (shared == null) return null;
    final opened = InternetCrypto.decrypt(shared, 'grant', box, nowMs: _clock());
    final secret = bytesOfBase64(opened?.message);
    return secret != null && secret.length == connectSecretLength ? secret : null;
  }

  /// Forgets a desktop on this device. (The desktop still lists the pairing until its owner removes it.)
  Future<void> forget(ConnectPeer host) async {
    if (_active?.id == host.id) disconnect();
    _hosts = [..._hosts.where((h) => h.id != host.id)];
    share?.forget(host.id);
    await _store?.saveHosts(_hosts);
    notifyListeners();
  }

  // --- Connection --------------------------------------------------------------------------------------------

  /// Starts controlling [host] and keeps trying to reach it until [disconnect].
  Future<void> connect(ConnectPeer host) async {
    _stop();
    _active = host;
    _remote = null;
    _attempts = 0;
    final session = ++_session;
    _state = ConnectLinkState.connecting;
    notifyListeners();
    await _reach(host, session);
  }

  /// Stops controlling; the desktop carries on playing.
  void disconnect() {
    _session++;
    _stop();
    _active = null;
    _remote = null;
    _state = ConnectLinkState.disconnected;
    notifyListeners();
  }

  void _stop() {
    if (_active case final host?) {
      share?.detach(host.id);
      rtc?.detach(host.id);
    }
    _retry?.cancel();
    _keepAlive?.cancel();
    _silence?.cancel();
    unawaited(_sub?.cancel());
    unawaited(_channel?.close());
    final link = _link;
    _link = null;
    _channel = null;
    _sub = null;
    if (link != null) unawaited(link.close());
  }

  Future<void> _reach(ConnectPeer host, int session) async {
    try {
      final link = await _open(internetBrokers[host.broker]);
      if (session != _session) return unawaited(link.close());
      _link = link;
      final keys = ConnectKeys.paired(host.secret);
      final channel = _channel = ConnectChannel(
        link,
        keys.key,
        sendTopic: keys.toHost,
        receiveTopic: keys.toController,
      );
      share?.attach(host.id, host.name, channel.send);
      rtc?.attach(host.id, channel.send);
      _sub = channel.messages.listen((m) => _onMessage(m, session));
      unawaited(link.down.then((_) => _dropped(session)));
      // Connected means the desktop answered, not that the broker did: until then we don't know it's there.
      _send(const ConnectSync());
      _keepAlive = Timer.periodic(syncEvery, (_) => _send(const ConnectSync()));
      _armSilence(session);
    } catch (e) {
      debugPrint('Riflay Connect: ${internetBrokers[host.broker].host}: $e');
      if (session == _session) _dropped(session);
    }
  }

  void _armSilence(int session) {
    _silence?.cancel();
    _silence = Timer(hostSilence, () => _dropped(session));
  }

  void _onMessage(Map<String, dynamic> m, int session) {
    if (session != _session) return;
    final host = _active;
    if (host != null && ConnectRtc.isRtc(m)) return rtc?.handle(host.id, m);
    if (host != null && ConnectShare.isShare(m)) return unawaited(share?.handle(host.id, m) ?? Future.value());
    switch (m['t']) {
      case 'state':
        final s = ConnectState.fromJson(m);
        if (s == null) return;
        final now = _clock();
        _remote = _mergeIncoming(s, now);
        _remoteAt = now;
        _attempts = 0;
        _armSilence(session);
        if (_state != ConnectLinkState.connected) _state = ConnectLinkState.connected;
        if (host != null) share?.heard(host.id);
        notifyListeners();
      case 'revoked':
        // The desktop's owner removed this device: the pairing is over, so don't keep knocking.
        if (host != null) unawaited(forget(host));
    }
  }

  void _dropped(int session) {
    if (session != _session || _active == null) return;
    final host = _active!;
    _stop();
    _state = ConnectLinkState.disconnected;
    notifyListeners();
    _retry = Timer(_backoff(_attempts++), () {
      if (session != _session) return;
      _state = ConnectLinkState.connecting;
      notifyListeners();
      unawaited(_reach(host, session));
    });
  }

  // --- Commands ----------------------------------------------------------------------------------------------

  /// False when not connected: a command sent into the void would only look like it worked.
  bool send(ConnectCommand command) {
    if (_state != ConnectLinkState.connected) return false;
    final seq = _send(command);
    _applyOptimistic(command, seq);
    return true;
  }

  int _send(ConnectCommand command) {
    // Increasing, and in step with the clock, so a recorded command can't be replayed after a newer one.
    _n = max(_n + 1, _clock());
    _channel?.send({...command.toJson(), 'n': _n});
    return _n;
  }

  bool _keepOptimistic(String key, ConnectState incoming, int now, bool converged) {
    final p = _pending[key];
    if (p == null) return false;
    if (incoming.ack != null) {
      if (incoming.ack! >= p.n) {
        _pending.remove(key);
        return false;
      }
      return now < p.untilMs;
    }
    if (converged || now >= p.untilMs) {
      _pending.remove(key);
      return false;
    }
    return true;
  }

  ConnectState _mergeIncoming(ConnectState incoming, int now) {
    final cur = _remote;
    if (cur == null || _pending.isEmpty) return incoming;
    final curPos = cur.positionAt(now, _remoteAt).inMilliseconds;
    final keepPlay = _keepOptimistic('play', incoming, now, incoming.playing == cur.playing);
    final keepSeek = _keepOptimistic('seek', incoming, now, (incoming.positionMs - curPos).abs() <= 2000);
    final keepVol = _keepOptimistic('vol', incoming, now, (incoming.volume - cur.volume).abs() <= 0.02);
    final keepShuffle = _keepOptimistic('shuffle', incoming, now, incoming.shuffle == cur.shuffle);
    final keepRepeat = _keepOptimistic('repeat', incoming, now, incoming.repeat == cur.repeat);
    final keepDev = _keepOptimistic('dev', incoming, now, incoming.outputDevice == cur.outputDevice);
    final keepEq = _keepOptimistic(
      'eq',
      incoming,
      now,
      incoming.eqEnabled == cur.eqEnabled && incoming.eqPreset == cur.eqPreset,
    );
    final keepBp = _keepOptimistic('bp', incoming, now, incoming.bitPerfect == cur.bitPerfect);
    final keepQueue = _keepOptimistic(
      'queue',
      incoming,
      now,
      incoming.queueIndex == cur.queueIndex && incoming.queue.length == cur.queue.length,
    );

    return incoming.copyWith(
      playing: keepPlay ? cur.playing : null,
      positionMs: keepSeek ? curPos : null,
      volume: keepVol ? cur.volume : null,
      shuffle: keepShuffle ? cur.shuffle : null,
      repeat: keepRepeat ? cur.repeat : null,
      outputDevice: keepDev ? cur.outputDevice : null,
      eqEnabled: keepEq ? cur.eqEnabled : null,
      eqPreset: keepEq ? cur.eqPreset : null,
      bitPerfect: keepBp ? cur.bitPerfect : null,
      queue: keepQueue ? cur.queue : null,
      queueIndex: keepQueue ? cur.queueIndex : null,
      track: keepQueue ? cur.track : null,
    );
  }

  void _applyOptimistic(ConnectCommand command, int seq) {
    final cur = _remote;
    if (cur == null) return;
    final now = _clock();
    final curPos = cur.positionAt(now, _remoteAt).inMilliseconds;
    void mark(String key) => _pending[key] = (n: seq, untilMs: now + _optimisticHoldMs);

    ConnectState? next;
    switch (command) {
      case ConnectPlay():
        mark('play');
        next = cur.copyWith(playing: true, positionMs: curPos);
        _remoteAt = now;
      case ConnectPause():
        mark('play');
        next = cur.copyWith(playing: false, positionMs: curPos);
        _remoteAt = now;
      case ConnectSeek(:final ms):
        mark('seek');
        final end = cur.durationMs;
        next = cur.copyWith(positionMs: end == null ? ms : ms.clamp(0, end));
        _remoteAt = now;
      case ConnectVolume(:final level):
        mark('vol');
        next = cur.copyWith(volume: level.clamp(0.0, 1.0));
      case ConnectShuffle(:final on):
        mark('shuffle');
        next = cur.copyWith(shuffle: on);
      case ConnectSetRepeat(:final mode):
        mark('repeat');
        next = cur.copyWith(repeat: mode);
      case ConnectSetDevice(:final deviceId):
        mark('dev');
        next = cur.copyWith(outputDevice: deviceId);
      case ConnectSetEq(:final enabled, :final preset):
        mark('eq');
        next = cur.copyWith(eqEnabled: enabled ?? (preset != null ? true : null), eqPreset: preset);
      case ConnectSetBitPerfect(:final on):
        mark('bp');
        next = cur.copyWith(bitPerfect: on);
      case ConnectJumpQueue(:final index):
        if (index >= 0 && index < cur.queue.length) {
          mark('queue');
          mark('seek');
          mark('play');
          next = cur.copyWith(queueIndex: index, track: cur.queue[index], positionMs: 0, playing: true);
          _remoteAt = now;
        }
      case ConnectMoveQueue(:final from, :final to):
        if (from >= 0 && from < cur.queue.length && to >= 0 && to < cur.queue.length && from != to) {
          mark('queue');
          final list = List<ConnectTrack>.from(cur.queue);
          final moved = list.removeAt(from);
          list.insert(to, moved);
          next = cur.copyWith(queue: list);
        }
      case ConnectRemoveQueue(:final index):
        if (index >= 0 && index < cur.queue.length) {
          mark('queue');
          final list = List<ConnectTrack>.from(cur.queue)..removeAt(index);
          next = cur.copyWith(queue: list);
        }
      case ConnectHandoff(:final track, :final positionMs, :final playing):
        mark('play');
        mark('seek');
        mark('queue');
        final ct = ConnectTrack.of(track.toTrack());
        next = cur.copyWith(track: ct, queue: [ct], queueIndex: 0, positionMs: positionMs, playing: playing);
      case ConnectLoad(:final track, :final ms, :final play):
        mark('play');
        mark('seek');
        mark('queue');
        next = cur.copyWith(track: track, queue: [track], queueIndex: 0, positionMs: ms, playing: play);
        _remoteAt = now;
        _remoteAt = now;
      case ConnectSync() || ConnectNext() || ConnectPrevious() || ConnectAdd():
        break;
    }
    if (next != null) {
      _remote = next;
      notifyListeners();
    }
  }

  bool play() => send(const ConnectPlay());
  bool pause() => send(const ConnectPause());
  bool next() => send(const ConnectNext());
  bool previous() => send(const ConnectPrevious());
  bool seek(Duration to) => send(ConnectSeek(to.inMilliseconds));
  bool setVolume(double level) => send(ConnectVolume(level.clamp(0.0, 1.0)));
  bool setShuffle(bool on) => send(ConnectShuffle(on));
  bool setRepeat(ConnectRepeat mode) => send(ConnectSetRepeat(mode));
  bool addToQueue(SharedTrack track) => send(ConnectAdd(track));
  bool jumpTo(int index) => send(ConnectJumpQueue(index));
  bool moveQueue(int from, int to) => send(ConnectMoveQueue(from, to));
  bool removeFromQueue(int index) => send(ConnectRemoveQueue(index));
  bool setOutputDevice(String deviceId) => send(ConnectSetDevice(deviceId));
  bool setEq({bool? enabled, String? preset}) => send(ConnectSetEq(enabled: enabled, preset: preset));
  bool setBitPerfect(bool on) => send(ConnectSetBitPerfect(on));
  bool handoffToDesktop(SharedTrack track, Duration position, {required bool playing}) =>
      send(ConnectHandoff(track, positionMs: position.inMilliseconds, playing: playing));

  @override
  void dispose() {
    _session++;
    _stop();
    super.dispose();
  }
}
