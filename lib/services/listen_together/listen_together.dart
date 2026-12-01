import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../models/track.dart';
import '../player_controller.dart';
import 'guess_game.dart';
import 'internet.dart';
import 'lan.dart';
import 'protocol.dart';
import 'transport.dart';
import '../language.dart';

/// What [ListenTogether.host] and [ListenTogether.join] throw; [message] is the calm sentence also in `problem`.
class ListenException implements Exception {
  const ListenException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum ListenRole { none, host, guest }

enum ListenMode { wifi, internet }

/// The decisions a guest makes, as plain functions so they can be tested without a player.
abstract final class ListenSync {
  /// A guest further than this from the host is moved.
  static const driftLimitMs = 750;

  /// How many of the host's next songs are shared.
  static const upNextCount = 5;

  /// Samples of the clock offset kept; the one with the shortest round trip is the most accurate.
  static const clockWindow = 8;

  /// `hostClock - guestClock`, from one Ping/Pong: the host answered halfway through the round trip.
  static int offsetOf({required int pingAtMs, required int hostAtMs, required int pongReceivedAtMs}) {
    final rtt = pongReceivedAtMs - pingAtMs;
    return hostAtMs - (pingAtMs + rtt ~/ 2);
  }

  /// Where the guest should be now.
  static int targetMs(PlaybackState state, {required int guestNowMs, required int offsetMs}) =>
      max(0, state.positionAt(guestNowMs + offsetMs));

  static bool driftTooBig(int currentMs, int targetMs) => (currentMs - targetMs).abs() > driftLimitMs;

  /// The guest has to load a different song.
  static bool songDiffers(String? current, SharedTrack? shared) => shared != null && shared.videoId != current;
}

/// Keeps the clock offset from the lowest-RTT sample among the latest few.
class ClockSync {
  final _samples = <({int rtt, int offset})>[];

  /// `hostClock - guestClock`; 0 until the first answer.
  int get offsetMs => _samples.isEmpty ? 0 : (_samples.reduce((a, b) => b.rtt < a.rtt ? b : a)).offset;

  int? get bestRttMs => _samples.isEmpty ? null : _samples.map((s) => s.rtt).reduce(min);

  void add({required int pingAtMs, required int hostAtMs, required int pongReceivedAtMs}) {
    final rtt = pongReceivedAtMs - pingAtMs;
    if (rtt < 0) return;
    _samples.add((
      rtt: rtt,
      offset: ListenSync.offsetOf(pingAtMs: pingAtMs, hostAtMs: hostAtMs, pongReceivedAtMs: pongReceivedAtMs),
    ));
    if (_samples.length > ListenSync.clockWindow) _samples.removeAt(0);
  }
}

/// One session at a time: this device hosts it, or follows someone's. All state is here; the UI listens.
class ListenTogether extends ChangeNotifier {
  ListenTogether(this.player, {this.hostTransport, this.guestConnection});

  @visibleForTesting
  final ListenHostTransport Function(ListenMode, String)? hostTransport;
  @visibleForTesting
  final Future<ListenGuestConnection> Function(ListenMode, String)? guestConnection;

  static final _instances = Expando<ListenTogether>('ListenTogether');

  static ListenTogether of(PlayerController c) => _instances[c] ??= ListenTogether(c);

  /// Makes [session] the one [of] returns for [c] (tests with a made-up connection).
  @visibleForTesting
  static void use(PlayerController c, ListenTogether session) => _instances[c] = session;

  final PlayerController player;

  /// Over the internet through public MQTT brokers (no server of ours). Available to all users.
  static bool get internetAvailable => true;

  /// Which kind of session a code someone typed belongs to: 10 characters is the internet, 6 is the same Wi-Fi.
  /// Null when it is neither.
  static ListenMode? modeForCode(String input) => switch (normalizeCode(input)?.length) {
    internetCodeLength => ListenMode.internet,
    6 => ListenMode.wifi,
    _ => null,
  };

  ListenRole _role = ListenRole.none;
  ListenMode? _mode;
  String? _code;
  Uri? _joinLink;
  String? _hostName;
  String? _ownName;
  List<String> _listeners = const [];
  var _suggestionsAllowed = true;
  var _seekingAllowed = false;
  SharedTrack? _hostTrack;
  List<SharedTrack> _upNext = const [];
  var _hostPlayingUnshareable = false;
  String? _problem;
  final _events = StreamController<String>.broadcast();
  final _chat = <RoomChat>[];
  int _chatSerial = 0;

  // Music Quiz ("Tebak Lagu") state.
  GuessGameState _game = const GuessGameState();
  final _peerPools = <ListenPeer, List<SharedTrack>>{};
  List<SharedTrack> _gameQueue = const [];
  SharedTrack? _currentSecret;
  Timer? _gameClipTimer;
  Timer? _gamePhaseTimer;
  int _gameClipSeq = 0;
  bool _playingGameClip = false;
  bool _skipIntroSilence = true;
  int _currentClipOffsetMs = 0;

  /// Current Music Quiz state for this room.
  GuessGameState get game => _game;

  /// Total number of unique shareable songs contributed by everyone in the room.
  int get gamePoolCount => _combinedGamePool().length;

