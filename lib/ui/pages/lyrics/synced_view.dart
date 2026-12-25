// The timed lyrics: the line that follows the song, and the lines that rebuild only when their place changes.
part of '../lyrics_page.dart';

/// The synced lyrics of the playing song, wired to the player.
class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.track, required this.lyrics});

  final Track track;
  final Lyrics lyrics;

  @override
  State<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<_SyncedLyrics> {
  late final PlayerController _c = PlayerScope.read(context);
  // The person's shift for this song: lyrics a second later are where the song was a second ago.
  late final ValueNotifier<Duration> _shift = LyricsTiming.of(widget.track);
  // Whether the song is playing: the word fill only runs on the frame clock then.
  late final _playing = ValueNotifier<bool>(_c.showsPlaying);

  // The chords over the lines, while Chords is on and once they are found.
  final _chords = ValueNotifier<ChordSheet?>(null);
  final _chordsLoading = ValueNotifier<bool>(false);

  void _onPlayer() {
    if (_playing.value != _c.showsPlaying) _playing.value = _c.showsPlaying;
  }

  Future<void> _loadChords() async {
    if (!Chords.show.value) {
      _chordsLoading.value = false;
      _chords.value = null;
      return;
    }
    _chordsLoading.value = true;
    final sheet = await Chords.forTrack(widget.track, widget.lyrics, streamInput: _c.pcmInputFor(widget.track));
    // None found is an empty sheet, so the lyrics can say so.
    if (mounted && Chords.show.value) {
      _chordsLoading.value = false;
      _chords.value = sheet ?? const ChordSheet.unheard();
      if (sheet != null && sheet.guessed && !sheet.isEmpty) _warnGuessed(context, widget.track, widget.lyrics);
    }
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_onPlayer);
    Chords.show.addListener(_loadChords);
    _chordsChanged.addListener(_loadChords);
    _loadChords();
  }

  @override
  void dispose() {
    _c.removeListener(_onPlayer);
    Chords.show.removeListener(_loadChords);
    _chordsChanged.removeListener(_loadChords);
    _playing.dispose();
    _chords.dispose();
    _chordsLoading.dispose();
    super.dispose();
  }

  late final Stream<Duration> _ticks = _c
      .lyricsPosition()
      .map((p) => p - _shift.value)
      .asBroadcastStream(onListen: (s) => s.resume(), onCancel: (s) => s.pause());

  @override
  Widget build(BuildContext context) => SyncedLyricsView(
    lyrics: widget.lyrics,
    chords: _chords,
    chordsLoading: _chordsLoading,
    onEditChords: () => editChords(context, widget.track, widget.lyrics),
    onRetryChords: _loadChords,
    ticks: _ticks,
    smoothTicks: _ticks,
    playing: _playing,
    position: () => _c.position - _shift.value,
    length: () => _c.currentTrack?.duration ?? _c.duration,
    onSeek: (to) {
      final at = to + _shift.value;
      _c.seek(at.isNegative ? Duration.zero : at);
      if (!_c.isPlaying) _c.play();
    },
    onHold: (i) async {
      final lines = [for (final line in widget.lyrics.lines) line.text];
      if (!ExtraFeature.copyLyrics.enabled) {
        await showLyricCard(
          context,
          track: widget.track,
          lines: lines,
          initial: i,
          timed: widget.lyrics.lines,
          shift: _shift.value,
        );
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      await Clipboard.setData(ClipboardData(text: lines[i]));
      if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(tr.lyricsCopied)));
    },
  );
}

