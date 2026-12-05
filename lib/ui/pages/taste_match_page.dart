import 'package:flutter/material.dart';

import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../shell_scope.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart' show createPlaylist;
import '../widgets/app_icon.dart';

/// Entry card inside Listen Together to open Taste Match & Blend Playlist.
class TasteMatchEntry extends StatelessWidget {
  const TasteMatchEntry({super.key, required this.session});

  final ListenTogether session;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final summary = session.computeTasteMatch();
    final hasFriends = summary.memberCount > 1;

    return Card.filled(
      margin: const EdgeInsets.only(top: 10),
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => ShellScope.of(context).open(TasteMatchPage(session: session), location: 'taste-match'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: cs.secondaryContainer,
                foregroundColor: cs.onSecondaryContainer,
                child: const AppIcon(Icons.join_inner_rounded),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Taste Match & Blend', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      hasFriends
                          ? '${summary.matchPercent}% match • ${summary.sharedArtists.length} shared artists • ${summary.blendTracks.length} Blend songs'
                          : 'Invite a friend to compare music taste & create a Blend playlist',
                      style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              AppIcon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full Material 3 Taste Match & Blend Playlist page for Listen Together rooms.
class TasteMatchPage extends StatelessWidget {
  const TasteMatchPage({super.key, required this.session});

  final ListenTogether session;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final summary = session.computeTasteMatch();
        final hasFriends = summary.memberCount > 1;

        return PageScaffold(
          title: 'Taste Match & Blend',
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Flat M3 Hero Card
                    Card.filled(
                      margin: EdgeInsets.zero,
                      color: cs.primaryContainer,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: cs.onPrimaryContainer.withValues(alpha: 0.12),
                                  foregroundColor: cs.onPrimaryContainer,
                                  child: const AppIcon(Icons.join_inner_rounded),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        hasFriends ? '${summary.matchPercent}% Taste Match' : 'Room Blend Ready',
                                        style: text.headlineSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color: cs.onPrimaryContainer,
                                        ),
                                      ),
                                      Text(
                                        hasFriends
                                            ? 'Across ${summary.memberCount} listeners in this room'
                                            : 'Waiting for another listener to join the room',
                                        style: text.bodySmall?.copyWith(
                                          color: cs.onPrimaryContainer.withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (summary.blendTracks.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: cs.onPrimaryContainer,
                                      foregroundColor: cs.primaryContainer,
                                    ),
                                    onPressed: () => c.playList(summary.blendTracks, 0, from: 'Room Blend'),
                                    icon: const AppIcon(Icons.play_arrow_rounded),
                                    label: Text('Play Blend (${summary.blendTracks.length})'),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: cs.onPrimaryContainer,
                                      side: BorderSide(color: cs.onPrimaryContainer.withValues(alpha: 0.4)),
                                    ),
                                    onPressed: () => createPlaylist(context, tracks: summary.blendTracks),
                                    icon: const AppIcon(Icons.playlist_add_rounded),
                                    label: const Text('Save Blend Playlist'),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (summary.sharedArtists.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Shared Artists (${summary.sharedArtists.length})',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final artist in summary.sharedArtists.take(16))
                            Chip(
                              avatar: const AppIcon(Icons.person_rounded, size: 16),
                              label: Text(artist),
                              side: BorderSide.none,
                              backgroundColor: cs.secondaryContainer,
                              labelStyle: text.labelLarge?.copyWith(color: cs.onSecondaryContainer),
                            ),
                        ],
                      ),
                    ],
                    if (summary.sharedSongs.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Songs You Both Love (${summary.sharedSongs.length})',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      for (final song in summary.sharedSongs.take(8))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Artwork(track: song.toTrack(), size: 42),
                          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => c.playList([song.toTrack()], 0, from: 'Shared Songs'),
                        ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Blend Playlist (${summary.blendTracks.length} songs)',
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad - 8, 0, pad - 8, 32),
              sliver: SliverList.builder(
                itemCount: summary.blendTracks.length,
                itemBuilder: (context, i) => TrackRow(
                  track: summary.blendTracks[i],
                  onTap: () => c.playList(summary.blendTracks, i, from: 'Room Blend'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