  /// Computes a Taste Match compatibility score and a fair Blend Playlist across everyone in the room.
  TasteMatchSummary computeTasteMatch() {
    final mine = _sampleLocalPool(limit: 80);
    final peerLists = [
      for (final list in _peerPools.values)
        if (list.isNotEmpty) list,
    ];
    final peerAll = [for (final list in peerLists) ...list];

    final myArtists = {for (final t in mine) t.artist.toLowerCase().trim(): t.artist};
    final peerArtists = {for (final t in peerAll) t.artist.toLowerCase().trim(): t.artist};
    final sharedArtists = <String>[
      for (final k in myArtists.keys)
        if (k.isNotEmpty && peerArtists.containsKey(k)) myArtists[k]!,
    ]..sort();

    final myById = {for (final t in mine) t.videoId: t};
    final sharedSongs = <SharedTrack>[];
    final sharedIds = <String>{};
    for (final t in peerAll) {
      if (myById.containsKey(t.videoId) && sharedIds.add(t.videoId)) {
        sharedSongs.add(t);
      }
    }

    int matchPercent = 0;
    if (mine.isNotEmpty && peerAll.isNotEmpty) {
      final unionArtists = {...myArtists.keys, ...peerArtists.keys}.where((k) => k.isNotEmpty).length;
      final artistScore = unionArtists == 0 ? 0.0 : sharedArtists.length / unionArtists;
      final songScore = sharedSongs.length / max(1, min(mine.length, peerAll.length));
      // Blend artist overlap + exact song overlap into an intuitive 15%..99% match score.
      final raw = (artistScore * 0.72 + songScore * 0.28).clamp(0.0, 1.0);
      matchPercent = (18 + (raw * 81)).round().clamp(18, 99);
    }

    // Build Blend Playlist: shared songs first, then interleaved tracks from everyone.
    final blend = <SharedTrack>[...sharedSongs];
    final seen = {for (final t in blend) t.videoId};
    for (final t in _combinedGamePool()) {
      if (seen.add(t.videoId)) blend.add(t);
      if (blend.length >= 40) break;
    }

    return TasteMatchSummary(
      matchPercent: matchPercent,
      memberCount: 1 + peerLists.length,
      sharedArtists: sharedArtists,
      sharedSongs: sharedSongs,
      blendTracks: [for (final t in blend) t.toTrack()],
    );
  }

  List<SharedTrack> _sampleLocalPool({int limit = 40}) {
    final seen = <String>{};
    final all = <SharedTrack>[];
    void addAll(Iterable<Track> tracks) {
      for (final t in tracks) {
        final s = SharedTrack.of(t);
        if (s != null && seen.add(s.videoId)) all.add(s);
      }
    }

    addAll(player.library);
    addAll(player.recentlyPlayed);
    addAll(player.queue);
    if (player.ytMusic.libraryNow case final online?) {
      addAll(online.liked);
    }
    if (all.length <= limit) return all;
    all.shuffle(Random.secure());
    return all.take(limit).toList();
  }

  /// Combines tracks fairly from the Host and every Guest in the room (interleaved so no single library dominates).
  List<SharedTrack> _combinedGamePool() {
    final buckets = <List<SharedTrack>>[
      _sampleLocalPool(limit: 50)..shuffle(Random.secure()),
      for (final list in _peerPools.values)
        if (list.isNotEmpty) (List<SharedTrack>.of(list)..shuffle(Random.secure())),
    ];
    final seen = <String>{};
    final out = <SharedTrack>[];
    var added = true;
    var idx = 0;
    while (added) {
      added = false;
      for (final b in buckets) {
        if (idx < b.length) {
          added = true;
          final t = b[idx];
          if (seen.add(t.videoId)) out.add(t);
        }
      }
      idx++;
    }
    return out;
  }

  void _broadcastGame() {
    notifyListeners();
    if (_role != ListenRole.host) return;
    final encoded = GameStateMsg(_game.toJson()).encode();
    for (final e in _peers.entries) {
      if (e.value != null) e.key.send(encoded);
    }
  }

  void _cancelGameTimers() {
    _gameClipTimer?.cancel();
    _gamePhaseTimer?.cancel();
    _gameClipTimer = _gamePhaseTimer = null;
  }

  /// Host: starts a new Music Quiz ("Tebak Lagu"), pausing normal Listen Together playback first.
  /// Returns false if nobody in the room has any shareable songs in their library.
  Future<bool> startGuessGame({
    required int totalRounds,
    required int guessSeconds,
    bool skipIntroSilence = true,
  }) async {
    if (_role != ListenRole.host) return false;
    final pool = _combinedGamePool();
    if (pool.isEmpty) return false;

    _skipIntroSilence = skipIntroSilence;
    _cancelGameTimers();
    // Pause any ongoing Listen Together music immediately before entering game mode.
    if (player.isPlaying) await player.pause();

    pool.shuffle(Random.secure());
    final rounds = totalRounds.clamp(1, pool.length);
    _gameQueue = pool.take(rounds).toList();

    // Alphabetically sorted autocomplete catalog from everyone's libraries (never reveals round order).
    final catalogMap = <String, ({String title, String artist})>{};
    for (final t in pool.take(150)) {
      catalogMap[t.title.toLowerCase()] = (title: t.title, artist: t.artist);
    }
    final catalog = catalogMap.values.toList()..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final scores = <String, int>{(_ownName ?? tr.theHost): 0, for (final name in _guestNames) name: 0};

    _game = GuessGameState(
      phase: GuessGamePhase.playingClip,
      round: 0,
      totalRounds: rounds,
      guessSeconds: guessSeconds.clamp(5, 60),
      scores: scores,
      catalog: catalog,
    );
    await _startRound(1);
    return true;
  }

