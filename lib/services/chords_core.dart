// Chords for the lyrics: guessed from the sound (chroma against major/minor templates, smoothed with Viterbi), or
// read from a ChordPro sheet. Pure Dart, so the guess runs in an isolate and the tests need no decoder.
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_analysis_core.dart' show AudioAnalyzer;
import 'lyrics.dart' show LyricLine;

/// A chord starting at [at] seconds.
typedef TimedChord = (double at, String name);

/// A chord over a lyric line, starting at character [at] of the line's text.
typedef PlacedChord = (int at, String name);

/// The chords over each line of a song's lyrics, and whether they were guessed from the sound (they may be wrong)
/// rather than read from a chord sheet.
class ChordSheet {
  const ChordSheet(this.lines, {required this.guessed}) : unheard = false;

  /// No chords, because the song's sound could not be read.
  const ChordSheet.unheard() : lines = const [], guessed = false, unheard = true;

  final bool unheard;

  final List<List<PlacedChord>> lines;
  final bool guessed;

  bool get isEmpty => lines.every((l) => l.isEmpty);
}

const _names = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];

const _pitchByName = <String, int>{
  'C': 0,
  'B#': 0,
  'C#': 1,
  'Db': 1,
  'D': 2,
  'D#': 3,
  'Eb': 3,
  'E': 4,
  'Fb': 4,
  'F': 5,
  'E#': 5,
  'F#': 6,
  'Gb': 6,
  'G': 7,
  'G#': 8,
  'Ab': 8,
  'A': 9,
  'A#': 10,
  'Bb': 10,
  'B': 11,
  'Cb': 11,
};

final _chordRootRe = RegExp(r'^([A-G][#b]?)(.*)$');

/// Transposes a chord symbol (including slash chords like `G/B`) by [semitones].
String transposeChord(String name, int semitones) {
  final shift = semitones % 12;
  if (shift == 0 || name == 'N' || name.isEmpty) return name;
  final slash = name.indexOf('/');
  if (slash > 0) {
    return '${transposeChord(name.substring(0, slash), shift)}/${transposeChord(name.substring(slash + 1), shift)}';
  }
  final m = _chordRootRe.firstMatch(name.trim());
  if (m == null) return name;
  final root = _pitchByName[m.group(1)!];
  if (root == null) return name;
  final next = (root + shift + 12) % 12;
  return '${_names[next]}${m.group(2)!}';
}

/// Returns the pitch classes (0=C .. 11=B) belonging to [name], for piano/guitar diagrams.
List<int> chordPitchClasses(String name) {
  final base = name.split('/').first.trim();
  final m = _chordRootRe.firstMatch(base);
  if (m == null) return const [];
  final root = _pitchByName[m.group(1)!];
  if (root == null) return const [];
  final q = m.group(2)!.toLowerCase();
  final intervals = <int>[0];
  if (q.startsWith('sus2')) {
    intervals.addAll(const [2, 7]);
  } else if (q.startsWith('sus4') || q.startsWith('sus')) {
    intervals.addAll(const [5, 7]);
  } else if (q.startsWith('dim')) {
    intervals.addAll(const [3, 6]);
  } else if (q.startsWith('aug') || q.startsWith('+')) {
    intervals.addAll(const [4, 8]);
  } else if (q.startsWith('m') && !q.startsWith('maj')) {
    intervals.addAll(const [3, 7]);
  } else {
    intervals.addAll(const [4, 7]);
  }
  if (q.contains('maj7')) {
    intervals.add(11);
  } else if (q.contains('7')) {
    intervals.add(q.startsWith('dim') ? 9 : 10);
  }
  return [for (final i in intervals) (root + i) % 12];
}

/// [name] as a plain major or minor triad, for beginners: `Cmaj7` → `C`, `Am7` → `Am`, `G7sus4` → `G`, `D/F#` → `D`,
/// `Bdim` → `Bm` (it shares the minor third), `Caug` → `C`.
String simplifyChord(String name) {
  final m = _chordRootRe.firstMatch(name.split('/').first.trim());
  if (m == null) return name;
  final q = m.group(2)!;
  final minor = q.startsWith('dim') || (q.startsWith('m') && !q.startsWith('maj')) || q.startsWith('-');
  return '${m.group(1)}${minor ? 'm' : ''}';
}

const _openShapes = {'C', 'G', 'D', 'A', 'E', 'Am', 'Em', 'Dm'};

/// The capo (0..6) that lets most of [chords]' different triads be played with open shapes; the lowest one on a tie,
/// and none unless it saves at least two hard shapes (C G Am F stays as it is, not capo 5).
int suggestCapo(Iterable<String> chords) {
  final triads = {
    for (final c in chords)
      if (c != 'N') simplifyChord(c),
  };
  int hard(int capo) => triads.where((c) => !_openShapes.contains(transposeChord(c, -capo))).length;
  var best = 0;
  for (var capo = 1; capo <= 6; capo++) {
    if (hard(capo) < hard(best)) best = capo;
  }
  return hard(0) - hard(best) >= 2 ? best : 0;
}

