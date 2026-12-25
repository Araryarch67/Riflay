import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';

import '../../models/track.dart';
import '../../platform/host.dart';
import '../media_session.dart';
import '../player_controller.dart';
import '../system_tray.dart';
import 'media_session_service.dart';
import 'mpris_controls_web.dart' if (dart.library.io) 'mpris_controls.dart';
import 'mpris_player.dart';
import 'windows_media_controls.dart';

/// [PlayerController] as the media session sees it. Every command goes to the controller's own methods, so the
/// libmpv pipeline, DSP, bit-perfect output, casting and Listen Together all behave as with the app's buttons.
class PlayerControllerBinding implements MediaSessionPlayer {
  PlayerControllerBinding(this._c);

  final PlayerController _c;

  // The account too: a like from the app or YouTube Music changes the heart.
  @override
  void addListener(VoidCallback listener) {
    _c.addListener(listener);
    _c.ytMusic.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    _c.removeListener(listener);
    _c.ytMusic.removeListener(listener);
  }

  @override
  Stream<void> get discontinuities {
    final p = _c.player;
    late final StreamController<void> out;
    final subs = <StreamSubscription<Object?>>[];
    out = StreamController<void>(
      onListen: () => subs.addAll([
        // Loading, buffering, playing, completed: the session shows each.
        p.playerStateStream.listen((_) => out.add(null)),
        // A seek, here or from the system, or the next song.
        p.positionDiscontinuityStream.listen((_) => out.add(null)),
        p.durationStream.listen((_) => out.add(null)),
        p.speedStream.listen((_) => out.add(null)),
      ]),
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  @override
  MediaSessionState snapshot() {
    final t = _c.currentTrack;
    final p = _c.player;
    return MediaSessionState(
      track: t == null ? null : infoOf(t, duration: _c.duration),
      // At the end of the queue just_audio keeps `playing` on although nothing sounds; the system must then offer
      // Play (which starts the queue over), not Pause.
      playing: _c.isPlaying && (_c.casting || p.processingState != ProcessingState.completed),
      processing: _c.casting
          ? (_c.isBuffering ? MediaProcessing.buffering : MediaProcessing.ready)
          : switch (p.processingState) {
              // Between songs, or a song opened but not started: there is something to play.
              ProcessingState.idle => t == null ? MediaProcessing.idle : MediaProcessing.ready,
              ProcessingState.loading => MediaProcessing.loading,
              ProcessingState.buffering => MediaProcessing.buffering,
              ProcessingState.ready => MediaProcessing.ready,
              ProcessingState.completed => MediaProcessing.completed,
            },
      position: _c.position,
      bufferedPosition: p.bufferedPosition,
      speed: p.speed,
      canNext: _c.hasNext,
      // Previous restarts the song when there is none before it.
      canPrevious: t != null,
      shuffle: _c.shuffle,
      repeat: switch (_c.loopMode) {
        LoopMode.off => MediaRepeat.off,
        LoopMode.all => MediaRepeat.all,
        LoopMode.one => MediaRepeat.one,
      },
      liked: t != null && t.isRemote && _c.ytMusic.canEdit ? _c.ytMusic.isLiked(t) : null,
    );
  }

  /// [t] as the system shows it; [duration] is the player's, known once the song is open.
  static MediaTrackInfo infoOf(Track t, {Duration? duration}) => MediaTrackInfo(
    id: t.id,
    title: t.title,
    artist: t.artist,
    album: t.album,
    duration: duration ?? t.duration,
    // Android's cover is always a file made for it ([artworkFor]), so each lyric line carries it from memory.
    artUri: Host.isAndroid ? null : _coverUrl(t),
  );

  static Uri? _coverUrl(Track t) => t.streams && t.artworkUrl != null ? Uri.tryParse(t.artworkUrl!) : null;

  @override
  Future<Uri?> artworkFor(MediaTrackInfo track) async {
    final t = _c.currentTrack;
    if (t == null || t.id != track.id) return null;
    // One that didn't load is left to audio_service, which asks again with every line.
    if (Host.isAndroid) return await MediaSession.sessionCover(t) ?? _coverUrl(t);
    return (await MediaSession.artFile(t))?.uri;
  }

  @override
  Future<void> play() => _c.play();

  @override
  Future<void> pause() => _c.pause();

  @override
  Future<void> togglePlayPause() => _c.togglePlay();

  @override
  Future<void> next() => _c.next();

  @override
  Future<void> previous() => _c.previous();

  /// Stop keeps the queue and the place in the song: the system's Stop pauses.
  @override
  Future<void> stop() => _c.pause();

  @override
  Future<void> seek(Duration position) => _c.seek(position);

  @override
  Future<void> toggleShuffle() => _c.toggleShuffle();

  @override
  Future<void> cycleRepeat() => _c.cycleLoopMode();

  @override
  Future<void> toggleLike() async {
    final t = _c.currentTrack;
    if (t == null || !t.isRemote || !_c.ytMusic.canEdit) return;
    await _c.ytMusic.setLiked(t, !_c.ytMusic.isLiked(t));
  }
}

/// The rest of what Linux' media widgets show and set.
class ControllerMprisPlayer implements MprisPlayer {
  ControllerMprisPlayer(this._c);

  final PlayerController _c;

  /// The controller too: while casting the volume is the device's.
  @override
  late final Listenable changes = Listenable.merge([_c, _c.volumeLevel, _c.audio]);

  @override
  Duration get position => _c.position;

  @override
  double get volume => _c.volume;

  @override
  double get rate => _c.audio.effectiveTempo;

  @override
  (double, double) get rates => _c.audio.tempoPitchActive ? (0.5, 2.0) : (1.0, 1.0);

  @override
  Future<void> setVolume(double volume) async {
    if (_c.canSetVolume) await _c.setVolume(volume);
  }

  @override
  Future<void> setRate(double rate) => _c.audio.setTempo(rate);

  @override
  Future<void> setShuffle(bool on) async {
    if (_c.shuffle != on) await _c.toggleShuffle();
  }

  @override
  Future<void> setRepeat(MediaRepeat repeat) => _c.setLoopMode(switch (repeat) {
    MediaRepeat.off => LoopMode.off,
    MediaRepeat.all => LoopMode.all,
    MediaRepeat.one => LoopMode.one,
  });

  @override
  Future<void> raise() => SystemTray.bringToFront();

  @override
  Future<void> quit() => SystemTray.quitApp();
}

/// Starts Riflay's media session for [c]: Windows SMTC on Windows, MPRIS on Linux, audio_service everywhere else
/// (Android MediaSession, iOS / macOS MPRemoteCommandCenter, the browser's Media Session). Once per process.
Future<MediaSessionService> startMediaSession(PlayerController c) async {
  final s = await MediaSessionService.start(PlayerControllerBinding(c), [
    WindowsMediaControls(),
    MprisControls(ControllerMprisPlayer(c)),
    AudioServiceAdapter(c),
  ]);
  // Back in the foreground, the system is told everything again (it may have dropped the session meanwhile).
  _lifecycle ??= AppLifecycleListener(onStateChange: (state) => MediaSessionService.instance?.handleLifecycle(state));
  return s;
}

AppLifecycleListener? _lifecycle;