/// Lines that follow [ticks], the current one lit. A line with timed words
/// fills word by word, driven by [smoothTicks] (only that line listens to them).
/// Not selectable: a tap seeks, and nothing else happens on a long press.
class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({
    super.key,
    required this.lyrics,
    this.chords,
    this.chordsLoading,
    this.onEditChords,
    this.onRetryChords,
    required this.ticks,
    required this.smoothTicks,
    this.playing,
    this.position = _zero,
    this.length,
    required this.onSeek,
    this.onHold,
  });

  final Lyrics lyrics;

  /// The chords over the lines, when shown.
  final ValueListenable<ChordSheet?>? chords;

  /// Whether chords are currently being analyzed from audio.
  final ValueListenable<bool>? chordsLoading;

  /// Opens the song's chords to correct them.
  final VoidCallback? onEditChords;

  /// Works the chords out again, after the song's sound could not be read.
  final VoidCallback? onRetryChords;

  /// A line was held (long-pressed, or right-clicked): its card to share.
  final ValueChanged<int>? onHold;

  /// The position a few times a second; the current line changes from it.
  final Stream<Duration> ticks;

  /// The position often enough to glide a word's fill.
  final Stream<Duration> smoothTicks;

  /// Whether the song is playing (the word fill moves only then). Null: always.
  final ValueListenable<bool>? playing;

  /// Where the song is right now, read when the view opens.
  final Duration Function() position;

  /// How long the song is. A position past it is a stale or bogus value
  /// (the last song's, or a stream still buffering): nothing is sung yet.
  final Duration? Function()? length;

  /// A line was tapped.
  final ValueChanged<Duration> onSeek;

  static Duration _zero() => Duration.zero;

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView> with _Extras {
  @override
  Lyrics get lyrics => widget.lyrics;

  late final List<GlobalKey> _keys = [for (final _ in widget.lyrics.lines) GlobalKey()];
  final _scroll = SmoothScrollController();
  StreamSubscription<Duration>? _sub;

  /// The line being sung. Only the line that stops being it and the one that
  /// becomes it rebuild ([_LineSlot]); the column is built once.
  final _at = ValueNotifier<int>(-1);

  /// The position as a line is picked for it; null when it can't be trusted.
  Duration? _trusted(Duration p) {
    final end = widget.length?.call();
    if (p < Duration.zero || (end != null && end > Duration.zero && p > end + const Duration(seconds: 2))) return null;
    return p;
  }

  // A little early: a line should light up as it starts, not after.
  int _lineAt(Duration position) {
    final p = _trusted(position);
    return p == null ? -1 : widget.lyrics.lineAt(p + const Duration(milliseconds: 150));
  }

  @override
  void initState() {
    super.initState();
    _at.value = _lineAt(widget.position());
    _follow(_at.value);
    _sub = widget.ticks.listen((p) {
      final at = _lineAt(p);
      if (at != _at.value && mounted) {
        _at.value = at;
        _follow(at);
      }
    });
    widget.chords?.addListener(_chordsArrived);
    widget.chordsLoading?.addListener(_chordsArrived);
    Chords.transpose.addListener(_chordsArrived);
    Chords.easy.addListener(_chordsArrived);
  }

  void _chordsArrived() => setState(() {});

  List<PlacedChord> chordsFor(int i) {
    final raw = widget.chords?.value?.lines.elementAtOrNull(i) ?? const [];
    if (raw.isEmpty || (Chords.transpose.value == 0 && !Chords.easy.value)) return raw;
    return [for (final (at, name) in raw) (at, Chords.display(name))];
  }

  @override
  void dispose() {
    widget.chords?.removeListener(_chordsArrived);
    widget.chordsLoading?.removeListener(_chordsArrived);
    Chords.transpose.removeListener(_chordsArrived);
    Chords.easy.removeListener(_chordsArrived);
    _sub?.cancel();
    _showBack.dispose();
    _browsing.dispose();
    _at.dispose();
    _scroll.dispose();
    super.dispose();
  }

  int _current = -2;
  double? _viewportHeight;

  /// Follow the current line as it changes. Switched off when the person
  /// scrolls by hand; the "Back to current line" button (or a tap on a line)
  /// switches it on again.
  bool _following = true;

  /// The current line is out of view while not following: shows the button.
  final _showBack = ValueNotifier<bool>(false);

  /// Scrolled by hand: kinetic blur steps aside so every line reads.
  final _browsing = ValueNotifier<bool>(false);

  void _scrollToCurrent({bool animate = true}) {
    final ctx = _current < 0 ? null : _keys[_current].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: animate ? LayoutPrefs.dur(const Duration(milliseconds: 350)) : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  /// Whether the view has been put at the current line once. The first time is a jump: the page is still opening,
  /// and a 350 ms scroll on top of its transition doubled the frames (and the CPU) of opening the lyrics.
  bool _placed = false;

  void _follow(int index) {
    if (index == _current) return;
    _current = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_following) {
        _scrollToCurrent(animate: _placed && PlayingMotion.decorates(WidgetsBinding.instance.lifecycleState));
        _placed = true;
      } else {
        _checkVisible();
      }
    });
  }

  /// Whether the current line is on screen, for the button.
  void _checkVisible() {
    final ro = _current < 0 ? null : _keys[_current].currentContext?.findRenderObject();
    final viewport = ro == null ? null : RenderAbstractViewport.maybeOf(ro);
    if (_following || !_scroll.hasClients || ro == null || viewport == null) {
      _showBack.value = false;
      return;
    }
    final top = viewport.getOffsetToReveal(ro, 0).offset;
    final bottom = viewport.getOffsetToReveal(ro, 1).offset;
    final pixels = _scroll.position.pixels;
    final center = (top + bottom) / 2;
    _showBack.value = (pixels - center).abs() > 24;
  }

  void _pauseFollowing() {
    _following = false;
    _browsing.value = true;
    _checkVisible();
  }

  /// Lines shown: Focused. The previous, the current and the next line, each in a third of the view, so the current
  /// one sits in the middle with room around it. Moving on fades the trio out, then the next one in (a slight rise
  /// with motion on), never both at once.
  Widget _focused(TextStyle? style, Color unsung, double pad) {
    final lines = widget.lyrics.lines;
    final side = style?.copyWith(fontSize: style.fontSize == null ? null : style.fontSize! * 0.8);
    Widget slot(int i, {required bool beside}) => _LineSlot(
      key: ValueKey(i),
      index: i,
      at: _at,
      line: lines[i],
      nextLineTime: i + 1 < lines.length ? lines[i + 1].time : null,
      extra: extraFor(i),
      chords: chordsFor(i),
      style: beside ? side : style,
      unsung: unsung,
      fade: beside ? 0.6 : 1,
      position: widget.position,
      ticks: widget.smoothTicks,
      playing: widget.playing,
      trusted: _trusted,
      onTap: () => widget.onSeek(lines[i].time),
      onHold: widget.onHold == null ? null : () => widget.onHold!(i),
    );
    return ValueListenableBuilder<int>(
      valueListenable: _at,
      builder: (context, at, _) {
        final current = at >= 0 && at < lines.length ? at : null;
        final before = current != null && current > 0 ? current - 1 : null;
        // Before the first line is sung, it waits as the next one.
        final after = current != null ? (current + 1 < lines.length ? current + 1 : null) : (at < 0 ? 0 : null);
        // Calm: the old lines fade out first, then the new ones fade in with a slight rise, so two sets of lines
        // are never on screen at once. Each half has its own soft curve (the old set runs it in reverse).
        final kinetic = LayoutPrefs.instance.kineticLyrics;
        return AnimatedSwitcher(
          duration: LayoutPrefs.dur(Duration(milliseconds: kinetic ? 460 : 640)),
          transitionBuilder: (child, anim) {
            // Kinetic: the old trio blurs and fades out upward while the new one rises in and sharpens, together.
            if (kinetic) {
              final incoming = child.key == ValueKey(at);
              return AnimatedBuilder(
                animation: anim,
                child: RepaintBoundary(child: child),
                builder: (context, child) {
                  final t = Curves.easeOutCubic.transform(anim.value);
                  final moving = LayoutPrefs.moves;
                  return kineticVeil(
                    child!,
                    opacity: t,
                    blur: moving ? 6 * (1 - t) : 0,
                    dy: moving ? (incoming ? 22 : -22) * (1 - t) : 0,
                  );
                },
              );
            }
            final half = CurvedAnimation(
              parent: anim,
              curve: const Interval(0.5, 1, curve: Curves.easeInOutCubic),
            );
            return FadeTransition(
              opacity: half,
              child: LayoutPrefs.moves
                  ? SlideTransition(
                      position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(half),
                      child: child,
                    )
                  : child,
            );
          },
          child: SizedBox.expand(
            key: ValueKey(at),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: before == null ? null : slot(before, beside: true),
                    ),
                  ),
                  Expanded(child: Center(child: current == null ? null : slot(current, beside: false))),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: after == null ? null : slot(after, beside: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _resume() {
    _following = true;
    _browsing.value = false;
    _showBack.value = false;
    _scrollToCurrent();
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.lyrics.lines;
    final style = _lineStyle(context);
    final pad = _sidePad(context);
    final dim = LayoutPrefs.instance.dimUnsungLyrics;
    final unsung = dim ? AppColors.textMuted : AppColors.textPrimary.withValues(alpha: 0.75);
    if (LayoutPrefs.instance.lyricsLines == LyricsLines.focused) return _focused(style, unsung, pad);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is UserScrollNotification && n.direction != ScrollDirection.idle) {
          _pauseFollowing();
        } else if (!_following) {
          _checkVisible();
        }
        return false;
      },
      child: Listener(
        // A mouse wheel isn't a drag; it pauses following too.
        onPointerSignal: (e) {
          if (e is PointerScrollEvent) _pauseFollowing();
        },
        child: LayoutBuilder(
          builder: (context, box) {
            // Half a viewport of breathing room lets the first and last line
            // reach the same center as every line between them.
            final height = box.maxHeight;
            if (_viewportHeight != height) {
              _viewportHeight = height;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _following) _scrollToCurrent(animate: false);
              });
            }
            return Stack(
              children: [
                Positioned.fill(
                  // No scrollbar: the view follows the song, and on a computer each line's scroll showed it and
                  // faded it out again (~25 frames a line, ~10 ms of the main thread each on Linux). The wheel and
                  // a drag still scroll. RIFLAY_LYRICS_SCROLLBAR brings it back.
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(pad, height / 2, pad, height / 2),
                      child: Column(
                        crossAxisAlignment: _centred ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
                        children: [
                          if (widget.chordsLoading?.value == true)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Row(
                                mainAxisAlignment: _centred ? MainAxisAlignment.center : MainAxisAlignment.start,
                                children: [
                                  SizedBox.square(
                                    dimension: 14,
                                    child: ValueListenableBuilder(
                                      valueListenable: Chords.progress,
                                      builder: (context, progress, _) => CircularProgressIndicator(
                                        value: progress,
                                        strokeWidth: 2,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    tr.chordsAnalyzing,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Chords.cancel();
                                      Chords.show.value = false;
                                    },
                                    child: Text(tr.cancel),
                                  ),
                                ],
                              ),
                            )
                          else if (widget.chords?.value case final sheet?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _ChordsControlBanner(
                                sheet: sheet,
                                centred: _centred,
                                onEdit: widget.onEditChords,
                                onRetry: widget.onRetryChords,
                              ),
                            ),
                          if (widget.lyrics.otherVersion)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                tr.lyricsOtherVersion,
                                key: const ValueKey('lyrics-other-version'),
                                textAlign: _textAlign,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
                              ),
                            ),
                          for (var i = 0; i < lines.length; i++)
                            _LineSlot(
                              key: _keys[i],
                              index: i,
                              at: _at,
                              browsing: _browsing,
                              line: lines[i],
                              nextLineTime: i + 1 < lines.length ? lines[i + 1].time : null,
                              extra: extraFor(i),
                              chords: chordsFor(i),
                              style: style,
                              unsung: unsung,
                              position: widget.position,
                              ticks: widget.smoothTicks,
                              playing: widget.playing,
                              trusted: _trusted,
                              onTap: () {
                                _following = true;
                                _browsing.value = false;
                                _showBack.value = false;
                                widget.onSeek(lines[i].time);
                                if (i == _current) _scrollToCurrent();
                              },
                              onHold: widget.onHold == null ? null : () => widget.onHold!(i),
                            ),
                          _Source(widget.lyrics),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 16,
                  child: Center(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _showBack,
                      builder: (context, show, _) => IgnorePointer(
                        ignoring: !show,
                        child: AnimatedOpacity(
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 200)),
                          opacity: show ? 1 : 0,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              backgroundColor: AppColors.menu,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            ),
                            onPressed: _resume,
                            icon: const AppIcon(Icons.my_location_rounded, size: 18),
                            label: Text(tr.backToCurrentLine),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// How many lyric lines were built since start (tests).
@visibleForTesting
int lyricLineBuilds = 0;

/// Where a line is relative to the one being sung.
enum _LinePlace { sung, current, upcoming }

/// One lyric line that follows [at] but rebuilds only when its own place
/// changes (upcoming, current, sung): moving on a line costs two builds, not one per line.
class _LineSlot extends StatefulWidget {
  const _LineSlot({
    super.key,
    required this.index,
    required this.at,
    required this.line,
    this.nextLineTime,
    required this.extra,
    this.chords = const [],
    required this.style,
    required this.unsung,
    required this.position,
    required this.ticks,
    required this.trusted,
    required this.onTap,
    this.onHold,
    this.playing,
    this.fade = 1,
    this.browsing,
  });

  /// Full view only: true while scrolled by hand, which drops the kinetic blur.
  final ValueListenable<bool>? browsing;

  final int index;
  final ValueListenable<bool>? playing;

  /// Multiplies the line's colour opacity (the lines either side of the current one, in Focused).
  final double fade;
  final ValueListenable<int> at;
  final LyricLine line;
  final Duration? nextLineTime;
  final String? extra;
  final List<PlacedChord> chords;
  final TextStyle? style;
  final Color unsung;
  final Duration Function() position;
  final Stream<Duration> ticks;
  final Duration? Function(Duration) trusted;
  final VoidCallback onTap;
  final VoidCallback? onHold;

  @override
  State<_LineSlot> createState() => _LineSlotState();
}

class _LineSlotState extends State<_LineSlot> {
  late _LinePlace _place = _placeAt(widget.at.value);

  /// Kinetic motion: this line's distance from the one being sung, -4 to 4 (0 when off).
  late int _near = _nearAt(widget.at.value);

  int _nearAt(int at) => LayoutPrefs.instance.kineticLyrics ? (widget.index - at).clamp(-4, 4) : 0;

  /// The line sung when this slot last looked, and how many times the song jumped (a seek, more than a line) since:
  /// each jump pulls focus again ([_KineticVeil.refocus]).
  late int _lastAt = widget.at.value;
  int _refocus = 0;

  _LinePlace _placeAt(int at) => widget.index == at
      ? _LinePlace.current
      : widget.index < at
      ? _LinePlace.sung
      : _LinePlace.upcoming;

  @override
  void initState() {
    super.initState();
    widget.at.addListener(_moved);
  }

  @override
  void didUpdateWidget(_LineSlot old) {
    super.didUpdateWidget(old);
    if (!identical(old.at, widget.at)) {
      old.at.removeListener(_moved);
      widget.at.addListener(_moved);
    }
    _place = _placeAt(widget.at.value);
    _near = _nearAt(widget.at.value);
  }

  @override
  void dispose() {
    widget.at.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final at = widget.at.value;
    final jumped = (at - _lastAt).abs() > 1;
    _lastAt = at;
    final place = _placeAt(at);
    final near = _nearAt(at);
    if (place != _place || near != _near) {
      setState(() {
        _place = place;
        _near = near;
        if (jumped) _refocus++;
      });
    }
  }

  Color _faded(Color c) => widget.fade == 1 ? c : c.withValues(alpha: c.a * widget.fade);

  @override
  Widget build(BuildContext context) {
    lyricLineBuilds++;
    final line = widget.line;
    final alignment = switch (line.vocalSide) {
      LyricVocalSide.leading => TextAlign.start,
      LyricVocalSide.trailing => TextAlign.end,
      null => null,
    };
    // Line by line never fills word by word, even where the lyrics have word timings.
    // For regular line-synced LRC (where line.words is empty), estimate word timings up to
    // the next line so the fill glides smoothly and finishes right on time.
    // Kinetic motion never estimates: line-synced lyrics get its line transitions only.
    final kinetic = LayoutPrefs.instance.kineticLyrics;
    final wantWordSync = _place == _LinePlace.current && LayoutPrefs.instance.lyricsSync == LyricsSync.word;
    final words = !wantWordSync
        ? const <LyricWord>[]
        : (line.words.isNotEmpty
              ? line.words
              : (!kinetic && LayoutPrefs.instance.estimateWordSync
                    ? estimateLineWords(line, widget.nextLineTime)
                    : const <LyricWord>[]));
    final timed = wantWordSync && words.isNotEmpty;
    // When `widget.extra` has multiple lines separated by `\n` (e.g. Romanization on line 1
    // + Translation on line 2), only sync the first line (romanization) word-by-word and
    // render subsequent lines (translation) as clean readable text so two stacked rows
    // never sweep left-to-right simultaneously.
    final rawExtraLines = widget.extra == null
        ? const <String>[]
        : [
            for (final part in widget.extra!.split('\n'))
              if (part.trim().isNotEmpty) part,
          ];
    final firstExtraWords = timed && rawExtraLines.isNotEmpty
        ? _syncExtraWords(rawExtraLines.first, words)
        : const <LyricWord>[];
    Widget? extraKaraoke;
    if (firstExtraWords.isNotEmpty) {
      final firstWidget = KaraokeLine(
        kinetic: kinetic,
        words: firstExtraWords,
        textAlign: alignment,
        sungColor: _faded(AppColors.textPrimary),
        position: widget.position,
        ticks: widget.ticks,
        playing: widget.playing,
        trusted: widget.trusted,
      );
      if (rawExtraLines.length == 1) {
        extraKaraoke = firstWidget;
      } else {
        extraKaraoke = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: _centred || alignment == TextAlign.end
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            firstWidget,
            for (final trans in rawExtraLines.skip(1))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  trans,
                  textAlign: alignment,
                  style: TextStyle(color: _faded(AppColors.textPrimary.withValues(alpha: 0.78))),
                ),
              ),
          ],
        );
      }
    }
    final out = _Line(
      text: line.text.isEmpty ? '♪' : line.text,
      alignment: alignment,
      extra: widget.extra,
      chords: widget.chords,
      chordTimes: _place == _LinePlace.current && widget.chords.isNotEmpty
          ? chordTimes(line, widget.nextLineTime, widget.chords)
          : const [],
      position: widget.position,
      ticks: widget.ticks,
      style: widget.style,
      karaoke: timed
          ? KaraokeLine(
              kinetic: kinetic,
              words: words,
              textAlign: alignment,
              sungColor: AppColors.textPrimary,
              position: widget.position,
              ticks: widget.ticks,
              playing: widget.playing,
              trusted: widget.trusted,
            )
          : null,
      extraKaraoke: extraKaraoke,
      color: _faded(switch (_place) {
        _LinePlace.current => timed ? widget.unsung : AppColors.textPrimary,
        _LinePlace.sung => AppColors.textPrimary.withValues(alpha: 0.75),
        _LinePlace.upcoming => widget.unsung,
      }),
      extraColor: timed ? _faded(widget.unsung) : null,
      highlight: _place == _LinePlace.current && widget.fade == 1,
      onTap: widget.onTap,
      onHold: widget.onHold,
    );
    if (!kinetic) return out;
    final browsing = widget.browsing;
    if (browsing == null) return _KineticVeil(near: _near, refocus: _refocus, child: out);
    return ValueListenableBuilder<bool>(
      valueListenable: browsing,
      builder: (context, sharp, child) => _KineticVeil(near: _near, sharp: sharp, refocus: _refocus, child: child!),
      child: out,
    );
  }
}

typedef _Veil = ({double opacity, double blur, double dy});

class _VeilTween extends Tween<_Veil> {
  _VeilTween({super.begin, super.end});

  @override
  _Veil lerp(double t) => (
    opacity: lerpDouble(begin!.opacity, end!.opacity, t)!,
    blur: lerpDouble(begin!.blur, end!.blur, t)!,
    dy: lerpDouble(begin!.dy, end!.dy, t)!,
  );
}

/// Kinetic motion around one line, by its distance [near] from the one being sung: the further a line is, the more it
/// blurs (full motion only), so the sung line is the one sharp line and the song falls off softly around it; lines
/// beyond the fourth share the deepest blur, and off-screen ones are culled by the engine. The line just sung fades
/// out upward as the new one rises in and sharpens. [sharp] (scrolled by hand) drops the blur. Reduced motion fades
/// only; Lightweight has motion off, so it jumps.
class _KineticVeil extends StatelessWidget {
  const _KineticVeil({required this.near, required this.child, this.sharp = false, this.refocus = 0});

  final int near;
  final bool sharp;

  /// Bumped on each seek: the lines start fully blurred and sharpen back, the nearest first, like a focus pull.
  final int refocus;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final moving = LayoutPrefs.moves;
    final _Veil target = (
      opacity: near == 0 ? 1.0 : (near > 0 ? 0.8 : 0.55),
      blur: moving && !sharp && near != 0 ? 1.0 + near.abs() : 0.0,
      dy: moving ? near.sign * 12.0 : 0.0,
    );
    final focusing = refocus > 0 && moving && !sharp;
    return TweenAnimationBuilder<_Veil>(
      // A new key restarts the tween from the blurred start below.
      key: ValueKey(refocus),
      tween: _VeilTween(begin: focusing ? (opacity: target.opacity, blur: 6.0, dy: 0.0) : null, end: target),
      duration: _lineChange(focusing ? 460 + 90 * near.abs() : 460),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => kineticVeil(child!, opacity: v.opacity, blur: v.blur, dy: v.dy),
      child: child,
    );
  }
}

/// Estimates word-by-word [LyricWord] timestamps for a regular line-synced LRC line
/// (where [LyricLine.words] is empty) so it glides smoothly and finishes right as the
/// next line begins, while clamping long instrumental gaps so it never crawls.
List<LyricWord> estimateLineWords(LyricLine line, Duration? nextLineTime) {
  if (line.words.isNotEmpty) return line.words;
  final text = line.text;
  if (text.trim().isEmpty) return const [];

  // Split CJK characters individually (no spaces) and space-delimited scripts by word.
  final tokens = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}][\s\p{P}]*|[^\s\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]+\s*',
    unicode: true,
  ).allMatches(text).map((m) => m.group(0)!).toList();
  if (tokens.isEmpty) return const [];

  final weights = <double>[];
  var totalWeight = 0.0;
  for (final tok in tokens) {
    final trimmed = tok.trim();
    final letters = RegExp(r'[\p{L}\p{N}]', unicode: true).allMatches(trimmed).length;
    var w = (letters > 0 ? letters : trimmed.length).clamp(1, 16).toDouble();
    // Slight natural pause weight after punctuation.
    if (RegExp(r'[,;、]$').hasMatch(trimmed)) {
      w += 1.5;
    } else if (RegExp(r'[.!?。…]$').hasMatch(trimmed)) {
      w += 2.5;
    }
    weights.add(w);
    totalWeight += w;
  }
  if (totalWeight <= 0) return const [];

  final naturalMs = (totalWeight * 165).round().clamp(1200, 7500);
  int spanMs;
  if (nextLineTime != null && nextLineTime > line.time) {
    final availableMs = (nextLineTime - line.time).inMilliseconds;
    // Finish a tiny beat before the next line starts when there's room, and clamp long instrumental gaps.
    final capped = availableMs > naturalMs + 1500 ? naturalMs : availableMs;
    spanMs = capped > 400 ? capped - 60 : capped;
  } else {
    spanMs = naturalMs;
  }
  if (spanMs <= 0) return const [];

  final startUs = line.time.inMicroseconds;
  final spanUs = spanMs * 1000;
  final out = <LyricWord>[];
  var cursor = 0.0;
  for (var i = 0; i < tokens.length; i++) {
    final wStart = startUs + (spanUs * (cursor / totalWeight)).round();
    cursor += weights[i];
    final wEnd = i == tokens.length - 1 ? startUs + spanUs : startUs + (spanUs * (cursor / totalWeight)).round();
    out.add(LyricWord(Duration(microseconds: wStart), Duration(microseconds: wEnd), tokens[i]));
  }
  return out;
}

