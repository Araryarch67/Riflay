import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'play_history.dart' show PlayTracker;
import 'spotify_bridge.dart';
import 'private_session.dart';

/// What happened to the last Spotify song's listen.
enum SpotifyListenState {
  /// Spotify's event receiver took it. It shows in Recently played / Wrapped only if Spotify keeps it.
  sent,

  /// Not sent: the song's audio didn't come from Spotify (no Premium, an account Spotify gives no audio keys,
  /// or a phone build), so there was no Spotify listen to report.
  notFromSpotify,

  /// Spotify didn't take it, or couldn't be reached; [SpotifyListen.reason] says why.
  failed,
}

class SpotifyListen {
  const SpotifyListen(this.track, this.state, this.at, {this.reason});
  final Track track;
  final SpotifyListenState state;
  final DateTime at;
  final String? reason;
}

/// Adds songs played from Spotify (via [SpotifyBridge]) to the account's Spotify history, so they count in
/// Recently played and Wrapped. Off until turned on: it speaks Spotify's internal event protocol as the
/// desktop app, which Spotify doesn't offer to other apps.
///
/// A listen is reported once it is over (song changed, ended or looped) and counted (30 s heard, or the song
/// ended), with the time actually heard: only songs whose audio Spotify served, never one played from YouTube
/// in its place.
class SpotifyPlayReport extends ChangeNotifier {
  SpotifyPlayReport({SpotifyBridge? bridge, DateTime Function()? now})
    : _bridge = bridge ?? SpotifyBridge.instance,
      _now = now ?? DateTime.now;

  static final instance = SpotifyPlayReport();

  static const _key = 'spotify.reportPlays.v1';

  final SpotifyBridge _bridge;
  final DateTime Function() _now;

  bool enabled = false;
  bool _loaded = false;

  /// The last Spotify song's listen: the marker on the Spotify page.
  SpotifyListen? last;

  /// Listens Spotify took since Riflay started.
  int sent = 0;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    enabled = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    notifyListeners();
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, v);
  }

  final _tracker = PlayTracker();

  /// The song whose audio Spotify served while it played (the player's source has moved on by the time its
  /// listen is handed over).
  String? _servedId;

  /// One look at the player, about once a second. [fromSpotify]: the current song's audio is Spotify's own.
  @visibleForTesting
  List<Future<void>> tick({
    required Track? track,
    required Duration position,
    required bool ended,
    required bool fromSpotify,
  }) {
    if (!enabled || PrivateSession.on) return const [];
    // Paused counts as playing here: the clock only adds time when the position moves, and a pause must not
    // end the listen (Spotify reports one listen per play, pauses included).
    final over = _tracker.tick(track: track, position: position, playing: true, ended: ended);
    final served = _servedId;
    if (fromSpotify && track != null) _servedId = track.id;
    return [for (final p in over) _report(p.track, p.heard, ended: ended, served: p.track.id == served)];
  }

  Future<void> _report(Track track, Duration heard, {required bool ended, required bool served}) async {
    final id = track.spotifyId;
    if (id == null) return;
    final length = track.duration;
    final finished = ended || (length != null && heard >= length - const Duration(seconds: 3));
    final at = _now();
    if (!served) {
      _set(SpotifyListen(track, SpotifyListenState.notFromSpotify, at));
      return;
    }
    try {
      await _bridge.reportListen(id, startedAt: at.subtract(heard), heard: heard, finished: finished);
      sent++;
      _set(SpotifyListen(track, SpotifyListenState.sent, at));
    } on SpotifyBridgeError catch (e) {
      final state = e.reason == 'not_served' ? SpotifyListenState.notFromSpotify : SpotifyListenState.failed;
      _set(SpotifyListen(track, state, at, reason: e.reason));
    } catch (e) {
      _set(SpotifyListen(track, SpotifyListenState.failed, at, reason: '$e'));
    }
  }

  void _set(SpotifyListen listen) {
    last = listen;
    notifyListeners();
  }

  /// Follows the player: [ticks] about once a second, [current] the song playing, [ended] whether the queue
  /// finished, [fromSpotify] whether the current audio is Spotify's.
  /// shortcut: a listen still playing when Riflay quits is not reported; hand it over from the app's shutdown if
  /// that matters.
  StreamSubscription<Duration> follow(
    Stream<Duration> ticks, {
    required Track? Function() current,
    required bool Function() ended,
    required bool Function() fromSpotify,
  }) {
    load().ignore();
    return ticks.listen((position) {
      tick(track: current(), position: position, ended: ended(), fromSpotify: fromSpotify()).ignore();
    });
  }
}

extension on List<Future<void>> {
  void ignore() {
    for (final f in this) {
      f.ignore();
    }
  }
}
