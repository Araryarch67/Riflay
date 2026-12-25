import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyric_code.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../pages/lyrics_page.dart' show LyricsView;
import 'lyric_stage.dart' show SungLyrics;
import '../theme.dart' show AppColors;
import 'nvim_frame.dart';

/// Something that glides to where it should be: no jerk when that jumps, no swinging past it, and the same path at any
/// frame rate.
class _Glide {
  _Glide(this.at, this.pace) : _aim = at;

  /// How quickly it gets there: about 5 / [pace] seconds.
  final double pace;
  double at, speed = 0, _aim;

  void to(double target, double seconds) {
    // The aim itself moves over softly, so that even the pull begins gently.
    _aim += (target - _aim) * (1 - math.exp(-9 * seconds));
    // A critically damped spring, solved exactly.
    final away = at - _aim, push = (speed + pace * away) * seconds, fade = math.exp(-pace * seconds);
    speed = (speed - pace * push) * fade;
    at = _aim + (away + push) * fade;
  }

  void rest(double where) {
    at = _aim = where;
    speed = 0;
  }
}

/// Where the camera is: looking at [x] of the page (in page widths) from as near as [zoom], turned about each axis.
typedef _Camera = ({double x, double zoom, double turn, double pitch, double roll});

/// The Lyric code mode: Neovim with the lyrics typed into a file ([lyricCode]) letter by letter as they are sung, filmed
/// by a camera that chases the cursor: near while a line is typed, leaning into its moves, back for a look when it is
/// done. What isn't sung yet isn't there yet. Lyrics without times show as the Lyrics view does.
class LyricCodeMode extends StatefulWidget {
  const LyricCodeMode({super.key, required this.track, required this.accent, this.leading, this.trailing});

  /// Buttons beside the file's tab, where the page has no row of its own for them (a phone).
  final Widget? leading, trailing;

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
  static const CodeCursor _nowhere = (line: -1, characters: 0, cursor: false, hint: noHint, saved: false, normal: true);
  ({int line, int token, List<String> names})? _completed;
  static const _Camera _still = (x: 0.5, zoom: 1, turn: 0, pitch: 0, roll: 0);
  final _camera = ValueNotifier<_Camera>(_still);
  final _x = _Glide(0.5, 5), _y = _Glide(0, 5), _zoom = _Glide(1, 2.6);

  /// How much a hand holds the camera: not at all while the song is paused.
  final _hand = _Glide(0, 4);

  /// The camera looks at where the cursor will be by the time it gets there, so it turns to a new line in time.
  static const _ahead = Duration(milliseconds: 480);
  VoidCallback? _unlistenFrames;
  Duration _ticked = Duration.zero, _sinceTick = Duration.zero;
  double _swayed = 0;

  /// The row of its line the cursor is in.
  int _row = 0;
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

  bool get _playing => _ticks != null && _player!.showsPlaying;

  /// Between two ticks the letters and the camera go on with the frames, only while a song plays; paused, the camera
  /// still glides to rest.
  void _settle() {
    if (_playing && LayoutPrefs.moves && _code.isNotEmpty) {
      _unlistenFrames ??= UiBeat.listenFrames(_frame);
      return;
    }
    if (_ticks == null || !LayoutPrefs.moves || _code.isEmpty) _stop();
    // A paused song still moves when it is sought.
    if (_ticks != null && !_playing) _at(_player!.position);
  }

  void _stop() {
    _unlistenFrames?.call();
    _unlistenFrames = null;
  }

  void _tick(Duration position) {
    _ticked = position;
    _sinceTick = Duration.zero;
    _at(position);
  }

