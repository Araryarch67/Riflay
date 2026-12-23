import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../models/track.dart';
import '../../services/player_controller.dart';
import '../../services/playlist_transfer.dart';
import '../../services/spotify_account.dart';
import '../../services/spotify_bridge.dart';
import '../../services/spotify_play_report.dart';
import '../../services/soloist.dart';
import '../../services/spotify_canvas.dart';
import '../../services/spotify_import.dart';
import '../../services/spotify_library.dart';
import '../../services/spotify_session.dart';
import '../../services/ytmusic_web.dart';
import '../playlist_import.dart';
import '../../services/playlist_covers.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import 'spotify_login_page.dart';
import 'youtube_music_page.dart' show RemoteCollectionPage;
import '../widgets/skeleton.dart';
import '../../services/language.dart';
import '../widgets/app_icon.dart';

/// Builds the importer for a run. The default one writes to YouTube Music / Riflay.
typedef SpotifyImporterBuilder = SpotifyImporter Function(BuildContext context, SpotifyLibraryClient client);

/// The one sign-in: Spotify's own page, in a window on Linux (WebKitGTK helper, there is no in-app WebView) and inside
/// the app everywhere else. [fullscreen]: opened from outside the shell.
Future<void> signInToSpotify(BuildContext context, SpotifyAccount account, {bool fullscreen = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!SpotifyLogin.canSignIn) {
    messenger.showSnackBar(
      SnackBar(content: Text(SpotifyLogin.signsInWithHelper ? tr.needsWebkit : tr.spotifySignInUnavailable)),
    );
    return;
  }
  if (SpotifyLogin.signsInWithHelper) {
    final ok = await account.signInWithWindow();
    // The Spotify page shows the error itself.
    if (fullscreen && !ok && account.error != null) messenger.showSnackBar(SnackBar(content: Text(account.error!)));
  } else {
    // On a phone, above the tab bar and mini player, which float over a tab's own pages.
    final session = await Navigator.of(
      context,
      rootNavigator: fullscreen || ShellScope.of(context).compact,
    ).push<SpotifySession>(MaterialPageRoute(builder: (_) => const SpotifyLoginPage()));
    if (session != null) await account.connect(session);
  }
}

/// Opens a Spotify playlist, Liked Songs, or album in [RemoteCollectionPage] so its songs can be played directly.
void openSpotifyCollection(BuildContext context, SpotifyAccount account, SpotifyItem item) {
  final client = account.client;
  final coverKey = PlaylistCovers.remoteKey('spotify:${item.uri}');
  ShellScope.of(context).open(
    RemoteCollectionPage(
      title: item.name,
      load: () async {
        final list = await client.songs(item);
        return Collection(
          kind: item.kind == SpotifyItemKind.album ? CollectionKind.album : CollectionKind.remote,
          title: item.name,
          subtitle: [if (item.subtitle != null && item.subtitle!.isNotEmpty) item.subtitle!, 'Spotify'].join(' • '),
          tracks: [for (final s in list.songs) ?s.native],
          coverKey: coverKey,
        );
      },
    ),
    location: 'spotify:${item.uri}',
  );
}

/// "Spotify library": signs in to Spotify's web player so your Liked Songs, playlists,
/// and saved albums can be browsed & played directly (or imported into YouTube Music / Riflay).
class SpotifyPage extends StatefulWidget {
  const SpotifyPage({super.key, this.account, this.importerFor, this.youtubeSignedIn});

  /// Defaults to [SpotifyAccount.instance].
  final SpotifyAccount? account;

  /// Defaults to [defaultImporter].
  final SpotifyImporterBuilder? importerFor;

  /// Whether YouTube Music is signed in; defaults to the player's account.
  final bool? youtubeSignedIn;

