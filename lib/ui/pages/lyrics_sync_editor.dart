import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart' show formatDuration;

/// [lines] as an LRC file, each with its time; lines without one are left out.
String linesToLrc(List<(Duration?, String)> lines) {
  String clock(Duration d) {
    final cs = (d.inMilliseconds ~/ 10) % 100;
    return '[${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}.'
        '${cs.toString().padLeft(2, '0')}]';
  }

  return [
    for (final (at, text) in lines)
      if (at != null) '${clock(at)}$text',
  ].join('\n');
}

/// Times [track]'s [lines] by tapping as each one is sung, then keeps them as the song's own lyrics. True once
/// saved.
Future<bool> openLyricsSyncEditor(BuildContext context, PlayerController c, Track track, List<String> lines) async =>
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => LyricsSyncEditor(controller: c, track: track, lines: lines),
      ),
    ) ??
    false;

class LyricsSyncEditor extends StatefulWidget {
  const LyricsSyncEditor({super.key, required this.controller, required this.track, required this.lines});

  final PlayerController controller;
  final Track track;
  final List<String> lines;

  @override
  State<LyricsSyncEditor> createState() => _LyricsSyncEditorState();
}

class _LyricsSyncEditorState extends State<LyricsSyncEditor> {
  late final List<String> _lines = [
    for (final l in widget.lines)
      if (l.trim().isNotEmpty) l.trim(),
  ];
  late final List<Duration?> _times = List.filled(_lines.length, null);
  final _scroll = ScrollController();

  /// The next line a tap times.
  int _next = 0;

  PlayerController get _c => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _tap() {
    if (_next >= _lines.length) return;
    setState(() => _times[_next++] = _c.position);
    _follow();
  }

  /// One line back: its time is cleared and the song goes back a little before the line before it.
  void _undo() {
    if (_next == 0) return;
    setState(() => _times[--_next] = null);
    final before = _next > 0 ? _times[_next - 1] : null;
    _c.seek(before ?? Duration.zero).ignore();
    _follow();
  }

  void _follow() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      (_next * 56.0 - 120).clamp(0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  Future<void> _save() async {
    final lrc = linesToLrc([for (var i = 0; i < _lines.length; i++) (_times[i], _lines[i])]);
    await UserLyrics.save(widget.track, lrc);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = _next >= _lines.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr.syncLyricsTitle),
        actions: [
          TextButton(
            key: const ValueKey('sync-save'),
            onPressed: _next == 0 ? null : _save,
            child: Text(tr.save),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(tr.syncLyricsHint, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemCount: _lines.length,
              itemExtent: 56,
              itemBuilder: (context, i) => ListTile(
                selected: i == _next,
                leading: SizedBox(
                  width: 56,
                  child: Text(_times[i] == null ? '' : formatDuration(_times[i])),
                ),
                title: Text(_lines[i], maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  IconButton.outlined(
                    key: const ValueKey('sync-undo'),
                    tooltip: tr.undo,
                    onPressed: _next == 0 ? null : _undo,
                    icon: const AppIcon(Icons.undo_rounded),
                  ),
                  const SizedBox(width: 8),
                  StreamBuilder<bool>(
                    stream: _c.player.playingStream,
                    builder: (context, _) => IconButton.outlined(
                      onPressed: () => _c.player.playing ? _c.pause() : _c.play(),
                      icon: AppIcon(_c.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('sync-tap'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      onPressed: done ? null : _tap,
                      child: Text(done ? tr.syncLyricsDone : tr.syncLyricsTap),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