  /// [passed] is the display's own time from frame to frame: any other clock makes even steps uneven.
  void _frame(Duration passed) {
    final seconds = math.min(passed.inMicroseconds / Duration.microsecondsPerSecond, 0.1);
    if (_playing) {
      // A tick that stays away is a stall: nothing is sung then.
      _sinceTick += passed;
      _at(_ticked + (_sinceTick < const Duration(milliseconds: 250) ? _sinceTick : const Duration(milliseconds: 250)));
    }
    _swayed += seconds * _hand.at;
    _film(seconds);
    if (_playing) return;
    final still = _hand.at < 0.004 && (_x.at - 0.5).abs() < 0.001 && _zoom.at < 1.001 && _y.speed.abs() < 0.5;
    if (!still) return;
    _stop();
    _follow();
  }

  /// Where the camera should look: along the page (0 to 1), down it, and from how near.
  ({double x, double y, double zoom}) _view(_Page page) {
    if (!_playing) return (x: 0.5, y: page.topOf(math.max(0, _typed.value.line), _row), zoom: 1);
    final at = _position + _ahead;
    final lines = lyrics?.lines ?? const [];
    final line = lyrics?.lineAt(at) ?? -1;
    if (line < 0 || _code[line].isEmpty) return (x: 0.5, y: page.topOf(math.max(0, line), 0), zoom: page.rest);
    final cursor = page.cursor(line, _code[line], _charactersAt(line, at));
    final y = page.topOf(line, cursor.row);
    // Back for a look when a line is done, unless the next is about to begin.
    final end = _code[line].last.end;
    final next = line + 1 < lines.length ? lines[line + 1].time : null;
    if (at > end + const Duration(milliseconds: 400) &&
        (next == null || next - end > const Duration(milliseconds: 1800))) {
      return (x: 0.5, y: y, zoom: page.rest);
    }
    // Never far past the page's sides.
    final near = page.near, side = 0.42 / near;
    return (x: (cursor.x / page.width).clamp(side, 1 - side), y: y, zoom: near);
  }

  /// Moves the camera on by [seconds].
  void _film(double seconds) {
    final page = _page;
    if (page == null || !_scroll.hasClients) return;
    final view = _view(page);
    _x.to(view.x, seconds);
    _y.to(view.y, seconds);
    _zoom.to(view.zoom, seconds);
    _hand.to(_playing ? 1 : 0, seconds);
    _scroll.jumpTo(_y.at.clamp(0.0, _scroll.position.maxScrollExtent));
    double sway(double pace, double phase) => _hand.at * math.sin(_swayed * pace + phase);
    // Leans into where it goes, ever less the faster: a hard limit would show as a jolt.
    double lean(double speed) => speed / (1 + speed.abs());
    final across = lean(_x.speed), down = lean(_y.speed / _scroll.position.viewportDimension);
    _camera.value = (
      x: _x.at,
      zoom: _zoom.at,
      turn: across * 0.34 + 0.12 * sway(0.47, 0),
      pitch: down * -0.26 + 0.06 * sway(0.39, 2),
      roll: across * -0.07 + 0.03 * sway(0.33, 1),
    );
  }

  @override
  void lyricsChanged() {
    _code = [for (var i = 0; i < words.length; i++) lyricCode(words[i], said: spoken(i))];
    _page?.dispose();
    _page = null;
    _typed.value = _nowhere;
    _completed = null;
    _at(_player!.position);
    _settle();
  }

  /// How much of [line] is typed at [position].
  int _charactersAt(int line, Duration position) {
    var characters = 0;
    for (final t in _code[line]) {
      if (position < t.start) break;
      final text = t.textAt(position);
      if (position >= t.end) {
        characters += text.length;
        continue;
      }
      final part = (position - t.start).inMicroseconds / (t.end - t.start).inMicroseconds;
      return characters + (LayoutPrefs.moves && t.counts.isEmpty ? (text.length * part).ceil() : text.length);
    }
    return characters;
  }

