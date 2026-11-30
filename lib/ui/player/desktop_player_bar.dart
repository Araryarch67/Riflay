import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/audio_engine.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../cast_picker.dart';
import '../navigation.dart';
import '../pages/listen_together_page.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/audio_source_picker.dart';
import '../widgets/menus.dart';
import '../widgets/karaoke_sheet.dart';
import '../widgets/sleep_timer_button.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart' show LikeButton;
import 'full_screen_player.dart';
import 'mini_window.dart';
import 'player_common.dart';
import 'player_parts.dart';

/// Desktop controls, full width or presented as a dock over the current page.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key, required this.sidePanelOpen, required this.onToggleSidePanel});
  final bool sidePanelOpen;
  final VoidCallback? onToggleSidePanel;

  @visibleForTesting
  static int builds = 0;

  static final _hiddenGameTrack = Track(
    id: 'tebak-lagu-hidden',
    uri: Uri(),
    title: '???',
    artist: 'Tebak Lagu',
  );

  @override
  Widget build(BuildContext context) {
    final session = ListenTogether.of(PlayerScope.read(context));
    return ListenableBuilder(
      listenable: Listenable.merge([LayoutPrefs.instance, session]),
      builder: (context, _) => PlayerSelect<({Track? track, int library})>(
        select: (c) => (track: c.currentTrack, library: c.libraryRevision.value),
        builder: (context, now, _) {
          builds++;
          final style = LayoutPrefs.instance.desktopBar;
          final effectiveTrack = session.game.hidingTrack ? _hiddenGameTrack : now.track;
          return LayoutBuilder(
            builder: (context, box) {
              final availableWidth = box.maxWidth;
              final compact = style == DesktopBarStyle.compact;
              final minimal = style == DesktopBarStyle.minimal;
              if (style == DesktopBarStyle.dock) return _dock(context, effectiveTrack, availableWidth);
              final track = effectiveTrack;
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final barHeight = compact
                ? math.max(68.0, 36 * textScale + 30)
                : minimal
                ? math.max(64.0, 36 * textScale + 20)
                : math.max(80.0, 36 * textScale + 16);
            final info = _info(context, track, small: compact || minimal, withProgress: compact);
            final actions = _actions(context, track, width: availableWidth);
            // The progress line takes the player's shape (Stacked's pill, Kawaii's wave), as on the phone.
            const Widget transport = FittedBox(fit: BoxFit.scaleDown, child: TransportControls());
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
                      if (minimal && track != null)
                        const SizedBox(height: 16, child: SeekBar(inline: true, compact: true, desktopPlayer: true)),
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
                                  children: [
                                    transport,
                                    if (!minimal && track != null) const SeekBar(inline: true, desktopPlayer: true),
                                  ],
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
  Widget _dock(BuildContext context, Track? track, double width) {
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
                      child: Artwork(track: track, radius: 0, size: 40),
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
          SizedBox(
            height: 12,
            child: track == null ? null : const SeekBar(inline: true, compact: true, desktopPlayer: true),
          ),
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
                  const FittedBox(fit: BoxFit.scaleDown, child: TransportControls()),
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

  Widget _info(BuildContext context, Track? track, {required bool small, bool withProgress = false}) {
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
                Artwork(
                  track: track,
                  flower: true,
                  radius: 0,
                  size: withProgress
                      ? 44
                      : small
                      ? 36
                      : 56,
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
                        const SizedBox(height: 20, child: SeekBar(inline: true, compact: true, desktopPlayer: true)),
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
            listenable: Listenable.merge([fullScreenPlayer, expandedPlayerPanel, ?shell.history]),
            builder: (context, _) {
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
                      icon: Icon(Icons.lyrics_outlined, size: 20, color: on ? AppColors.accent : null),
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
              icon: Icon(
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
                      icon: Icon(Icons.queue_music_rounded, size: 20, color: on ? AppColors.accent : null),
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
                icon: Icon(Icons.picture_in_picture_alt_rounded, size: 20, color: on ? AppColors.accent : null),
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
      icon: const Icon(Icons.volume_up_rounded, size: 20),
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
    final hasTrack = track != null;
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
        PopupMenuItem<VoidCallback> item(IconData icon, String label, VoidCallback? onTap, {bool on = false}) =>
            PopupMenuItem(
              value: onTap,
              enabled: onTap != null,
              child: Row(
                children: [
                  Expanded(
                    child: MenuRow(
                      leading: Icon(icon, color: on ? AppColors.accent : null),
                      title: Text(label),
                    ),
                  ),
                  if (on) Icon(Icons.check_rounded, size: 18, color: AppColors.accent),
                ],
              ),
            );
        final downloadable = track != null && track!.isRemote && c.downloadedCopy(track!) == null;
        final downloading = downloadable && (c.youtube.jobFor(track!.videoId!)?.isActive ?? false);
        return PopupMenuButton<VoidCallback>(
          // Over the whole window, so a click anywhere closes it.
          useRootNavigator: true,
          tooltip: tr.moreOptions,
          icon: Icon(
            Icons.more_horiz_rounded,
            size: 22,
            color: expanded || full || sleeping || device != null || together != null ? AppColors.accent : null,
          ),
          onSelected: (open) => open(),
          itemBuilder: (_) => [
            item(
              Icons.content_copy_rounded,
              tr.copySongTitle,
              track == null ? null : () => copySongTitle(context, track!),
            ),
            if (track != null && track!.isRemote && Features.smartMerge && !c.casting)
              item(Icons.swap_horiz_rounded, tr.audioSource, () => showAudioSourcePicker(context, track!)),
            item(
              Icons.lyrics_outlined,
              tr.lyrics,
              hasTrack
                  ? (expanded ? () => toggleExpandedPanel(ExpandedPanel.lyrics) : ShellScope.of(context).toggleLyrics)
                  : null,
              on: expanded
                  ? expandedPlayerPanel.value == ExpandedPanel.lyrics
                  : ShellScope.of(context).history?.location == Locations.lyrics,
            ),
            const PopupMenuDivider(),
            item(
              sleeping ? Icons.bedtime_rounded : Icons.bedtime_outlined,
              sleeping ? tr.sleepTimerWith(SleepTimerLabel.of(c.sleep)) : tr.sleepTimer,
              () => showSleepTimer(context),
              on: sleeping,
            ),
            if (!kIsWeb)
              item(
                Icons.mic_rounded,
                karaokeStatus(c.karaoke) ?? tr.karaoke,
                () => showKaraoke(context),
                on: c.karaoke.enabled,
              ),
            if (Features.casting)
              item(
                device == null ? Icons.cast_rounded : Icons.cast_connected_rounded,
                device == null ? tr.playOnDevice : tr.playingOn(device.name),
                () => showCastPicker(context),
                on: device != null,
              ),
            if (Features.listenTogether)
              item(
                Icons.group_outlined,
                together ?? tr.listenTogether,
                () => openListenTogether(context),
                on: together != null,
              ),
            if (downloadable && Features.downloads)
              item(
                downloading ? Icons.downloading_rounded : Icons.download_rounded,
                downloading ? tr.downloading : tr.download,
                () => TrackMenuButton.download(context, c, [track!]),
              ),
            const PopupMenuDivider(),
            if (onToggleSidePanel case final toggle?)
              item(
                Icons.view_sidebar_outlined,
                sidePanelOpen ? tr.hideNowPlayingView : tr.nowPlayingView,
                toggle,
                on: sidePanelOpen,
              ),
            if (hasTrack || expanded)
              item(
                expanded ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded,
                expanded ? tr.closeExpandedPlayer : tr.expandedPlayer,
                () => showExpandedPlayer(!expanded),
                on: expanded,
              ),
            if (hasTrack || full)
              item(
                full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                full ? tr.exitFullScreen : tr.fullScreen,
                () => setFullScreenPlayer(!full),
                on: full,
              ),
            if (hasTrack && AudioEngine.supported) ...[
              const PopupMenuDivider(),
              for (final e in NowPlayingCover.menuItems())
                PopupMenuItem(onTap: () => NowPlayingCover.handle(context, e.value), child: e.child),
            ],
          ],
        );
      },
    );
  }
}
