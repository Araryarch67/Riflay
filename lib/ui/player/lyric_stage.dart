import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/chords.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyric_code.dart' show wholeWords;
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/player_controller.dart';
import '../../services/romanized_words.dart';
import '../../services/ui_beat.dart';
import '../pages/lyrics_page.dart' show LyricsToggleButton, LyricsView, chordsEdited, estimateLineWords;
import 'kinetic_lyrics_mode.dart' show mergeSyllableRows;

/// From 0 to 1 and from rest to rest: neither its speed nor its pull ever jumps.
double _ease(double t) {
  t = t.clamp(0.0, 1.0);
  return t * t * t * (t * (6 * t - 15) + 10);
}

/// Further than this from the player's position the song was seeked, not drifted from.
const _seekMs = 300;

/// The moment to show [passed] ms after [shown], the player being at about [heard]: that comes unevenly, so it only
/// pulls gently, and time runs as even as the frames do.
@visibleForTesting
double stageClock(double shown, double passed, double heard) {
  final on = shown + passed, off = heard - on;
  return off.abs() > _seekMs ? heard : on + off * (1 - math.exp(-passed / 400));
}

/// Where the camera looks: the middle of the view, in the stage's own pixels, and how near ([zoom] is a logarithm).
typedef StageView = ({double x, double y, double zoom});

/// From [atMs] on the camera means to look at [view]; it gets there over [overMs], around that moment.
typedef StageCue = ({int atMs, int overMs, StageView view});

/// The camera [ms] into the song. Every cue moves it by its own eased step and steps that overlap add up, so it glides
/// through cues however close they are, and a seek finds it where playing on would have.
@visibleForTesting
StageView stageCamera(List<StageCue> cues, double ms) {
  var (:x, :y, :zoom) = cues.first.view;
  for (var i = 1; i < cues.length; i++) {
    final cue = cues[i], from = cues[i - 1].view;
    final t = _ease((ms - cue.atMs) / cue.overMs + 0.5);
    if (t == 0) continue;
    x += (cue.view.x - from.x) * t;
    y += (cue.view.y - from.y) * t;
    zoom += (cue.view.zoom - from.zoom) * t;
  }
  return (x: x, y: y, zoom: zoom);
}

/// Which words go on which row, and how large each row is set: rows as wide as each other, like a poster, so few words
/// stand large and many small. [widths] are the words' at a type size of 1. The word at [hero] has a row of its own.
@visibleForTesting
List<({int from, int to, double font})> stageRows(
  List<double> widths,
  Size room, {
  required double gap,
  required double leading,
  int? hero,
}) {
  final longest = widths.fold(0.0, math.max);
  final all = widths.fold(0.0, (a, b) => a + b + gap);
  var best = <({int from, int to, double font})>[];
  var bestScore = -1.0;
  for (var step = 0; step <= 24; step++) {
    final limit = longest + (all - longest) * step / 24 + 0.001;
    final rows = <({int from, int to, double width})>[];
    var from = 0;
    var width = widths[0];
    for (var i = 1; i < widths.length; i++) {
      if (i == hero || i - 1 == hero || width + gap + widths[i] > limit) {
        rows.add((from: from, to: i, width: width));
        from = i;
        width = widths[i];
      } else {
        width += gap + widths[i];
      }
    }
    rows.add((from: from, to: widths.length, width: width));
    final smallest = room.width / rows.map((r) => r.width).reduce(math.max);
    final fonts = [for (final r in rows) math.min(room.width / r.width, smallest * 2.4)];
    final fit = math.min(1.0, room.height / (fonts.reduce((a, b) => a + b) * leading));
    final cap = room.height * 0.46;
    final set = [for (final f in fonts) math.min(f * fit, cap)];
    final score = set.reduce(math.min) * 0.65 + set.reduce((a, b) => a + b) / set.length * 0.35;
    if (score > bestScore) {
      bestScore = score;
      best = [for (final (i, r) in rows.indexed) (from: r.from, to: r.to, font: set[i])];
    }
  }
  return best;
}

