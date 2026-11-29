import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../models/track.dart';
import '../listen_together/protocol.dart' show SharedTrack;

/// Riflay Connect: a controller (any Riflay) sends commands to a desktop, which plays from its own files and
/// streams and answers with its state. No audio, and nothing that names a file or an account, ever travels.
///
/// Every message is one JSON object with a `t` (type). Unknown types are ignored so later versions can add some.
const connectProtocolVersion = 1;

/// Queue entries in a [ConnectState]: a long queue is cut so the message stays small for a public broker.
const connectQueueLimit = 50;

/// Maximum output devices listed in a [ConnectState] to keep the MQTT payload compact.
const connectDeviceLimit = 16;

enum ConnectRepeat { off, all, one }

/// An audio output device available on the desktop (e.g. USB DAC, speakers, headphones).
class ConnectOutputDevice {
  const ConnectOutputDevice({required this.id, required this.label});

  final String id;
  final String label;

  Map<String, dynamic> toJson() => {'id': _clip(id, 120), 'label': _clip(label, 120)};

  static ConnectOutputDevice? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'], label = json['label'];
    if (id is! String || id.isEmpty || label is! String) return null;
    return ConnectOutputDevice(id: id, label: label);
  }
}

/// A song as a controller sees it. [ref] is only a label to tell queue rows apart: a hash, never the local path
/// or id the desktop uses.
class ConnectTrack {
  const ConnectTrack({required this.ref, required this.title, required this.artist, this.durationMs, this.artworkUrl});

  final String ref;
  final String title;
  final String artist;
  final int? durationMs;

  /// An https address only: a local cover is a file on the desktop and stays there.
  final String? artworkUrl;

  /// [ref] overrides the hash, for a song that came from the controller and keeps the name it gave it.
  static ConnectTrack of(Track t, {String? ref}) {
    final art = t.artworkUrl;
    return ConnectTrack(
      ref: ref ?? connectRef(t.id),
      title: _clip(t.title, 200),
      artist: _clip(t.artist, 200),
      durationMs: t.duration?.inMilliseconds,
      artworkUrl: art != null && art.startsWith('https://') ? art : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'ref': ref,
    'title': title,
    'artist': artist,
    'durationMs': ?durationMs,
    'artworkUrl': ?artworkUrl,
  };

  static ConnectTrack? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final ref = json['ref'], title = json['title'], artist = json['artist'], ms = json['durationMs'];
    final art = json['artworkUrl'];
    if (ref is! String || title is! String || artist is! String) return null;
    return ConnectTrack(
      ref: ref,
      title: title,
      artist: artist,
      durationMs: ms is int ? ms : null,
      // Whatever the other side says, only a web address is ever loaded.
      artworkUrl: art is String && art.startsWith('https://') ? art : null,
    );
  }
}

/// 16 hex characters from the id: enough to tell rows apart, and no way back to a path.
String connectRef(String id) =>
    crypto.sha256.convert(utf8.encode('riflay-connect-ref/$id')).toString().substring(0, 16);

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// What the desktop reports. [atMs] is the desktop's clock when it was made.
class ConnectState {
  const ConnectState({
    required this.playing,
    required this.positionMs,
    required this.volume,
    required this.shuffle,
    required this.repeat,
    required this.queue,
    required this.queueIndex,
    required this.atMs,
    this.track,
    this.durationMs,
    this.canSetVolume = true,
    this.outputDevice,
    this.outputDevices = const [],
    this.bitPerfect,
    this.hasBitPerfect = false,
    this.eqEnabled,
    this.eqPreset,
    this.eqPresets = const [],
    this.ack,
  });

  final bool playing;
  final ConnectTrack? track;
  final int positionMs;
  final int? durationMs;
  final double volume;
  final bool canSetVolume;
  final bool shuffle;
  final ConnectRepeat repeat;
  final List<ConnectTrack> queue;
  final int? queueIndex;
  final int atMs;

  /// Active desktop output device ID and available devices (optional; omitted by older hosts).
  final String? outputDevice;
  final List<ConnectOutputDevice> outputDevices;

  /// Desktop DSP & Hi-Fi state (optional; omitted by older hosts).
  final bool? bitPerfect;
  final bool hasBitPerfect;
  final bool? eqEnabled;
  final String? eqPreset;
  final List<String> eqPresets;

  /// Highest command sequence number (`n`) applied by the desktop before emitting this state,
  /// allowing controllers to ignore stale in-flight states during optimistic UI updates.
  final int? ack;