  /// Host: ends the Music Quiz and returns the room to normal Listen Together mode.
  Future<void> stopGuessGame() async {
    if (_role != ListenRole.host) return;
    _cancelGameTimers();
    _currentSecret = null;
    _gameQueue = const [];
    if (player.isPlaying) await player.pause();
    _game = const GuessGameState();
    _broadcastGame();
  }

  Future<void> _startRound(int roundNumber) async {
    if (_role != ListenRole.host) return;
    if (roundNumber > _gameQueue.length) {
      _cancelGameTimers();
      _currentSecret = null;
      if (player.isPlaying) await player.pause();
      _game = GuessGameState(
        phase: GuessGamePhase.finished,
        round: _game.totalRounds,
        totalRounds: _game.totalRounds,
        guessSeconds: _game.guessSeconds,
        scores: _game.scores,
      );
      _broadcastGame();
      return;
    }
    _currentSecret = _gameQueue[roundNumber - 1];
    _currentClipOffsetMs = _skipIntroSilence ? GuessGameState.defaultIntroSkipMs(_currentSecret!) : 0;
    await _playStage(round: roundNumber, stage: 0, guesses: const []);
  }

  Future<void> _playStage({required int round, required int stage, required List<GuessEntry> guesses}) async {
    final secret = _currentSecret;
    if (_role != ListenRole.host || secret == null) return;
    _cancelGameTimers();

    final clipSec = GuessGameState.stageDurationsSec[stage.clamp(0, GuessGameState.stageDurationsSec.length - 1)];
    final now = _now();
    final isFull = clipSec == 0;
    final phase = isFull ? GuessGamePhase.guessing : GuessGamePhase.playingClip;
    final endsAt = isFull ? now + _game.guessSeconds * 1000 : now + clipSec * 1000;

    _game = GuessGameState(
      phase: phase,
      round: round,
      totalRounds: _game.totalRounds,
      guessSeconds: _game.guessSeconds,
      stage: stage,
      stageEndsAtMs: endsAt,
      clipVideoId: secret.videoId,
      clipStartedAtMs: now,
      clipOffsetMs: _currentClipOffsetMs,
      scores: _game.scores,
      recentGuesses: guesses,
      catalog: _game.catalog,
    );
    _broadcastGame();
    unawaited(_playMysteryClip(secret.videoId, clipSec, offsetMs: _currentClipOffsetMs));

    if (isFull) {
      _gamePhaseTimer = Timer(Duration(seconds: _game.guessSeconds), () {
        if (_role == ListenRole.host && _game.active && _game.round == round && _game.stage == stage) {
          unawaited(_revealRound(winner: null, points: 0));
        }
      });
    } else {
      // Wait for clip duration + slight buffer for stream start, then pause and start guessing countdown.
      _gameClipTimer = Timer(Duration(milliseconds: clipSec * 1000 + 600), () {
        if (_role != ListenRole.host || !_game.active || _game.round != round || _game.stage != stage) return;
        unawaited(player.pause());
        final guessEnd = _now() + _game.guessSeconds * 1000;
        _game = GuessGameState(
          phase: GuessGamePhase.guessing,
          round: round,
          totalRounds: _game.totalRounds,
          guessSeconds: _game.guessSeconds,
          stage: stage,
          stageEndsAtMs: guessEnd,
          clipVideoId: secret.videoId,
          scores: _game.scores,
          recentGuesses: _game.recentGuesses,
          catalog: _game.catalog,
        );
        _broadcastGame();
        _gamePhaseTimer = Timer(Duration(seconds: _game.guessSeconds), () {
          if (_role == ListenRole.host && _game.active && _game.round == round && _game.stage == stage) {
            unawaited(nextGameClue());
          }
        });
      });
    }
  }

  /// Plays [videoId] with a hidden title/artist so neither Host nor Guests get spoiled by the player UI.
  Future<void> _playMysteryClip(String videoId, int clipSec, {int offsetMs = 0}) async {
    final seq = ++_gameClipSeq;
    _playingGameClip = true;
    try {
      final startPos = offsetMs > 0 ? Duration(milliseconds: offsetMs) : Duration.zero;
      final hidden = Track.youtube(videoId: videoId, title: '???', artist: 'Tebak Lagu');
      if (player.currentTrack?.videoId != videoId) {
        _lastVideoId = videoId;
        await player.playList([hidden], 0, from: 'Tebak Lagu');
        if (seq != _gameClipSeq || !_game.active) return;
        if (startPos > Duration.zero) {
          final dur = player.player.duration;
          final clamped = dur != null && startPos >= dur ? Duration.zero : startPos;
          if (clamped > Duration.zero) await player.player.seek(clamped);
        }
      } else {
        final dur = player.player.duration;
        final clamped = dur != null && startPos >= dur ? Duration.zero : startPos;
        await player.player.seek(clamped);
        if (!player.isPlaying) unawaited(player.play());
      }
      if (_role == ListenRole.guest && clipSec > 0) {
        _gameClipTimer?.cancel();
        _gameClipTimer = Timer(Duration(milliseconds: clipSec * 1000 + 600), () {
          if (seq == _gameClipSeq && _game.active) unawaited(player.pause());
        });
      }
    } catch (e) {
      debugPrint('Listen together game clip: $e');
    } finally {
      if (seq == _gameClipSeq) _playingGameClip = false;
    }
  }

  /// Host: replays the current stage's clip without advancing stage.
  Future<void> replayGameClip() async {
    if (_role != ListenRole.host || !_game.active) return;
    if (_game.phase != GuessGamePhase.guessing && _game.phase != GuessGamePhase.playingClip) return;
    await _playStage(round: _game.round, stage: _game.stage, guesses: _game.recentGuesses);
  }