  /// An importer that saves into the player's YouTube Music account or Riflay playlists.
  static SpotifyImporter defaultImporter(BuildContext context, SpotifyLibraryClient client) {
    final c = PlayerScope.read(context);
    final yt = c.ytMusic;
    return SpotifyImporter(
      songs: client.songs,
      search: yt.searchSongs,
      videos: yt.searchVideos,
      save: (title, tracks) async {
        await saveImportedPlaylist(c, title, tracks);
      },
      canEdit: yt.canEdit,
      findAlbum: (a) async => SpotifyImporter.pickAlbum(
        a,
        await yt.searchOnly('${a.name} ${a.subtitle ?? ''}'.trim(), WebResultKind.album),
      ),
      saveAlbum: (id) async {
        final state = await yt.saveState(id);
        if (state == null) return false;
        if (!state.saved) await yt.setSaved(id, state, true);
        return true;
      },
      findArtist: (a) async => SpotifyImporter.pickArtist(a, await yt.searchOnly(a.name, WebResultKind.artist)),
      follow: (id) => yt.setFollowing(id, true),
    );
  }

  @override
  State<SpotifyPage> createState() => _SpotifyPageState();
}

enum _Tab { playlists, albums }

class _Loaded {
  List<SpotifyItem>? items;
  String? error;
  var loading = false;
}

class _SpotifyPageState extends State<SpotifyPage> {
  late final SpotifyAccount account = widget.account ?? SpotifyAccount.instance;
  final _tabs = {for (final t in _Tab.values) t: _Loaded()};
  final _selected = <String>{};
  var _tab = _Tab.playlists;
  SpotifyImporter? _importer;

  /// Bumped on every sign-out so a late answer for an old account is dropped.
  var _generation = 0;
  var _wasSignedIn = false;