/// [line]'s timed pieces with the spaces it is written with: some sources leave them out of the pieces.
@visibleForTesting
List<LyricWord> spacedAsWritten(LyricLine line) {
  final own = line.words.where((w) => w.text.trim().isNotEmpty).toList();
  final out = <LyricWord>[];
  var rest = line.text.trimLeft();
  for (final w in own) {
    final text = w.text.trim();
    if (!rest.startsWith(text)) return own;
    final after = rest.substring(text.length);
    rest = after.trimLeft();
    out.add(LyricWord(w.start, w.end, rest.length < after.length ? '$text ' : text));
  }
  return out;
}

/// [track]'s lyrics for a view that moves with each word: every line's words with their times (estimated where the song
/// has none) and how each is said. Kept up to date with the song and Settings › Pronunciation.
mixin SungLyrics<T extends StatefulWidget> on State<T> {
  static final _cjk = RegExp(r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]', unicode: true);

  Track get track;

  /// Null until they are found.
  Lyrics? lyrics;
  List<List<LyricWord>> words = const [];

  /// How each line is said, for scripts that aren't Latin; empty until it is known.
  List<LineExtras> _extras = const [];
  String? _for;

  /// The chords over the lines, while Chords is on and once they are found.
  ChordSheet? _chords;
  bool chordsLoading = false;
  int _chordsAsked = 0;

  /// Whether the view draws them: a song isn't listened to for one that doesn't.
  bool get showsChords => false;

  Future<void> _loadChords() async {
    final asked = ++_chordsAsked;
    final found = lyrics;
    final had = _chords != null;
    _chords = null;
    chordsLoading = showsChords && Chords.show.value && found != null && found.synced;
    if (had) _changed();
    if (!chordsLoading) {
      if (mounted) setState(() {});
      return;
    }
    ChordSheet? sheet;
    try {
      sheet = await Chords.forTrack(track, found!, streamInput: PlayerScope.read(context).pcmInputFor(track));
    } catch (e) {
      debugPrint('Chords: $e');
    }
    if (!mounted || asked != _chordsAsked) return;
    chordsLoading = false;
    _chords = sheet;
    _changed();
    if (sheet == null || sheet.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(sheet == null ? tr.chordsUnheard : tr.chordsNotFound)));
    }
  }

  void _chordsShown() {
    if (_chords != null) _changed();
  }

  /// The chord that comes in on each of [line]'s words, as shown; '' where none does.
  List<String> chordsOver(int i, List<LyricWord> line) {
    final sheet = _chords;
    if (sheet == null || i >= sheet.lines.length || sheet.lines[i].isEmpty || line.isEmpty) return const [];
    final lines = lyrics!.lines, placed = sheet.lines[i];
    final times = chordTimes(lines[i], i + 1 < lines.length ? lines[i + 1].time : null, placed);
    final out = List.filled(line.length, '');
    for (final (j, (_, name)) in placed.indexed) {
      final at = math.max(0, line.lastIndexWhere((w) => w.start <= times[j]));
      out[at] = '${out[at]} ${Chords.display(name)}'.trim();
    }
    return out;
  }

  /// Other lyrics, or another pronunciation: whatever was made from them is out of date.
  void lyricsChanged();

  void _changed() {
    if (mounted) setState(lyricsChanged);
  }

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_changed);
    Chords.show.addListener(_loadChords);
    chordsEdited.addListener(_loadChords);
    Chords.transpose.addListener(_chordsShown);
    Chords.easy.addListener(_chordsShown);
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    loadLyrics();
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_changed);
    Chords.show.removeListener(_loadChords);
    chordsEdited.removeListener(_loadChords);
    Chords.transpose.removeListener(_chordsShown);
    Chords.easy.removeListener(_chordsShown);
    super.dispose();
  }

  void loadLyrics() {
    final track = this.track;
    if (track.id == _for) return;
    _for = track.id;
    _use(LyricsService.loaded(track));
    LyricsService.forPlayback(track, null).then((l) {
      if (mounted && _for == track.id && !identical(l, lyrics)) setState(() => _use(l));
    }, onError: (_) {}); // The Lyrics view under it says why there are none.
  }

  void _use(Lyrics? found) {
    lyrics = found;
    final lines = found?.lines ?? const <LyricLine>[];
    words = [for (final (i, line) in lines.indexed) _wordsOf(line, i + 1 < lines.length ? lines[i + 1].time : null)];
    _loadExtras(found);
    _chords = null;
    lyricsChanged();
    if (Chords.show.value) scheduleMicrotask(() => mounted ? _loadChords() : null);
  }

  void _loadExtras(Lyrics? found) {
    _extras = const [];
    final lines = [for (final l in found?.lines ?? const <LyricLine>[]) l.text];
    if (!lines.any(LyricsTranslation.hasNonLatin)) return;
    LyricsTranslation.of(lines).then((extras) {
      if (!mounted || !identical(found, lyrics)) return;
      _extras = extras;
      _changed();
    }, onError: (_) {}); // The words show without it.
  }

  /// How line [i] is said; null when that isn't known, needed or wanted.
  String? spoken(int i) => LyricsTranslation.romanize.value && i < _extras.length ? _extras[i].romanized : null;

  /// Languages without spaces keep the source's own pieces; the rest have their syllables put together into words.
  static List<LyricWord> _wordsOf(LyricLine line, Duration? next) {
    if (line.words.isEmpty) return estimateLineWords(line, next);
    if (_cjk.hasMatch(line.text)) return spacedAsWritten(line);
    return [for (final row in mergeSyllableRows(line.words)) ...row];
  }
}

