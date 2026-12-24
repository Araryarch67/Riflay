import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../platform/host.dart';

import '../widgets/top_bar_surface.dart';

import 'package:flutter/services.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/live_gif.dart';
import '../../services/listening_stats.dart';
import '../../services/lyric_share.dart';
import '../../services/lyrics.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../../services/wrap.dart';
import '../../services/youtube_audio_source.dart';
import '../theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/desktop_intro.dart';
import '../widgets/controls.dart';
import '../widgets/faded_cover.dart';

import '../card_export.dart';
import '../../services/cover_palette.dart';
import '../../services/metadata.dart';
import '../../services/wrap_theme.dart';
import '../widgets/frosted.dart';
import 'wrap/wrap_look.dart';
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

part 'wrap/lyric_card.dart';

/// Opens [page] over the whole app like a story: no tab bar, no mini player.
Future<void> openWrap(BuildContext context, WrapPage page) {
  final c = PlayerScope.read(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(controller: c, child: page),
    ),
  );
}

/// Riflay Wrap: a month as a story. Swipe, tap or use the arrow keys to move on.
class WrapPage extends StatelessWidget {
  const WrapPage({super.key, required this.month, this.history, this.data, this.now});

  final WrapMonth month;

  /// Set for the running month: its Wrap "so far", up to this moment.
  final DateTime? now;

  /// The app's history by default.
  final PlayHistory? history;

  /// Ready-made numbers (tests).
  final WrapData? data;