  void _at(Duration heard) {
    final position = _position = heard + _lead;
    final line = lyrics?.lineAt(position) ?? -1;
    final characters = line < 0 ? 0 : _charactersAt(line, position);
    var row = 0;
    if (_page case final page? when line >= 0) {
      row = page.cursor(line, _code[line], characters).row;
    }
    final blinks = LayoutPrefs.moves && (_player?.showsPlaying ?? false);
    final moved = line != _typed.value.line || row != _row;
    final normal = !(_player?.showsPlaying ?? false) || _rests(line, position);
    _row = row;
    _typed.value = (
      line: line,
      characters: characters,
      cursor: !blinks || position.inMilliseconds ~/ 530 % 2 == 0,
      hint: normal || line < 0 || !blinks ? noHint : _hint(line, position),
      saved: line >= 0 && _code[line].isNotEmpty && position >= _code[line].last.end,
      normal: normal,
    );
    if (moved && _unlistenFrames == null) WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  /// Whether nothing is sung for a while at [position], so there is nothing to insert: an intro, a break, humming.
  bool _rests(int line, Duration position) {
    bool silent(int i) => _code[i].isEmpty || isHummed(lyrics!.lines[i].text);
    var last = line, next = line + 1;
    while (last >= 0 && silent(last)) {
      last--;
    }
    while (next < _code.length && silent(next)) {
      next++;
    }
    final end = last < 0 ? Duration.zero : _code[last].last.end;
    // Not between any two lines, or it would flicker.
    return position >= end &&
        (next == _code.length || lyrics!.lines[next].time - end >= const Duration(milliseconds: 2500));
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
    _hand.rest(0);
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
    _stop();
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
      leading: widget.leading,
      trailing: widget.trailing,
      child: lyrics == null || !lyrics.synced ? _plain() : _editor(lyrics, colors),
    );
  }

  /// Lyrics without times, as they always show: dark text in a light theme, so on its own colour there.
  Widget _plain() => ColoredBox(
    color: AppColors.light ? AppColors.sink(widget.accent, 0.75) : Colors.transparent,
    child: LyricsView(track: widget.track),
  );

  Widget _editor(Lyrics lyrics, CodeColors colors) {
    final scaler = MediaQuery.textScalerOf(context);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final font = scaler.scale((box.maxWidth * (box.maxWidth < codeNarrow ? 0.052 : 0.036)).clamp(17.0, 44.0));
          var page = _page;
          if (page == null || page.width != box.maxWidth || page.font != font) {
            page?.dispose();
            page = _page = _Page(_code, box.maxWidth, font);
            WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
          }
          final laid = page;
          // Room above the first line and under the last, so each can come to the middle.
          final room = math.max(0.0, (box.maxHeight - laid.rowHeight) / 2);
          final film = ValueListenableBuilder<_Camera>(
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
          return Stack(
            fit: StackFit.expand,
            children: [
              _SpokenLines(lines: lyrics.lines, typed: _typed),
              ExcludeSemantics(child: film),
            ],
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
      _spoken.add(line.any((t) => t.said.isNotEmpty));
    }
    var top = 0.0;
    for (final (i, r) in rows.indexed) {
      _tops.add(top);
      top += r.length * stepOf(i);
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
  double get margin => width * (narrow ? 0.045 : 0.075);

  /// A phone's: less beside the code, and a camera that stays further back so a word fits.
  bool get narrow => width < codeNarrow;
  double get near => narrow ? 1.25 : 1.5;
  double get rest => narrow ? 1.0 : 1.12;

  /// How many the longest line number has.
  final int digits;
  late final double character;
  final rows = <List<List<_Run>>>[];
  final _tops = <double>[];

  /// Whether a line has its pronunciation under each row.
  final _spoken = <bool>[];

  double get rowHeight => (font * 1.65).roundToDouble();
  double get gutter => character * (narrow ? digits + 0.8 : digits + 3);

  /// Between the line's number and its code.
  double get gap => character * (narrow ? 0.8 : 1.5);
  double get indent => character * (narrow ? 2 : 4);
  double get saidFont => math.max(11, font * 0.42);

  /// From one row of [line] to the next.
  double stepOf(int line) => _spoken[line] ? rowHeight + saidFont * 0.95 : rowHeight;
  double heightOf(int line) => rows[line].length * stepOf(line);

  /// How far to scroll for [row] of [line] to be in the middle.
  double topOf(int line, int row) => line >= rows.length ? 0 : _tops[line] + row * stepOf(line);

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

/// The lines for a screen reader, as they are sung: the one being sung is read out, those around it can be found. Apart
/// from the page, which the camera moves in every frame: each time all of it was worked out again for the reader.
class _SpokenLines extends StatefulWidget {
  const _SpokenLines({required this.lines, required this.typed});

  final List<LyricLine> lines;
  final ValueNotifier<CodeCursor> typed;

  @override
  State<_SpokenLines> createState() => _SpokenLinesState();
}

class _SpokenLinesState extends State<_SpokenLines> {
  late int _line = widget.typed.value.line;

  @override
  void initState() {
    super.initState();
    widget.typed.addListener(_onTyped);
  }

  void _onTyped() {
    final line = widget.typed.value.line;
    if (line != _line) setState(() => _line = line);
  }

  @override
  void dispose() {
    widget.typed.removeListener(_onTyped);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = _line - 4; i <= _line + 4; i++)
        Expanded(
          child: i < 0 || i >= widget.lines.length
              ? const SizedBox.expand()
              : Semantics(
                  key: ValueKey(i),
                  container: true,
                  label: widget.lines[i].text,
                  liveRegion: i == _line,
                  child: const SizedBox.expand(),
                ),
        ),
    ],
  );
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
    required this.code,
    required this.page,
    required this.colors,
    required this.typed,
    required this.position,
  });

