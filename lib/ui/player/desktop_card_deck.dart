import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/monochrome.dart';
import '../../services/player_controller.dart';
import '../../services/soundcloud.dart';
import '../../services/video_mode.dart';
import '../widgets/card_3d.dart';
import '../widgets/controls.dart';
import 'full_screen_player.dart' show ExpandedPanel, expandedPlayerPanel, toggleExpandedPanel;
import 'kinetic_lyrics_mode.dart';
import 'player_parts.dart' show PlayerLike;
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

enum _DeckSearchSource { all, local, ytMusic, soundCloud, monochrome }

/// Desktop Expanded Mode: Editorial tall clock at top, spatial 3D-tilted
/// "Continue Playing" queue floating on the left, a dead-center draggable
/// Liquid Glass 3D CoverFlow card deck with specular reflections, an optional
/// in-stage Quick Search overlay, and a Material You floating Liquid Glass
/// pill dock using Riflay's native [SeekBar] and [VolumeSlider] components.
class DesktopCardDeckMode extends StatefulWidget {
  const DesktopCardDeckMode({super.key, required this.track, required this.accent});

  final Track track;
  final Color accent;

  @override
  State<DesktopCardDeckMode> createState() => _DesktopCardDeckModeState();
}

class _DesktopCardDeckModeState extends State<DesktopCardDeckMode> with SingleTickerProviderStateMixin {
  late final AnimationController _snap = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _searchDebounce;
  List<Track> _searchResults = const [];
  _DeckSearchSource _searchSource = _DeckSearchSource.all;
  bool _searchOpen = false;
  bool _searching = false;