/// Maps a romanized / secondary line onto the source line's [LyricWord] timestamps so it glides word-by-word in sync.
List<LyricWord> _syncExtraWords(String extra, List<LyricWord> sourceWords) {
  if (extra.trim().isEmpty || sourceWords.isEmpty) return const [];
  final tokens = RegExp(r'\S+\s*').allMatches(extra).map((m) => m.group(0)!).toList();
  if (tokens.isEmpty) return const [];
  if (tokens.length == sourceWords.length) {
    return [for (var i = 0; i < tokens.length; i++) LyricWord(sourceWords[i].start, sourceWords[i].end, tokens[i])];
  }
  final lineStart = sourceWords.first.start.inMicroseconds;
  final lineEnd = sourceWords.last.end.inMicroseconds;
  final span = lineEnd - lineStart;
  if (span <= 0) return const [];
  final totalChars = tokens.fold<int>(0, (sum, t) => sum + math.max(1, t.trim().length));
  var cursor = 0;
  final out = <LyricWord>[];
  for (final token in tokens) {
    final len = math.max(1, token.trim().length);
    final startUs = lineStart + (span * cursor / totalChars).round();
    cursor += len;
    final endUs = lineStart + (span * cursor / totalChars).round();
    out.add(LyricWord(Duration(microseconds: startUs), Duration(microseconds: math.max(startUs + 1, endUs)), token));
  }
  return out;
}

