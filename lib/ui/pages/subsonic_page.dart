import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/server_offline_cache.dart';
import '../../services/subsonic.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Accounts & services › Music sources › OpenSubsonic / Navidrome:
/// connect to a self-hosted media server, browse albums & playlists, search, and stream lossless directly.
class SubsonicPage extends StatefulWidget {
  const SubsonicPage({super.key});

  @override
  State<SubsonicPage> createState() => _SubsonicPageState();
}

class _SubsonicPageState extends State<SubsonicPage> {
  final _client = SubsonicClient.instance;
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  bool _losslessRaw = true;
  bool _busy = false;
  String? _statusError;
  String? _statusOk;

  List<SubsonicAlbum> _albums = const [];
  List<SubsonicPlaylist> _playlists = const [];
  List<Track> _searchSongs = const [];
  bool _loadingLibrary = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _client.load();
    final cfg = _client.config;
    if (cfg != null && mounted) {
      _urlCtrl.text = cfg.serverUrl;
      _userCtrl.text = cfg.username;
      _passCtrl.text = cfg.password;
      _losslessRaw = cfg.losslessRaw;
      setState(() {});
      await _loadBrowse();
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final url = _urlCtrl.text.trim();
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;
    if (url.isEmpty || user.isEmpty || pass.isEmpty) {
      setState(() => _statusError = tr.subsonicFillAllFields);
      return;
    }
    setState(() {
      _busy = true;
      _statusError = null;
      _statusOk = null;
    });
    try {
      final server = await _client.connect(
        SubsonicConfig(serverUrl: url, username: user, password: pass, losslessRaw: _losslessRaw),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusOk = tr.subsonicConnectedTo(server);
      });
      await _loadBrowse();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusError = '$e';
      });
    }
  }

  Future<void> _disconnect() async {
    await _client.disconnect();
    if (!mounted) return;
    setState(() {
      _albums = const [];
      _playlists = const [];
      _searchSongs = const [];
      _statusOk = null;
      _statusError = null;
    });
  }

  Future<void> _loadBrowse() async {
    if (!_client.connected) return;
    setState(() => _loadingLibrary = true);
    try {
      final results = await Future.wait([_client.newestAlbums(), _client.playlists()]);
      if (!mounted) return;
      setState(() {
        _albums = results[0] as List<SubsonicAlbum>;
        _playlists = results[1] as List<SubsonicPlaylist>;
        _loadingLibrary = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLibrary = false;
        _statusError = '$e';
      });
    }
  }

  Future<void> _runSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      setState(() => _searchSongs = const []);
      return;
    }
    setState(() => _loadingLibrary = true);
    try {
      final res = await _client.search(q);
      if (!mounted) return;
      setState(() {
        _searchSongs = res.songs;
        _loadingLibrary = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLibrary = false;
        _statusError = '$e';
      });
    }
  }

  Future<void> _playAlbum(SubsonicAlbum album) async {
    final c = PlayerScope.read(context);
    try {
      final tracks = await _client.albumTracks(album.id);
      final resolved = [for (final t in tracks) await ServerOfflineCache.instance.resolve(t)];
      if (resolved.isNotEmpty) await c.playList(resolved, 0, from: album.name);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _pinAlbum(SubsonicAlbum album) async {
    try {
      final tracks = await _client.albumTracks(album.id);
      final saved = await ServerOfflineCache.instance.pinTracks(tracks);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.serverOfflinePinned(saved))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _playPlaylist(SubsonicPlaylist playlist) async {
    final c = PlayerScope.read(context);
    try {
      final tracks = await _client.playlistTracks(playlist.id);
      final resolved = [for (final t in tracks) await ServerOfflineCache.instance.resolve(t)];
      if (resolved.isNotEmpty) await c.playList(resolved, 0, from: playlist.name);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final c = PlayerScope.read(context);

    return PageScaffold(
      title: tr.subsonicTitle,
      onRefresh: _client.connected ? _loadBrowse : null,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _client,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr.subsonicSubtitle, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _urlCtrl,
                    decoration: InputDecoration(
                      labelText: tr.subsonicServerUrl,
                      hintText: 'https://music.example.com',
                      filled: true,
                      fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _userCtrl,
                          decoration: InputDecoration(
                            labelText: tr.subsonicUsername,
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _passCtrl,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: tr.subsonicPassword,
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr.subsonicLosslessRaw),
                    subtitle: Text(tr.subsonicLosslessRawSubtitle, style: muted),
                    value: _losslessRaw,
                    onChanged: (v) => setState(() => _losslessRaw = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _connect,
                        icon: _busy
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const AppIcon(Icons.dns_rounded, size: 18),
                        label: Text(tr.subsonicConnect),
                      ),
                      if (_client.connected) ...[
                        const SizedBox(width: 12),
                        OutlinedButton(onPressed: _busy ? null : _disconnect, child: Text(tr.disconnect)),
                      ],
                    ],
                  ),
                  if (_statusOk != null) ...[
                    const SizedBox(height: 8),
                    Text(_statusOk!, style: text.bodySmall?.copyWith(color: cs.primary)),
                  ],
                  if (_statusError != null) ...[
                    const SizedBox(height: 8),
                    Text(_statusError!, style: text.bodySmall?.copyWith(color: cs.error)),
                  ],
                  if (_client.connected) ...[
                    const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider(height: 1)),
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        prefixIcon: const AppIcon(Icons.search_rounded),
                        hintText: tr.subsonicSearchHint,
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      textInputAction: TextInputAction.search,
                      onSubmitted: _runSearch,
                    ),
                    if (_loadingLibrary)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LinearProgressIndicator()),
                    if (_searchSongs.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(tr.songs, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      for (var i = 0; i < _searchSongs.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.music_note_rounded),
                          title: Text(_searchSongs[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            [
                              _searchSongs[i].artist,
                              if (_searchSongs[i].qualityLabel != null) _searchSongs[i].qualityLabel!,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                          onTap: () => unawaited(c.playList(_searchSongs, i, from: tr.subsonicTitle)),
                        ),
                    ],
                    if (_albums.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(tr.albums, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      for (final album in _albums)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.album_outlined),
                          title: Text(album.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            [
                              album.artist,
                              if (album.year != null) '${album.year}',
                            ].where((s) => s.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const AppIcon(Icons.download_for_offline_outlined, size: 20),
                                tooltip: tr.serverOfflinePin,
                                onPressed: () => _pinAlbum(album),
                              ),
                              const AppIcon(Icons.play_arrow_rounded),
                            ],
                          ),
                          onTap: () => _playAlbum(album),
                        ),
                    ],
                    if (_playlists.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(tr.playlists, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      for (final pl in _playlists)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.playlist_play_rounded),
                          title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${pl.songCount}', style: muted),
                          trailing: const AppIcon(Icons.play_arrow_rounded),
                          onTap: () => _playPlaylist(pl),
                        ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