  @override
  Widget build(BuildContext context) {
    final d = data ?? MonthlyWrap.compute(history ?? PlayHistory.instance, month, now: now);
    final c = PlayerScope.read(context);
    // Older history entries may lack artwork that is still available in the
    // recent songs or queue, including tracks outside the local library.
    final known = <String, Track>{};
    for (final track in [...c.library, ...c.recentlyPlayed, ...c.queue, ?c.currentTrack]) {
      if (!known.containsKey(track.id) || track.artworkUrl != null) known[track.id] = track;
    }
    if (d == null) {
      return Material(
        color: AppColors.panel,
        child: Center(
          child: Text(
            now != null && MonthlyWrap.isRunning(month, now!) ? tr.playFewSongsWrap : tr.notEnoughForWrap(month.label),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return WrapStory(data: d, trackFor: (s) => known[s.key] ?? s.toTrack());
  }
}

/// The story itself, for numbers already worked out.
class WrapStory extends StatefulWidget {
  const WrapStory({super.key, required this.data, required this.trackFor});

  final WrapData data;
  final Track Function(SongInfo) trackFor;

  @override
  State<WrapStory> createState() => _WrapStoryState();
}

class _WrapStoryState extends State<WrapStory> with SingleTickerProviderStateMixin {
  final _pages = PageController();
  final _focus = FocusNode();
  late final AnimationController _storyTimer = AnimationController(vsync: this, duration: const Duration(seconds: 8))
    ..addStatusListener(_onStoryTickDone);

  late final List<GlobalKey> _keys;
  late final List<_CardBuilder> _cards;

  /// The cards that wait for a guess.
  late final Set<int> _quizzes;

  /// For each card, its chapter; for each chapter, its first card. Chapters scroll up, their cards swipe across.
  final List<int> _chapterOf = [], _chapterStart = [];

  /// Each chapter's own pager, made when the chapter is first shown.
  final Map<int, PageController> _inner = {};
  int _index = 0;

  /// The card a Next is sliding to, until it lands.
  int? _slidingTo;

  int get _chapter => _chapterOf[_index];
  int _cardsIn(int chapter) =>
      (chapter + 1 < _chapterStart.length ? _chapterStart[chapter + 1] : _cards.length) - _chapterStart[chapter];
  WrapTheme _theme = WrapTheme.chosen.value;

  bool _autoAdvance = true;
  bool _holdPaused = false;
  bool _soundtrackOn = false;
  Track? _previewTrack;

  /// The top song's cover colours, for [WrapTheme.coverColors]; worked out the first time that theme is wanted.
  CoverColors? _cover;
  bool _coverAsked = false;

  bool get _hasPlayer => mounted && context.getInheritedWidgetOfExactType<PlayerScope>() != null;

  @override
  void initState() {
    super.initState();
    _previewTrack = widget.trackFor(widget.data.topSong.sample);
    final quizzes = <_CardBuilder>{};
    final chapters = _buildChapters(
      widget.data,
      widget.trackFor,
      onPreviewTrack: _playPreview,
      onAnswered: _answered,
      quizzes: quizzes,
    );
    _cards = [for (final chapter in chapters) ...chapter];
    _quizzes = {
      for (final (i, card) in _cards.indexed)
        if (quizzes.contains(card)) i,
    };
    for (final (c, chapter) in chapters.indexed) {
      _chapterStart.add(_chapterOf.length);
      _chapterOf.addAll([for (final _ in chapter) c]);
    }
    _keys = [for (final _ in _cards) GlobalKey()];
    WrapTheme.chosen.addListener(_themeChanged);
    WrapTheme.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasPlayer) return;
      _restartStoryTimer();
      // The story's soundtrack: the month's #1 song, unless something is already playing.
      if (!PlayerScope.read(context).isPlaying) _playPreview(_previewTrack!, byHand: false);
    });
  }

  @override
  void dispose() {
    _storyTimer.removeStatusListener(_onStoryTickDone);
    _storyTimer.dispose();
    WrapTheme.chosen.removeListener(_themeChanged);
    _pages.dispose();
    for (final p in _inner.values) {
      p.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  void _onStoryTickDone(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!mounted || !_autoAdvance || _holdPaused) return;
    if (_index < _cards.length - 1) {
      _go(_index + 1);
    }
  }

  /// Whether the card up now runs out on its own: not the last, not a guess still waiting for its answer.
  bool get _runs =>
      _hasPlayer && _autoAdvance && !_holdPaused && _index < _cards.length - 1 && !_quizzes.contains(_index);

  void _restartStoryTimer() {
    _storyTimer.stop();
    _storyTimer.value = 0;
    if (_runs) _storyTimer.forward();
  }

  void _setHoldPaused(bool paused) {
    if (_holdPaused == paused) return;
    _holdPaused = paused;
    if (_runs) {
      _storyTimer.forward();
    } else {
      _storyTimer.stop();
    }
  }

  void _toggleAutoAdvance() {
    setState(() => _autoAdvance = !_autoAdvance);
    if (_runs) {
      _storyTimer.forward();
    } else {
      _storyTimer.stop();
    }
  }

  /// A guess was made: a moment to see if it was right, then on to the answer.
  void _answered() {
    final at = _index;
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && _index == at) _go(at + 1);
    });
  }

  /// Plays [track] under the story. Picked by hand ([byHand]), the card stays put while it is listened to.
  Future<void> _playPreview(Track track, {bool byHand = true}) async {
    final scope = context.getInheritedWidgetOfExactType<PlayerScope>();
    if (scope == null) return;
    final c = scope.notifier!;
    if (byHand) _storyTimer.stop();
    setState(() {
      _previewTrack = track;
      _soundtrackOn = true;
    });
    await c.playList([track], 0, from: 'Riflay Wrap');
  }

  Future<void> _toggleSoundtrack(Track top) async {
    final scope = context.getInheritedWidgetOfExactType<PlayerScope>();
    if (scope == null) return;
    final c = scope.notifier!;
    if (_soundtrackOn) {
      setState(() => _soundtrackOn = false);
      await c.pause();
    } else {
      await _playPreview(_previewTrack ?? top);
    }
  }

  void _themeChanged() {
    setState(() => _theme = WrapTheme.chosen.value);
  }

  void _askCover() {
    if (_coverAsked) return;
    _coverAsked = true;
    final top = widget.trackFor(widget.data.topSong.sample);
    _cover = Metadata.cachedCoverColors(top);
    if (_cover == null) {
      Metadata.coverColors(top).then((c) {
        if (mounted && c != null) setState(() => _cover = c);
      }, onError: (_) {});
    }
  }

  /// Card [i] drawn in [theme]: the background, live MV (when enabled), ambient particles,
  /// the card's words in the theme's type and colours, and the entrance once [active].
  Widget _frame(
    BuildContext context,
    int i,
    WrapTheme theme,
    Color accent,
    Track top, {
    bool active = true,
    bool animate = true,
    double radius = 18,
    EdgeInsets inset = EdgeInsets.zero,
  }) {
    final look = WrapLook.of(theme, accent: accent, cover: _cover, index: i);
    // Every look is quiet: its background and the words, no brand or footer on screen (a saved image keeps them).
    final live = animate && inset != EdgeInsets.zero;
    // [story] runs the whole entrance (the parts coming in one by one); [t] the card's own quick motion.
    Widget card(double story) {
      final t = (story * 3.2).clamp(0.0, 1.0);
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The background trails the card when it moves (its own colour fills what it leaves behind).
            ColoredBox(color: look.colors.first),
            _Depth(
              depth: -0.55,
              child: theme == WrapTheme.aurora && live && active
                  // Its light keeps drifting for as long as the card is up.
                  ? AnimatedBuilder(
                      animation: _storyTimer,
                      builder: (_, _) => CustomPaint(
                        painter: WrapBackdrop(look, seed: i, t: t, drift: _storyTimer.value),
                      ),
                    )
                  : CustomPaint(
                      painter: WrapBackdrop(look, seed: i, t: t),
                    ),
            ),
            // The top song's cover, soft and dim behind every card: the month's own picture, not a decoration.
            if (look.coverWash) Opacity(opacity: 0.22, child: FadedCover(track: top, sharp: false, darken: 0.55)),
            // Darker at the foot, so the footer reads on any cover.
            if (look.footShade > 0)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: look.footShade),
                    ],
                    stops: const [0.6, 1],
                  ),
                ),
              ),
            // [inset] keeps the words clear of the controls laid over a live story.
            Padding(
              padding: inset,
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: 360,
                  height: 640,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
                    child: WrapLookScope(
                      look: look,
                      child: _WrapTint(
                        tint: look.accent,
                        child: Column(
                          children: [
                            if (!live) _Brand(month: widget.data.month.label),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: wrapMotion(
                                  look.motion,
                                  t,
                                  _Reveal(
                                    t: story,
                                    child: Builder(builder: (c) => _cards[i](c, look.surfaces.first)),
                                  ),
                                ),
                              ),
                            ),
                            if (!live) _Footer(index: i, count: _cards.length),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!animate) return card(1);
    return WrapEntrance(key: ValueKey(theme), active: active, builder: (_, t) => card(t));
  }

  /// The themes side by side, each showing the card open now; picking one puts it on every card and keeps it.
  Future<void> _pickTheme(Color accent, Track top) async {
    _askCover();
    final picked = await showAppSheet<WrapTheme>(
      context: context,
      backgroundColor: AppColors.elevated,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr.wrapThemeTitle, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Flexible(
                child: SmoothWheel(
                  builder: (_, wheel) => GridView.extent(
                    controller: wheel,
                    shrinkWrap: true,
                    maxCrossAxisExtent: 130,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 9 / 19,
                    children: [
                      for (final theme in WrapTheme.values)
                        _ThemeTile(
                          label: theme.label,
                          selected: theme == _theme,
                          onTap: () => Navigator.of(context).pop(theme),
                          preview: _frame(context, _index, theme, accent, top, animate: false),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) await WrapTheme.choose(picked);
  }

  /// What the story screen keeps off the screen: saving, the theme, the video background, pausing.
  Future<void> _more(Color accent, Track top) => showAppSheet<void>(
    context: context,
    constraints: const BoxConstraints(maxWidth: 420),
    backgroundColor: AppColors.elevated,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const AppIcon(Icons.download_rounded),
            title: Text(tr.saveImage),
            onTap: () {
              Navigator.of(sheet).pop();
              _share(accent, top);
            },
          ),
          ListTile(
            leading: const AppIcon(Icons.palette_outlined),
            title: Text(tr.wrapTheme),
            onTap: () {
              Navigator.of(sheet).pop();
              _pickTheme(accent, top);
            },
          ),
          ListTile(
            leading: AppIcon(_autoAdvance ? Icons.pause_rounded : Icons.play_arrow_rounded),
            title: Text(_autoAdvance ? 'Pause auto-story' : 'Resume auto-story'),
            onTap: () {
              Navigator.of(sheet).pop();
              _toggleAutoAdvance();
            },
          ),
        ],
      ),
    ),
  );

  /// To card [to]: a swipe across within the chapter, a scroll up or down to another one (landing on [to]).
  void _go(int to) {
    if (to < 0 || to >= _cards.length) return;
    const time = Duration(milliseconds: 320);
    final c = _chapterOf[to], j = to - _chapterStart[c];
    if (c == _chapter) {
      // Counted now, not when the slide is halfway: a second Next meanwhile goes one card further.
      setState(() => _index = to);
      _restartStoryTimer();
      final inner = _inner[c];
      if (inner != null && inner.hasClients) {
        _slidingTo = to;
        inner.animateToPage(j, duration: time, curve: Curves.easeOutCubic).whenComplete(() {
          if (_slidingTo == to) _slidingTo = null;
        });
      } else {
        // The chapter is still scrolling in, its cards not built yet: they start on this one.
        inner?.dispose();
        _inner[c] = PageController(initialPage: j);
      }
      return;
    }
    final inner = _inner[c];
    if (inner != null && inner.hasClients) {
      inner.jumpToPage(j);
    } else {
      inner?.dispose();
      _inner[c] = PageController(initialPage: j);
    }
    setState(() => _index = to);
    _restartStoryTimer();
    _pages.animateToPage(c, duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic);
  }

  /// The chapter scrolled to by hand: the card it was left on.
  void _chapterShown(int c) {
    if (c == _chapter) return;
    final inner = _inner[c];
    final j = inner != null && inner.hasClients ? (inner.page ?? 0).round() : (inner?.initialPage ?? 0);
    setState(() => _index = _chapterStart[c] + j);
    _restartStoryTimer();
  }

  /// A swipe within chapter [c] landed on its card [j].
  void _cardShown(int c, int j) {
    // A card passed on the way to the one Next asked for.
    if (_slidingTo != null) return;
    if (c != _chapter || _chapterStart[c] + j == _index) return;
    setState(() => _index = _chapterStart[c] + j);
    _restartStoryTimer();
  }

  /// Card [i], ready to save or share.
  Widget _story(BuildContext context, int i, Color accent, Track top, EdgeInsets inset) => _DepthScope(
    card: _keys[i],
    child: RepaintBoundary(
      key: _keys[i],
      child: _frame(context, i, _theme, accent, top, active: i == _index, radius: 0, inset: inset),
    ),
  );

  /// "March 2026"; "November 2026 so far 2026-11-03" for the running month, so a later save does not overwrite it.
  static String _fileTitle(WrapData d) {
    final until = d.until;
    if (until == null) return d.month.label;
    final day = '${until.year}-${until.month.toString().padLeft(2, '0')}-${until.day.toString().padLeft(2, '0')}';
    return '${tr.wrapSoFar(d.month.label)} $day';
  }

  String get _fileName => 'Riflay Wrap ${_fileTitle(widget.data)} ${_index + 1}.png';

  /// What goes with a shared card: the month, the top song and artist.
  String get _caption {
    final d = widget.data;
    return '${tr.wrapCaption(d.month.label, formatListened(d.listened), d.topSong.title, d.topArtist.title)}'
        '${d.bestStreak >= 2 ? ' ${tr.wrapCaptionStreak(d.bestStreak)}' : ''}';
  }

  /// The card up now as it will be shared: a 9:16 preview (brand and footer on, whatever the window's shape), and
  /// share, save and copy-caption under it. The story waits meanwhile.
  Future<void> _share(Color accent, Track top) async {
    _storyTimer.stop();
    final card = GlobalKey();
    // Always 1080 pixels wide, however large the preview is drawn.
    Future<Uint8List> render() => renderCard(card, pixelRatio: 1080 / (card.currentContext?.size?.width ?? 360));
    Widget action(IconData icon, String label, VoidCallback onTap) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(iconSize: 26, padding: const EdgeInsets.all(16), onPressed: onTap, icon: AppIcon(icon)),
        const SizedBox(height: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
    await showAppSheet<void>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 420),
      backgroundColor: AppColors.elevated,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: math.min(460, MediaQuery.sizeOf(sheet).height * 0.55),
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: RepaintBoundary(key: card, child: _frame(sheet, _index, _theme, accent, top, animate: false)),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  action(
                    Icons.ios_share_rounded,
                    tr.share,
                    () => shareCard(sheet, render, _fileName, caption: _caption, subject: 'Riflay Wrap'),
                  ),
                  action(Icons.download_rounded, tr.saveImage, () => saveCard(sheet, render, _fileName)),
                  action(Icons.content_copy_rounded, tr.copy, () async {
                    await Clipboard.setData(ClipboardData(text: _caption));
                    if (sheet.mounted) {
                      ScaffoldMessenger.maybeOf(sheet)?.showSnackBar(SnackBar(content: Text(tr.copied)));
                    }
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && _runs) _storyTimer.forward();
  }

  @override
  Widget build(BuildContext context) {
    final top = widget.trackFor(widget.data.topSong.sample);
    return AccentBuilder(
      track: top,
      builder: (context, accent) {
        return Material(
          color: Colors.black,
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent) return KeyEventResult.ignored;
              if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.space) {
                _go(_index + 1);
              } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _go(_index - 1);
              } else if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
                _go(_index + 1); // in order, like the Next button
              } else if (e.logicalKey == LogicalKeyboardKey.arrowUp && _chapter > 0) {
                _go(_chapterStart[_chapter - 1]);
              } else if (e.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.of(context).maybePop();
              } else {
                return KeyEventResult.ignored;
              }
              return KeyEventResult.handled;
            },
            child: LayoutBuilder(
              builder: (context, box) {
                // A phone's screen is the story, edge to edge; a wide window shows it as a 9:16 story in the middle.
                final fill = box.maxWidth / box.maxHeight < 0.75;
                final pad = fill ? MediaQuery.paddingOf(context) : EdgeInsets.zero;
                // Room for the controls laid over the story; none on a saved image.
                final inset = EdgeInsets.only(top: pad.top + 70, bottom: pad.bottom + 110);
                final stage = Stack(
                  fit: StackFit.expand,
                  children: [
                    LayoutBuilder(
                      builder: (context, stageBox) => GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onLongPressStart: (_) => _setHoldPaused(true),
                        onLongPressEnd: (_) => _setHoldPaused(false),
                        onLongPressCancel: () => _setHoldPaused(false),
                        onTapUp: (d) => _go(d.localPosition.dx < stageBox.maxWidth / 3 ? _index - 1 : _index + 1),
                        // Chapters scroll up; a chapter of several cards swipes across.
                        child: PageView.builder(
                          controller: _pages,
                          scrollDirection: Axis.vertical,
                          // In order: the next chapter only once this one's last card is up.
                          physics: _index == _chapterStart[_chapter] + _cardsIn(_chapter) - 1
                              ? null
                              : const NeverScrollableScrollPhysics(),
                          itemCount: _chapterStart.length,
                          onPageChanged: _chapterShown,
                          itemBuilder: (context, c) {
                            final start = _chapterStart[c];
                            if (_cardsIn(c) == 1) return _story(context, start, accent, top, inset);
                            return PageView.builder(
                              controller: _inner[c] ??= PageController(),
                              itemCount: _cardsIn(c),
                              onPageChanged: (j) => _cardShown(c, j),
                              itemBuilder: (context, j) => _story(context, start + j, accent, top, inset),
                            );
                          },
                        ),
                      ),
                    ),
                    // Story controls: back, what is playing, sound; next and share at the foot. Nothing else on screen.
                    Positioned(
                      top: pad.top + 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          _RoundButton(
                            tooltip: tr.close,
                            icon: Icons.arrow_back_rounded,
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          Expanded(
                            child: Center(child: _NowPlayingPill(fallback: top)),
                          ),
                          _RoundButton(
                            tooltip: _soundtrackOn ? 'Mute' : 'Sound on',
                            icon: _soundtrackOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                            onTap: () => _toggleSoundtrack(top),
                          ),
                          const SizedBox(width: 8),
                          _RoundButton(
                            tooltip: tr.more,
                            icon: Icons.more_horiz_rounded,
                            onTap: () => _more(accent, top),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: pad.bottom + 12,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: 72,
                                child: _index < _cards.length - 1
                                    ? Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(tr.wrapNext, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                          const SizedBox(height: 6),
                                          // Points the way the next card comes: across within a chapter, down to the next.
                                          _RoundButton(
                                            tooltip: tr.next,
                                            icon: _chapterOf[_index + 1] == _chapter
                                                ? Icons.arrow_forward_rounded
                                                : Icons.arrow_downward_rounded,
                                            onTap: () => _go(_index + 1),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(tr.playAgain, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                          const SizedBox(height: 6),
                                          _RoundButton(
                                            tooltip: tr.playAgain,
                                            icon: Icons.replay_rounded,
                                            onTap: () => _go(0),
                                          ),
                                        ],
                                      ),
                              ),
                              Expanded(
                                child: Center(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    ),
                                    onPressed: () => _share(accent, top),
                                    child: Text(tr.wrapShareStory),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 64),
                            ],
                          ),
                          if (_index < _cards.length - 1) ...[
                            const SizedBox(height: 14),
                            // This chapter's cards, one mark each; the one up fills as its time runs.
                            AnimatedBuilder(
                              animation: _storyTimer,
                              builder: (context, _) => Row(
                                children: [
                                  for (var j = 0; j < _cardsIn(_chapter); j++)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 2),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(2),
                                          // A plain line: Material's indicator adds a stop dot at its end.
                                          child: Container(
                                            height: 3,
                                            color: Colors.white.withValues(alpha: 0.25),
                                            alignment: Alignment.centerLeft,
                                            child: FractionallySizedBox(
                                              widthFactor: switch (_chapterStart[_chapter] + j) {
                                                final k when k < _index => 1.0,
                                                final k when k > _index => 0.0,
                                                _ => _quizzes.contains(_index) ? 1.0 : _storyTimer.value,
                                              },
                                              child: const ColoredBox(color: Colors.white),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
                // A wide window: the card's own light, blurred, fills the room round it, and big arrows beside it
                // step through (pointing the way the next card comes).
                final cardWidth = (box.maxHeight - 32) * 9 / 16;
                final side = (box.maxWidth - cardWidth) / 2;
                Widget step(int to, bool forward) {
                  final across = to >= 0 && to < _cards.length && _chapterOf[to] == _chapter;
                  return _RoundButton(
                    tooltip: forward ? tr.next : tr.previous,
                    icon: forward
                        ? (across ? Icons.arrow_forward_rounded : Icons.arrow_downward_rounded)
                        : (across ? Icons.arrow_back_rounded : Icons.arrow_upward_rounded),
                    onTap: () => _go(to),
                  );
                }

                // One tree either way (placeholders, not missing children): moving the story to another place in
                // the tree would attach its PageController twice.
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (fill)
                      const SizedBox.shrink()
                    else
                      _Ambient(
                        look: WrapLook.of(_theme, accent: accent, index: _index),
                        index: _index,
                      ),
                    Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: fill ? 0 : 16),
                        child: AspectRatio(
                          aspectRatio: fill ? box.maxWidth / box.maxHeight : 9 / 16,
                          child: ClipRRect(borderRadius: BorderRadius.circular(fill ? 0 : 18), child: stage),
                        ),
                      ),
                    ),
                    if (fill || side < 96 || _index == 0)
                      const SizedBox.shrink()
                    else
                      Positioned(left: side - 80, top: box.maxHeight / 2 - 24, child: step(_index - 1, false)),
                    if (fill || side < 96 || _index == _cards.length - 1)
                      const SizedBox.shrink()
                    else
                      Positioned(right: side - 80, top: box.maxHeight / 2 - 24, child: step(_index + 1, true)),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  static List<String> get _weekdays => [
    tr.weekdayMonday,
    tr.weekdayTuesday,
    tr.weekdayWednesday,
    tr.weekdayThursday,
    tr.weekdayFriday,
    tr.weekdaySaturday,
    tr.weekdaySunday,
  ];

  static String _day(DateTime d) =>
      tr.weekdayMonthDay(_weekdays[d.weekday - 1], ListeningStats.months[d.month - 1], '${d.day}');

  /// The story in chapters, each a list of cards (each drawn on a 360 x 640 canvas). Chapters follow one another
  /// by scrolling up; the cards of a chapter by swiping across.
  static List<List<_CardBuilder>> _buildChapters(
    WrapData d,
    Track Function(SongInfo) trackFor, {
    required void Function(Track) onPreviewTrack,
    required VoidCallback onAnswered,
    required Set<_CardBuilder> quizzes,
  }) {
    final topSongTrack = trackFor(d.topSong.sample);
    // A card that waits for a guess instead of running out: noted in [quizzes].
    _CardBuilder quiz(_CardBuilder card) {
      quizzes.add(card);
      return card;
    }

    return [
      [
        (c, _) => _Card(
          kicker: d.inProgress
              ? tr.wrapSoFarKicker
              : d.month.isYear
              ? tr.wrapYearlyKicker
              : tr.wrapMonthlyKicker,
          headline: d.inProgress ? tr.wrapSoFar(d.month.name) : tr.wrapMonthInMusic(d.month.name),
          body: d.inProgress ? tr.wrapUpTo(_day(d.until!)) : d.month.label,
          art: const LogoIntroMark(), // the app's own launch animation
          center: true,
        ),
      ],
      [
        // Each big number gets a line first that builds up to it.
        (c, _) => _Card(headline: tr.wrapSetupTime(d.month.name), body: tr.wrapSetupTimeSub, center: true, quiet: true),
        (c, _) => _Card(
          kicker: tr.wrapListenedFor,
          headline: formatListened(d.listened),
          body: d.inProgress ? tr.wrapAcrossSoFar(d.plays, d.month.name) : tr.wrapAcross(d.plays, d.month.name),
          center: true,
          count: true,
        ),
        (c, _) => _Card(
          kicker: tr.wrapYouPlayed,
          headline: tr.songsPlural(d.songs),
          body: tr.wrapByArtists(d.artists),
          center: true,
          count: true,
        ),
      ],
      [
        if (d.topSongs.length >= 2)
          quiz((c, _) {
            final options = _shuffled(d.topSongs.take(4).toList(), d.topSong.plays + d.songs);
            return _Quiz(
              question: tr.wrapSetupSong,
              hint: tr.wrapSetupSongSub,
              choices: [for (final s in options) (title: s.title, sub: s.subtitle)],
              right: options.indexWhere((s) => s.title == d.topSong.title && s.subtitle == d.topSong.subtitle),
              onAnswered: onAnswered,
            );
          })
        else
          (c, _) => _Card(headline: tr.wrapSetupSong, body: tr.wrapSetupSongSub, center: true, quiet: true),
        (c, _) => _Card(
          kicker: tr.wrapTopSong,
          headline: d.topSong.title,
          body: '${d.topSong.subtitle}\n${tr.playsPlural(d.topSong.plays)}',
          art: Artwork(track: topSongTrack, size: 205, radius: 8),
          footer: _PlayChip(track: topSongTrack, onPlay: onPreviewTrack),
          center: true,
        ),
        (c, _) => _Card(
          kicker: tr.wrapTopSongs,
          list: [
            for (final (i, s) in d.topSongs.indexed)
              _Line(
                rank: i + 1,
                art: Artwork(track: trackFor(s.sample), size: 44),
                title: s.title,
                subtitle: s.subtitle,
                trailing: tr.playsPlural(s.plays),
                track: trackFor(s.sample),
                onTap: () => onPreviewTrack(trackFor(s.sample)),
              ),
          ],
        ),
      ],
      [
        if (d.topArtists.length >= 2)
          quiz((c, _) {
            final options = _shuffled(d.topArtists.take(4).toList(), d.topArtist.plays + d.artists);
            return _Quiz(
              question: tr.wrapSetupArtist,
              hint: tr.wrapSetupArtistSub,
              choices: [for (final a in options) (title: a.title, sub: null)],
              right: options.indexWhere((a) => a.title == d.topArtist.title),
              onAnswered: onAnswered,
            );
          })
        else
          (c, _) => _Card(headline: tr.wrapSetupArtist, body: tr.wrapSetupArtistSub, center: true, quiet: true),
        (c, _) => _Card(
          kicker: tr.wrapTopArtist,
          headline: d.topArtist.title,
          body: d.topArtistShare >= 0.15
              ? '${tr.playsPlural(d.topArtist.plays)} · ${(d.topArtistShare * 100).round()}% of your listening'
              : tr.playsPlural(d.topArtist.plays),
          art: Artwork(track: trackFor(d.topArtist.sample), size: 195, circle: true),
          center: true,
        ),
        (c, _) => _Card(
          kicker: tr.wrapTopArtists,
          list: [
            for (final (i, a) in d.topArtists.indexed)
              _Line(
                rank: i + 1,
                art: Artwork(track: trackFor(a.sample), size: 44, circle: true),
                title: a.title,
                subtitle: formatListened(a.listened),
                trailing: tr.playsPlural(a.plays),
                track: trackFor(a.sample),
                onTap: () => onPreviewTrack(trackFor(a.sample)),
              ),
          ],
        ),
      ],
      if (d.topGenres.isNotEmpty)
        [
          (c, _) => _Card(
            kicker: tr.wrapTopGenres,
            list: [
              for (final (i, g) in d.topGenres.take(5).indexed)
                _Line(rank: i + 1, title: g.name, subtitle: '', trailing: '${(g.share * 100).round()}%'),
            ],
          ),
        ],
      if (d.listeningAge case final age?)
        [
          quiz((c, _) {
            // The real age among near and far misses, never under 10.
            final ages = _shuffled(
              {
                age.age,
                for (final k in [-4, 5, 11]) math.max(10, age.age + k),
              }.toList(),
              age.age,
            );
            return _Quiz(
              question: tr.wrapSetupAge,
              hint: tr.wrapSetupAgeSub,
              choices: [for (final a in ages) (title: tr.wrapQuizYears(a), sub: null)],
              right: ages.indexOf(age.age),
              onAnswered: onAnswered,
            );
          }),
          (c, _) =>
              _Card(kicker: tr.wrapListeningAge, headline: '${age.age}', body: age.tagline, center: true, count: true),
        ],
      if (d.personality case final p?)
        [(c, _) => _Card(kicker: tr.wrapAudioAura, headline: p.title, body: p.subtitle, center: true)],
      if (d.topAlbum case final album?)
        [
          (c, _) => _Card(
            kicker: tr.wrapTopAlbum,
            headline: album.title,
            body: '${album.subtitle}\n${tr.playsPlural(album.plays)}',
            art: Artwork(track: trackFor(album.sample), size: 220, radius: 8),
            center: true,
          ),
        ],
      [
        (c, _) => _Card(
          kicker: tr.wrapBiggestDay,
          headline: _day(d.busiestDay),
          body: tr.wrapOfMusic(formatListened(d.busiestDayListened)),
          center: true,
        ),
        // Worth showing off from two days in a row; the flame takes the colour the streak reached.
        if (d.bestStreak >= 2)
          (c, _) => _Card(
            kicker: d.streakNow >= 2 && d.streakNow == d.bestStreak
                ? tr.wrapStreakGoing
                : d.month.isYear
                ? tr.wrapLongestStreakOf(d.month.label)
                : tr.wrapLongestStreak,
            headline: tr.daysInARow(d.bestStreak),
            body: d.inProgress
                ? tr.wrapListenedOnDaysSoFar(d.daysListened, d.days)
                : tr.wrapListenedOnDays(d.daysListened, d.days),
            center: true,
            count: true,
          ),
        if (d.mostReplayed case final song?)
          (c, _) => _Card(
            kicker: tr.wrapMostReplayed,
            headline: song.title,
            body: tr.wrapPlayedTimesOn(song.artist, d.mostReplayedCount, _day(d.mostReplayedDay!)),
            art: Artwork(track: trackFor(song), size: 160, radius: 8),
            footer: _PlayChip(track: trackFor(song), onPlay: onPreviewTrack),
            center: true,
          ),
        (c, _) => _Card(
          kicker: d.month.isYear ? tr.wrapNewThisYear : tr.wrapNewThisMonth,
          headline: tr.newSongsPlural(d.newSongs),
          body: d.newSongs == 0 ? tr.wrapStayedWithKnown : tr.wrapNeverPlayed,
          center: true,
          count: true,
        ),
      ],
      [
        (c, _) => _Card(
          kicker: d.title,
          headline: formatListened(d.listened),
          body:
              '${tr.wrapSummary(d.songs, d.artists, d.topSong.title, d.topArtist.title)}'
              '${d.newSongs > 0 ? tr.wrapNewCount(d.newSongs) : ''}',
          art: Artwork(track: trackFor(d.topSong.sample), size: 120, radius: 8),
          center: true,
        ),
      ],
    ];
  }
}

/// A card's background: a diagonal wash of its colour, soft glows of light placed by [seed] (so each card's are
/// somewhere else), and thin rings in a corner. Plain gradients: nothing here blurs, and it draws once.
class _Backdrop extends CustomPainter {
  const _Backdrop({required this.base, required this.glow, required this.seed});

  final Color base;
  final Color glow;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) => paintCoverGlow(canvas, size, base, glow, seed);

  @override
  bool shouldRepaint(_Backdrop old) => old.base != base || old.glow != glow || old.seed != seed;
}

/// Round a story shown on a wide window: [look]'s background for card [index], blurred far out and dimmed, so
/// the room takes the card's colours. Crossfades as the card changes; drawn once per card, not per frame.
class _Ambient extends StatelessWidget {
  const _Ambient({required this.look, required this.index});

  final WrapLook look;
  final int index;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 700),
    child: KeyedSubtree(
      key: ValueKey((index, look.theme)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 70, sigmaY: 70, tileMode: TileMode.decal),
            child: CustomPaint(painter: WrapBackdrop(look, seed: index)),
          ),
          ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
        ],
      ),
    ),
  );
}

/// A dark round button over the story.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.tooltip, required this.icon, required this.onTap});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(dimension: 48, child: AppIcon(icon, color: Colors.white)),
      ),
    ),
  );
}

