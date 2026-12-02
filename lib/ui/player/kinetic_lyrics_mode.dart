import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart';

/// Kinetic Motion Graphics Lyrics:
/// - When a lyric line has real **word-by-word** timing (`line.words.isNotEmpty`),
///   each word animates in on its exact `start`/`end` timestamp with kinetic
///   typography choreography (slam, split, bounce, swing, spotlight).
/// - When a song does **not** have word-by-word timing, it gracefully falls back
///   to clean, calm standard synced lyrics.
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

class _KineticLyricsModeState extends State<KineticLyricsMode> with SingleTickerProviderStateMixin {
  late final AnimationController _lineAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  List<LyricLine> _lines = const [];
  List<LineExtras>? _extras;
  bool _asked = false;
  int _gen = 0;
  int _index = -1;
  StreamSubscription<Duration>? _ticks;
  String? _for;

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_onRomChanged);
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
    var i = -1;
    for (var n = 0; n < _lines.length && _lines[n].time <= pos; n++) {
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
    _lineAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);

    if (_lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.track.artist} · ${tr.lyrics}',
              style: TextStyle(fontSize: 13.5, color: Colors.white.withValues(alpha: 0.62)),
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

    // Non word-by-word tracks: calm, clean standard synced lyrics (no forced motion graphics).
    if (!hasWordByWord) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.embedded ? 20 : 56, vertical: 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 340),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, 0.16), end: Offset.zero).animate(anim),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey('plain-lyric-$idx'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: widget.embedded ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Text(
                  currentLine.text.trim(),
                  textAlign: widget.embedded ? TextAlign.left : TextAlign.center,
                  style: TextStyle(
                    fontSize: widget.embedded ? 26 : 38,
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
                    textAlign: widget.embedded ? TextAlign.left : TextAlign.center,
                    style: TextStyle(
                      fontSize: widget.embedded ? 13.5 : 16,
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
                    textAlign: widget.embedded ? TextAlign.left : TextAlign.center,
                    style: TextStyle(
                      fontSize: widget.embedded ? 17 : 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.36),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // Word-by-word timed lyrics: true millisecond-accurate Kinetic Motion Graphics!
    final words = currentLine.words;
    final styleIndex = idx % 4;
    final heroWord = words.reduce((a, b) => a.text.trim().length >= b.text.trim().length ? a : b).text.trim();

    return StreamBuilder<Duration>(
      stream: c.smoothPosition(),
      initialData: c.position,
      builder: (context, snap) {
        final pos = snap.data ?? c.position;
        final posMs = pos.inMilliseconds;

        return AnimatedBuilder(
          animation: _lineAnim,
          builder: (context, _) {
            final t = Curves.easeOutQuart.transform(_lineAnim.value);
            final tilt = (1.0 - t) * (idx.isEven ? -0.04 : 0.04);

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
                Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: widget.embedded ? 18 : 56, vertical: 16),
                    child: Transform.rotate(
                      angle: tilt,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: widget.embedded ? CrossAxisAlignment.start : CrossAxisAlignment.center,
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
                                  posMs: posMs,
                                  styleIndex: styleIndex,
                                  embedded: widget.embedded,
                                  isHero: w.text.trim() == heroWord && words.length > 2,
                                  accent: widget.accent,
                                ),
                            ],
                          ),
                          if (rom != null && rom.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Text(
                              rom,
                              textAlign: widget.embedded ? TextAlign.left : TextAlign.center,
                              style: TextStyle(
                                fontSize: widget.embedded ? 13 : 15.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                          if (!widget.embedded && nextText.isNotEmpty) ...[
                            const SizedBox(height: 26),
                            Text(
                              nextText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.40),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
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
    final endMs = math.max(startMs + 160, word.end.inMilliseconds);
    final enterMs = 240.0;
    final localT = ((posMs - startMs) / enterMs).clamp(0.0, 1.0);
    final isSung = posMs >= startMs;
    final isActive = posMs >= startMs && posMs <= endMs + 80;
    final spring = Curves.easeOutBack.transform(localT);
    final smooth = Curves.easeOutCubic.transform(localT);

    final (dx, dy, scale, rot) = !isSung
        ? (0.0, 12.0, 0.88, 0.0)
        : switch (styleIndex) {
            0 => (0.0, (1.0 - smooth) * 16.0, 1.32 - 0.32 * spring, 0.0),
            1 => ((wordIndex.isEven ? -1 : 1) * (1.0 - smooth) * 28.0, 0.0, 0.90 + 0.10 * spring, 0.0),
            2 => (0.0, (1.0 - spring) * 26.0, 0.84 + 0.16 * spring, (1.0 - smooth) * 0.05),
            _ => ((1.0 - smooth) * -18.0, (1.0 - smooth) * 14.0, 0.88 + 0.12 * spring, (1.0 - smooth) * -0.05),
          };

    final baseSize = embedded ? (isHero ? 36.0 : 28.0) : (isHero ? 60.0 : 44.0);
    final textColor = !isSung
        ? Colors.white.withValues(alpha: 0.22)
        : isHero
        ? Color.lerp(Colors.white, accent, 0.34)!
        : Colors.white;

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(dx, dy, 0.0, 1.0)
        ..rotateZ(rot)
        ..scaleByDouble(scale * (isActive ? 1.07 : 1.0), scale * (isActive ? 1.07 : 1.0), 1.0, 1.0),
      child: Text(
        word.text.trim(),
        style: TextStyle(
          fontSize: baseSize,
          height: 1.08,
          fontWeight: isHero ? FontWeight.w900 : FontWeight.w800,
          letterSpacing: isHero ? -1.4 : -0.6,
          color: textColor,
          shadows: [
            if (isActive)
              Shadow(color: accent.withValues(alpha: 0.65), blurRadius: embedded ? 16 : 24),
          ],
        ),
      ),
    );
  }
}