  ConnectState copyWith({
    bool? playing,
    ConnectTrack? track,
    int? positionMs,
    int? durationMs,
    double? volume,
    bool? canSetVolume,
    bool? shuffle,
    ConnectRepeat? repeat,
    List<ConnectTrack>? queue,
    int? queueIndex,
    int? atMs,
    String? outputDevice,
    List<ConnectOutputDevice>? outputDevices,
    bool? bitPerfect,
    bool? hasBitPerfect,
    bool? eqEnabled,
    String? eqPreset,
    List<String>? eqPresets,
    int? ack,
  }) => ConnectState(
    playing: playing ?? this.playing,
    track: track ?? this.track,
    positionMs: positionMs ?? this.positionMs,
    durationMs: durationMs ?? this.durationMs,
    volume: volume ?? this.volume,
    canSetVolume: canSetVolume ?? this.canSetVolume,
    shuffle: shuffle ?? this.shuffle,
    repeat: repeat ?? this.repeat,
    queue: queue ?? this.queue,
    queueIndex: queueIndex ?? this.queueIndex,
    atMs: atMs ?? this.atMs,
    outputDevice: outputDevice ?? this.outputDevice,
    outputDevices: outputDevices ?? this.outputDevices,
    bitPerfect: bitPerfect ?? this.bitPerfect,
    hasBitPerfect: hasBitPerfect ?? this.hasBitPerfect,
    eqEnabled: eqEnabled ?? this.eqEnabled,
    eqPreset: eqPreset ?? this.eqPreset,
    eqPresets: eqPresets ?? this.eqPresets,
    ack: ack ?? this.ack,
  );

  /// Where the song is at [nowMs] on the receiver's clock, given the state arrived at [receivedAtMs]: counted on
  /// from the report while it plays, so the position moves between messages.
  Duration positionAt(int nowMs, int receivedAtMs) {
    final ms = positionMs + (playing ? nowMs - receivedAtMs : 0);
    final end = durationMs;
    return Duration(milliseconds: end == null ? ms : ms.clamp(0, end));
  }

  Map<String, dynamic> toJson() => {
    't': 'state',
    'playing': playing,
    'track': track?.toJson(),
    'pos': positionMs,
    'dur': durationMs,
    'vol': volume,
    'canVol': canSetVolume,
    'shuffle': shuffle,
    'repeat': repeat.name,
    'queue': [for (final t in queue.take(connectQueueLimit)) t.toJson()],
    'idx': queueIndex,
    'at': atMs,
    if (outputDevice != null) 'dev': outputDevice,
    if (outputDevices.isNotEmpty) 'devs': [for (final d in outputDevices.take(connectDeviceLimit)) d.toJson()],
    if (bitPerfect != null) 'bp': bitPerfect,
    if (hasBitPerfect) 'canBp': true,
    if (eqEnabled != null) 'eq': eqEnabled,
    if (eqPreset != null) 'eqPreset': eqPreset,
    if (eqPresets.isNotEmpty) 'eqPresets': eqPresets,
    if (ack != null) 'ack': ack,
  };

  static ConnectState? fromJson(Map<String, dynamic> j) {
    final playing = j['playing'], pos = j['pos'], vol = j['vol'], shuffle = j['shuffle'], at = j['at'];
    if (playing is! bool || pos is! int || vol is! num || shuffle is! bool || at is! int) return null;
    final queue = j['queue'];
    final devs = j['devs'];
    final presets = j['eqPresets'];
    return ConnectState(
      playing: playing,
      track: ConnectTrack.fromJson(j['track']),
      positionMs: pos,
      durationMs: j['dur'] is int ? j['dur'] as int : null,
      volume: vol.toDouble().clamp(0.0, 1.0),
      canSetVolume: j['canVol'] != false,
      shuffle: shuffle,
      repeat: ConnectRepeat.values.firstWhere((r) => r.name == j['repeat'], orElse: () => ConnectRepeat.off),
      queue: queue is List ? [for (final t in queue.take(connectQueueLimit)) ?ConnectTrack.fromJson(t)] : const [],
      queueIndex: j['idx'] is int ? j['idx'] as int : null,
      atMs: at,
      outputDevice: j['dev'] is String ? j['dev'] as String : null,
      outputDevices: devs is List
          ? [for (final d in devs.take(connectDeviceLimit)) ?ConnectOutputDevice.fromJson(d)]
          : const [],
      bitPerfect: j['bp'] is bool ? j['bp'] as bool : null,
      hasBitPerfect: j['canBp'] == true,
      eqEnabled: j['eq'] is bool ? j['eq'] as bool : null,
      eqPreset: j['eqPreset'] is String ? j['eqPreset'] as String : null,
      eqPresets: presets is List
          ? [
              for (final p in presets)
                if (p is String) p,
            ]
          : const [],
      ack: j['ack'] is int ? j['ack'] as int : null,
    );
  }
}