  final int number;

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
    for (final glow in _glows) {
      glow.dispose();
    }
    _cursorGlow.dispose();
    super.dispose();
  }

  static const _past = 0.5;

  /// The light around each row's letters.
  final _glows = <_Glow>[];
  final _cursorGlow = _CursorGlow();

  _Glow _glow(int row) {
    while (_glows.length <= row) {
      _glows.add(_Glow());
    }
    return _glows[row];
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page, colors = widget.colors;
    final active = _shown.line == widget.number;
    final rows = page.rows[widget.number];
    final step = page.stepOf(widget.number);
    // Not typed yet: its place is kept.
    if (_shown.line < widget.number) return const SizedBox.expand();
    final glows = active && !LayoutPrefs.lightweight;
    // How many of the screen's pixels one of the page's is: the camera is near while the song plays, back while not.
    final near = glows
        ? MediaQuery.devicePixelRatioOf(context) * (PlayerScope.read(context).showsPlaying ? page.near : 1)
        : 1.0;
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

    List<TextSpan> row(List<_Run> runs) => [
      for (final r in runs)
        ..._spans(
          texts[r.token],
          r.from,
          math.min(r.to, texts[r.token].length),
          starts[r.token],
          colors[widget.code[r.token].kind],
          active: active,
          wrong: error != null && r.token >= wrongFrom,
        ),
    ];

    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (cursor != null)
            Positioned(
              left: -page.margin * 3,
              right: -page.margin * 3,
              top: 0,
              height: (cursor.row + 1) * step,
              child: ColoredBox(color: colors[CodeKind.call].withValues(alpha: 0.09)),
            ),
          Positioned(
            left: page.margin,
            width: page.gutter - page.gap,
            height: page.rowHeight,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${widget.number + 1}',
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: page.style.copyWith(
                  fontSize: page.font * 0.7,
                  // No room for the error's sign there: the number turns red.
                  color: page.narrow && error != null
                      ? codeError
                      : colors[CodeKind.comment].withValues(alpha: active ? 1 : _past),
                ),
              ),
            ),
          ),
          if (error != null && !page.narrow)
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
              top: cursor.row * step,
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
                      // A phone says it in the command line.
                      if (error != null && !page.narrow)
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
          if (glows)
            for (final (i, runs) in rows.indexed)
              Positioned(
                left: page.startOf(i),
                top: i * step,
                height: page.rowHeight,
                width: page.width,
                child: CustomPaint(
                  painter: _GlowPainter(
                    _glow(i),
                    [for (final span in row(runs)) (span.text!, span.style!.color!)],
                    page.style,
                    near,
                  ),
                ),
              ),
          for (final (i, runs) in rows.indexed)
            Positioned(
              left: page.startOf(i),
              right: 0,
              top: i * step,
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
          for (final (i, runs) in rows.indexed) ..._said(i, runs, starts, step, active: active),
          if (cursor != null && hint.names.isNotEmpty)
            Positioned(
              left: math.max(
                0,
                math.min(
                  cursor.x - page.character * 2,
                  page.width - page.margin - _Completions.widthOf(hint.names, page),
                ),
              ),
              top: (cursor.row + 1) * step + page.font * 0.15,
              width: math.min(page.width, _Completions.widthOf(hint.names, page)),
              child: _Completions(names: hint.names, page: page, colors: colors),
            ),
          if (cursor != null && _shown.cursor)
            Positioned(
              left: cursor.x,
              top: cursor.row * step + page.rowHeight * 0.14,
              // A block in Normal mode, a bar in Insert.
              width: _shown.normal ? page.character : math.max(2, page.font * 0.1),
              height: page.rowHeight * 0.72,
              child: glows
                  ? CustomPaint(painter: _CursorPainter(_cursorGlow, colors[CodeKind.call], page.font))
                  : const ColoredBox(color: Colors.white),
            ),
        ],
      ),
    );
  }

  /// How the words in [row] are said, each small under its word and typed along with it.
  Iterable<Widget> _said(int row, List<_Run> runs, List<int> starts, double step, {required bool active}) sync* {
    final page = widget.page;
    final places = <({CodeToken token, int start, double x})>[];
    var x = page.startOf(row);
    for (final r in runs) {
      final t = widget.code[r.token];
      if (t.said.isNotEmpty && r.from == 0) places.add((token: t, start: starts[r.token], x: x));
      x += page.measure(t.text.substring(r.from, r.to));
    }
    for (final (i, p) in places.indexed) {
      final typed = active ? ((_shown.characters - p.start) / p.token.text.length).clamp(0.0, 1.0) : 1.0;
      if (typed == 0) continue;
      final end = i + 1 < places.length ? places[i + 1].x - page.character * 0.3 : page.width;
      yield Positioned(
        left: p.x,
        width: math.max(page.character, end - p.x),
        top: row * step + page.rowHeight * 0.9,
        height: page.saidFont * 1.2,
        // Smaller where the next word is too near.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: p.token.said.substring(0, (p.token.said.length * typed).ceil())),
                // Its room is kept, so its size is the same from the first letter on.
                TextSpan(
                  text: p.token.said.substring((p.token.said.length * typed).ceil()),
                  style: const TextStyle(color: Colors.transparent),
                ),
              ],
            ),
            maxLines: 1,
            softWrap: false,
            textScaler: TextScaler.noScaling,
            textDirection: TextDirection.ltr,
            style: page.style.copyWith(
              fontSize: page.saidFont,
              color: widget.colors[CodeKind.plain].withValues(alpha: active ? 0.85 : _past * 0.9),
            ),
          ),
        ),
      );
    }
  }

  /// [text] from [from] to [to], which starts [offset] characters into the line, as far as it is typed.
  Iterable<TextSpan> _spans(
    String text,
    int from,
    int to,
    int offset,
    Color color, {
    required bool active,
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
      ),
    );
  }
}

