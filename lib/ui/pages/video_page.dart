import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../../services/youtube_stream.dart';
import '../../services/youtube_video_search.dart' show ChatMessage, LiveChatPage, WatchInfo, YoutubeVideoSearch;
import '../../services/youtube_video_search.dart' as yt show ChannelPage;
import '../../services/layout_prefs.dart';
import '../navigation.dart';
import '../player/video_controls_bar.dart';
import '../player/video_full_view.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/flower_cover.dart' show FlowerBorder;
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/about_music_card.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/shelf.dart';
import 'home_page.dart';
import '../widgets/skeleton.dart';
import '../widgets/video_mode.dart';
import '../widgets/video_quality.dart';
import '../widgets/tempo_pitch.dart';
import '../widgets/track_row.dart' show TrackMenuButton;
import '../player/player_parts.dart' show shareTrack;
import 'search/search_parts.dart';
import '../widgets/smooth_scroll.dart';

/// Home in YouTube video mode: Home's own look (the greeting, shelves of cards), filled with videos. Signed in, the
/// account's YouTube home; then, for the last videos played, the ones YouTube puts beside each.
class VideoHome extends StatefulWidget {
  const VideoHome({super.key});

  @override
  State<VideoHome> createState() => _VideoHomeState();
}

class _VideoHomeState extends State<VideoHome> {
  late Future<List<(String, List<Track>)>> _shelves = _load();

  /// How many recently played videos get a shelf of the videos beside them.
  static const _seeds = 3;

  Future<List<(String, List<Track>)>> _load() async {
    final c = PlayerScope.read(context);
    final recent = {for (final t in c.recentlyPlayed) ?t.videoId: t}.values.toList();
    Future<List<Track>> quiet(Future<List<Track>> f, String what) => f.catchError((Object e) {
      debugPrint('$what: $e');
      return <Track>[];
    });
    final seeds = recent.take(_seeds).toList();
    final [home, ...related] = await Future.wait([
      quiet(c.ytMusic.youtubeHome(), 'YouTube home'),
      for (final t in seeds) quiet(c.ytMusic.relatedVideos(t.videoId!), 'Videos beside ${t.videoId}'),
    ]);
    return [
      if (home.isNotEmpty) (tr.videoRecommended, home),
      if (recent.isNotEmpty) (tr.recentlyPlayed, recent),
      for (final (i, t) in seeds.indexed)
        if (related[i].isNotEmpty) (tr.videoMoreLike(t.title), related[i]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final pad = shell.compact ? 16.0 : 24.0;
    final text = Theme.of(context).textTheme;
    return PageScaffold(
      brand: true,
      hideToolbar: !LayoutPrefs.instance.showHomeToolbar,
      actions: [
        IconButton(
          tooltip: tr.refresh,
          onPressed: () => setState(() => _shelves = _load()),
          icon: const AppIcon(Icons.refresh_rounded),
        ),
      ],
      onRefresh: () async {
        setState(() => _shelves = _load());
        await _shelves;
      },
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: LayoutPrefs.instance.greetingChip
                ? EdgeInsets.fromLTRB(pad, 20, pad, 12)
                : EdgeInsets.fromLTRB(pad, 0, pad, 16),
            child: LayoutPrefs.instance.greetingChip
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GreetingChip(icon: HomePage.greetingIcon(), label: HomePage.greeting()),
                  )
                : Text(
                    HomePage.greeting(),
                    style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
                  ),
          ),
        ),
        FutureBuilder(
          future: _shelves,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return SearchSpinner(pad: pad);
            final shelves = snap.data ?? const [];
            if (shelves.isEmpty) return SearchNote(tr.videoHomeEmpty, pad: pad);
            // Home's artwork carousel on top, as on the music Home (its Carousel style): the first videos here.
            final carousel =
                LayoutPrefs.instance.homeStyle == HomeStyle.carousel &&
                LayoutPrefs.instance.performance != PerformanceMode.lightweight;
            final picks = shelves.first.$2.take(8).toList();
            return SliverList.list(
              children: [
                if (carousel) ...[
                  SectionTitle(tr.quickPicks, compactSpacing: true, icon: Icons.bolt_rounded),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    child: QuickPicksCarousel(
                      tracks: picks,
                      from: tr.youtubeVideoMode,
                      onOpen: (i) => watchVideo(context, picks[i]),
                    ),
                  ),
                ],
                for (final (title, tracks) in shelves)
                  Shelf.builder(
                    title: title,
                    count: tracks.length,
                    compactSpacing: true,
                    card: (i) => MediaCard(
                      track: tracks[i],
                      title: tracks[i].title,
                      subtitle: tracks[i].artist,
                      online: true,
                      onTap: () => watchVideo(context, tracks[i]),
                    ),
                  ),
              ],
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

/// Plays [track] (a YouTube video) with its picture and opens its [WatchPage].
/// Opens the video of a pasted or shared link ([videoId]) on its watch page, read from YouTube (its title, channel,
/// and whether it is live). [shell] where [context] has none above it (the shell itself).
Future<void> watchLink(BuildContext context, String videoId, {ShellScope? shell}) async {
  final c = PlayerScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(content: Text(tr.linkOpening)));
  try {
    final video = await c.youtube.client.videos.get(videoId);
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    final track = Track.youtube(
      videoId: videoId,
      title: video.title,
      artist: video.author,
      duration: video.isLive ? null : video.duration,
      artworkUrl: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
    );
    watchVideo(context, track, shell: shell);
  } catch (e) {
    debugPrint('Opening video $videoId failed: $e');
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(tr.linkFailed)));
  }
}

