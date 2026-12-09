import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../widgets/controls.dart';
import '../widgets/kinetic_motion.dart';

/// Kinetic Motion Graphics Lyrics:
/// - Uses a 60/120fps [Ticker] synced to playback position for ultra-smooth,
///   butter-fluid word-by-word kinetic motion graphics when `line.words` has
///   real per-word timestamps.
/// - Gracefully falls back to calm, left-anchored standard synced lyrics when
///   a track does not have word-by-word timing.
/// How faint Crescent's next line is as it waits under the current one, in its last moments.
@visibleForTesting
const crescentPreviewOpacity = 0.22;

class KineticLyricsMode extends StatefulWidget {
  const KineticLyricsMode({
    super.key,
    required this.track,
    required this.accent,
    this.embedded = false,
    this.compact = false,
  });

  final Track track;
  final Color accent;

  /// True when embedded right beside the cover inside [DesktopCardDeckMode] or [ArcWavePlayer].
  final bool embedded;

  /// Compact typography & top-left alignment for mobile Crescent player's lyrics stage.
  final bool compact;

  @override
  State<KineticLyricsMode> createState() => _KineticLyricsModeState();
}

class _KineticLyricsModeState extends State<KineticLyricsMode> with TickerProviderStateMixin {
  static final _trailingSpace = RegExp(r'\s$');

  late final AnimationController _lineAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  VoidCallback? _unlistenFrames;
  PlayerController? _player;
  bool _visible = true;
  int _anchorPosMs = 0;
  DateTime _anchorWall = DateTime.now();
  int _smoothPosMs = 0;

  List<LyricLine> _lines = const [];
  List<List<List<LyricWord>>> _mergedRows = const [];
  List<int> _lineWordEndMs = const [];
  List<LineExtras>? _extras;
  bool _asked = false;
  int _gen = 0;
  int _index = -1;

  /// The line that was showing before [_index], leaving while [_lineAnim] runs (Crescent's compact stage); -1 is the
  /// dots before the first line.
  int? _prevIndex;
  StreamSubscription<Duration>? _ticks;
  String? _for;