/// What a controller asks for. Every command is applied through the desktop's `PlayerController`.
sealed class ConnectCommand {
  const ConnectCommand();

  Map<String, dynamic> toJson();

  /// Null for anything that isn't a command we know, or has a value out of range.
  static ConnectCommand? fromJson(Map<String, dynamic> j) {
    switch (j['t']) {
      case 'sync':
        return const ConnectSync();
      case 'play':
        return const ConnectPlay();
      case 'pause':
        return const ConnectPause();
      case 'next':
        return const ConnectNext();
      case 'prev':
        return const ConnectPrevious();
      case 'seek':
        final ms = j['ms'];
        return ms is int && ms >= 0 ? ConnectSeek(ms) : null;
      case 'vol':
        final v = j['v'];
        return v is num && v >= 0 && v <= 1 ? ConnectVolume(v.toDouble()) : null;
      case 'shuffle':
        final on = j['on'];
        return on is bool ? ConnectShuffle(on) : null;
      case 'repeat':
        final mode = ConnectRepeat.values.where((r) => r.name == j['mode']);
        return mode.isEmpty ? null : ConnectSetRepeat(mode.first);
      case 'add':
        final track = SharedTrack.fromJson(j['track']);
        // A YouTube id is 11 characters; anything else is not something to put in a queue.
        return track != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(track.videoId) ? ConnectAdd(track) : null;
      case 'jump':
        final idx = j['idx'];
        return idx is int && idx >= 0 ? ConnectJumpQueue(idx) : null;
      case 'move':
        final from = j['from'], to = j['to'];
        return from is int && to is int && from >= 0 && to >= 0 && from != to ? ConnectMoveQueue(from, to) : null;
      case 'rm':
        final idx = j['idx'];
        return idx is int && idx >= 0 ? ConnectRemoveQueue(idx) : null;
      case 'dev':
        final id = j['id'];
        return id is String && id.isNotEmpty ? ConnectSetDevice(id) : null;
      case 'eq':
        final on = j['on'];
        final preset = j['preset'];
        if (on is! bool && preset is! String) return null;
        return ConnectSetEq(enabled: on is bool ? on : null, preset: preset is String ? preset : null);
      case 'bp':
        final on = j['on'];
        return on is bool ? ConnectSetBitPerfect(on) : null;
      case 'handoff':
        final track = SharedTrack.fromJson(j['track']);
        final ms = j['ms'];
        final playing = j['playing'];
        return track != null &&
                RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(track.videoId) &&
                ms is int &&
                ms >= 0 &&
                playing is bool
            ? ConnectHandoff(track, positionMs: ms, playing: playing)
            : null;
      case 'load':
        final track = ConnectTrack.fromJson(j['track']), yt = j['yt'], ms = j['ms'], play = j['play'];
        if (track == null || ms is! int || ms < 0 || play is! bool) return null;
        if (yt != null) {
          return yt is String && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(yt)
              ? ConnectLoad(track, videoId: yt, ms: ms, play: play)
              : null;
        }
        // Without a YouTube id the song streams from the controller, named by its 16-hex ref and nothing else.
        return RegExp(r'^[0-9a-f]{16}$').hasMatch(track.ref) ? ConnectLoad(track, ms: ms, play: play) : null;
      default:
        return null;
    }
  }
}

/// "Tell me the state": the first thing a controller sends, and its keep-alive.
class ConnectSync extends ConnectCommand {
  const ConnectSync();
  @override
  Map<String, dynamic> toJson() => {'t': 'sync'};
}

class ConnectPlay extends ConnectCommand {
  const ConnectPlay();
  @override
  Map<String, dynamic> toJson() => {'t': 'play'};
}

class ConnectPause extends ConnectCommand {
  const ConnectPause();
  @override
  Map<String, dynamic> toJson() => {'t': 'pause'};
}

class ConnectNext extends ConnectCommand {
  const ConnectNext();
  @override
  Map<String, dynamic> toJson() => {'t': 'next'};
}