class _Line extends StatefulWidget {
  const _Line({
    required this.text,
    this.extra,
    this.chords = const [],
    this.chordTimes = const [],
    this.position,
    this.ticks,
    required this.style,
    required this.color,
    this.extraColor,
    this.karaoke,
    this.extraKaraoke,
    this.alignment,
    this.highlight = false,
    required this.onTap,
    this.onHold,
  });

  /// The line being sung: on the dark glass, when Layout › Lyrics says so.
  final bool highlight;

  final String text;
  final TextAlign? alignment;

  /// Pronunciation / translation, smaller, under the line.
  final String? extra;

  /// Chords over the line's words.
  final List<PlacedChord> chords;

  /// When each of [chords] comes in, on the line being sung (empty elsewhere: none lit).
  final List<Duration> chordTimes;
  final Duration Function()? position;
  final Stream<Duration>? ticks;
  final TextStyle? style;
  final Color color;

  /// Word-by-word synced karaoke for [extra] (e.g. romanization).
  final Widget? extraKaraoke;

  /// [extra]'s colour, when it isn't [color]: a word-timed line being sung is dim under its fill, but its
  /// pronunciation has no word timings to fill by, so it lights up whole.
  final Color? extraColor;

  /// Stands in for the plain text while a word-timed line is being sung.
  final Widget? karaoke;
  final VoidCallback onTap;
  final VoidCallback? onHold;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  bool _hover = false;