/// [open] false plays it where it is (the side panel), without opening the page.
void watchVideo(BuildContext context, Track track, {bool open = true, ShellScope? shell}) {
  final id = track.videoId;
  if (id == null) return;
  final c = PlayerScope.read(context);
  VideoMode.instance.watch(id);
  if (c.currentTrack?.videoId != id) _play(c, track).ignore();
  if (open) (shell ?? ShellScope.of(context)).open(WatchPage(track: track), location: Locations.watch(id));
}

/// A live stream (no length) is looked up first: the player then plays its HLS sound, not a file.
Future<void> _play(PlayerController c, Track track) async {
  if (track.duration == null) {
    try {
      await YoutubeStream.live(track.videoId!);
    } catch (e) {
      debugPrint('Live stream ${track.videoId}: $e');
    }
  }
  await playSearchHit(c, track, from: tr.youtubeVideoMode);
}

/// One video, laid out as YouTube's watch page: its picture while it plays, title, the About card (views, date,
/// description, Like / Dislike and comments, as for a song), and the videos beside it ("Up next"), which also follow
/// it in the queue.
class WatchPage extends StatefulWidget {
  const WatchPage({super.key, required this.track});

  final Track track;

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> {
  /// The page around the video: its channel, and whether it is live (with its chat).
  late final Future<WatchInfo?> _info = PlayerScope.read(context).ytMusic
      .watchInfo(widget.track.videoId!)
      .then<WatchInfo?>((i) => i)
      .catchError((Object e) {
        debugPrint('Watch page of ${widget.track.videoId}: $e');
        return null;
      });

  late final PlayerController _player = PlayerScope.read(context);
  late String? _playing = _player.currentTrack?.videoId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player
      ..removeListener(_autoplay)
      ..addListener(_autoplay);
  }

  @override
  void dispose() {
    _player.removeListener(_autoplay);
    super.dispose();
  }