  bool get _isRealApp => WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_onRomChanged);
  }

  bool get _wantsFrames {
    if (!_isRealApp || !_visible || !(_player?.showsPlaying ?? false) || _lines.isEmpty) return false;
    final idx = _index;
    if (idx >= 0 && idx < _mergedRows.length && _mergedRows[idx].isNotEmpty) {
      if (_smoothPosMs <= _lineWordEndMs[idx] + 360) return true;
    }
    if (widget.compact) {
      final next = idx + 1 < _lines.length && _lines[idx + 1].text.trim().isNotEmpty ? idx + 1 : null;
      if (next != null) {
        final untilNext = _lines[next].time.inMilliseconds - _smoothPosMs;
        if (untilNext <= 1350 && untilNext >= -100) return true;
      }
    }
    return false;
  }

  void _syncClock() {
    if (_wantsFrames) {
      _unlistenFrames ??= UiBeat.listenFrames(_onFrame);
    } else {
      _unlistenFrames?.call();
      _unlistenFrames = null;
    }
  }

  void _onFrame(Duration _) {
    if (!mounted) return;
    final c = _player ?? PlayerScope.read(context);
    final nextMs = c.showsPlaying ? _anchorPosMs + DateTime.now().difference(_anchorWall).inMilliseconds : _anchorPosMs;
    if ((nextMs - _smoothPosMs).abs() >= 8) {
      setState(() => _smoothPosMs = nextMs);
    }
    _syncClock();
  }

  void _onRomChanged() {
    if (!mounted) return;
    setState(() {});
    _loadExtras();
  }

  void _loadExtras() {
    if (_asked || _lines.isEmpty || !_lines.any((l) => LyricsTranslation.hasNonLatin(l.text))) return;
    _asked = true;
    final gen = _gen;
    LyricsTranslation.of(_lines.map((l) => l.text).toList()).then(
      (extras) {
        if (mounted && gen == _gen) setState(() => _extras = extras);
      },
      onError: (_) {
        if (mounted && gen == _gen) _asked = false;
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    final c = PlayerScope.read(context);
    if (!identical(c, _player)) {
      _player?.removeListener(_syncClock);
      _player = c..addListener(_syncClock);
    }
    _ticks ??= c.lyricsPosition().listen(_at);
    _load();
    _syncClock();
  }

  @override
  void didUpdateWidget(KineticLyricsMode old) {
    super.didUpdateWidget(old);
    _load();
    _syncClock();
  }

  void _cacheRows() {
    _mergedRows = [for (final l in _lines) l.words.isEmpty ? const <List<LyricWord>>[] : _mergeSyllableRows(l.words)];
    _lineWordEndMs = [
      for (final rows in _mergedRows)
        rows.isEmpty
            ? 0
            : rows.fold<int>(
                0,
                (best, r) => r.fold<int>(
                  best,
                  (m, w) => math.max(m, math.max(w.start.inMilliseconds + 180, w.end.inMilliseconds)),
                ),
              ),
    ];
  }

  void _load() {
    final track = widget.track;
    if (track.id == _for) return;
    _for = track.id;
    _gen++;
    _asked = false;
    _extras = null;
    _lines = LyricsService.loaded(track)?.lines ?? const [];
    _cacheRows();
    _index = -1;
    _prevIndex = null;
    // Settled, so the dots before the first line show at once.
    _lineAnim.value = 1;
    _at(PlayerScope.read(context).position);
    _loadExtras();
    LyricsService.forPlayback(track, null).then((l) {
      if (!mounted || _for != track.id) return;
      setState(() {
        _lines = l.lines;
        _cacheRows();
      });
      _at(PlayerScope.read(context).position);
      _loadExtras();
    }, onError: (_) {});
  }

  void _at(Duration pos) {
    // +120ms lookahead compensates for audio output buffer latency so lines & words land right on the beat.
    final adjusted = pos + const Duration(milliseconds: 120);
    _anchorPosMs = adjusted.inMilliseconds;
    _anchorWall = DateTime.now();
    _smoothPosMs = _anchorPosMs;
    var i = -1;
    for (var n = 0; n < _lines.length && _lines[n].time <= adjusted; n++) {
      i = n;
    }
    if (i != _index) {
      setState(() {
        _prevIndex = _index;
        _index = i;
      });
      _lineAnim.forward(from: 0);
    } else if (_unlistenFrames == null) {
      // No frame listener active (tests, or just entering a preview window): update from position ticks.
      setState(() {});
    }
    _syncClock();
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_onRomChanged);
    _player?.removeListener(_syncClock);
    _ticks?.cancel();
    _unlistenFrames?.call();
    _unlistenFrames = null;
    _lineAnim.dispose();
    super.dispose();
  }

  /// Combines consecutive syllable-timed [LyricWord]s that lack trailing whitespace
  /// into complete words, while preserving explicit `\n` line breaks as separate rows
  /// so top lines finish animating before bottom lines start.
  static List<List<LyricWord>> _mergeSyllableRows(List<LyricWord> raw) {
    if (raw.isEmpty) return const [];
    final rows = <List<LyricWord>>[];
    var currentRow = <LyricWord>[];
    final buf = StringBuffer();
    Duration? start;
    var end = Duration.zero;

    void flushWord() {
      if (buf.isNotEmpty && start != null) {
        final combined = buf.toString().trim();
        if (combined.isNotEmpty) {
          currentRow.add(LyricWord(start!, end, combined));
        }
      }
      buf.clear();
      start = null;
      end = Duration.zero;
    }

    void flushRow() {
      flushWord();
      if (currentRow.isNotEmpty) {
        rows.add(currentRow);
        currentRow = <LyricWord>[];
      }
    }

    for (final w in raw) {
      if (w.text.isEmpty) continue;
      if (w.text.contains('\n')) {
        final parts = w.text.split('\n');
        for (var p = 0; p < parts.length; p++) {
          final part = parts[p];
          if (part.isNotEmpty) {
            start ??= w.start;
            end = w.end > end ? w.end : end;
            buf.write(part);
            if (_trailingSpace.hasMatch(part)) flushWord();
          }
          if (p < parts.length - 1) flushRow();
        }
        continue;
      }
      start ??= w.start;
      end = w.end > end ? w.end : end;
      buf.write(w.text);
      if (_trailingSpace.hasMatch(w.text)) flushWord();
    }
    flushRow();
    return rows.isEmpty ? [raw] : rows;
  }

  /// Splits plain lyric text into explicit `\n` rows so each row animates sequentially top-to-bottom.
  static List<String> _splitLines(String text) {
    final lines = text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return lines.isEmpty ? [text.trim()] : lines;
  }

  /// One line for Crescent's stage: its words (lit one by one when timed) and its romanization under it.
  Widget _compactLine(int i) {
    final line = _lines[i];
    final rom = i < (_extras?.length ?? 0) ? _extras![i].romanized?.trim() : null;
    final rows = _mergedRows[i];
    return Column(
      key: ValueKey('crescent-line-$i'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rows.isEmpty)
          Text(
            line.text.trim(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              height: 1.24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: Colors.white,
            ),
          )
        else
          for (var r = 0; r < rows.length; r++) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final (n, w) in rows[r].indexed)
                  _TimedKineticWord(
                    word: w,
                    wordIndex: n,
                    posMs: _smoothPosMs,
                    styleIndex: 0,
                    embedded: true,
                    compact: true,
                    isHero: false,
                    accent: widget.accent,
                  ),
              ],
            ),
            if (r < rows.length - 1) const SizedBox(height: 4),
          ],
        if (rom != null && rom.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            rom,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.72)),
          ),
        ],
      ],
    );
  }

  /// Line [i] on Crescent's stage, or the typing dots before the first line (-1) and on a line with no words.
  Widget _compactSlot(int i, {required bool moving}) => i < 0 || _lines[i].text.trim().isEmpty
      ? _TypingDots(key: ValueKey('crescent-dots-$i'), moving: moving)
      : _compactLine(i);

  /// [child] at [opacity], blurred by [blur] and shifted down by [dy]; the blur only when it shows.
  static Widget _veiled(Widget child, {required double opacity, double blur = 0, double dy = 0}) =>
      kineticVeil(child, opacity: opacity, blur: blur, dy: dy);

  /// Crescent: one line at a time. The line that ends blurs and fades out upward as the next rises in from below,
  /// sharpening as it settles; just before that, the next line already waits under it, faint and blurred.
  /// Reduced motion crossfades only; Lightweight skips the blur.
  Widget _compactStage(int idx) {
    final motion = LayoutPrefs.effectiveMotion;
    final moving = motion == Motion.full;
    final blurs = moving && !LayoutPrefs.lightweight;
    final next = idx + 1 < _lines.length && _lines[idx + 1].text.trim().isNotEmpty ? idx + 1 : null;
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _lineAnim,
            builder: (context, _) {
              final t = motion == Motion.off ? 1.0 : Curves.easeOutCubic.transform(_lineAnim.value);
              final prev = _prevIndex;
              final untilNext = next == null ? null : _lines[next].time.inMilliseconds - _smoothPosMs;
              // Shows over the last 1.2 s of the line, after the current one has settled.
              final waiting = untilNext == null ? 0.0 : (1 - untilNext / 1200).clamp(0.0, 1.0) * t;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (prev != null && prev != idx && t < 1)
                        _veiled(
                          _compactSlot(prev, moving: motion != Motion.off),
                          opacity: 1 - t,
                          blur: blurs ? 6 * t : 0,
                          dy: moving ? -22 * t : 0,
                        ),
                      _veiled(
                        _compactSlot(idx, moving: motion != Motion.off),
                        opacity: t,
                        blur: blurs ? 6 * (1 - t) : 0,
                        dy: moving ? 22 * (1 - t) : 0,
                      ),
                    ],
                  ),
                  if (next != null) ...[
                    const SizedBox(height: 12),
                    _veiled(_compactLine(next), opacity: crescentPreviewOpacity * waiting, blur: blurs ? 3 : 0),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final align = compact ? Alignment.topLeft : (widget.embedded ? Alignment.centerLeft : Alignment.center);
    final cross = (widget.embedded || compact) ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = (widget.embedded || compact) ? TextAlign.left : TextAlign.center;
    final pad = compact
        ? const EdgeInsets.only(top: 6)
        : EdgeInsets.symmetric(horizontal: widget.embedded ? 8 : 56, vertical: 16);

    if (_lines.isEmpty) {
      if (compact) {
        return Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              tr.lyrics,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.32)),
            ),
          ),
        );
      }
      return Align(
        alignment: align,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: cross,
          children: [
            if (!widget.embedded) ...[Artwork(track: widget.track, size: 112, radius: 22), const SizedBox(height: 18)],
            Text(
              widget.track.title,
              style: TextStyle(fontSize: widget.embedded ? 20 : 28, fontWeight: FontWeight.w800, color: Colors.white),
              textAlign: textAlign,
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.track.artist} · ${tr.lyrics}',
              style: TextStyle(fontSize: 13.5, color: Colors.white.withValues(alpha: 0.62)),
              textAlign: textAlign,
            ),
          ],
        ),
      );
    }

    if (compact) return _compactStage(_index);
    final idx = _index < 0 ? 0 : _index;
    final currentLine = _lines[idx];
    final nextText = idx + 1 < _lines.length ? _lines[idx + 1].text.trim().replaceAll('\n', ' ') : '';
    final rom = (idx >= 0 && idx < (_extras?.length ?? 0)) ? _extras![idx].romanized?.trim() : null;
    final hasWordByWord = currentLine.words.isNotEmpty;

    // Non word-by-word tracks: sequential top-to-bottom kinetic entrance (top row finishes before bottom row!).
    if (!hasWordByWord) {
      final subLines = _splitLines(currentLine.text);
      final rowCount = subLines.length;
      return Align(
        alignment: align,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: pad,
            child: AnimatedBuilder(
              animation: _lineAnim,
              builder: (context, _) {
                final v = _lineAnim.value;
                return Column(
                  key: ValueKey('plain-lyric-$idx'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: cross,
                  children: [
                    for (var r = 0; r < rowCount; r++) ...[
                      Builder(
                        builder: (context) {
                          // Stagger each \n line sequentially: top line finishes before bottom line starts.
                          final seg = 1.0 / math.max(1, rowCount);
                          final start = (r * seg * 0.72).clamp(0.0, 0.72);
                          final end = (start + math.max(0.42, seg)).clamp(start + 0.1, 1.0);
                          final localT = ((v - start) / (end - start)).clamp(0.0, 1.0);
                          final eased = Curves.easeOutQuart.transform(localT);
                          return Opacity(
                            opacity: eased,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - eased) * 14.0),
                              child: Text(
                                subLines[r],
                                textAlign: textAlign,
                                maxLines: rowCount > 1 ? 2 : 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 22 : (widget.embedded ? 27 : 38),
                                  height: 1.24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (r < rowCount - 1) const SizedBox(height: 4),
                    ],
                    if (rom != null && rom.isNotEmpty) ...[
                      SizedBox(height: compact ? 8 : 10),
                      Builder(
                        builder: (context) {
                          // Romanization enters gently after the main line finishes.
                          final romT = Curves.easeOutCubic.transform(((v - 0.45) / 0.55).clamp(0.0, 1.0));
                          return Opacity(
                            opacity: romT,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - romT) * 8.0),
                              child: Text(
                                rom,
                                textAlign: textAlign,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 12.5 : (widget.embedded ? 14 : 16),
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    if (nextText.isNotEmpty) ...[
                      SizedBox(height: compact ? 10 : 12),
                      Text(
                        nextText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: textAlign,
                        style: TextStyle(
                          fontSize: compact ? 15 : (widget.embedded ? 17.5 : 22),
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.36),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      );
    }

    // Word-by-word timed lyrics: 60/120fps butter-smooth Kinetic Motion Graphics!
    // Preserve explicit \n breaks as distinct rows so top rows complete before bottom rows begin.
    final wordRows = _mergedRows[idx];
    final allWords = [for (final r in wordRows) ...r];
    final styleIndex = idx % 4;
    final heroWord = allWords.reduce((a, b) => a.text.trim().length >= b.text.trim().length ? a : b).text.trim();

    return AnimatedBuilder(
      animation: _lineAnim,
      builder: (context, _) {
        final t = Curves.easeOutExpo.transform(_lineAnim.value);
        final tilt = (widget.embedded || compact) ? 0.0 : (1.0 - t) * (idx.isEven ? -0.032 : 0.032);
        var runningWordIndex = 0;

        return Stack(
          fit: StackFit.expand,
          children: [
            if (!widget.embedded && !compact && heroWord.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      heroWord.toUpperCase(),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        fontSize: 156,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -5,
                        color: Colors.white.withValues(alpha: 0.045),
                      ),
                    ),
                  ),
                ),
              ),
            Align(
              alignment: align,
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: pad,
                  child: Transform.rotate(
                    angle: tilt,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: cross,
                      children: [
                        for (var r = 0; r < wordRows.length; r++) ...[
                          Wrap(
                            alignment: (widget.embedded || compact) ? WrapAlignment.start : WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: compact ? 6 : (widget.embedded ? 8 : 14),
                            runSpacing: compact ? 2 : (widget.embedded ? 4 : 8),
                            children: [
                              for (final w in wordRows[r])
                                _TimedKineticWord(
                                  word: w,
                                  wordIndex: runningWordIndex++,
                                  posMs: _smoothPosMs,
                                  styleIndex: styleIndex,
                                  embedded: widget.embedded || compact,
                                  compact: compact,
                                  isHero: w.text.trim() == heroWord && allWords.length > 2,
                                  accent: widget.accent,
                                ),
                            ],
                          ),
                          if (r < wordRows.length - 1) SizedBox(height: compact ? 4 : 8),
                        ],
                        if (rom != null && rom.isNotEmpty) ...[
                          SizedBox(height: compact ? 8 : 12),
                          Text(
                            rom,
                            textAlign: textAlign,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 12.5 : (widget.embedded ? 13.5 : 15.5),
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                        if (nextText.isNotEmpty) ...[
                          SizedBox(height: compact ? 10 : (widget.embedded ? 14 : 24)),
                          Text(
                            nextText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: textAlign,
                            style: TextStyle(
                              fontSize: compact ? 14.5 : (widget.embedded ? 16.5 : 18),
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.36),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TimedKineticWord extends StatelessWidget {
  const _TimedKineticWord({
    required this.word,
    required this.wordIndex,
    required this.posMs,
    required this.styleIndex,
    required this.embedded,
    this.compact = false,
    required this.isHero,
    required this.accent,
  });

  final LyricWord word;
  final int wordIndex;
  final int posMs;
  final int styleIndex;
  final bool embedded;
  final bool compact;
  final bool isHero;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    // Snappy 150ms entrance ramp with +120ms lookahead from _smoothPosMs so words peak right on the beat.
    final (enter: rawEnter, active: activeEnv) = kineticWordEnvelope(
      posMs,
      word.start.inMilliseconds,
      word.end.inMilliseconds,
    );
    final easeOut = Curves.easeOutQuart.transform(rawEnter);
    final overshoot = Curves.easeOutBack.transform(rawEnter);

    final (dx, dy, scale) = compact
        ? (0.0, 0.0, 1.0)
        : switch (styleIndex) {
            0 => (0.0, (1.0 - easeOut) * 14.0, 0.90 + 0.10 * overshoot),
            1 => ((1.0 - easeOut) * (wordIndex.isEven ? -14.0 : 14.0), 0.0, 0.92 + 0.08 * easeOut),
            2 => (0.0, (1.0 - overshoot) * 18.0, 0.88 + 0.12 * overshoot),
            _ => (0.0, (1.0 - easeOut) * 12.0, 0.92 + 0.08 * easeOut),
          };

    final baseSize = compact ? (isHero ? 26.0 : 21.5) : (embedded ? (isHero ? 34.0 : 27.0) : (isHero ? 58.0 : 44.0));
    final alpha = 0.24 + 0.76 * easeOut;
    final textColor = isHero
        ? Color.lerp(Colors.white, accent, 0.34 * easeOut)!.withValues(alpha: alpha)
        : Colors.white.withValues(alpha: alpha);

    final popScale = scale + (compact ? 0.08 : 0.05) * activeEnv;

    return Transform(
      alignment: embedded ? Alignment.centerLeft : Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(dx, dy, 0.0, 1.0)
        ..scaleByDouble(popScale, popScale, 1.0, 1.0),
      child: Text(
        word.text.trim(),
        style: TextStyle(
          fontSize: baseSize,
          height: 1.12,
          fontWeight: isHero ? FontWeight.w900 : FontWeight.w800,
          letterSpacing: isHero ? -1.2 : -0.5,
          color: textColor,
          shadows: [
            if (activeEnv > 0.05)
              Shadow(
                color: accent.withValues(alpha: 0.58 * activeEnv),
                blurRadius: embedded ? 16 : 24,
              ),
          ],
        ),
      ),
    );
  }
}

/// Three dots pulsing one after another, like someone typing: Crescent's stage while the singing hasn't started.
class _TypingDots extends StatefulWidget {
  const _TypingDots({super.key, required this.moving});

  /// False under Motion off: the dots hold still.
  final bool moving;

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.moving) _pulse.repeat();
  }

  @override
  void didUpdateWidget(_TypingDots old) {
    super.didUpdateWidget(old);
    if (widget.moving && !_pulse.isAnimating) _pulse.repeat();
    if (!widget.moving) _pulse.stop();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    // As tall as one line of lyrics, so the stage doesn't jump when the first line arrives.
    height: 27,
    child: AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Builder(
              builder: (context) {
                // Each dot swells in turn, a fifth of the cycle after the one before it.
                final phase = widget.moving ? ((_pulse.value - i * 0.2) % 1.0) : 0.5;
                final lift = math.max(0.0, math.sin(phase * 2 * math.pi));
                return Transform.translate(
                  offset: Offset(0, -3 * lift),
                  child: Transform.scale(
                    scale: 0.8 + 0.25 * lift,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.45 + 0.5 * lift),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}
