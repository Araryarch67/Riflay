import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/song_notes.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'controls.dart' show formatDuration;
import 'frosted.dart';
import 'smooth_scroll.dart';

/// The current song's notes: tap one to jump there, or write one at the moment playing now.
Future<void> showSongNotes(BuildContext context) {
  final c = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => PlayerScope(
      controller: c,
      child: const SafeArea(child: _SongNotesSheet()),
    ),
  );
}

class _SongNotesSheet extends StatefulWidget {
  const _SongNotesSheet();

  @override
  State<_SongNotesSheet> createState() => _SongNotesSheetState();
}

class _SongNotesSheetState extends State<_SongNotesSheet> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    SongNotes.instance.load().ignore();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final track = c.currentTrack;
    final text = Theme.of(context).textTheme;
    if (track == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListenableBuilder(
        listenable: SongNotes.instance,
        builder: (context, _) {
          final notes = SongNotes.instance.of(track.id);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(tr.songNotes, style: text.titleLarge),
              ),
              if (notes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(tr.songNotesEmpty, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                ),
              Flexible(
                child: SmoothWheel(
                  builder: (_, wheel) => ListView(
                    controller: wheel,
                    shrinkWrap: true,
                    children: [
                      for (final n in notes)
                        ListTile(
                          key: ValueKey('note-${n.at.inMilliseconds}-${n.text}'),
                          leading: Text(formatDuration(n.at), style: text.labelLarge),
                          title: Text(n.text),
                          onTap: () => c.seek(n.at),
                          trailing: IconButton(
                            tooltip: tr.delete,
                            icon: const AppIcon(Icons.delete_outline_rounded),
                            onPressed: () => SongNotes.instance.remove(track.id, n),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('song-note-text'),
                        controller: _text,
                        decoration: InputDecoration(hintText: tr.songNoteHint),
                        onSubmitted: (_) => _add(c, track.id),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StreamBuilder<Duration>(
                      stream: c.player.positionStream,
                      builder: (context, _) => FilledButton(
                        key: const ValueKey('song-note-add'),
                        onPressed: () => _add(c, track.id),
                        child: Text(tr.songNoteAddAt(formatDuration(c.position))),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _add(PlayerController c, String trackId) {
    SongNotes.instance.add(trackId, c.position, _text.text).ignore();
    _text.clear();
  }
}
