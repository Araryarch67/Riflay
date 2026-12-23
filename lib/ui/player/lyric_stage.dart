import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/metadata.dart';
import '../../services/player_controller.dart';
import '../../services/romanized_words.dart';
import '../../services/ui_beat.dart';
import '../pages/lyrics_page.dart' show LyricsView, estimateLineWords;
import '../widgets/controls.dart' show Artwork;
import 'kinetic_lyrics_mode.dart' show mergeSyllableRows;

/// How a word looks [posMs] into the song: it flies in small, blurred and tilted just before it is sung, swells and
/// glows while it is, then settles smaller and dimmer beside the others.
@visibleForTesting
({double opacity, double scale, double blur, double fly, double glow}) stageWord(int posMs, int startMs, int endMs) {
  final end = math.max(startMs + 220, endMs);
  final enter = ((posMs - startMs + 170) / 340).clamp(0.0, 1.0);
  if (enter <= 0) return (opacity: 0, scale: 0.3, blur: 9, fly: 1, glow: 0);
  final settle = Curves.easeInOutCubic.transform(((posMs - end) / 420).clamp(0.0, 1.0));
  final sharp = Curves.easeOutCubic.transform(enter);
  return (
    opacity: sharp * (1 - 0.22 * settle),
    scale: 0.3 + (Curves.easeOutBack.transform(enter) * 1.08) - 0.38 * settle,
    blur: 9 * (1 - sharp),
    fly: 1 - sharp,
    glow: sharp * (1 - settle),
  );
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

  /// Other lyrics, or another pronunciation: whatever was made from them is out of date.
  void lyricsChanged();

  void _changed() {
    if (mounted) setState(lyricsChanged);
  }

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_changed);
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    loadLyrics();
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_changed);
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
    lyricsChanged();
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

  /// Each word's own part of how line [i] is said; empty when that isn't known, needed or wanted.
  List<String> said(int i) {
    final said = LyricsTranslation.romanize.value && i < _extras.length ? _extras[i].romanized : null;
    return said == null ? const [] : romanizedWords([for (final w in words[i]) w.text], said);
  }

  /// Languages without spaces keep the source's own pieces; the rest have their syllables put together into words.
  static List<LyricWord> _wordsOf(LyricLine line, Duration? next) {
    if (line.words.isEmpty) return estimateLineWords(line, next);
    if (_cjk.hasMatch(line.text)) return line.words.where((w) => w.text.trim().isNotEmpty).toList();
    return [for (final row in mergeSyllableRows(line.words)) ...row];
  }
}

/// The Lyric stage mode: only the words, thrown across the whole space as they are sung, over [LiquidCover] or the
/// song's music video (drawn behind the expanded player). Untimed lyrics can't move with the song and show as the Lyrics view does.
class LyricStage extends StatefulWidget {
  const LyricStage({super.key, required this.track});

  final Track track;

  @override
  State<LyricStage> createState() => _LyricStageState();
}

class _LyricStageState extends State<LyricStage> with SungLyrics {
  /// The words land on the beat: what is heard left the player a moment ago.
  static const _lead = 120;

  /// How long a line takes to scatter once the next one starts.
  static const _leaveMs = 520;

  final _pos = ValueNotifier(0);
  PlayerController? _player;
  StreamSubscription<Duration>? _ticks;
  VoidCallback? _unlistenFrames;
  bool _visible = true;
  int _anchorMs = 0;
  final _sinceAnchor = Stopwatch()..start();
  final _laidOut = <int, _StageLine>{};
  Size _laidSize = Size.zero;
  int _index = -1;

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
  void lyricsChanged() {
    _clear();
    _index = -1;
    _at(_player!.position);
  }

  void _clear() {
    for (final line in _laidOut.values) {
      line.dispose();
    }
    _laidOut.clear();
  }

  void _at(Duration position) {
    _anchorMs = position.inMilliseconds + _lead;
    _sinceAnchor.reset();
    if (_unlistenFrames == null) _move(_anchorMs);
  }

  void _onFrame(Duration _) => _move(_anchorMs + _sinceAnchor.elapsedMilliseconds);

  void _move(int ms) {
    final i = lyrics?.lineAt(Duration(milliseconds: ms)) ?? -1;
    if (i != _index) {
      setState(() => _index = i); // the line read out by a screen reader
    }
    if (_moving(ms) || _moving(_pos.value)) _pos.value = ms;
  }

