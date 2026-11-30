import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'audio_analysis.dart';
import 'chords_core.dart';
import 'lyrics.dart';
import 'pcm_decoder.dart';

export 'chords_core.dart' show ChordSheet, PlacedChord, transposeChord, chordPitchClasses, chordNoteNames;

/// Chords over a song's timed lyrics. A chord sheet comes first: the person's own ChordPro file for the song, or one
/// beside the song's file (`song.cho`, `.chordpro`, `.crd`). Without one, chords are detected automatically from the
/// song's audio — both local files and streamed songs (YouTube Music, Spotify, SoundCloud, Monochrome) — and cached.
abstract final class Chords {
  /// Whether the lyrics show chords.
  static final show = ValueNotifier(false);

  /// Live transpose offset in semitones (-6..+6) applied to displayed chords.
  static final transpose = ValueNotifier<int>(0);

  static Future<void>? _loading;
  static Future<void> load() => _loading ??= () async {
    final prefs = await SharedPreferences.getInstance();
    show.value = prefs.getBool('lyrics.chords') ?? false;
    show.addListener(() => prefs.setBool('lyrics.chords', show.value));
  }();

  static const sheetExtensions = ['cho', 'chordpro', 'crd', 'chopro', 'pro'];

  static final _guesses = <String, Future<List<(double, String)>?>>{};

  /// The chords over [lyrics]' lines for [track]; supports local files and streamed songs via [streamInput].
  static Future<ChordSheet?> forTrack(Track track, Lyrics lyrics, {PcmInput? streamInput}) async {
    if (!lyrics.synced) return null;
    final sheet = await _sheetOf(track);
    if (sheet != null) {
      final lines = placeSheetChords(lyrics.lines, parseChordPro(sheet));
      final placed = ChordSheet(lines, guessed: false);
      if (!placed.isEmpty) return placed;
    }
    final path = AudioAnalysis.fileOf(track);
    if (path != null && AudioAnalysis.supported) {
      final guess = await (_guesses[path] ??= _guessFile(path));
      if (guess == null) {
        _guesses.remove(path);
        return null;
      }
      return ChordSheet(placeTimedChords(lyrics.lines, guess), guessed: true);
    }
    if (streamInput != null && (MpvPcm.supported || (streamInput.path != null && FfmpegPcm.supported))) {
      final key = 'stream:${track.id}';
      final guess = await (_guesses[key] ??= _guessStream(track.id, streamInput));
      if (guess == null) {
        _guesses.remove(key);
        return null;
      }
      return ChordSheet(placeTimedChords(lyrics.lines, guess), guessed: true);
    }
    return null;
  }

  static Future<Directory> _mine() async =>
      Directory(p.join((await getApplicationSupportDirectory()).path, 'my-chords'));

  static Future<File> _myFile(Track track) async =>
      File(p.join((await _mine()).path, '${UserLyrics.keyOf(track)}.cho'));

  static Future<bool> hasMine(Track track) async {
    try {
      return await (await _myFile(track)).exists();
    } catch (_) {
      return false; // no app folder (tests, the web)
    }
  }

  static Future<String?> _sheetOf(Track track) async {
    final List<File> candidates;
    try {
      candidates = [
        await _myFile(track),
        if (AudioAnalysis.fileOf(track) case final song?)
          for (final ext in sheetExtensions) File('${p.withoutExtension(song)}.$ext'),
      ];
    } catch (_) {
      return null; // no app folder (tests, the web)
    }
    for (final f in candidates) {
      try {
        if (await f.exists()) return await f.readAsString();
      } catch (e) {
        debugPrint('Chords: could not read ${f.path}: $e');
      }
    }
    return null;
  }

  /// Keeps [text] (a ChordPro sheet) as [track]'s chords.
  static Future<void> saveMine(Track track, String text) async {
    final f = await _myFile(track);
    await f.parent.create(recursive: true);
    final part = File('${f.path}.part');
    await part.writeAsString(text);
    await part.rename(f.path);
  }

  static Future<void> removeMine(Track track) async {
    final f = await _myFile(track);
    if (await f.exists()) await f.delete();
  }

  /// 11 kHz is plenty for chords (they are read below 1.8 kHz) and keeps a song's samples near 10 MB.
  static const _rate = 11025;

  static Future<List<(double, String)>?> _guessFile(String path) async {
    final stat = File(path).statSync();
    final cache = File(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'chords',
        '${sha1.convert(utf8.encode('$path|${stat.size}|${stat.modified.millisecondsSinceEpoch}'))}.json',
      ),
    );
    return _decodeAndDetect(cache, PcmInput.file(path), label: path);
  }

  static Future<List<(double, String)>?> _guessStream(String trackId, PcmInput input) async {
    final cache = File(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'chords',
        '${sha1.convert(utf8.encode('stream|$trackId'))}.json',
      ),
    );
    return _decodeAndDetect(cache, input, label: trackId);
  }

  static Future<List<(double, String)>?> _decodeAndDetect(File cache, PcmInput input, {required String label}) async {
    try {
      if (await cache.exists()) {
        return [
          for (final c in jsonDecode(await cache.readAsString()) as List) ((c[0] as num).toDouble(), c[1] as String),
        ];
      }
      final pcm = MpvPcm.supported
          ? await MpvPcm.decode(input, rate: _rate, bits: 16)
          : await FfmpegPcm.decode(input.path!, rate: _rate, bits: 16);
      final bytes = BytesBuilder(copy: false);
      try {
        await for (final chunk in pcm.data) {
          bytes.add(chunk);
        }
      } finally {
        await pcm.cancel();
      }
      final rawBytes = bytes.takeBytes();
      if (rawBytes.isEmpty) return null;
      final data = TransferableTypedData.fromList([rawBytes]);
      final channels = pcm.channels, rate = pcm.rate;
      final chords = await Isolate.run(() {
        final raw = data.materialize().asByteData();
        final frames = raw.lengthInBytes ~/ (2 * channels);
        final mono = Float32List(frames);
        for (var i = 0; i < frames; i++) {
          var sum = 0;
          for (var ch = 0; ch < channels; ch++) {
            sum += raw.getInt16((i * channels + ch) * 2, Endian.little);
          }
          mono[i] = sum / (channels * 32768);
        }
        return detectChords(mono, rate);
      });
      await cache.parent.create(recursive: true);
      await cache.writeAsString(
        jsonEncode([
          for (final (at, name) in chords) [at, name],
        ]),
      );
      return chords;
    } catch (e) {
      debugPrint('Chords: could not guess $label: $e');
      return null;
    }
  }
}
