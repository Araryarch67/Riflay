import 'dart:convert';

import '../../models/track.dart';

/// Listen together: one person (the host) plays, everyone else (guests)
/// follows. The host is the only source of truth; guests never change the
/// shared playback themselves; they send requests ([Suggest], [SeekRequest]) when the host allows it.
///
/// Every message is one JSON object with a `t` (type) field, sent over a
/// [ListenTransport] (same Wi-Fi, or the internet through a relay). Unknown
/// types are ignored, so newer versions can add messages.
const listenProtocolVersion = 1;

/// A YouTube song as the host plays it. Only YouTube songs can be shared:
/// a song from someone's own files exists on their device only.
class SharedTrack {
  const SharedTrack({
    required this.videoId,
    required this.title,
    required this.artist,
    this.durationMs,
    this.artworkUrl,
  });

  final String videoId;
  final String title;
  final String artist;
  final int? durationMs;
  final String? artworkUrl;

  /// Null when [track] is not a YouTube song.
  static SharedTrack? of(Track track) => switch (track.videoId) {
    final id? => SharedTrack(
      videoId: id,
      title: track.title,
      artist: track.artist,
      durationMs: track.duration?.inMilliseconds,
      artworkUrl: track.artworkUrl,
    ),
    null => null,
  };

  Track toTrack() => Track.youtube(
    videoId: videoId,
    title: title,
    artist: artist,
    duration: durationMs == null ? null : Duration(milliseconds: durationMs!),
    artworkUrl: artworkUrl,
  );

  Map<String, dynamic> toJson() => {
    'videoId': videoId,
    'title': title,
    'artist': artist,
    'durationMs': ?durationMs,
    'artworkUrl': ?artworkUrl,
  };

  static final _validVideoId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  static String? _safeArtworkUrl(Object? raw) {
    if (raw is! String || raw.length > 512) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return raw;
  }

  static SharedTrack? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['videoId'], title = json['title'], artist = json['artist'];
    if (id is! String || title is! String || artist is! String) return null;
    if (!_validVideoId.hasMatch(id)) return null;
    final rawDur = json['durationMs'];
    final durationMs = rawDur is int && rawDur > 0 && rawDur <= 86400000 ? rawDur : null;
    return SharedTrack(
      videoId: id,
      title: title.length > 200 ? title.substring(0, 200) : title,
      artist: artist.length > 150 ? artist.substring(0, 150) : artist,
      durationMs: durationMs,
      artworkUrl: _safeArtworkUrl(json['artworkUrl']),
    );
  }

  @override
  bool operator ==(Object other) => other is SharedTrack && other.videoId == videoId;

  @override
  int get hashCode => videoId.hashCode;
}

sealed class ListenMessage {
  const ListenMessage();

  String get type;
  Map<String, dynamic> body();

  String encode() => jsonEncode({'t': type, ...body()});

  /// Null for anything malformed or of an unknown type.
  static ListenMessage? decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    try {
      return switch (json['t']) {
        'hello' => Hello(name: json['name'] as String, version: json['v'] as int, guestId: json['id'] as String),
        'welcome' => Welcome(
          hostName: json['name'] as String,
          guests: [for (final g in json['guests'] as List) g as String],
          suggestionsAllowed: json['suggest'] as bool,
          seekingAllowed: json['seek'] as bool? ?? false,
        ),
        'state' => PlaybackState(
          track: SharedTrack.fromJson(json['track']),
          playing: json['playing'] as bool,
          positionMs: json['pos'] as int,
          sentAtMs: json['at'] as int,
          upNext: [for (final t in json['next'] as List? ?? const []) ?SharedTrack.fromJson(t)],
        ),
        'ping' => Ping(json['at'] as int),
        'pong' => Pong(pingAtMs: json['ping'] as int, hostAtMs: json['at'] as int),
        'suggest' => switch (SharedTrack.fromJson(json['track'])) {
          final track? => Suggest(track, from: json['from'] as String),
          null => null,
        },
        'seek' => switch (json['pos']) {
          final int pos when pos >= 0 => SeekRequest(pos, videoId: json['videoId'] as String),
          _ => null,
        },
        'guests' => Guests([for (final g in json['guests'] as List) g as String]),
        'chat-send' => switch (json['text']) {
          final String value when value.trim().isNotEmpty && value.length <= 1000 => ChatSend(value),
          _ => null,
        },
        'chat' => switch ((json['text'], json['at'])) {
          (final String value, final int at)
              when value.trim().isNotEmpty && value.length <= 1000 && at >= 0 && at <= 8640000000000000 =>
            RoomChat(
              id: json['id'] as String,
              name: json['name'] as String,
              text: value,
              at: at,
              sender: json['sender'] as String?,
            ),
          _ => null,
        },
        'game-guess' => switch (json['text']) {
          final String value when value.trim().isNotEmpty && value.length <= 200 => GameGuessSend(value),
          _ => null,
        },
        'game-pool' => switch (json['tracks']) {
          final List raw => GamePoolShare([for (final t in raw.take(60)) ?SharedTrack.fromJson(t)]),
          _ => null,
        },
        'game-state' => switch (json['state']) {
          final Map<String, dynamic> state => GameStateMsg(state),
          _ => null,
        },
        'bye' => Bye(reason: json['reason'] as String?),
        'waiting' => const Waiting(),
        _ => null,
      };
    } on TypeError {
      return null;
    }
  }
}

/// A guest's text; the host assigns the sender and distributes the message.
class ChatSend extends ListenMessage {
  const ChatSend(this.text);
  final String text;
  @override
  String get type => 'chat-send';
  @override
  Map<String, dynamic> body() => {'text': text};
}