  double _page = 0;
  double _animFrom = 0;
  double _animTo = 0;
  int _lastSyncedIndex = -1;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    VideoMode.youtube.addListener(_videoModeChanged);
    _snap.addListener(() {
      if (!mounted) return;
      final t = Curves.easeOutCubic.transform(_snap.value);
      setState(() => _page = ui.lerpDouble(_animFrom, _animTo, t)!);
    });
  }

  /// YouTube video mode turns the deck into a row of 16:9 video cards, and back.
  void _videoModeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    VideoMode.youtube.removeListener(_videoModeChanged);
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _snap.dispose();
    super.dispose();
  }

  void _toggleSearch([bool? open]) {
    final next = open ?? !_searchOpen;
    if (next == _searchOpen) return;
    setState(() {
      _searchOpen = next;
      if (!next) {
        _searchCtrl.clear();
        _searchResults = const [];
        _searching = false;
      }
    });
    if (next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _onSearchChanged(String raw, PlayerController c) {
    _searchDebounce?.cancel();
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _searchResults = const [];
        _searching = false;
      });
      return;
    }
    final src = _searchSource;
    final lower = q.toLowerCase();
    final local = (src == _DeckSearchSource.all || src == _DeckSearchSource.local)
        ? [
            for (final t in c.library)
              if (t.title.toLowerCase().contains(lower) || t.artist.toLowerCase().contains(lower)) t,
          ].take(12).toList()
        : const <Track>[];

    if (src == _DeckSearchSource.local) {
      setState(() {
        _searchResults = local;
        _searching = false;
      });
      return;
    }

    setState(() {
      _searchResults = local;
      _searching = true;
    });
    _searchDebounce = Timer(const Duration(milliseconds: 260), () async {
      try {
        final futures = <Future<List<Track>>>[
          if (src == _DeckSearchSource.all || src == _DeckSearchSource.ytMusic)
            c.ytMusic.searchSongs(q).catchError((Object _) => const <Track>[]),
          if (src == _DeckSearchSource.soundCloud)
            SoundcloudClient.instance.search(q, limit: 14).catchError((Object _) => const <Track>[]),
          if (src == _DeckSearchSource.monochrome)
            Monochrome.instance.search(q, limit: 14).catchError((Object _) => const <Track>[]),
        ];
        final batches = await Future.wait(futures);
        if (!mounted || _searchCtrl.text.trim() != q || _searchSource != src) return;
        final seen = {for (final t in local) t.id};
        final merged = <Track>[...local];
        for (final batch in batches) {
          for (final t in batch) {
            if (seen.add(t.id)) merged.add(t);
          }
        }
        setState(() {
          _searchResults = merged.take(16).toList();
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  List<Track> _buildDeckTracks(PlayerController c) {
    final seen = <String>{};
    final list = <Track>[];
    void add(Track t) {
      if (seen.add(t.id)) list.add(t);
    }

    if (c.queue.isNotEmpty) {
      for (final t in c.queue) {
        add(t);
      }
    }
    add(widget.track);
    for (final t in c.upNext.take(30)) {
      add(t);
    }
    if (list.length < 5) {
      for (final t in c.library.take(12)) {
        add(t);
        if (list.length >= 9) break;
      }
    }
    return list;
  }

  void _animateTo(double target, {int? count}) {
    final clamped = count != null && count > 0 ? target.clamp(0.0, (count - 1).toDouble()) : target;
    _animFrom = _page;
    _animTo = clamped;
    _snap.forward(from: 0);
  }

  void _syncToTrackIndex(int targetIndex, int count) {
    if (_dragging || targetIndex < 0 || targetIndex >= count) return;
    if (_lastSyncedIndex == -1) {
      _lastSyncedIndex = targetIndex;
      _page = targetIndex.toDouble();
      return;
    }
    if (targetIndex != _lastSyncedIndex) {
      _lastSyncedIndex = targetIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dragging) _animateTo(targetIndex.toDouble(), count: count);
      });
    }
  }

  void _stepBy(int delta, int count) {
    if (count <= 1) return;
    final target = (_page.round() + delta).clamp(0, count - 1);
    _animateTo(target.toDouble(), count: count);
  }

  void _activateTrack(PlayerController c, Track t, int index, int count) {
    final isCurrent = t.id == widget.track.id;
    if (isCurrent) {
      c.togglePlay();
      return;
    }
    _lastSyncedIndex = index;
    _animateTo(index.toDouble(), count: count);
    if (c.queue.any((q) => q.id == t.id)) {
      c.playQueueItem(t);
    } else {
      c.playList([t], 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<ExpandedPanel>(
      valueListenable: expandedPlayerPanel,
      builder: (context, activePanel, _) {
        final lyricsOpen = activePanel == ExpandedPanel.lyrics;
        return PlayerSelect<String>(
          select: (c) => '${c.currentTrack?.id}|${c.queue.length}|${c.upNext.take(20).map((t) => t.id).join(',')}',
          builder: (context, _, _) {
            final c = PlayerScope.read(context);
            final deck = _buildDeckTracks(c);
            final currentIndex = math.max(0, deck.indexWhere((t) => t.id == widget.track.id));
            _syncToTrackIndex(currentIndex, deck.length);
            final upNext = c.upNext.take(18).toList();

            return LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final showQueueRail = w >= 940;
                // YouTube video mode: wide 16:9 video cards (a thumbnail, two lines of title), not square covers.
                final video = VideoMode.youtube.value;
                final cardW = video
                    ? (math.min(w * 0.34, h * 0.56)).clamp(240.0, 400.0)
                    : (math.min(w * 0.24, h * 0.34)).clamp(165.0, 240.0);
                final cardH = video ? cardW * 9 / 16 + 86 : cardW * 1.24;

                final activeDot = _page.round().clamp(0, math.max(0, deck.length - 1));
                final dotCount = math.min(deck.length, 9);

                final visible = <int>[];
                for (var i = 0; i < deck.length; i++) {
                  if ((i - _page).abs() <= 2.6) visible.add(i);
                }
                visible.sort((a, b) => (b - _page).abs().compareTo((a - _page).abs()));

                return Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(
                    children: [
                      // 1. Tall editorial clock dead-center at top.
                      _StageClock(accent: widget.accent, compact: h < 580),
                      SizedBox(height: h < 580 ? 4 : 8),

                      // 2. Main stage: dead-center 3D Card Deck (aligned directly under the Clock!)
                      // with the spatial 3D Continue Playing rail floating cleanly on the left edge.
                      Expanded(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Dead-center 3D Card Deck (or Quick Search / Embedded Lyrics stage)
                            Positioned.fill(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 260),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: _searchOpen
                                    ? Center(
                                        key: const ValueKey('deck-search'),
                                        child: _DeckQuickSearchPanel(
                                          controller: _searchCtrl,
                                          focusNode: _searchFocus,
                                          source: _searchSource,
                                          results: _searchResults,
                                          loading: _searching,
                                          accent: widget.accent,
                                          onSourceChanged: (s) {
                                            setState(() => _searchSource = s);
                                            _onSearchChanged(_searchCtrl.text, c);
                                          },
                                          onChanged: (v) => _onSearchChanged(v, c),
                                          onClose: () => _toggleSearch(false),
                                          onPick: (t) {
                                            _toggleSearch(false);
                                            c.playList([t], 0);
                                          },
                                        ),
                                      )
                                    : lyricsOpen
                                    ? Padding(
                                        key: const ValueKey('deck-lyrics-stage'),
                                        padding: const EdgeInsets.symmetric(horizontal: 20),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            // Left half: Cover sits right under the hour digits ("14") of the centered clock.
                                            Expanded(
                                              child: Align(
                                                alignment: Alignment.centerRight,
                                                child: Padding(
                                                  padding: const EdgeInsets.only(right: 20),
                                                  child: _LiquidGlassDeckCard(
                                                    track: widget.track,
                                                    width: video
                                                        ? (cardW * 0.9).clamp(220.0, 360.0)
                                                        : (cardW * 0.88).clamp(160.0, 218.0),
                                                    video: video,
                                                    accent: widget.accent,
                                                    focused: true,
                                                    tiltDelta: -0.75,
                                                    base: Matrix4.identity()
                                                      ..setEntry(3, 2, 0.0014)
                                                      ..rotateY(-0.22),
                                                    onTap: c.togglePlay,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            // Right half: Lyrics start right under the minute digits ("32") of the centered clock.
                                            Expanded(
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: Padding(
                                                  padding: const EdgeInsets.only(left: 16, right: 24),
                                                  child: KineticLyricsMode(
                                                    track: widget.track,
                                                    accent: widget.accent,
                                                    embedded: true,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Column(
                                        key: const ValueKey('deck-carousel'),
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(horizontal: showQueueRail ? 230 : 0),
                                              child: ClipRect(
                                                child: Listener(
                                                  onPointerSignal: (event) {
                                                    if (event is PointerScrollEvent) {
                                                      final delta = event.scrollDelta.dy != 0
                                                          ? event.scrollDelta.dy
                                                          : event.scrollDelta.dx;
                                                      if (delta.abs() > 8) {
                                                        _stepBy(delta > 0 ? 1 : -1, deck.length);
                                                      }
                                                    }
                                                  },
                                                  child: GestureDetector(
                                                    behavior: HitTestBehavior.opaque,
                                                    onHorizontalDragStart: (_) {
                                                      _snap.stop();
                                                      _dragging = true;
                                                    },
                                                    onHorizontalDragUpdate: (d) {
                                                      if (deck.length <= 1) return;
                                                      setState(() {
                                                        _page = (_page - d.delta.dx / (cardW * 0.72)).clamp(
                                                          -0.35,
                                                          deck.length - 0.65,
                                                        );
                                                      });
                                                    },
                                                    onHorizontalDragEnd: (d) {
                                                      _dragging = false;
                                                      final vx = d.primaryVelocity ?? 0;
                                                      var target = _page.round();
                                                      if (vx < -320) {
                                                        target = math.min(deck.length - 1, _page.floor() + 1);
                                                      } else if (vx > 320) {
                                                        target = math.max(0, _page.ceil() - 1);
                                                      }
                                                      target = target.clamp(0, math.max(0, deck.length - 1));
                                                      _animateTo(target.toDouble(), count: deck.length);
                                                    },
                                                    onHorizontalDragCancel: () {
                                                      _dragging = false;
                                                      _animateTo(_page.round().toDouble(), count: deck.length);
                                                    },
                                                    child: MouseRegion(
                                                      cursor: _dragging
                                                          ? SystemMouseCursors.grabbing
                                                          : SystemMouseCursors.grab,
                                                      child: LayoutBuilder(
                                                        builder: (context, box) {
                                                          final cx = box.maxWidth / 2;
                                                          final cy = box.maxHeight / 2;
                                                          final stepX = cardW * 0.62;

                                                          return Stack(
                                                            clipBehavior: Clip.none,
                                                            children: [
                                                              for (final i in visible)
                                                                () {
                                                                  final t = deck[i];
                                                                  final delta = i - _page;
                                                                  final absDelta = delta.abs();
                                                                  final scale = (1.0 - absDelta * 0.16).clamp(
                                                                    0.62,
                                                                    1.0,
                                                                  );
                                                                  final rotateY = (delta.clamp(-2.0, 2.0)) * 0.30;
                                                                  final opacity = (1.0 - absDelta * 0.19).clamp(
                                                                    0.38,
                                                                    1.0,
                                                                  );
                                                                  final tx =
                                                                      delta *
                                                                      stepX *
                                                                      (1.0 - (absDelta * 0.09).clamp(0.0, 0.22));
                                                                  final ty = (absDelta.clamp(0.0, 2.0)) * 6.0;
                                                                  final isCenter = absDelta < 0.42;

                                                                  return Positioned(
                                                                    left: cx + tx - cardW / 2,
                                                                    top: cy + ty - cardH / 2,
                                                                    width: cardW,
                                                                    child: Opacity(
                                                                      opacity: opacity,
                                                                      child: _LiquidGlassDeckCard(
                                                                        track: t,
                                                                        width: cardW,
                                                                        video: video,
                                                                        accent: widget.accent,
                                                                        focused: isCenter,
                                                                        tiltDelta: delta,
                                                                        base: Matrix4.identity()
                                                                          ..setEntry(3, 2, 0.0014)
                                                                          ..rotateY(rotateY)
                                                                          ..scaleByDouble(scale, scale, 1.0, 1.0),
                                                                        onTap: () =>
                                                                            _activateTrack(c, t, i, deck.length),
                                                                      ),
                                                                    ),
                                                                  );
                                                                }(),
                                                            ],
                                                          );
                                                        },
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          // Pagination dots dead-center below the deck (Search lives cleanly inside the capsule dock).
                                          if (dotCount > 1) ...[
                                            const SizedBox(height: 8),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                for (var d = 0; d < dotCount; d++)
                                                  AnimatedContainer(
                                                    duration: const Duration(milliseconds: 220),
                                                    margin: const EdgeInsets.symmetric(horizontal: 4),
                                                    width: d == (activeDot % dotCount) ? 16 : 6,
                                                    height: 6,
                                                    decoration: BoxDecoration(
                                                      borderRadius: BorderRadius.circular(3),
                                                      color: (d == (activeDot % dotCount) ? cs.primary : cs.onSurface)
                                                          .withValues(alpha: d == (activeDot % dotCount) ? 0.96 : 0.28),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                              ),
                            ),

                            // Floating spatial 3D Continue Playing rail on the left edge (does not shift the center!).
                            if (showQueueRail)
                              Positioned(
                                left: 0,
                                top: 8,
                                bottom: 8,
                                width: 236,
                                child: Transform(
                                  alignment: Alignment.centerLeft,
                                  transform: Matrix4.identity()
                                    ..setEntry(3, 2, 0.0012)
                                    ..rotateY(-0.16),
                                  child: _ContinuePlayingRail(
                                    current: widget.track,
                                    upNext: upNext,
                                    accent: widget.accent,
                                    onSelect: (t) {
                                      final idx = deck.indexWhere((d) => d.id == t.id);
                                      _activateTrack(c, t, idx >= 0 ? idx : currentIndex, deck.length);
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 12),

                      // 3. Dedicated Material You Floating Liquid Glass Pill Dock using Riflay's native PlayButton, SeekBar & VolumeSlider.
                      _FloatingGlassPillDock(
                        track: widget.track,
                        accent: widget.accent,
                        maxWidth: w,
                        searchOpen: _searchOpen,
                        lyricsOpen: lyricsOpen,
                        onToggleSearch: () => _toggleSearch(),
                        onToggleLyrics: () {
                          if (_searchOpen) _toggleSearch(false);
                          toggleExpandedPanel(ExpandedPanel.lyrics);
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Sleek Material You Liquid Glass Quick Search panel with Source Filter Chips
/// (`All`, `Local`, `YouTube Music`, `SoundCloud`, `Monochrome`) and compact result cards.
class _DeckQuickSearchPanel extends StatelessWidget {
  const _DeckQuickSearchPanel({
    required this.controller,
    required this.focusNode,
    required this.source,
    required this.results,
    required this.loading,
    required this.accent,
    required this.onSourceChanged,
    required this.onChanged,
    required this.onClose,
    required this.onPick,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final _DeckSearchSource source;
  final List<Track> results;
  final bool loading;
  final Color accent;
  final ValueChanged<_DeckSearchSource> onSourceChanged;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  final ValueChanged<Track> onPick;

  String _sourceLabel(_DeckSearchSource s) => switch (s) {
    _DeckSearchSource.all => 'All',
    _DeckSearchSource.local => 'Local',
    _DeckSearchSource.ytMusic => 'YouTube Music',
    _DeckSearchSource.soundCloud => 'SoundCloud',
    _DeckSearchSource.monochrome => 'Monochrome',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const noBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(500)),
      borderSide: BorderSide.none,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Material(
            color: Color.lerp(cs.surfaceContainerHigh, cs.primaryContainer, 0.14)!.withValues(alpha: 0.72),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          onChanged: onChanged,
                          style: TextStyle(color: cs.onSurface, fontSize: 14.5),
                          decoration: InputDecoration(
                            hintText: tr.searchSongsOrArtists,
                            hintStyle: TextStyle(color: cs.onSurfaceVariant),
                            prefixIcon: AppIcon(Icons.search_rounded, color: cs.primary, size: 20),
                            filled: true,
                            fillColor: Colors.black.withValues(alpha: 0.24),
                            contentPadding: const EdgeInsets.symmetric(vertical: 11),
                            border: noBorder,
                            enabledBorder: noBorder,
                            focusedBorder: noBorder,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: tr.close,
                        onPressed: onClose,
                        icon: const AppIcon(Icons.close_rounded, size: 19),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Source selector chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in _DeckSearchSource.values) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(_sourceLabel(s), style: const TextStyle(fontSize: 12)),
                              selected: source == s,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              side: BorderSide.none,
                              backgroundColor: Colors.white.withValues(alpha: 0.08),
                              selectedColor: cs.primaryContainer,
                              labelStyle: TextStyle(
                                color: source == s ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                fontWeight: source == s ? FontWeight.w700 : FontWeight.w500,
                              ),
                              onSelected: (_) => onSourceChanged(s),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (loading && results.isEmpty)
                    const SizedBox(height: 150, child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)))
                  else if (results.isEmpty)
                    SizedBox(
                      height: 120,
                      child: Center(
                        child: Text(
                          controller.text.trim().isEmpty
                              ? 'Search across ${_sourceLabel(source)}'
                              : 'No matching tracks found',
                          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13.5),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 176,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, i) {
                          final t = results[i];
                          return SizedBox(
                            width: 128,
                            child: Material(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(18),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => onPick(t),
                                child: Padding(
                                  padding: const EdgeInsets.all(7),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Artwork(track: t, size: 114, radius: 12),
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                      Text(
                                        t.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Liquid Glass card as a real 3D slab ([TiltCard]): stood at [base] in the deck, leaning towards the pointer when
/// focused, with frosted blur, a light streak and a luminous rim.
class _LiquidGlassDeckCard extends StatefulWidget {
  const _LiquidGlassDeckCard({
    required this.track,
    required this.width,
    required this.accent,
    required this.focused,
    required this.tiltDelta,
    required this.base,
    required this.onTap,
    this.video = false,
  });

  final Track track;
  final double width;

  /// A video's card: its 16:9 thumbnail with the length (or LIVE) in the corner, the title over two lines.
  final bool video;
  final Color accent;
  final bool focused;
  final double tiltDelta;
  final Matrix4 base;
  final VoidCallback onTap;

  @override
  State<_LiquidGlassDeckCard> createState() => _LiquidGlassDeckCardState();
}

class _LiquidGlassDeckCardState extends State<_LiquidGlassDeckCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final glassFill = Color.lerp(
      cs.surfaceContainerHigh,
      widget.accent,
      widget.focused ? 0.26 : 0.16,
    )!.withValues(alpha: widget.focused ? 0.54 : 0.42);

    final sheenShift = (widget.tiltDelta * 0.25).clamp(-0.65, 0.65);
    final edgeColor = Color.lerp(Colors.black, widget.accent, 0.30)!.withValues(alpha: 0.78);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? 1.035 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: GestureDetector(
          onTap: widget.onTap,
          child: TiltCard(
            interactive: widget.focused,
            base: widget.base,
            radius: 24,
            thickness: widget.focused ? 12 : 8,
            edge: edgeColor,
            shadowOpacity: widget.focused ? 0.62 : 0.40,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Front Liquid Glass face with glossy specular reflections.
                SizedBox(
                  width: widget.width,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                      child: Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: glassFill,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: widget.focused ? 0.44 : 0.22),
                                width: widget.focused ? 1.6 : 1.1,
                              ),
                              gradient: LinearGradient(
                                begin: Alignment(-1.0 + sheenShift, -1.0),
                                end: Alignment(1.0 + sheenShift, 1.0),
                                colors: [
                                  Colors.white.withValues(alpha: widget.focused ? 0.30 : 0.16),
                                  glassFill,
                                  Color.lerp(glassFill, widget.accent, 0.22)!.withValues(alpha: 0.62),
                                  Colors.white.withValues(alpha: widget.focused ? 0.14 : 0.06),
                                ],
                                stops: const [0.0, 0.36, 0.78, 1.0],
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
                                  child: AspectRatio(
                                    aspectRatio: widget.video ? 16 / 9 : 1,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Artwork(
                                            track: widget.track,
                                            size: widget.video ? null : widget.width - 14,
                                            radius: 18,
                                          ),
                                          // Glossy Liquid Glass diagonal reflection sheen across the artwork.
                                          IgnorePointer(
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment(-1.2 + sheenShift, -1.0),
                                                  end: Alignment(0.7 + sheenShift, 0.9),
                                                  colors: [
                                                    Colors.white.withValues(alpha: widget.focused ? 0.34 : 0.20),
                                                    Colors.white.withValues(alpha: widget.focused ? 0.10 : 0.04),
                                                    Colors.transparent,
                                                    Colors.transparent,
                                                    Colors.white.withValues(alpha: widget.focused ? 0.12 : 0.05),
                                                  ],
                                                  stops: const [0.0, 0.22, 0.48, 0.80, 1.0],
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (widget.video) ...[
                                            if (MembersOnlyBadge.of(widget.track) case final badge?)
                                              Positioned(left: 8, top: 8, child: badge),
                                            Positioned(
                                              right: 8,
                                              bottom: 8,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.72),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  child: widget.track.duration == null
                                                      ? const LiveBadge(color: Colors.white)
                                                      : Text(
                                                          formatDuration(widget.track.duration),
                                                          style: const TextStyle(
                                                            fontSize: 12,
                                                            fontWeight: FontWeight.w700,
                                                            color: Colors.white,
                                                          ),
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 13),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: widget.video
                                        ? CrossAxisAlignment.start
                                        : CrossAxisAlignment.center,
                                    children: [
                                      Text(
                                        widget.track.title,
                                        maxLines: widget.video ? 2 : 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: widget.video ? TextAlign.start : TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        widget.track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: widget.video ? TextAlign.start : TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white.withValues(alpha: 0.78),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Top-edge luminous Liquid Glass refraction glint.
                          Positioned(
                            left: 16,
                            right: 16,
                            top: 0,
                            height: 1.8,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      Colors.white.withValues(alpha: widget.focused ? 0.82 : 0.42),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dedicated Material You Floating Liquid Glass Pill Dock Player for the Expanded Card Deck stage.
/// Uses Riflay's native [SeekBar] and [VolumeSlider] so it obeys all Settings shapes & works reliably!
class _FloatingGlassPillDock extends StatelessWidget {
  const _FloatingGlassPillDock({
    required this.track,
    required this.accent,
    required this.maxWidth,
    required this.searchOpen,
    required this.lyricsOpen,
    required this.onToggleSearch,
    required this.onToggleLyrics,
  });

  final Track track;
  final Color accent;
  final double maxWidth;
  final bool searchOpen;
  final bool lyricsOpen;
  final VoidCallback onToggleSearch;
  final VoidCallback onToggleLyrics;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final compactDock = maxWidth < 680;
    final showVolume = maxWidth >= 560;
    final dockBg = Color.lerp(cs.surfaceContainerHighest, cs.primaryContainer, 0.16)!.withValues(alpha: 0.52);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.min(760.0, maxWidth)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.38), blurRadius: 28, offset: const Offset(0, 12)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Material(
              color: dockBg,
              shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.18), width: 1.0)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child:
                    PlayerSelect<
                      ({bool playing, bool loading, bool hasQueue, bool hasNext, bool shuffle, LoopMode loop})
                    >(
                      select: (p) => (
                        playing: p.isPlaying,
                        loading: p.isBuffering && p.showsPlaying,
                        hasQueue: p.queue.isNotEmpty,
                        hasNext: p.hasNext,
                        shuffle: p.shuffle,
                        loop: p.loopMode,
                      ),
                      builder: (context, t, _) => Row(
                        children: [
                          // Transport cluster inside a subtle tonal pill group
                          IconButton(
                            tooltip: tr.previous,
                            visualDensity: VisualDensity.compact,
                            onPressed: t.hasQueue ? c.previous : null,
                            icon: AppIcon(Icons.skip_previous_rounded, color: cs.onSurface, size: 22),
                          ),
                          PlayButton(
                            playing: t.playing,
                            loading: t.loading,
                            size: 42,
                            color: cs.primary,
                            iconColor: cs.onPrimary,
                            onPressed: c.togglePlay,
                          ),
                          IconButton(
                            tooltip: tr.next,
                            visualDensity: VisualDensity.compact,
                            onPressed: t.hasNext ? c.next : null,
                            icon: AppIcon(Icons.skip_next_rounded, color: cs.onSurface, size: 22),
                          ),
                          if (!compactDock) ...[
                            IconButton(
                              tooltip: tr.trayShuffle,
                              visualDensity: VisualDensity.compact,
                              onPressed: c.toggleShuffle,
                              icon: AppIcon(
                                Icons.shuffle_rounded,
                                color: t.shuffle ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.75),
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: switch (t.loop) {
                                LoopMode.off => 'Repeat off',
                                LoopMode.all => 'Repeat all',
                                LoopMode.one => 'Repeat one',
                              },
                              visualDensity: VisualDensity.compact,
                              onPressed: c.cycleLoopMode,
                              icon: AppIcon(
                                t.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                                color: t.loop != LoopMode.off
                                    ? cs.primary
                                    : cs.onSurfaceVariant.withValues(alpha: 0.75),
                                size: 18,
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          // Center: Sleek single-pill track capsule with integrated SeekBar (compact, no bulky footer)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(8, 5, 12, 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Row(
                                children: [
                                  Artwork(track: track, size: 36, radius: 10),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: cs.onSurface,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                track.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 1),
                                        const SeekBar(desktopPlayer: true, inline: true, compact: true),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (track.isRemote && c.ytMusic.canEdit)
                            PlayerLike(
                              track: track,
                              builder: (context, liked, toggle) => IconButton(
                                tooltip: liked ? tr.removeFromLiked : tr.addToLiked,
                                visualDensity: VisualDensity.compact,
                                onPressed: toggle,
                                icon: AppIcon(
                                  liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  color: liked ? cs.primary : cs.onSurfaceVariant,
                                  size: 19,
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: tr.navSearch,
                            visualDensity: VisualDensity.compact,
                            onPressed: onToggleSearch,
                            style: searchOpen ? IconButton.styleFrom(backgroundColor: cs.primaryContainer) : null,
                            icon: AppIcon(
                              Icons.search_rounded,
                              color: searchOpen ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                              size: 19,
                            ),
                          ),
                          if (!compactDock) ...[
                            IconButton(
                              tooltip: tr.lyrics,
                              visualDensity: VisualDensity.compact,
                              onPressed: onToggleLyrics,
                              style: lyricsOpen ? IconButton.styleFrom(backgroundColor: cs.primaryContainer) : null,
                              icon: AppIcon(
                                Icons.lyrics_outlined,
                                color: lyricsOpen ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                size: 19,
                              ),
                            ),
                            IconButton(
                              tooltip: tr.equalizer,
                              visualDensity: VisualDensity.compact,
                              onPressed: () => toggleExpandedPanel(ExpandedPanel.equalizer),
                              icon: AppIcon(Icons.tune_rounded, color: cs.onSurfaceVariant, size: 19),
                            ),
                          ],
                          if (showVolume)
                            Transform.scale(scale: 0.86, alignment: Alignment.centerRight, child: const VolumeSlider()),
                        ],
                      ),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StageClock extends StatefulWidget {
  const _StageClock({required this.accent, required this.compact});

  final Color accent;
  final bool compact;

  @override
  State<_StageClock> createState() => _StageClockState();
}

class _StageClockState extends State<_StageClock> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  void initState() {
    super.initState();
    if (WidgetsBinding.instance is WidgetsFlutterBinding) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        final next = DateTime.now();
        if (mounted && next.minute != _now.minute) {
          setState(() => _now = next);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tint = Color.lerp(Colors.white, widget.accent, 0.42)!;
    final dateStr = '${_weekdays[_now.weekday - 1]} ${_months[_now.month - 1]} ${_now.day}';
    final timeStr = '${_now.hour}:${_now.minute.toString().padLeft(2, '0')}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          dateStr,
          style: TextStyle(
            fontSize: widget.compact ? 11 : 12.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: tint.withValues(alpha: 0.80),
          ),
        ),
        const SizedBox(height: 4),
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(0.76, 1.20, 1.0),
          child: Text(
            timeStr,
            style: TextStyle(
              fontSize: widget.compact ? 56 : 82,
              height: 0.94,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.5,
              color: tint.withValues(alpha: 0.95),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _ContinuePlayingRail extends StatelessWidget {
  const _ContinuePlayingRail({
    required this.current,
    required this.upNext,
    required this.accent,
    required this.onSelect,
  });

  final Track current;
  final List<Track> upNext;
  final Color accent;
  final ValueChanged<Track> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pillTint = Color.lerp(cs.surfaceContainerHigh, cs.primaryContainer, 0.34)!.withValues(alpha: 0.56);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 10),
          child: Row(
            children: [
              Artwork(track: current, size: 28, radius: 7),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            tr.continuePlaying,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.94),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AppIcon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 15,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ],
                    ),
                    Text(tr.upNext, style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.58))),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 3D floating Liquid Glass active pill popping forward off the angled rail.
        Transform(
          alignment: Alignment.centerLeft,
          transform: Matrix4.identity()
            ..translateByDouble(4.0, 0.0, 0.0, 1.0)
            ..scaleByDouble(1.03, 1.03, 1.0, 1.0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 3D extruded acrylic underside/edge wall for physical thickness.
              Positioned.fill(
                child: Transform.translate(
                  offset: const Offset(-4, 5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.lerp(Colors.black, accent, 0.25)!.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.56),
                          blurRadius: 24,
                          offset: const Offset(-6, 12),
                        ),
                        BoxShadow(color: accent.withValues(alpha: 0.22), blurRadius: 20),
                      ],
                    ),
                  ),
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.36), width: 1.3),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.22),
                          pillTint,
                          Color.lerp(pillTint, accent, 0.26)!.withValues(alpha: 0.62),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => onSelect(current),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          child: Row(
                            children: [
                              Artwork(track: current, size: 38, radius: 9),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      current.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      current.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.80)),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              _AnimatedMiniEq(color: accent),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Top-edge luminous glass specular glint.
              Positioned(
                left: 14,
                right: 14,
                top: 0,
                height: 1.4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.white.withValues(alpha: 0.72), Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Flexible(
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0.0, 0.82, 1.0],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: SmoothWheel(
              builder: (_, wheel) => ListView.separated(
                controller: wheel,
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 2, bottom: 20),
                itemCount: upNext.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (context, i) {
                  final t = upNext[i];
                  return Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      hoverColor: Colors.white.withValues(alpha: 0.08),
                      onTap: () => onSelect(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          children: [
                            Artwork(track: t, size: 32, radius: 7),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.86),
                                    ),
                                  ),
                                  Text(
                                    t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.54)),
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
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Live animated 3-bar mini equalizer for the active track pill in [_ContinuePlayingRail].
class _AnimatedMiniEq extends StatefulWidget {
  const _AnimatedMiniEq({required this.color});

  final Color color;

  @override
  State<_AnimatedMiniEq> createState() => _AnimatedMiniEqState();
}

class _AnimatedMiniEqState extends State<_AnimatedMiniEq> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  bool get _isRealApp => WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerSelect<bool>(
      select: (p) => p.isPlaying,
      builder: (context, playing, _) {
        if (_isRealApp && playing && !MediaQuery.disableAnimationsOf(context)) {
          if (!_ctrl.isAnimating) _ctrl.repeat();
        } else {
          _ctrl.stop();
        }
        return SizedBox(
          width: 16,
          height: 16,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final phase = _ctrl.value * math.pi * 2;
              const offsets = [0.0, 2.1, 4.2];
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 3.5,
                      height: playing ? 4.0 + 11.0 * (0.5 + 0.5 * math.sin(phase + offsets[i])) : (i == 1 ? 8.0 : 5.0),
                      decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
