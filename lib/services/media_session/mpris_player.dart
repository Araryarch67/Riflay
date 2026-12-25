import 'package:flutter/foundation.dart';

import 'media_session_service.dart';

/// What MPRIS asks of the player beyond [MediaSessionState] and [MediaCommand]: values read at any moment, and
/// ones set outright rather than stepped through.
abstract interface class MprisPlayer {
  /// Fires when [volume], [rate] or [rates] may have changed.
  Listenable get changes;

  /// Where the song is right now.
  Duration get position;

  /// The volume slider, 0 to 1.
  double get volume;

  /// How fast the song plays, and the slowest and fastest it can be set to (the same when it can't).
  double get rate;
  (double, double) get rates;

  Future<void> setVolume(double volume);
  Future<void> setRate(double rate);
  Future<void> setShuffle(bool on);
  Future<void> setRepeat(MediaRepeat repeat);
  Future<void> raise();
  Future<void> quit();
}