  /// This video ended and the next one in the queue plays (autoplay): its page follows, as on YouTube.
  void _autoplay() {
    final track = _player.currentTrack;
    final id = track?.videoId;
    if (id == _playing) return;
    final was = _playing;
    _playing = id;
    if (was != widget.track.videoId || id == null || !VideoMode.instance.watchingNow) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    ShellScope.of(context).open(WatchPage(track: track!), location: Locations.watch(id));
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final c = PlayerScope.read(context);
    final pad = shell.compact ? 16.0 : 24.0;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final id = widget.track.videoId!;
    final thumbnail = Artwork(track: widget.track, radius: 0);
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: PlayerSelect(
              select: (c) => c.currentTrack?.videoId == id,
              // Only the playing video has a picture: another one waits behind its thumbnail.
              builder: (context, current, _) => current
                  ? TrackVisual(track: c.currentTrack, cover: thumbnail, expandButton: false)
                  : InkWell(
                      onTap: () => watchVideo(context, widget.track),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          thumbnail,
                          const Center(child: AppIcon(Icons.play_circle_rounded, size: 64)),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        // YouTube's controls on black under the picture: nothing can lie over a computer's native video surface.
        PlayerSelect(
          select: (c) => c.currentTrack?.videoId == id,
          builder: (context, current, _) => !current
              ? const SizedBox.shrink()
              : ColoredBox(
                  color: Colors.black,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: VideoControlsBar(
                      trailing: [
                        VideoQualityButton(color: Theme.of(context).colorScheme.onSecondaryContainer),
                        IconButton(
                          tooltip: tr.fullScreen,
                          onPressed: () => openVideoFullView(context),
                          icon: const AppIcon(Icons.fullscreen_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(widget.track.title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        // As on YouTube: the channel and Subscribe on the left, like / dislike and round buttons on the right (on a
        // line of their own when the page is narrow).
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              _Channel(track: widget.track, info: _info),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  VideoLikeButtons(track: widget.track),
                  // Material You's emphasis by colour: Subscribe filled, like / dislike tonal, share in the
                  // theme's third colour, speed and the menu outlined.
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: cs.tertiaryContainer,
                      foregroundColor: cs.onTertiaryContainer,
                    ),
                    tooltip: tr.share,
                    onPressed: () => shareTrack(context, widget.track),
                    icon: const AppIcon(Icons.share_rounded),
                  ),
                  IconButton.outlined(
                    tooltip: tr.tempoPitch,
                    onPressed: () => showTempoPitch(context),
                    icon: const AppIcon(Icons.speed_rounded),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    shape: CircleBorder(side: BorderSide(color: cs.outline)),
                    clipBehavior: Clip.antiAlias,
                    child: TrackMenuButton(
                      track: widget.track,
                      color: cs.onSurfaceVariant,
                      nowPlaying: c.currentTrack?.videoId == id,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AboutMusicCard(track: widget.track, watch: true),
      ],
    );
    // A live stream's chat comes first beside it, as on YouTube.
    final upNext = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder(
          future: _info,
          builder: (context, snap) => switch (snap.data) {
            (live: true, chat: final String chat, channelId: _, channel: _, subscribers: _, subscribed: _) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _LiveChat(start: chat),
            ),
            _ => const SizedBox.shrink(),
          },
        ),
        VideoUpNext(track: widget.track),
      ],
    );
    return LayoutBuilder(
      // Wide: Up next (and a live chat) beside the video, as on YouTube, each side scrolled on its own; narrow:
      // everything in one column.
      builder: (context, box) => box.maxWidth - 2 * pad >= 1000
          ? PageScaffold(
              slivers: [
                // Exactly the room left under the bar: the page itself never scrolls, its two sides do.
                SliverLayoutBuilder(
                  builder: (context, room) => SliverToBoxAdapter(
                    child: SizedBox(
                      height:
                          room.viewportMainAxisExtent -
                          room.precedingScrollExtent -
                          32 -
                          MediaQuery.paddingOf(context).bottom,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: SmoothWheel(
                              builder: (_, wheel) => SingleChildScrollView(
                                controller: wheel,
                                padding: EdgeInsets.fromLTRB(pad, 0, 12, 32),
                                child: main,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 360 + 12 + pad,
                            child: SmoothWheel(
                              builder: (_, wheel) => SingleChildScrollView(
                                controller: wheel,
                                padding: EdgeInsets.fromLTRB(12, 0, pad, 32),
                                child: upNext,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            )
          : PageScaffold(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [main, const SizedBox(height: 24), upNext],
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
    );
  }
}

/// "Up next": the videos YouTube puts beside [track]. While [track] plays they also follow it in the queue, as
/// YouTube's autoplay does.
class VideoUpNext extends StatefulWidget {
  const VideoUpNext({super.key, required this.track, this.open = true, this.thumbnailWidth = 160});

  final Track track;

  /// A tap opens the video's page; false (the side panel) only plays it.
  final bool open;
  final double thumbnailWidth;

  @override
  State<VideoUpNext> createState() => _VideoUpNextState();
}

class _VideoUpNextState extends State<VideoUpNext> {
  late Future<List<Track>> _related = _upNext();

  /// The videos whose Up next is already in the queue: showing it again doesn't add them twice.
  static final _queued = <String>{};

  @override
  void didUpdateWidget(VideoUpNext old) {
    super.didUpdateWidget(old);
    if (old.track.videoId != widget.track.videoId) _related = _upNext();
  }

  Future<List<Track>> _upNext() async {
    final c = PlayerScope.read(context);
    final id = widget.track.videoId!;
    try {
      final related = await c.ytMusic.relatedVideos(id);
      // As YouTube's autoplay: what comes after this video is the videos beside it, not songs. A live stream is
      // looked up first (the player plays its HLS sound); one that can't be is left out.
      if (c.currentTrack?.videoId == id && _queued.add(id)) {
        final next = related.take(10).toList();
        final live = await Future.wait([
          for (final t in next)
            if (t.duration == null) YoutubeStream.live(t.videoId!).then((s) => s != null, onError: (Object _) => false),
        ]);
        var i = 0;
        await c.playNext([
          for (final t in next)
            if (t.duration != null || live[i++]) t,
        ]);
      }
      return related;
    } catch (e) {
      debugPrint('Up next for $id: $e');
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FutureBuilder(
      future: _related,
      builder: (context, snap) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.upNext, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (snap.connectionState != ConnectionState.done)
            const SkeletonList(count: 4, rowSize: 56)
          else
            for (final t in snap.data ?? const <Track>[])
              _UpNextRow(track: t, open: widget.open, thumbnailWidth: widget.thumbnailWidth),
        ],
      ),
    );
  }
}

class _UpNextRow extends StatelessWidget {
  const _UpNextRow({required this.track, required this.open, required this.thumbnailWidth});

  final Track track;
  final bool open;
  final double thumbnailWidth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => watchVideo(context, track, open: open),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: thumbnailWidth,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Artwork(track: track, radius: 8),
                    if (MembersOnlyBadge.of(track) case final badge?) Positioned(left: 6, top: 6, child: badge),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    [track.artist, if (track.duration case final d?) formatDuration(d)].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The video's channel, its subscriber count and YouTube's Subscribe button (the account's own subscription).
/// The video's channel under its title, as YouTube's: its round mark, its name over the subscribers (both open its
/// [ChannelPage]), and Subscribe right beside them.
class _Channel extends StatelessWidget {
  const _Channel({required this.track, required this.info});

  final Track track;
  final Future<WatchInfo?> info;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FutureBuilder(
      future: info,
      builder: (context, snap) {
        final info = snap.data;
        final channelId = info?.channelId;
        final name = info?.channel ?? track.artist;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: channelId == null ? null : () => openChannel(context, channelId, name),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChannelAvatar(name: name, radius: 20),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (info?.subscribers case final n?)
                          Text(n, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            if (channelId != null) SubscribeButton(channelId: channelId, subscribed: info!.subscribed),
          ],
        );
      },
    );
  }
}

/// A channel's picture in a five-petal flower, or the first letter of its [name] until there is one.
class ChannelAvatar extends StatelessWidget {
  const ChannelAvatar({super.key, required this.name, this.url, required this.radius});

  final String name;
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Material You's five-petal flower rather than YouTube's circle.
    return ClipPath.shape(
      shape: const FlowerBorder(),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        foregroundImage: url == null ? null : NetworkImage(url!),
        child: Text(
          name.replaceFirst('@', '').characters.firstOrNull?.toUpperCase() ?? '?',
          style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Subscribe for [channelId], in the theme's colours.
class SubscribeButton extends StatefulWidget {
  const SubscribeButton({super.key, required this.channelId, required this.subscribed});

  final String channelId;

  /// YouTube's answer when the page was read.
  final bool subscribed;

  @override
  State<SubscribeButton> createState() => _SubscribeButtonState();
}

class _SubscribeButtonState extends State<SubscribeButton> {
  /// Set once tapped: YouTube's answer was from before.
  bool? _subscribed;

  Future<void> _toggle(bool now) async {
    final account = PlayerScope.read(context).ytMusic;
    final messenger = ScaffoldMessenger.of(context);
    if (!account.isSignedIn) {
      messenger.showSnackBar(SnackBar(content: Text(tr.signInToChangeYt)));
      return;
    }
    setState(() => _subscribed = !now);
    try {
      await account.setFollowing(widget.channelId, !now);
    } catch (e) {
      debugPrint('Subscribe to ${widget.channelId}: $e');
      if (mounted) setState(() => _subscribed = now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subscribed = _subscribed ?? widget.subscribed;
    // The theme's filled button until subscribed, then its tonal one with a bell, as Material You draws a toggle.
    return subscribed
        ? FilledButton.tonalIcon(
            onPressed: () => _toggle(true),
            icon: const AppIcon(Icons.notifications_rounded, size: 18),
            label: Text(tr.subscribed),
          )
        : FilledButton(onPressed: () => _toggle(false), child: Text(tr.subscribe));
  }
}

/// Opens the YouTube channel [channelId] ([name] shows until its page is read).
void openChannel(BuildContext context, String channelId, String name) => ShellScope.of(context).open(
  ChannelPage(channelId: channelId, name: name),
  location: Locations.channel(channelId),
);

/// A YouTube channel, laid out as its page on YouTube: the banner, its picture, name, subscribers and Subscribe,
/// then its videos, newest first, in a grid that reads more as it is scrolled to the end.
class ChannelPage extends StatefulWidget {
  const ChannelPage({super.key, required this.channelId, required this.name});

  final String channelId;
  final String name;

  @override
  State<ChannelPage> createState() => _ChannelPageState();
}

class _ChannelPageState extends State<ChannelPage> {
  yt.ChannelPage? _page;
  final _videos = <Track>[];
  String? _next;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    final account = PlayerScope.read(context).ytMusic;
    final token = _next;
    if (_page != null && token == null) return;
    setState(() => _loading = true);
    try {
      final page = await account.youtubeChannel(widget.channelId, continuation: token, channel: _page?.name);
      if (!mounted) return;
      setState(() {
        _page ??= page;
        _videos.addAll(page.videos.where((t) => _videos.every((v) => v.videoId != t.videoId)));
        _next = page.next;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Channel ${widget.channelId}: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _page == null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final pad = shell.compact ? 16.0 : 24.0;
    final text = Theme.of(context).textTheme;
    final page = _page;
    final name = page?.name ?? widget.name;
    return PageScaffold(
      title: name,
      slivers: [
        if (page?.banner case final banner?)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
            sliver: SliverToBoxAdapter(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: shell.compact ? 4 : 6.2,
                  child: Image.network(banner, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 20, pad, 8),
          sliver: SliverToBoxAdapter(
            // YouTube's channel header: the picture, the name large, "@handle · subscribers · videos" under it, and
            // Subscribe.
            child: Row(
              children: [
                ChannelAvatar(name: name, url: page?.avatar, radius: shell.compact ? 40 : 68),
                SizedBox(width: shell.compact ? 16 : 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: (shell.compact ? text.headlineSmall : text.headlineLarge)?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if ([?page?.handle, ?page?.subscribers, ?page?.videoCount] case final facts
                          when facts.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          facts.join('  ·  '),
                          maxLines: 2,
                          style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                      if (page != null) ...[
                        const SizedBox(height: 14),
                        SubscribeButton(channelId: widget.channelId, subscribed: page.subscribed),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Its videos under a heading underlined in the theme's colour, as YouTube's tab.
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 16),
          sliver: SliverToBoxAdapter(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.textSecondary.withValues(alpha: 0.25))),
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.primary, width: 3)),
                  ),
                  child: Text(tr.kindVideo, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        ),
        if (_failed)
          SearchNote(tr.linkFailed, pad: pad)
        else if (_videos.isEmpty && _loading)
          SearchSpinner(pad: pad)
        else if (_videos.isEmpty)
          SearchNote(tr.videoChannelEmpty, pad: pad)
        else
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverLayoutBuilder(
              builder: (context, box) {
                // Each card exactly as tall as its thumbnail, two lines of title and the views line: a fixed
                // ratio left a gap under short titles.
                const gap = 16.0;
                final columns = ((box.crossAxisExtent + gap) / (340 + gap)).ceil().clamp(1, 6);
                final width = (box.crossAxisExtent - gap * (columns - 1)) / columns;
                final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: gap,
                    mainAxisExtent: width * 9 / 16 + 12 + 70 * textScale,
                  ),
                  itemCount: _videos.length,
                  itemBuilder: (context, i) {
                    // Near the end: the next videos, as YouTube reads them on.
                    if (i >= _videos.length - columns * 2 && !_loading && _next != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) => _more());
                    }
                    return _ChannelVideo(track: _videos[i]);
                  },
                );
              },
            ),
          ),
        if (_loading && _videos.isNotEmpty) SearchSpinner(pad: pad),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

/// One of a channel's videos in its grid: the 16:9 thumbnail with its length, the title under it, and the views
/// and when ("20K views · 3 days ago").
class _ChannelVideo extends StatelessWidget {
  const _ChannelVideo({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => watchVideo(context, track),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Artwork(track: track, radius: 12),
                if (MembersOnlyBadge.of(track) case final badge?) Positioned(left: 6, top: 6, child: badge),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: track.duration == null
                        ? const LiveBadge(color: Colors.white)
                        : Text(
                            formatDuration(track.duration),
                            style: text.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            track.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.25),
          ),
          if (YoutubeVideoSearch.facts[track.videoId] case final facts?) ...[
            const SizedBox(height: 4),
            Text(
              facts,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// A live stream's chat as YouTube shows it beside the video: the newest messages at the foot, read every few seconds
/// (as often as YouTube asks) while the page is open.
class _LiveChat extends StatefulWidget {
  const _LiveChat({required this.start});

  /// The first token ([WatchInfo.chat]).
  final String start;

  @override
  State<_LiveChat> createState() => _LiveChatState();
}

class _LiveChatState extends State<_LiveChat> {
  /// How many messages stay: a busy chat would otherwise grow without end.
  static const _kept = 200;

  final _messages = <ChatMessage>[];
  late String? _next = widget.start;
  Timer? _timer;

  /// What writing here needs ([LiveChatPage.send]); null signed out, or where the account may not write.
  String? _send;
  final _draft = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final text = _draft.text.trim(), send = _send;
    if (text.isEmpty || send == null || _sending) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await PlayerScope.read(context).ytMusic.sendLiveChat(send, text);
      _draft.clear();
    } catch (e) {
      debugPrint('Live chat, send: $e');
      messenger.showSnackBar(SnackBar(content: Text(tr.liveChatSendFailed)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _poll() async {
    final token = _next;
    if (token == null) return;
    var wait = const Duration(seconds: 10);
    try {
      final r = await PlayerScope.read(context).ytMusic.liveChat(token);
      if (!mounted) return;
      final seen = {for (final m in _messages) m.id};
      setState(() {
        _messages.addAll(r.messages.where((m) => seen.add(m.id)));
        if (_messages.length > _kept) _messages.removeRange(0, _messages.length - _kept);
        _next = r.next;
        _send = r.send ?? _send;
      });
      wait = r.wait;
    } catch (e) {
      debugPrint('Live chat: $e');
    }
    if (mounted) _timer = Timer(wait, _poll);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      // Most of the window's height, as YouTube's chat beside the video: a fixed 420 showed only a few messages.
      height: (MediaQuery.sizeOf(context).height * 0.66).clamp(420.0, 760.0),
      decoration: BoxDecoration(color: AppColors.elevated, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(tr.liveChat, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          const Divider(height: 1),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Text(tr.liveChatEmpty, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                  )
                : SmoothWheel(
                    builder: (_, wheel) => ListView.builder(
                      controller: wheel, // Newest at the foot, and the list stays there as messages come.
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      itemCount: _messages.length,
                      itemBuilder: (context, i) => _ChatRow(_messages[_messages.length - 1 - i]),
                    ),
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: _send == null
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      PlayerScope.read(context).ytMusic.isSignedIn ? tr.liveChatClosed : tr.liveChatSignIn,
                      style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _draft,
                          enabled: !_sending,
                          maxLength: 200,
                          style: text.bodyMedium,
                          // One line on a soft fill, as YouTube's box: no outline to fight the chat above it.
                          decoration: InputDecoration(
                            hintText: tr.liveChatHint,
                            counterText: '',
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.textPrimary.withValues(alpha: 0.06),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _post(),
                        ),
                      ),
                      IconButton(
                        tooltip: tr.liveChatSend,
                        onPressed: _sending ? null : _post,
                        icon: const AppIcon(Icons.send_rounded),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// A live chat writer's own colour: a hue picked from their name (the same one each time), bright enough to read on
/// a dark page, deep enough on a light one.
Color chatNameColor(String author, Brightness brightness) {
  var hash = 0;
  for (final unit in author.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  // Twelve hues 30° apart, so two writers near each other rarely look alike.
  final hue = (hash % 12) * 30.0;
  return HSLColor.fromAHSL(1, hue, 0.7, brightness == Brightness.dark ? 0.72 : 0.38).toColor();
}

/// One chat message as YouTube lays it out: the writer's picture, their name in their own colour, the message beside
/// it; a Super Chat on its own tinted card with the amount.
class _ChatRow extends StatelessWidget {
  const _ChatRow(this.m);

  final ChatMessage m;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final initial = m.author.replaceFirst('@', '').characters.firstOrNull?.toUpperCase() ?? '?';
    final name = chatNameColor(m.author, Theme.of(context).brightness);
    final avatar = ClipPath.shape(
      shape: const FlowerBorder(),
      child: CircleAvatar(
        radius: 16,
        backgroundColor: name.withValues(alpha: 0.25),
        foregroundColor: name,
        foregroundImage: m.photo == null ? null : NetworkImage(m.photo!),
        child: Text(initial, style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
      ),
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        avatar,
        const SizedBox(width: 12),
        // Each writer's name in their own colour, so who says what reads at a glance.
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${m.author}  ',
                  style: text.bodyMedium?.copyWith(color: m.paid == null ? name : null, fontWeight: FontWeight.w700),
                ),
                TextSpan(text: m.text, style: text.bodyLarge?.copyWith(height: 1.4)),
              ],
            ),
          ),
        ),
      ],
    );
    final paid = m.paid;
    if (paid == null) return Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: row);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            paid,
            style: text.labelLarge?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          DefaultTextStyle.merge(
            style: TextStyle(color: cs.onPrimaryContainer),
            child: row,
          ),
        ],
      ),
    );
  }
}