/// The Lyrics only mode: each line is a poster set word by word as it is sung, its letters rising from behind their
/// row, with a word that is held long on a row of its own; a camera glides from one to the next. Over liquid in the
/// cover's colours (LiquidBackground, behind the expanded player). Untimed lyrics can't move with the song and show as the
/// Lyrics view does.
class LyricStage extends StatefulWidget {
  const LyricStage({super.key, required this.track, this.accent = Colors.white});

  final Track track;

  /// The word being sung is lit in it.
  final Color accent;

  @override
  State<LyricStage> createState() => _LyricStageState();
}

class _LyricStageState extends State<LyricStage> with SungLyrics {
  @override
  bool get showsChords => true;

  /// The words land on the beat: what is heard left the player a moment ago.
  static const _lead = 120;

  /// The moment shown.
  final _pos = ValueNotifier(0.0);
  PlayerController? _player;
  StreamSubscription<Duration>? _ticks;
  VoidCallback? _unlistenFrames;
  bool _visible = true;
  int _anchorMs = 0;
  final _sinceAnchor = Stopwatch()..start();
  final _laidOut = <int, _Poster>{};

  /// Where each line's poster is, in views from the first: across, then down.
  List<Offset> _places = const [];
  Size _size = Size.zero;
  int _index = -1;
  Timer? _settled;

