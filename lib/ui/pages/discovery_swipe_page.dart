import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/player_controller.dart';
import '../../services/radio_queue.dart';
import '../../services/recommendation_engine.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../ytmusic_edit.dart' show createPlaylist;
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';

/// Tinder-style Material 3 Music Discovery Swipe: preview chorus, swipe right to like/save, swipe left to skip.
class DiscoverySwipePage extends StatefulWidget {
  const DiscoverySwipePage({super.key});

  @override
  State<DiscoverySwipePage> createState() => _DiscoverySwipePageState();
}

class _DiscoverySwipePageState extends State<DiscoverySwipePage> {
  final List<ScoredRecommendation> _deck = [];
  final List<Track> _liked = [];
  DiscoveryMode _mode = RecommendationEngine.instance.discoveryMode;
  int _index = 0;
  bool _loading = true;
  bool _autoPreview = true;
  double _dragDx = 0;
  StreamSubscription<Duration?>? _durSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDeck());
  }

  @override
  void dispose() {
    _durSub?.cancel();
    super.dispose();
  }

  Future<void> _loadDeck() async {
    final c = PlayerScope.read(context);
    final seen = <String>{};
    final libraryPool = <Track>[];

    void addLibrary(Track t) {
      if (t.title.trim().isEmpty) return;
      final key = '${t.title.toLowerCase()}|${t.artist.toLowerCase()}';
      if (seen.add(key)) libraryPool.add(t);
    }

    for (final t in c.ytMusic.libraryNow?.liked ?? const <Track>[]) {
      addLibrary(t);
    }
    for (final pl in c.playlists) {
      for (final t in pl.tracks) {
        addLibrary(t);
      }
    }
    for (final t in c.recentlyPlayed) {
      addLibrary(t);
    }
    for (final t in c.library) {
      addLibrary(t);
    }

    // Pick up to 2 diverse seeds (current track / recently engaged / recently played)
    // and fetch fresh online radio candidates in parallel.
    final seeds = <Track>[];
    void addSeed(Track? t) {
      if (t == null || t.title.trim().isEmpty) return;
      if (seeds.any((s) => s.id == t.id || s.artist.toLowerCase() == t.artist.toLowerCase())) return;
      seeds.add(t);
    }

    addSeed(c.currentTrack);
    for (final t in RecommendationEngine.instance.recentEngaged.reversed) {
      addSeed(t);
      if (seeds.length >= 2) break;
    }
    for (final t in c.recentlyPlayed) {
      addSeed(t);
      if (seeds.length >= 2) break;
    }
    if (seeds.isEmpty && libraryPool.isNotEmpty) {
      addSeed(libraryPool[math.Random().nextInt(libraryPool.length)]);
    }

    final onlineCandidates = <Track>[];
    if (seeds.isNotEmpty) {
      final fetched = await Future.wait<List<Track>>([
        for (final seed in seeds)
          RadioQueue.load(seed, searchSongs: c.ytMusic.searchSongs, upNext: c.ytMusic.upNext)
              .timeout(const Duration(seconds: 8), onTimeout: () => const <Track>[])
              .catchError((Object _) => const <Track>[]),
      ]);
      for (final list in fetched) {
        onlineCandidates.addAll(list);
      }
    }

    List<ScoredRecommendation> ranked;
    if (seeds.isNotEmpty) {
      ranked = RecommendationEngine.instance.rankDetailed(
        seed: seeds.first,
        onlineCandidates: onlineCandidates,
        libraryCandidates: libraryPool,
        playlists: c.playlists,
        limit: 40,
        mode: _mode,
      );
    } else {
      libraryPool.shuffle(math.Random());
      ranked = [
        for (final t in libraryPool.take(40)) ScoredRecommendation(track: t, score: 0, reason: 'From your library'),
      ];
    }

    if (!mounted) return;
    setState(() {
      _deck
        ..clear()
        ..addAll(ranked);
      _index = 0;
      _loading = false;
    });
    if (_autoPreview && _deck.isNotEmpty) {
      unawaited(_previewCurrent());
    }
  }

  ScoredRecommendation? get _currentScored => _index < _deck.length ? _deck[_index] : null;
  Track? get _current => _currentScored?.track;

  Future<void> _previewCurrent() async {
    final track = _current;
    if (track == null || !mounted) return;
    final c = PlayerScope.read(context);
    _durSub?.cancel();
    await c.playList([track], 0, from: 'Discovery Swipe');
    // Jump to ~35% into the track (chorus preview) once duration is known.
    void seekToHook(Duration? dur) {
      if (dur == null || dur.inSeconds < 30) return;
      final target = Duration(seconds: (dur.inSeconds * 0.35).round());
      unawaited(c.seek(target));
    }

    if (c.duration != null && c.duration!.inSeconds >= 30) {
      seekToHook(c.duration);
    } else {
      _durSub = c.player.durationStream.listen((d) {
        if (d != null && d.inSeconds >= 30) {
          _durSub?.cancel();
          if (mounted && c.currentTrack?.id == track.id) {
            seekToHook(d);
          }
        }
      });
    }
  }

  void _advance({required bool liked}) {
    final track = _current;
    if (track == null) return;
    if (liked) {
      _liked.add(track);
      RecommendationEngine.instance.recordLike(track, liked: true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(duration: const Duration(milliseconds: 1200), content: Text('Liked "${track.title}"')));
    } else {
      RecommendationEngine.instance.recordDislike(track, disliked: true);
    }
    setState(() {
      _dragDx = 0;
      _index++;
    });
    if (_autoPreview && _current != null) {
      unawaited(_previewCurrent());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final track = _current;
    final swipeRatio = (_dragDx / 120).clamp(-1.0, 1.0);

    return PageScaffold(
      title: 'Discovery Swipe',
      actions: [
        if (_liked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: () => createPlaylist(context, tracks: _liked),
              icon: const AppIcon(Icons.playlist_add_rounded, size: 18),
              label: Text(tr.discoverySaveCount(_liked.length)),
            ),
          ),
        IconButton(
          tooltip: _autoPreview ? 'Auto-preview on' : 'Auto-preview off',
          onPressed: () => setState(() => _autoPreview = !_autoPreview),
          icon: AppIcon(_autoPreview ? Icons.volume_up_rounded : Icons.volume_off_rounded),
        ),
      ],
      slivers: [
        // Exactly the space left under the header: the deck fits on screen, so a swipe never needs a scroll first.
        SliverFillRemaining(
          hasScrollBody: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : track == null
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Card.filled(
                        color: cs.surfaceContainerLow,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 28,
                                backgroundColor: cs.primaryContainer,
                                foregroundColor: cs.onPrimaryContainer,
                                child: const AppIcon(Icons.done_all_rounded, size: 28),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _deck.isEmpty ? 'No songs to discover yet' : 'You swiped through the deck!',
                                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _liked.isEmpty
                                    ? 'Shuffle a fresh deck to keep discovering.'
                                    : 'You liked ${_liked.length} songs this session.',
                                style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 20),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (_liked.isNotEmpty)
                                    FilledButton.icon(
                                      onPressed: () => createPlaylist(context, tracks: _liked),
                                      icon: const AppIcon(Icons.playlist_add_rounded),
                                      label: Text(tr.discoverySaveAsPlaylist(_liked.length)),
                                    ),
                                  FilledButton.tonalIcon(
                                    onPressed: () {
                                      setState(() => _loading = true);
                                      _loadDeck();
                                    },
                                    icon: const AppIcon(Icons.refresh_rounded),
                                    label: Text(tr.discoveryNewDeck),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SegmentedButton<DiscoveryMode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(value: DiscoveryMode.familiar, label: Text(tr.discoveryFamiliar)),
                              ButtonSegment(value: DiscoveryMode.balanced, label: Text(tr.discoveryBalanced)),
                              ButtonSegment(value: DiscoveryMode.explore, label: Text(tr.discoveryExplore)),
                            ],
                            selected: {_mode},
                            onSelectionChanged: (s) {
                              final next = s.first;
                              RecommendationEngine.instance.setDiscoveryMode(next);
                              setState(() {
                                _mode = next;
                                _loading = true;
                              });
                              unawaited(_loadDeck());
                            },
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Card ${_index + 1} of ${_deck.length}',
                                style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
                              ),
                              Text(
                                '${_liked.length} liked',
                                style: text.labelLarge?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Flexible(
                            child: GestureDetector(
                              onHorizontalDragUpdate: (d) => setState(() => _dragDx += d.delta.dx),
                              onHorizontalDragEnd: (d) {
                                if (_dragDx > 90 || (d.primaryVelocity ?? 0) > 500) {
                                  _advance(liked: true);
                                } else if (_dragDx < -90 || (d.primaryVelocity ?? 0) < -500) {
                                  _advance(liked: false);
                                } else {
                                  setState(() => _dragDx = 0);
                                }
                              },
                              child: Transform.translate(
                                offset: Offset(_dragDx, 0),
                                child: Transform.rotate(
                                  angle: swipeRatio * 0.08,
                                  child: Card.filled(
                                    margin: EdgeInsets.zero,
                                    color: cs.surfaceContainerLow,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(28),
                                      side: swipeRatio.abs() > 0.2
                                          ? BorderSide(color: swipeRatio > 0 ? cs.primary : cs.error, width: 2)
                                          : BorderSide.none,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Square cover, shrinking only when the screen is too short for the whole card.
                                          Flexible(
                                            child: Center(
                                              heightFactor: 1,
                                              child: AspectRatio(
                                                aspectRatio: 1,
                                                child: Stack(
                                                  children: [
                                                    Positioned.fill(
                                                      child: ClipRRect(
                                                        borderRadius: BorderRadius.circular(20),
                                                        child: Artwork(track: track, size: null),
                                                      ),
                                                    ),
                                                    if (swipeRatio.abs() > 0.25)
                                                      Positioned(
                                                        top: 14,
                                                        left: swipeRatio > 0 ? 14 : null,
                                                        right: swipeRatio < 0 ? 14 : null,
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(
                                                            horizontal: 14,
                                                            vertical: 6,
                                                          ),
                                                          decoration: BoxDecoration(
                                                            color: swipeRatio > 0
                                                                ? cs.primaryContainer
                                                                : cs.errorContainer,
                                                            borderRadius: BorderRadius.circular(999),
                                                          ),
                                                          child: Text(
                                                            swipeRatio > 0 ? 'LIKE' : 'SKIP',
                                                            style: text.labelLarge?.copyWith(
                                                              fontWeight: FontWeight.w900,
                                                              color: swipeRatio > 0
                                                                  ? cs.onPrimaryContainer
                                                                  : cs.onErrorContainer,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          if (_currentScored?.reason case final reason?) ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: cs.secondaryContainer.withValues(alpha: 0.8),
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  AppIcon(
                                                    Icons.auto_awesome_rounded,
                                                    size: 13,
                                                    color: cs.onSecondaryContainer,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    reason,
                                                    style: text.labelSmall?.copyWith(
                                                      color: cs.onSecondaryContainer,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                          ],
                                          Text(
                                            track.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            track.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton.filledTonal(
                                iconSize: 28,
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(56, 56),
                                  backgroundColor: cs.errorContainer,
                                  foregroundColor: cs.onErrorContainer,
                                ),
                                tooltip: tr.discoverySkipHint,
                                onPressed: () => _advance(liked: false),
                                icon: const AppIcon(Icons.close_rounded),
                              ),
                              const SizedBox(width: 14),
                              IconButton.filledTonal(
                                tooltip: tr.discoveryReplayChorus,
                                onPressed: _previewCurrent,
                                icon: const AppIcon(Icons.replay_rounded),
                              ),
                              const SizedBox(width: 10),
                              IconButton.filledTonal(
                                tooltip: tr.addToQueue,
                                onPressed: () {
                                  c.playNext([track]);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      duration: const Duration(milliseconds: 1200),
                                      content: Text('Queued "${track.title}" next'),
                                    ),
                                  );
                                },
                                icon: const AppIcon(Icons.queue_music_rounded),
                              ),
                              const SizedBox(width: 14),
                              IconButton.filled(
                                iconSize: 28,
                                style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                                tooltip: tr.discoveryLikeHint,
                                onPressed: () => _advance(liked: true),
                                icon: const AppIcon(Icons.favorite_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
