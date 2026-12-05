import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/player_controller.dart';
import '../../services/song_tags.dart';
import '../shell_scope.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_row.dart';
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';

/// Opens a Material 3 bottom sheet to add/remove custom `#tags` on [track].
Future<void> showSongTagsSheet(BuildContext context, Track track) async {
  await SongTags.instance.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _SongTagsSheet(track: track),
  );
}

class _SongTagsSheet extends StatefulWidget {
  const _SongTagsSheet({required this.track});
  final Track track;

  @override
  State<_SongTagsSheet> createState() => _SongTagsSheetState();
}

class _SongTagsSheetState extends State<_SongTagsSheet> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _input.text.trim();
    if (raw.isEmpty) return;
    await SongTags.instance.addTag(widget.track, raw);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: SongTags.instance,
      builder: (context, _) {
        final active = SongTags.instance.tagsFor(widget.track.id);
        final allExisting = [for (final t in SongTags.instance.allTags) t.tag];
        final suggestions = <String>{...active, ...allExisting, ...SongTags.presetTags}.toList();
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Artwork(track: widget.track, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          widget.track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: tr.addCustomTagHint,
                        prefixText: '# ',
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(onPressed: _submit, child: Text(tr.add)),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in suggestions)
                    FilterChip(
                      label: Text('#$tag'),
                      selected: active.contains(tag),
                      showCheckmark: true,
                      onSelected: (_) => SongTags.instance.toggleTag(widget.track, tag),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Full Material 3 page to browse & combine custom `#tags` (`#coding` + `#chill`) into instant queues.
class SongTagsPage extends StatefulWidget {
  const SongTagsPage({super.key});

  @override
  State<SongTagsPage> createState() => _SongTagsPageState();
}

class _SongTagsPageState extends State<SongTagsPage> {
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    SongTags.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;

    return ListenableBuilder(
      listenable: Listenable.merge([SongTags.instance, c.libraryRevision]),
      builder: (context, _) {
        final tags = SongTags.instance.allTags;
        final matches = SongTags.instance.tracksMatching(_selected, c.library);
        final label = _selected.isEmpty ? 'Tagged songs' : _selected.map((t) => '#$t').join(' + ');

        return PageScaffold(
          title: 'Song Tags',
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Song Tags', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(
                                'Combine tags like #coding + #chill to build instant queues.',
                                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (matches.isNotEmpty) ...[
                          FilledButton.icon(
                            onPressed: () => c.playList(matches, 0, from: label),
                            icon: const AppIcon(Icons.play_arrow_rounded),
                            label: Text(tr.play),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: tr.trayShuffle,
                            onPressed: () {
                              final shuffled = [...matches]..shuffle();
                              c.playList(shuffled, 0, from: label);
                            },
                            icon: const AppIcon(Icons.shuffle_rounded),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (tags.isEmpty)
                      Card.filled(
                        margin: EdgeInsets.zero,
                        color: cs.surfaceContainerLow,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: cs.secondaryContainer,
                                foregroundColor: cs.onSecondaryContainer,
                                child: const AppIcon(Icons.label_outline_rounded),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'No tags yet. Open any song\'s ⋯ menu and tap "Tags" to add #coding, #gym, #hujan, or anything you like.',
                                  style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in tags)
                            FilterChip(
                              label: Text('#${t.tag} (${t.count})'),
                              selected: _selected.contains(t.tag),
                              onSelected: (on) => setState(() {
                                if (on) {
                                  _selected.add(t.tag);
                                } else {
                                  _selected.remove(t.tag);
                                }
                              }),
                            ),
                          if (_selected.isNotEmpty)
                            ActionChip(
                              avatar: const AppIcon(Icons.clear_all_rounded, size: 18),
                              label: Text(tr.clear),
                              onPressed: () => setState(_selected.clear),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (tags.isNotEmpty && matches.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
                  child: Text(
                    'No songs match all selected tags.',
                    style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad - 8, 0, pad - 8, 32),
                sliver: SliverList.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) => TrackRow(
                    track: matches[i],
                    onTap: () => c.playList(matches, i, from: label),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