/// [lines] with their [chords] written in as a ChordPro sheet (`[C]hello [G]world`), one lyric line per row, so
/// [placeSheetChords] reads it back over the same lines.
String toChordPro(List<LyricLine> lines, List<List<PlacedChord>> chords) {
  final out = StringBuffer();
  for (var i = 0; i < lines.length; i++) {
    final text = lines[i].text;
    if (text.trim().isEmpty) continue;
    final row = StringBuffer();
    var last = 0;
    for (final (at, name) in [...?chords.elementAtOrNull(i)]..sort((a, b) => a.$1.compareTo(b.$1))) {
      final cut = at.clamp(last, text.length);
      row
        ..write(text.substring(last, cut))
        ..write('[$name]');
      last = cut;
    }
    row.write(text.substring(last));
    out.writeln(row);
  }
  return out.toString();
}

/// Human-readable note names for [name] (e.g. `['A', 'C', 'E']`).
List<String> chordNoteNames(String name) => [for (final pc in chordPitchClasses(name)) _names[pc]];

/// Guesses the chords of a song from its mono samples at [rate]: 24 major and minor triads, or none ("N") where it
/// is quiet. Changes cost a little, so a chord holds unless the next one is clearly there.
// shortcut: triads only (no 7ths, sus, slash chords), roughly 60-70% right on pop; a trained model is the upgrade.
List<TimedChord> detectChords(Float32List mono, int rate) {
  const n = 4096, hop = 2048;
  if (mono.length < n) return const [];
  final window = Float64List.fromList([for (var i = 0; i < n; i++) 0.5 - 0.5 * math.cos(2 * math.pi * i / (n - 1))]);
  // Each bin's pitch class, for bins between A1 and A6 (below is mud, above is mostly overtones and cymbals).
  final pitch = Int8List(n ~/ 2)..fillRange(0, n ~/ 2, -1);
  for (var k = 1; k < n ~/ 2; k++) {
    final f = k * rate / n;
    if (f < 55 || f > 1760) continue;
    pitch[k] = ((69 + 12 * math.log(f / 440) / math.ln2).round() % 12 + 12) % 12;
  }
  final templates = [
    for (var q = 0; q < 2; q++)
      for (var r = 0; r < 12; r++) [r, (r + (q == 0 ? 4 : 3)) % 12, (r + 7) % 12],
  ];
  final re = Float64List(n), im = Float64List(n);
  final scores = <Float64List>[];
  final energies = <double>[];
  for (var start = 0; start + n <= mono.length; start += hop) {
    for (var i = 0; i < n; i++) {
      re[i] = mono[start + i] * window[i];
      im[i] = 0;
    }
    AudioAnalyzer.fft(re, im);
    final chroma = Float64List(12);
    for (var k = 1; k < n ~/ 2; k++) {
      if (pitch[k] >= 0) chroma[pitch[k]] += math.sqrt(re[k] * re[k] + im[k] * im[k]);
    }
    var norm = 0.0;
    for (final c in chroma) {
      norm += c * c;
    }
    norm = math.sqrt(norm);
    energies.add(norm);
    // Cosine of the chroma with each triad (three equal notes: their own norm is sqrt 3).
    final s = Float64List(25);
    for (var t = 0; t < 24; t++) {
      final tp = templates[t];
      s[t] = norm == 0 ? 0 : (chroma[tp[0]] + chroma[tp[1]] + chroma[tp[2]]) / (norm * math.sqrt(3));
    }
    scores.add(s);
  }
  // Quiet frames (under a tenth of the song's typical level) are "no chord".
  final sorted = [...energies]..sort();
  final quiet = sorted[sorted.length ~/ 2] * 0.1;
  for (var f = 0; f < scores.length; f++) {
    scores[f][24] = energies[f] <= quiet ? 1 : 0.4;
  }
  // Viterbi: best total score, less [change] for each change of chord.
  const change = 0.6;
  final frames = scores.length;
  final back = List.generate(frames, (_) => Uint8List(25));
  var total = Float64List.fromList(scores[0]);
  for (var f = 1; f < frames; f++) {
    var best = 0;
    for (var s = 1; s < 25; s++) {
      if (total[s] > total[best]) best = s;
    }
    final next = Float64List(25);
    for (var s = 0; s < 25; s++) {
      final stay = total[s], move = total[best] - change;
      back[f][s] = stay >= move ? s : best;
      next[s] = math.max(stay, move) + scores[f][s];
    }
    total = next;
  }
  var state = 0;
  for (var s = 1; s < 25; s++) {
    if (total[s] > total[state]) state = s;
  }
  final path = Uint8List(frames);
  for (var f = frames - 1; f >= 0; f--) {
    path[f] = state;
    state = back[f][state];
  }
  final out = <TimedChord>[];
  for (var f = 0; f < frames; f++) {
    if (f > 0 && path[f] == path[f - 1]) continue;
    final s = path[f];
    // A frame's sound is centred half a window in.
    final at = (f * hop + n / 2) / rate;
    out.add((f == 0 ? 0 : at, s == 24 ? 'N' : '${_names[s % 12]}${s >= 12 ? 'm' : ''}'));
  }
  return out;
}

