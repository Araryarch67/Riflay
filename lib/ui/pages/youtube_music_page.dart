import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/metadata.dart';
import '../../services/player_controller.dart';
import '../../services/playlist_covers.dart';
import '../../services/youtube_music_account.dart';
import '../../services/desktop_login.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/shelf.dart';
import 'collection_page.dart';
import 'ytm_browse_pages.dart';
import 'youtube_music_login_page.dart';
import '../widgets/smooth_scroll.dart';
import '../navigation.dart';
import '../ytmusic_edit.dart';
import '../playlist_import.dart';
import '../../services/ytmusic_web.dart';
import '../widgets/menus.dart';
import '../widgets/skeleton.dart';
import '../../services/language.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';

/// The one sign-in: Google's own page, in a window on Linux (WebKitGTK helper)
/// and inside the app everywhere else.
Future<void> signInToYoutubeMusic(BuildContext context, {bool fullscreen = false}) async {
  final account = PlayerScope.read(context).ytMusic;
  if (DesktopLogin.supported) {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await account.signInWithWindow();
    if (!ok && account.error != null) messenger.showSnackBar(SnackBar(content: Text(account.error!)));
  } else if (YoutubeMusicAccount.canSignInInWindow) {
    if (fullscreen || ShellScope.of(context).compact) {
      // Above the tab bar and mini player, which float over a tab's own pages and would cover Google's buttons.
      Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute<void>(builder: (_) => const YoutubeMusicLoginPage()));
    } else {
      ShellScope.of(context).open(const YoutubeMusicLoginPage());
    }
  } else {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.needsWebkit)));
  }
}

Collection likedCollection(List<Track> liked) => Collection(
  kind: CollectionKind.remote,
  id: likedMusicId,
  title: tr.likedMusic,
  subtitle: 'YouTube Music',
  tracks: liked,
  coverKey: PlaylistCovers.likedKey,
);

/// "Join a shared playlist": joins from a friend's invite link, then opens it.
Future<void> joinSharedPlaylist(BuildContext context) async {
  final account = PlayerScope.read(context).ytMusic;
  final id = await askToJoinPlaylist(context);
  if (id == null || !context.mounted) return;
  final lib = await account.library().then<YoutubeMusicLibrary?>((l) => l, onError: (Object _) => null);
  if (!context.mounted) return;
  final p = lib?.playlists.where((p) => p.id == id).firstOrNull;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.joinedPlaylist(p?.title ?? tr.thePlaylist))));
  openRemotePlaylist(context, p ?? RemotePlaylist(id: id, title: tr.sharedPlaylist, count: 0));
}

/// "Import a playlist" from Spotify, Apple Music or Deezer, then opens it.
Future<void> importPlaylist(BuildContext context, {bool fromFile = false}) async {
  final imported = await askToImportPlaylist(context, fromFile: fromFile);
  if (imported == null || !context.mounted) return;
  if (imported.local case final p?) {
    ShellScope.of(context).openCollection(PlayerScope.read(context).playlistCollection(p));
  } else if (imported.youtubeId case final id?) {
    openRemotePlaylist(context, RemotePlaylist(id: id, title: imported.title, count: 0));
  }
}

