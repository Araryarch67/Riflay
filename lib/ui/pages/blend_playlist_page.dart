import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/language.dart';

import '../../models/track.dart';
import '../../services/blend_session.dart';
import '../../services/play_history.dart';
import '../../services/saved_blends.dart';
import '../../services/player_controller.dart';
import '../../services/youtube_music_account.dart';
import '../shell_scope.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart' show createPlaylist;
import 'blend_story.dart';
import 'listen_qr.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';
import '../widgets/blend_art.dart';

enum _BlendSetupMode { create, join }

enum _BlendResultTab { blend, partner, shared }

/// A selectable local or YouTube Music playlist source to share in a Blend.
class _BlendSource {
  const _BlendSource({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.tracks,
    this.remotePlaylist,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Track>? tracks;
  final RemotePlaylist? remotePlaylist;
}

/// Standalone Material 3 page to exchange playlists via a 10-character code (or QR)
/// so two friends can access each other's playlists and create a Blended playlist.
class BlendPlaylistPage extends StatefulWidget {
  const BlendPlaylistPage({super.key, this.initialCode, this.savedId});

  final String? initialCode;

  /// A Blend kept in the Library to open, instead of starting a new one.
  final String? savedId;

  @override
  State<BlendPlaylistPage> createState() => _BlendPlaylistPageState();
}

class _BlendPlaylistPageState extends State<BlendPlaylistPage> {
  final _session = BlendSession();
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();

  late _BlendSetupMode _setupMode = widget.initialCode != null ? _BlendSetupMode.join : _BlendSetupMode.create;
  _BlendResultTab _resultTab = _BlendResultTab.blend;
  final _selectedSourceIds = <String>{};
  bool _loadingTracks = false;

  /// The name was typed here, so the account name no longer fills it in.
  bool _nameTouched = false;

  /// The saved Blend shown, and the one a running swap updates ("Sync").
  late String? _savedId = widget.savedId;
  String? _syncId;
  int _savedShuffle = 0;
  (SavedBlend, int, int, BlendResult)? _todayCache;

  /// Saved Blends already refreshed while this page is open: once each, not on every rebuild.
  final _refreshed = <String>{};
  (int, List<Track>)? _tasteCache;
  BlendPlaylistPayload? _storyShownFor;

  static const _namePrefsKey = 'blend.name.v1';

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null) {
      _codeController.text = widget.initialCode!;
    }
    _session.addListener(_onSession);
    unawaited(SavedBlends.instance.load());
    unawaited(_loadName());
  }

  Future<void> _loadName() async {
    final name = (await SharedPreferences.getInstance()).getString(_namePrefsKey);
    if (mounted && name != null && name.trim().isNotEmpty && !_nameTouched) _nameController.text = name;
  }

  /// The name your friend sees: the one typed, else the YouTube Music account's; null when there is none.
  String? _myName(PlayerController c) {
    final typed = _nameController.text.trim();
    if (typed.isNotEmpty) return typed;
    final account = c.ytMusic.accountName?.trim();
    return account == null || account.isEmpty ? null : account;
  }

