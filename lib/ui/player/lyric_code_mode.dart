import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyric_code.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../pages/lyrics_page.dart' show LyricsView;
import 'lyric_stage.dart' show SungLyrics;
import 'nvim_frame.dart';

/// Something that is pulled to where it should be with a little swing, as a camera on an arm.
class _Spring {
  _Spring(this.at, {this.pull = 24, this.drag = 7.5});

  /// How hard it is pulled and slowed: [drag] under twice the root of [pull] swings past a little.
  final double pull, drag;
  double at, speed = 0;

  void to(double target, double seconds) {
    speed += ((target - at) * pull - speed * drag) * seconds;
    at += speed * seconds;
  }

  void rest(double where) {
    at = where;
    speed = 0;
  }
}

/// Where the camera is: looking at [x] of the page (in page widths) from as near as [zoom], turned about each axis.
typedef _Camera = ({double x, double zoom, double turn, double pitch, double roll});

/// The Lyric code mode: Neovim with the lyrics typed into a file ([lyricCode]) letter by letter as they are sung, filmed
/// by a camera that chases the cursor: near while a line is typed, leaning into its moves, back for a look when it is
/// done. What isn't sung yet isn't there yet. Lyrics without times show as the Lyrics view does.
class LyricCodeMode extends StatefulWidget {
  const LyricCodeMode({super.key, required this.track, required this.accent});

  final Track track;
  final Color accent;

  @override
  State<LyricCodeMode> createState() => _LyricCodeModeState();
}

class _LyricCodeModeState extends State<LyricCodeMode> with SungLyrics {
  /// What is heard left the player a moment ago.
  static const _lead = Duration(milliseconds: 120);

  final _scroll = ScrollController();
  final _typed = ValueNotifier<CodeCursor>(_nowhere);
  static const CodeCursor _nowhere = (line: -1, characters: 0, cursor: false, hint: noHint, saved: false);
  ({int line, int token, List<String> names})? _completed;
  static const _Camera _still = (x: 0.5, zoom: 1, turn: 0, pitch: 0, roll: 0);
  final _camera = ValueNotifier<_Camera>(_still);
  final _x = _Spring(0.5), _y = _Spring(0, pull: 30, drag: 8.5), _zoom = _Spring(1, pull: 11, drag: 5);
  final _jolt = _Spring(0, pull: 90, drag: 11);
  VoidCallback? _unlistenFrames;
  final _sinceTick = Stopwatch()..start();
  Duration _ticked = Duration.zero;
  double _swayed = 0;
  int _lastFrame = 0;

  /// The row of its line the cursor is in, how far along the page it is (0 to 1), and the words typed so far.
  int _row = 0, _wordsTyped = 0;
  double _along = 0.5;
  bool _lineDone = false;
  PlayerController? _player;
  StreamSubscription<Duration>? _ticks;
  Duration _position = Duration.zero;
  List<List<CodeToken>> _code = const [];
  _Page? _page;

