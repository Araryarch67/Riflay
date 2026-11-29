import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/track.dart';
import 'ffmpeg.dart';

/// ReplayGain 2.0 reference loudness (-18.0 LUFS per Hydrogenaudio / EBU R128 recommendation).
const double replayGainReferenceLufs = -18.0;

/// Measured loudness and ReplayGain values for one audio file.
@immutable
class ReplayGainMeasurement {
  const ReplayGainMeasurement({
    required this.path,
    required this.integratedLufs,
    required this.truePeakDb,
    this.albumGainDb,
    this.albumPeak,
  });

  final String path;
  final double integratedLufs;
  final double truePeakDb;
  final double? albumGainDb;
  final double? albumPeak;

  /// Track gain in dB relative to [replayGainReferenceLufs].
  double get trackGainDb => replayGainReferenceLufs - integratedLufs;

  /// Linear peak amplitude (1.0 = 0 dBFS).
  double get trackPeak => math.pow(10.0, truePeakDb / 20.0).toDouble();

  String get trackGainTag => formatGainDb(trackGainDb);
  String get trackPeakTag => trackPeak.toStringAsFixed(6);
  String? get albumGainTag => albumGainDb == null ? null : formatGainDb(albumGainDb!);
  String? get albumPeakTag => albumPeak?.toStringAsFixed(6);

  ReplayGainMeasurement withAlbum({required double gainDb, required double peak}) => ReplayGainMeasurement(
    path: path,
    integratedLufs: integratedLufs,
    truePeakDb: truePeakDb,
    albumGainDb: gainDb,
    albumPeak: peak,
  );

  static String formatGainDb(double db) {
    final sign = db >= 0 ? '+' : '';
    return '$sign${db.toStringAsFixed(2)} dB';
  }
}

/// Outcome of scanning and (optionally) tagging one track.
@immutable
class ReplayGainItemResult {
  const ReplayGainItemResult({required this.track, this.measurement, this.written = false, this.error});

  final Track track;
  final ReplayGainMeasurement? measurement;
  final bool written;
  final String? error;

  bool get ok => error == null && measurement != null;
}

/// Batch ReplayGain / EBU R128 LUFS scanner and lossless tag writer backed by FFmpeg.
class ReplayGainScanner extends ChangeNotifier {
  static const supportedExtensions = {'flac', 'mp3', 'ogg', 'oga', 'opus', 'm4a', 'alac', 'wv', 'wav'};

  bool _running = false;
  bool _cancelled = false;
  int _total = 0;
  int _processed = 0;
  String? _currentTitle;
  String? _fatalError;
  final List<ReplayGainItemResult> _results = [];

  bool get running => _running;
  int get total => _total;
  int get processed => _processed;
  String? get currentTitle => _currentTitle;
  String? get fatalError => _fatalError;
  List<ReplayGainItemResult> get results => List.unmodifiable(_results);
  int get succeededCount => _results.where((r) => r.ok).length;
  int get failedCount => _results.where((r) => !r.ok).length;

  /// Parses integrated loudness (LUFS) and true peak (dBTP) from FFmpeg's `ebur128=peak=true` stderr summary.
  static ReplayGainMeasurement? parseEbur128Output(String path, String stderr) {
    final summaryIdx = stderr.lastIndexOf('Summary:');
    final tail = summaryIdx >= 0 ? stderr.substring(summaryIdx) : stderr;

    final iMatch = RegExp(r'I:\s+(-?\d+(?:\.\d+)?)\s+LUFS').firstMatch(tail);
    if (iMatch == null) return null;
    final lufs = double.tryParse(iMatch.group(1)!);
    if (lufs == null || !lufs.isFinite) return null;

    final peakMatch = RegExp(r'Peak:\s+(-?\d+(?:\.\d+)?)\s+dBFS').firstMatch(tail);
    final peakDb = peakMatch == null ? 0.0 : (double.tryParse(peakMatch.group(1)!) ?? 0.0);

    return ReplayGainMeasurement(path: path, integratedLufs: lufs, truePeakDb: peakDb);
  }

  /// Computes energy-averaged album gain and maximum linear peak for a group of measurements.
  static ({double gainDb, double peak}) computeAlbumStats(List<ReplayGainMeasurement> items) {
    if (items.isEmpty) return (gainDb: 0.0, peak: 1.0);
    var energySum = 0.0;
    var maxPeak = 0.0;
    for (final m in items) {
      energySum += math.pow(10.0, m.integratedLufs / 10.0).toDouble();
      if (m.trackPeak > maxPeak) maxPeak = m.trackPeak;
    }
    final avgLufs = 10.0 * (math.log(energySum / items.length) / math.ln10);
    return (gainDb: replayGainReferenceLufs - avgLufs, peak: maxPeak);
  }

  static bool canProcessPath(String? path) {
    if (path == null || path.isEmpty) return false;
    final ext = p.extension(path).replaceFirst('.', '').toLowerCase();
    return supportedExtensions.contains(ext);
  }

  void cancel() {
    if (_running) {
      _cancelled = true;
      notifyListeners();
    }
  }