/// Opens a library playlist or a public album / playlist in the current tab.
void openRemotePlaylist(BuildContext context, RemotePlaylist p, {ShellScope? shell, YoutubeMusicAccount? account}) {
  final music = account ?? PlayerScope.read(context).ytMusic;
  final navigation = shell ?? ShellScope.of(context);
  // Library playlists open editable when they're the user's own.
  if (p.browseId == null && music.canEdit) {
    navigation.open(location: Locations.remotePlaylist(p.id), LibraryPlaylistPage(playlist: p));
    return;
  }
  final artistId = p.browseId?.startsWith('UC') ?? false ? p.browseId : null;
  final podcast = p.browseId?.startsWith('MPSP') ?? false;
  navigation.open(
    location: Locations.remotePlaylist(p.id),
    RemoteCollectionPage(
      title: p.title,
      actions: [
        if (artistId != null) FollowButton(artistId: artistId, name: p.title),
        if (artistId == null && p.browseId != null && !p.browseId!.startsWith('MPSP'))
          SaveToLibraryButton(browseId: p.browseId!),
      ],
      hasMore: podcast ? () => music.hasOlderEpisodes(p.browseId!) : null,
      loadMore: podcast ? () => music.olderEpisodes(p.browseId!) : null,
      load: () async {
        if (artistId != null) {
          final catalog = await music.artistTracks(artistId);
          return Collection(
            kind: CollectionKind.remoteArtist,
            id: artistId,
            title: p.title,
            subtitle: tr.artist,
            tracks: catalog.songs,
            artistVideos: catalog.videos,
          );
        }
        return Collection(
          kind: CollectionKind.remote,
          title: p.title,
          subtitle: p.subtitle ?? 'YouTube Music',
          tracks: await music.collectionTracks(p),
          coverKey: p.browseId == null ? PlaylistCovers.remoteKey(p.id) : null,
        );
      },
    ),
  );
}

/// Placeholder track used only to show a playlist's cover image: its own, or [fallback] instead.
Track playlistCover(RemotePlaylist p, {String? fallback}) => Track.youtube(
  // Covers are kept by id: the first song's cover gets an id of its own, or the "no picture" kept for the card
  // would stay.
  videoId: fallback != null ? 'playlist-${p.id}-first' : 'playlist-${p.id}',
  title: p.title,
  artist: '',
  artworkUrl: fallback ?? p.thumbnailUrl,
);

/// The cover of [p]'s first song when the card's own picture can't be shown, else null (the card keeps its own).
/// YouTube Music's mixes come with `music.youtube.com/image/mixart`, which its app draws itself and isn't an image,
/// and some playlists' thumbnails answer 404. Asked once per playlist; the songs are the ones opening it shows.
Future<String?> firstSongCover(YoutubeMusicAccount music, RemotePlaylist p) => _firstCovers[p.id] ??= () async {
  final own = p.thumbnailUrl;
  if (own != null && !own.contains('music.youtube.com/image/')) {
    if (await Metadata.artwork(playlistCover(p)) != null) return null;
  }
  try {
    return (await music.collectionTracks(p)).map((t) => t.artworkUrl).nonNulls.firstOrNull;
  } catch (e) {
    _firstCovers.remove(p.id);
    debugPrint('No first song cover for ${p.id}: $e');
    return null;
  }
}();

final _firstCovers = <String, Future<String?>>{};

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(title, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8))],
      ),
    );
  }
}

/// Readable column width for forms and prose on very wide windows.
class _Narrow extends StatelessWidget {
  const _Narrow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: child,
        ),
      ),
    );
  }
}

/// "Sign in with Google" strip for people not signed in to YouTube Music yet.
class SignInBanner extends StatelessWidget {
  const SignInBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Features.youtubeSignIn) return const SizedBox.shrink();
    final account = PlayerScope.of(context).ytMusic;
    final text = Theme.of(context).textTheme;
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(color: AppColors.elevated, borderRadius: BorderRadius.circular(8)),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(tr.ytSignInPrompt, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.inverse, foregroundColor: AppColors.onInverse),
              onPressed: account.connecting ? null : () => signInToYoutubeMusic(context),
              icon: const AppIcon(Icons.login_rounded),
              label: Text(account.connecting ? tr.signingIn : tr.signInWithGoogle),
            ),
          ],
        ),
      ),
    );
  }
}

/// Home, Explore and Charts shelves, as one sliver.
class DiscoverShelves extends StatelessWidget {
  const DiscoverShelves({super.key});