  /// Whether anything on the stage moves at [ms]: a word coming in or settling, or the last line scattering.
  bool _moving(int ms) {
    if (_index < 0) return false;
    if (ms - lyrics!.lines[_index].time.inMilliseconds <= _leaveMs) return true;
    final sung = words[_index];
    return words.isNotEmpty && ms <= math.max(sung.last.end.inMilliseconds, sung.last.start.inMilliseconds + 220) + 450;
  }

  void _sync() {
    final runs = _visible && (_player?.showsPlaying ?? false) && words.isNotEmpty && LayoutPrefs.moves;
    if (runs) {
      _unlistenFrames ??= UiBeat.listenFrames(_onFrame);
    } else {
      _unlistenFrames?.call();
      _unlistenFrames = null;
    }
  }

  @override
  void dispose() {
    _unlistenFrames?.call();
    _ticks?.cancel();
    _player?.removeListener(_sync);
    _clear();
    _pos.dispose();
    super.dispose();
  }

  _StageLine? _line(int i, TextStyle style, TextDirection direction) => i < 0 || words[i].isEmpty
      ? null
      : _laidOut.putIfAbsent(i, () => _StageLine(words[i], said(i), _laidSize, style, direction, i));

  @override
  Widget build(BuildContext context) {
    final lyrics = this.lyrics;
    if (lyrics == null || !lyrics.synced) return LyricsView(track: widget.track);
    final style = Theme.of(context).textTheme.displayLarge!.copyWith(color: Colors.white, fontWeight: FontWeight.w800);
    final direction = Directionality.of(context);
    return Semantics(
      label: _index < 0 ? widget.track.title : lyrics.lines[_index].text,
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.biggest != _laidSize) {
            _clear();
            _laidSize = box.biggest;
          }
          _laidOut.removeWhere((i, line) {
            final old = i < _index - 1 || i > _index;
            if (old) line.dispose();
            return old;
          });
          return RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _StagePainter(
                pos: _pos,
                line: _line(_index, style, direction),
                leaving: _line(_index - 1, style, direction),
                startMs: _index < 0 ? 0 : lyrics.lines[_index].time.inMilliseconds,
                blurs: !LayoutPrefs.lightweight,
                moves: LayoutPrefs.effectiveMotion == Motion.full,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One line's words, measured and scattered over a few rows around the middle of [size]: always the same way for the
/// same line, so coming back to it looks the same.
class _StageLine {
  _StageLine(List<LyricWord> words, List<String> said, Size size, TextStyle style, TextDirection direction, int seed) {
    final random = math.Random(seed * 7919 + words.length);
    var font = (size.width * 0.062).clamp(30.0, 104.0);
    final room = Size(size.width * 0.8, size.height * 0.72);
    // Smaller until the rows fit.
    while (true) {
      _place(words, said, room, style.copyWith(fontSize: font, height: 1.1, letterSpacing: -font * 0.02), direction);
      if (font <= 18 || (_block.height <= room.height && _block.width <= room.width)) break;
      dispose();
      font *= 0.86;
    }
    final corner = Offset((size.width - _block.width) / 2, (size.height - _block.height) / 2);
    // The whole line leans to a side, as the ones around it to the other.
    final lean = (seed.isEven ? -1 : 1) * size.width * 0.03;
    for (final w in this.words) {
      w
        ..centre += corner + Offset(lean, (random.nextDouble() - 0.5) * font * 0.42)
        ..tilt = (random.nextDouble() - 0.5) * 0.2
        ..from = Offset(font * (1.2 + random.nextDouble()), (random.nextDouble() - 0.5) * font * 1.6)
        ..to = Offset(-font * (0.6 + random.nextDouble() * 1.6), (random.nextDouble() - 0.5) * font * 2.2);
    }
  }

  final words = <_StageWord>[];
  Size _block = Size.zero;

  void _place(List<LyricWord> source, List<String> said, Size room, TextStyle style, TextDirection direction) {
    words.clear();
    final font = style.fontSize!;
    final rowHeight = font * (said.isEmpty ? 1.42 : 1.85);
    var x = 0.0, y = 0.0, widest = 0.0;
    var row = <_StageWord>[];
    void endRow() {
      // A right-to-left line starts at the right.
      if (direction == TextDirection.rtl) {
        for (final w in row) {
          w.centre = Offset(x - w.centre.dx, w.centre.dy);
        }
      }
      widest = math.max(widest, x);
      row = [];
    }

    for (final (i, w) in source.indexed) {
      final text = w.text.trim();
      if (text.isEmpty) continue;
      final word = _StageWord(
        w.start.inMilliseconds,
        w.end.inMilliseconds,
        text,
        i < said.length ? said[i] : '',
        style,
        direction,
      );
      final width = word.size.width;
      final gap = w.text.endsWith(' ') || !SungLyrics._cjk.hasMatch(text) ? font * 0.36 : font * 0.16;
      if (row.isNotEmpty && x + width > room.width) {
        endRow();
        x = 0;
        y += rowHeight;
      }
      word.centre = Offset(x + width / 2, y + rowHeight / 2);
      x += width + gap;
      words.add(word);
      row.add(word);
    }
    endRow();
    _block = Size(widest, y + rowHeight);
  }

  void dispose() {
    for (final w in words) {
      w.dispose();
    }
  }
}

class _StageWord {
  _StageWord(this.startMs, this.endMs, String text, String said, TextStyle style, TextDirection direction)
    : plain = _layout(text, style, direction),
      glowing = _layout(
        text,
        style.copyWith(
          shadows: [
            Shadow(color: Colors.white.withValues(alpha: 0.9), blurRadius: style.fontSize! * 0.16),
            Shadow(color: Colors.white.withValues(alpha: 0.55), blurRadius: style.fontSize! * 0.5),
          ],
        ),
        direction,
      ),
      said = said.isEmpty
          ? null
          : _layout(
              said,
              style.copyWith(
                fontSize: math.max(13, style.fontSize! * 0.36),
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: Colors.white.withValues(alpha: 0.85),
              ),
              TextDirection.ltr,
            );

  static TextPainter _layout(String text, TextStyle style, TextDirection direction) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    maxLines: 1,
  )..layout();

  final int startMs, endMs;
  final TextPainter plain, glowing;

  /// Its pronunciation, right under it.
  final TextPainter? said;

  Size get size => Size(math.max(plain.width, said?.width ?? 0), plain.height + (said?.height ?? 0));

  Offset centre = Offset.zero;

  /// Where it flies in from and scatters to, from [centre].
  Offset from = Offset.zero, to = Offset.zero;
  double tilt = 0;

  void dispose() {
    plain.dispose();
    glowing.dispose();
    said?.dispose();
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.pos,
    required this.line,
    required this.leaving,
    required this.startMs,
    required this.blurs,
    required this.moves,
  }) : super(repaint: pos);

  final ValueNotifier<int> pos;
  final _StageLine? line, leaving;

  /// When [line] took over from [leaving].
  final int startMs;

  /// Lightweight draws no blur; Reduced and Off only fade.
  final bool blurs, moves;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = pos.value;
    final gone = ((ms - startMs) / _LyricStageState._leaveMs).clamp(0.0, 1.0);
    if (leaving case final old? when gone < 1) {
      final t = Curves.easeInOutCubic.transform(gone);
      for (final w in old.words) {
        final s = stageWord(ms, w.startMs, w.endMs);
        _word(
          canvas,
          w,
          opacity: s.opacity * (1 - t),
          glow: s.glow * (1 - t),
          scale: s.scale * (1 + 0.12 * t),
          blur: s.blur + 11 * t,
          offset: w.to * t,
          tilt: w.tilt * (1 + 2 * t),
        );
      }
    }
    for (final w in line?.words ?? const <_StageWord>[]) {
      final s = stageWord(ms, w.startMs, w.endMs);
      _word(
        canvas,
        w,
        opacity: s.opacity,
        glow: s.glow,
        scale: s.scale,
        blur: s.blur,
        offset: w.from * s.fly,
        // Comes in turned further and swings straight-ish.
        tilt: w.tilt * (1 + 3 * s.fly),
      );
    }
  }

