import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart';

/// Kinetic Motion Graphics Lyrics:
/// - Uses a 60/120fps [Ticker] synced to playback position for ultra-smooth,
///   butter-fluid word-by-word kinetic motion graphics when `line.words` has
///   real per-word timestamps.
/// - Gracefully falls back to calm, left-anchored standard synced lyrics when
///   a track does not have word-by-word timing.
class KineticLyricsMode extends StatefulWidget {
  const KineticLyricsMode({
    super.key,
    required this.track,
    required this.accent,
    this.embedded = false,
  });

  final Track track;
  final Color accent;

  /// True when embedded right beside the cover inside [DesktopCardDeckMode].
  final bool embedded;

  @override
  State<KineticLyricsMode> createState() => _KineticLyricsModeState();
}

class _KineticLyricsModeState extends State<KineticLyricsMode> with TickerProviderStateMixin {
  late final AnimationController _lineAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  Ticker? _ticker;
  int _anchorPosMs = 0;
  DateTime _anchorWall = DateTime.now();
  int _smoothPosMs = 0;

  List<LyricLine> _lines = const [];
  List<LineExtras>? _extras;
  bool _asked = false;
  int _gen = 0;
  int _index = -1;
  StreamSubscription<Duration>? _ticks;
  String? _for;

  bool get _isRealApp => WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_onRomChanged);
    if (_isRealApp) {
      _ticker = createTicker(_onFrame)..start();
    }
  }

  void _onFrame(Duration _) {
    if (!mounted) return;
    final c = PlayerScope.read(context);
    final nextMs = c.isPlaying
        ? _anchorPosMs + DateTime.now().difference(_anchorWall).inMilliseconds
        : _anchorPosMs;
    if ((nextMs - _smoothPosMs).abs() >= 8) {
      setState(() => _smoothPosMs = nextMs);
    }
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
    _ticks ??= PlayerScope.read(context).lyricsPosition().listen(_at);
    _load();
  }

  @override
  void didUpdateWidget(KineticLyricsMode old) {
    super.didUpdateWidget(old);
    _load();
  }

  void _load() {
    final track = widget.track;
    if (track.id == _for) return;
    _for = track.id;
    _gen++;
    _asked = false;
    _extras = null;
    _lines = LyricsService.loaded(track)?.lines ?? const [];
    _index = -1;
    _at(PlayerScope.read(context).position);
    _loadExtras();
    LyricsService.forPlayback(track, null).then((l) {
      if (!mounted || _for != track.id) return;
      setState(() => _lines = l.lines);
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
      setState(() => _index = i);
      _lineAnim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_onRomChanged);
    _ticks?.cancel();
    _ticker?.dispose();
    _lineAnim.dispose();
    super.dispose();
  }

  /// Combines consecutive syllable-timed [LyricWord]s that lack trailing whitespace
  /// into complete words so Wrap never splits one word into separate syllables.
  static List<LyricWord> _mergeSyllables(List<LyricWord> raw) {
    if (raw.length <= 1) return raw;
    final merged = <LyricWord>[];
    final buf = StringBuffer();
    Duration? start;
    var end = Duration.zero;
    for (final w in raw) {
      if (w.text.isEmpty) continue;
      start ??= w.start;
      end = w.end > end ? w.end : end;
      buf.write(w.text);
      if (RegExp(r'\s$').hasMatch(w.text)) {
        final combined = buf.toString().trim();
        if (combined.isNotEmpty) {
          merged.add(LyricWord(start, end, combined));
        }
        buf.clear();
        start = null;
        end = Duration.zero;
      }
    }
    if (buf.isNotEmpty && start != null) {
      final combined = buf.toString().trim();
      if (combined.isNotEmpty) {
        merged.add(LyricWord(start, end, combined));
      }
    }
    return merged.isEmpty ? raw : merged;
  }

  @override
  Widget build(BuildContext context) {
    final align = widget.embedded ? Alignment.centerLeft : Alignment.center;
    final cross = widget.embedded ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = widget.embedded ? TextAlign.left : TextAlign.center;

    if (_lines.isEmpty) {
      return Align(
        alignment: align,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: cross,
          children: [
            if (!widget.embedded) ...[
              Artwork(track: widget.track, size: 112, radius: 22),
              const SizedBox(height: 18),
            ],
            Text(
              widget.track.title,
              style: TextStyle(
                fontSize: widget.embedded ? 20 : 28,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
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

    final idx = _index < 0 ? 0 : _index;
    final currentLine = _lines[idx];
    final nextText = idx + 1 < _lines.length ? _lines[idx + 1].text.trim() : '';
    final rom = (idx >= 0 && idx < (_extras?.length ?? 0)) ? _extras![idx].romanized?.trim() : null;
    final hasWordByWord = currentLine.words.isNotEmpty;

    // Non word-by-word tracks: calm, consistent left-anchored synced lyrics (never shifts horizontally!).
    if (!hasWordByWord) {
      return Align(
        alignment: align,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.embedded ? 8 : 56, vertical: 16),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 360),
              switchInCurve: Curves.easeOutQuart,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: widget.embedded ? Alignment.centerLeft : Alignment.center,
                children: [...previousChildren, ?currentChild],
              ),
              transitionBuilder: (child, anim) {
                final isIncoming = child.key == ValueKey('plain-lyric-$idx');
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: isIncoming ? const Offset(0, 0.22) : const Offset(0, -0.18),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                );
              },
              child: SizedBox(
                key: ValueKey('plain-lyric-$idx'),
                width: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: cross,
                  children: [
                    Text(
                      currentLine.text.trim(),
                      textAlign: textAlign,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: widget.embedded ? 27 : 38,
                        height: 1.24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                    if (rom != null && rom.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        rom,
                        textAlign: textAlign,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: widget.embedded ? 14 : 16,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                    if (nextText.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        nextText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: textAlign,
                        style: TextStyle(
                          fontSize: widget.embedded ? 17.5 : 22,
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
      );
    }

    // Word-by-word timed lyrics: 60/120fps butter-smooth Kinetic Motion Graphics!
    // Merge syllable-timed tokens that have no trailing whitespace into whole words so
    // a single word is never broken into separate floating syllables.
    final words = _mergeSyllables(currentLine.words);
    final styleIndex = idx % 4;
    final heroWord = words.reduce((a, b) => a.text.trim().length >= b.text.trim().length ? a : b).text.trim();

    return AnimatedBuilder(
      animation: _lineAnim,
      builder: (context, _) {
        final t = Curves.easeOutExpo.transform(_lineAnim.value);
        final tilt = widget.embedded ? 0.0 : (1.0 - t) * (idx.isEven ? -0.032 : 0.032);

        return Stack(
          fit: StackFit.expand,
          children: [
            if (!widget.embedded && heroWord.isNotEmpty)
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
                  padding: EdgeInsets.symmetric(horizontal: widget.embedded ? 8 : 56, vertical: 16),
                  child: Transform.rotate(
                    angle: tilt,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: cross,
                      children: [
                        Wrap(
                          alignment: widget.embedded ? WrapAlignment.start : WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: widget.embedded ? 8 : 14,
                          runSpacing: widget.embedded ? 4 : 8,
                          children: [
                            for (final (wi, w) in words.indexed)
                              _TimedKineticWord(
                                word: w,
                                wordIndex: wi,
                                posMs: _smoothPosMs,
                                styleIndex: styleIndex,
                                embedded: widget.embedded,
                                isHero: w.text.trim() == heroWord && words.length > 2,
                                accent: widget.accent,
                              ),
                          ],
                        ),
                        if (rom != null && rom.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            rom,
                            textAlign: textAlign,
                            style: TextStyle(
                              fontSize: widget.embedded ? 13.5 : 15.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                        if (nextText.isNotEmpty) ...[
                          SizedBox(height: widget.embedded ? 14 : 24),
                          Text(
                            nextText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: textAlign,
                            style: TextStyle(
                              fontSize: widget.embedded ? 16.5 : 18,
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
    required this.isHero,
    required this.accent,
  });

  final LyricWord word;
  final int wordIndex;
  final int posMs;
  final int styleIndex;
  final bool embedded;
  final bool isHero;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final startMs = word.start.inMilliseconds;
    final endMs = math.max(startMs + 180, word.end.inMilliseconds);
    // Snappy 150ms entrance ramp with +120ms lookahead from _smoothPosMs so words peak right on the beat.
    final rawEnter = ((posMs - startMs) / 150.0).clamp(0.0, 1.0);
    final easeOut = Curves.easeOutQuart.transform(rawEnter);
    final overshoot = Curves.easeOutBack.transform(rawEnter);
    // Smooth active glow envelope (fades in at start, gently settles after word end).
    final activeEnv = posMs < startMs
        ? 0.0
        : posMs <= endMs
        ? easeOut
        : (1.0 - ((posMs - endMs) / 320.0).clamp(0.0, 1.0));

    final (dx, dy, scale) = switch (styleIndex) {
      0 => (0.0, (1.0 - easeOut) * 14.0, 0.90 + 0.10 * overshoot),
      1 => ((1.0 - easeOut) * (wordIndex.isEven ? -14.0 : 14.0), 0.0, 0.92 + 0.08 * easeOut),
      2 => (0.0, (1.0 - overshoot) * 18.0, 0.88 + 0.12 * overshoot),
      _ => (0.0, (1.0 - easeOut) * 12.0, 0.92 + 0.08 * easeOut),
    };

    final baseSize = embedded ? (isHero ? 34.0 : 27.0) : (isHero ? 58.0 : 44.0);
    final alpha = 0.24 + 0.76 * easeOut;
    final textColor = isHero
        ? Color.lerp(Colors.white, accent, 0.34 * easeOut)!.withValues(alpha: alpha)
        : Colors.white.withValues(alpha: alpha);

    final popScale = scale + 0.05 * activeEnv;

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
              Shadow(color: accent.withValues(alpha: 0.58 * activeEnv), blurRadius: embedded ? 16 : 24),
          ],
        ),
      ),
    );
  }
}