  // YtMusicWeb requests English metadata, including when the app uses another language.
  static final _trending = RegExp(r'\btrending\b', caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: c.ytMusic,
      builder: (context, _) {
        // Last session's shelves (or today's) at once; no spinner on launch.
        final now = c.ytMusic.discovered;
        if (now != null) return _shelves(context, c, now);
        return FutureBuilder<List<RemoteShelf>>(
          future: c.ytMusic.discover(),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SliverToBoxAdapter(child: SkeletonShelves());
            }
            if (snap.hasError) {
              return SliverToBoxAdapter(
                child: _Narrow(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr.ytLoadFailed,
                          style: text.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.error),
                        ),
                        const SizedBox(height: 8),
                        TextButton(onPressed: () => c.ytMusic.discover(refresh: true), child: Text(tr.tryAgain)),
                      ],
                    ),
                  ),
                ),
              );
            }
            return _shelves(context, c, snap.data!);
          },
        );
      },
    );
  }

  Widget _shelves(BuildContext context, PlayerController c, List<RemoteShelf> shelves) => SliverList.list(
    children: [
      const YtmBrowseLinks(),
      ...remoteShelfWidgets(
        context,
        c,
        shelves.where((shelf) => !_trending.hasMatch(shelf.title)).toList(),
        compactSpacing: true,
      ),
    ],
  );
}

/// YouTube Music's carousels as widgets: songs play, albums and playlists open.
List<Widget> remoteShelfWidgets(
  BuildContext context,
  PlayerController c,
  List<RemoteShelf> shelves, {
  bool compactSpacing = false,
}) {
  final shell = ShellScope.of(context);
  return [
    for (final (si, shelf) in shelves.indexed)
      FadeIn(
        delay: Duration(milliseconds: 70 * (si < 5 ? si : 5)),
        child: Shelf(
          title: shelf.title,
          compactSpacing: compactSpacing,
          icon: Icons.local_fire_department_rounded,
          cards: [
            for (final (i, t) in shelf.tracks.indexed)
              MediaCard(
                track: t,
                title: t.title,
                subtitle: t.artist,
                online: !c.isOffline(t),
                onTap: () => shell.playAndOpen(() => c.playList(shelf.tracks, i, from: shelf.title)),
                onPlay: () => c.playList(shelf.tracks, i, from: shelf.title),
              ),
            for (final p in shelf.collections) RemotePlaylistCard(playlist: p),
          ],
        ),
      ),
  ];
}

/// A YouTube Music album, playlist or mix as a card that opens it. A card whose picture doesn't load (Fresh finds'
/// mixes, a playlist's missing thumbnail) shows its first song's cover.
class RemotePlaylistCard extends StatelessWidget {
  const RemotePlaylistCard({super.key, required this.playlist});

  final RemotePlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final p = playlist;
    return FutureBuilder<String?>(
      future: firstSongCover(PlayerScope.read(context).ytMusic, p),
      builder: (context, first) => MediaCard(
        track: PlaylistCovers.instance.coverOr(PlaylistCovers.remoteKey(p.id), playlistCover(p, fallback: first.data)),
        title: p.title,
        subtitle: p.subtitle ?? tr.playlist,
        online: true,
        onTap: () => openRemotePlaylist(context, p),
      ),
    );
  }
}

/// Loads a remote playlist, then shows it like any other collection.
class RemoteCollectionPage extends StatefulWidget {
  const RemoteCollectionPage({
    super.key,
    required this.title,
    required this.load,
    this.actions = const [],
    this.hasMore,
    this.loadMore,
  });

  final String title;
  final Future<Collection> Function() load;

  /// For a podcast show: whether older episodes are there to load, and loading the next page of them.
  final bool Function()? hasMore;
  final Future<List<Track>> Function()? loadMore;

  /// Extra buttons next to Play / Shuffle (Follow on artist pages).
  final List<Widget> actions;

  @override
  State<RemoteCollectionPage> createState() => _RemoteCollectionPageState();
}

class _RemoteCollectionPageState extends State<RemoteCollectionPage> {
  late Future<Collection> _future = widget.load();

  /// The collection with the older episodes loaded since.
  Collection? _grown;
  bool _loadingMore = false;

