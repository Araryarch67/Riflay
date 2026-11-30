import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../ytmusic_edit.dart' show createPlaylist;

/// Tinder-style Material 3 Music Discovery Swipe: preview chorus, swipe right to like/save, swipe left to skip.
class DiscoverySwipePage extends StatefulWidget {
  const DiscoverySwipePage({super.key});

  @override
  State<DiscoverySwipePage> createState() => _DiscoverySwipePageState();
}

class _DiscoverySwipePageState extends State<DiscoverySwipePage> {
  final List<Track> _deck = [];
  final List<Track> _liked = [];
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
    final pool = <Track>[];

    void addTrack(Track t) {
      if (t.title.trim().isEmpty) return;
      final key = '${t.title.toLowerCase()}|${t.artist.toLowerCase()}';
      if (seen.add(key)) pool.add(t);
    }

    // 1. Mix YouTube Music liked songs, Riflay playlists, recently played & local library.
    for (final t in c.ytMusic.libraryNow?.liked ?? const <Track>[]) {
      addTrack(t);
    }
    for (final pl in c.playlists) {
      for (final t in pl.tracks) {
        addTrack(t);
      }
    }
    for (final t in c.recentlyPlayed) {
      addTrack(t);
    }
    for (final t in c.library) {
      addTrack(t);
    }

    pool.shuffle(math.Random());
    if (!mounted) return;
    setState(() {
      _deck
        ..clear()
        ..addAll(pool.take(40));
      _index = 0;
      _loading = false;
    });
    if (_autoPreview && _deck.isNotEmpty) {
      unawaited(_previewCurrent());
    }
  }

  Track? get _current => _index < _deck.length ? _deck[_index] : null;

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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(duration: const Duration(milliseconds: 1200), content: Text('Liked "${track.title}"')));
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
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: Text('Save ${_liked.length}'),
            ),
          ),
        IconButton(
          tooltip: _autoPreview ? 'Auto-preview on' : 'Auto-preview off',
          onPressed: () => setState(() => _autoPreview = !_autoPreview),
          icon: Icon(_autoPreview ? Icons.volume_up_rounded : Icons.volume_off_rounded),
        ),
      ],
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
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
                                child: const Icon(Icons.done_all_rounded, size: 28),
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
                                      icon: const Icon(Icons.playlist_add_rounded),
                                      label: Text('Save ${_liked.length} as playlist'),
                                    ),
                                  FilledButton.tonalIcon(
                                    onPressed: () {
                                      setState(() => _loading = true);
                                      _loadDeck();
                                    },
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('New deck'),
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
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                          GestureDetector(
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
                                        Stack(
                                          children: [
                                            AspectRatio(
                                              aspectRatio: 1,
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
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: swipeRatio > 0 ? cs.primaryContainer : cs.errorContainer,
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
                                        const SizedBox(height: 16),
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
                                tooltip: 'Skip (swipe left)',
                                onPressed: () => _advance(liked: false),
                                icon: const Icon(Icons.close_rounded),
                              ),
                              const SizedBox(width: 14),
                              IconButton.filledTonal(
                                tooltip: 'Replay chorus preview',
                                onPressed: _previewCurrent,
                                icon: const Icon(Icons.replay_rounded),
                              ),
                              const SizedBox(width: 10),
                              IconButton.filledTonal(
                                tooltip: 'Add to queue',
                                onPressed: () {
                                  c.playNext([track]);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      duration: const Duration(milliseconds: 1200),
                                      content: Text('Queued "${track.title}" next'),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.queue_music_rounded),
                              ),
                              const SizedBox(width: 14),
                              IconButton.filled(
                                iconSize: 28,
                                style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                                tooltip: 'Like (swipe right)',
                                onPressed: () => _advance(liked: true),
                                icon: const Icon(Icons.favorite_rounded),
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