  @override
  Track get track => widget.track;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = PlayerScope.read(context);
    final visible = TickerMode.valuesOf(context).enabled;
    if (!identical(c, _player) || visible != (_ticks != null)) {
      _ticks?.cancel();
      _player?.removeListener(_settle);
      _player = c..addListener(_settle);
      // On the shared beat, and silent while the song is paused or the window is hidden.
      _ticks = visible ? c.lyricsPosition().listen(_tick) : null;
    }
    loadLyrics();
    _settle();
  }

  /// Between two ticks the letters and the camera go on with the frames, only while a song plays.
  void _settle() {
    final playing = _ticks != null && _player!.showsPlaying;
    if (playing && LayoutPrefs.moves && _code.isNotEmpty) {
      if (_unlistenFrames == null) {
        _lastFrame = _sinceTick.elapsedMicroseconds;
        _unlistenFrames = UiBeat.listenFrames(_frame);
      }
      return;
    }
    _unlistenFrames?.call();
    _unlistenFrames = null;
    // A paused song still moves when it is sought.
    if (_ticks != null && !playing) _at(_player!.position);
  }

  void _tick(Duration position) {
    _ticked = position;
    _lastFrame -= _sinceTick.elapsedMicroseconds;
    _sinceTick.reset();
    _at(position);
  }

  void _frame(Duration _) {
    final now = _sinceTick.elapsedMicroseconds;
    final passed = ((now - _lastFrame) / Duration.microsecondsPerSecond).clamp(0.0, 0.1);
    _lastFrame = now;
    // A tick that stays away is a stall: nothing is sung then.
    _at(_ticked + Duration(microseconds: math.min(now, 250000)));
    _swayed += passed;
    _film(math.min(passed, 0.04));
  }

  /// Moves the camera on by [seconds].
  void _film(double seconds) {
    final page = _page, line = _typed.value.line;
    if (page == null || !_scroll.hasClients) return;
    final near = line < 0 || _lineDone ? 1.12 : 1.5;
    _zoom.to(near, seconds);
    // It looks a little ahead of the cursor, but never far past the page's sides.
    final side = 0.42 / _zoom.at;
    _x.to(line < 0 || _lineDone ? 0.5 : (_along + 0.07).clamp(side, 1 - side), seconds);
    _y.to(line < 0 ? 0 : page.topOf(line, _row), seconds);
    _jolt.to(0, seconds);
    final height = _scroll.position.viewportDimension;
    final to = _y.at.clamp(0.0, _scroll.position.maxScrollExtent);
    if ((to - _scroll.offset).abs() > 0.2) _scroll.jumpTo(to);
    double sway(double pace, double phase) => math.sin(_swayed * pace + phase);
    _camera.value = (
      x: _x.at,
      zoom: _zoom.at + _jolt.at.abs() * 0.5,
      // Leans into where it goes, on top of a hand's slow sway.
      turn: (_x.speed * 0.42).clamp(-0.38, 0.38) + 0.13 * sway(0.47, 0),
      pitch: (_y.speed / height * -0.3).clamp(-0.3, 0.3) + 0.07 * sway(0.39, 2),
      roll: (_x.speed * -0.07).clamp(-0.09, 0.09) + 0.035 * sway(0.33, 1) + _jolt.at,
    );
  }

  @override
  void lyricsChanged() {
    _code = [for (var i = 0; i < words.length; i++) lyricCode(words[i], said: said(i))];
    _page?.dispose();
    _page = null;
    _typed.value = _nowhere;
    _completed = null;
    _at(_player!.position);
    _settle();
  }

  void _at(Duration heard) {
    final position = _position = heard + _lead;
    final line = lyrics?.lineAt(position) ?? -1;
    var characters = 0;
    var row = 0;
    if (line >= 0) {
      for (final t in _code[line]) {
        final text = t.textAt(position);
        if (position >= t.end) {
          characters += text.length;
        } else if (position >= t.start) {
          final part = (position - t.start).inMicroseconds / (t.end - t.start).inMicroseconds;
          characters += LayoutPrefs.moves && t.counts.isEmpty ? (text.length * part).ceil() : text.length;
          break;
        } else {
          break;
        }
      }
    }
    if (_page case final page? when line >= 0) {
      final cursor = page.cursor(line, _code[line], characters);
      row = cursor.row;
      _along = (cursor.x / page.width).clamp(0.0, 1.0);
      final typedWords = _code[line].where((t) => t.kind != CodeKind.punctuation && t.start <= position).length;
      // Each word lands with a small knock, one way and then the other.
      if (typedWords > _wordsTyped && _unlistenFrames != null) _jolt.speed += typedWords.isEven ? 0.16 : -0.16;
      _wordsTyped = typedWords;
      _lineDone = _code[line].isEmpty || position > _code[line].last.end + const Duration(milliseconds: 500);
    }
    final blinks = LayoutPrefs.moves && (_player?.showsPlaying ?? false);
    final moved = line != _typed.value.line || row != _row;
    _row = row;
    _typed.value = (
      line: line,
      characters: characters,
      cursor: !blinks || position.inMilliseconds ~/ 530 % 2 == 0,
      hint: line < 0 || !blinks ? noHint : _hint(line, position),
      saved: line >= 0 && _code[line].isNotEmpty && position >= _code[line].last.end,
    );
    if (moved && _unlistenFrames == null) WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  /// What an editor would say of [line] as far as it is typed at [position].
  CodeHint _hint(int line, Duration position) {
    final code = _code[line];
    var last = code.lastIndexWhere((t) => t.start <= position);
    // An empty token's time is no time: the one really being typed.
    while (last > 0 && code[last].start == position && code[last].end > position) {
      last--;
    }
    if (last < 0 || position >= code.last.end) return noHint;
    final t = code[last];
    if (t.counts.isNotEmpty) {
      return (error: null, names: _names(line, last, () => ['${code[last - 4].text}*${t.text}']));
    }
    if (t.kind == CodeKind.call || t.kind == CodeKind.argument || t.kind == CodeKind.string) {
      var from = last, to = last + 1;
      while (from > 0 && code[from].joined) {
        from--;
      }
      while (to < code.length && code[to].joined) {
        to++;
      }
      if (position < code[to - 1].end) {
        if (t.kind == CodeKind.string) return (error: 'Unterminated string literal.', names: const []);
        final typed = StringBuffer();
        for (final part in code.sublist(from, last)) {
          typed.write(part.text);
        }
        final done = (position - t.start).inMicroseconds / math.max(1, (t.end - t.start).inMicroseconds);
        typed.write(t.text.characters.take((t.text.characters.length * done.clamp(0, 1)).ceil()));
        return (
          error: "Cannot find name '$typed'.",
          names: _names(line, from, () => _completions(line, code.sublist(from, to).map((t) => t.text).join())),
        );
      }
    }
    return (
      error: switch (t.kind) {
        CodeKind.operator => 'Expression expected.',
        CodeKind.punctuation when t.text.endsWith('.') => 'Identifier expected.',
        CodeKind.punctuation when t.text.trimRight().endsWith(',') || t.text.endsWith('(') =>
          'Argument expression expected.',
        _ => null,
      },
      names: const [],
    );
  }

  /// Made once for each word, not each frame.
  List<String> _names(int line, int token, List<String> Function() make) {
    final kept = _completed;
    if (kept != null && kept.line == line && kept.token == token) return kept.names;
    final names = make();
    _completed = (line: line, token: token, names: names);
    return names;
  }

  /// [name], then what else the file has so far that starts as it does.
  List<String> _completions(int line, String name) {
    final names = {name};
    for (var i = line; i >= 0 && names.length < 4; i--) {
      final code = _code[i];
      for (var j = 0; j < code.length && names.length < 4 && i < line; j++) {
        if (code[j].joined || (code[j].kind != CodeKind.call && code[j].kind != CodeKind.argument)) continue;
        var other = code[j].text;
        for (var k = j + 1; k < code.length && code[k].joined; k++) {
          other += code[k].text;
        }
        if (other.isNotEmpty && other[0].toLowerCase() == name[0].toLowerCase()) names.add(other);
      }
    }
    return [...names];
  }

  /// Brings the row being typed to the middle.
  void _follow() {
    final page = _page, line = _typed.value.line;
    if (!mounted || page == null || !_scroll.hasClients || _unlistenFrames != null) return;
    // Paused, or without motion: the page as it is, so all of the line shows.
    _camera.value = _still;
    _x.rest(0.5);
    _zoom.rest(1);
    _y.rest(page.topOf(math.max(0, line), _row));
    final to = page.topOf(math.max(0, line), _row).clamp(0.0, _scroll.position.maxScrollExtent);
    final time = LayoutPrefs.dur(const Duration(milliseconds: 380));
    if (time == Duration.zero) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: time, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _unlistenFrames?.call();
    _camera.dispose();
    _page?.dispose();
    _ticks?.cancel();
    _player?.removeListener(_settle);
    _scroll.dispose();
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = this.lyrics;
    final colors = CodeColors.of(widget.accent);
    return NvimFrame(
      track: widget.track,
      file: codeFileName(widget.track.title),
      color: (kind) => colors[kind],
      background: colors.background,
      cursor: _typed,
      child: lyrics == null || !lyrics.synced ? LyricsView(track: widget.track) : _editor(lyrics, colors),
    );
  }

  Widget _editor(Lyrics lyrics, CodeColors colors) {
    final scaler = MediaQuery.textScalerOf(context);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final font = scaler.scale((box.maxWidth * 0.036).clamp(17.0, 44.0));
          var page = _page;
          if (page == null || page.width != box.maxWidth || page.font != font) {
            page?.dispose();
            page = _page = _Page(_code, box.maxWidth, font);
            WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
          }
          final laid = page;
          // Room above the first line and under the last, so each can come to the middle.
          final room = math.max(0.0, (box.maxHeight - laid.rowHeight) / 2);
          return ValueListenableBuilder<_Camera>(
            valueListenable: _camera,
            builder: (context, camera, child) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.45 / box.maxWidth)
                ..rotateX(camera.pitch)
                ..rotateY(camera.turn)
                ..rotateZ(camera.roll)
                ..scaleByDouble(camera.zoom, camera.zoom, 1, 1)
                ..translateByDouble((0.5 - camera.x) * box.maxWidth, 0, 0, 1),
              child: child,
            ),
            child: RepaintBoundary(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ListView.builder(
                    controller: _scroll,
                    clipBehavior: Clip.none,
                    padding: EdgeInsets.symmetric(vertical: room),
                    itemCount: _code.length,
                    itemExtentBuilder: (i, _) => i < _code.length ? laid.heightOf(i) : null,
                    itemBuilder: (context, i) => _CodeLine(
                      key: ValueKey('code-line-$i'),
                      number: i,
                      original: lyrics.lines[i].text,
                      code: _code[i],
                      page: laid,
                      colors: colors,
                      typed: _typed,
                      position: () => _position,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// [title] as a file is named: "In another life" is `inAnotherLife.ts`.
@visibleForTesting
String codeFileName(String title) {
  final words = RegExp(r"[\p{L}\p{N}\p{M}'’]+", unicode: true)
      .allMatches(title)
      .map((m) => m.group(0)!.replaceAll(RegExp("['’]"), '').toLowerCase())
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'song.ts';
  return '${words.first}${words.skip(1).map((w) => w.characters.first.toUpperCase() + w.characters.skip(1).string).join()}.ts';
}

/// A run of characters of one token, in a row.
typedef _Run = ({int token, int from, int to});

/// Every line broken into rows for a [width] and [font] size. A row breaks between words, never before a bracket.
class _Page {
  _Page(List<List<CodeToken>> code, this.width, this.font) : digits = '${code.length}'.length {
    character = measure('0');
    final room = math.max(character * 6, width - margin * 2 - gutter - font);
    for (final line in code) {
      rows.add(_rowsOf(line, room));
    }
    var top = 0.0;
    for (final r in rows) {
      _tops.add(top);
      top += r.length * rowHeight;
    }
  }

  static final _pieces = RegExp(r'[\p{Script=Latin}\p{N}\p{P}\p{M}]+\s*|\s+|.', unicode: true, dotAll: true);

  final double width, font;
  final _painter = TextPainter(textDirection: TextDirection.ltr);
  final _widths = <String, double>{};

  double measure(String text) => _widths[text] ??=
      (_painter
            ..text = TextSpan(text: text, style: style)
            ..layout())
          .width;

  void dispose() => _painter.dispose();

  /// Kept free at each side, so the turning camera cuts nothing off.
  double get margin => width * 0.075;

  /// How many the longest line number has.
  final int digits;
  late final double character;
  final rows = <List<List<_Run>>>[];
  final _tops = <double>[];

  double get rowHeight => (font * 1.65).roundToDouble();
  double get gutter => character * (digits + 3);
  double get indent => character * 4;
  double heightOf(int line) => rows[line].length * rowHeight;

  /// How far to scroll for [row] of [line] to be in the middle.
  double topOf(int line, int row) => line >= rows.length ? 0 : _tops[line] + row * rowHeight;

  double startOf(int row) => margin + gutter + (row > 0 ? indent : 0);

  /// Where the cursor stands after [characters] of [line].
  ({int row, double x}) cursor(int line, List<CodeToken> code, int characters) {
    var left = characters;
    final all = rows[line];
    for (final (i, runs) in all.indexed) {
      var x = startOf(i);
      for (final r in runs) {
        final text = code[r.token].text.substring(r.from, r.to);
        if (left <= text.length && (left < text.length || r == all.last.lastOrNull)) {
          return (row: i, x: x + measure(text.substring(0, left)));
        }
        left -= text.length;
        x += measure(text);
      }
    }
    return (row: all.length - 1, x: startOf(all.length - 1));
  }

  TextStyle get style => codeStyle(font);

  List<List<_Run>> _rowsOf(List<CodeToken> code, double room) {
    final out = <List<_Run>>[[]];
    var x = 0.0;
    void newRow() {
      out.add([]);
      x = 0;
    }

    double left() => room - x - (out.length > 1 ? indent : 0);

    // What stays together: a word with the signs right after it.
    var unit = <_Run>[];
    void place() {
      if (unit.isEmpty) return;
      String textOf(_Run r) => code[r.token].text.substring(r.from, r.to);
      final wide = measure(unit.map(textOf).join().trimRight());
      if (wide > left() && out.last.isNotEmpty) newRow();
      if (wide <= left()) {
        out.last.addAll(unit);
        x += measure(unit.map(textOf).join());
      } else {
        // Longer than a whole row: broken wherever it has to be.
        for (final r in unit) {
          var at = r.from;
          for (final c in textOf(r).characters) {
            final w = measure(c);
            if (w > left() && out.last.isNotEmpty) newRow();
            out.last.add((token: r.token, from: at, to: at + c.length));
            at += c.length;
            x += w;
          }
        }
      }
      unit = [];
    }

    for (final (i, t) in code.indexed) {
      if (t.kind == CodeKind.comment || t.kind == CodeKind.plain) {
        for (final m in _pieces.allMatches(t.text)) {
          place();
          unit = [(token: i, from: m.start, to: m.end)];
        }
        continue;
      }
      final sticks = t.joined || t.kind == CodeKind.punctuation || (i > 0 && code[i - 1].text == '!');
      if (!sticks) place();
      unit.add((token: i, from: 0, to: t.text.length));
    }
    place();
    return out;
  }
}

/// The editor's colours, all turned from the cover's own hue as a syntax theme's are from each other, each light enough
/// to read on the near-black page whatever the cover.
class CodeColors {
  CodeColors._(this.background, this._kinds);

  factory CodeColors.of(Color accent) {
    final cover = HSLColor.fromColor(accent);
    // A grey cover keeps grey code.
    final vivid = cover.saturation < 0.08 ? cover.saturation : cover.saturation.clamp(0.45, 0.85);
    final background = HSLColor.fromAHSL(1, cover.hue, math.min(cover.saturation, 0.35), 0.028).toColor();
    Color tone(double turn, double saturation, double lightness, [double contrast = 5.5]) {
      var c = HSLColor.fromAHSL(1, (cover.hue + turn) % 360, vivid * saturation, lightness);
      while (_contrast(c.toColor(), background) < contrast && c.lightness < 0.98) {
        c = c.withLightness(math.min(1, c.lightness + 0.02));
      }
      return c.toColor();
    }

    return CodeColors._(background, {
      CodeKind.call: tone(0, 1, 0.66),
      CodeKind.argument: tone(150, 0.9, 0.7),
      CodeKind.string: tone(40, 1, 0.7),
      CodeKind.plain: tone(0, 0.4, 0.88),
      CodeKind.keyword: tone(-70, 1, 0.68),
      CodeKind.operator: tone(-70, 1, 0.68),
      CodeKind.number: tone(75, 1, 0.66),
      CodeKind.punctuation: tone(75, 0.45, 0.72),
      CodeKind.comment: tone(-70, 0.4, 0.62),
    });
  }

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  final Color background;
  final Map<CodeKind, Color> _kinds;

  Color operator [](CodeKind kind) => _kinds[kind]!;
}

/// The completion menu under the word being typed: the word itself first, picked.
class _Completions extends StatelessWidget {
  const _Completions({required this.names, required this.page, required this.colors});

  final List<String> names;
  final _Page page;
  final CodeColors colors;

  static double widthOf(List<String> names, _Page page) =>
      (names.fold(0, (most, n) => math.max(most, n.length)) + 13) * page.character * 0.62;

  @override
  Widget build(BuildContext context) {
    final style = page.style.copyWith(fontSize: page.font * 0.62);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(colors[CodeKind.call].withValues(alpha: 0.1), colors.background),
        border: Border.all(color: colors[CodeKind.call].withValues(alpha: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, name) in names.indexed)
            Container(
              color: i == 0 ? colors[CodeKind.call].withValues(alpha: 0.28) : null,
              padding: EdgeInsets.symmetric(horizontal: page.character * 0.5, vertical: page.font * 0.1),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: style.copyWith(color: colors[CodeKind.plain].withValues(alpha: i == 0 ? 0.98 : 0.75)),
                    ),
                  ),
                  Text(
                    name.contains('*') ? '[Emmet]' : (i == 0 ? '[LSP]' : '[Buffer]'),
                    textScaler: TextScaler.noScaling,
                    style: style.copyWith(color: colors[CodeKind.comment].withValues(alpha: 0.9)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CodeLine extends StatefulWidget {
  const _CodeLine({
    super.key,
    required this.number,
    required this.original,
    required this.code,
    required this.page,
    required this.colors,
    required this.typed,
    required this.position,
  });

  final int number;

  /// The line as it is sung: what a screen reader says.
  final String original;
  final List<CodeToken> code;
  final _Page page;
  final CodeColors colors;
  final ValueNotifier<CodeCursor> typed;
  final Duration Function() position;

  @override
  State<_CodeLine> createState() => _CodeLineState();
}

/// Redrawn only while it is the line being sung, and when that comes or goes.
class _CodeLineState extends State<_CodeLine> {
  late CodeCursor _shown = widget.typed.value;

  @override
  void initState() {
    super.initState();
    widget.typed.addListener(_onTyped);
  }

  void _onTyped() {
    final now = widget.typed.value;
    final changed = now.line == widget.number || (now.line - widget.number).sign != (_shown.line - widget.number).sign;
    if (changed) {
      setState(() => _shown = now);
    }
  }

  @override
  void didUpdateWidget(_CodeLine old) {
    super.didUpdateWidget(old);
    _shown = widget.typed.value;
  }

  @override
  void dispose() {
    widget.typed.removeListener(_onTyped);
    super.dispose();
  }

  static const _past = 0.5;

  @override
  Widget build(BuildContext context) {
    final page = widget.page, colors = widget.colors;
    final active = _shown.line == widget.number;
    final rows = page.rows[widget.number];
    // Not typed yet: only a screen reader finds it, and its place is kept.
    if (_shown.line < widget.number) return Semantics(label: widget.original, child: const SizedBox.expand());
    final glows = active && !LayoutPrefs.lightweight;
    // Where each token's text starts in the line as typed so far (a repeat's number may be shorter than it ends up).
    final position = active ? widget.position() : null;
    final texts = [for (final t in widget.code) position == null ? t.text : t.textAt(position)];
    final starts = <int>[];
    var length = 0;
    for (final t in texts) {
      starts.add(length);
      length += t.length;
    }
    final cursor = active ? page.cursor(widget.number, widget.code, math.min(_shown.characters, length)) : null;
    final hint = active ? _shown.hint : noHint;
    final error = hint.error;
    // The whole name being typed is wrong, not only its last part.
    var wrongFrom = starts.lastIndexWhere((s) => s < _shown.characters);
    while (wrongFrom > 0 && widget.code[wrongFrom].joined) {
      wrongFrom--;
    }
    // The brackets an editor closes by itself, until they are typed.
    final typed = active ? texts.join().substring(0, math.min(_shown.characters, length)) : '';
    final open = active && !_shown.saved && LayoutPrefs.moves
        ? math.max(0, '('.allMatches(typed).length - ')'.allMatches(typed).length)
        : 0;

    List<InlineSpan> row(List<_Run> runs) => [
      for (final r in runs)
        ..._spans(
          texts[r.token],
          r.from,
          math.min(r.to, texts[r.token].length),
          starts[r.token],
          colors[widget.code[r.token].kind],
          active: active,
          glows: glows,
          wrong: error != null && r.token >= wrongFrom,
        ),
    ];

    return Semantics(
      label: widget.original,
      liveRegion: active,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (cursor != null)
              Positioned(
                left: -page.margin * 3,
                right: -page.margin * 3,
                top: 0,
                height: (cursor.row + 1) * page.rowHeight,
                child: ColoredBox(color: colors[CodeKind.call].withValues(alpha: 0.09)),
              ),
            Positioned(
              left: page.margin,
              width: page.gutter - page.character * 1.5,
              height: page.rowHeight,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${widget.number + 1}',
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: page.style.copyWith(
                    fontSize: page.font * 0.7,
                    color: colors[CodeKind.comment].withValues(alpha: active ? 1 : _past),
                  ),
                ),
              ),
            ),
            if (error != null)
              Positioned(
                left: page.margin,
                height: page.rowHeight,
                child: Center(
                  child: Text(
                    'E',
                    textScaler: TextScaler.noScaling,
                    style: page.style.copyWith(fontSize: page.font * 0.7, color: codeError.withValues(alpha: 0.95)),
                  ),
                ),
              ),
            if (cursor != null && (open > 0 || error != null))
              Positioned(
                left: cursor.x + page.character * 0.3,
                top: cursor.row * page.rowHeight,
                height: page.rowHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: ')' * open,
                          style: TextStyle(color: colors[CodeKind.punctuation].withValues(alpha: 0.45)),
                        ),
                        if (error != null)
                          TextSpan(
                            text: '   ■ $error',
                            style: TextStyle(color: codeError.withValues(alpha: 0.8), fontSize: page.font * 0.55),
                          ),
                      ],
                    ),
                    style: page.style,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textScaler: TextScaler.noScaling,
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            for (final (i, runs) in rows.indexed)
              Positioned(
                left: page.startOf(i),
                right: 0,
                top: i * page.rowHeight,
                height: page.rowHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(children: row(runs)),
                    style: page.style,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textScaler: TextScaler.noScaling,
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            if (cursor != null && hint.names.isNotEmpty)
              Positioned(
                left: math.max(
                  0,
                  math.min(
                    cursor.x - page.character * 2,
                    page.width - page.margin - _Completions.widthOf(hint.names, page),
                  ),
                ),
                top: (cursor.row + 1) * page.rowHeight + page.font * 0.15,
                width: math.min(page.width, _Completions.widthOf(hint.names, page)),
                child: _Completions(names: hint.names, page: page, colors: colors),
              ),
            if (cursor != null && _shown.cursor)
              Positioned(
                left: cursor.x,
                top: cursor.row * page.rowHeight + page.rowHeight * 0.14,
                width: math.max(2, page.font * 0.1),
                height: page.rowHeight * 0.72,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      if (glows)
                        BoxShadow(
                          color: colors[CodeKind.call].withValues(alpha: 0.9),
                          blurRadius: page.font * 0.7,
                          spreadRadius: page.font * 0.06,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// [text] from [from] to [to], which starts [offset] characters into the line, as far as it is typed.
  Iterable<TextSpan> _spans(
    String text,
    int from,
    int to,
    int offset,
    Color color, {
    required bool active,
    required bool glows,
    required bool wrong,
  }) sync* {
    if (from >= to) return;
    var typed = active ? (_shown.characters - offset).clamp(from, to) : to;
    // Never through the middle of an emoji.
    if (typed > from && typed < to && (text.codeUnitAt(typed) & 0xFC00) == 0xDC00) typed++;
    if (typed == from) return;
    yield TextSpan(
      text: text.substring(from, typed),
      style: TextStyle(
        color: active ? color : color.withValues(alpha: _past),
        decoration: wrong ? TextDecoration.underline : null,
        decorationStyle: TextDecorationStyle.wavy,
        decorationColor: codeError,
        shadows: [if (glows) Shadow(color: color.withValues(alpha: 0.7), blurRadius: widget.page.font * 0.45)],
      ),
    );
  }
}