  /// Scans [tracks] (local files only) with FFmpeg EBU R128 and writes ReplayGain tags in-place using `-c copy`
  /// when [writeTags] is true.
  Future<void> run(List<Track> tracks, {bool writeTags = true, bool includeAlbumGain = true}) async {
    if (_running) return;
    final eligible = [
      for (final t in tracks)
        if (!t.isRemote && canProcessPath(t.path) && File(t.path!).existsSync()) t,
    ];

    _running = true;
    _cancelled = false;
    _total = eligible.length;
    _processed = 0;
    _currentTitle = null;
    _fatalError = null;
    _results.clear();
    notifyListeners();

    if (eligible.isEmpty) {
      _running = false;
      notifyListeners();
      return;
    }

    final String ffmpeg;
    try {
      ffmpeg = await Ffmpeg.executable();
    } catch (e) {
      debugPrint('ReplayGainScanner: ffmpeg unavailable: $e');
      _fatalError = '$e';
      _running = false;
      notifyListeners();
      return;
    }

    // Group by album (or parent folder if album is empty) so album gain is computed per album.
    final groups = <String, List<Track>>{};
    for (final t in eligible) {
      final album = (t.album ?? '').trim();
      final key = album.isNotEmpty ? album.toLowerCase() : p.dirname(t.path!);
      groups.putIfAbsent(key, () => []).add(t);
    }

    for (final group in groups.values) {
      if (_cancelled) break;

      final measured = <(Track, ReplayGainMeasurement)>[];
      for (final track in group) {
        if (_cancelled) break;
        _currentTitle = track.title;
        notifyListeners();
        try {
          final m = await _measureFile(ffmpeg, track.path!);
          if (m == null) {
            _results.add(ReplayGainItemResult(track: track, error: 'Could not measure loudness'));
          } else {
            measured.add((track, m));
          }
        } catch (e) {
          debugPrint('ReplayGainScanner: measure failed for ${track.path}: $e');
          _results.add(ReplayGainItemResult(track: track, error: '$e'));
        }
        if (!writeTags) {
          if (measured.isNotEmpty && measured.last.$1 == track) {
            _results.add(ReplayGainItemResult(track: track, measurement: measured.last.$2));
          }
          _processed++;
          notifyListeners();
        }
      }

      if (_cancelled || !writeTags || measured.isEmpty) continue;

      final albumStats = includeAlbumGain && measured.length > 1
          ? computeAlbumStats([for (final (_, m) in measured) m])
          : null;

      for (final (track, raw) in measured) {
        if (_cancelled) break;
        final m = albumStats == null ? raw : raw.withAlbum(gainDb: albumStats.gainDb, peak: albumStats.peak);
        _currentTitle = track.title;
        notifyListeners();
        try {
          await _writeTagsLosslessly(ffmpeg, track.path!, m);
          _results.add(ReplayGainItemResult(track: track, measurement: m, written: true));
        } catch (e) {
          debugPrint('ReplayGainScanner: write failed for ${track.path}: $e');
          _results.add(ReplayGainItemResult(track: track, measurement: m, error: '$e'));
        }
        _processed++;
        notifyListeners();
      }
    }

    _currentTitle = null;
    _running = false;
    notifyListeners();
  }

  Future<ReplayGainMeasurement?> _measureFile(String ffmpeg, String path) async {
    final res = await Process.run(ffmpeg, [
      '-hide_banner',
      '-nostats',
      '-i',
      path,
      '-af',
      'ebur128=peak=true',
      '-f',
      'null',
      '-',
    ]);
    if (res.exitCode != 0) return null;
    return parseEbur128Output(path, '${res.stderr}');
  }

  Future<void> _writeTagsLosslessly(String ffmpeg, String path, ReplayGainMeasurement m) async {
    final ext = p.extension(path);
    final dir = p.dirname(path);
    final base = p.basenameWithoutExtension(path);
    final tmp = File(p.join(dir, '.$base.riflay_rg_tmp$ext'));
    try {
      final args = <String>[
        '-hide_banner',
        '-y',
        '-i',
        path,
        '-map',
        '0',
        '-c',
        'copy',
        '-metadata',
        'REPLAYGAIN_TRACK_GAIN=${m.trackGainTag}',
        '-metadata',
        'REPLAYGAIN_TRACK_PEAK=${m.trackPeakTag}',
        if (m.albumGainTag != null) ...['-metadata', 'REPLAYGAIN_ALBUM_GAIN=${m.albumGainTag}'],
        if (m.albumPeakTag != null) ...['-metadata', 'REPLAYGAIN_ALBUM_PEAK=${m.albumPeakTag}'],
        tmp.path,
      ];
      final res = await Process.run(ffmpeg, args);
      if (res.exitCode != 0 || !tmp.existsSync() || tmp.lengthSync() == 0) {
        throw ProcessException(ffmpeg, args, '${res.stderr}', res.exitCode);
      }
      await tmp.rename(path);
    } catch (_) {
      if (tmp.existsSync()) tmp.deleteSync();
      rethrow;
    }
  }
}