/// The light around a row's letters as a picture, made again only when a letter is typed: blurred anew in every frame
/// the camera moves, it was a third of the graphics card's work here.
class _Glow {
  ui.Image? _picture;
  List<(String, Color)> _of = const [];
  double _font = 0, _near = 0;

  /// A blur has no detail to lose at half the size, even with the camera near.
  static const _scale = 0.75;

  /// How far the light reaches past the letters, in type sizes.
  static const _reach = 1.2;

  void paint(Canvas canvas, Size size, List<(String, Color)> letters, TextStyle style, double near) {
    final font = style.fontSize!;
    if (font != _font || near != _near || !listEquals(letters, _of)) {
      _picture?.dispose();
      _picture = null;
      _of = letters;
      _font = font;
      _near = near;
      // Text is blurred in the screen's pixels, however it is scaled: as wide there as if it were drawn there.
      final blur = Shadow.convertRadiusToSigma(font * 0.45) * _scale / near;
      if (letters.isEmpty) return;
      final text = TextPainter(
        text: TextSpan(
          style: style,
          children: [
            for (final (text, color) in letters)
              TextSpan(
                text: text,
                style: TextStyle(
                  color: Colors.transparent,
                  shadows: [
                    Shadow(color: color.withValues(alpha: 0.7), blurRadius: math.max(0, (blur - 0.5) / 0.57735)),
                  ],
                ),
              ),
          ],
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final recorder = ui.PictureRecorder();
      final reach = font * _reach;
      text.paint(
        Canvas(recorder)
          ..scale(_scale)
          ..translate(reach, reach),
        Offset(0, (size.height - text.height) / 2),
      );
      final drawn = recorder.endRecording();
      _picture = drawn.toImageSync(
        ((text.width + 2 * reach) * _scale).ceil(),
        ((size.height + 2 * reach) * _scale).ceil(),
      );
      drawn.dispose();
      text.dispose();
    }
    if (_picture case final picture?) {
      canvas
        ..save()
        ..translate(-font * _reach, -font * _reach)
        ..scale(1 / _scale)
        ..drawImage(picture, Offset.zero, Paint()..filterQuality = FilterQuality.low)
        ..restore();
    }
  }

  void dispose() => _picture?.dispose();
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.glow, this.letters, this.style, this.near);

  final _Glow glow;
  final List<(String, Color)> letters;
  final TextStyle style;
  final double near;

  @override
  void paint(Canvas canvas, Size size) => glow.paint(canvas, size, letters, style, near);

  @override
  bool shouldRepaint(_GlowPainter old) => !listEquals(old.letters, letters) || old.style != style || old.near != near;
}

/// The light around the cursor, as a picture for the same reason.
class _CursorGlow {
  ui.Image? _picture;
  (Size, Color, double)? _of;