class ConnectPrevious extends ConnectCommand {
  const ConnectPrevious();
  @override
  Map<String, dynamic> toJson() => {'t': 'prev'};
}

class ConnectSeek extends ConnectCommand {
  const ConnectSeek(this.ms);
  final int ms;
  @override
  Map<String, dynamic> toJson() => {'t': 'seek', 'ms': ms};
}

class ConnectVolume extends ConnectCommand {
  const ConnectVolume(this.level);

  /// 0 to 1.
  final double level;
  @override
  Map<String, dynamic> toJson() => {'t': 'vol', 'v': level};
}

class ConnectShuffle extends ConnectCommand {
  const ConnectShuffle(this.on);
  final bool on;
  @override
  Map<String, dynamic> toJson() => {'t': 'shuffle', 'on': on};
}

class ConnectSetRepeat extends ConnectCommand {
  const ConnectSetRepeat(this.mode);
  final ConnectRepeat mode;
  @override
  Map<String, dynamic> toJson() => {'t': 'repeat', 'mode': mode.name};
}

/// Only a YouTube song can be added from another device: a song from someone's own files exists on that device
/// only, and sharing collections is a later stage.
class ConnectAdd extends ConnectCommand {
  const ConnectAdd(this.track);
  final SharedTrack track;
  @override
  Map<String, dynamic> toJson() => {'t': 'add', 'track': track.toJson()};
}

/// Jumps directly to song [index] in the desktop's queue.
class ConnectJumpQueue extends ConnectCommand {
  const ConnectJumpQueue(this.index);
  final int index;
  @override
  Map<String, dynamic> toJson() => {'t': 'jump', 'idx': index};
}

/// Reorders upcoming songs in the desktop's queue (absolute queue indices [from] -> [to]).
class ConnectMoveQueue extends ConnectCommand {
  const ConnectMoveQueue(this.from, this.to);
  final int from;
  final int to;
  @override
  Map<String, dynamic> toJson() => {'t': 'move', 'from': from, 'to': to};
}

/// Removes song [index] from the desktop's queue.
class ConnectRemoveQueue extends ConnectCommand {
  const ConnectRemoveQueue(this.index);
  final int index;
  @override
  Map<String, dynamic> toJson() => {'t': 'rm', 'idx': index};
}

/// Switches the desktop's active audio output device (e.g. DAC, speakers, headphones).
class ConnectSetDevice extends ConnectCommand {
  const ConnectSetDevice(this.deviceId);
  final String deviceId;
  @override
  Map<String, dynamic> toJson() => {'t': 'dev', 'id': deviceId};
}

/// Toggles the desktop equalizer and/or applies an EQ preset.
class ConnectSetEq extends ConnectCommand {
  const ConnectSetEq({this.enabled, this.preset});
  final bool? enabled;
  final String? preset;
  @override
  Map<String, dynamic> toJson() => {
    't': 'eq',
    if (enabled != null) 'on': enabled,
    if (preset != null) 'preset': preset,
  };
}

/// Toggles bit-perfect output mode on the desktop.
class ConnectSetBitPerfect extends ConnectCommand {
  const ConnectSetBitPerfect(this.on);
  final bool on;
  @override
  Map<String, dynamic> toJson() => {'t': 'bp', 'on': on};
}

/// Transfers current playback (track + exact timestamp + play state) to the desktop.
class ConnectHandoff extends ConnectCommand {
  const ConnectHandoff(this.track, {required this.positionMs, required this.playing});
  final SharedTrack track;
  final int positionMs;
  final bool playing;
  @override
  Map<String, dynamic> toJson() => {'t': 'handoff', 'track': track.toJson(), 'ms': positionMs, 'playing': playing};
}

/// "Play this song now", from a controller using the desktop as its speaker: the controller keeps its own queue
/// and sends one song at a time. With [videoId] the desktop plays it from YouTube itself; without, it streams the
/// controller's own file (marked as theirs) named by [track]'s ref over the direct connection of stage 3.
class ConnectLoad extends ConnectCommand {
  const ConnectLoad(this.track, {this.videoId, this.ms = 0, this.play = true});
  final ConnectTrack track;
  final String? videoId;
  final int ms;
  final bool play;
  @override
  Map<String, dynamic> toJson() => {'t': 'load', 'track': track.toJson(), 'yt': ?videoId, 'ms': ms, 'play': play};
}
