import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/appearance.dart';
import '../../services/daily_mix.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/on_this_day.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../../services/playlist_covers.dart';
import '../../services/video_mode.dart';
import '../../services/youtube_music_account.dart';
import '../debug_switches.dart';
import '../playlist_cover_edit.dart';
import '../player/player_common.dart' show ArtistLinks;
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/shelf.dart';
import '../widgets/streak_badge.dart';
import '../widgets/track_row.dart' show openArtist;
import 'downloads_page.dart';
import 'layout_settings.dart';
import 'discovery_swipe_page.dart';
import 'music_gacha_page.dart';
import 'video_page.dart';
import '../navigation.dart' show Locations;
import 'youtube_music_page.dart';
import '../widgets/menus.dart';
import '../widgets/skeleton.dart';
import '../widgets/app_icon.dart';

/// One Home for everything: your files, your Riflay playlists and your
/// YouTube Music library side by side, then YouTube Music's own shelves.
/// Streamed songs carry a cloud mark; everything else plays offline.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static IconData greetingIcon() {
    final h = DateTime.now().hour;
    return h < 5 || h >= 18 ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded;
  }

  static String greeting() {
    final h = DateTime.now().hour;
    return h < 5
        ? tr.greetingNight
        : h < 12
        ? tr.greetingMorning
        : h < 18
        ? tr.greetingAfternoon
        : tr.greetingEvening;
  }

  /// Home's bodies built, for tests: a song starting or pausing must not add to it.
  @visibleForTesting
  static int debugBuilds = 0;

  /// The ids of what was played last, in order: a change here (and not each song change) redraws "Recently played".
  static Object _recentKey(PlayerController c) => c.recentlyPlayedRevision;

  @override
  Widget build(BuildContext context) {
    // The library, the YouTube Music account and Layout settings, not each change of what's playing
    // (a song starting, play / pause): what shows that is a small leaf below.
    final c = PlayerScope.identity(context);
    // YouTube video mode: videos to watch in place of music.
    return ValueListenableBuilder(
      valueListenable: VideoMode.youtube,
      builder: (context, videos, _) => videos && Features.videoMode
          ? const VideoHome()
          : ListenableBuilder(
              listenable: Listenable.merge([
                c.libraryRevision,
                c.ytMusic,
                LayoutPrefs.instance,
                PlaylistCovers.instance,
              ]),
              builder: (context, _) => _build(context, c, c.ytMusic.libraryNow),
            ),
    );
  }

  Widget _build(BuildContext context, PlayerController c, YoutubeMusicLibrary? online) {
    debugBuilds++;
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;
    final account = c.ytMusic;

    final albums = c.albums;
    final followedArtists = online?.artists ?? const <RemotePlaylist>[];
    final followedChannels = followedArtists.map((artist) => artist.id).toSet();
    final artists = followedChannels.isEmpty
        ? c.artists
        : c.artists.where((artist) => !followedChannels.contains(youtubeSongOf(artist)?.artistId)).toList();
    final liked = online == null || online.liked.isEmpty ? null : likedCollection(online.liked);
    final playlists = c.playlists;
    final remotePlaylists = online?.playlists ?? const <RemotePlaylist>[];

    final carousel =
        LayoutPrefs.instance.homeStyle == HomeStyle.carousel &&
        LayoutPrefs.instance.performance != PerformanceMode.lightweight;
    final quickPicks = <QuickTile>[
      if (c.library.isNotEmpty)
        QuickTile(
          title: tr.allSongs,
          subtitle: tr.songsCount(c.allSongs.tracks.length),
          leading: PlaylistArtwork(
            coverKey: c.allSongs.coverKey,
            fallback: CoverMosaic(tracks: c.allSongs.tracks, radius: 0),
          ),
          onTap: () => shell.openCollection(c.allSongs),
          onPlay: () => c.playCollection(c.allSongs),
        ),
      if (liked != null)
        QuickTile(
          title: tr.likedMusic,
          subtitle: tr.songsCount(liked.tracks.length),
          leading: PlaylistArtwork(
            coverKey: liked.coverKey,
            fallback: CoverMosaic(tracks: liked.tracks, radius: 0),
          ),
          onTap: () => shell.openCollection(liked),
          onPlay: () => c.playCollection(liked),
        ),
      for (final p in playlists.take(3))
        QuickTile(
          title: p.name,
          subtitle: tr.playlistOnRiflay(p.tracks.length),
          leading: PlaylistArtwork(
            coverKey: PlaylistCovers.playlistKey(p.id),
            fallback: CoverMosaic(tracks: p.tracks, radius: 0),
          ),
          onTap: () => shell.openCollection(c.playlistCollection(p)),
          onPlay: p.tracks.isEmpty ? null : () => c.playCollection(c.playlistCollection(p)),
        ),
      for (final p in remotePlaylists.take(3))
        QuickTile(
          title: p.title,
          subtitle: p.count == 0 ? 'YouTube Music' : tr.playlistOnYoutubeMusic(p.count),
          leading: PlaylistArtwork(
            coverKey: PlaylistCovers.remoteKey(p.id),
            fallback: Artwork(track: playlistCover(p), radius: 0),
          ),
          onTap: () => openRemotePlaylist(context, p),
        ),
      for (final a in albums.take(3))
        QuickTile(
          title: a.title,
          subtitle: a.subtitle,
          leading: Artwork(track: a.cover, radius: 0),
          onTap: () => shell.openCollection(a),
          onPlay: () => c.playCollection(a),
        ),
    ].take(shell.compact || LayoutPrefs.instance.detailedQuickAccess ? 6 : 8).toList();
    final detailedQuick = LayoutPrefs.instance.detailedQuickAccess;

    // Home's sections, in the order and with the ones switched on in Settings › Look & feel › Pages & navigation.
    final sections = <HomeSection, List<Widget>>{
      HomeSection.quickPicks: [
        if (carousel)
          PlayerSelect<Object>(
            select: _recentKey,
            builder: (context, _, _) {
              final picks = {
                for (final track in [
                  ...c.recentlyPlayed.take(8),
                  ...c.recentlyAdded.take(8),
                  ...?account.discovered?.expand((shelf) => shelf.tracks).take(8),
                ])
                  track.id: track,
              }.values.take(8).toList();
              if (picks.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
              return SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(tr.quickPicks, compactSpacing: true, icon: Icons.bolt_rounded),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      child: QuickPicksCarousel(tracks: picks),
                    ),
                  ],
                ),
              );
            },
          ),
        if (carousel && quickPicks.isNotEmpty)
          _shelf(
            tr.speedDial,
            quickPicks.length,
            (i) {
              final pick = quickPicks[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: _HomeArtworkCard(artwork: pick.leading, title: pick.title, onTap: pick.onTap, compact: true),
                  ),
                ),
              );
            },
            artworkOnly: true,
            icon: Icons.speed_rounded,
          ),
        if (quickPicks.isNotEmpty && !carousel)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid.builder(
              gridDelegate: detailedQuick
                  ? SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: shell.compact ? 2 : 3,
                      mainAxisExtent: LayoutPrefs.dense(60, 52),
                      mainAxisSpacing: LayoutPrefs.dense(8, 4),
                      crossAxisSpacing: LayoutPrefs.dense(8, 4),
                    )
                  : SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: shell.compact ? 260 : 360,
                      mainAxisExtent: LayoutPrefs.dense(shell.compact ? 56 : 64, shell.compact ? 48 : 52),
                      mainAxisSpacing: LayoutPrefs.dense(8, 4),
                      crossAxisSpacing: LayoutPrefs.dense(8, 4),
                    ),
              itemCount: quickPicks.length,
              itemBuilder: (_, i) => quickPicks[i],
            ),
          ),
        if (!account.isSignedIn) const SliverToBoxAdapter(child: SignInBanner()),
      ],
      HomeSection.dailyMix: [
        _DailyMixShelf(
          key: const ValueKey(HomeSection.dailyMix),
          player: c,
          available: c.library
              .followedBy(online?.liked ?? const [])
              .followedBy(account.discovered?.expand((shelf) => shelf.tracks) ?? const []),
        ),
      ],
      HomeSection.recentlyPlayed: [
        // What was played changes with each song, but the shelf only when the list does. Keyed: a section
        // appearing above it must not rebuild it from scratch (SteadyOrder would forget the order it shows).
        PlayerSelect<Object>(
          key: const ValueKey(HomeSection.recentlyPlayed),
          select: _recentKey,
          builder: (context, _, _) => SteadyOrder(
            tracks: c.recentlyPlayed,
            builder: (context, recent) {
              if (recent.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
              return _shelf(tr.recentlyPlayed, icon: Icons.schedule_rounded, recent.length, (i) {
                final t = recent[i];
                return MediaCard(
                  track: t,
                  title: t.title,
                  subtitle: t.artist,
                  online: !c.isOffline(t),
                  mergedMark: true,
                  onTap: () => shell.playAndOpen(() => c.playList(recent, i, from: tr.recentlyPlayed)),
                  onPlay: () => c.playList(recent, i, from: tr.recentlyPlayed),
                );
              });
            },
          ),
        ),
      ],
      HomeSection.onThisDay: [
        ListenableBuilder(
          key: const ValueKey(HomeSection.onThisDay),
          listenable: PlayHistory.instance,
          builder: (context, _) {
            final songs = [for (final s in onThisDay(PlayHistory.instance)) s.toTrack()];
            if (songs.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
            return _shelf(tr.onThisDay, icon: Icons.history_edu_rounded, songs.length, (i) {
              final t = songs[i];
              return MediaCard(
                track: t,
                title: t.title,
                subtitle: t.artist,
                online: !c.isOffline(t),
                onTap: () => shell.playAndOpen(() => c.playList(songs, i, from: tr.onThisDay)),
                onPlay: () => c.playList(songs, i, from: tr.onThisDay),
              );
            });
          },
        ),
      ],
      HomeSection.playlists: [
        if (playlists.isNotEmpty || remotePlaylists.isNotEmpty)
          _shelf(tr.yourPlaylists, icon: Icons.queue_music_rounded, playlists.length + remotePlaylists.length, (i) {
            if (i < playlists.length) {
              final p = playlists[i];
              return MediaCard(
                track: PlaylistCovers.instance.coverOr(PlaylistCovers.playlistKey(p.id), p.tracks.firstOrNull),
                title: p.name,
                subtitle: tr.playlistOnRiflay(p.tracks.length),
                onTap: () => shell.openCollection(c.playlistCollection(p)),
                onPlay: p.tracks.isEmpty ? null : () => c.playCollection(c.playlistCollection(p)),
              );
            }
            final p = remotePlaylists[i - playlists.length];
            return MediaCard(
              track: PlaylistCovers.instance.coverOr(PlaylistCovers.remoteKey(p.id), playlistCover(p)),
              title: p.title,
              subtitle: p.count == 0 ? 'YouTube Music' : tr.playlistOnYoutubeMusic(p.count),
              online: true,
              onTap: () => openRemotePlaylist(context, p),
            );
          }),
      ],
      HomeSection.albums: [
        if (albums.isNotEmpty)
          _shelf(tr.yourAlbums, icon: Icons.album_rounded, albums.length, (i) {
            final a = albums[i];
            return MediaCard(
              track: a.cover,
              title: a.title,
              subtitle: a.subtitle,
              onTap: () => shell.openCollection(a),
              onPlay: () => c.playCollection(a),
            );
          }),
      ],
      HomeSection.artists: [
        if (artists.isNotEmpty || followedArtists.isNotEmpty)
          _shelf(tr.artists, icon: Icons.person_rounded, followedArtists.length + artists.length, (i) {
            if (i < followedArtists.length) {
              final artist = followedArtists[i];
              return MediaCard(
                track: playlistCover(artist),
                title: artist.title,
                subtitle: tr.artist,
                circle: true,
                online: true,
                onTap: () => openRemotePlaylist(context, artist),
              );
            }
            final a = artists[i - followedArtists.length];
            return MediaCard(
              track: a.cover,
              title: a.title,
              subtitle: tr.artist,
              circle: true,
              onTap: openHomeArtist(context, c, a, shell: shell),
              onPlay: () => c.playCollection(a),
            );
          }),
      ],
      HomeSection.discover: [
        if (c.library.isEmpty) const SliverToBoxAdapter(child: _AddYourMusic()),
        const DiscoverShelves(),
      ],
      HomeSection.recentlyAdded: [
        if (c.library.isNotEmpty)
          _shelf(tr.recentlyAdded, icon: Icons.new_releases_rounded, math.min(20, c.recentlyAdded.length), (i) {
            final t = c.recentlyAdded[i];
            return MediaCard(
              track: t,
              title: t.title,
              subtitle: t.artist,
              onTap: () => shell.playAndOpen(() => c.playList(c.recentlyAdded, i, from: tr.recentlyAdded)),
              onPlay: () => c.playList(c.recentlyAdded, i, from: tr.recentlyAdded),
            );
          }, onShowAll: () => shell.openCollection(c.allSongs)),
      ],
    };

    // What follows the greeting: the quick access grid has no title (and no room) above it.
    final gridNext =
        LayoutPrefs.instance.homeShown.firstOrNull == HomeSection.quickPicks && !carousel && quickPicks.isNotEmpty;
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          // The chip is shorter than the headline: room above it matches the room under it, whether a section
          // title (which brings 16 of its own above it) or the quick access grid (none) comes next.
          padding: LayoutPrefs.instance.greetingChip
              ? (gridNext ? EdgeInsets.fromLTRB(pad, 12, pad, 20) : EdgeInsets.fromLTRB(pad, 20, pad, 12))
              : EdgeInsets.fromLTRB(pad, 0, pad, 16),
          // The listening streak beside the greeting: the first thing seen.
          child: Row(
            children: [
              Expanded(
                child: LayoutPrefs.instance.greetingChip
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: GreetingChip(icon: greetingIcon(), label: greeting()),
                      )
                    : Text(
                        greeting(),
                        style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
                      ),
              ),
              // Discovery Swipe & Music Gacha beside the greeting: the toolbar can be hidden, this row can't.
              IconButton(
                tooltip: 'Discovery Swipe',
                icon: const AppIcon(Icons.swipe_rounded),
                onPressed: () => shell.open(const DiscoverySwipePage(), location: 'discover-swipe'),
              ),
              IconButton(
                tooltip: tr.musicGacha,
                icon: const AppIcon(Icons.casino_rounded),
                onPressed: () => shell.open(const MusicGachaPage(), location: Locations.gacha),
              ),
              const StreakBadge(),
            ],
          ),
        ),
      ),
      // With nothing in the library yet, what Home is for, under the greeting.
      if (c.library.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
            child: Text(tr.homeIntro, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          ),
        ),
      for (final section in LayoutPrefs.instance.homeShown) ...sections[section]!,
      // The invitation to add songs stays even when YouTube Music's shelves are switched off.
      if (c.library.isEmpty && LayoutPrefs.instance.homeHidden.contains(HomeSection.discover))
        const SliverToBoxAdapter(child: _AddYourMusic()),
    ];
    final actions = <Widget>[
      IconButton(
        tooltip: tr.customizeHome,
        icon: const AppIcon(Icons.tune_rounded),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AppDialog(
            title: tr.customizeHome,
            content: const HomeCustomization(),
            actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr.done))],
          ),
        ),
      ),
      PlayerSelect<bool>(
        select: (c) => c.scanning,
        builder: (context, scanning, _) => scanning
            ? const Padding(padding: EdgeInsets.all(12), child: SkeletonBox.circle(size: 18))
            : const SizedBox.shrink(),
      ),
      IconButton(
        tooltip: tr.refresh,
        onPressed: () {
          account.discover(refresh: true);
          if (account.isSignedIn) account.library(refresh: true);
        },
        icon: const AppIcon(Icons.refresh_rounded),
      ),
      if (shell.compact && Features.downloads) const DownloadsButton(),
      if (Features.localLibrary) _AddMenu(shell: shell),
    ];

    // Only themes that follow the cover use artwork for the header. Keep updates local to the header scaffold.
    return PlayerSelect<Track?>(
      select: (c) => c.currentTrack ?? c.recentlyPlayed.firstOrNull,
      builder: (context, track, _) => ListenableBuilder(
        listenable: Appearance.instance,
        builder: (context, _) => AccentBuilder(
          track: Appearance.instance.followsCover ? track : null,
          builder: (context, accent) => PageScaffold(
            gradientColor: accent,
            brand: true,
            hideToolbar: !LayoutPrefs.instance.showHomeToolbar,
            actions: actions,
            slivers: slivers,
          ),
        ),
      ),
    );
  }

  Widget _shelf(
    String title,
    int count,
    Widget Function(int i) card, {
    VoidCallback? onShowAll,
    bool artworkOnly = false,
    IconData? icon,
  }) => SliverToBoxAdapter(
    child: Shelf.builder(
      title: title,
      icon: icon,
      count: count,
      card: card,
      onShowAll: onShowAll,
      compactSpacing: true,
      artworkOnly: artworkOnly,
    ),
  );
}