  @override
  void initState() {
    super.initState();
    account.addListener(_onAccount);
    account.load();
    // Already signed in (the account outlives the page): start reading.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onAccount();
    });
  }

  @override
  void dispose() {
    account.removeListener(_onAccount);
    _importer?.dispose();
    super.dispose();
  }

  void _onAccount() {
    if (!mounted) return;
    if (_wasSignedIn && !account.isSignedIn) {
      _generation++;
      for (final t in _tabs.values) {
        t
          ..items = null
          ..error = null
          ..loading = false;
      }
      _selected.clear();
      _importer?.dispose();
      _importer = null;
    }
    _wasSignedIn = account.isSignedIn;
    setState(() {});
    if (account.isSignedIn && _importer == null) _ensureLoaded(_tab);
  }

  bool get _youtubeSignedIn => widget.youtubeSignedIn ?? PlayerScope.read(context).ytMusic.canEdit;

  Future<void> _ensureLoaded(_Tab tab) async {
    final state = _tabs[tab]!;
    if (state.items != null || state.loading) return;
    final generation = _generation;
    setState(() {
      state
        ..loading = true
        ..error = null;
    });
    try {
      final client = account.client;
      final items = await switch (tab) {
        _Tab.playlists => client.playlists(),
        _Tab.albums => client.albums(),
      };
      if (!mounted || generation != _generation) return;
      setState(() {
        state
          ..items = items
          ..loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (e is! SpotifySignedOut) debugPrint('Spotify library: $e');
      setState(() {
        state
          ..loading = false
          ..error = switch (e) {
            PlaylistTransferError(:final message) => message,
            SpotifySignedOut() => SpotifySignedOut.message,
            _ => tr.spotifyReadFailed,
          };
      });
    }
  }

  void _selectTab(_Tab tab) {
    setState(() => _tab = tab);
    _ensureLoaded(tab);
  }

  void _start(List<SpotifyItem> items) {
    if (items.isEmpty) return;
    final importer = (widget.importerFor ?? SpotifyPage.defaultImporter)(context, account.client);
    setState(() => _importer = importer);
    importer.addListener(_onImporter);
    importer.run(items);
  }

  void _onImporter() {
    final importer = _importer;
    if (importer == null || !mounted) return;
    final uris = [
      for (final r in importer.results)
        if (r.ok) r.item.uri,
    ];
    if (uris.any((u) => account.importedAt(u) == null)) account.markImported(uris);
    if (!importer.running && importer.signedOut) {
      // The account already signed itself out and says why.
      account.signOut(reason: SpotifySignedOut.message);
      return;
    }
    setState(() {});
  }

  void _finish() {
    setState(() {
      _importer?.dispose();
      _importer = null;
      _selected.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        final importer = _importer;
        final Widget body;
        if (!account.isSignedIn) {
          body = _scaffold(pad, [_signedOut(context)]);
        } else if (importer != null) {
          body = _scaffold(pad, [_ImportPanel(importer: importer, onDone: _finish, pad: pad)]);
        } else {
          body = Column(
            children: [
              Expanded(child: _scaffold(pad, _picker(context, pad))),
              _bottomBar(context, pad),
            ],
          );
        }
        return body;
      },
    );
  }

  Widget _scaffold(double pad, List<Widget> slivers) {
    final text = Theme.of(context).textTheme;
    return PageScaffold(
      title: 'Spotify',
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
            child: Row(
              children: [
                Flexible(
                  child: Text('Spotify', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
        ...slivers,
      ],
    );
  }

  Widget _signedOut(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    return SliverToBoxAdapter(
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.spotifyIntro, style: text.bodyLarge),
                const SizedBox(height: 8),
                Text(tr.spotifyReadOnly, style: muted),
                const SizedBox(height: 24),
                if (account.busy)
                  const SkeletonBox(height: 52, radius: 26)
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: () => signInToSpotify(context, account),
                      child: Text(tr.signInWithSpotify),
                    ),
                  ),
                if (account.error != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIcon(Icons.info_outline_rounded, size: 18, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(child: Text(account.error!, style: muted)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<SpotifyItem> get _items => _tabs[_tab]!.items ?? const [];

  List<SpotifyItem> get _chosen => [
    for (final i in _items)
      if (_selected.contains(i.uri)) i,
  ];

  List<Widget> _picker(BuildContext context, double pad) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final state = _tabs[_tab]!;
    final youtube = _youtubeSignedIn;
    final importNote = youtube ? tr.playlistsGoToYt : tr.playlistsBecomeRiflay;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  account.name == null ? tr.signedInToSpotify : tr.signedInAs('${account.name}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                ),
              ),
              TextButton(onPressed: () => account.signOut(), child: Text(tr.signOut)),
            ],
          ),
        ),
      ),
      // Canvas: the song's looping video from Spotify, in Video mode.
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad - 16),
          child: ListenableBuilder(
            listenable: SpotifyCanvas.instance,
            builder: (context, _) => SwitchListTile(
              secondary: const AppIcon(Icons.motion_photos_on_outlined),
              title: Text(tr.spotifyCanvas),
              subtitle: Text(tr.spotifyCanvasSubtitle, style: muted),
              value: SpotifyCanvas.instance.enabled,
              onChanged: SpotifyCanvas.instance.setEnabled,
            ),
          ),
        ),
      ),
      // History: songs played from Spotify count in its Recently played and Wrapped; the line under it is the
      // last song's marker (sent, or why not).
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad - 16),
          child: ListenableBuilder(
            listenable: SpotifyPlayReport.instance,
            builder: (context, _) {
              final report = SpotifyPlayReport.instance;
              final last = report.last;
              final marker = !report.enabled || last == null
                  ? null
                  : switch (last.state) {
                      SpotifyListenState.sent => (Icons.check_circle_outline, tr.spotifyListenSent(last.track.title)),
                      SpotifyListenState.notFromSpotify => (
                        Icons.remove_circle_outline,
                        tr.spotifyListenNotFromSpotify(last.track.title),
                      ),
                      SpotifyListenState.failed => (
                        Icons.error_outline,
                        tr.spotifyListenFailed(last.track.title, last.reason ?? '?'),
                      ),
                    };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    secondary: const AppIcon(Icons.history),
                    title: Text(tr.spotifyHistory),
                    subtitle: Text(
                      SpotifyBridge.supported ? tr.spotifyHistorySubtitle : tr.spotifyHistoryDesktopOnly,
                      style: muted,
                    ),
                    value: report.enabled && SpotifyBridge.supported,
                    onChanged: SpotifyBridge.supported ? report.setEnabled : null,
                  ),
                  if (marker case (final icon, final label))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
                      child: Row(
                        children: [
                          AppIcon(icon, size: 16, color: AppColors.textSecondary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
      if (Soloist.supported)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: const _SoloistSettings(),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
          child: SegmentedButton<_Tab>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _Tab.playlists, label: Text(tr.playlists)),
              ButtonSegment(value: _Tab.albums, label: Text(tr.albums)),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => _selectTab(v.first),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                SpotifyBridge.supported ? tr.spotifyTapToPlay : '${tr.spotifyTapToPlay} (YouTube Music / Smart merge)',
                style: muted,
              ),
              const SizedBox(height: 2),
              Text(importNote, style: muted),
            ],
          ),
        ),
      ),
      if (state.loading || (state.items == null && state.error == null))
        const SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 6)),
        )
      else if (state.error != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.error!, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 8),
                TextButton(onPressed: () => _ensureLoaded(_tab), child: Text(tr.tryAgain)),
              ],
            ),
          ),
        )
      else if (state.items!.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad, vertical: 16),
            child: Text(tr.nothingHereYet, style: muted),
          ),
        )
      else
        SliverList.builder(itemCount: state.items!.length, itemBuilder: (context, i) => _row(state.items![i], pad)),
    ];
  }

  Widget _row(SpotifyItem item, double pad) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final imported = account.importedAt(item.uri);
    final subtitle = [
      if (item.subtitle != null && item.subtitle!.isNotEmpty) item.subtitle!,
      if (item.kind != SpotifyItemKind.artist && item.kind != SpotifyItemKind.album && (item.count ?? 0) > 0)
        '${item.count} songs',
    ].join(' · ');
    final details = subtitle.isEmpty && imported == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
              if (imported != null) Text(tr.imported, style: muted?.copyWith(color: AppColors.accent)),
            ],
          );
    void pick(bool? v) => setState(() => v == true ? _selected.add(item.uri) : _selected.remove(item.uri));
    // Tap opens and plays the Spotify collection directly on every platform; the checkbox picks what to import.
    return ListTile(
      key: ValueKey(item.uri),
      contentPadding: EdgeInsets.symmetric(horizontal: pad),
      leading: _Cover(item),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: details,
      trailing: Checkbox(value: _selected.contains(item.uri), onChanged: pick),
      onTap: () => _open(item),
    );
  }

  /// Opens [item]'s songs as a page that plays them from Spotify.
  void _open(SpotifyItem item) => openSpotifyCollection(context, account, item);

  Widget _bottomBar(BuildContext context, double pad) {
    final chosen = _chosen;
    final state = _tabs[_tab]!;
    final all = state.items ?? const <SpotifyItem>[];
    final ready = state.error == null;
    return Material(
      color: AppColors.elevated,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FilledButton.tonal(
                onPressed: ready && all.isNotEmpty ? () => _start(all) : null,
                child: Text(tr.importAll),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: ready && chosen.isNotEmpty ? () => _start(chosen) : null,
                child: Text(chosen.isEmpty ? tr.import : tr.importCount('${chosen.length}')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Spotify Soloist: where to get it, the program and key the user chose, the switch, and where it stands.
class _SoloistSettings extends StatefulWidget {
  const _SoloistSettings();

  @override
  State<_SoloistSettings> createState() => _SoloistSettingsState();
}

class _SoloistSettingsState extends State<_SoloistSettings> {
  final _key = TextEditingController();
  Soloist get _soloist => Soloist.instance;

  @override
  void initState() {
    super.initState();
    _soloist.load().ignore();
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  static void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false).ignore();

  Future<void> _chooseProgram() async {
    final file = (await FilePicker.pickFiles(dialogTitle: tr.soloistChooseProgram)).firstOrNull?.path;
    if (file != null) await _soloist.configure(program: file);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    return ListenableBuilder(
      listenable: _soloist,
      builder: (context, _) {
        final s = _soloist;
        final status = switch (s.status) {
          SoloistStatus.off => null,
          SoloistStatus.starting => tr.soloistStarting,
          SoloistStatus.needsPairing => tr.soloistNeedsPairing(s.deviceName),
          SoloistStatus.ready => tr.soloistReady,
          SoloistStatus.expired => tr.soloistExpired,
          SoloistStatus.failed => tr.soloistFailed(s.problem ?? '?'),
        };
        // One row until opened: the setup is done once, the status is what matters after.
        return ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: const AppIcon(Icons.speaker_outlined),
          title: Text(tr.soloist),
          subtitle: status == null ? null : Text(status, style: muted, maxLines: 2, overflow: TextOverflow.ellipsis),
          children: [
            Text(tr.soloistSubtitle, style: muted),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const AppIcon(Icons.open_in_new, size: 16),
                  label: Text(tr.soloistDownloadPage),
                  onPressed: () => _open(Soloist.downloadsPage),
                ),
                OutlinedButton.icon(
                  icon: const AppIcon(Icons.folder_open_outlined, size: 16),
                  label: Text(tr.soloistChooseProgram),
                  onPressed: _chooseProgram,
                ),
                OutlinedButton.icon(
                  icon: const AppIcon(Icons.key_outlined, size: 16),
                  label: Text(tr.soloistGetKey),
                  onPressed: () => _open(Soloist.keyPage),
                ),
              ],
            ),
            if (s.program case final program?) ...[
              const SizedBox(height: 6),
              Text(tr.soloistProgramChosen(p.basename(program)), style: muted),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: tr.soloistKey,
                hintText: s.hasKey ? '••••••••' : null,
                isDense: true,
              ),
              onSubmitted: (v) {
                if (v.trim().isEmpty) return;
                _soloist.configure(key: v).ignore();
                _key.clear();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr.soloistUse),
              value: s.enabled && s.configured,
              onChanged: s.configured ? (on) => _soloist.configure(enabled: on).ignore() : null,
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover(this.item);

  final SpotifyItem item;

  @override
  Widget build(BuildContext context) {
    final circle = item.kind == SpotifyItemKind.artist;
    final icon = switch (item.kind) {
      SpotifyItemKind.artist => Icons.person_outline_rounded,
      SpotifyItemKind.liked => Icons.favorite_rounded,
      SpotifyItemKind.album => Icons.album_outlined,
      SpotifyItemKind.playlist => Icons.queue_music_rounded,
    };
    Widget fallback() => ColoredBox(
      color: AppColors.tile,
      child: Center(child: AppIcon(icon, color: AppColors.textSecondary)),
    );
    final url = item.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(circle ? 24 : 4),
      child: SizedBox(
        width: 48,
        height: 48,
        child: url == null || url.isEmpty
            ? fallback()
            : Image.network(url, fit: BoxFit.cover, cacheWidth: 96, errorBuilder: (_, _, _) => fallback()),
      ),
    );
  }
}

class _ImportPanel extends StatelessWidget {
  const _ImportPanel({required this.importer, required this.onDone, required this.pad});

  final SpotifyImporter importer;
  final VoidCallback onDone;
  final double pad;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: ListenableBuilder(
              listenable: importer,
              builder: (context, _) => importer.running ? _progress(context) : _summary(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _progress(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final item = importer.current;
    final finding = importer.matchTotal > 0 && item?.kind != SpotifyItemKind.artist;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item == null ? tr.importing : '${importer.positionLabel} · ${item.name}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          importer.cancelled
              ? tr.stopping
              : finding
              ? tr.findingSongsInYt('${importer.matched}', '${importer.matchTotal}')
              : item?.kind == SpotifyItemKind.artist
              ? tr.findingArtistInYt
              : tr.readingTheSongs,
          style: muted,
        ),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: finding ? importer.matched / importer.matchTotal : null),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: importer.cancelled ? null : importer.cancel, child: Text(tr.cancel)),
        ),
      ],
    );
  }

  Widget _summary(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final withMissing = [
      for (final r in importer.results)
        if (r.missing.isNotEmpty) r,
    ];
    final planned = importer.cancelled ? importer.results.length : importer.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr.importedOf('${importer.succeeded}', '$planned'),
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (importer.cancelled) ...[const SizedBox(height: 4), Text(tr.youStoppedImport, style: muted)],
        const SizedBox(height: 16),
        for (final r in importer.results)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(
                  r.ok ? Icons.check_rounded : Icons.remove_rounded,
                  size: 18,
                  color: r.ok ? AppColors.accent : AppColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(r.line, style: text.bodyMedium)),
              ],
            ),
          ),
        if (withMissing.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final r in withMissing)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Text(tr.spotifySongsNotFound(r.missing.length, r.item.name), style: text.bodyMedium),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final s in r.missing)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text('$s', maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: onDone, child: Text(tr.done)),
      ],
    );
  }
}
