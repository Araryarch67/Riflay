import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/audio_engine.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../../services/spoken_word.dart';
import '../../services/video_mode.dart';
import '../cast_picker.dart';
import '../navigation.dart';
import '../pages/equalizer_page.dart';
import '../pages/listen_together_page.dart';
import '../pages/video_page.dart' show watchVideo;
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/ab_loop_sheet.dart';
import '../widgets/audiobook_sheet.dart';
import '../widgets/controls.dart';
import '../widgets/audio_source_picker.dart';
import '../widgets/karaoke_sheet.dart';
import '../widgets/signal_path.dart';
import '../widgets/sleep_timer_button.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/tempo_pitch.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart' show LikeButton;
import 'full_screen_player.dart';
import 'mini_window.dart';
import 'player_common.dart';
import 'player_parts.dart';
import '../widgets/app_icon.dart';
import '../widgets/song_notes_sheet.dart';

/// Desktop controls, full width or presented as a dock over the current page.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key, required this.sidePanelOpen, required this.onToggleSidePanel});
  final bool sidePanelOpen;
  final VoidCallback? onToggleSidePanel;

  @visibleForTesting
  static int builds = 0;

  static final _hiddenGameTrack = Track(id: 'tebak-lagu-hidden', uri: Uri(), title: '???', artist: 'Tebak Lagu');

  @override
  Widget build(BuildContext context) {
    final session = ListenTogether.of(PlayerScope.read(context));
    return ListenableBuilder(
      listenable: Listenable.merge([LayoutPrefs.instance, session, VideoMode.youtube]),
      builder: (context, _) => PlayerSelect<({Track? track, int library})>(
        select: (c) => (track: c.currentTrack, library: c.libraryRevision.value),
        builder: (context, now, _) {
          builds++;
          final style = LayoutPrefs.instance.desktopBar;
          final effectiveTrack = session.game.hidingTrack ? _hiddenGameTrack : now.track;
          // A YouTube video playing in video mode: the bar turns to a video's (see [_isVideo]).
          final video = _isVideo(effectiveTrack);
          return LayoutBuilder(
            builder: (context, box) {
              final availableWidth = box.maxWidth;
              final compact = style == DesktopBarStyle.compact;
              final minimal = style == DesktopBarStyle.minimal;
              if (style == DesktopBarStyle.dock) return _dock(context, effectiveTrack, availableWidth, video: video);
              final track = effectiveTrack;
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final barHeight = compact
                  ? math.max(68.0, 36 * textScale + 30)
                  : minimal
                  ? math.max(64.0, 36 * textScale + 20)
                  : math.max(80.0, 36 * textScale + 16);
              final info = _info(context, track, small: compact || minimal, withProgress: compact, video: video);
              final actions = _actions(context, track, width: availableWidth);
              // The progress line takes the player's shape (Stacked's pill, Kawaii's wave), as on the phone.
              final Widget transport = FittedBox(
                fit: BoxFit.scaleDown,
                child: TransportControls(video: video),
              );
              final Widget content;
              if (compact) {
                content = SizedBox(
                  height: barHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        SizedBox(width: 244, child: transport),
                        const SizedBox(width: 16),
                        Expanded(child: info),
                        const SizedBox(width: 20),
                        SizedBox(width: availableWidth > 860 ? 244 : 160, child: actions),
                      ],
                    ),
                  ),
                );
              } else {
                content = SizedBox(
                  height: barHeight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 20, 0),
                    child: Column(
                      children: [
                        // Settings › Progress bar shape here too (a slim pill in the low row).
                        if (minimal && track != null) SizedBox(height: 16, child: _seek(video, compact: true)),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: info),
                              Expanded(
                                flex: 4,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 720),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [transport, if (!minimal && track != null) _seek(video)],
                                  ),
                                ),
                              ),
                              Expanded(flex: 3, child: actions),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return content;
            },
          );
        },
      ),
    );
  }

  /// Dock: the song on a card at the left with its like button, the transport in the middle, the other buttons
  /// grouped on a pill at the right, and the progress as a thin line along the top.
  /// A YouTube video in video mode: a 16:9 thumbnail, YouTube's flat progress line, no shuffle or repeat.
  static bool _isVideo(Track? track) => VideoMode.youtube.value && track?.videoId != null;

  /// The bar's progress line; a video's is the thin flat one, as YouTube's, whatever shape songs take.
  static Widget _seek(bool video, {bool compact = false}) =>
      SeekBar(inline: true, compact: compact, desktopPlayer: true, shape: video ? ProgressBarShape.thin : null);

  /// The track's picture: a song's cover square ([flower] as the bar draws it), a video's thumbnail 16:9.
  static Widget _picture(Track track, double size, {required bool video, bool flower = false}) => video
      ? SizedBox(
          width: size * 16 / 9,
          height: size,
          child: Artwork(track: track, radius: 6),
        )
      : Artwork(track: track, flower: flower, radius: 0, size: size);

  Widget _dock(BuildContext context, Track? track, double width, {bool video = false}) {
    final text = Theme.of(context).textTheme;
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final height = math.max(80.0, 36 * textScale + 44);
    final card = TrackSwitcher(
      trackId: track?.id,
      child: track == null
          ? const SizedBox.shrink()
          : Material(
              key: ValueKey(track.id),
              color: AppColors.tile,
              borderRadius: LayoutPrefs.corner(6),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: LayoutPrefs.corner(4),
                      child: _picture(track, 40, video: video),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LinkText(
                            track.title,
                            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                            onTap: switch (c.albumOf(track)) {
                              final album? => () => shell.openCollection(album),
                              null => null,
                            },
                          ),
                          const SizedBox(height: 2),
                          ArtistLinks(
                            track: track,
                            style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
    );
    return SizedBox(
      height: height,
      child: Column(
        children: [
          SizedBox(height: 12, child: track == null ? null : _seek(video, compact: true)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: card),
                        ),
                        if (track != null) ...[const SizedBox(width: 8), LikeButton(track: track, size: 22)],
                      ],
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TransportControls(video: video),
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: AppColors.tile, borderRadius: LayoutPrefs.corner(6)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _actions(context, track, width: width),
                        ),
                      ),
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

  Widget _info(
    BuildContext context,
    Track? track, {
    required bool small,
    bool withProgress = false,
    bool video = false,
  }) {
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    return TrackSwitcher(
      trackId: track?.id,
      child: track == null
          ? const SizedBox.shrink()
          : Row(
              key: ValueKey(track.id),
              children: [
                _picture(
                  track,
                  withProgress
                      ? 44
                      : small
                      ? 36
                      : 56,
                  video: video,
                  flower: true,
                ),
                SizedBox(
                  width: withProgress
                      ? 12
                      : small
                      ? 10
                      : 14,
                ),
                Flexible(
                  fit: withProgress ? FlexFit.tight : FlexFit.loose,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinkText(
                        track.title,
                        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        onTap: switch (c.albumOf(track)) {
                          final album? => () => shell.openCollection(album),
                          null => null,
                        },
                      ),
                      const SizedBox(height: 2),
                      ArtistLinks(
                        track: track,
                        style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                      ),
                      if (withProgress) ...[
                        const SizedBox(height: 2),
                        SizedBox(height: 20, child: _seek(video, compact: true)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// Bottom buttons: Classic is the plain icons; Chips boxes Lyrics and Queue and adds the sleep timer; Minimal is
  /// Lyrics and Queue as plain icons with the volume behind its button. Lyrics is on the bar in all of them.
  Widget _actions(BuildContext context, Track? track, {required double width}) {
    final shell = ShellScope.of(context);
    // Classic in every preset, like the rest of the bar.
    const row = PlayerBottomRow.classic;
    final slider = width > 860;
    Widget part(IconData icon, String tooltip, VoidCallback? onPressed, {bool lit = false}) => PartButton(
      icon: icon,
      tooltip: tooltip,
      look: row == PlayerBottomRow.minimal ? PartLook.plain : PartLook.outlined,
      lit: lit,
      size: row == PlayerBottomRow.minimal ? 40 : 36,
      iconSize: row == PlayerBottomRow.minimal ? 24 : 20,
      onPressed: onPressed,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Always on the bar, never folded into the menu: lyrics are one of the most used views.
          ListenableBuilder(
            listenable: Listenable.merge([fullScreenPlayer, expandedPlayerPanel, ?shell.history, VideoMode.youtube]),
            builder: (context, _) {
              // YouTube video mode: the video is what this button opens, as it opens the lyrics otherwise.
              if (VideoMode.youtube.value && !fullScreenPlayer.value && track?.videoId != null) {
                final watching = shell.history?.location == Locations.watch(track!.videoId!);
                final tooltip = watching ? tr.hideVideo : tr.video;
                void open() => watching ? shell.history?.back() : watchVideo(context, track);
                return row == PlayerBottomRow.classic
                    ? IconButton(
                        tooltip: tooltip,
                        isSelected: watching,
                        onPressed: open,
                        icon: AppIcon(
                          Icons.smart_display_outlined,
                          size: 20,
                          color: watching ? AppColors.accent : null,
                        ),
                      )
                    : part(Icons.smart_display_outlined, tooltip, open, lit: watching);
              }
              final on = fullScreenPlayer.value
                  ? expandedPlayerPanel.value == ExpandedPanel.lyrics
                  : shell.history?.location == Locations.lyrics;
              final VoidCallback? open = track == null && !on
                  ? null
                  : fullScreenPlayer.value
                  ? () => toggleExpandedPanel(ExpandedPanel.lyrics)
                  : shell.toggleLyrics;
              return row == PlayerBottomRow.classic
                  ? IconButton(
                      tooltip: on ? tr.hideLyrics : tr.lyrics,
                      isSelected: on,
                      onPressed: open,
                      icon: AppIcon(Icons.lyrics_outlined, size: 20, color: on ? AppColors.accent : null),
                    )
                  : part(Icons.lyrics_outlined, on ? tr.hideLyrics : tr.lyrics, open, lit: on);
            },
          ),
          // Always on the bar where there is room for it: shows and hides the Now playing view beside the pages
          // (it has no Close of its own).
          if (onToggleSidePanel case final toggle?)
            IconButton(
              tooltip: sidePanelOpen ? tr.hideNowPlayingView : tr.nowPlayingView,
              onPressed: toggle,
              icon: AppIcon(
                sidePanelOpen ? Icons.view_sidebar_rounded : Icons.view_sidebar_outlined,
                size: 20,
                color: sidePanelOpen ? AppColors.accent : null,
              ),
            ),
          ListenableBuilder(
            listenable: Listenable.merge([fullScreenPlayer, ?shell.history]),
            builder: (context, _) {
              final on = !fullScreenPlayer.value && shell.history?.location == Locations.queue;
              return row == PlayerBottomRow.classic
                  ? IconButton(
                      tooltip: tr.queue,
                      isSelected: on,
                      onPressed: shell.toggleQueue,
                      icon: AppIcon(Icons.queue_music_rounded, size: 20, color: on ? AppColors.accent : null),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: part(Icons.queue_music_rounded, tr.queue, shell.toggleQueue, lit: on),
                    );
            },
          ),
          if (row == PlayerBottomRow.chips) ...[
            const SizedBox(width: 6),
            ListenableBuilder(
              listenable: PlayerScope.read(context).sleep,
              builder: (context, _) {
                final sleep = PlayerScope.read(context).sleep;
                return part(
                  sleep.active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                  sleep.active ? tr.sleepTimerWith(SleepTimerLabel.of(sleep)) : tr.sleepTimer,
                  () => showSleepTimer(context),
                  lit: sleep.active,
                );
              },
            ),
          ],
          if (Features.miniPlayer)
            ValueListenableBuilder<bool>(
              valueListenable: miniPlayer,
              builder: (context, on, _) => IconButton(
                tooltip: tr.miniPlayer,
                isSelected: on,
                onPressed: () => setMiniPlayer(!on),
                icon: AppIcon(Icons.picture_in_picture_alt_rounded, size: 20, color: on ? AppColors.accent : null),
              ),
            ),
          if (slider) const VolumeSlider() else const _VolumeMenu(),
          _MoreMenu(track: track, sidePanelOpen: sidePanelOpen, onToggleSidePanel: onToggleSidePanel),
        ],
      ),
    );
  }
}

/// Volume remains available on narrow desktop windows without crowding the dock. Its popup opens upwards, above the
/// button (the bar sits at the bottom of the window), and closes when the window loses focus or is resized, so it can
/// never hang around stale or run past the window's edge.
class _VolumeMenu extends StatefulWidget {
  const _VolumeMenu();

  @override
  State<_VolumeMenu> createState() => _VolumeMenuState();
}

class _VolumeMenuState extends State<_VolumeMenu> with WidgetsBindingObserver {
  /// The popup's own height, so it can be placed exactly above the button.
  static const _height = 56.0;

  final _menu = MenuController();
  late final AppLifecycleListener _lifecycle;

  void _close() {
    if (_menu.isOpen) _menu.close();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycle = AppLifecycleListener(onInactive: _close, onHide: _close);
  }

  @override
  void didChangeMetrics() => _close();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: _menu,
    alignmentOffset: const Offset(0, -_height - 4),
    style: const MenuStyle(
      alignment: Alignment.topLeft,
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      visualDensity: VisualDensity.standard,
    ),
    builder: (context, menu, _) => IconButton(
      tooltip: tr.volume,
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      icon: const AppIcon(Icons.volume_up_rounded, size: 20),
    ),
    menuChildren: const [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          height: _height,
          child: Center(child: VolumeSlider()),
        ),
      ),
    ],
  );
}

/// Additional playback controls, views, devices and audio details in one place.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.track, required this.sidePanelOpen, required this.onToggleSidePanel});

  final Track? track;
  final bool sidePanelOpen;

  /// Null when the window is too narrow for the side panel.
  final VoidCallback? onToggleSidePanel;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final session = ListenTogether.of(c);
    return ListenableBuilder(
      listenable: Listenable.merge([
        fullScreenPlayer,
        expandedPlayerPanel,
        windowFullScreen,
        c.sleep,
        c.cast,
        session,
        c.youtube,
        ?ShellScope.of(context).history,
      ]),
      builder: (context, _) {
        final expanded = fullScreenPlayer.value, full = windowFullScreen.value;
        final sleeping = c.sleep.active, device = c.cast.target, together = listenStatusLabel(session);
        final active = expanded || full || sleeping || device != null || together != null || c.karaoke.enabled;
        return IconButton(
          tooltip: tr.moreOptions,
          icon: AppIcon(Icons.more_horiz_rounded, size: 22, color: active ? AppColors.accent : null),
          onPressed: () => _openPopover(context),
        );
      },
    );
  }

  void _openPopover(BuildContext host) {
    final box = host.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(host, rootOverlay: true).context.findRenderObject() as RenderBox?;
    final screen = overlay?.size ?? MediaQuery.sizeOf(host);
    // In the overlay's own coordinates: with [UiZoom] the window's and the overlay's differ.
    final anchor = box != null
        ? box.localToGlobal(Offset.zero, ancestor: overlay) & box.size
        : Rect.fromLTWH(screen.width - 48, screen.height - 64, 40, 40);
    final shell = ShellScope.of(host);
    final c = PlayerScope.read(host);

    const maxW = 480.0;
    final popW = math.min(maxW, screen.width - 32);
    final right = math.max(16.0, screen.width - anchor.right);
    final bottom = math.max(16.0, screen.height - anchor.top + 10);

    showGeneralDialog<void>(
      context: host,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(host).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogCtx, _, _) => Stack(
        children: [
          Positioned(
            right: right,
            bottom: bottom,
            width: popW,
            child: PlayerScope(
              controller: c,
              child: shell.wrap(
                DesktopMorePopover(
                  host: host,
                  track: track,
                  sidePanelOpen: sidePanelOpen,
                  onToggleSidePanel: onToggleSidePanel,
                  onClose: () => Navigator.of(dialogCtx).pop(),
                ),
              ),
            ),
          ),
        ],
      ),
      transitionBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.0).animate(curved),
            alignment: Alignment.bottomRight,
            child: child,
          ),
        );
      },
    );
  }
}

