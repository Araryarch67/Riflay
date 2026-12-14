import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../ytmusic_edit.dart' show LikeButton;
import '../widgets/controls.dart';
import '../widgets/faded_cover.dart';
import '../widgets/about_artist.dart';
import '../widgets/about_music_card.dart';
import '../widgets/audio_visualizer.dart';
import '../widgets/signal_path.dart';
import '../widgets/native_video_surface.dart';
import '../widgets/smooth_scroll.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/track_row.dart';
import '../widgets/video_mode.dart';
import 'player_common.dart';
import '../pages/video_page.dart' show VideoUpNext;
import 'video_full_view.dart';
import '../widgets/app_icon.dart';

/// Right-hand panel on large screens: big cover, title, and what's next.
class NowPlayingSidePanel extends StatelessWidget {
  const NowPlayingSidePanel({super.key, required this.onClose});

  final VoidCallback onClose;

  /// How often the panel's list was built since start (tests).
  @visibleForTesting
  static int builds = 0;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final session = ListenTogether.of(c);
    // The song, where it plays from, what is next and the library: a play / pause
    // or a buffering change leaves this whole list alone.
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (session.game.hidingTrack) {
          final cs = Theme.of(context).colorScheme;
          return ColoredBox(
            color: LayoutPrefs.instance.coverGlass ? Colors.transparent : AppColors.panel,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card.filled(
                  margin: EdgeInsets.zero,
                  color: cs.surfaceContainerLow,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: cs.primaryContainer,
                          foregroundColor: cs.onPrimaryContainer,
                          child: const AppIcon(Icons.quiz_rounded, size: 36),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Tebak Lagu',
                          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Cover & judul disembunyikan sampai ronde dibuka.',
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        return PlayerSelect<({Track? track, String? from, Track? next, int library})>(
          select: (c) =>
              (track: c.currentTrack, from: c.playingFrom, next: c.nextTrack, library: c.libraryRevision.value),
          builder: (context, now, _) => _panel(context, c, shell, text, now.track, now.from, now.next),
        );
      },
    );
  }

  Widget _panel(
    BuildContext context,
    PlayerController c,
    ShellScope shell,
    TextTheme text,
    Track? track,
    String? from,
    Track? next,
  ) {
    NowPlayingSidePanel.builds++;
    return ColoredBox(
      // On glass the panel around it is the surface.
      color: LayoutPrefs.instance.coverGlass ? Colors.transparent : AppColors.panel,
      child: track == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  tr.sidePanelEmpty,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                ),
              ),
            )
          : ListenableBuilder(
              listenable: Listenable.merge([LayoutPrefs.instance, VideoMode.instance]),
              builder: (context, _) {
                // The cover as the panel's top (Cover: Background), or the music video there when Video is picked:
                // the song on its foot, then About the artist and what is next. Otherwise the classic card.
                // Crescent is a full-bleed cover in Now Playing too: here it takes the same edge-to-edge top.
                final hero =
                    LayoutPrefs.instance.playerCover == PlayerCover.background ||
                    LayoutPrefs.instance.playerCover == PlayerCover.arcWave ||
                    (LayoutPrefs.instance.playerCover != PlayerCover.logo &&
                        VideoMode.instance.showsAsBackground(track));
                return hero
                    ? _HeroPanel(track: track, from: from, next: next, onClose: onClose)
                    : SmoothScroll(
                        builder: (context, scroll) => ListView(
                          controller: scroll,
                          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
                          children: [
                            _PanelCover(track: track),
                            // A linear style (Bars, Wave, Line...) has no ring to draw around the cover: its strip.
                            const AudioVisualizer(linearOnly: true, height: 56),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    track.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                                TrackMenuButton(track: track, nowPlaying: true),
                              ],
                            ),
                            const SizedBox(height: 4),
                            // A click away from the artist's page (and the album's, for a file here).
                            ArtistLinks(
                              track: track,
                              style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
                            ),
                            if (track.album != null) ...[
                              const SizedBox(height: 2),
                              LinkText(
                                track.album!,
                                style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
                                onTap: switch (c.albumOf(track)) {
                                  final album? => () => shell.openCollection(album),
                                  null => null,
                                },
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (LayoutPrefs.instance.showQualityBadge) const QualityBadge(),
                            const SizedBox(height: 16),
                            if (track.videoId != null && track.soundcloudId == null) ...[
                              AboutMusicCard(track: track),
                              const SizedBox(height: 16),
                            ],
                            // In every look, as in the cover-as-page one.
                            // A SoundCloud uploader isn't a YouTube Music artist: no card that would name someone else.
                            if (track.artists.isNotEmpty && track.soundcloudId == null) ...[
                              AboutArtist(
                                name: track.artists.first,
                                channelId: track.isRemote ? track.artistId : null,
                                onOpen: openArtist(context, c, track),
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (next != null)
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.elevated,
                                  borderRadius: LayoutPrefs.corner(8),
                                ),
                                padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            tr.nextInQueue,
                                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: shell.openQueue,
                                          style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                                          child: Text(tr.openQueue),
                                        ),
                                      ],
                                    ),
                                    TrackRow(
                                      track: next,
                                      onTap: () => c.playQueueItem(next),
                                      marquee: true,
                                      slim: true,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
              },
            ),
    );
  }
}

