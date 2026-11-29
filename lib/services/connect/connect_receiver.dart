import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/track.dart';
import '../cast.dart';
import '../language.dart';
import 'connect_controller.dart';
import 'connect_protocol.dart';
import 'connect_stream.dart';

/// Riflay Connect as a speaker: this device keeps its own queue and plays it on the paired desktop, the way it
/// would on a TV ([Cast]). Each song is sent as a [ConnectLoad]; play, pause, seek and volume are the usual
/// commands; the desktop's state says where it is and when the song ended, and the queue here moves on.
///
/// A song goes over as a YouTube id the desktop plays itself, or, for a file of this device's owner marked as
/// theirs ([ConnectOwnership]), as a ref the desktop streams from here over the direct connection of stage 3.
/// Anything else can't be played there and is said so.
class ConnectReceiver implements CastReceiver {
  ConnectReceiver(this.controller, {ConnectOwnership? ownership})
    : _ownership = ownership ?? ConnectOwnership.shared,
      // Kept: once the link is gone, the controller no longer has a desktop to name.
      id = controller.active?.id ?? '',
      name = controller.active?.name ?? '';

  final ConnectController controller;
  final ConnectOwnership _ownership;

  VoidCallback? _onChanged, _onEnded;
  void Function(String)? _onError, _onLost;

  /// The ref the desktop reports for the song sent last, and where and how it was asked to start.
  String? _ref;
  Duration _from = Duration.zero;
  bool _wantPlaying = false;

  /// The desktop has been seen on the song sent last; before that its state is still the song before.
  bool _seen = false;
  bool _ended = false;

  @override
  final String id;

  @override
  final String name;

  ConnectState? get _mine {
    final s = controller.remote;
    return _seen && s?.track?.ref == _ref ? s : null;
  }

  @override
  bool get playing => _mine?.playing ?? (_wantPlaying && !_ended);

  @override
  bool get loading => _ref != null && !_seen;

  @override
  Duration get position => _mine == null ? (_ended ? duration ?? _from : _from) : controller.position;

  @override
  Duration? get duration {
    final ms = _mine?.durationMs;
    return ms == null ? null : Duration(milliseconds: ms);
  }

  @override
  int? get volume => controller.remote == null ? null : (controller.remote!.volume * 100).round();

  @override
  Future<void> open({
    required VoidCallback onChanged,
    required VoidCallback onEnded,
    required void Function(String message) onError,
    required void Function(String message) onLost,
  }) async {
    if (controller.state != ConnectLinkState.connected) throw StateError('Riflay Connect is not connected');
    _onChanged = onChanged;
    _onEnded = onEnded;
    _onError = onError;
    _onLost = onLost;
    controller.addListener(_follow);
  }

  /// What to send for [t], or null when the desktop has no way to play it.
  Future<ConnectLoad?> loadFor(Track t, {Duration from = Duration.zero, bool play = true}) async {
    await _ownership.ensureLoaded();
    final ms = from.inMilliseconds;
    if (_ownership.canStream(t)) return ConnectLoad(ConnectTrack.of(t), ms: ms, play: play);
    final yt = t.youtubeId;
    if (yt == null) return null;
    final ref = connectRef(Track.youtube(videoId: yt, title: t.title, artist: t.artist).id);
    final base = ConnectTrack.of(t);
    return ConnectLoad(
      ConnectTrack(
        ref: ref,
        title: base.title,
        artist: base.artist,
        durationMs: base.durationMs,
        artworkUrl: base.artworkUrl,
      ),
      videoId: yt,
      ms: ms,
      play: play,
    );
  }

  @override
  Future<void> load(CastItem item, {Duration from = Duration.zero, bool play = true}) async {
    final t = item.track;
    final command = t == null ? null : await loadFor(t, from: from, play: play);
    if (command == null) {
      // The song before must not carry on there as if it were this one.
      controller.pause();
      _ref = null;
      _onChanged?.call();
      return _onError?.call(tr.couldntPlayOnDevice(item.title, name));
    }
    _ref = command.track.ref;
    _from = from;
    _wantPlaying = play;
    _seen = false;
    _ended = false;
    controller.send(command);
    _onChanged?.call();
  }

  @override
  Future<void> play() async {
    _wantPlaying = true;
    controller.play();
  }

  @override
  Future<void> pause() async {
    _wantPlaying = false;
    controller.pause();
  }

  @override
  Future<void> seek(Duration to) async {
    _from = to;
    controller.seek(to);
  }

  @override
  Future<void> setVolume(int volume) async => controller.setVolume(volume / 100);

  void _follow() {
    if (controller.active == null) {
      // Disconnected on purpose (or the pairing was removed): carry on here.
      final lost = _onLost;
      unawaited(close(stop: false));
      return lost?.call(tr.lostConnectionTo(name));
    }
    final s = controller.remote;
    if (_ref != null && !_ended && s != null) {
      if (s.track?.ref == _ref) {
        // Seen only once it is not already over: the same song sent again (repeat one) must start first.
        final over = connectReceiverEnded(s);
        if (_seen && over) {
          _end();
        } else if (!over) {
          _seen = true;
        }
      } else if (_seen) {
        // The desktop moved on to something else by itself: for the queue here, that song is over.
        _end();
      }
    }
    _onChanged?.call();
  }

  void _end() {
    _ended = true;
    _wantPlaying = false;
    _onEnded?.call();
  }

  @override
  Future<void> close({bool stop = true}) async {
    controller.removeListener(_follow);
    if (stop) controller.pause();
    _ref = null;
    _onChanged = _onEnded = null;
    _onError = _onLost = null;
  }
}

/// The desktop stopped at the end of the song: paused with less than [margin] to go.
@visibleForTesting
bool connectReceiverEnded(ConnectState s, {int margin = 1500}) {
  final end = s.durationMs;
  return !s.playing && end != null && end > 0 && s.positionMs >= end - margin;
}