class _DailyMixShelf extends StatefulWidget {
  const _DailyMixShelf({super.key, required this.player, required this.available});

  final PlayerController player;
  final Iterable<Track> available;

  @override
  State<_DailyMixShelf> createState() => _DailyMixShelfState();
}

class _DailyMixShelfState extends State<_DailyMixShelf> {
  late Timer _midnight;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), () {
      setState(() {});
      _scheduleRefresh();
    });
  }

  @override
  void dispose() {
    _midnight.cancel();
    super.dispose();
  }

  /// The mixes, worked out again only when what they are made of changes: what was played, the library and the
  /// songs on offer, or the day. Home is built again on every visit (and a page coming in builds it in the frames of
  /// its transition): working the mixes out each time cost those frames ten milliseconds and more.
  static List<HomeMix>? _made;
  static Object? _madeFor;

  List<HomeMix> _mixes(PlayerController player) {
    final now = DateTime.now();
    final available = widget.available;
    final key = (
      player.recentlyPlayedRevision,
      player.libraryRevision.value,
      available.length,
      available.isEmpty ? null : available.first.id,
      now.year,
      now.month,
      now.day,
    );
    if (_made != null && key == _madeFor) return _made!;
    _madeFor = key;
    return _made = buildHomeMixes(recent: player.recentlyPlayed, available: available, day: now);
  }

  @override
  Widget build(BuildContext context) => PlayerSelect<Object>(
    select: HomePage._recentKey,
    builder: (context, _, _) {
      final player = widget.player;
      final made = [
        for (final mix in _mixes(player))
          Collection(
            kind: CollectionKind.smart,
            id: mix.id,
            title: switch (mix.kind) {
              MixKind.daily => tr.dailyMix,
              MixKind.artist => tr.artistMix(mix.artist ?? ''),
              MixKind.discovery => tr.discoveryMix,
            },
            subtitle: switch (mix.kind) {
              MixKind.daily => tr.dailyMixDescription,
              MixKind.artist => tr.artistMixDescription(mix.artist ?? ''),
              MixKind.discovery => tr.discoveryMixDescription,
            },
            tracks: mix.tracks,
          ),
      ];
      // The radios started lately come first: their temporary playlists stay reachable here. YouTube Music's own
      // mixes for the account (signed in) come after Riflay's.
      return ListenableBuilder(
        listenable: Listenable.merge([player.recentRadios, player.ytMusic]),
        builder: (context, _) {
          final all = [...player.recentRadios.value, ...made];
          final online = player.ytMusic.personalMixes;
          if (all.isEmpty && online.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
          return SliverToBoxAdapter(
            child: Shelf.builder(
              title: tr.madeForYou,
              icon: Icons.auto_awesome_rounded,
              count: all.length + online.length,
              compactSpacing: true,
              card: (i) {
                if (i >= all.length) return RemotePlaylistCard(playlist: online[i - all.length]);
                final mix = all[i];
                return MediaCard(
                  track: mix.cover,
                  title: mix.title,
                  subtitle: mix.subtitle,
                  onTap: () => ShellScope.of(context).openCollection(mix),
                  onPlay: () => player.playCollection(mix),
                );
              },
            ),
          );
        },
      );
    },
  );
}