  void _word(
    Canvas canvas,
    _StageWord w, {
    required double opacity,
    required double glow,
    required double scale,
    required double blur,
    required Offset offset,
    required double tilt,
  }) {
    if (opacity <= 0.01) return;
    canvas.save();
    final centre = moves ? w.centre + offset : w.centre;
    canvas.translate(centre.dx, centre.dy);
    if (moves) {
      canvas
        ..rotate(tilt)
        ..scale(scale);
    }
    final all = w.size;
    final corner = Offset(-w.plain.width / 2, -all.height / 2);
    final area = (Offset(-all.width / 2, corner.dy) & all).inflate(w.plain.height * 0.9);
    final sigma = blurs && moves && blur > 0.3 ? blur : 0.0;
    if (opacity < 0.99 || sigma > 0) {
      canvas.saveLayer(
        area.inflate(sigma * 3),
        Paint()
          ..color = Colors.white.withValues(alpha: opacity.clamp(0.0, 1.0))
          ..imageFilter = sigma > 0
              ? ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal)
              : null,
      );
      _text(canvas, w, corner, area, glow);
      canvas.restore();
    } else {
      _text(canvas, w, corner, area, glow);
    }
    canvas.restore();
  }

  void _text(Canvas canvas, _StageWord w, Offset corner, Rect area, double glow) {
    w.plain.paint(canvas, corner);
    if (w.said case final said?) said.paint(canvas, Offset(-said.width / 2, corner.dy + w.plain.height));
    if (glow <= 0.02) return;
    if (glow > 0.98) return w.glowing.paint(canvas, corner);
    canvas.saveLayer(area, Paint()..color = Colors.white.withValues(alpha: glow));
    w.glowing.paint(canvas, corner);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.line != line || old.leaving != leaving || old.blurs != blurs || old.moves != moves;
}