/// Floating Material 3 Expressive Control Center popover for the desktop player bar's ⋯ button:
/// 4 quick view toggles on top and two side-by-side segmented M3 columns (Listen & Sound) below,
/// so every desktop feature stays visible in one glance without scrolling or hidden submenus.
class DesktopMorePopover extends StatelessWidget {
  const DesktopMorePopover({
    super.key,
    required this.host,
    required this.track,
    required this.sidePanelOpen,
    required this.onToggleSidePanel,
    required this.onClose,
  });

  final BuildContext host;
  final Track? track;
  final bool sidePanelOpen;
  final VoidCallback? onToggleSidePanel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final session = ListenTogether.of(c);
    final shell = ShellScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hasTrack = track != null;

    VoidCallback run(VoidCallback act) => () {
      onClose();
      if (host.mounted) act();
    };

    Widget quickTile(IconData icon, String label, VoidCallback? onTap, {bool on = false}) {
      final enabled = onTap != null;
      final bg = on ? cs.primaryContainer : cs.surfaceContainerHigh;
      final fg = !enabled ? cs.onSurface.withValues(alpha: 0.35) : (on ? cs.onPrimaryContainer : cs.onSurface);
      return Expanded(
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(icon, size: 20, color: fg),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: text.labelSmall?.copyWith(
                      color: fg,
                      height: 1.15,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget sectionTitle(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      child: Text(
        title.toUpperCase(),
        style: text.labelSmall?.copyWith(
          letterSpacing: 1.0,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );

    Widget segRow(IconData icon, String label, VoidCallback? onTap, {String? subtitle, bool on = false}) {
      final enabled = onTap != null;
      final fg = !enabled ? cs.onSurface.withValues(alpha: 0.35) : (on ? cs.primary : cs.onSurface);
      final ic = !enabled ? cs.onSurfaceVariant.withValues(alpha: 0.35) : (on ? cs.primary : cs.onSurfaceVariant);
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              AppIcon(icon, size: 18, color: ic),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        fontSize: 12.5,
                        color: fg,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: on ? cs.primary.withValues(alpha: 0.85) : AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (on) AppIcon(Icons.check_rounded, size: 15, color: cs.primary),
            ],
          ),
        ),
      );
    }

    Widget segmentedGroup(List<Widget> rows) {
      if (rows.isEmpty) return const SizedBox.shrink();
      const outer = Radius.circular(16);
      const inner = Radius.circular(5);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 3),
            Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.vertical(
                top: i == 0 ? outer : inner,
                bottom: i == rows.length - 1 ? outer : inner,
              ),
              clipBehavior: Clip.antiAlias,
              child: rows[i],
            ),
          ],
        ],
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        fullScreenPlayer,
        expandedPlayerPanel,
        windowFullScreen,
        c.sleep,
        c.cast,
        c.karaoke,
        c.audio,
        c.abLoop,
        SpokenWord.instance,
        session,
        c.youtube,
        ?shell.history,
      ]),
      builder: (context, _) {
        final expanded = fullScreenPlayer.value, full = windowFullScreen.value;
        final sleeping = c.sleep.active, device = c.cast.target, together = listenStatusLabel(session);
        final lyricsOn = expanded
            ? expandedPlayerPanel.value == ExpandedPanel.lyrics
            : shell.history?.location == Locations.lyrics;
        final downloadable = hasTrack && track!.isRemote && c.downloadedCopy(track!) == null;
        final downloading = downloadable && (c.youtube.jobFor(track!.videoId!)?.isActive ?? false);

        final listenRows = <Widget>[
          segRow(
            Icons.content_copy_rounded,
            tr.copySongTitle,
            hasTrack ? run(() => copySongTitle(host, track!)) : null,
          ),
          if (hasTrack && track!.isRemote && Features.smartMerge && !c.casting)
            segRow(Icons.swap_horiz_rounded, tr.audioSource, run(() => showAudioSourcePicker(host, track!))),
          if (downloadable && Features.downloads)
            segRow(
              downloading ? Icons.downloading_rounded : Icons.download_rounded,
              downloading ? tr.downloading : tr.download,
              run(() => TrackMenuButton.download(host, c, [track!])),
              on: downloading,
            ),
          segRow(
            sleeping ? Icons.bedtime_rounded : Icons.bedtime_outlined,
            tr.sleepTimer,
            run(() => showSleepTimer(host)),
            on: sleeping,
            subtitle: sleeping ? SleepTimerLabel.of(c.sleep) : null,
          ),
          if (!kIsWeb)
            segRow(
              Icons.mic_rounded,
              tr.karaoke,
              run(() => showKaraoke(host)),
              on: c.karaoke.enabled,
              subtitle: karaokeStatus(c.karaoke),
            ),
          if (Features.casting)
            segRow(
              device == null ? Icons.cast_rounded : Icons.cast_connected_rounded,
              tr.playOnDevice,
              run(() => showCastPicker(host)),
              on: device != null,
              subtitle: device?.name,
            ),
          if (Features.listenTogether)
            segRow(
              Icons.group_outlined,
              tr.listenTogether,
              run(() => openListenTogether(host)),
              on: together != null,
              subtitle: together,
            ),
        ];

        final tempoChanged = c.audio.effectiveTempo != 1 || c.audio.effectivePitch != 0;
        final soundRows = <Widget>[
          if (AudioEngine.supported) ...[
            segRow(Icons.equalizer_rounded, tr.equalizer, run(() => shell.open(const EqualizerPage()))),
            segRow(
              Icons.speed_rounded,
              tr.tempoPitch,
              hasTrack ? run(() => showTempoPitch(host)) : null,
              on: tempoChanged,
              subtitle: tempoChanged ? tempoPitchLabel(c.audio) : null,
            ),
            segRow(
              Icons.repeat_rounded,
              tr.abLoopTitle,
              hasTrack ? run(() => showAbLoopSheet(host)) : null,
              on: c.abLoop.active || c.abLoop.hasA,
              subtitle: abLoopLabel(c.abLoop),
            ),
            segRow(Icons.sticky_note_2_outlined, tr.songNotes, hasTrack ? run(() => showSongNotes(host)) : null),
            segRow(Icons.graphic_eq_rounded, tr.signalPath, hasTrack ? run(() => showSignalPath(host)) : null),
            segRow(Icons.query_stats_rounded, tr.detailStats, hasTrack ? run(() => showDetailStats(host)) : null),
            segRow(
              Icons.menu_book_rounded,
              tr.audiobook,
              hasTrack ? run(() => showAudiobook(host)) : null,
              on: hasTrack && SpokenWord.instance.isBook(track!.id),
            ),
          ],
        ];

        final menuFill = AppColors.glass
            ? AppColors.glassPopup
            : Color.lerp(AppColors.menu, cs.surfaceContainerHigh, 0.35)!;

        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Material(
              color: menuFill,
              elevation: 14,
              shadowColor: Colors.black.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.28)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Quick View toggles (top row)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          quickTile(
                            Icons.lyrics_outlined,
                            tr.lyrics,
                            hasTrack
                                ? run(expanded ? () => toggleExpandedPanel(ExpandedPanel.lyrics) : shell.toggleLyrics)
                                : null,
                            on: lyricsOn,
                          ),
                          if (onToggleSidePanel != null) ...[
                            const SizedBox(width: 8),
                            quickTile(
                              Icons.view_sidebar_outlined,
                              tr.nowPlayingView,
                              run(onToggleSidePanel!),
                              on: sidePanelOpen,
                            ),
                          ],
                          const SizedBox(width: 8),
                          quickTile(
                            expanded ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded,
                            tr.expandedPlayer,
                            (hasTrack || expanded) ? run(() => showExpandedPlayer(!expanded)) : null,
                            on: expanded,
                          ),
                          const SizedBox(width: 8),
                          quickTile(
                            full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                            tr.fullScreen,
                            (hasTrack || full) ? run(() => setFullScreenPlayer(!full)) : null,
                            on: full,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Two side-by-side M3 Expressive segmented columns
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [sectionTitle(tr.sectionListen), segmentedGroup(listenRows)],
                          ),
                        ),
                        if (soundRows.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [sectionTitle(tr.sectionSound), segmentedGroup(soundRows)],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