  @override
  Track get track => widget.track;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    final c = PlayerScope.read(context);
    if (!identical(c, _player)) {
      _player?.removeListener(_sync);
      _ticks?.cancel();
      _player = c..addListener(_sync);
      _ticks = c.lyricsPosition().listen(_at);
    }
    loadLyrics();
    _sync();
  }

  @override
  void didUpdateWidget(LyricStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // It changes over many frames with the song: the words are set again once, when it is there.
    if (oldWidget.accent == widget.accent) return;
    _settled?.cancel();
    _settled = Timer(const Duration(milliseconds: 200), () => setState(_clear));
  }

  @override
  void lyricsChanged() {
    _clear();
    _index = -1;
    var at = Offset.zero;
    var turn = 0;
    _places = [
      for (final line in words)
        if (line.isEmpty)
          at
        else
          at += const [Offset(0, 0.7), Offset(0.76, 0), Offset(0, 0.7), Offset(-0.76, 0)][turn++ % 4],
    ];
    _at(_player!.position);
  }

  void _clear() {
    for (final poster in _laidOut.values) {
      poster.dispose();
    }
    _laidOut.clear();
  }

  void _at(Duration position) {
    _anchorMs = position.inMilliseconds + _lead;
    _sinceAnchor.reset();
    if (_unlistenFrames == null || (_anchorMs - _pos.value).abs() > _seekMs) _move(_anchorMs.toDouble());
    _sync();
  }

  /// Moves on by the screen's own clock, so every frame is as far from the last as it is shown after it. The player's
  /// position, which comes unevenly, only pulls at it.
  void _onFrame(Duration elapsed) {
    final ms = stageClock(
      _pos.value,
      elapsed.inMicroseconds / 1000,
      _anchorMs + _sinceAnchor.elapsedMicroseconds / 1000,
    );
    _move(ms);
    _sync();
  }

  void _move(double ms) {
    final i = lyrics?.lineAt(Duration(microseconds: (ms * 1000).round())) ?? -1;
    if (i != _index) setState(() => _index = i);
    _pos.value = ms;
  }

  /// Whether anything on the stage moves about [ms]: not in an intro, a break or an outro.
  bool _moving(double ms) {
    for (var i = math.max(0, _index - 1); i <= _index + 1 && i < words.length; i++) {
      if (words[i].isEmpty) {
        if (i <= _index && ms - lyrics!.lines[i].time.inMilliseconds < _Poster.leaveMs) return true;
        continue;
      }
      final last = words[i].last;
      final over = math.max(last.end.inMilliseconds, last.start.inMilliseconds + _Poster.riseMs) + 700;
      if (ms > words[i].first.start.inMilliseconds - 800 && ms < over) return true;
    }
    return false;
  }

  void _sync() {
    final runs =
        _visible &&
        (_player?.showsPlaying ?? false) &&
        words.isNotEmpty &&
        LayoutPrefs.moves &&
        _moving(_anchorMs.toDouble());
    if (runs) {
      _unlistenFrames ??= UiBeat.listenFrames(_onFrame);
    } else {
      _unlistenFrames?.call();
      _unlistenFrames = null;
    }
  }

  @override
  void dispose() {
    _settled?.cancel();
    _unlistenFrames?.call();
    _ticks?.cancel();
    _player?.removeListener(_sync);
    _clear();
    _pos.dispose();
    super.dispose();
  }

  _Poster? _poster(int i, TextStyle style, Color lit, TextDirection direction) =>
      i < 0 || i >= words.length || words[i].isEmpty
      ? null
      : _laidOut.putIfAbsent(i, () {
          final line = wholeWords(words[i]);
          final said = spoken(i);
          return _Poster(
            line,
            said == null ? const [] : romanizedWords([for (final w in line) w.text], said),
            chordsOver(i, line),
            _size,
            Offset(_places[i].dx * _size.width, _places[i].dy * _size.height),
            style,
            lit,
            direction,
            i + 1 < words.length ? lyrics!.lines[i + 1].time.inMilliseconds : null,
          );
        });

  @override
  Widget build(BuildContext context) {
    final lyrics = this.lyrics;
    if (lyrics == null || !lyrics.synced) return LyricsView(track: widget.track);
    final style = Theme.of(context).textTheme.displayLarge!.copyWith(color: Colors.white, fontWeight: FontWeight.w700);
    final hue = HSLColor.fromColor(widget.accent);
    // Light enough to read over any picture, whatever the cover.
    final lit = hue.withLightness(math.max(hue.lightness, 0.76)).toColor();
    final direction = Directionality.of(context);
    final stage = Semantics(
      label: _index < 0 ? widget.track.title : lyrics.lines[_index].text,
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.biggest != _size) {
            _clear();
            _size = box.biggest;
          }
          if (_size.isEmpty) return const SizedBox.expand();
          _laidOut.removeWhere((i, poster) {
            final old = i < _index - 3 || i > _index + 1;
            if (old) poster.dispose();
            return old;
          });
          // The camera may still be on its way from lines before the last, and sets off before the next begins.
          final near = [for (var i = _index - 3; i <= _index + 1; i++) ?_poster(i, style, lit, direction)];
          return RepaintBoundary(
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _StagePainter(
                  pos: _pos,
                  posters: near,
                  cues: [for (final p in near) ...p.cues],
                  moves: LayoutPrefs.effectiveMotion == Motion.full,
                ),
              ),
            ),
          );
        },
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        stage,
        Positioned(
          top: 4,
          right: 20,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chordsLoading) ...[
                Text(tr.chordsAnalyzing, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(width: 8),
              ],
              ValueListenableBuilder(
                valueListenable: Chords.show,
                builder: (context, on, _) => LyricsToggleButton(
                  on: on,
                  icon: Icons.music_note_rounded,
                  tooltip: tr.chords,
                  onPressed: () => Chords.show.value = !on,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One line's words set as a poster around [centre].
class _Poster {
  _Poster(
    List<LyricWord> source,
    List<String> said,
    List<String> chords,
    Size size,
    this.centre,
    TextStyle style,
    Color lit,
    TextDirection direction,
    this.leavesMs,
  ) {
    final texts = [
      for (final (i, w) in source.indexed)
        if (w.text.trim() case final text when text.isNotEmpty)
          (w, text, i < said.length ? said[i] : '', i < chords.length ? chords[i] : ''),
    ];
    TextStyle set(double font) => style.copyWith(
      fontSize: font,
      height: 1.18,
      letterSpacing: -font * 0.025,
      // Letters are drawn one by one: two mustn't become one shape.
      fontFeatures: const [ui.FontFeature.disable('liga'), ui.FontFeature.disable('clig')],
    );
    double measure(String text, double font) {
      final p = _layout(text, set(font), direction);
      final width = p.width;
      p.dispose();
      return width;
    }

    // The chords stand over their words, in room of their own.
    final over = chords.isEmpty ? 0.0 : 0.3;
    final leading = (said.isEmpty ? 0.98 : 1.36) + over;
    final rows = stageRows(
      [
        for (final (_, text, how, chord) in texts)
          [
                measure(text, 100),
                if (how.isNotEmpty) measure(how, 32),
                if (chord.isNotEmpty) measure(chord, 30),
              ].reduce(math.max) /
              100,
      ],
      Size(size.width * 0.66, size.height * 0.62),
      gap: _gap,
      leading: leading,
      hero: _hero([for (final (w, _, _, _) in texts) (w.end - w.start).inMilliseconds]),
    );
    var y = 0.0;
    final edges = <double>[];
    for (final row in rows) {
      var x = 0.0;
      for (final (w, text, how, chord) in texts.sublist(row.from, row.to)) {
        final word = _Word(
          w.start.inMilliseconds,
          w.end.inMilliseconds,
          text,
          how,
          chord,
          set(row.font),
          lit,
          direction,
        );
        word.centre = Offset(x + word.size.width / 2, y + row.font * (leading + over) / 2);
        x += word.size.width + row.font * _gap;
        words.add(word);
      }
      edges.add(x - row.font * _gap);
      y += row.font * leading;
    }
    final block = Size(edges.reduce(math.max), y);
    for (final w in words) {
      final x = direction == TextDirection.rtl ? block.width - w.centre.dx : w.centre.dx;
      w.centre = centre + Offset(x - block.width / 2, w.centre.dy - block.height / 2);
    }
    // Near at the first word, leaning after each one, and back until the whole poster is there.
    for (final (i, w) in words.indexed) {
      final done = words.length == 1 ? 1.0 : i / (words.length - 1);
      final from = i == 0 ? w.startMs - 170 : w.startMs;
      cues.add((
        atMs: from,
        overMs: i == 0 ? 1000 : 850,
        view: (
          x: centre.dx + (w.centre.dx - centre.dx) * 0.12 * (1 - done),
          y: centre.dy + (w.centre.dy - centre.dy) * 0.4 * (1 - done),
          zoom: math.log(1.16) * (1 - done),
        ),
      ));
    }
  }

  /// Between words, in type sizes.
  static const _gap = 0.25;

  /// How long a letter takes to rise, and a line to leave once the next one starts.
  static const riseMs = 520, leaveMs = 620;

  final Offset centre;

  /// When the next line starts.
  final int? leavesMs;
  final words = <_Word>[];
  final cues = <StageCue>[];

  /// The word held clearly longer than the others, if there is one.
  static int? _hero(List<int> held) {
    if (held.length < 3) return null;
    final sorted = [...held]..sort();
    return sorted.last >= 700 && sorted.last >= sorted[sorted.length - 2] * 1.4 ? held.indexOf(sorted.last) : null;
  }

  static TextPainter _layout(String text, TextStyle style, TextDirection direction) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    maxLines: 1,
  )..layout();

  void dispose() {
    for (final w in words) {
      w.dispose();
    }
  }
}

class _Word {
  _Word(
    this.startMs,
    this.endMs,
    String text,
    String how,
    String chord,
    TextStyle style,
    Color lit,
    TextDirection direction,
  ) : plain = _Poster._layout(text, style, direction),
      sung = _Poster._layout(text, style.copyWith(color: lit), direction),
      chord = chord.isEmpty
          ? null
          : _Poster._layout(
              chord,
              style.copyWith(fontSize: math.max(12, style.fontSize! * 0.26), letterSpacing: 0, color: lit),
              TextDirection.ltr,
            ),
      said = how.isEmpty
          ? null
          : _Poster._layout(
              how,
              style.copyWith(
                fontSize: math.max(12, style.fontSize! * 0.32),
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: Colors.white.withValues(alpha: 0.85),
              ),
              TextDirection.ltr,
            ) {
    if (_joined.hasMatch(text)) return;
    var at = 0;
    for (final letter in text.characters) {
      final boxes = plain.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + letter.length));
      at += letter.length;
      if (boxes.isEmpty) continue;
      letters.add((_Poster._layout(letter, style.copyWith(color: lit), direction), boxes.first.left));
    }
  }

  /// Scripts whose letters join or stack, or run from the right: those rise as a whole word.
  static final _joined = RegExp('[\u0590-\u109F\u1780-\u17FF\u200D\uFB1D-\uFEFC]');

  final int startMs, endMs;

  /// The word, and as it is while it is sung.
  final TextPainter plain, sung;

  /// Its pronunciation, right under it.
  final TextPainter? said;

  /// The chord that comes in on it, over it.
  final TextPainter? chord;

  /// Where its foot is, from the word's top.
  double get chordFoot => plain.height * 0.12;

  /// Its letters, and where each is from the left; empty when it moves as one.
  final letters = <(TextPainter, double)>[];

  late final Size size = Size(
    math.max(math.max(plain.width, said?.width ?? 0), chord?.width ?? 0),
    plain.height * (said == null ? 1 : 0.9) + (said?.height ?? 0),
  );
  Offset centre = Offset.zero;

  /// Between two letters: a word is there by the time it is half sung.
  late final double stagger = math.min(38, (endMs - startMs).clamp(120, 900) * 0.5 / math.max(1, letters.length));

  /// When its last letter is up.
  late final double upMs = startMs - 60 + stagger * math.max(0, letters.length - 1) + _Poster.riseMs;

  void dispose() {
    plain.dispose();
    sung.dispose();
    said?.dispose();
    chord?.dispose();
    for (final (letter, _) in letters) {
      letter.dispose();
    }
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter({required this.pos, required this.posters, required this.cues, required this.moves})
    : super(repaint: pos);

  final ValueNotifier<double> pos;
  final List<_Poster> posters;
  final List<StageCue> cues;

  /// Reduced and Off only fade, and the camera cuts.
  final bool moves;

  static const _rise = Cubic(0.16, 1, 0.3, 1), _leave = Cubic(0.6, 0, 0.84, 0.3);

  @override
  void paint(Canvas canvas, Size size) {
    if (posters.isEmpty) return;
    final ms = pos.value;
    canvas.translate(size.width / 2, size.height / 2);
    if (moves) {
      final view = stageCamera(cues, ms);
      canvas
        // Too little to see, but text that is exactly level is drawn on whole pixels, and would creep in steps.
        ..rotate(0.0004)
        ..scale(math.exp(view.zoom))
        ..translate(-view.x, -view.y);
    }
    for (final poster in posters) {
      final leaves = poster.leavesMs;
      if (leaves != null && ms - leaves > _Poster.leaveMs) continue;
      if (!moves) {
        canvas
          ..save()
          ..translate(-poster.centre.dx, -poster.centre.dy);
      }
      for (final (i, w) in poster.words.indexed) {
        if (ms < w.startMs - 60) break;
        final gone = leaves == null ? 0.0 : ms - leaves - 220 * i / poster.words.length;
        moves ? _word(canvas, w, ms, gone) : _faded(canvas, w, ms, gone);
      }
      if (!moves) canvas.restore();
    }
  }

  void _word(Canvas canvas, _Word w, double ms, double gone) {
    final out = _leave.transform((gone / (_Poster.leaveMs - 220)).clamp(0.0, 1.0));
    if (out == 1) return;
    final size = w.size, font = w.plain.height;
    canvas
      ..save()
      ..translate(w.centre.dx, w.centre.dy);
    // A word that is held swells for as long as it is.
    final held = w.endMs - w.startMs;
    if (held > 500) {
      final swell = _ease((ms - w.startMs) / held) - _ease((ms - w.endMs) / 600);
      canvas.scale(1 + 0.07 * swell * math.min(1, (held - 500) / 900));
    }
    canvas.translate(-size.width / 2, -size.height / 2);
    if (w.chord case final chord?) {
      final shown = ((ms - w.startMs + 60) / 200).clamp(0.0, 1.0) * (1 - out);
      _chord(canvas, chord, Offset((size.width - w.plain.width) / 2, w.chordFoot - chord.height), shown);
    }
    // Its row: letters come from behind its foot and leave behind its head.
    canvas.clipRect((Offset.zero & size).inflate(font * 0.02));
    final left = (size.width - w.plain.width) / 2, away = -out * size.height * 1.05;
    if (ms < w.upMs) {
      for (final (i, (letter, x)) in w.letters.indexed) {
        final up = _rise.transform(((ms - w.startMs + 60 - i * w.stagger) / _Poster.riseMs).clamp(0.0, 1.0));
        if (up > 0) letter.paint(canvas, Offset(left + x, away + (1 - up) * font * 1.05));
      }
      if (w.letters.isEmpty) {
        final up = _rise.transform(((ms - w.startMs + 60) / _Poster.riseMs).clamp(0.0, 1.0));
        w.sung.paint(canvas, Offset(left, away + (1 - up) * font * 1.05));
      }
    } else {
      // Sung: its light is wiped off along the word.
      final wiped = _ease((ms - math.max(w.endMs.toDouble(), w.upMs)) / 520) * size.width;
      if (wiped < size.width) {
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(wiped, 0, size.width, size.height));
        w.sung.paint(canvas, Offset(left, away));
        canvas.restore();
      }
      if (wiped > 0) {
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(-font, 0, wiped >= size.width ? size.width + font : wiped, size.height));
        w.plain.paint(canvas, Offset(left, away));
        canvas.restore();
      }
    }
    if (w.said case final said?) {
      final up = _rise.transform(((ms - w.startMs - 60) / _Poster.riseMs).clamp(0.0, 1.0));
      said.paint(canvas, Offset((size.width - said.width) / 2, size.height - said.height * up + away));
    }
    canvas.restore();
  }

  void _chord(Canvas canvas, TextPainter chord, Offset at, double shown) {
    if (shown <= 0) return;
    if (shown < 1) {
      canvas.saveLayer((at & chord.size).inflate(2), Paint()..color = Colors.white.withValues(alpha: shown));
    }
    chord.paint(canvas, at);
    if (shown < 1) canvas.restore();
  }

  void _faded(Canvas canvas, _Word w, double ms, double gone) {
    final opacity = ((ms - w.startMs + 60) / 200).clamp(0.0, 1.0) * (1 - (gone / 200).clamp(0.0, 1.0));
    if (opacity <= 0) return;
    final area = Rect.fromCenter(center: w.centre, width: w.size.width, height: w.size.height);
    if (w.chord case final chord?) {
      _chord(canvas, chord, Offset(w.centre.dx - w.plain.width / 2, area.top + w.chordFoot - chord.height), opacity);
    }
    if (opacity < 1) canvas.saveLayer(area.inflate(8), Paint()..color = Colors.white.withValues(alpha: opacity));
    (ms < w.endMs ? w.sung : w.plain).paint(canvas, Offset(w.centre.dx - w.plain.width / 2, area.top));
    if (w.said case final said?) said.paint(canvas, Offset(w.centre.dx - said.width / 2, area.bottom - said.height));
    if (opacity < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.moves != moves || !identical(old.posters, posters);
}