  /// Host: skips straight to the next duration stage (1s -> 10s -> 30s -> Full), or reveals if already on Full.
  Future<void> nextGameClue() async {
    if (_role != ListenRole.host || !_game.active) return;
    if (_game.phase != GuessGamePhase.guessing && _game.phase != GuessGamePhase.playingClip) return;
    if (_game.stage + 1 < GuessGameState.stageDurationsSec.length) {
      await _playStage(round: _game.round, stage: _game.stage + 1, guesses: _game.recentGuesses);
    } else {
      await _revealRound(winner: null, points: 0);
    }
  }

  /// Host or Guest: submits a song title guess for the current round.
  void submitGameGuess(String text) {
    final clean = text.trim();
    if (_role == ListenRole.none || !_game.active || clean.isEmpty || clean.length > 200) return;
    if (_game.phase != GuessGamePhase.playingClip && _game.phase != GuessGamePhase.guessing) return;
    if (_role == ListenRole.host) {
      _handleGuess(_ownName ?? tr.theHost, clean);
    } else {
      _conn?.send(GameGuessSend(clean).encode());
    }
  }

  void _handleGuess(String playerName, String text) {
    final secret = _currentSecret;
    if (_role != ListenRole.host || secret == null) return;
    if (_game.phase != GuessGamePhase.playingClip && _game.phase != GuessGamePhase.guessing) return;
    final correct = matchesSongTitle(text, secret.title);
    final updatedGuesses = [..._game.recentGuesses, GuessEntry(name: playerName, text: text, correct: correct)];
    final trimmedGuesses = updatedGuesses.length > 8
        ? updatedGuesses.sublist(updatedGuesses.length - 8)
        : updatedGuesses;

    if (correct) {
      final totalMs = _game.guessSeconds * 1000;
      final remainingMs = _game.stageEndsAtMs == null ? totalMs : (_game.stageEndsAtMs! - _now()).clamp(0, totalMs);
      final frac = _game.phase == GuessGamePhase.playingClip ? 1.0 : remainingMs / max(1, totalMs);
      final pts = GuessGameState.pointsFor(stage: _game.stage, remainingFraction: frac);
      final scores = Map<String, int>.of(_game.scores);
      scores[playerName] = (scores[playerName] ?? 0) + pts;
      _game = GuessGameState(
        phase: _game.phase,
        round: _game.round,
        totalRounds: _game.totalRounds,
        guessSeconds: _game.guessSeconds,
        stage: _game.stage,
        stageEndsAtMs: _game.stageEndsAtMs,
        clipVideoId: _game.clipVideoId,
        scores: scores,
        recentGuesses: trimmedGuesses,
        catalog: _game.catalog,
      );
      unawaited(_revealRound(winner: playerName, points: pts));
    } else {
      _game = GuessGameState(
        phase: _game.phase,
        round: _game.round,
        totalRounds: _game.totalRounds,
        guessSeconds: _game.guessSeconds,
        stage: _game.stage,
        stageEndsAtMs: _game.stageEndsAtMs,
        clipVideoId: _game.clipVideoId,
        scores: _game.scores,
        recentGuesses: trimmedGuesses,
        catalog: _game.catalog,
      );
      _broadcastGame();
    }
  }

  Future<void> _revealRound({required String? winner, required int points}) async {
    final secret = _currentSecret;
    if (_role != ListenRole.host || secret == null) return;
    _cancelGameTimers();
    if (player.isPlaying) await player.pause();
    final round = _game.round;
    _game = GuessGameState(
      phase: GuessGamePhase.reveal,
      round: round,
      totalRounds: _game.totalRounds,
      guessSeconds: _game.guessSeconds,
      stage: _game.stage,
      stageEndsAtMs: _now() + 5000,
      revealTrack: secret,
      roundWinner: winner,
      roundPoints: points,
      scores: _game.scores,
      recentGuesses: _game.recentGuesses,
      catalog: _game.catalog,
    );
    _broadcastGame();
    _gamePhaseTimer = Timer(const Duration(seconds: 5), () {
      if (_role == ListenRole.host && _game.phase == GuessGamePhase.reveal && _game.round == round) {
        unawaited(_startRound(round + 1));
      }
    });
  }

  /// Recent messages in this room, cleared when leaving it.
  List<RoomChat> get chat => List.unmodifiable(_chat);

  /// Whether the host confirmed this as a message from this participant.
  bool isOwnChat(RoomChat message) => message.sender == (_role == ListenRole.host ? 'host' : 'guest:$_guestId');

  /// Sends plain text through the room host, without changing playback.
  void sendChat(String text) {
    final clean = text.trim();
    if (_role == ListenRole.none || clean.isEmpty || clean.length > 1000) return;
    if (_role == ListenRole.host) {
      _publishChat(_ownName ?? tr.theHost, clean, 'host');
    } else {
      _conn?.send(ChatSend(clean).encode());
    }
  }

  void _acceptChat(RoomChat message) {
    if (_chat.any((item) => item.id == message.id)) return;
    _chat.add(message);
    if (_chat.length > 200) _chat.removeAt(0);
    notifyListeners();
  }

  void _publishChat(String name, String text, String? sender) {
    final at = _now();
    final message = RoomChat(id: '$at-${_chatSerial++}', name: name, text: text.trim(), at: at, sender: sender);
    _acceptChat(message);
    for (final entry in _peers.entries) {
      if (entry.value != null) entry.key.send(message.encode());
    }
  }