  static const _scale = 0.75;

  void paint(Canvas canvas, Size size, Color color, double font) {
    final reach = font * 1.5;
    if (_of != (size, color, font)) {
      _of = (size, color, font);
      _picture?.dispose();
      final light = BoxShadow(color: color.withValues(alpha: 0.9), blurRadius: font * 0.7, spreadRadius: font * 0.06);
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..scale(_scale)
        ..drawRect((Offset(reach, reach) & size).inflate(light.spreadRadius), light.toPaint());
      final drawn = recorder.endRecording();
      _picture = drawn.toImageSync(
        ((size.width + 2 * reach) * _scale).ceil(),
        ((size.height + 2 * reach) * _scale).ceil(),
      );
      drawn.dispose();
    }
    canvas
      ..save()
      ..translate(-reach, -reach)
      ..scale(1 / _scale)
      ..drawImage(_picture!, Offset.zero, Paint()..filterQuality = FilterQuality.low)
      ..restore()
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white);
  }

  void dispose() => _picture?.dispose();
}

class _CursorPainter extends CustomPainter {
  const _CursorPainter(this.glow, this.color, this.font);

  final _CursorGlow glow;
  final Color color;
  final double font;

  @override
  void paint(Canvas canvas, Size size) => glow.paint(canvas, size, color, font);

  @override
  bool shouldRepaint(_CursorPainter old) => old.color != color || old.font != font;
}