  /// Your name, or null after asking for it: sending "You" would show your friend a Blend with "You".
  String? _nameOrAsk(PlayerController c) {
    final name = _myName(c);
    if (name == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.blendNameHint)));
      return null;
    }
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_namePrefsKey, name)));
    return name;
  }

  void _onSession() {
    final res = _session.result;
    if (_session.phase != BlendPhase.ready || res == null) return;
    final syncId = _syncId;
    if (syncId != null) {
      _syncId = null;
      unawaited(_keep(res, id: syncId, toast: tr.blendUpdated));
      return;
    }
    // A mode change keeps the swapped songs: the story is for a new swap only.
    if (identical(_storyShownFor, res.mine)) return;
    _storyShownFor = res.mine;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showBlendStory(context, res, onPlay: () => _play(res)));
    });
  }

  void _play(BlendResult res) => PlayerScope.read(context).playList(res.blendTracks, 0, from: res.defaultBlendName);

  Future<void> _keep(BlendResult res, {String? id, required String toast}) async {
    final newId = await SavedBlends.instance.keep(
      res,
      mySources: _selectedSourceIds.toList(),
      id: id,
      pair: _session.pair,
    );
    if (!mounted) return;
    setState(() {
      _savedId = newId;
      _savedShuffle = 0;
    });
    await _session.reset();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toast)));
  }

  void _startSync(SavedBlend saved) {
    setState(() {
      _syncId = saved.id;
      _setupMode = _BlendSetupMode.create;
      if (saved.mySources.isNotEmpty) {
        _selectedSourceIds
          ..clear()
          ..addAll(saved.mySources);
      }
      if (_nameController.text.trim().isEmpty) _nameController.text = saved.mine.userName;
    });
  }

  Future<void> _remove(SavedBlend saved) async {
    final sure = await confirmDialog(
      context,
      title: tr.blendRemove,
      body: tr.blendRemoveBody(saved.partnerName),
      confirmLabel: tr.remove,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _savedId = null);
    await SavedBlends.instance.remove(saved.id);
  }

  BlendResult _today(SavedBlend saved) {
    final day = blendDay(DateTime.now());
    final cached = _todayCache;
    if (cached != null && identical(cached.$1, saved) && cached.$2 == day && cached.$3 == _savedShuffle) {
      return cached.$4;
    }
    final res = saved.today(DateTime.now(), shuffle: _savedShuffle);
    _todayCache = (saved, day, _savedShuffle, res);
    return res;
  }

  /// On opening [saved]: reads your side again from the sources it came from (once a day), so it follows what you
  /// play now, then swaps the latest songs with your friend through the broker.
  void _refreshMine(PlayerController c, SavedBlend saved) {
    if (!_refreshed.add(saved.id)) return;
    final stale = saved.refreshedDay != blendDay(DateTime.now());
    final sources = [
      if (stale)
        for (final s in _availableSources(c))
          if (saved.mySources.contains(s.id)) s,
    ];
    unawaited(() async {
      BlendPlaylistPayload? mine;
      try {
        if (sources.isNotEmpty) {
          final shareable = BlendSession.extractShareable(await _resolveAll(c, sources));
          if (shareable.isNotEmpty) {
            mine = BlendPlaylistPayload(
              userName: saved.mine.userName,
              playlistName: saved.mine.playlistName,
              tracks: shareable,
            );
          }
        }
      } catch (e) {
        debugPrint('Blend daily refresh: $e');
      }
      final changed = await SavedBlends.instance.refresh(saved.id, mine: mine ?? (stale ? saved.mine : null));
      if (changed && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.blendGotLatest(saved.partnerName))));
      }
    }());
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _session.dispose();
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  List<_BlendSource> _availableSources(PlayerController c) {
    final sources = <_BlendSource>[];
    final online = c.ytMusic.libraryNow;

    // 0. Your taste: the songs played most lately, as Spotify's Blend uses.
    final history = PlayHistory.instance;
    final taste = _tasteCache?.$1 == history.revision ? _tasteCache!.$2 : tasteTracks(history);
    _tasteCache = (history.revision, taste);
    if (taste.isNotEmpty) {
      sources.add(
        _BlendSource(
          id: blendTasteSourceId,
          title: tr.blendTasteSource,
          subtitle: tr.blendTasteSourceSubtitle(taste.length),
          icon: Icons.insights_rounded,
          tracks: taste,
        ),
      );
    }

    // 1. Liked Music from YouTube Music
    if (online != null && online.liked.isNotEmpty) {
      sources.add(
        _BlendSource(
          id: 'yt:liked',
          title: tr.likedMusic,
          subtitle: tr.blendSongsYt(online.liked.length),
          icon: Icons.favorite_rounded,
          tracks: online.liked,
        ),
      );
    }

    // 2. Riflay playlists that contain at least 1 online/shareable track
    for (final pl in c.playlists) {
      final shareableCount = pl.tracks.where((t) => t.videoId != null).length;
      if (shareableCount == 0) continue;
      sources.add(
        _BlendSource(
          id: 'riflay:${pl.id}',
          title: pl.name,
          subtitle: tr.blendOnlineSongsRiflay(shareableCount),
          icon: Icons.queue_music_rounded,
          tracks: pl.tracks,
        ),
      );
    }

    // 3. YouTube Music playlists
    if (online != null) {
      for (final pl in online.playlists) {
        sources.add(
          _BlendSource(
            id: 'yt:pl:${pl.id}',
            title: pl.title,
            subtitle: pl.count > 0 ? tr.blendSongsYt(pl.count) : tr.blendYtPlaylist,
            icon: Icons.cloud_queue_rounded,
            remotePlaylist: pl,
          ),
        );
      }
    }

    // 4. All shareable tracks in Library (fallback / full library option)
    final allShareable = [
      for (final t in c.library)
        if (t.videoId != null) t,
    ];
    if (allShareable.isNotEmpty) {
      sources.add(
        _BlendSource(
          id: 'library:all',
          title: tr.blendAllOnlineSongs,
          subtitle: tr.blendSongsLibrary(allShareable.length),
          icon: Icons.library_music_rounded,
          tracks: allShareable,
        ),
      );
    }

    return sources;
  }

  Future<List<Track>> _resolveTracks(PlayerController c, _BlendSource source) async {
    if (source.tracks != null) return source.tracks!;
    if (source.remotePlaylist != null) {
      return c.ytMusic.collectionTracks(source.remotePlaylist!);
    }
    return const [];
  }

  /// Every picked playlist's songs as one list, each song once, taken in turns so every playlist makes it
  /// into the first [maxBlendShareTracks] that get sent.
  Future<List<Track>> _resolveAll(PlayerController c, List<_BlendSource> sources) async {
    final lists = [for (final s in sources) await _resolveTracks(c, s)];
    final longest = lists.fold(0, (n, l) => l.length > n ? l.length : n);
    final seen = <String>{};
    return [
      for (var i = 0; i < longest; i++)
        for (final l in lists)
          if (i < l.length && seen.add(l[i].videoId ?? l[i].id)) l[i],
    ];
  }

  static String _playlistName(List<_BlendSource> sources) => sources.map((s) => s.title).join(', ');

  Future<void> _startHost(PlayerController c, List<_BlendSource> sources) async {
    final name = _nameOrAsk(c);
    if (name == null) return;
    setState(() => _loadingTracks = true);
    try {
      final tracks = await _resolveAll(c, sources);
      if (!mounted) return;
      setState(() => _loadingTracks = false);
      await _session.hostBlend(userName: name, playlistName: _playlistName(sources), tracks: tracks);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingTracks = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr.blendLoadFailed(YoutubeMusicAccount.describe(e)))));
    }
  }

  Future<void> _startJoin(PlayerController c, List<_BlendSource> sources) async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.blendEnterCodeFirst)));
      return;
    }
    final name = _nameOrAsk(c);
    if (name == null) return;
    setState(() => _loadingTracks = true);
    try {
      final tracks = await _resolveAll(c, sources);
      if (!mounted) return;
      setState(() => _loadingTracks = false);
      await _session.joinBlend(codeInput: code, userName: name, playlistName: _playlistName(sources), tracks: tracks);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingTracks = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr.blendLoadFailed(YoutubeMusicAccount.describe(e)))));
    }
  }

  Future<void> _scanQr() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ListenQrScanner(parse: blendCodeFromQr, invalidMessage: () => tr.blendQrInvalid),
      ),
    );
    if (scanned != null && mounted) {
      setState(() {
        _setupMode = _BlendSetupMode.join;
        _codeController.text = scanned;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;

    return ListenableBuilder(
      listenable: Listenable.merge([_session, c.libraryRevision, c.ytMusic, SavedBlends.instance]),
      builder: (context, _) {
        // The account name may arrive after the page opens; it fills the name until one is typed.
        final account = c.ytMusic.accountName?.trim();
        if (!_nameTouched && _nameController.text.trim().isEmpty && account != null && account.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_nameTouched && _nameController.text.trim().isEmpty) _nameController.text = account;
          });
        }
        final saved = _savedId == null ? null : SavedBlends.instance.byId(_savedId!);
        if (saved != null) _refreshMine(c, saved);
        final sources = _availableSources(c);
        // Picks that no longer exist drop out; with nothing picked, the first playlist is.
        _selectedSourceIds.retainAll(sources.map((s) => s.id));
        if (_selectedSourceIds.isEmpty && sources.isNotEmpty) _selectedSourceIds.add(sources.first.id);
        final selected = [
          for (final s in sources)
            if (_selectedSourceIds.contains(s.id)) s,
        ];

        return PageScaffold(
          title: tr.blendPlaylist,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
                child: switch (_session.phase) {
                  BlendPhase.ready => _buildResultView(context, c, _session.result!),
                  BlendPhase.waitingForPartner => _buildWaitingHostView(context),
                  BlendPhase.connecting || BlendPhase.exchanging => _buildProgressView(context),
                  BlendPhase.idle || BlendPhase.error =>
                    saved != null && _syncId == null
                        ? _buildResultView(context, c, _today(saved), saved: saved)
                        : _buildSetupView(context, c, sources, selected),
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSetupView(
    BuildContext context,
    PlayerController c,
    List<_BlendSource> sources,
    List<_BlendSource> selected,
  ) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero explanation card (flat M3 primaryContainer)
        Card.filled(
          margin: EdgeInsets.zero,
          color: cs.primaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: cs.onPrimaryContainer.withValues(alpha: 0.12),
                  foregroundColor: cs.onPrimaryContainer,
                  child: const AppIcon(Icons.join_inner_rounded, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.blendViaCode,
                        style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr.blendIntro,
                        style: text.bodySmall?.copyWith(color: cs.onPrimaryContainer.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Error banner if any
        if (_session.phase == BlendPhase.error && _session.error != null) ...[
          Card.filled(
            margin: EdgeInsets.zero,
            color: cs.errorContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  AppIcon(Icons.error_outline_rounded, color: cs.onErrorContainer, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _session.error!,
                      style: text.bodySmall?.copyWith(color: cs.onErrorContainer, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Mode switcher: Buat Kode vs Masukkan Kode
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_BlendSetupMode>(
            segments: [
              ButtonSegment(
                value: _BlendSetupMode.create,
                icon: AppIcon(Icons.qr_code_2_rounded),
                label: Text(tr.blendCreateCode),
              ),
              ButtonSegment(
                value: _BlendSetupMode.join,
                icon: AppIcon(Icons.pin_rounded),
                label: Text(tr.blendEnterCode),
              ),
            ],
            selected: {_setupMode},
            onSelectionChanged: (s) => setState(() => _setupMode = s.first),
          ),
        ),
        const SizedBox(height: 18),

        // Display name input
        Text(tr.blendYourName, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _nameController,
          onChanged: (_) => _nameTouched = true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: tr.blendNameHint,
            prefixIcon: const AppIcon(Icons.person_outline_rounded),
            filled: true,
            fillColor: cs.surfaceContainerHigh,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 18),

        // Playlist source picker
        Text(tr.blendPickPlaylist, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (sources.isEmpty)
          Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  AppIcon(Icons.info_outline_rounded, color: cs.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(tr.blendNoOnlineSongs, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ),
                ],
              ),
            ),
          )
        else
          Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < sources.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 60, color: cs.outlineVariant.withValues(alpha: 0.4)),
                  _SourceTile(
                    source: sources[i],
                    selected: _selectedSourceIds.contains(sources[i].id),
                    // The last pick stays: a Blend needs at least one playlist.
                    onTap: () => setState(() {
                      final id = sources[i].id;
                      if (!_selectedSourceIds.remove(id)) _selectedSourceIds.add(id);
                      if (_selectedSourceIds.isEmpty) _selectedSourceIds.add(id);
                    }),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 20),

        // Mode-specific action area
        if (_setupMode == _BlendSetupMode.create)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: (selected.isEmpty || _loadingTracks) ? null : () => _startHost(c, selected),
              icon: _loadingTracks
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary),
                    )
                  : const AppIcon(Icons.qr_code_rounded),
              label: Text(_loadingTracks ? tr.blendPreparing : tr.blendCreateBlendCode),
            ),
          )
        else ...[
          Text(tr.blendFriendCode, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  style: text.titleMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: 'ABCDE-FGHJK',
                    prefixIcon: const AppIcon(Icons.key_rounded),
                    filled: true,
                    fillColor: cs.surfaceContainerHigh,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                tooltip: tr.blendScanQr,
                onPressed: _scanQr,
                icon: const AppIcon(Icons.qr_code_scanner_rounded),
                style: IconButton.styleFrom(
                  minimumSize: const Size(52, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: (selected.isEmpty || _loadingTracks) ? null : () => _startJoin(c, selected),
              icon: _loadingTracks
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary),
                    )
                  : const AppIcon(Icons.join_inner_rounded),
              label: Text(_loadingTracks ? tr.blendPreparing : tr.blendConnect),
            ),
          ),
        ],
        if (_syncId != null) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(onPressed: () => setState(() => _syncId = null), child: Text(tr.cancel)),
          ),
        ],
      ],
    );
  }

  Widget _buildWaitingHostView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final code = _session.formattedCode ?? '';
    final payload = _session.qrPayload ?? code;

    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(tr.blendShareCode, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              tr.blendShareHint,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: QrImageView(data: payload, size: 184, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
              child: SelectableText(
                code,
                style: text.headlineSmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: cs.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            ClipRRect(borderRadius: BorderRadius.circular(999), child: const LinearProgressIndicator(minHeight: 5)),
            const SizedBox(height: 10),
            Text(tr.blendWaiting, style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tr.blendInviteMessage(blendWebLink(code))));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.codeInviteCopied)));
                  },
                  icon: const AppIcon(Icons.link_rounded),
                  label: Text(tr.copyInviteLink),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.blendCodeCopied)));
                  },
                  icon: const AppIcon(Icons.copy_rounded),
                  label: Text(tr.blendCopyCode),
                ),
                OutlinedButton.icon(
                  onPressed: _session.reset,
                  icon: const AppIcon(Icons.close_rounded),
                  label: Text(tr.cancel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final message = switch (_session.phase) {
      BlendPhase.exchanging => tr.blendExchanging,
      _ => tr.blendConnecting,
    };

    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(message, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(tr.blendEncrypted, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _session.reset,
              icon: const AppIcon(Icons.close_rounded),
              label: Text(tr.cancel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultView(BuildContext context, PlayerController c, BlendResult res, {SavedBlend? saved}) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final kept = saved == null ? SavedBlends.instance.withPartner(res.partnerName) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Flat M3 Hero Match Card
        Card.filled(
          margin: EdgeInsets.zero,
          color: cs.primaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    BlendCover(
                      myName: res.myName,
                      partnerName: res.partnerName,
                      myTrack: res.myTracks.firstOrNull,
                      partnerTrack: res.partnerTracks.firstOrNull,
                      size: 64,
                      radius: 16,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                tr.blendTasteMatch(res.matchPercent),
                                style: text.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                              _StatPill(label: res.matchLabel, bg: cs.onPrimaryContainer, fg: cs.primaryContainer),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${res.myName} (${res.myPlaylistName}) × ${res.partnerName} (${res.partnerPlaylistName})',
                            style: text.bodySmall?.copyWith(color: cs.onPrimaryContainer.withValues(alpha: 0.85)),
                          ),
                          if (saved != null)
                            Text(
                              saved.pair != null
                                  ? tr.blendAutoNote(res.partnerName)
                                  : tr.blendDailyNote(res.partnerName),
                              style: text.bodySmall?.copyWith(color: cs.onPrimaryContainer.withValues(alpha: 0.85)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatPill(
                      label: tr.blendSongCount(res.blendTracks.length),
                      bg: cs.onPrimaryContainer.withValues(alpha: 0.12),
                      fg: cs.onPrimaryContainer,
                    ),
                    _StatPill(
                      label: tr.blendSharedSongCount(res.sharedTracks.length),
                      bg: cs.onPrimaryContainer.withValues(alpha: 0.12),
                      fg: cs.onPrimaryContainer,
                    ),
                    _StatPill(
                      label: tr.blendSharedArtistCount(res.sharedArtists.length),
                      bg: cs.onPrimaryContainer.withValues(alpha: 0.12),
                      fg: cs.onPrimaryContainer,
                    ),
                  ],
                ),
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
                      onPressed: res.blendTracks.isEmpty
                          ? null
                          : () => c.playList(res.blendTracks, 0, from: res.defaultBlendName),
                      icon: const AppIcon(Icons.play_arrow_rounded),
                      label: Text(tr.blendPlay),
                    ),
                    if (saved == null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cs.onPrimaryContainer,
                          side: BorderSide(color: cs.onPrimaryContainer.withValues(alpha: 0.4)),
                        ),
                        onPressed: res.blendTracks.isEmpty
                            ? null
                            : () => _keep(res, toast: kept == null ? tr.blendSavedToast : tr.blendUpdated),
                        icon: AppIcon(kept == null ? Icons.library_add_rounded : Icons.sync_rounded),
                        label: Text(kept == null ? tr.blendSave : tr.blendUpdate),
                      )
                    else
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cs.onPrimaryContainer,
                          side: BorderSide(color: cs.onPrimaryContainer.withValues(alpha: 0.4)),
                        ),
                        onPressed: () => _startSync(saved),
                        icon: const AppIcon(Icons.sync_rounded),
                        label: Text(tr.blendSync),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: cs.onPrimaryContainer),
                      onPressed: () => showBlendStory(context, res, onPlay: () => _play(res)),
                      icon: const AppIcon(Icons.auto_stories_rounded, size: 18),
                      label: Text(tr.blendStory),
                    ),
                    if (saved == null)
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: cs.onPrimaryContainer),
                        onPressed: _session.reset,
                        icon: const AppIcon(Icons.refresh_rounded, size: 18),
                        label: Text(tr.blendNew),
                      )
                    else ...[
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: cs.onPrimaryContainer),
                        onPressed: res.blendTracks.isEmpty
                            ? null
                            : () => createPlaylist(context, tracks: res.blendTracks),
                        icon: const AppIcon(Icons.playlist_add_rounded, size: 18),
                        label: Text(tr.blendCopyToPlaylist),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: cs.onPrimaryContainer),
                        onPressed: () => _remove(saved),
                        icon: const AppIcon(Icons.delete_outline_rounded, size: 18),
                        label: Text(tr.blendRemove),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // View switcher: Blend / Playlist Teman / Lagu Sama
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_BlendResultTab>(
            segments: [
              ButtonSegment(value: _BlendResultTab.blend, label: Text('Blend (${res.blendTracks.length})')),
              ButtonSegment(
                value: _BlendResultTab.partner,
                label: Text('${res.partnerName} (${res.partnerTracks.length})'),
              ),
              ButtonSegment(value: _BlendResultTab.shared, label: Text(tr.blendTabShared(res.sharedTracks.length))),
            ],
            selected: {_resultTab},
            onSelectionChanged: (s) => setState(() => _resultTab = s.first),
          ),
        ),
        const SizedBox(height: 16),

        if (_resultTab == _BlendResultTab.blend) ...[
          // Live Blend Mode switcher + Remix Flow button
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (mode, label, icon) in [
                          (BlendMode.smart, tr.blendModeSmart, Icons.auto_awesome_rounded),
                          (BlendMode.harmony, tr.blendModeHarmony, Icons.favorite_outline_rounded),
                          (BlendMode.discovery, tr.blendModeDiscovery, Icons.explore_outlined),
                        ]) ...[
                          ChoiceChip(
                            avatar: AppIcon(icon, size: 16),
                            label: Text(label),
                            selected: res.mode == mode,
                            onSelected: (_) => saved != null
                                ? SavedBlends.instance.save(saved.copyWith(mode: mode))
                                : _session.setMode(mode),
                            showCheckmark: false,
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: tr.blendReshuffle,
                  onPressed: saved != null ? () => setState(() => _savedShuffle += 17) : _session.remixFlow,
                  icon: const AppIcon(Icons.shuffle_rounded, size: 18),
                ),
              ],
            ),
          ),
          for (var i = 0; i < res.entries.length; i++)
            _BlendEntryTile(
              entry: res.entries[i],
              index: i + 1,
              myName: res.myName,
              partnerName: res.partnerName,
              onTap: () => c.playList(res.blendTracks, i, from: res.defaultBlendName),
            ),
        ] else if (_resultTab == _BlendResultTab.partner) ...[
          Card.filled(
            margin: const EdgeInsets.only(bottom: 12),
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(res.partnerPlaylistName, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        Text(
                          tr.blendPartnerPlaylist(res.partnerName, res.partnerTracks.length),
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: res.partnerTracks.isEmpty
                        ? null
                        : () => c.playList(res.partnerTracks, 0, from: res.partnerPlaylistName),
                    icon: const AppIcon(Icons.play_arrow_rounded, size: 18),
                    label: Text(tr.play),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: tr.blendSavePartner(res.partnerName),
                    onPressed: res.partnerTracks.isEmpty
                        ? null
                        : () => createPlaylist(context, tracks: res.partnerTracks),
                    icon: const AppIcon(Icons.playlist_add_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < res.partnerTracks.length; i++)
            TrackRow(
              track: res.partnerTracks[i],
              index: i + 1,
              onTap: () => c.playList(res.partnerTracks, i, from: res.partnerPlaylistName),
            ),
        ] else ...[
          if (res.sharedArtists.isNotEmpty) ...[
            Text(tr.blendSharedArtists, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final artist in res.sharedArtists)
                  Chip(
                    avatar: const AppIcon(Icons.person_rounded, size: 16),
                    label: Text(artist),
                    side: BorderSide.none,
                    backgroundColor: cs.secondaryContainer,
                    labelStyle: text.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          Text(tr.blendSharedSongs, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (res.sharedTracks.isEmpty)
            Card.filled(
              margin: EdgeInsets.zero,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(tr.blendNoSharedSongs, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
            )
          else
            for (var i = 0; i < res.sharedTracks.length; i++)
              TrackRow(
                track: res.sharedTracks[i],
                index: i + 1,
                onTap: () => c.playList(res.sharedTracks, i, from: tr.blendSharedSongs),
              ),
        ],
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.selected, required this.onTap});

  final _BlendSource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
              foregroundColor: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              child: AppIcon(source.icon, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: cs.onSurface,
                    ),
                  ),
                  Text(
                    source.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            AppIcon(
              selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              color: selected ? cs.primary : cs.onSurfaceVariant,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
    ),
  );
}

class _BlendEntryTile extends StatelessWidget {
  const _BlendEntryTile({
    required this.entry,
    required this.index,
    required this.myName,
    required this.partnerName,
    required this.onTap,
  });

  final BlendTrackEntry entry;
  final int index;
  final String myName;
  final String partnerName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: TrackRow(track: entry.track, index: index, onTap: onTap),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 8, right: 4),
          child: BlendOwnerAvatars(owner: entry.owner, myName: myName, partnerName: partnerName, size: 24),
        ),
        // A song by an artist you both play, though only one of you has the song itself.
        if (entry.isMutualArtist && entry.owner != BlendOwner.both)
          Tooltip(
            message: tr.blendMutualArtist(entry.owner == BlendOwner.mine ? myName : partnerName),
            child: AppIcon(Icons.people_alt_outlined, size: 14, color: cs.onSurfaceVariant),
          ),
      ],
    );
  }
}