/// The song playing under the story, in a pill at the top; the Riflay mark when nothing is.
class _NowPlayingPill extends StatelessWidget {
  const _NowPlayingPill({required this.fallback});

  final Track fallback;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PlayerScope>();
    final c = scope?.notifier;
    final track = c?.currentTrack;
    if (c == null || track == null || !c.isPlaying) return const AppLogo(size: 32);
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Bars(color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: track.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(text: ' • ${track.artist}'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// How far a card's entrance has got (0 to 1), so its parts come in one after another; 1 on a saved image.
class _Reveal extends InheritedWidget {
  const _Reveal({required this.t, required super.child});

  final double t;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Reveal>()?.t ?? 1;

  /// How far a part starting at [at] has come in (0 to 1).
  static double part(double t, double at, [double span = 0.2]) =>
      Curves.easeOutCubic.transform(((t - at) / span).clamp(0.0, 1.0));

  /// [child] rising in from [at]. When the card moves it also moves at its own depth: the later a part comes in,
  /// the further ahead of the card it travels, so the words come apart in layers.
  static Widget rise(double t, double at, Widget child) {
    final e = part(t, at);
    final layered = _Depth(depth: 0.12 + at * 0.6, fade: true, child: child);
    if (e >= 1) return layered;
    return Opacity(
      opacity: e,
      child: Transform.translate(offset: Offset(0, 22 * (1 - e)), child: layered),
    );
  }

  /// [s] with its numbers counted up to [e] of the way.
  static String counted(String s, double e) =>
      e >= 1 ? s : s.replaceAllMapped(RegExp(r'\d+'), (m) => '${(int.parse(m[0]!) * e).round()}');

  @override
  bool updateShouldNotify(_Reveal old) => old.t != t;
}

/// The cover's colour for the small lines of every card.
class _WrapTint extends InheritedWidget {
  const _WrapTint({required this.tint, required super.child});

  final Color tint;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WrapTint>()?.tint ?? AppColors.textSecondary;

  @override
  bool updateShouldNotify(_WrapTint old) => old.tint != tint;
}

/// The top of every card: whose Wrap this is, so a saved or shared card says Riflay on it.
class _Brand extends StatelessWidget {
  const _Brand({required this.month, this.kind = 'Wrap'});

  final String month;

  /// The word after Riflay: Wrap, or Lyrics on a lyric card.
  final String kind;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final look = WrapLook.maybeOf(context);
    TextStyle? font(TextStyle? s) => s == null || look == null ? s : look.text(s);
    return Row(
      children: [
        const AppLogo(size: 22),
        const SizedBox(width: 8),
        Text(
          'Riflay',
          style: font(text.titleMedium)?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3, color: look?.ink),
        ),
        const SizedBox(width: 6),
        Text(
          kind,
          style: font(text.titleMedium)?.copyWith(fontWeight: FontWeight.w800, color: _WrapTint.of(context)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            month.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: font(
              text.labelSmall,
            )?.copyWith(color: look?.muted ?? AppColors.textSecondary, fontWeight: FontWeight.w700, letterSpacing: 1.2),
          ),
        ),
      ],
    );
  }
}

/// The foot of every card: where it comes from and which card it is.
class _Footer extends StatelessWidget {
  const _Footer({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final look = WrapLook.maybeOf(context);
    final base = Theme.of(context).textTheme.labelSmall;
    final style = (base == null || look == null ? base : look.text(base))?.copyWith(
      color: look?.muted ?? AppColors.textSecondary,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
    );
    final tint = _WrapTint.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(tr.madeWithRiflay, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
        // Where this card is in the story: a long mark for this one (the marks say it, no "3 / 12" beside them).
        for (var i = 0; i < count; i++)
          Container(
            width: i == index ? 12 : 4,
            height: 4,
            margin: const EdgeInsets.only(left: 3),
            decoration: BoxDecoration(
              color: i == index ? tint : (look?.muted ?? Colors.white).withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}

typedef _CardBuilder = Widget Function(BuildContext, Color);

/// The id of the song playing now, or null; rebuilds [context] as that changes.
String? _playingId(BuildContext context) {
  final c = context.dependOnInheritedWidgetOfExactType<PlayerScope>()?.notifier;
  return c != null && c.isPlaying ? c.currentTrack?.id : null;
}

/// The story card [child] belongs to, so a [_Depth] inside measures the card's place, not its own.
class _DepthScope extends InheritedWidget {
  const _DepthScope({required this.card, required super.child});

  final GlobalKey card;

  @override
  bool updateShouldNotify(_DepthScope old) => old.card != card;
}

/// A layer of a story card that moves at its own pace while the card is scrolled or swiped: [depth] of the
/// card's own travel further (above 0: ahead of the card, the words; below 0: behind it, the background),
/// fading and shrinking a little on the way when [fade]. Only its transform follows the scroll: [child] is built
/// once.
class _Depth extends StatelessWidget {
  const _Depth({required this.depth, required this.child, this.fade = false});

  final double depth;
  final bool fade;
  final Widget child;

  /// How far [card] is from resting in [scroller]'s view, in views (0 at rest, ±1 a whole page away).
  static double _away(GlobalKey card, ScrollableState? scroller, bool horizontal) {
    final view = scroller?.context.findRenderObject() as RenderBox?;
    final box = card.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || box == null || !view.attached || !box.attached || !view.hasSize || !box.hasSize) return 0;
    try {
      final at = box.localToGlobal(Offset.zero, ancestor: view);
      return horizontal ? at.dx / view.size.width : at.dy / view.size.height;
    } catch (_) {
      return 0; // a card still being put in place has no settled position yet: no shift for that frame
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = context.dependOnInheritedWidgetOfExactType<_DepthScope>()?.card;
    if (card == null || !LayoutPrefs.moves) return child;
    final across = Scrollable.maybeOf(context, axis: Axis.horizontal);
    final down = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (across == null && down == null) return child;
    return AnimatedBuilder(
      animation: Listenable.merge([?across?.position, ?down?.position]),
      child: child,
      builder: (context, child) {
        final x = _away(card, across, true), y = _away(card, down, false);
        if (x == 0 && y == 0) return child!;
        final far = math.min(1.0, math.max(x.abs(), y.abs()));
        final view = MediaQuery.sizeOf(context);
        final moved = Transform.translate(
          offset: Offset(x * view.width * depth, y * view.height * depth),
          child: child,
        );
        if (!fade) return moved;
        return Opacity(
          opacity: (1 - 1.2 * far).clamp(0.0, 1.0),
          child: Transform.scale(scale: 1 - 0.08 * far, child: moved),
        );
      },
    );
  }
}

/// One choice in a [_Quiz]: what it says, and a smaller line under it.
typedef _Choice = ({String title, String? sub});

/// A guess before a reveal: the question, a few choices, and once one is picked, which was right. [onAnswered]
/// moves the story on to the answer.
class _Quiz extends StatefulWidget {
  const _Quiz({
    required this.question,
    required this.hint,
    required this.choices,
    required this.right,
    required this.onAnswered,
  });

  final String question, hint;
  final List<_Choice> choices;
  final int right;
  final VoidCallback onAnswered;

  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  int? _picked;

  void _pick(int k) {
    if (_picked != null) return;
    setState(() => _picked = k);
    widget.onAnswered();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final look = WrapLook.maybeOf(context) ?? WrapLook.of(WrapTheme.aurora, accent: Colors.white);
    final t = _Reveal.of(context);
    final picked = _picked;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Reveal.rise(
          t,
          0,
          Text(
            widget.question,
            textAlign: TextAlign.center,
            style: look.text(text.headlineSmall!).copyWith(color: look.ink, fontWeight: FontWeight.w500, height: 1.25),
          ),
        ),
        const SizedBox(height: 10),
        _Reveal.rise(
          t,
          0.1,
          Text(
            picked == null
                ? widget.hint
                : picked == widget.right
                ? tr.wrapQuizRight
                : tr.wrapQuizWrong,
            textAlign: TextAlign.center,
            style: look.text(text.titleMedium!).copyWith(color: look.muted),
          ),
        ),
        const SizedBox(height: 24),
        for (final (k, c) in widget.choices.indexed)
          _Reveal.rise(
            t,
            0.2 + k * 0.08,
            Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: _choice(look, text, k, c, picked)),
          ),
      ],
    );
  }

  Widget _choice(WrapLook look, TextTheme text, int k, _Choice c, int? picked) {
    final answered = picked != null;
    final right = k == widget.right;
    // Once answered: the right one filled in, a wrong pick crossed, the rest faded back.
    final filled = answered && right;
    final fg = filled ? look.surfaces.first : look.ink;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: !answered || right || k == picked ? 1 : 0.35,
      child: Material(
        color: filled ? look.ink : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(color: look.ink.withValues(alpha: filled ? 1 : 0.45)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: answered ? null : () => _pick(k),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: look.text(text.titleMedium!).copyWith(color: fg, fontWeight: FontWeight.w700),
                      ),
                      if (c.sub != null)
                        Text(
                          c.sub!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.text(text.bodySmall!).copyWith(color: fg.withValues(alpha: 0.75)),
                        ),
                    ],
                  ),
                ),
                if (answered && (right || k == picked))
                  AppIcon(right ? Icons.check_rounded : Icons.close_rounded, color: fg, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [items] in an order fixed by [seed]: the same each time the card is drawn.
List<T> _shuffled<T>(List<T> items, int seed) => [...items]..shuffle(math.Random(seed));

/// Equalizer bars moving to the music: what is playing.
class _Bars extends StatefulWidget {
  const _Bars({required this.color, this.size = 18});

  final Color color;
  final double size;

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox.square(
      dimension: s,
      child: AnimatedBuilder(
        animation: _run,
        builder: (context, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var k = 0; k < 4; k++)
              Container(
                width: s / 6,
                // Each bar on its own beat, never flat.
                height:
                    s * (0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * math.pi * (_run.value * (1 + k * 0.37) + k * 0.23)))),
                decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(s)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Play this song under the story; while it plays, says so with the bars.
class _PlayChip extends StatelessWidget {
  const _PlayChip({required this.track, required this.onPlay});

  final Track track;
  final void Function(Track) onPlay;

  @override
  Widget build(BuildContext context) {
    final on = _playingId(context) == track.id;
    final ink = WrapLook.maybeOf(context)?.ink ?? Colors.white;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: BorderSide(color: ink.withValues(alpha: 0.5)),
        shape: const StadiumBorder(),
      ),
      onPressed: on ? null : () => onPlay(track),
      icon: on ? _Bars(color: ink, size: 14) : const AppIcon(Icons.play_arrow_rounded, size: 18),
      label: Text(on ? 'Playing' : 'Play'),
    );
  }
}

class _Line {
  const _Line({
    required this.rank,
    this.art,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.track,
    this.onTap,
  });
  final int rank;
  final Widget? art;

  /// What the row plays; it is marked while that is playing.
  final Track? track;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;
}

/// One card's layout: a small line above, a big statement, and the detail under it, in the card's [WrapLook].
class _Card extends StatelessWidget {
  const _Card({
    this.kicker,
    this.headline,
    this.body,
    this.art,
    this.list,
    this.footer,
    this.center = false,
    this.count = false,
    this.quiet = false,
  });

  /// A line that builds up to the next card: plain words, not a big headline.
  final bool quiet;

  /// The headline's numbers count up as it comes in.
  final bool count;

  final String? kicker;
  final String? headline;
  final String? body;
  final Widget? art;
  final List<_Line>? list;

  /// Under the words: the summary's streak.
  final Widget? footer;
  final bool center;

  /// [picture] set on the card the way [look] sets covers.
  static Widget _framed(WrapLook look, Artwork art) {
    final Widget picture = look.art == null ? art : ColorFiltered(colorFilter: look.art!, child: art);
    final tint = look.accent;
    if (art.circle) {
      // A ring round the artist: the card's colours, or a plain line.
      return Container(
        padding: EdgeInsets.all(look.frame == WrapFrame.glow ? 4 : 3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: look.frame == WrapFrame.glow ? null : (look.frame == WrapFrame.soft ? Colors.white : look.ink),
          gradient: look.frame == WrapFrame.glow
              ? SweepGradient(colors: [tint, Colors.white, tint.withValues(alpha: 0.4), tint])
              : null,
          boxShadow: switch (look.frame) {
            WrapFrame.glow => [BoxShadow(color: tint.withValues(alpha: 0.45), blurRadius: 36)],
            WrapFrame.flat => [BoxShadow(color: tint, offset: const Offset(5, 5))],
            WrapFrame.soft || WrapFrame.polaroid => [
              BoxShadow(color: look.ink.withValues(alpha: 0.2), blurRadius: 30, offset: const Offset(0, 12)),
            ],
            WrapFrame.plain => null,
          },
        ),
        child: picture,
      );
    }
    switch (look.frame) {
      case WrapFrame.glow:
        // Tilted a little and lit from behind, like a sleeve on a table.
        return Transform.rotate(
          angle: -0.04,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(color: tint.withValues(alpha: 0.4), blurRadius: 40, spreadRadius: 2),
                BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 24, offset: const Offset(0, 10)),
              ],
            ),
            child: picture,
          ),
        );
      case WrapFrame.flat:
        // A print with a hard shadow in the second ink.
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: look.ink, width: 2),
            boxShadow: [BoxShadow(color: tint, offset: const Offset(7, 7))],
          ),
          child: ClipRect(child: picture),
        );
      case WrapFrame.polaroid:
        return Transform.rotate(
          angle: 0.035,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 30),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF7),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 8)),
              ],
            ),
            child: picture,
          ),
        );
      case WrapFrame.soft:
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 34, offset: const Offset(0, 16)),
            ],
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(22), child: picture),
        );
      case WrapFrame.plain:
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(border: Border.all(color: look.ink.withValues(alpha: 0.25))),
          child: picture,
        );
    }
  }

  BoxDecoration? _tile(WrapLook look, bool first) {
    final edge = first ? look.accent : look.muted;
    return switch (look.tiles) {
      // Glass tiles; the first one lit in the card's colour.
      WrapTiles.glass => BoxDecoration(
        color: first ? look.accent.withValues(alpha: 0.18) : look.ink.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: first ? look.accent.withValues(alpha: 0.5) : look.ink.withValues(alpha: 0.08)),
      ),
      WrapTiles.outline => BoxDecoration(
        color: look.tileFill,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: edge.withValues(alpha: first ? 0.9 : 0.45),
          width: first ? 1.6 : 1,
        ),
      ),
      WrapTiles.solid => BoxDecoration(
        color: look.tileFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: first ? look.accent : look.ink.withValues(alpha: 0.12), width: first ? 2 : 1),
      ),
      WrapTiles.rule => BoxDecoration(
        border: Border(bottom: BorderSide(color: look.muted.withValues(alpha: 0.4))),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tint = _WrapTint.of(context);
    final look = WrapLook.maybeOf(context) ?? WrapLook.of(WrapTheme.aurora, accent: tint);
    final start = look.start || !center;
    final align = start ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = start ? TextAlign.start : TextAlign.center;
    final picture = art;
    final heading = quiet
        ? look.text(text.headlineSmall!).copyWith(color: look.ink, fontWeight: FontWeight.w500, height: 1.25)
        : look.headline(text.displaySmall!);
    // Story order: the line above, the picture, then the big reveal (counting up), then the detail.
    final t = _Reveal.of(context);
    final said = headline == null ? null : (look.upper ? headline!.toUpperCase() : headline!);
    final words = said == null || !count ? said : _Reveal.counted(said, _Reveal.part(t, 0.3, 0.45));
    final rows = list?.length ?? 0;
    final playing = list == null ? null : _playingId(context);
    return Column(
      crossAxisAlignment: align,
      // A short list sits in the middle too, not under the brand with the card empty below it.
      mainAxisAlignment: center || list != null ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        if (kicker != null)
          _Reveal.rise(
            t,
            0,
            Text(
              look.kickerUpper ? kicker!.toUpperCase() : kicker!,
              textAlign: textAlign,
              style: look
                  .text(text.titleMedium!)
                  .copyWith(
                    color: look.accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: look.kickerUpper ? 1.6 : 0.2,
                    fontSize: look.kickerUpper ? 14 : null,
                  ),
            ),
          ),
        if (picture != null) ...[
          const SizedBox(height: 28),
          // Not a cover (the streak's flame): it lights itself.
          _Reveal.rise(t, 0.12, picture is Artwork ? _framed(look, picture) : picture),
        ],
        if (words != null) ...[
          const SizedBox(height: 22),
          _Reveal.rise(
            t,
            quiet ? 0 : 0.3,
            look.gradient && !quiet
                // The headline's colour into the card's across the words.
                ? ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (r) => LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [look.ink, Color.lerp(look.ink, look.accent, 0.7)!],
                    ).createShader(r),
                    child: Text(
                      words,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: textAlign,
                      style: heading,
                    ),
                  )
                : Text(words, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: textAlign, style: heading),
          ),
        ],
        if (body != null) ...[
          const SizedBox(height: 14),
          _Reveal.rise(
            t,
            0.5,
            Text(
              body!,
              textAlign: textAlign,
              style: look.text(text.titleMedium!).copyWith(color: look.muted, height: 1.4),
            ),
          ),
        ],
        if (footer != null) ...[const SizedBox(height: 18), _Reveal.rise(t, 0.62, footer!)],
        if (list != null) ...[
          const SizedBox(height: 18),
          // Counted down from the last place to #1, the way a chart is read out.
          for (final l in list!)
            _Reveal.rise(
              t,
              0.12 + (rows - l.rank) * 0.11,
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: l.onTap,
                child: Container(
                  margin: EdgeInsets.symmetric(vertical: look.tiles == WrapTiles.rule ? 0 : 4),
                  padding: EdgeInsets.fromLTRB(look.tiles == WrapTiles.rule ? 0 : 10, 8, 12, 8),
                  decoration: _tile(look, l.rank == 1),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text(
                          '${l.rank}',
                          style: look
                              .headline(l.rank == 1 ? text.headlineSmall! : text.titleLarge!)
                              .copyWith(
                                color: l.rank == 1 ? look.accent : look.muted,
                                fontSize: (l.rank == 1 ? text.headlineSmall : text.titleLarge)?.fontSize,
                                letterSpacing: 0,
                                shadows: const [],
                              ),
                        ),
                      ),
                      if (l.art != null) ...[
                        look.art == null ? l.art! : ColorFiltered(colorFilter: look.art!, child: l.art),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: look
                                  .text(l.art == null ? text.titleLarge! : text.bodyLarge!)
                                  .copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: playing != null && l.track?.id == playing ? Colors.white : look.ink,
                                  ),
                            ),
                            if (l.subtitle.isNotEmpty)
                              Text(
                                l.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: look.text(text.bodySmall!).copyWith(color: look.muted),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l.trailing,
                        style: look.text(text.bodySmall!).copyWith(color: look.muted, fontWeight: FontWeight.w600),
                      ),
                      // The row playing now shows it moving; the others offer to play.
                      if (l.onTap != null) ...[
                        const SizedBox(width: 8),
                        playing != null && l.track?.id == playing
                            ? const _Bars(color: Colors.white, size: 16)
                            : AppIcon(Icons.play_arrow_rounded, size: 18, color: look.accent),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// One theme in the picker: the card open now, drawn small in it, and its name.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.label, required this.selected, required this.onTap, required this.preview});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final ring = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: selected ? ring : Colors.transparent, width: 2.5),
                ),
                child: IgnorePointer(
                  child: AspectRatio(aspectRatio: 9 / 16, child: preview),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (selected) ...[AppIcon(Icons.check_circle_rounded, size: 16, color: ring), const SizedBox(width: 4)],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A theme's name, as the picker shows it.
extension WrapThemeLabel on WrapTheme {
  String get label => switch (this) {
    WrapTheme.vinyl => tr.wrapThemeVinyl,
    WrapTheme.mono => tr.wrapThemeMono,
    WrapTheme.aurora => tr.wrapThemeAurora,
  };
}