/// A room message confirmed by its host, shared over the existing transport.
class RoomChat extends ListenMessage {
  const RoomChat({required this.id, required this.name, required this.text, required this.at, this.sender});
  final String id, name, text;
  final int at;
  final String? sender;
  @override
  String get type => 'chat';
  @override
  Map<String, dynamic> body() => {'id': id, 'name': name, 'text': text, 'at': at, 'sender': ?sender};
}

/// Guest → host, first message: who is joining.
class Hello extends ListenMessage {
  const Hello({required this.name, required this.guestId, this.version = listenProtocolVersion});

  /// Shown to the host and other guests ("Ana joined").
  final String name;

  /// Random per join, so the host can tell two guests of the same name apart.
  final String guestId;
  final int version;

  @override
  String get type => 'hello';

  @override
  Map<String, dynamic> body() => {'name': name, 'id': guestId, 'v': version};
}

/// Host → one guest, reply to [Hello].
class Welcome extends ListenMessage {
  const Welcome({
    required this.hostName,
    required this.guests,
    required this.suggestionsAllowed,
    this.seekingAllowed = false,
  });

  final String hostName;
  final List<String> guests;
  final bool suggestionsAllowed;
  final bool seekingAllowed;

  @override
  String get type => 'welcome';

  @override
  Map<String, dynamic> body() => {
    'name': hostName,
    'guests': guests,
    'suggest': suggestionsAllowed,
    'seek': seekingAllowed,
  };
}

/// Host → everyone: what is playing and where. Sent on every change (song,
/// play/pause, seek) and every few seconds besides, so a guest that joins or
/// drifts catches up.
class PlaybackState extends ListenMessage {
  const PlaybackState({
    required this.track,
    required this.playing,
    required this.positionMs,
    required this.sentAtMs,
    this.upNext = const [],
  });

  /// Null when the host plays nothing shareable (nothing, or a song from their own files).
  final SharedTrack? track;
  final bool playing;

  /// The host's position when the message was made, at [sentAtMs] on the host's clock.
  final int positionMs;
  final int sentAtMs;

  /// The next few YouTube songs in the host's queue, for the guests' "Up next".
  final List<SharedTrack> upNext;

  /// Where the host is at [hostNowMs] (host clock), assuming it kept playing.
  int positionAt(int hostNowMs) => playing ? positionMs + (hostNowMs - sentAtMs) : positionMs;

  @override
  String get type => 'state';

  @override
  Map<String, dynamic> body() => {
    'track': track?.toJson(),
    'playing': playing,
    'pos': positionMs,
    'at': sentAtMs,
    'next': [for (final t in upNext) t.toJson()],
  };
}

/// Guest → host, to learn the clock offset; the host answers [Pong] at once.
class Ping extends ListenMessage {
  const Ping(this.atMs);

  /// The guest's clock when sent.
  final int atMs;

  @override
  String get type => 'ping';

  @override
  Map<String, dynamic> body() => {'at': atMs};
}

class Pong extends ListenMessage {
  const Pong({required this.pingAtMs, required this.hostAtMs});

  final int pingAtMs;
  final int hostAtMs;

  @override
  String get type => 'pong';

  @override
  Map<String, dynamic> body() => {'ping': pingAtMs, 'at': hostAtMs};
}

/// Guest → host: "play this next". Only when [Welcome.suggestionsAllowed].
class Suggest extends ListenMessage {
  const Suggest(this.track, {required this.from});

  final SharedTrack track;
  final String from;

  @override
  String get type => 'suggest';

  @override
  Map<String, dynamic> body() => {'track': track.toJson(), 'from': from};
}

/// A guest's guess for the active Music Quiz round.
class GameGuessSend extends ListenMessage {
  const GameGuessSend(this.text);
  final String text;
  @override
  String get type => 'game-guess';
  @override
  Map<String, dynamic> body() => {'text': text};
}

/// A guest's sample of shareable library tracks so the Music Quiz draws fairly from everyone in the room.
class GamePoolShare extends ListenMessage {
  const GamePoolShare(this.tracks);
  final List<SharedTrack> tracks;
  @override
  String get type => 'game-pool';
  @override
  Map<String, dynamic> body() => {
    'tracks': [for (final t in tracks) t.toJson()],
  };
}

/// Host → everyone: authoritative Music Quiz state snapshot.
class GameStateMsg extends ListenMessage {
  const GameStateMsg(this.state);
  final Map<String, dynamic> state;
  @override
  String get type => 'game-state';
  @override
  Map<String, dynamic> body() => {'state': state};
}

/// Host → everyone: who is listening now.
class Guests extends ListenMessage {
  const Guests(this.names);

  final List<String> names;

  @override
  String get type => 'guests';

  @override
  Map<String, dynamic> body() => {'guests': names};
}

/// Host → a guest whose [Hello] waits for the host to let them in (a room that asks first).
class Waiting extends ListenMessage {
  const Waiting();

  @override
  String get type => 'waiting';

  @override
  Map<String, dynamic> body() => const {};
}

/// Either way: leaving. From the host it ends the session for everyone.
/// Before a [Welcome], [reason] says why the guest wasn't let in: [Bye.declined] or [Bye.full].
class Bye extends ListenMessage {
  const Bye({this.reason});

  static const declined = 'declined', full = 'full', removed = 'removed';

  final String? reason;

  @override
  String get type => 'bye';

  @override
  Map<String, dynamic> body() => {'reason': ?reason};
}

/// Guest asks the host to seek the current song; stale-song requests are ignored.
class SeekRequest extends ListenMessage {
  const SeekRequest(this.positionMs, {required this.videoId});
  final int positionMs;
  final String videoId;
  @override
  String get type => 'seek';
  @override
  Map<String, dynamic> body() => {'pos': positionMs, 'videoId': videoId};
}