/// Keeps the Song / Video control over the subject it changes, within the scrollable artwork.
class _CoverSwitch extends StatefulWidget {
  const _CoverSwitch({required this.track, required this.child});

  final Track track;
  final Widget child;

  @override
  State<_CoverSwitch> createState() => _CoverSwitchState();
}

class _CoverSwitchState extends State<_CoverSwitch> {
  bool _hovered = false;
  bool _focused = false;
  Timer? _touch;

  void _revealOnTouch() {
    setState(() {
      _touch?.cancel();
      _touch = Timer(const Duration(seconds: 4), () => setState(() => _touch = null));
    });
  }

  @override
  void dispose() {
    _touch?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!LayoutPrefs.instance.showVideoSwitch) return widget.child;
    final visible = _hovered || _focused || _touch != null;
    final mode = VideoMode.instance;
    // The optional Linux GTK surface is above Flutter. Give the switch its own strip
    // while that surface is in use, so it keeps receiving pointer events.
    final useStrip =
        VideoMode.native &&
        !NativeVideoWindow.behind &&
        !LayoutPrefs.lightweight &&
        mode.on &&
        mode.videoOf(widget.track) != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if (event.kind == PointerDeviceKind.touch || event.kind == PointerDeviceKind.stylus) {
            _revealOnTouch();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.only(top: useStrip ? 56 : 0),
              child: widget.child,
            ),
            Positioned(
              top: 4,
              left: 4,
              right: 4,
              child: Focus(
                canRequestFocus: false,
                onFocusChange: (focused) => setState(() => _focused = focused),
                child: IgnorePointer(
                  ignoring: !visible,
                  child: ExcludeSemantics(
                    excluding: !visible,
                    child: AnimatedOpacity(
                      duration: LayoutPrefs.dur(const Duration(milliseconds: 160)),
                      opacity: visible ? 1 : 0,
                      child: Center(
                        child: VideoModeSwitch(track: widget.track, onDark: !useStrip),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The big cover: the flower or the rounded square in the list's margins, or with Cover set to Background, edge to
/// edge with no frame, fading into the panel below.
class _PanelCover extends StatelessWidget {
  const _PanelCover({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LayoutPrefs.instance,
    builder: (context, _) {
      final bleed = LayoutPrefs.instance.playerCover == PlayerCover.background;
      final cover = NowPlayingCover(
        child: bleed
            ? FadedCover(track: track, fade: AppColors.panel, blurStart: 0.5)
            : TrackVisual(
                track: track,
                cover: AudioVisualizer(
                  radialOnly: true,
                  child: TrackSwitcher(
                    trackId: track.id,
                    slide: false,
                    child: Artwork(
                      key: ValueKey(track.id),
                      track: LayoutPrefs.instance.playerCover == PlayerCover.logo ? null : track,
                      radius: 8,
                      keepsGrain: AudioVisualizer.coverKeepsGrain,
                    ),
                  ),
                ),
              ),
      );
      if (!bleed) {
        return AspectRatio(
          aspectRatio: 1,
          child: _CoverSwitch(track: track, child: cover),
        );
      }
      // Out past the list's 16 px margins on both sides.
      return LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth + 32;
          return SizedBox(
            height: side,
            child: OverflowBox(
              minWidth: side,
              maxWidth: side,
              minHeight: side,
              maxHeight: side,
              child: _CoverSwitch(track: track, child: cover),
            ),
          );
        },
      );
    },
  );
}

/// The side panel with the cover (or the music video) across its top, like the music apps' "Now playing" view: the
/// title and artist on its foot with the heart and the song's menu; then what is next and About the artist. The
/// player bar's Now playing view button shows and hides it, so it has no Close of its own.
class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.track, required this.from, required this.next, required this.onClose});

  final Track track;
  final String? from;
  final Track? next;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final next = this.next;
    // YouTube video mode puts the video first, as YouTube does: a wide picture, the title under it, no music extras.
    final videoFirst = VideoMode.youtube.value && track.videoId != null;
    final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              ArtistLinks(
                track: track,
                style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        // The music video full screen: the native video's window lies over anything drawn on the picture above.
        ListenableBuilder(
          listenable: VideoMode.instance,
          builder: (context, _) => VideoMode.instance.on && VideoMode.instance.videoOf(track) != null
              ? IconButton(
                  tooltip: tr.watchVideo,
                  color: AppColors.textPrimary,
                  onPressed: () => openVideoFullView(context),
                  icon: const AppIcon(Icons.fullscreen_rounded),
                )
              : const SizedBox.shrink(),
        ),
        // A video's Like is the About card's, as on YouTube.
        if (!videoFirst) LikeButton(track: track, size: 24),
        TrackMenuButton(track: track, nowPlaying: true),
      ],
    );
    return SmoothScroll(
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          // The native video layout keeps the title under the picture.
          if (VideoMode.native && !videoFirst) ...[
            AspectRatio(
              aspectRatio: 1,
              child: _CoverSwitch(
                track: track,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FadedCover(track: track, fade: AppColors.panel, blurStart: 0.7),
                    // Not in Lightweight, as the video behind the panel never was there.
                    if (!LayoutPrefs.lightweight)
                      TrackVisual(track: track, cover: const SizedBox.expand(), fill: true, fade: AppColors.panel),
                  ],
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 0), child: titleRow),
          ] else
            AspectRatio(
              aspectRatio: videoFirst ? 16 / 9 : 0.82,
              // Nothing drawn past the box: its height falls between pixels, and the video, snapped to whole
              // ones, showed a line of itself under the panel's colour while the list scrolled.
              child: _CoverSwitch(
                track: track,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // The cover, sharp up top and soft into the panel; the video over it once it plays.
                      FadedCover(track: track, fade: AppColors.panel, blurStart: 0.7),
                      // Stops short of the foot, where the gradient is solid: the box's height falls between pixels, and the
                      // video, snapped to whole ones, filled the last one that the gradient's edge only partly covered (a line of
                      // the video under the title, moving as the panel scrolled).
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: VideoBackground(track: track, shareForeground: true),
                      ),
                      // Readable words over any picture: darker at the foot, where the title sits.
                      if (!videoFirst)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.45),
                                  Colors.transparent,
                                  Colors.transparent,
                                  AppColors.panel.withValues(alpha: 0.85),
                                  AppColors.panel,
                                  AppColors.panel,
                                ],
                                // Solid before the foot, not only on its last pixel: the video's bottom edge lies
                                // there, and through a gradient still a few percent clear it showed as a line.
                                stops: const [0, 0.22, 0.5, 0.82, 0.94, 1],
                              ),
                            ),
                          ),
                        ),
                      if (!videoFirst) Positioned(left: 16, right: 8, bottom: 12, child: titleRow),
                    ],
                  ),
                ),
              ),
            ),
          if (videoFirst) Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 0), child: titleRow),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!videoFirst) ...[
                  // Cover: Background has no frame to ring: the visualizer is this strip.
                  const AudioVisualizer(linearOnly: true, height: 56),
                  if (LayoutPrefs.instance.showQualityBadge) ...[const QualityBadge(), const SizedBox(height: 16)],
                ] else
                  const SizedBox(height: 8),
                // A video: the About card first, then the videos beside it, as YouTube's watch page.
                if (videoFirst) ...[
                  AboutMusicCard(track: track),
                  const SizedBox(height: 16),
                  VideoUpNext(track: track, open: false, thumbnailWidth: 140),
                ] else ...[
                  // What is next stays on the panel, before anything else below the picture.
                  Container(
                    decoration: BoxDecoration(color: AppColors.elevated, borderRadius: LayoutPrefs.corner(8)),
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tr.nextInQueue,
                                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton(
                              onPressed: shell.openQueue,
                              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                              child: Text(tr.openQueue),
                            ),
                          ],
                        ),
                        if (next != null)
                          TrackRow(track: next, onTap: () => c.playQueueItem(next), marquee: true, slim: true)
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            child: Text(
                              tr.nothingAfterThisSong,
                              style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (track.videoId != null && track.soundcloudId == null) ...[
                    AboutMusicCard(track: track),
                    const SizedBox(height: 16),
                  ],
                ],
                // A SoundCloud uploader isn't a YouTube Music artist: no card that would name someone else.
                if (!videoFirst && track.artists.isNotEmpty && track.soundcloudId == null) ...[
                  AboutArtist(
                    name: track.artists.first,
                    channelId: track.isRemote ? track.artistId : null,
                    onOpen: openArtist(context, c, track),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