  ListenRole get role => _role;
  ListenMode? get mode => _mode;
  String? get code => _code;
  Uri? get joinLink => _joinLink;

  /// Guest: who you follow. Host: your own name.
  String? get hostName => _hostName;
  List<String> get listeners => List.unmodifiable(_listeners);
  bool get suggestionsAllowed => _suggestionsAllowed;

  /// Guest: the player is being brought to the host's song or a Tebak Lagu clip right now (not a song the guest picked).
  bool get followingHost => _applying || _playingGameClip;

  /// Host: the songs friends suggested, so each new one queues after the earlier ones (first come, first played).
  final _suggested = <String>{};
  bool get seekingAllowed => _seekingAllowed;
  SharedTrack? get hostTrack => _hostTrack;
  List<SharedTrack> get upNext => List.unmodifiable(_upNext);
  bool get hostPlayingUnshareable => _hostPlayingUnshareable;

  /// One calm sentence, or null.
  String? get problem => _problem;

  /// "Ana joined", "Ana left", "Ana suggested Song", "You left the listening session".
  Stream<String> get events => _events.stream;

  // Shared plumbing.
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _tick;
  var _busy = false;

  // Host side.
  ListenHostTransport? _transport;
  final _peers = <ListenPeer, String?>{}; // name once the Hello arrived
  final _chatSenders = <ListenPeer, String>{};
  Timer? _broadcastSoon;

  // Guest side.
  ListenGuestConnection? _conn;
  final _clock = ClockSync();
  Timer? _pingTimer;
  PlaybackState? _pending;
  var _applying = false;
  String? _lastVideoId;
  Timer? _foreignCheck;
  var _nearEnd = false;
  Completer<Welcome>? _welcome;

  String _guestId = '';

  static String _randomId() {
    final r = Random.secure();
    return [for (var i = 0; i < 12; i++) r.nextInt(36).toRadixString(36)].join();
  }

  int _now() => DateTime.now().millisecondsSinceEpoch;

  void _setProblem(String? text) {
    _problem = text;
    notifyListeners();
  }

  /// Sets [problem] and throws, so a caller that awaits can react too.
  Never _fail(String text) {
    _setProblem(text);
    throw ListenException(text);
  }

  void _emit(String text) {
    if (!_events.isClosed) _events.add(text);
  }

