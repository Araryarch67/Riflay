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
import '../platform/host.dart';
import 'audio_analysis.dart';
import 'chords_core.dart';
import 'ffmpeg.dart';
import 'lyrics.dart';
import 'pcm_decoder.dart';

export 'chords_core.dart'
    show
        ChordSheet,
        PlacedChord,
        transposeChord,
        chordPitchClasses,
        chordNoteNames,
        simplifyChord,
        suggestCapo,
        toChordPro,
        chordTimes;

/// Chords over a song's timed lyrics. A chord sheet comes first: the person's own ChordPro file for the song, or one
/// beside the song's file (`song.cho`, `.chordpro`, `.crd`). Without one, chords are detected automatically from the
/// song's audio — both local files and streamed songs (YouTube Music, Spotify, SoundCloud, Monochrome) — and cached.
abstract final class Chords {
  /// Whether the lyrics show chords.
  static final show = ValueNotifier(false);

  /// Live transpose offset in semitones (-6..+6) applied to displayed chords.
  static final transpose = ValueNotifier<int>(0);

  /// Easy chords: every chord shown as a plain major or minor triad.
  static final easy = ValueNotifier(false);

  /// [name] as shown: simplified when [easy] is on, then transposed.
  static String display(String name) => transposeChord(easy.value ? simplifyChord(name) : name, transpose.value);

  /// How far the song being listened to for chords has been read (0..1), or null while none is or its length is not
  /// known.
  static final progress = ValueNotifier<double?>(null);

  /// Whether a song's sound can be read here: with mpv, or on Windows with ffmpeg, which is fetched the first time
  /// (the person asked for the chords, so it may take that moment).
  static bool get canListen => MpvPcm.supported || (Host.isWindows && Ffmpeg.available);

  static int _run = 0;

  /// Stops working out chords from the sound; the song's [forTrack] gives null.
  static void cancel() => _run++;

  static Future<void>? _loading;
  static Future<void> load() => _loading ??= () async {
    final prefs = await SharedPreferences.getInstance();
    show.value = prefs.getBool('lyrics.chords') ?? false;
    show.addListener(() => prefs.setBool('lyrics.chords', show.value));
    easy.value = prefs.getBool('lyrics.chords.easy') ?? false;
    easy.addListener(() => prefs.setBool('lyrics.chords.easy', easy.value));
  }();

  static const sheetExtensions = ['cho', 'chordpro', 'crd', 'chopro', 'pro'];

  static const _maxGuesses = 24;
  static final _guesses = <String, Future<List<(double, String)>?>>{};

  /// The oldest guesses go past [_maxGuesses] (the map keeps insertion order): one per song opened added up.
  static void _trimGuesses() {
    while (_guesses.length > _maxGuesses) {
      _guesses.remove(_guesses.keys.first);
    }
  }

  /// The chords over [lyrics]' lines for [track]; null when its sound could not be read. Supports local files and streamed songs via [streamInput].
  static Future<ChordSheet?> forTrack(Track track, Lyrics lyrics, {PcmInput? streamInput}) async {
    if (!lyrics.synced) return null;
    final sheet = await _sheetOf(track);
    if (sheet != null) {
      final lines = placeSheetChords(lyrics.lines, parseChordPro(sheet));
      final placed = ChordSheet(lines, guessed: false);
      if (!placed.isEmpty) return placed;
    }
    final path = AudioAnalysis.fileOf(track);
    if (path != null && canListen) {
      final pending = _guesses[path] ??= _guessFile(path, track.duration);
      _trimGuesses();
      final guess = await pending;
      if (guess == null) {
        _guesses.remove(path);
        return null;
      }
      return ChordSheet(placeTimedChords(lyrics.lines, guess), guessed: true);
    }
    if (streamInput != null && canListen) {
      final key = 'stream:${track.id}';
      final pending = _guesses[key] ??= _guessStream(track.id, streamInput, track.duration);
      _trimGuesses();
      final guess = await pending;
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

  static Future<List<(double, String)>?> _guessFile(String path, Duration? length) async {
    final stat = File(path).statSync();
    final cache = File(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'chords',
        '${sha1.convert(utf8.encode('$path|${stat.size}|${stat.modified.millisecondsSinceEpoch}'))}.json',
      ),
    );
    return _decodeAndDetect(cache, PcmInput.file(path), length, label: path);
  }

  static Future<List<(double, String)>?> _guessStream(String trackId, PcmInput input, Duration? length) async {
    final cache = File(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'chords',
        '${sha1.convert(utf8.encode('stream|$trackId'))}.json',
      ),
    );
    return _decodeAndDetect(cache, input, length, label: trackId);
  }