/// Quick Picks' carousel: the focused card large, its neighbours narrow, a drag or a tap on a narrow one sliding
/// the focus over; it follows the song that is playing. Also the artist page's music videos ([from], [onOpen]).
class QuickPicksCarousel extends StatefulWidget {
  const QuickPicksCarousel({super.key, required this.tracks, this.from, this.onOpen});

  final List<Track> tracks;

  /// Where playback says it came from; Quick Picks by default.
  final String? from;

  /// What the large card and its play button do instead of playing and opening the player (a video: watch it).
  final void Function(int index)? onOpen;

  @override
  State<QuickPicksCarousel> createState() => QuickPicksCarouselState();
}

class QuickPicksCarouselState extends State<QuickPicksCarousel> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this);
  PlayerController? _player;
  String? _lastPlayingId;
  bool _initialized = false;

  int _playingIndex(PlayerController? player) {
    final id = player?.currentTrack?.id;
    if (id == null) return -1;
    return widget.tracks.indexWhere((t) => t.id == id);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = PlayerScope.read(context);
    if (!identical(player, _player)) {
      _player?.removeListener(_onPlayerChanged);
      _player = player..addListener(_onPlayerChanged);
    }
    if (!_initialized) {
      _initialized = true;
      final idx = _playingIndex(player);
      _lastPlayingId = player.currentTrack?.id;
      _pos.value = (idx >= 0 ? idx : 0).toDouble();
    }
  }

  @override
  void didUpdateWidget(covariant QuickPicksCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIdx = math.max(0, widget.tracks.length - 1).toDouble();
    if (_pos.value > maxIdx) _pos.value = maxIdx;
    if (oldWidget.tracks != widget.tracks) {
      _scrollToPlaying(animate: false);
    }
  }

  void _onPlayerChanged() {
    final id = _player?.currentTrack?.id;
    if (id == _lastPlayingId) return;
    _lastPlayingId = id;
    _scrollToPlaying(animate: true);
  }

  void _scrollToPlaying({required bool animate}) {
    final idx = _playingIndex(_player);
    if (idx < 0) return;
    _animateTo(idx, animate: animate);
  }

  void _animateTo(int idx, {bool animate = true}) {
    final clamped = idx.clamp(0, math.max(0, widget.tracks.length - 1)).toDouble();
    if (animate && LayoutPrefs.moves) {
      unawaited(
        _pos.animateTo(
          clamped,
          duration: LayoutPrefs.dur(const Duration(milliseconds: 380)),
          curve: Curves.easeOutCubic,
        ),
      );
    } else {
      _pos.value = clamped;
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayerChanged);
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final player = _player ?? PlayerScope.read(context);
    final tracks = widget.tracks;
    final height = (shell.width * .74).clamp(180.0, 300.0);
    Widget cardFor(int index, {required bool isSmall}) {
      final track = tracks[index];
      Future<void> play() => player.playList(tracks, index, from: widget.from ?? tr.quickPicks);
      final open = widget.onOpen;
      return ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: _HomeArtworkCard(
          artwork: Artwork(track: track, radius: 0),
          title: track.title,
          credits: track,
          onTap: isSmall
              ? () => _animateTo(index)
              : open != null
              ? () => open(index)
              : () => shell.playAndOpen(play),
          playButton: isSmall
              ? null
              : PlayerSelect<bool>(
                  select: (c) => c.currentTrack?.id == track.id && c.showsPlaying,
                  builder: (context, playing, _) => PlayButton(
                    playing: playing,
                    size: 40,
                    onPressed: playing ? player.togglePlay : (open != null ? () => open(index) : play),
                  ),
                ),
        ),
      );
    }

    if (tracks.length == 1) {
      return SizedBox(
        height: height,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(width: height, height: height, child: cardFor(0, isSmall: false)),
        ),
      );
    }

    const gap = 8.0;
    final count = tracks.length;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final smallW = count == 2
              ? ((w - gap) * 0.18).clamp(44.0, 84.0)
              : ((w - gap * 2) * (shell.compact ? 0.12 : 0.14)).clamp(36.0, 76.0);
          final bigW = count == 2 ? w - gap - smallW : w - gap * 2 - smallW * 2;
          final maxCam = count <= 3 ? 0.0 : (count - 3) * (smallW + gap);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _pos.stop(),
            onHorizontalDragUpdate: (d) {
              final next = (_pos.value - d.delta.dx / math.max(120.0, bigW * 0.72)).clamp(0.0, (count - 1).toDouble());
              _pos.value = next;
            },
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              final cur = _pos.value;
              final target = v < -220
                  ? cur.ceil()
                  : v > 220
                  ? cur.floor()
                  : cur.round();
              _animateTo(target);
            },
            child: AnimatedBuilder(
              animation: _pos,
              builder: (context, _) {
                final p = _pos.value.clamp(0.0, (count - 1).toDouble());
                final camX = count <= 3 ? 0.0 : ((p - 1.0) * (smallW + gap)).clamp(0.0, maxCam);
                final children = <Widget>[];
                var x = -camX;
                for (var i = 0; i < count; i++) {
                  final focus = (1.0 - (i - p).abs()).clamp(0.0, 1.0);
                  final itemW = smallW + (bigW - smallW) * focus;
                  if (x + itemW > -20 && x < w + 20) {
                    children.add(
                      Positioned(
                        key: ValueKey(tracks[i].id),
                        left: x,
                        top: 0,
                        width: itemW,
                        height: height,
                        child: cardFor(i, isSmall: focus < 0.55),
                      ),
                    );
                  }
                  x += itemW + gap;
                }
                return ClipRect(child: Stack(children: children));
              },
            ),
          );
        },
      ),
    );
  }
}