  Future<void> _more(Collection shown) async {
    setState(() => _loadingMore = true);
    try {
      final more = await widget.loadMore!();
      if (mounted) setState(() => _grown = shown.withTracks([...shown.tracks, ...more]));
    } catch (e) {
      debugPrint('Older episodes: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.playlistLoadFailed)));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        if (snap.data case final loaded?) {
          final shown = _grown ?? loaded;
          final more = widget.loadMore != null && (widget.hasMore?.call() ?? false);
          return CollectionPage(
            collection: shown,
            actions: widget.actions,
            footer: !more
                ? null
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: Center(
                      child: _loadingMore
                          ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                          : OutlinedButton.icon(
                              onPressed: () => _more(shown),
                              icon: const AppIcon(Icons.expand_more_rounded),
                              label: Text(tr.olderEpisodes),
                            ),
                    ),
                  ),
          );
        }
        return PageScaffold(
          title: widget.title,
          slivers: [
            SliverToBoxAdapter(child: _Header(widget.title)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(snap.hasError ? 48 : 0),
                child: Center(
                  child: !snap.hasError
                      ? const SkeletonPage()
                      : Column(
                          children: [
                            Text(tr.playlistLoadFailed),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () => setState(() => _future = widget.load()),
                              icon: const AppIcon(Icons.refresh_rounded),
                              label: Text(tr.tryAgain),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One of the library's playlists. If the account owns it, it can be renamed,
/// made public or private, shared with friends, deleted, and songs can be
/// removed from it. In a shared playlist everyone can remove songs.
class LibraryPlaylistPage extends StatefulWidget {
  const LibraryPlaylistPage({super.key, required this.playlist});

  final RemotePlaylist playlist;

  @override
  State<LibraryPlaylistPage> createState() => _LibraryPlaylistPageState();
}

class _LibraryPlaylistPageState extends State<LibraryPlaylistPage> {
  late final YoutubeMusicAccount _account = PlayerScope.read(context).ytMusic;
  late String _title = widget.playlist.title;

  /// Opened before: shown at once from the copy kept then, edits included.
  late RemotePlaylistDetails? _shown = _account.cachedPlaylist(widget.playlist.id);
  Object? _error;
  VoidCallback? _unsettle;

  @override
  void initState() {
    super.initState();
    _account.addListener(_follow);
    // Already showing the copy kept last time: the refresh (fetch, parse, rebuild of every row)
    // waits until the page has slid in, so it doesn't land on the transition's frames.
    if (_shown == null) {
      _reload();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anim = ModalRoute.of(context)?.animation;
      if (anim == null || anim.status != AnimationStatus.forward) {
        _reload();
        return;
      }
      void settled(AnimationStatus status) {
        if (status != AnimationStatus.completed && status != AnimationStatus.dismissed) return;
        anim.removeStatusListener(settled);
        _unsettle = null;
        if (mounted) _reload();
      }

      anim.addStatusListener(settled);
      _unsettle = () => anim.removeStatusListener(settled);
    });
  }

  @override
  void dispose() {
    _account.removeListener(_follow);
    _unsettle?.call();
    super.dispose();
  }

  /// Songs added or removed anywhere in the app show here as they happen.
  void _follow() {
    final d = _account.cachedPlaylist(widget.playlist.id);
    if (d != null && !identical(d, _shown)) setState(() => _shown = d);
  }

  /// Brings the playlist up to date; what's shown stays until then.
  Future<void> _reload() async {
    try {
      final d = await _account.playlistDetails(widget.playlist.id);
      if (mounted) {
        setState(() {
          _shown = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && _shown == null) setState(() => _error = e);
    }
  }

  Future<void> _rename() async {
    final answer = await askPlaylistName(context, initialTitle: _title, askPrivacy: false);
    if (answer != null) await _renameTo(answer.title);
  }

  Future<void> _renameTo(String title) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _account.renamePlaylist(widget.playlist.id, title);
      if (mounted) setState(() => _title = title);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(YoutubeMusicAccount.describe(e))));
    }
  }

  Future<void> _move(int from, int to) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _account.moveInPlaylist(widget.playlist.id, from, to);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(YoutubeMusicAccount.describe(e))));
    }
  }

  Future<void> _setPrivacy(PlaylistPrivacy privacy) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _account.setPlaylistPrivacy(widget.playlist.id, privacy);
      messenger.showSnackBar(SnackBar(content: Text(tr.playlistIsNow(privacy.label))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(YoutubeMusicAccount.describe(e))));
    }
  }

  Future<void> _invite(RemotePlaylistDetails d) async {
    if (await inviteToPlaylist(context, widget.playlist.id, d.privacy)) _reload();
  }

  Future<void> _stopSharing() async {
    if (await stopSharingPlaylist(context, widget.playlist.id)) _reload();
  }

  Future<void> _delete() async {
    final account = _account;
    final messenger = ScaffoldMessenger.of(context);
    final history = ShellScope.of(context).history;
    final navigator = Navigator.of(context);
    final sure = await confirmDialog(
      context,
      title: tr.deletePlaylistQuestion,
      body: tr.deleteYtPlaylistBody(_title),
      confirmLabel: tr.delete,
      destructive: true,
    );
    if (sure != true) return;
    try {
      await account.deletePlaylist(widget.playlist.id);
      messenger.showSnackBar(SnackBar(content: Text(tr.deletedNamed(_title))));
      history != null ? history.back() : navigator.maybePop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(YoutubeMusicAccount.describe(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _shown;
    if (d == null) {
      return PageScaffold(
        title: _title,
        slivers: [
          SliverToBoxAdapter(child: _Header(_title)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(_error != null ? 48 : 0),
              child: Center(
                child: _error != null
                    ? Column(
                        children: [
                          Text(tr.playlistLoadFailed),
                          TextButton(
                            onPressed: () {
                              setState(() => _error = null);
                              _reload();
                            },
                            child: Text(tr.tryAgain),
                          ),
                        ],
                      )
                    : const SkeletonPage(),
              ),
            ),
          ),
        ],
      );
    }
    final collection = Collection(
      kind: CollectionKind.remote,
      title: _title,
      subtitle: [if (d.privacy != null) d.privacy!.label, if (d.collaborative) tr.shared, 'YouTube Music'].join(' · '),
      tracks: d.tracks,
      coverKey: PlaylistCovers.remoteKey(widget.playlist.id),
    );
    return PlaylistEditScope(
      canRemove: (t) => (d.owned || d.collaborative) && t.videoId != null && d.rowIds.containsKey(t.id),
      removeMany: d.owned || d.collaborative
          ? (context, tracks) => removeSelectedFromRemotePlaylist(context, widget.playlist.id, tracks, d.rowIds)
          : null,
      remove: (context, t) async {
        final row = d.rowIds[t.id];
        if (row != null) await removeFromRemotePlaylist(context, widget.playlist.id, t, row);
      },
      child: CollectionPage(
        collection: collection,
        onRename: d.owned ? _renameTo : null,
        onReorder: (d.owned || d.collaborative) && d.rowIds.length == d.tracks.length ? _move : null,
        actions: [
          if (d.owned)
            PopupMenuButton<VoidCallback>(
              // Over the whole window, so a click anywhere (sidebar included) closes it.
              useRootNavigator: true,
              tooltip: tr.editPlaylist,
              icon: const AppIcon(Icons.more_horiz_rounded, size: 30),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => _invite(d),
                  child: MenuRow(leading: AppIcon(Icons.group_add_outlined), title: Text(tr.inviteFriends)),
                ),
                if (d.collaborative)
                  PopupMenuItem(
                    value: _stopSharing,
                    child: MenuRow(leading: AppIcon(Icons.group_off_outlined), title: Text(tr.stopSharing)),
                  ),
                PopupMenuItem(
                  value: _rename,
                  child: MenuRow(leading: AppIcon(Icons.edit_outlined), title: Text(tr.rename)),
                ),
                for (final p in PlaylistPrivacy.values)
                  if (p != d.privacy)
                    PopupMenuItem(
                      value: () => _setPrivacy(p),
                      child: MenuRow(
                        leading: AppIcon(switch (p) {
                          PlaylistPrivacy.public => Icons.public_rounded,
                          PlaylistPrivacy.unlisted => Icons.link_rounded,
                          PlaylistPrivacy.private => Icons.lock_outline_rounded,
                        }),
                        title: Text(tr.makePrivacy(p.label)),
                      ),
                    ),
                PopupMenuItem(
                  value: _delete,
                  child: MenuRow(leading: AppIcon(Icons.delete_outline_rounded), title: Text(tr.deletePlaylist)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