  static Future<List<(double, String)>?> _decodeAndDetect(
    File cache,
    PcmInput input,
    Duration? length, {
    required String label,
  }) async {
    final run = _run;
    try {
      if (await cache.exists()) {
        return [
          for (final c in jsonDecode(await cache.readAsString()) as List) ((c[0] as num).toDouble(), c[1] as String),
        ];
      }
      final pcm = MpvPcm.supported
          ? await MpvPcm.decode(input, rate: _rate, bits: 16)
          : await FfmpegPcm.decodeInput(input, rate: _rate, bits: 16);
      final bytes = BytesBuilder(copy: false);
      final expected = (length?.inMilliseconds ?? 0) / 1000 * pcm.rate * pcm.channels * 2;
      progress.value = expected > 0 ? 0 : null;
      try {
        await for (final chunk in pcm.data) {
          if (run != _run) return null;
          bytes.add(chunk);
          if (expected > 0) progress.value = (bytes.length / expected).clamp(0.0, 1.0);
        }
      } finally {
        await pcm.cancel();
      }
      final rawBytes = bytes.takeBytes();
      if (rawBytes.isEmpty || run != _run) return null;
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
    } finally {
      progress.value = null;
    }
  }
}

/// The person's fixes to single chords of a song's sheet, kept per song like [LyricsTiming]: each is keyed by
/// `line:index` and holds the chord it replaces and the new one, both in the song's own key (before transpose).
abstract final class ChordEdits {
  static String _key(Track track) => 'chords.edits.${UserLyrics.keyOf(track)}';

  static String slot(int line, int index) => '$line:$index';

  /// A chord the editor accepts: a root, any quality, and an optional bass note.
  static final pattern = RegExp(r'^([A-G][#b]?)([^/\s]*)(?:/([A-G][#b]?))?$');

  static Future<Map<String, (String, String)>> read(Track track) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key(track));
      if (raw == null) return {};
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
          key: ((value as List)[0] as String, value[1] as String),
      };
    } catch (e) {
      debugPrint('Chord edits: could not read: $e');
      return {};
    }
  }

  static Future<void> write(Track track, Map<String, (String, String)> edits) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      edits.isEmpty
          ? await prefs.remove(_key(track))
          : await prefs.setString(
              _key(track),
              jsonEncode({
                for (final MapEntry(:key, value: (was, now)) in edits.entries) key: [was, now],
              }),
            );
    } catch (e) {
      debugPrint('Chord edits: could not save: $e');
    }
  }

  /// [sheet] with [edits] in place; an edit whose chord is no longer the one at its slot (the sheet changed) is left
  /// out.
  static ChordSheet apply(ChordSheet sheet, Map<String, (String, String)> edits) {
    if (edits.isEmpty) return sheet;
    return ChordSheet([
      for (var i = 0; i < sheet.lines.length; i++)
        [
          for (var j = 0; j < sheet.lines[i].length; j++)
            switch (edits[slot(i, j)]) {
              (final was, final now) when was == sheet.lines[i][j].$2 => (sheet.lines[i][j].$1, now),
              _ => sheet.lines[i][j],
            },
        ],
    ], guessed: sheet.guessed);
  }
}
