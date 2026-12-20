import 'package:flutter/foundation.dart';

/// Why a song stalled or was tried again, in plain words, so a problem like "songs stop at a minute" shows its
/// cause on the device (Settings › Sound › Streaming & Bandwidth › Playback problems). This session only, last 100.
enum PlaybackProblem {
  /// googlevideo refused the link (403 and the like): a new one was looked up.
  linkRefused,

  /// The server said to wait (429, 5xx).
  serverBusy,

  /// A connection sent nothing for a while, or dropped.
  noData,

  /// The player failed on the song and opened it again.
  retried,

  /// Play on a song stuck loading opened it afresh.
  reopened,

  /// Every try failed: the song was given up on.
  gaveUp,
}

class PlaybackLog extends ChangeNotifier {
  PlaybackLog._();
  static final instance = PlaybackLog._();
  static const max = 100;

  final _entries = <({DateTime at, String song, PlaybackProblem problem})>[];

  /// Newest first.
  List<({DateTime at, String song, PlaybackProblem problem})> get entries => _entries.reversed.toList();

  void add(String song, PlaybackProblem problem) {
    // The same trouble on the same song within a few seconds (a chunk after a chunk) is one line.
    if (_entries.lastOrNull case final last?
        when last.song == song &&
            last.problem == problem &&
            DateTime.now().difference(last.at) < const Duration(seconds: 10)) {
      return;
    }
    _entries.add((at: DateTime.now(), song: song, problem: problem));
    if (_entries.length > max) _entries.removeAt(0);
    notifyListeners();
  }

  @visibleForTesting
  void clear() => _entries.clear();
}
