import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/jellyfin.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/server_offline_cache.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Accounts & services › Music sources › Jellyfin:
/// connect to a self-hosted Jellyfin server, browse albums & playlists, pin offline, and stream lossless.
class JellyfinPage extends StatefulWidget {
  const JellyfinPage({super.key});

  @override
  State<JellyfinPage> createState() => _JellyfinPageState();
}

class _JellyfinPageState extends State<JellyfinPage> {
  final _client = JellyfinClient.instance;
  final _cache = ServerOfflineCache.instance;
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  bool _lossless = true;
  bool _busy = false;
  bool _loadingLibrary = false;
  String? _statusError;
  String? _statusOk;

  List<JellyfinCollection> _albums = const [];
  List<JellyfinCollection> _playlists = const [];
  List<Track> _searchSongs = const [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([_client.load(), _cache.load()]);
    final cfg = _client.config;
    if (cfg != null && mounted) {
      _urlCtrl.text = cfg.serverUrl;
      _userCtrl.text = cfg.username;
      _lossless = cfg.losslessStatic;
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
    if (url.isEmpty || user.isEmpty) {
      setState(() => _statusError = tr.subsonicFillAllFields);
      return;
    }
    setState(() {
      _busy = true;
      _statusError = null;
      _statusOk = null;
    });
    try {
      final who = await _client.connect(serverUrl: url, username: user, password: pass, losslessStatic: _lossless);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusOk = tr.subsonicConnectedTo('Jellyfin ($who)');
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
      final res = await Future.wait([_client.recentAlbums(), _client.playlists()]);
      if (!mounted) return;
      setState(() {
        _albums = res[0];
        _playlists = res[1];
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

  Future<void> _runSearch(String q) async {
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      setState(() => _searchSongs = const []);
      return;
    }
    setState(() => _loadingLibrary = true);
    try {
      final hits = await _client.searchSongs(trimmed);
      if (!mounted) return;
      setState(() {
        _searchSongs = hits;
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

  Future<void> _playCollection(JellyfinCollection col) async {
    final c = PlayerScope.read(context);
    try {
      final tracks = await _client.parentTracks(col.id);
      final resolved = [for (final t in tracks) await _cache.resolve(t)];
      if (resolved.isNotEmpty) await c.playList(resolved, 0, from: col.name);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _pinCollection(JellyfinCollection col) async {
    try {
      final tracks = await _client.parentTracks(col.id);
      final saved = await _cache.pinTracks(tracks);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.serverOfflinePinned(saved))));
      }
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
      title: tr.jellyfinTitle,
      onRefresh: _client.connected ? _loadBrowse : null,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: Listenable.merge([_client, _cache]),
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr.jellyfinSubtitle, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _urlCtrl,
                    decoration: InputDecoration(
                      labelText: tr.subsonicServerUrl,
                      hintText: 'https://jellyfin.example.com',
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
                    value: _lossless,
                    onChanged: (v) => setState(() => _lossless = v),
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
                      for (var i = 0; i < _searchSongs.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: AppIcon(
                            _cache.isPinned(_searchSongs[i].id)
                                ? Icons.download_done_rounded
                                : Icons.music_note_rounded,
                          ),
                          title: Text(_searchSongs[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            _searchSongs[i].artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                          trailing: IconButton(
                            icon: const AppIcon(Icons.download_for_offline_outlined, size: 20),
                            tooltip: tr.serverOfflinePin,
                            onPressed: () => unawaited(_cache.pinTracks([_searchSongs[i]])),
                          ),
                          onTap: () async {
                            final resolved = [for (final t in _searchSongs) await _cache.resolve(t)];
                            unawaited(c.playList(resolved, i, from: tr.jellyfinTitle));
                          },
                        ),
                    ],
                    if (_albums.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(tr.albums, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      for (final album in _albums)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.album_outlined),
                          title: Text(album.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: album.subtitle.isEmpty ? null : Text(album.subtitle, style: muted),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const AppIcon(Icons.download_for_offline_outlined, size: 20),
                                tooltip: tr.serverOfflinePin,
                                onPressed: () => _pinCollection(album),
                              ),
                              const AppIcon(Icons.play_arrow_rounded),
                            ],
                          ),
                          onTap: () => _playCollection(album),
                        ),
                    ],
                    if (_playlists.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(tr.playlists, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      for (final pl in _playlists)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.playlist_play_rounded),
                          title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const AppIcon(Icons.download_for_offline_outlined, size: 20),
                                tooltip: tr.serverOfflinePin,
                                onPressed: () => _pinCollection(pl),
                              ),
                              const AppIcon(Icons.play_arrow_rounded),
                            ],
                          ),
                          onTap: () => _playCollection(pl),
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