class _HomeArtworkCard extends StatelessWidget {
  const _HomeArtworkCard({
    required this.artwork,
    required this.title,
    required this.onTap,
    this.credits,
    this.playButton,
    this.compact = false,
  });

  final Widget artwork;
  final String title;
  final Track? credits;
  final VoidCallback onTap;
  final Widget? playButton;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(compact ? 20 : 28);
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: title,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, limits) => Stack(
              fit: StackFit.expand,
              children: [
                artwork,
                if (limits.maxWidth >= 80)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .68),
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 8 : 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    maxLines: compact ? 1 : 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: (compact ? text.labelLarge : text.titleLarge)?.copyWith(color: Colors.white),
                                  ),
                                  if (credits case final track? when !compact)
                                    ArtistLinks(
                                      track: track,
                                      showSource: false,
                                      style: text.bodyMedium?.copyWith(color: Colors.white),
                                    ),
                                ],
                              ),
                            ),
                            if (!compact && limits.maxWidth > 145) ?playButton,
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The song Home opens [artist] through: one of theirs that came from YouTube Music (a download remembers its
/// video), so the card leads to their page there. Best is one that names them first and knows their channel;
/// then one that names them first (the channel is looked up by name); then any (they are a featured artist).
/// Null when every song of theirs is a file of the person's own.
@visibleForTesting
Track? youtubeSongOf(Collection artist) {
  Track? first, any;
  for (final t in artist.tracks) {
    if (!t.isRemote && !t.isDownload) continue;
    any ??= t;
    if (t.artists.firstOrNull != artist.title) continue;
    if (t.artistId != null) return t;
    first ??= t;
  }
  return first ?? any;
}

/// What a tap on [artist] in Home's Artists shelf does. An artist with even one song from YouTube Music opens
/// their YouTube Music page (albums, singles, About), not the library's page holding only what was downloaded;
/// an artist known from the person's own files alone opens the library's page, the only one there is.
/// `RIFLAY_LOCAL_HOME_ARTISTS` opens the library's page for all of them.
VoidCallback openHomeArtist(BuildContext host, PlayerController c, Collection artist, {ShellScope? shell}) {
  final navigation = shell ?? ShellScope.of(host);
  final song = DebugSwitches.localHomeArtists ? null : youtubeSongOf(artist);
  final open = song == null ? null : openArtist(host, c, song, shell: navigation, name: artist.title);
  return open ?? () => navigation.openCollection(artist);
}

/// Keeps a most-recent-first shelf ("Recently played") from reshuffling under the pointer: playing a card moved it
/// to the front, so the next tap in the same place played another song. While the shelf stays in sight, songs
/// already on it keep their places and newly played ones go in front; the true order comes back when the page is
/// shown again after another one covered it.
class SteadyOrder extends StatefulWidget {
  const SteadyOrder({super.key, required this.tracks, required this.builder});

  /// Most recent first.
  final List<Track> tracks;
  final Widget Function(BuildContext context, List<Track> tracks) builder;

  /// [now]'s ids in the order to show, given the order [shown] last: new ones first (in [now]'s order), then the
  /// ones still there where they were.
  @visibleForTesting
  static List<String> order(List<String> shown, List<String> now) {
    final present = now.toSet();
    final before = shown.toSet();
    return [
      for (final id in now)
        if (!before.contains(id)) id,
      for (final id in shown)
        if (present.contains(id)) id,
    ];
  }

  @override
  State<SteadyOrder> createState() => _SteadyOrderState();
}

class _SteadyOrderState extends State<SteadyOrder> {
  List<String>? _shown;
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page over this one turns its tickers off; coming back into sight, the shelf is in true order again.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) _shown = null;
    _visible = visible;
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final t in widget.tracks) t.id: t};
    final ids = byId.keys.toList();
    final shown = _shown = _shown == null ? ids : SteadyOrder.order(_shown!, ids);
    return widget.builder(context, [for (final id in shown) byId[id]!]);
  }
}