  /// Only a real mouse lights a line it passes over; a stylus or finger can
  /// leave "hovering" stuck on a phone, which lit lines for no reason.
  void _hovered(PointerEvent e, bool on) {
    if (e.kind != PointerDeviceKind.mouse || _hover == on) return;
    setState(() => _hover = on);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (e) => _hovered(e, true),
      onExit: (e) => _hovered(e, false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onHold,
        onSecondaryTap: widget.onHold,
        child: AnimatedSlide(
          offset: widget.highlight ? const Offset(0, -0.04) : Offset.zero,
          duration: _lineChange(360),
          curve: Curves.easeOutCubic,
          child: AnimatedScale(
            scale: widget.highlight ? 1.04 : 0.96,
            alignment: _centred
                ? Alignment.center
                : (widget.alignment == TextAlign.end ? Alignment.centerRight : Alignment.centerLeft),
            duration: _lineChange(380),
            curve: Curves.easeOutBack,
            child: _Glass(
              on: widget.highlight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: _centred || widget.alignment == TextAlign.end
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.start,
                children: [
                  if (widget.chords.isNotEmpty)
                    _ChordRow(
                      chords: widget.chords,
                      times: widget.chordTimes,
                      position: widget.position,
                      ticks: widget.ticks,
                      text: widget.text,
                      style: widget.style,
                      align: widget.alignment ?? _textAlign,
                    ),
                  AnimatedDefaultTextStyle(
                    duration: _lineChange(300),
                    curve: Curves.easeOutCubic,
                    style: (widget.style ?? const TextStyle()).copyWith(
                      color: _hover && widget.karaoke == null ? AppColors.textPrimary : widget.color,
                      shadows: widget.highlight && !LayoutPrefs.lightweight
                          ? [Shadow(color: widget.color.withValues(alpha: 0.38), blurRadius: 18)]
                          : const [],
                    ),
                    child: widget.karaoke ?? Text(widget.text, textAlign: widget.alignment ?? _textAlign),
                  ),
                  if (widget.extra case final extra?)
                    AnimatedDefaultTextStyle(
                      duration: _lineChange(280),
                      curve: Curves.easeOutCubic,
                      style: (_extraStyle(context) ?? const TextStyle()).copyWith(
                        color:
                            (_hover && widget.extraKaraoke == null
                                    ? AppColors.textPrimary
                                    : widget.extraColor ?? widget.color)
                                .withValues(alpha: 0.8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: widget.extraKaraoke ?? Text(extra, textAlign: widget.alignment ?? _textAlign),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A line's pane: dark frosted glass, faint, behind the line being sung, fading in and out as the lines move on.
/// With the highlight off it is only the line's spacing. Every line keeps the pane's inset either way, so the words
/// don't move when it comes.
class _Glass extends StatelessWidget {
  const _Glass({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!LayoutPrefs.instance.highlightLyricLine) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: child);
    }
    const radius = BorderRadius.all(Radius.circular(18));
    final duration = _lineChange(260);
    final pane = AnimatedContainer(
      // The whole row, not just the words' width.
      width: double.infinity,
      duration: duration,
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: on ? 0.2 : 0),
        borderRadius: radius,
        border: Border.all(color: Colors.white.withValues(alpha: on ? 0.07 : 0)),
      ),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      // No blur of what is behind: the lyrics are a layer of their own (LyricsView's fading edges), so all it could
      // reach was the next line's faint light, for a tenth of the view's work on the graphics card.
      child: on && !LayoutPrefs.lightweight ? ClipRRect(borderRadius: radius, child: pane) : pane,
    );
  }
}

/// How long a line takes to change look when the song moves on to the next one. Frugal Balanced on a computer
/// (`LayoutPrefs.frugal`): change the highlight at once to avoid repainting inactive lines during the scroll.
Duration _lineChange(int ms) => LayoutPrefs.frugal ? Duration.zero : LayoutPrefs.dur(Duration(milliseconds: ms));

/// Chords over a line, each over the character it starts on (where the line's first row puts it), or right after the
/// chord before when that would overlap it.
// shortcut: a line wrapped over several rows gets its later chords on the one row above, in order.
class _ChordRow extends StatefulWidget {
  const _ChordRow({
    required this.chords,
    this.times = const [],
    this.position,
    this.ticks,
    required this.text,
    required this.style,
    required this.align,
  });

  final List<PlacedChord> chords;

  /// When each chord comes in; empty when the line is not being sung, so none is lit.
  final List<Duration> times;
  final Duration Function()? position;
  final Stream<Duration>? ticks;
  final String text;
  final TextStyle? style;
  final TextAlign align;

  @override
  State<_ChordRow> createState() => _ChordRowState();
}

class _ChordRowState extends State<_ChordRow> {
  /// The chord playing now (lit), or -1 before the first one comes in.
  int _lit = -1;
  StreamSubscription<Duration>? _sub;

  int _litAt(Duration now) {
    var lit = -1;
    for (var i = 0; i < widget.times.length; i++) {
      if (widget.times[i] <= now) lit = i;
    }
    return lit;
  }

  void _follow() {
    _sub?.cancel();
    _sub = null;
    if (widget.times.isEmpty || widget.ticks == null) {
      _lit = -1;
      return;
    }
    if (widget.position != null) _lit = _litAt(widget.position!());
    // Rebuilds only when another chord comes in, not on every tick.
    _sub = widget.ticks!.listen((now) {
      final lit = _litAt(now);
      if (lit != _lit && mounted) setState(() => _lit = lit);
    });
  }

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_ChordRow old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.times, widget.times) || old.ticks != widget.ticks) _follow();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final chordStyle = base.copyWith(
      fontSize: (base.fontSize ?? 20) * 0.6,
      fontWeight: FontWeight.w700,
      color: AppColors.accent,
      height: 1.2,
    );
    final text = widget.text;
    return LayoutBuilder(
      builder: (context, box) {
        final words = TextPainter(
          text: TextSpan(text: text, style: base),
          textAlign: widget.align,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final children = <Widget>[];
        var next = 0.0;
        for (var i = 0; i < widget.chords.length; i++) {
          final (at, name) = widget.chords[i];
          final lit = i == _lit;
          final label = TextPainter(
            text: TextSpan(text: name, style: chordStyle),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final caret = words.getOffsetForCaret(TextPosition(offset: at.clamp(0, text.length)), Rect.zero);
          var x = caret.dy > 0 ? next : math.max(caret.dx, next);
          x = math.min(x, math.max(0.0, box.maxWidth - label.width));
          children.add(
            Positioned(
              left: x,
              child: GestureDetector(
                onTap: () => _showChordDiagramSheet(context, name),
                // Dim until the song reaches it, lit while it plays.
                child: AnimatedOpacity(
                  duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
                  opacity: lit ? 1 : 0.45,
                  child: AnimatedScale(
                    duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
                    scale: lit ? 1.12 : 1,
                    child: AnimatedContainer(
                      duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: lit ? 0.32 : 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(name, style: chordStyle),
                    ),
                  ),
                ),
              ),
            ),
          );
          next = x + label.width + 14;
          label.dispose();
        }
        final height = (chordStyle.fontSize! * 1.2 + 4) * MediaQuery.textScalerOf(context).scale(1);
        words.dispose();
        return SizedBox(
          height: height,
          width: box.maxWidth,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }
}

/// Compact transpose / capo / Easy / edit bar shown above synced lyrics when Chords is enabled.
class _ChordsControlBanner extends StatelessWidget {
  const _ChordsControlBanner({required this.sheet, required this.centred, this.onEdit, this.onRetry});

  final ChordSheet sheet;
  final bool centred;
  final VoidCallback? onEdit, onRetry;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textMuted);
    if (sheet.unheard) {
      return Wrap(
        alignment: centred ? WrapAlignment.center : WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(tr.chordsUnheard, style: muted),
          if (onRetry != null) TextButton(onPressed: onRetry, child: Text(tr.tryAgain)),
        ],
      );
    }
    if (sheet.isEmpty) {
      return Text(tr.chordsNotFound, textAlign: centred ? TextAlign.center : TextAlign.start, style: muted);
    }
    final shift = Chords.transpose.value;
    final capo = shift == 0 ? 0 : (12 - (shift % 12)) % 12;
    final label = shift == 0
        ? tr.chordsOriginalKey
        : '${shift > 0 ? '+$shift' : '$shift'}${capo > 0 ? ' · ${tr.chordsCapo(capo)}' : ''}';
    final easy = Chords.easy.value;
    final suggested = easy
        ? suggestCapo([
            for (final l in sheet.lines)
              for (final (_, n) in l) n,
          ])
        : 0;
    final chip = Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700);
    Widget pill(String text, VoidCallback? onTap, {bool on = false}) => InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: on ? 0.22 : 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Text(text, style: chip),
      ),
    );
    return Wrap(
      alignment: centred ? WrapAlignment.center : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: shift > -6 ? () => Chords.transpose.value = shift - 1 : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AppIcon(
                    Icons.remove_rounded,
                    size: 15,
                    color: shift > -6 ? AppColors.textPrimary : AppColors.textMuted,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: shift != 0 ? () => Chords.transpose.value = 0 : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(label, style: chip),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: shift < 6 ? () => Chords.transpose.value = shift + 1 : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AppIcon(
                    Icons.add_rounded,
                    size: 15,
                    color: shift < 6 ? AppColors.textPrimary : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        Tooltip(
          message: tr.chordsEasyHint,
          child: pill(tr.chordsEasy, () => Chords.easy.value = !easy, on: easy),
        ),
        if (suggested > 0 && capo != suggested)
          pill(tr.chordsUseCapo(suggested), () => Chords.transpose.value = -suggested),
        if (onEdit != null) pill(tr.chordsEdit, onEdit),
        Text(
          sheet.guessed ? '${tr.chordsGuessedShort} · ${tr.chordsTapForDiagram}' : tr.chordsTapForDiagram,
          style: muted,
        ),
      ],
    );
  }
}

/// Interactive Guitar & Piano chord diagram bottom sheet when a user taps a chord badge.
void _showChordDiagramSheet(BuildContext context, String chordName) {
  final pitches = chordPitchClasses(chordName);
  final notes = chordNoteNames(chordName);
  final voicing = _guitarVoicingFor(chordName);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chordName,
                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(notes.join('  •  '), style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (voicing != null)
                    Column(
                      children: [
                        Text(tr.guitar, style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: 120,
                          height: 132,
                          child: CustomPaint(
                            painter: _GuitarChordPainter(
                              frets: voicing,
                              accent: cs.primary,
                              ink: cs.onSurface,
                              muted: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (pitches.isNotEmpty)
                    Column(
                      children: [
                        Text(tr.piano, style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: 168,
                          height: 92,
                          child: CustomPaint(
                            painter: _PianoChordPainter(
                              pitches: pitches.toSet(),
                              accent: cs.primary,
                              border: cs.outlineVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Standard guitar voicings (6 strings E A D G B e; -1 = muted, 0 = open, >0 = fret).
List<int>? _guitarVoicingFor(String name) {
  final base = name.split('/').first.trim();
  const table = <String, List<int>>{
    'C': [-1, 3, 2, 0, 1, 0],
    'Cm': [-1, 3, 5, 5, 4, 3],
    'C#': [-1, 4, 6, 6, 6, 4],
    'Db': [-1, 4, 6, 6, 6, 4],
    'C#m': [-1, 4, 6, 6, 5, 4],
    'Dbm': [-1, 4, 6, 6, 5, 4],
    'D': [-1, -1, 0, 2, 3, 2],
    'Dm': [-1, -1, 0, 2, 3, 1],
    'Eb': [-1, 6, 8, 8, 8, 6],
    'D#': [-1, 6, 8, 8, 8, 6],
    'Ebm': [-1, 6, 8, 8, 7, 6],
    'D#m': [-1, 6, 8, 8, 7, 6],
    'E': [0, 2, 2, 1, 0, 0],
    'Em': [0, 2, 2, 0, 0, 0],
    'F': [1, 3, 3, 2, 1, 1],
    'Fm': [1, 3, 3, 1, 1, 1],
    'F#': [2, 4, 4, 3, 2, 2],
    'Gb': [2, 4, 4, 3, 2, 2],
    'F#m': [2, 4, 4, 2, 2, 2],
    'Gbm': [2, 4, 4, 2, 2, 2],
    'G': [3, 2, 0, 0, 0, 3],
    'Gm': [3, 5, 5, 3, 3, 3],
    'Ab': [4, 6, 6, 5, 4, 4],
    'G#': [4, 6, 6, 5, 4, 4],
    'Abm': [4, 6, 6, 4, 4, 4],
    'G#m': [4, 6, 6, 4, 4, 4],
    'A': [-1, 0, 2, 2, 2, 0],
    'Am': [-1, 0, 2, 2, 1, 0],
    'Bb': [-1, 1, 3, 3, 3, 1],
    'A#': [-1, 1, 3, 3, 3, 1],
    'Bbm': [-1, 1, 3, 3, 2, 1],
    'A#m': [-1, 1, 3, 3, 2, 1],
    'B': [-1, 2, 4, 4, 4, 2],
    'Bm': [-1, 2, 4, 4, 3, 2],
  };
  if (table[base] case final v?) return v;
  // Fall back to major/minor triad shape for 7th/maj7/sus extensions.
  final m = RegExp(r'^([A-G][#b]?)(m)?').firstMatch(base);
  if (m == null) return null;
  return table['${m.group(1)}${m.group(2) ?? ''}'];
}

class _GuitarChordPainter extends CustomPainter {
  const _GuitarChordPainter({required this.frets, required this.accent, required this.ink, required this.muted});

  final List<int> frets;
  final Color accent;
  final Color ink;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final pressed = frets.where((f) => f > 0);
    final minFret = pressed.isEmpty ? 1 : pressed.reduce(math.min);
    final maxFret = pressed.isEmpty ? 4 : pressed.reduce(math.max);
    final startFret = maxFret <= 4 ? 1 : minFret;

    const top = 20.0;
    const left = 16.0;
    final gridW = size.width - left - 8;
    final gridH = size.height - top - 8;
    final stringGap = gridW / 5;
    final fretGap = gridH / 4;

    final linePaint = Paint()
      ..color = muted.withValues(alpha: 0.45)
      ..strokeWidth = 1.2;

    // Nut or fret indicator
    if (startFret == 1) {
      canvas.drawLine(
        Offset(left, top),
        Offset(left + gridW, top),
        Paint()
          ..color = ink
          ..strokeWidth = 3.2,
      );
    } else {
      final tp = TextPainter(
        text: TextSpan(
          text: '${startFret}fr',
          style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, top + fretGap * 0.2));
    }

    for (var f = 0; f <= 4; f++) {
      final y = top + f * fretGap;
      canvas.drawLine(Offset(left, y), Offset(left + gridW, y), linePaint);
    }
    for (var s = 0; s < 6; s++) {
      final x = left + s * stringGap;
      canvas.drawLine(Offset(x, top), Offset(x, top + gridH), linePaint);
      final fret = frets[s];
      if (fret < 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '×',
            style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, top - 16));
      } else if (fret == 0) {
        canvas.drawCircle(
          Offset(x, top - 9),
          4,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      } else {
        final rel = fret - startFret;
        if (rel >= 0 && rel < 4) {
          final cy = top + (rel + 0.5) * fretGap;
          canvas.drawCircle(Offset(x, cy), 6.5, Paint()..color = accent);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GuitarChordPainter old) => old.frets != frets || old.accent != accent;
}

class _PianoChordPainter extends CustomPainter {
  const _PianoChordPainter({required this.pitches, required this.accent, required this.border});

  final Set<int> pitches;
  final Color accent;
  final Color border;

  static const _whiteNotes = [0, 2, 4, 5, 7, 9, 11];
  static const _blackOffsets = <(int note, double afterWhite)>[(1, 0.65), (3, 1.65), (6, 3.65), (8, 4.65), (10, 5.65)];

  @override
  void paint(Canvas canvas, Size size) {
    final whiteW = size.width / 7;
    final stroke = Paint()
      ..color = border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (var i = 0; i < 7; i++) {
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(i * whiteW, 0, whiteW - 1, size.height),
        bottomLeft: const Radius.circular(5),
        bottomRight: const Radius.circular(5),
      );
      final on = pitches.contains(_whiteNotes[i]);
      canvas.drawRRect(rect, Paint()..color = on ? accent : Colors.white.withValues(alpha: 0.92));
      canvas.drawRRect(rect, stroke);
    }

    final blackW = whiteW * 0.62;
    final blackH = size.height * 0.6;
    for (final (note, offset) in _blackOffsets) {
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(offset * whiteW, 0, blackW, blackH),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );
      final on = pitches.contains(note);
      canvas.drawRRect(rect, Paint()..color = on ? accent : const Color(0xFF1A1A1E));
      canvas.drawRRect(rect, stroke);
    }
  }

  @override
  bool shouldRepaint(_PianoChordPainter old) => old.pitches != pitches || old.accent != accent;
}
