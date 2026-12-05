import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/track.dart' show UserPlaylist;
import '../../services/language.dart';
import '../../services/library_tools.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Library › Library tools: M3U8/XSPF playlist export, Auto-Organize files, and MusicBrainz lookup.
class LibraryToolsPage extends StatefulWidget {
  const LibraryToolsPage({super.key});

  @override
  State<LibraryToolsPage> createState() => _LibraryToolsPageState();
}

class _LibraryToolsPageState extends State<LibraryToolsPage> {
  final _patternCtrl = TextEditingController(text: LibraryOrganizer.defaultPattern);
  final _mbTitleCtrl = TextEditingController();
  final _mbArtistCtrl = TextEditingController();

  bool _busy = false;
  bool _copyOnly = true;
  List<MusicBrainzMatch> _mbHits = const [];
  String? _status;

  @override
  void dispose() {
    _patternCtrl.dispose();
    _mbTitleCtrl.dispose();
    _mbArtistCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportPlaylist(UserPlaylist pl, {required bool xspf}) async {
    final c = PlayerScope.read(context);
    final tracks = c.playlistCollection(pl).tracks;
    final content = xspf ? PlaylistExporter.toXspf(pl.name, tracks) : PlaylistExporter.toM3u8(pl.name, tracks);
    final ext = xspf ? 'xspf' : 'm3u8';
    final safe = LibraryOrganizer.sanitizeSegment(pl.name, fallback: 'playlist');
    final saved = await FilePicker.saveFile(
      dialogTitle: tr.exportPlaylistTitle,
      fileName: '$safe.$ext',
      bytes: utf8.encode(content),
      type: FileType.custom,
      allowedExtensions: [ext],
    );
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.savedFile('$safe.$ext'))));
    }
  }

  Future<void> _organize() async {
    final c = PlayerScope.read(context);
    final dir = await FilePicker.getDirectoryPath(dialogTitle: tr.autoOrganizeTitle);
    if (dir == null) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final moved = await LibraryOrganizer.organize(
        c.library,
        rootDir: dir,
        pattern: _patternCtrl.text.trim().isEmpty ? LibraryOrganizer.defaultPattern : _patternCtrl.text.trim(),
        copyOnly: _copyOnly,
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _status = tr.autoOrganizeDone(moved);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '$e';
        });
      }
    }
  }

  Future<void> _lookupMb() async {
    if (_mbTitleCtrl.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final hits = await MusicBrainzTagger.lookup(title: _mbTitleCtrl.text, artist: _mbArtistCtrl.text);
      if (mounted) {
        setState(() {
          _mbHits = hits;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return PageScaffold(
      title: tr.libraryToolsTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr.exportPlaylistTitle, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr.exportPlaylistSubtitle, style: muted),
                const SizedBox(height: 8),
                if (c.playlists.isEmpty)
                  Text(tr.noPlaylistsYet, style: muted)
                else
                  for (final pl in c.playlists)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(onPressed: () => _exportPlaylist(pl, xspf: false), child: const Text('M3U8')),
                          TextButton(onPressed: () => _exportPlaylist(pl, xspf: true), child: const Text('XSPF')),
                        ],
                      ),
                    ),
                const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider(height: 1)),
                Text(tr.autoOrganizeTitle, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr.autoOrganizeSubtitle, style: muted),
                const SizedBox(height: 12),
                TextField(
                  controller: _patternCtrl,
                  decoration: InputDecoration(labelText: tr.autoOrganizePattern, border: const OutlineInputBorder()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr.autoOrganizeCopyOnly),
                  value: _copyOnly,
                  onChanged: _busy ? null : (v) => setState(() => _copyOnly = v),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : _organize,
                    icon: const AppIcon(Icons.drive_file_move_outlined, size: 18),
                    label: Text(tr.autoOrganizeRun),
                  ),
                ),
                if (_status != null) ...[const SizedBox(height: 8), Text(_status!, style: muted)],
                const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider(height: 1)),
                Text(tr.musicBrainzTitle, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(tr.musicBrainzSubtitle, style: muted),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _mbTitleCtrl,
                        decoration: InputDecoration(labelText: tr.title, border: const OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _mbArtistCtrl,
                        decoration: InputDecoration(labelText: tr.artist, border: const OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : _lookupMb,
                    icon: const AppIcon(Icons.search_rounded, size: 18),
                    label: Text(tr.musicBrainzLookup),
                  ),
                ),
                for (final hit in _mbHits)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const AppIcon(Icons.album_outlined),
                    title: Text('${hit.title} — ${hit.artist}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [if (hit.album != null) hit.album!, if (hit.year != null) '${hit.year}'].join(' · '),
                      style: muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
