import 'package:flutter/foundation.dart';

/// A-B Loop & Practice Mode: repeats a chosen section `[pointA, pointB]` of the current song.
/// Automatically clears when the track changes so it never traps the next song.
class AbLoop extends ChangeNotifier {
  Duration? _pointA;
  Duration? _pointB;
  String? _trackId;
  int _loopCount = 0;
  DateTime? _lastJump;

  Duration? get pointA => _pointA;
  Duration? get pointB => _pointB;
  String? get trackId => _trackId;
  int get loopCount => _loopCount;

  bool get hasA => _pointA != null;
  bool get hasB => _pointB != null;
  bool get active => _pointA != null && _pointB != null && _pointB! > _pointA!;

  void setA(Duration position, {String? trackId}) {
    final pos = position < Duration.zero ? Duration.zero : position;
    _trackId = trackId ?? _trackId;
    _pointA = pos;
    if (_pointB != null && _pointB! <= pos) {
      _pointB = null;
    }
    _loopCount = 0;
    _lastJump = null;
    notifyListeners();
  }

  void setB(Duration position, {String? trackId}) {
    final pos = position < Duration.zero ? Duration.zero : position;
    _trackId = trackId ?? _trackId;
    if (_pointA == null) {
      _pointA = Duration.zero;
      _pointB = pos;
    } else if (pos < _pointA!) {
      _pointB = _pointA;
      _pointA = pos;
    } else if (pos == _pointA!) {
      _pointB = pos + const Duration(milliseconds: 500);
    } else {
      _pointB = pos;
    }
    _loopCount = 0;
    _lastJump = null;
    notifyListeners();
  }

  /// Sets both A and B together (e.g. from a visual RangeSlider).
  void setRange(Duration start, Duration end, {String? trackId}) {
    var a = start < Duration.zero ? Duration.zero : start;
    var b = end < Duration.zero ? Duration.zero : end;
    if (b <= a) b = a + const Duration(milliseconds: 500);
    _trackId = trackId ?? _trackId;
    _pointA = a;
    _pointB = b;
    _lastJump = null;
    notifyListeners();
  }

  void nudgeA(Duration delta, Duration maxDuration) {
    final current = _pointA ?? Duration.zero;
    final next = _clamp(current + delta, Duration.zero, maxDuration);
    if (_pointB != null && next >= _pointB!) return;
    _pointA = next;
    notifyListeners();
  }

  void nudgeB(Duration delta, Duration maxDuration) {
    final current = _pointB ?? maxDuration;
    final next = _clamp(current + delta, Duration.zero, maxDuration);
    if (_pointA != null && next <= _pointA!) return;
    _pointB = next;
    notifyListeners();
  }

  /// Convenience 1-tap state machine: Off -> Set A -> Set B -> Clear.
  void toggleAt(Duration position, {String? trackId}) {
    if (_pointA == null) {
      setA(position, trackId: trackId);
    } else if (_pointB == null) {
      setB(position, trackId: trackId);
    } else {
      clear();
    }
  }

  void clear() {
    if (_pointA == null && _pointB == null && _loopCount == 0) return;
    _pointA = null;
    _pointB = null;
    _trackId = null;
    _loopCount = 0;
    _lastJump = null;
    notifyListeners();
  }

  /// Clears the loop if playback moved to a different track.
  void onTrackChanged(String? newTrackId) {
    if (_trackId != null && newTrackId != _trackId) {
      clear();
    }
  }

  /// Called on playback position updates. Returns [pointA] when playback reaches or passes [pointB] so the caller
  /// seeks back to A. Debounced by 250ms to prevent double-triggering while the seek completes.
  Duration? checkPosition(Duration position, {DateTime? now}) {
    if (!active) return null;
    if (position < _pointB!) return null;
    final t = now ?? DateTime.now();
    if (_lastJump != null && t.difference(_lastJump!) < const Duration(milliseconds: 250)) {
      return null;
    }
    _lastJump = t;
    _loopCount++;
    notifyListeners();
    return _pointA;
  }

  static Duration _clamp(Duration v, Duration min, Duration max) {
    if (v < min) return min;
    if (max > min && v > max) return max;
    return v;
  }
}
