import 'dart:async';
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
import '../../services/live_gif.dart';
import '../../services/listening_stats.dart';
import '../../services/lyric_share.dart';
import '../../services/lyrics.dart';
import '../../services/listening_streak.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../../services/wrap.dart';
import '../../services/youtube_audio_source.dart';
import '../theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/controls.dart';
import '../widgets/faded_cover.dart';
import '../widgets/streak_badge.dart';

import '../card_export.dart';
import '../../services/cover_palette.dart';
import '../../services/metadata.dart';
import '../../services/wrap_theme.dart';
import '../widgets/frosted.dart';
import '../widgets/video_mode.dart';
import 'wrap/wrap_interactive_cards.dart';
import 'wrap/wrap_look.dart';

part 'wrap/lyric_card.dart';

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
  late final AnimationController _storyTimer = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..addStatusListener(_onStoryTickDone);

  late final List<GlobalKey> _keys;
  late final List<Widget Function(BuildContext, Color)> _cards;
  int _index = 0;
  WrapTheme _theme = WrapTheme.chosen.value;

  bool _autoAdvance = true;
  bool _holdPaused = false;
  bool _mvEnabled = true;
  bool _soundtrackOn = false;
  bool _exporting = false;
  Track? _previewTrack;

  /// The top song's cover colours, for [WrapTheme.coverColors]; worked out the first time that theme is wanted.
  CoverColors? _cover;
  bool _coverAsked = false;

  bool get _hasPlayer => mounted && context.getInheritedWidgetOfExactType<PlayerScope>() != null;

  @override
  void initState() {
    super.initState();
    _previewTrack = widget.trackFor(widget.data.topSong.sample);
    _cards = _buildCards(widget.data, widget.trackFor, onPreviewTrack: _playPreview);
    _keys = [for (final _ in _cards) GlobalKey()];
    WrapTheme.chosen.addListener(_themeChanged);
    WrapTheme.load();
    if (_theme == WrapTheme.coverColors) _askCover();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_hasPlayer) _restartStoryTimer();
    });
  }

  @override
  void dispose() {
    _storyTimer.removeStatusListener(_onStoryTickDone);
    _storyTimer.dispose();
    WrapTheme.chosen.removeListener(_themeChanged);
    _pages.dispose();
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

  void _restartStoryTimer() {
    _storyTimer.stop();
    _storyTimer.value = 0;
    if (_hasPlayer && _autoAdvance && !_holdPaused && _index < _cards.length - 1) {
      _storyTimer.forward();
    }
  }

  void _setHoldPaused(bool paused) {
    if (_holdPaused == paused) return;
    _holdPaused = paused;
    if (paused) {
      _storyTimer.stop();
    } else if (_autoAdvance && _index < _cards.length - 1) {
      _storyTimer.forward();
    }
  }

  void _toggleAutoAdvance() {
    setState(() => _autoAdvance = !_autoAdvance);
    if (_autoAdvance && !_holdPaused && _index < _cards.length - 1) {
      _storyTimer.forward();
    } else {
      _storyTimer.stop();
    }
  }

  Future<void> _playPreview(Track track) async {
    final scope = context.getInheritedWidgetOfExactType<PlayerScope>();
    if (scope == null) return;
    final c = scope.notifier!;
    setState(() {
      _previewTrack = track;
      _soundtrackOn = true;
    });
    await c.playList([track], 0, from: 'Riflay Wrap');
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1400),
          content: Text('Playing "${track.title}" · ${track.artist}'),
        ),
      );
    }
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
    if (_theme == WrapTheme.coverColors) _askCover();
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
  }) {
    final look = WrapLook.of(theme, accent: accent, cover: _cover, index: i);
    final hasPlayer = context.getInheritedWidgetOfExactType<PlayerScope>() != null;
    final bgTrack = _previewTrack ?? top;
    final showMv = hasPlayer && active && animate && _mvEnabled && !_exporting;
    Widget card(double t) => ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: WrapBackdrop(look, seed: i, t: t),
          ),
          // Live Music Video background behind the active Wrap slide (with cinema vignette for crisp legibility).
          if (showMv) ...[
            Opacity(
              opacity: 0.42,
              child: VideoBackground(track: bgTrack, shareForeground: true),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.50),
                    Colors.black.withValues(alpha: 0.34),
                    Colors.black.withValues(alpha: 0.68),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ],
          // The top song's cover, soft and dim behind every card: the month's own picture, not a decoration.
          if (look.coverWash && !showMv) Opacity(opacity: 0.22, child: FadedCover(track: top, sharp: false, darken: 0.55)),
          // Ambient floating stardust / bokeh particles for Spotify-style liveliness.
          if (hasPlayer && animate && !_exporting) WrapAmbientParticles(color: look.accent, seed: i, active: active),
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
          FittedBox(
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
                        _Brand(month: widget.data.month.label),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: wrapMotion(look.motion, t, _cards[i](context, look.surfaces.first)),
                          ),
                        ),
                        _Footer(index: i, count: _cards.length),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
      constraints: const BoxConstraints(maxWidth: 720),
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
                child: GridView.extent(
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
            ],
          ),
        ),
      ),
    );
    if (picked != null) await WrapTheme.choose(picked);
  }

  void _go(int to) {
    if (to < 0 || to >= _cards.length) return;
    _pages.animateToPage(to, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  /// "March 2026"; "November 2026 so far 2026-11-03" for the running month, so a later save does not overwrite it.
  static String _fileTitle(WrapData d) {
    final until = d.until;
    if (until == null) return d.month.label;
    final day = '${until.year}-${until.month.toString().padLeft(2, '0')}-${until.day.toString().padLeft(2, '0')}';
    return '${tr.wrapSoFar(d.month.label)} $day';
  }

  Future<Uint8List> _render() async {
    setState(() => _exporting = true);
    await WidgetsBinding.instance.endOfFrame;
    try {
      return await renderCard(_keys[_index]);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String get _fileName => 'Riflay Wrap ${_fileTitle(widget.data)} ${_index + 1}.png';

  /// What goes with a shared card: the month, the top song and artist.
  String get _caption {
    final d = widget.data;
    return '${tr.wrapCaption(d.month.label, formatListened(d.listened), d.topSong.title, d.topArtist.title)}'
        '${d.bestStreak >= 2 ? ' ${tr.wrapCaptionStreak(d.bestStreak)}' : ''}';
  }

  Future<String?> _save({bool quiet = false}) => saveCard(context, _render, _fileName, quiet: quiet);

  Future<void> _share() => shareCard(context, _render, _fileName, caption: _caption, subject: 'Riflay Wrap');

  @override
  Widget build(BuildContext context) {
    final top = widget.trackFor(widget.data.topSong.sample);
    return AccentBuilder(
      track: top,
      builder: (context, accent) {
        return Material(
          color: AppColors.panel,
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent) return KeyEventResult.ignored;
              if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.space) {
                _go(_index + 1);
              } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _go(_index - 1);
              } else if (e.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.of(context).maybePop();
              } else {
                return KeyEventResult.ignored;
              }
              return KeyEventResult.handled;
            },
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: tr.close,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        Expanded(
                          child: AnimatedBuilder(
                            animation: _storyTimer,
                            builder: (context, _) => Row(
                              children: [
                                for (var i = 0; i < _cards.length; i++)
                                  Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _go(i),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(2),
                                          child: Container(
                                            height: 3.5,
                                            color: AppColors.tile,
                                            alignment: Alignment.centerLeft,
                                            child: FractionallySizedBox(
                                              widthFactor: i < _index
                                                  ? 1.0
                                                  : i == _index
                                                  ? (_index == _cards.length - 1 ? 1.0 : _storyTimer.value)
                                                  : 0.0,
                                              child: Container(color: AppColors.textPrimary),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _mvEnabled ? 'Music Video background ON' : 'Music Video background OFF',
                          onPressed: () => setState(() => _mvEnabled = !_mvEnabled),
                          icon: Icon(
                            _mvEnabled ? Icons.music_video_rounded : Icons.videocam_off_outlined,
                            color: _mvEnabled ? accent : AppColors.textSecondary,
                          ),
                        ),
                        IconButton(
                          tooltip: _soundtrackOn ? 'Pause soundtrack' : 'Play top song soundtrack',
                          onPressed: () => _toggleSoundtrack(top),
                          icon: Icon(
                            _soundtrackOn ? Icons.music_note_rounded : Icons.music_off_rounded,
                            color: _soundtrackOn ? accent : AppColors.textSecondary,
                          ),
                        ),
                        IconButton(
                          tooltip: _autoAdvance ? 'Pause auto-story' : 'Resume auto-story',
                          onPressed: _toggleAutoAdvance,
                          icon: Icon(
                            _autoAdvance ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                          ),
                        ),
                        IconButton(
                          tooltip: tr.wrapTheme,
                          onPressed: () => _pickTheme(accent, top),
                          icon: const Icon(Icons.palette_outlined),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth > 600;
                        return Row(
                          children: [
                            if (wide)
                              IconButton(
                                tooltip: tr.previous,
                                onPressed: _index == 0 ? null : () => _go(_index - 1),
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onLongPressStart: (_) => _setHoldPaused(true),
                                onLongPressEnd: (_) => _setHoldPaused(false),
                                onLongPressCancel: () => _setHoldPaused(false),
                                onTapUp: (d) => _go(d.localPosition.dx < box.maxWidth / 3 ? _index - 1 : _index + 1),
                                child: PageView.builder(
                                  controller: _pages,
                                  itemCount: _cards.length,
                                  onPageChanged: (i) {
                                    setState(() => _index = i);
                                    _restartStoryTimer();
                                  },
                                  itemBuilder: (context, i) => AnimatedBuilder(
                                    animation: _pages,
                                    builder: (context, child) {
                                      var delta = 0.0;
                                      if (_pages.hasClients && _pages.position.haveDimensions) {
                                        delta = ((_pages.page ?? _index.toDouble()) - i).clamp(-1.0, 1.0);
                                      }
                                      final scale = 1.0 - (delta.abs() * 0.06);
                                      final m = Matrix4.identity()
                                        ..setEntry(3, 2, 0.0012)
                                        ..rotateY(delta * 0.22);
                                      return Transform(
                                        alignment: Alignment.center,
                                        transform: m,
                                        child: Transform.scale(scale: scale, child: child),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Center(
                                        child: AspectRatio(
                                          aspectRatio: 9 / 16,
                                          child: RepaintBoundary(
                                            key: _keys[i],
                                            child: _frame(context, i, _theme, accent, top, active: i == _index),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (wide)
                              IconButton(
                                tooltip: tr.next,
                                onPressed: _index == _cards.length - 1 ? null : () => _go(_index + 1),
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: _share,
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: Text(tr.share),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                          onPressed: _save,
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: Text(tr.saveImage),
                        ),
                      ],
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

  /// The cards, in order. Each is drawn on a 360 x 640 canvas.
  static List<Widget Function(BuildContext, Color)> _buildCards(
    WrapData d,
    Track Function(SongInfo) trackFor, {
    required void Function(Track) onPreviewTrack,
  }) {
    final topSongTrack = trackFor(d.topSong.sample);
    return [
      (c, _) => _Card(
        kicker: d.inProgress
            ? tr.wrapSoFarKicker
            : d.month.isYear
            ? tr.wrapYearlyKicker
            : tr.wrapMonthlyKicker,
        headline: d.inProgress ? tr.wrapSoFar(d.month.name) : tr.wrapMonthInMusic(d.month.name),
        body: d.inProgress ? tr.wrapUpTo(_day(d.until!)) : d.month.label,
        center: true,
      ),
      (c, _) => _Card(
        kicker: tr.wrapListenedFor,
        headline: formatListened(d.listened),
        body: d.inProgress ? tr.wrapAcrossSoFar(d.plays, d.month.name) : tr.wrapAcross(d.plays, d.month.name),
        center: true,
      ),
      (c, _) => _Card(
        kicker: tr.wrapYouPlayed,
        headline: tr.songsPlural(d.songs),
        body: tr.wrapByArtists(d.artists),
        center: true,
      ),
      (c, _) => _Card(
        kicker: tr.wrapTopSong,
        headline: d.topSong.title,
        body: '${d.topSong.subtitle}\n${tr.playsPlural(d.topSong.plays)}',
        art: Artwork(track: topSongTrack, size: 205, radius: 8),
        footer: FilledButton.tonalIcon(
          onPressed: () => onPreviewTrack(topSongTrack),
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('Play #1 Song & MV'),
        ),
        center: true,
      ),
      (c, _) => _Card(
        kicker: '${tr.wrapTopSongs} · Tap to play',
        list: [
          for (final (i, s) in d.topSongs.indexed)
            _Line(
              rank: i + 1,
              art: Artwork(track: trackFor(s.sample), size: 44),
              title: s.title,
              subtitle: s.subtitle,
              trailing: tr.playsPlural(s.plays),
              onTap: () => onPreviewTrack(trackFor(s.sample)),
            ),
        ],
      ),
      (c, _) => _Card(
        kicker: tr.wrapTopArtist,
        headline: d.topArtist.title,
        body: d.topArtistShare >= 0.15
            ? '${tr.playsPlural(d.topArtist.plays)} · ${(d.topArtistShare * 100).round()}% of your listening'
            : tr.playsPlural(d.topArtist.plays),
        art: Artwork(track: trackFor(d.topArtist.sample), size: 195, circle: true),
        footer: d.topArtistShare >= 0.25
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                ),
                child: const Text(
                  '★ SUPERFAN ENERGY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Colors.white),
                ),
              )
            : null,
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
            ),
        ],
      ),
      if (d.topGenres.isNotEmpty)
        (c, _) => WrapGenresCard(genres: d.topGenres, monthLabel: d.month.name),
      if (d.listeningAge case final age?)
        (c, _) => WrapListeningAgeCard(age: age),
      if (d.personality case final personality?)
        (c, _) => WrapAuraClockCard(personality: personality),
      if (d.topAlbum case final album?)
        (c, _) => _Card(
          kicker: tr.wrapTopAlbum,
          headline: album.title,
          body: '${album.subtitle}\n${tr.playsPlural(album.plays)}',
          art: Artwork(track: trackFor(album.sample), size: 220, radius: 8),
          center: true,
        ),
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
          art: StreakFlame(tier: StreakTier.of(d.bestStreak), size: 150),
          center: true,
        ),
      if (d.mostReplayed case final song?)
        (c, _) => _Card(
          kicker: tr.wrapMostReplayed,
          headline: song.title,
          body: tr.wrapPlayedTimesOn(song.artist, d.mostReplayedCount, _day(d.mostReplayedDay!)),
          art: Artwork(track: trackFor(song), size: 160, radius: 8),
          center: true,
        ),
      (c, _) => _Card(
        kicker: d.month.isYear ? tr.wrapNewThisYear : tr.wrapNewThisMonth,
        headline: tr.newSongsPlural(d.newSongs),
        body: d.newSongs == 0 ? tr.wrapStayedWithKnown : tr.wrapNeverPlayed,
        center: true,
      ),
      (c, _) => _Card(
        kicker: d.title,
        headline: formatListened(d.listened),
        body:
            '${tr.wrapSummary(d.songs, d.artists, d.topSong.title, d.topArtist.title)}'
            '${d.newSongs > 0 ? tr.wrapNewCount(d.newSongs) : ''}',
        art: Artwork(track: trackFor(d.topSong.sample), size: 120, radius: 8),
        footer: d.bestStreak >= 2 ? _StreakPill(days: d.bestStreak) : null,
        center: true,
      ),
    ];
  }
}

/// The summary's streak: the flame in the colour the streak reached, on a pill lit the same way.
class _StreakPill extends StatelessWidget {
  const _StreakPill({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final tier = StreakTier.of(days);
    final color = tier.colors[tier.colors.length ~/ 2];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 16, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 24)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StreakFlame(tier: tier, size: 30),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              tr.daysInARow(days),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800, color: WrapLook.maybeOf(context)?.ink),
            ),
          ),
        ],
      ),
    );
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

class _Line {
  const _Line({
    required this.rank,
    required this.art,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });
  final int rank;
  final Widget art;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;
}

/// One card's layout: a small line above, a big statement, and the detail under it, in the card's [WrapLook].
class _Card extends StatelessWidget {
  const _Card({this.kicker, this.headline, this.body, this.art, this.list, this.footer, this.center = false});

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
    final look = WrapLook.maybeOf(context) ?? WrapLook.of(WrapTheme.cover, accent: tint);
    final start = look.start || !center;
    final align = start ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = start ? TextAlign.start : TextAlign.center;
    final picture = art;
    final heading = look.headline(text.displaySmall!);
    final words = headline == null ? null : (look.upper ? headline!.toUpperCase() : headline!);
    return Column(
      crossAxisAlignment: align,
      // A short list sits in the middle too, not under the brand with the card empty below it.
      mainAxisAlignment: center || list != null ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        if (kicker != null)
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
        if (picture != null) ...[
          const SizedBox(height: 28),
          // Not a cover (the streak's flame): it lights itself.
          if (picture is Artwork) _framed(look, picture) else picture,
        ],
        if (words != null) ...[
          const SizedBox(height: 22),
          if (look.gradient)
            // The headline's colour into the card's across the words.
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [look.ink, Color.lerp(look.ink, look.accent, 0.7)!],
              ).createShader(r),
              child: Text(words, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: textAlign, style: heading),
            )
          else
            Text(words, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: textAlign, style: heading),
        ],
        if (body != null) ...[
          const SizedBox(height: 14),
          Text(
            body!,
            textAlign: textAlign,
            style: look.text(text.titleMedium!).copyWith(color: look.muted, height: 1.4),
          ),
        ],
        if (footer != null) ...[const SizedBox(height: 18), footer!],
        if (list != null) ...[
          const SizedBox(height: 18),
          for (final l in list!)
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
                  look.art == null ? l.art : ColorFiltered(colorFilter: look.art!, child: l.art),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.text(text.bodyLarge!).copyWith(fontWeight: FontWeight.w800, color: look.ink),
                        ),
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
                  if (l.onTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.play_arrow_rounded, size: 16, color: look.accent),
                  ],
                ],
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
                if (selected) ...[Icon(Icons.check_circle_rounded, size: 16, color: ring), const SizedBox(width: 4)],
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
    WrapTheme.cover => tr.wrapThemeCover,
    WrapTheme.coverColors => tr.wrapThemeCoverColors,
    WrapTheme.neon => tr.wrapThemeNeon,
    WrapTheme.vaporwave => tr.wrapThemeVaporwave,
    WrapTheme.editorial => tr.wrapThemeEditorial,
    WrapTheme.cassette => tr.wrapThemeCassette,
    WrapTheme.vinyl => tr.wrapThemeVinyl,
    WrapTheme.poster => tr.wrapThemePoster,
    WrapTheme.mono => tr.wrapThemeMono,
    WrapTheme.pastel => tr.wrapThemePastel,
    WrapTheme.galaxy => tr.wrapThemeGalaxy,
    WrapTheme.riso => tr.wrapThemeRiso,
    WrapTheme.terminal => tr.wrapThemeTerminal,
  };
}