/// [track]'s cover, filling the space and moving as if painted on water while the song plays. Lightweight, reduced
/// motion and a device that can't run the shader get the cover as it is.
class LiquidCover extends StatefulWidget {
  const LiquidCover({super.key, required this.track});

  final Track track;

  @override
  State<LiquidCover> createState() => _LiquidCoverState();
}

class _LiquidCoverState extends State<LiquidCover> {
  static Future<ui.FragmentProgram>? _program;

  final _time = ValueNotifier(0.0);
  ui.FragmentShader? _shader;
  ui.Image? _cover;
  String? _for;
  PlayerController? _player;
  UiBeatListener? _beat;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset('assets/shaders/liquid_cover.frag'));
      if (mounted) setState(() => _shader = program.fragmentShader());
    } catch (e) {
      debugPrint('Liquid cover: $e');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = PlayerScope.read(context);
    if (!identical(c, _player)) {
      _player?.removeListener(_sync);
      _player = c..addListener(_sync);
    }
    _load();
    _sync();
  }

  @override
  void didUpdateWidget(LiquidCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  Future<void> _load() async {
    final track = widget.track;
    if (_for == track.id) return;
    _for = track.id;
    try {
      final bytes = await Metadata.artwork(track);
      if (!mounted || _for != track.id) return;
      ui.Image? image;
      if (bytes != null) {
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1024, allowUpscaling: false);
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      }
      if (!mounted || _for != track.id) return image?.dispose();
      final old = _cover;
      setState(() => _cover = image);
      // The frame being drawn may still read it.
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    } catch (e) {
      debugPrint('Liquid cover: $e');
    }
  }

  void _sync() {
    if (TickerMode.valuesOf(context).enabled && LayoutPrefs.moves && (_player?.showsPlaying ?? false)) {
      _beat ??= UiBeat.listen(
        const Duration(milliseconds: 33),
        (elapsed) => _time.value += elapsed.inMicroseconds / Duration.microsecondsPerSecond,
      );
    } else {
      _beat?.cancel();
      _beat = null;
    }
  }

  @override
  void dispose() {
    _beat?.cancel();
    _player?.removeListener(_sync);
    _shader?.dispose();
    _cover?.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader, cover = _cover;
    return RepaintBoundary(
      child: shader == null || cover == null || !LayoutPrefs.moves
          ? Artwork(track: widget.track, radius: 0, keepsGrain: true)
          : CustomPaint(size: Size.infinite, painter: _LiquidPainter(shader, cover, _time)),
    );
  }
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter(this.shader, this.cover, this.time) : super(repaint: time);

  final ui.FragmentShader shader;
  final ui.Image cover;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, cover.width.toDouble())
      ..setFloat(3, cover.height.toDouble())
      ..setFloat(4, time.value)
      ..setImageSampler(0, cover, filterQuality: FilterQuality.medium);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_LiquidPainter old) => old.cover != cover || old.shader != shader;
}