  Future<void> host({required ListenMode mode, required String name}) async {
    if (_role != ListenRole.none || _busy) return;
    _busy = true;
    _problem = null;
    final ListenHostTransport transport =
        hostTransport?.call(mode, name) ??
        (mode == ListenMode.internet ? InternetHostTransport() : LanHostTransport(name: name));
    try {
      await transport.start();
    } catch (e) {
      debugPrint('Listen together: can\'t host: $e');
      try {
        await transport.stop();
      } catch (_) {}
      _busy = false;
      _fail(mode == ListenMode.internet ? const InternetUnreachable().message : tr.couldntStartSession);
    }
    _busy = false;
    _transport = transport;
    _role = ListenRole.host;
    _mode = mode;
    _code = transport.code;
    _joinLink = transport.joinLink;
    _hostName = name;
    _ownName = name;
    _listeners = const [];
    _suggested.clear();
    _suggestionsAllowed = true;
    _seekingAllowed = false;
    _subs.add(transport.peers.listen(_onPeer, onDone: _onTransportEnded));
    final p = player.player;
    _subs.add(
      p.sequenceStateStream
          .distinct(
            (a, b) =>
                a.currentSource?.tag == b.currentSource?.tag &&
                listEquals(a.sequence.map((s) => s.tag).toList(), b.sequence.map((s) => s.tag).toList()),
          )
          .listen((_) => _broadcastSoonDebounced()),
    );
    _subs.add(p.playingStream.distinct().listen((_) => _broadcastSoonDebounced()));
    _subs.add(p.positionDiscontinuityStream.listen((_) => _broadcastSoonDebounced()));
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 5), (_) => _broadcastState());
    notifyListeners();
  }

  void _onTransportEnded() {
    if (_role == ListenRole.host) {
      _problem = tr.sessionStopped;
      unawaited(_teardown());
    }
  }

  void _onPeer(ListenPeer peer) {
    _peers[peer] = null;
    // A connection that never says who it is is dropped.
    Timer(const Duration(seconds: 10), () {
      if (_peers.containsKey(peer) && _peers[peer] == null) _drop(peer);
    });
    peer.incoming.listen(
      (text) => _onGuestMessage(peer, text),
      onDone: () => _dropped(peer),
      onError: (Object e) => debugPrint('Listen together: guest: $e'),
    );
  }

  void _drop(ListenPeer peer) {
    unawaited(peer.close().catchError((Object _) {}));
    _dropped(peer);
  }

  void _dropped(ListenPeer peer) {
    if (!_peers.containsKey(peer)) return;
    final name = _peers.remove(peer);
    _chatSenders.remove(peer);
    _peerPools.remove(peer);
    if (name == null || _role != ListenRole.host) return;
    _emit(tr.nameLeft(name));
    _sendGuests();
  }

  List<String> get _guestNames => [for (final n in _peers.values) ?n];

  void _onGuestMessage(ListenPeer peer, String text) {
    if (_role != ListenRole.host) return;
    final message = ListenMessage.decode(text);
    switch (message) {
      case Hello(:final name, :final guestId):
        if (_peers[peer] != null) return;
        final clean = name.trim().isEmpty ? tr.someone : name.trim();
        _peers[peer] = clean.length > 30 ? clean.substring(0, 30) : clean;
        _chatSenders[peer] = 'guest:$guestId';
        peer.send(
          Welcome(
            hostName: _ownName!,
            guests: _guestNames,
            suggestionsAllowed: _suggestionsAllowed,
            seekingAllowed: _seekingAllowed,
          ).encode(),
        );
        if (!_game.active) peer.send(_currentState().encode());
        for (final message in _chat.skip(_chat.length > 50 ? _chat.length - 50 : 0)) {
          peer.send(message.encode());
        }
        if (_game.active) peer.send(GameStateMsg(_game.toJson()).encode());
        _emit('${_peers[peer]} joined');
        _sendGuests();
      case Ping():
        if (_peers.containsKey(peer)) peer.send(Pong(pingAtMs: message.atMs, hostAtMs: _now()).encode());
      case Suggest(:final track):
        final from = _peers[peer];
        if (from == null || !_suggestionsAllowed || _game.active) return;
        if (track.title == '???' && track.artist == 'Tebak Lagu') return;
        final song = track.toTrack();
        unawaited(player.queueAfter([song], after: _suggested));
        _suggested.add(song.id);
        _emit(tr.nameAddedToQueue(from, track.title));
      case ChatSend(:final text):
        final name = _peers[peer];
        if (name != null) _publishChat(name, text, _chatSenders[peer]);
      case GameGuessSend(:final text):
        final name = _peers[peer];
        if (name != null) _handleGuess(name, text);
      case GamePoolShare(:final tracks):
        if (_peers[peer] != null) {
          _peerPools[peer] = tracks;
          notifyListeners();
        }
      case SeekRequest(:final positionMs, :final videoId):
        if (_peers[peer] == null || !_seekingAllowed || player.currentTrack?.videoId != videoId) return;
        final duration = player.player.duration?.inMilliseconds ?? player.currentTrack?.duration?.inMilliseconds;
        if (positionMs < 0 || (duration != null && positionMs > duration)) return;
        unawaited(player.seek(Duration(milliseconds: positionMs)));
      case Bye():
        _drop(peer);
      default:
    }
  }

  void _sendGuests() {
    final names = _guestNames;
    _listeners = names;
    notifyListeners();
    final text = Guests(names).encode();
    for (final e in _peers.entries) {
      if (e.value != null) e.key.send(text);
    }
  }

  Future<void> setSuggestionsAllowed(bool v) async {
    if (_role != ListenRole.host || v == _suggestionsAllowed) return;
    _suggestionsAllowed = v;
    notifyListeners();
    for (final e in _peers.entries) {
      if (e.value != null) {
        e.key.send(
          Welcome(
            hostName: _ownName!,
            guests: _guestNames,
            suggestionsAllowed: v,
            seekingAllowed: _seekingAllowed,
          ).encode(),
        );
      }
    }
  }

  Future<void> setSeekingAllowed(bool value) async {
    if (_role != ListenRole.host) return;
    _seekingAllowed = value;
    notifyListeners();
    for (final e in _peers.entries) {
      if (e.value != null) {
        e.key.send(
          Welcome(
            hostName: _ownName!,
            guests: _guestNames,
            suggestionsAllowed: _suggestionsAllowed,
            seekingAllowed: value,
          ).encode(),
        );
      }
    }
  }

  /// Returns true when a guest seek was handled (including a denied request).
  bool requestSeek(Duration position) {
    if (_role != ListenRole.guest) return false;
    final id = _hostTrack?.videoId;
    if (_seekingAllowed && id != null && position.inMilliseconds >= 0) {
      _conn?.send(SeekRequest(position.inMilliseconds, videoId: id).encode());
    }
    return true;
  }

  PlaybackState _currentState() {
    final current = player.currentTrack;
    final queue = player.queue;
    var upNext = <SharedTrack>[];
    if (current != null) {
      final at = queue.indexWhere((t) => t.id == current.id);
      if (at >= 0) {
        upNext = [for (final t in queue.skip(at + 1)) ?SharedTrack.of(t)].take(ListenSync.upNextCount).toList();
      }
    }
    return PlaybackState(
      track: current == null ? null : SharedTrack.of(current),
      playing: current != null && player.isPlaying,
      positionMs: player.position.inMilliseconds,
      sentAtMs: _now(),
      upNext: upNext,
    );
  }

  void _broadcastSoonDebounced() {
    _broadcastSoon?.cancel();
    _broadcastSoon = Timer(const Duration(milliseconds: 150), _broadcastState);
  }

  void _broadcastState() {
    if (_role != ListenRole.host || _peers.isEmpty || _game.active) return;
    final text = _currentState().encode();
    for (final e in _peers.entries) {
      if (e.value != null) e.key.send(text);
    }
  }

  Stream<List<FoundSession>> findNearby() => LanDiscovery.find();

  /// Joins by code. The kind of session comes from the code itself ([modeForCode]); [mode] is ignored.
  Future<void> join({required String code, required String name, ListenMode mode = ListenMode.wifi}) async {
    if (_role != ListenRole.none || _busy) return;
    final normalized = normalizeCode(code);
    final over = normalized != null && normalized.length == internetCodeLength ? ListenMode.internet : ListenMode.wifi;
    _busy = true;
    _problem = null;
    notifyListeners();
    final ListenGuestConnection conn;
    try {
      conn =
          await guestConnection?.call(over, code) ??
          (over == ListenMode.internet
              ? await InternetGuestConnection.connect(normalized!)
              : await LanGuestConnection.connect(code));
    } on InternetException catch (e) {
      debugPrint('Listen together: can\'t join: $e');
      _busy = false;
      _fail(e.message);
    } catch (e) {
      debugPrint('Listen together: can\'t join: $e');
      _busy = false;
      _fail(tr.sessionNotFound);
    }
    final welcome = _welcome = Completer<Welcome>();
    _conn = conn;
    _ownName = name;
    _code = over == ListenMode.internet ? formatInternetCode(normalized!) : normalizeLanCode(code);
    _mode = over;
    _lastVideoId = player.currentTrack?.videoId;
    _subs.add(
      conn.incoming.listen(
        _onHostMessage,
        onDone: () {
          if (!welcome.isCompleted) welcome.completeError(StateError('closed'));
          _onHostGone();
        },
        onError: (Object e) => debugPrint('Listen together: host: $e'),
      ),
    );
    _guestId = _randomId();
    conn.send(Hello(name: name, guestId: _guestId).encode());
    try {
      final w = await welcome.future.timeout(const Duration(seconds: 8));
      _busy = false;
      if (_conn != conn) return; // closed meanwhile
      _role = ListenRole.guest;
      player.holdAutoplay = true;
      _hostName = w.hostName;
      _listeners = w.guests;
      // Share a sample of this guest's library so Music Quiz pulls fairly from everyone in the room.
      final sample = _sampleLocalPool(limit: 40);
      if (sample.isNotEmpty) conn.send(GamePoolShare(sample).encode());
      _suggestionsAllowed = w.suggestionsAllowed;
      _seekingAllowed = w.seekingAllowed;
      _joinLink = over == ListenMode.internet ? internetJoinLink(normalized!) : lanJoinLink(_code!);
      _watchOwnChanges();
      if (_pending != null && !_applying) unawaited(_applyPending());
      _startPings();
      notifyListeners();
    } catch (e) {
      debugPrint('Listen together: no welcome: $e');
      _busy = false;
      if (_conn == conn) {
        await _teardown();
        _fail(tr.sessionNotAnswering);
      }
    }
  }

  void _startPings() {
    var sent = 0;
    void ping() => _conn?.send(Ping(_now()).encode());
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(milliseconds: 400), (t) {
      ping();
      if (++sent >= 5) {
        t.cancel();
        _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) => ping());
      }
    });
    ping();
  }

  void _onHostMessage(String text) {
    final message = ListenMessage.decode(text);
    switch (message) {
      case RoomChat():
        if (_role == ListenRole.guest || _welcome != null) _acceptChat(message);
      case Welcome():
        if (_welcome?.isCompleted == false) {
          _welcome!.complete(message);
        } else if (_role == ListenRole.guest) {
          _hostName = message.hostName;
          _listeners = message.guests;
          _suggestionsAllowed = message.suggestionsAllowed;
          _seekingAllowed = message.seekingAllowed;
          notifyListeners();
        }
      case Guests(:final names):
        _listeners = names;
        notifyListeners();
      case Pong():
        _clock.add(pingAtMs: message.pingAtMs, hostAtMs: message.hostAtMs, pongReceivedAtMs: _now());
      case PlaybackState():
        if (_role != ListenRole.guest && _welcome == null) return;
        if (_game.active) return;
        _pending = message;
        if (_role == ListenRole.guest && !_applying) unawaited(_applyPending());
      case GameStateMsg(:final state):
        if (_role != ListenRole.guest && _welcome == null) return;
        final prev = _game;
        final next = GuessGameState.fromJson(state);
        _game = next;
        notifyListeners();
        if (next.active && !prev.active && player.isPlaying) {
          unawaited(player.pause());
        }
        final newClip =
            next.clipVideoId != null &&
            next.clipStartedAtMs != null &&
            next.clipStartedAtMs != prev.clipStartedAtMs &&
            (next.phase == GuessGamePhase.playingClip ||
                (next.phase == GuessGamePhase.guessing && next.clipDurationSec == 0));
        if (newClip) {
          unawaited(_playMysteryClip(next.clipVideoId!, next.clipDurationSec, offsetMs: next.clipOffsetMs));
        } else if (next.phase == GuessGamePhase.reveal ||
            next.phase == GuessGamePhase.finished ||
            next.phase == GuessGamePhase.idle) {
          _gameClipTimer?.cancel();
          if (player.isPlaying) unawaited(player.pause());
        }
      case Bye():
        final host = _hostName ?? tr.theHostCap;
        _emit(tr.hostEndedSession(host));
        unawaited(_teardown());
      default:
    }
  }

  void _onHostGone() {
    if (_role == ListenRole.none && _conn == null) return;
    if (_role == ListenRole.guest) {
      final internet = _mode == ListenMode.internet;
      unawaited(_teardown());
      _setProblem(internet ? tr.sessionEndedOrDropped : tr.lostHostConnection);
    }
  }

  Future<void> _applyPending() async {
    _applying = true;
    try {
      while (_pending != null && _role == ListenRole.guest) {
        final state = _pending!;
        _pending = null;
        await _apply(state);
      }
    } catch (e) {
      debugPrint('Listen together: sync: $e');
    } finally {
      _applying = false;
    }
  }

  Future<void> _apply(PlaybackState s) async {
    _hostTrack = s.track;
    _upNext = s.upNext;
    _hostPlayingUnshareable = s.track == null && s.playing;
    notifyListeners();
    final shared = s.track;
    if (shared == null) {
      if (s.playing || player.isPlaying) await player.pause();
      return;
    }
    int target() => ListenSync.targetMs(s, guestNowMs: _now(), offsetMs: _clock.offsetMs);
    if (ListenSync.songDiffers(player.currentTrack?.videoId, shared)) {
      _lastVideoId = shared.videoId;
      await player.playList([shared.toTrack()], 0, from: tr.listeningTogetherSource);
      // The load took a while; the target is computed from the clock now, so it already includes that time.
      if (_pending != null) return; // a newer state arrived while loading
      await player.player.seek(Duration(milliseconds: s.playing ? target() : s.positionMs));
      if (!s.playing) await player.pause();
      return;
    }
    final here = player.position.inMilliseconds;
    if (s.playing) {
      final to = target();
      if (ListenSync.driftTooBig(here, to)) await player.player.seek(Duration(milliseconds: to));
      if (!player.isPlaying) unawaited(player.play());
    } else {
      if (player.isPlaying) await player.pause();
      if (ListenSync.driftTooBig(here, s.positionMs)) await player.player.seek(Duration(milliseconds: s.positionMs));
    }
  }

  /// A guest that starts another song leaves: only the host chooses what plays.
  void _watchOwnChanges() {
    _subs.add(
      player.secondTicks().listen((pos) {
        final d = player.player.duration;
        _nearEnd = d != null && d - pos < const Duration(seconds: 5);
      }),
    );
    _subs.add(
      player.player.sequenceStateStream.listen((_) {
        if (_role != ListenRole.guest) return;
        final id = player.currentTrack?.videoId;
        if (id == _lastVideoId) return;
        final expected = _hostTrack?.videoId;
        final previous = _lastVideoId;
        _lastVideoId = id;
        if (_applying || _game.active || id == expected) return;
        // The song ended and the player moved on (autoplay): the host's next state corrects it.
        if (_nearEnd && previous != null) {
          _foreignCheck?.cancel();
          _foreignCheck = Timer(const Duration(seconds: 8), () {
            if (_role == ListenRole.guest && player.currentTrack?.videoId != _hostTrack?.videoId) _leftByChoosing();
          });
          return;
        }
        _leftByChoosing();
      }),
    );
  }

  void _leftByChoosing() {
    _emit(tr.youLeftSession);
    unawaited(leave());
  }

  /// Guest: asks the host to queue [track]. [announce]: also say so (or why not) where the guest is, for a
  /// song picked to play rather than from a menu that says it itself.
  Future<void> suggest(Track track, {bool announce = false}) async {
    if (_role != ListenRole.guest) return;
    if (_game.active || (track.title == '???' && track.artist == 'Tebak Lagu')) return;
    final shared = SharedTrack.of(track);
    final refused = shared == null
        ? tr.onlyYtToHostQueue(_hostName ?? tr.theHost)
        : !_suggestionsAllowed
        ? tr.hostNotTakingSongs(_hostName ?? tr.theHostCap)
        : null;
    if (refused != null) {
      _setProblem(refused);
      if (announce) _emit(refused);
      return;
    }
    _problem = null;
    _conn?.send(Suggest(shared!, from: _ownName ?? tr.someone).encode());
    if (announce) _emit('Added ${track.title} to ${_hostName ?? 'the host'}\'s queue');
    notifyListeners();
  }

  /// Host: ends the session for everyone. Guest: stops following.
  Future<void> leave() async {
    if (_role == ListenRole.host) {
      final bye = const Bye().encode();
      for (final p in _peers.keys) {
        p.send(bye);
      }
    } else if (_role == ListenRole.guest) {
      _conn?.send(const Bye().encode());
    }
    await _teardown();
  }

  Future<void> _teardown() async {
    final wasGuest = _role == ListenRole.guest;
    _role = ListenRole.none;
    _chat.clear();
    _cancelGameTimers();
    _game = const GuessGameState();
    _playingGameClip = false;
    _currentSecret = null;
    _gameQueue = const [];
    _peerPools.clear();
    player.holdAutoplay = false;
    _mode = null;
    _tick?.cancel();
    _pingTimer?.cancel();
    _broadcastSoon?.cancel();
    _foreignCheck?.cancel();
    _tick = _pingTimer = _broadcastSoon = _foreignCheck = null;
    final subs = List.of(_subs);
    _subs.clear();
    for (final s in subs) {
      unawaited(s.cancel());
    }
    final peers = _peers.keys.toList();
    _peers.clear();
    _chatSenders.clear();
    final transport = _transport, conn = _conn;
    _transport = null;
    _conn = null;
    _pending = null;
    _welcome = null;
    _code = null;
    _joinLink = null;
    _hostName = null;
    _ownName = null;
    _listeners = const [];
    _hostTrack = null;
    _upNext = const [];
    _hostPlayingUnshareable = false;
    notifyListeners();
    for (final p in peers) {
      unawaited(p.close().catchError((Object _) {}));
    }
    try {
      await conn?.close();
      await transport?.stop();
    } catch (e) {
      debugPrint('Listen together: closing: $e');
    }
    if (wasGuest) _busy = false;
  }

  @override
  void dispose() {
    _events.close();
    unawaited(_teardown());
    super.dispose();
  }
}

/// Taste Match & Blend summary across room members in Listen Together.
class TasteMatchSummary {
  const TasteMatchSummary({
    required this.matchPercent,
    required this.memberCount,
    required this.sharedArtists,
    required this.sharedSongs,
    required this.blendTracks,
  });

  final int matchPercent;
  final int memberCount;
  final List<String> sharedArtists;
  final List<SharedTrack> sharedSongs;
  final List<Track> blendTracks;
}
