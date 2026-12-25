import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/track.dart';
import '../../services/audio_analysis.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../../services/youtube_links.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/item_picker.dart';
import '../widgets/menus.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart' show createPlaylist;
import '../widgets/app_icon.dart';

class QueuePage extends StatefulWidget {
  const QueuePage({super.key});

  @override
  State<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends State<QueuePage> {
  final _playingRow = GlobalKey();

  @override
  Widget build(BuildContext context) => VisiblePlayerBuilder(
    builder: (context, c) =>
        ListenableBuilder(listenable: ListenTogether.of(c), builder: (context, _) => _build(context, c)),
  );

  Widget _build(BuildContext context, PlayerController c) {
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final session = ListenTogether.of(c);
    final guest = session.role == ListenRole.guest;
    final current = guest ? session.hostTrack?.toTrack() : c.currentTrack;
    final upNext = guest ? [for (final song in session.upNext) song.toTrack()] : c.upNext;
    // Each entry by its place after the current song: a song can be queued twice, so not by its id.
    final sequence = c.sequenceState;
    final sources = sequence.sequence.skip((sequence.currentIndex ?? -1) + 1).toList();
    final eta = <String?>[];
    var time = !guest && c.isPlaying && !c.player.shuffleModeEnabled && c.duration != null
        ? DateTime.now().add((c.duration! - c.position) * (1 / c.player.speed))
        : null;
    for (var i = 0; i < upNext.length; i++) {
      eta.add(time == null ? null : TimeOfDay.fromDateTime(time).format(context));
      if (time != null && i < sources.length && !c.skipping(sources[i]) && !c.passesOver(sources[i])) {
        final length = upNext[i].duration;
        time = length == null || c.stopping(sources[i]) ? null : time.add(length * (1 / c.player.speed));
      }
    }
    Future<void> remove(int i) async {
      if (!ExtraFeature.undoRemoval.enabled) {
        await c.removeFromQueue(i);
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      final undo = await c.removeUpcomingWithUndo((c.queueIndex ?? -1) + 1 + i);
      if (undo == null || !context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(tr.removedFrom(tr.queue)),
          action: SnackBarAction(label: tr.undo, onPressed: undo),
        ),
      );
    }

    // The queue's own choices, at the top of the song's ⋯ menu: one menu per row, so the title keeps the room.
    List<PopupMenuEntry<void>> Function() queueMenu(int i) => () {
      if (i >= sources.length) return const [];
      final source = sources[i];
      Future<void> moveAfter() async {
        final targets = sources.where((s) => s != source).toList();
        final target = await pickListItem(context, tr.insertAfter, targets, (s) => (s.tag as Track).title);
        if (target == null) return;
        final seq = c.sequenceState;
        final offset = (seq.currentIndex ?? -1) + 1;
        final from = seq.sequence.indexOf(source) - offset, after = seq.sequence.indexOf(target) - offset;
        if (from >= 0 && after >= 0) await c.moveInQueue(from, from < after ? after : after + 1);
      }

      return [
        for (final (label, icon, checked, action) in [
          (tr.skipOnce, Icons.skip_next_rounded, c.skipping(source), () => c.toggleSkip(source)),
          (tr.stopAfter, Icons.stop_circle_outlined, c.stopping(source), () => c.toggleStop(source)),
          if (sources.length > 1) (tr.insertAfter, Icons.low_priority_rounded, null, moveAfter),
          (tr.removeFromQueue, Icons.playlist_remove_rounded, null, () => remove(i)),
        ])
          PopupMenuItem<void>(
            onTap: action,
            child: Semantics(
              checked: checked,
              child: MenuRow(leading: AppIcon(checked == true ? Icons.check_rounded : icon), title: Text(label)),
            ),
          ),
      ];
    };

    /// Skip once or Stop after, set on a song: a small mark by its menu (the menu itself no longer shows it).
    Widget? mark(int i) {
      if (i >= sources.length) return null;
      final source = sources[i];
      final instrumental = c.passesOver(source);
      final icon = c.skipping(source) || instrumental
          ? Icons.skip_next_rounded
          : c.stopping(source)
          ? Icons.stop_circle_outlined
          : null;
      return icon == null
          ? null
          : Tooltip(
              message: c.skipping(source)
                  ? tr.skipOnce
                  : instrumental
                  ? tr.skipInstrumentals
                  : tr.stopAfter,
              child: AppIcon(icon, size: 18, color: AppColors.accent),
            );
    }

    final entries = [for (final (i, t) in upNext.indexed) (place: i, track: t)];
    final queued = [
      for (final e in entries)
        if (guest || !c.isAutoplayed(e.track)) e,
    ];
    final autoplayed = [
      for (final e in entries)
        if (!guest && c.isAutoplayed(e.track)) e,
    ];
    final place = {for (final e in entries) e: e.place};
    // Keys that follow an entry as it moves: its song and how many times that song came before it.
    final seen = <String, int>{};
    final keys = {
      for (final e in entries) e: ValueKey('${e.track.id}#${seen.update(e.track.id, (n) => n + 1, ifAbsent: () => 0)}'),
    };
    final cs = Theme.of(context).colorScheme;
    final pad = shell.compact ? 16.0 : 24.0;
    final hPad = EdgeInsets.symmetric(horizontal: shell.compact ? 12 : 16);

    return PageScaffold(
      title: tr.queue,
      onRefresh: !guest && current != null
          ? () async {
              if (!c.regenerating) await c.regenerateQueue();
            }
          : null,
      actions: [
        if (VideosLink.of([
              for (final t in [?current, ...upNext]) ?t.videoId,
            ])
            case final link?)
          IconButton(
            key: const ValueKey('share-queue'),
            tooltip: tr.shareQueue,
            icon: const AppIcon(Icons.share_rounded),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: link.canonicalUrl));
              messenger.showSnackBar(SnackBar(content: Text(tr.shareQueueCopied(link.videoIds.length))));
            },
          ),
        if (ExtraFeature.jumpToPlaying.enabled && current != null)
          IconButton(
            tooltip: tr.jumpToPlaying,
            icon: const AppIcon(Icons.my_location_rounded),
            onPressed: () {
              if (_playingRow.currentContext case final row?) {
                Scrollable.ensureVisible(row, duration: LayoutPrefs.dur(const Duration(milliseconds: 260)));
              }
            },
          ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
            child: LayoutBuilder(
              // Beside a video or in a narrow panel the labelled Save button leaves the title no room.
              builder: (context, box) => Row(
                children: [
                  Expanded(
                    child: Text(tr.queue, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  if (!guest && current != null) ...[
                    IconButton.filledTonal(
                      tooltip: tr.regenerateQueue,
                      icon: const AppIcon(Icons.refresh_rounded),
                      onPressed: c.regenerating
                          ? null
                          : () async {
                              final ok = await c.regenerateQueue();
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(tr.queueRefreshFailed)));
                              }
                            },
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!guest && upNext.length > 1) ...[
                    PopupMenuButton<_QueueSortMode>(
                      tooltip: tr.smartSortQueue,
                      onSelected: (mode) => _smartSortQueue(context, c, upNext, mode),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _QueueSortMode.energyUp,
                          child: MenuRow(leading: AppIcon(Icons.trending_up_rounded), title: Text(tr.sortEnergyUp)),
                        ),
                        PopupMenuItem(
                          value: _QueueSortMode.energyDown,
                          child: MenuRow(leading: AppIcon(Icons.trending_down_rounded), title: Text(tr.sortWindDown)),
                        ),
                        PopupMenuDivider(),
                        PopupMenuItem(
                          value: _QueueSortMode.durationAsc,
                          child: MenuRow(leading: AppIcon(Icons.timer_outlined), title: Text(tr.sortShortestFirst)),
                        ),
                        PopupMenuItem(
                          value: _QueueSortMode.durationDesc,
                          child: MenuRow(
                            leading: AppIcon(Icons.hourglass_bottom_rounded),
                            title: Text(tr.sortLongestFirst),
                          ),
                        ),
                        PopupMenuItem(
                          value: _QueueSortMode.artist,
                          child: MenuRow(leading: AppIcon(Icons.person_outline_rounded), title: Text(tr.sortArtistAZ)),
                        ),
                        PopupMenuItem(
                          value: _QueueSortMode.title,
                          child: MenuRow(leading: AppIcon(Icons.sort_by_alpha_rounded), title: Text(tr.sortTitleAZ)),
                        ),
                      ],
                      child: IgnorePointer(
                        child: IconButton.filledTonal(
                          tooltip: tr.smartSortQueue,
                          icon: const AppIcon(Icons.sort_rounded),
                          onPressed: () {},
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!guest && upNext.isNotEmpty) ...[
                    IconButton.filledTonal(
                      tooltip: tr.clearUpcomingQueue,
                      icon: const AppIcon(Icons.playlist_remove_rounded),
                      onPressed: () async {
                        final clear = await confirmDialog(
                          context,
                          title: tr.clearUpcomingQueueQuestion,
                          body: tr.clearUpcomingQueueBody,
                          confirmLabel: tr.clear,
                          destructive: true,
                        );
                        if (!clear || !context.mounted) return;
                        try {
                          await c.clearUpcomingQueue();
                        } catch (e) {
                          debugPrint('Clear upcoming queue: $e');
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.clearQueueFailed)));
                          }
                        }
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (current != null || upNext.isNotEmpty)
                    // The song playing and everything after it, autoplay included: what the page shows.
                    if (shell.compact || box.maxWidth < 480)
                      IconButton.filledTonal(
                        tooltip: tr.saveAsPlaylist,
                        onPressed: () => createPlaylist(context, tracks: [?current, ...upNext]),
                        icon: const AppIcon(Icons.playlist_add_rounded),
                      )
                    else
                      FilledButton.tonalIcon(
                        onPressed: () => createPlaylist(context, tracks: [?current, ...upNext]),
                        icon: const AppIcon(Icons.playlist_add_rounded),
                        label: Text(tr.saveAsPlaylist),
                      ),
                ],
              ),
            ),
          ),
        ),
        if (current == null && upNext.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(pad),
              child: Card.filled(
                margin: EdgeInsets.zero,
                color: cs.surfaceContainerLow,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: cs.secondaryContainer,
                        foregroundColor: cs.onSecondaryContainer,
                        child: const AppIcon(Icons.queue_music_rounded),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          guest ? tr.waitingForHost(session.hostName ?? tr.theHost) : tr.queueEmpty,
                          style: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else ...[
          if (current != null) ...[
            SliverToBoxAdapter(child: SectionTitle(tr.nowPlaying)),
            SliverPadding(
              padding: hPad,
              sliver: SliverToBoxAdapter(
                child: Card.filled(
                  margin: EdgeInsets.zero,
                  color: cs.primaryContainer.withValues(alpha: 0.24),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: TrackRow(
                      key: _playingRow,
                      track: current,
                      index: 1,
                      slim: true,
                      currentOccurrence: true,
                      onTap: guest ? null : c.togglePlay,
                      // Titles and artists too long for the row slide by to be read whole (rows are narrow here).
                      marquee: true,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (queued.isNotEmpty) ...[
            SectionTitleSliver(
              title: guest
                  ? tr.listeningWith(session.hostName ?? tr.theHost)
                  : c.playingFrom == null
                  ? tr.nextUp
                  : tr.nextFrom(c.playingFrom!),
            ),
            SliverPadding(
              padding: hPad,
              // Dragged by the handle (held and dragged on a phone) to play sooner or later; the ⋯ menu or a swipe takes one out.
              sliver: guest
                  ? SliverList.builder(
                      itemCount: queued.length,
                      itemBuilder: (context, i) => TrackRow(
                        key: keys[queued[i]],
                        track: queued[i].track,
                        index: i + 2,
                        slim: true,
                        currentOccurrence: false,
                        onTap: null,
                        marquee: true,
                      ),
                    )
                  : SliverReorderableList(
                      itemCount: queued.length,
                      onReorderItem: (from, to) => c.moveInQueue(place[queued[from]]!, place[queued[to]]!),
                      // Phone Queue is scoped inside a root route. The drag overlay
                      // sits above that scope, so carry the row's layout with it.
                      proxyDecorator: (child, _, _) =>
                          shell.wrap(Material(color: AppColors.of(context).elevated, elevation: 6, child: child)),
                      itemBuilder: (context, i) => _QueueRow(
                        key: keys[queued[i]],
                        track: queued[i].track,
                        index: i + 2,
                        dragIndex: i,
                        menuItems: queueMenu(queued[i].place),
                        mark: mark(queued[i].place),
                        eta: eta[queued[i].place],
                        onTap: () => c.playQueueItem(queued[i].track),
                        onRemove: () => remove(queued[i].place),
                      ),
                    ),
            ),
          ],
          if (!guest)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad - 16, 16, pad - 16, 0),
                child: SwitchListTile(
                  title: Text(tr.autoplay),
                  subtitle: Text(tr.autoplaySubtitle, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                  value: c.autoplay,
                  onChanged: c.setAutoplay,
                ),
              ),
            ),
          if (autoplayed.isNotEmpty) ...[
            SectionTitleSliver(title: tr.autoplaySimilar),
            SliverPadding(
              padding: hPad,
              sliver: SliverList.builder(
                itemCount: autoplayed.length,
                itemBuilder: (context, i) => _QueueRow(
                  key: keys[autoplayed[i]],
                  track: autoplayed[i].track,
                  index: queued.length + i + 2,
                  menuItems: queueMenu(autoplayed[i].place),
                  mark: mark(autoplayed[i].place),
                  eta: eta[autoplayed[i].place],
                  onTap: () => c.playQueueItem(autoplayed[i].track),
                  onRemove: () => remove(autoplayed[i].place),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class SectionTitleSliver extends StatelessWidget {
  const SectionTitleSliver({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(child: SectionTitle(title));
}

/// A song in the queue, its cover and title first: tap to play it now, the ⋯ menu for Skip once, Stop after,
/// Insert after and Remove (with the song's own choices below), a swipe to take it out. In Next up it moves by its
/// handle on a computer, or held and dragged on a phone; when it starts shows on a computer, where there is room.
class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.track,
    required this.index,
    required this.onTap,
    required this.onRemove,
    this.dragIndex,
    required this.menuItems,
    this.mark,
    this.eta,
  });

  final Track track;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  /// Its place in a reorderable list; null where songs can't be moved.
  final int? dragIndex;
  final List<PopupMenuEntry<void>> Function() menuItems;
  final Widget? mark;
  final String? eta;

  @override
  Widget build(BuildContext context) {
    final compact = ShellScope.of(context).compact;
    final muted = AppColors.of(context).textSecondary;
    final song = TrackRow(
      track: track,
      index: index,
      slim: true,
      currentOccurrence: false,
      onTap: onTap,
      marquee: true,
      menuItems: menuItems,
    );
    Widget row = Row(
      children: [
        Expanded(child: song),
        ?mark,
        if (!compact && eta != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              eta!,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: muted, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        if (!compact)
          if (dragIndex case final i?)
            ReorderableDragStartListener(
              index: i,
              child: Tooltip(
                message: tr.dragToMove,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: AppIcon(Icons.drag_handle_rounded, color: muted),
                ),
              ),
            ),
      ],
    );
    if (compact) {
      if (dragIndex case final i?) row = ReorderableDelayedDragStartListener(index: i, child: row);
    }
    return Dismissible(
      key: ValueKey('dismiss-${key.hashCode}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: Theme.of(context).colorScheme.error.withValues(alpha: 0.25),
        child: const AppIcon(Icons.delete_outline_rounded),
      ),
      child: Material(type: MaterialType.transparency, child: row),
    );
  }
}

enum _QueueSortMode { energyUp, energyDown, durationAsc, durationDesc, artist, title }

/// Estimates track energy/tempo score from measured AudioAnalysis (LUFS + dynamic range)
/// with a lightweight metadata fallback when audio analysis hasn't run on a track yet.
double _energyScore(Track t) {
  final path = AudioAnalysis.fileOf(t);
  final report = path != null ? AudioAnalysis.savedFor(path) : null;
  if (report != null && report.lufs != null) {
    // Louder LUFS (closer to -5 vs -20) and tighter DR (DR5 vs DR14) correlate strongly with higher energy/BPM.
    final lufsNorm = ((report.lufs! + 24.0) / 18.0).clamp(0.0, 1.0);
    final drNorm = report.dr != null ? (1.0 - ((report.dr! - 4) / 12.0).clamp(0.0, 1.0)) : 0.5;
    return lufsNorm * 0.65 + drNorm * 0.35;
  }
  // Heuristic fallback for streamed/unanalyzed tracks.
  var score = 0.5;
  final text = '${t.title} ${t.artist} ${t.album ?? ''}'.toLowerCase();
  if (RegExp(r'acoustic|ballad|piano|lofi|lo-fi|chill|sleep|ambient|slowed|lullaby').hasMatch(text)) {
    score -= 0.28;
  }
  if (RegExp(r'remix|phonk|edm|rock|metal|hyper|nightcore|sped up|bass|club|dance|trap|hardstyle').hasMatch(text)) {
    score += 0.28;
  }
  final secs = t.duration?.inSeconds ?? 210;
  if (secs > 300) score -= 0.08;
  if (secs < 170) score += 0.08;
  return score.clamp(0.0, 1.0);
}

Future<void> _smartSortQueue(BuildContext context, PlayerController c, List<Track> upNext, _QueueSortMode mode) async {
  if (upNext.length < 2) return;
  final indices = List<int>.generate(upNext.length, (i) => i);
  final scores = mode == _QueueSortMode.energyUp || mode == _QueueSortMode.energyDown
      ? [for (final t in upNext) _energyScore(t)]
      : const <double>[];

  indices.sort(
    (a, b) => switch (mode) {
      _QueueSortMode.energyUp => scores[a].compareTo(scores[b]),
      _QueueSortMode.energyDown => scores[b].compareTo(scores[a]),
      _QueueSortMode.durationAsc => (upNext[a].duration?.inSeconds ?? 999999).compareTo(
        upNext[b].duration?.inSeconds ?? 999999,
      ),
      _QueueSortMode.durationDesc => (upNext[b].duration?.inSeconds ?? 0).compareTo(upNext[a].duration?.inSeconds ?? 0),
      _QueueSortMode.artist => upNext[a].artist.toLowerCase().compareTo(upNext[b].artist.toLowerCase()),
      _QueueSortMode.title => upNext[a].title.toLowerCase().compareTo(upNext[b].title.toLowerCase()),
    },
  );

  final current = List<int>.generate(upNext.length, (i) => i);
  for (var target = 0; target < indices.length; target++) {
    final desired = indices[target];
    final from = current.indexOf(desired);
    if (from != target && from >= 0) {
      await c.moveInQueue(from, target);
      final moved = current.removeAt(from);
      current.insert(target, moved);
    }
  }
  if (!context.mounted) return;
  final label = switch (mode) {
    _QueueSortMode.energyUp => tr.sortEnergyUp,
    _QueueSortMode.energyDown => tr.sortWindDown,
    _QueueSortMode.durationAsc => tr.sortShortestFirst,
    _QueueSortMode.durationDesc => tr.sortLongestFirst,
    _QueueSortMode.artist => tr.sortArtistAZ,
    _QueueSortMode.title => tr.sortTitleAZ,
  };
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.queueSorted(label))));
}