/// Shown on Home while there are no files yet: a small invitation, not a wall.
class _AddYourMusic extends StatelessWidget {
  const _AddYourMusic();

  @override
  Widget build(BuildContext context) {
    if (!Features.localLibrary) return const SizedBox.shrink();
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.elevated, borderRadius: LayoutPrefs.corner(8)),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(tr.addMusicOffline, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
            OutlinedButton.icon(
              onPressed: shell.addFiles,
              icon: const AppIcon(Icons.audio_file_outlined),
              label: Text(tr.addSongs),
            ),
            if (shell.addFolder != null)
              OutlinedButton.icon(
                onPressed: shell.addFolder,
                icon: const AppIcon(Icons.folder_open_rounded),
                label: Text(tr.addFolder),
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact "jump back in" tile: artwork on the left, bold title, play button on hover.
class QuickTile extends StatefulWidget {
  const QuickTile({
    super.key,
    required this.title,
    required this.leading,
    required this.onTap,
    this.onPlay,
    this.subtitle,
  });

  final String title;

  /// Shown, with a menu, while Settings › Detailed quick access is on.
  final String? subtitle;
  final Widget leading;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  State<QuickTile> createState() => _QuickTileState();
}

class _QuickTileState extends State<QuickTile> {
  bool _hover = false;

  void _hovering(bool on) => setState(() => _hover = on);

  @override
  Widget build(BuildContext context) {
    if (LayoutPrefs.instance.detailedQuickAccess) return _detailed(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: _hover ? AppColors.textPrimary.withValues(alpha: 0.16) : AppColors.tile,
        borderRadius: LayoutPrefs.corner(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          child: Row(
            children: [
              AspectRatio(aspectRatio: 1, child: widget.leading),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (widget.onPlay != null)
                AnimatedOpacity(
                  opacity: _hover ? 1 : 0,
                  duration: LayoutPrefs.dur(const Duration(milliseconds: 150)),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PlayButton(
                      playing: false,
                      size: 36,
                      color: AppColors.accent,
                      iconColor: AppColors.onAccent,
                      onPressed: widget.onPlay,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on _QuickTileState {
  /// Three to a row: the cover inset on the tile, the title over its subtitle, and a menu at the end.
  Widget _detailed(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MouseRegion(
      onEnter: (_) => _hovering(true),
      onExit: (_) => _hovering(false),
      child: Material(
        color: _hover ? AppColors.textPrimary.withValues(alpha: 0.12) : AppColors.tile,
        borderRadius: LayoutPrefs.corner(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 4, 8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: LayoutPrefs.corner(4),
                  child: AspectRatio(aspectRatio: 1, child: widget.leading),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (widget.subtitle case final subtitle? when subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<VoidCallback>(
                  tooltip: tr.moreOptions,
                  icon: const AppIcon(Icons.more_vert_rounded, size: 20),
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    if (widget.onPlay case final play?) PopupMenuItem(value: play, child: Text(tr.play)),
                    PopupMenuItem(value: widget.onTap, child: Text(tr.openItem)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Home's greeting, small, on a chip with the time of day's icon.
class GreetingChip extends StatelessWidget {
  const GreetingChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: AppColors.tile, borderRadius: LayoutPrefs.corner(8)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 20, color: AppColors.textPrimary),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AddMenu extends StatelessWidget {
  const _AddMenu({required this.shell});

  final ShellScope shell;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      // Over the whole window, so a click anywhere (sidebar included) closes it.
      useRootNavigator: true,
      tooltip: tr.addMusic,
      icon: const AppIcon(Icons.add_rounded),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: shell.addFiles,
          child: MenuRow(leading: AppIcon(Icons.audio_file_outlined), title: Text(tr.addSongs)),
        ),
        if (shell.addFolder != null)
          PopupMenuItem(
            value: shell.addFolder,
            child: MenuRow(leading: AppIcon(Icons.folder_open_rounded), title: Text(tr.addFolder)),
          ),
        PopupMenuItem(
          value: shell.importFromYoutube,
          child: MenuRow(leading: AppIcon(Icons.add_link_rounded), title: Text(tr.importFromYouTube)),
        ),
      ],
    );
  }
}

class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({super.key, this.greeting});

  final String? greeting;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.library_music_outlined, size: 56, color: AppColors.textSecondary),
              const SizedBox(height: 24),
              if (greeting != null) Text(greeting!, style: text.titleMedium?.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Text(
                tr.noMusicYet,
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.8),
              ),
              const SizedBox(height: 12),
              Text(
                tr.noMusicYetBody,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 28),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.inverse,
                      foregroundColor: AppColors.onInverse,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    onPressed: shell.addFiles,
                    icon: const AppIcon(Icons.audio_file_rounded),
                    label: Text(tr.addSongs),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: BorderSide(color: AppColors.textMuted),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    onPressed: shell.importFromYoutube,
                    icon: const AppIcon(Icons.add_link_rounded),
                    label: Text(tr.fromYouTube),
                  ),
                  if (shell.addFolder != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: BorderSide(color: AppColors.textMuted),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      onPressed: shell.addFolder,
                      icon: const AppIcon(Icons.folder_open_rounded),
                      label: Text(tr.addFolder),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