/// Places [chords] over the timed [lines]: each chord over the word being sung as it starts (the line's word timings,
/// or its place through the line's time when there are none). A line starts with the chord already playing.
List<List<PlacedChord>> placeTimedChords(List<LyricLine> lines, List<TimedChord> chords) {
  final out = <List<PlacedChord>>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final start = line.time.inMicroseconds / 1e6;
    final end =
        (line.end ?? (i + 1 < lines.length ? lines[i + 1].time : line.time + const Duration(seconds: 5)))
            .inMicroseconds /
        1e6;
    final placed = <PlacedChord>[];
    void add(int at, String name) {
      if (name == 'N' || line.text.trim().isEmpty) return;
      if (placed.isNotEmpty && placed.last.$2 == name) return;
      if (placed.isNotEmpty && placed.last.$1 == at) placed.removeLast();
      placed.add((at, name));
    }

    // The chord playing as the line starts.
    final playing = chords.lastWhere((c) => c.$1 <= start, orElse: () => (0, 'N'));
    add(0, playing.$2);
    for (final (t, name) in chords) {
      if (t <= start || t >= end) continue;
      add(_charAt(line, t, start, end), name);
    }
    out.add(placed);
  }
  return out;
}

/// When each of [chords] over [line] comes in: the start of the word it sits over (the line's word timings), or its
/// place through the line's time when there are none. The inverse of [placeTimedChords].
List<Duration> chordTimes(LyricLine line, Duration? nextLineTime, List<PlacedChord> chords) {
  final text = line.text;
  final end = line.end ?? nextLineTime ?? line.time + const Duration(seconds: 5);
  final starts = <(int, Duration)>[];
  var from = 0;
  for (final w in line.words) {
    final found = text.indexOf(w.text.trim(), from);
    if (found < 0) continue;
    from = found + w.text.trim().length;
    starts.add((found, w.start));
  }
  return [
    for (final (at, _) in chords)
      if (starts.isNotEmpty)
        starts.lastWhere((s) => s.$1 <= at, orElse: () => (0, line.time)).$2
      else
        line.time + (end - line.time) * (text.isEmpty ? 0 : at / text.length),
  ];
}

/// Where in [line]'s text the song is at [t] seconds: the start of that word.
int _charAt(LyricLine line, double t, double start, double end) {
  final text = line.text;
  if (line.words.isNotEmpty) {
    var at = 0, from = 0;
    for (final w in line.words) {
      final found = text.indexOf(w.text.trim(), from);
      if (found < 0) continue;
      from = found + w.text.trim().length;
      if (w.start.inMicroseconds / 1e6 <= t) at = found;
    }
    return at;
  }
  var at = ((t - start) / (end - start) * text.length).floor().clamp(0, text.length);
  if (at < text.length && text[at] == ' ') return at + 1; // between words: the next one
  while (at > 0 && text[at - 1] != ' ') {
    at--;
  }
  return at;
}

/// A ChordPro sheet's lines: each line's words and the chords over them. Directives (`{title: …}`) and comments are
/// left out, and so are lines of chords alone.
List<(String, List<PlacedChord>)> parseChordPro(String text) {
  final out = <(String, List<PlacedChord>)>[];
  final chord = RegExp(r'\[([^\]]*)\]');
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trimRight();
    if (line.trimLeft().startsWith('{') || line.trimLeft().startsWith('#')) continue;
    final words = StringBuffer();
    final chords = <PlacedChord>[];
    var last = 0;
    for (final m in chord.allMatches(line)) {
      words.write(line.substring(last, m.start));
      final name = m[1]!.trim();
      if (name.isNotEmpty) chords.add((words.length, name));
      last = m.end;
    }
    words.write(line.substring(last));
    final plain = words.toString().trim();
    if (plain.isEmpty) continue;
    // The leading spaces trimmed off moved every chord left.
    final cut = words.length - words.toString().trimLeft().length;
    out.add((plain, [for (final (at, name) in chords) ((at - cut).clamp(0, plain.length), name)]));
  }
  return out;
}

/// The sheet's chords over the lyric [lines]: each line takes the chords of the next sheet line with the same words
/// (letters and digits only, any case), looking from the start again when none is left (a chorus written once).
List<List<PlacedChord>> placeSheetChords(List<LyricLine> lines, List<(String, List<PlacedChord>)> sheet) {
  String key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  final keys = [for (final (words, _) in sheet) key(words)];
  var from = 0;
  return [
    for (final line in lines)
      () {
        final k = key(line.text);
        if (k.isEmpty) return <PlacedChord>[];
        var found = keys.indexOf(k, from);
        if (found < 0) found = keys.indexOf(k);
        if (found < 0) return <PlacedChord>[];
        from = found + 1;
        return [for (final (at, name) in sheet[found].$2) (at.clamp(0, line.text.length), name)];
      }(),
  ];
}
