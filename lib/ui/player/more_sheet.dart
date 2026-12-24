import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../widgets/ab_loop_sheet.dart';
import '../widgets/tempo_pitch.dart';
import '../widgets/audio_source_picker.dart';
import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/audio_engine.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../../services/youtube_importer.dart';
import '../cast_picker.dart';
import '../pages/car_mode_page.dart';
import '../pages/equalizer_page.dart';
import '../pages/floating_lyrics_page.dart';
import '../pages/wrap_page.dart' show showLyricCard;
import '../../services/lyrics.dart';
import '../pages/listen_together_page.dart';
import '../pages/settings_index.dart' show SettingsPlace;
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/about_music_card.dart';
import '../widgets/controls.dart';
import '../widgets/signal_path.dart';
import '../widgets/audiobook_sheet.dart';
import '../widgets/karaoke_sheet.dart';
import '../../services/spoken_word.dart';
import '../widgets/sleep_timer_button.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/track_row.dart';
import '../widgets/video_mode.dart';
import '../ytmusic_edit.dart';
import 'player_parts.dart' show shareTrack;
import '../widgets/frosted.dart';
import '../widgets/app_icon.dart';
import '../../services/song_notes.dart';
import '../widgets/song_notes_sheet.dart';
import '../widgets/smooth_scroll.dart';

/// The player's "More" sheet: everything the phone's player keeps off its
/// face, in labelled groups. Used by the full-screen player's ⋯ and by a
/// long-press on the mini player.
///
/// With [openPlayer] (the mini player's long-press) the sheet also lists Queue, Lyrics and
/// Close player, and Detail stats opens the full player they show on.
///
/// [context] is the player's own: the actions run against it after the sheet
/// has closed, so they find the shell around the player.
Future<void> showPlayerMore(BuildContext context, {bool closePlayer = false, VoidCallback? openPlayer}) {
  final c = PlayerScope.read(context);
  final track = c.currentTrack;
  if (track == null) return Future.value();
  VideoMode.instance.follow(c);
  final shell = ShellScope.of(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    builder: (sheet) =>
        shell.wrap(PlayerMoreSheet(player: context, track: track, closePlayer: closePlayer, openPlayer: openPlayer)),
  );
}

class PlayerMoreSheet extends StatelessWidget {
  const PlayerMoreSheet({
    super.key,
    required this.player,
    required this.track,
    this.closePlayer = false,
    this.openPlayer,
  });

  /// The context of the player the sheet belongs to.
  final BuildContext player;
  final Track track;

  /// The full-screen player closes first for what opens a page of its own.
  final bool closePlayer;

  /// Set by the mini player.
  final VoidCallback? openPlayer;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final shell = ShellScope.of(context);

    /// Closes the sheet, then does [act] against the player's context.
    VoidCallback then(void Function(BuildContext) act) => () {
      Navigator.of(context).pop();
      if (player.mounted) act(player);
    };

    /// Same, for what opens a page: from the full-screen player it steps aside first.
    VoidCallback page(VoidCallback open) => then((_) {
      if (closePlayer) Navigator.of(player).maybePop();
      open();
    });

    final cs = Theme.of(context).colorScheme;

    Widget sectionLabel(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Text(
        title.toUpperCase(),
        style: text.labelSmall?.copyWith(
          letterSpacing: 1.1,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );

    /// Material 3 rounded square tile for the 3-column quick-action grids.
    Widget gridTile(IconData icon, String label, VoidCallback onTap, {String? subtitle, bool on = false}) {
      final bg = on ? cs.primaryContainer : cs.surfaceContainerHigh;
      final fg = on ? cs.onPrimaryContainer : cs.onSurface;
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(icon, size: 22, color: fg),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: text.labelMedium?.copyWith(
                    color: fg,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    height: 1.15,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: text.labelSmall?.copyWith(fontSize: 10, color: fg.withValues(alpha: 0.72)),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    /// Arranges [items] into neat 3-column M3 rows so all features stay visible without long scrolling.
    Widget tileGrid(List<Widget> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      const cols = 3;
      final rows = <Widget>[];
      for (var i = 0; i < items.length; i += cols) {
        final slice = items.sublist(i, (i + cols).clamp(0, items.length));
        rows.add(
          Padding(
            padding: EdgeInsets.only(bottom: i + cols < items.length ? 8 : 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) const SizedBox(width: 8),
                    Expanded(child: j < slice.length ? slice[j] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      );
    }

    /// Material 3 Expressive segmented list: each row is its own separate surface separated by a small gap,
    /// with large outer corners (20) on the first/last item and subtle inner corners (6) between items.
    Widget groupedCard(List<Widget> rows) {
      if (rows.isEmpty) return const SizedBox.shrink();
      const outer = Radius.circular(20);
      const inner = Radius.circular(6);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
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
        ),
      );
    }

    /// A single row inside [groupedCard], with title + optional subtitle on the left and icon on the right.
    Widget cardRow(IconData icon, String label, VoidCallback onTap, {String? subtitle, bool on = false}) {
      final accent = on ? cs.primary : cs.onSurface;
      final iconColor = on ? cs.primary : cs.onSurfaceVariant;
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: accent,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: on ? cs.primary.withValues(alpha: 0.85) : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppIcon(icon, size: 21, color: iconColor),
            ],
          ),
        ),
      );
    }

    /// Rounded M3 standalone pill row (e.g. Download / Download with MV).
    Widget pillRow(IconData icon, String label, VoidCallback onTap, {String? subtitle, bool on = false}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: on ? cs.primaryContainer : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(
                          color: on ? cs.onPrimaryContainer : cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null && subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: on ? cs.onPrimaryContainer.withValues(alpha: 0.78) : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AppIcon(icon, size: 21, color: on ? cs.onPrimaryContainer : cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );

    final sleep = c.sleep;
    final video = VideoMode.instance;

    // Primary quick actions shown as a compact 3-column M3 tile grid at the top (max 6 tiles = 2×3).
    final quickTiles = <Widget>[
      if (track.videoId != null && track.soundcloudId == null)
        gridTile(Icons.info_outline_rounded, 'About music', then((host) => showAboutMusicSheet(host, track))),
      gridTile(Icons.playlist_add_rounded, tr.addToPlaylist, then((host) => addToPlaylist(host, [track]))),
      gridTile(Icons.share_outlined, tr.share, then((host) => shareTrack(host, track))),
      if (AudioEngine.supported)
        gridTile(Icons.equalizer_rounded, tr.equalizer, page(() => shell.open(const EqualizerPage()))),
      ListenableBuilder(
        listenable: sleep,
        builder: (context, _) => gridTile(
          sleep.active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
          tr.sleepTimer,
          then(showSleepTimer),
          on: sleep.active,
          subtitle: sleep.active ? SleepTimerLabel.of(sleep) : null,
        ),
      ),
      if (!kIsWeb)
        ListenableBuilder(
          listenable: c.karaoke,
          builder: (context, _) => gridTile(
            Icons.mic_rounded,
            tr.karaoke,
            then(showKaraoke),
            on: c.karaoke.enabled,
            subtitle: karaokeStatus(c.karaoke),
          ),
        ),
    ].take(6).toList();

    // Secondary Sound & Audio actions in a grouped M3 list card.
    final soundRows = <Widget>[
      if (track.isRemote && Features.smartMerge && !c.casting)
        cardRow(Icons.swap_horiz_rounded, tr.audioSource, then((host) => showAudioSourcePicker(host, track))),
      if (AudioEngine.supported) ...[
        ListenableBuilder(
          listenable: c.audio,
          builder: (context, _) {
            final a = c.audio;
            final changed = a.effectiveTempo != 1 || a.effectivePitch != 0;
            return cardRow(
              Icons.speed_rounded,
              tr.tempoPitch,
              then(showTempoPitch),
              on: changed,
              subtitle: changed ? tempoPitchLabel(a) : null,
            );
          },
        ),
        ListenableBuilder(
          listenable: c.abLoop,
          builder: (context, _) => cardRow(
            Icons.repeat_rounded,
            tr.abLoopTitle,
            then(showAbLoopSheet),
            on: c.abLoop.active || c.abLoop.hasA,
            subtitle: abLoopLabel(c.abLoop),
          ),
        ),
        cardRow(Icons.graphic_eq_rounded, tr.signalPath, then(showSignalPath)),
        cardRow(Icons.query_stats_rounded, tr.detailStats, then(showDetailStats)),
        ListenableBuilder(
          listenable: SpokenWord.instance,
          builder: (_, _) => cardRow(
            Icons.menu_book_rounded,
            tr.audiobook,
            then(showAudiobook),
            on: SpokenWord.instance.isBook(track.id),
          ),
        ),
      ],
      ListenableBuilder(
        listenable: SongNotes.instance,
        builder: (_, _) => cardRow(
          Icons.sticky_note_2_outlined,
          tr.songNotes,
          then(showSongNotes),
          on: SongNotes.instance.has(track.id),
        ),
      ),
    ];

    // Listening modes & device actions in a grouped M3 list card.
    final listenRows = <Widget>[
      cardRow(Icons.alarm_rounded, tr.musicAlarmTitle, page(() => SettingsPlace.musicAlarm.open(shell))),
      if (Features.casting)
        ListenableBuilder(
          listenable: c.cast,
          builder: (context, _) {
            final target = c.cast.target;
            return cardRow(
              target == null ? Icons.cast_rounded : Icons.cast_connected_rounded,
              tr.playOnDevice,
              then(showCastPicker),
              on: target != null,
              subtitle: target?.name,
            );
          },
        ),
      if (Features.listenTogether)
        cardRow(
          Icons.group_outlined,
          tr.listenTogether,
          then((host) => openListenTogether(host, closePlayer: closePlayer)),
        ),
      cardRow(Icons.directions_car_rounded, tr.carModeTitle, then(openCarMode)),
      if (Features.miniPlayer) cardRow(Icons.subtitles_outlined, tr.floatingLyricsTitle, then(openFloatingLyrics)),
      cardRow(Icons.auto_awesome_rounded, tr.shareMoment, then((host) => shareLyricMoment(host, track))),
      if (track.isRemote && Features.saveToDevice)
        cardRow(Icons.save_alt_rounded, tr.saveToDevice, then((host) => TrackMenuButton.saveToDevice(host, track))),
    ];

    return SafeArea(
      child: SmoothWheel(
        builder: (_, wheel) => SingleChildScrollView(
          controller: wheel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
                child: Row(
                  children: [
                    Artwork(track: track, size: 48, radius: 10, flower: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    // The song's own menu, minus what this sheet lists below: one
                    // action, one entry. Detail stats and Signal path are in Sound.
                    TrackMenuButton(
                      track: track,
                      hide: const {
                        TrackMenuEntry.addToPlaylist,
                        TrackMenuEntry.download,
                        TrackMenuEntry.share,
                        TrackMenuEntry.audioSource,
                      },
                    ),
                  ],
                ),
              ),
              if (openPlayer != null) ...[
                sectionLabel(tr.sectionPlayer),
                tileGrid([
                  gridTile(Icons.queue_music_rounded, tr.queue, then((_) => shell.openQueue())),
                  gridTile(Icons.lyrics_outlined, tr.lyrics, then((_) => shell.openLyrics())),
                  gridTile(Icons.close_rounded, tr.closePlayer, then((_) => c.closePlayer())),
                ]),
                const SizedBox(height: 10),
              ],
              tileGrid(quickTiles),
              // The cover and the music video of the song, when it has one.
              ListenableBuilder(
                listenable: video,
                builder: (context, _) {
                  video.lookUp(track);
                  if (video.videoOf(track) == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: VideoModeSwitch(track: track),
                    ),
                  );
                },
              ),
              if (soundRows.isNotEmpty) ...[sectionLabel(tr.sectionSound), groupedCard(soundRows)],
              if (listenRows.isNotEmpty) ...[sectionLabel(tr.sectionListen), groupedCard(listenRows)],
              if (track.isRemote && Features.downloads)
                ListenableBuilder(
                  listenable: c.youtube,
                  builder: (context, _) {
                    final job = c.youtube.jobFor(track.videoId!);
                    final done = c.downloadedCopy(track) != null || job?.status == DownloadStatus.done;
                    final busy = job != null && job.isActive;
                    return pillRow(
                      done ? Icons.download_done_rounded : Icons.download_rounded,
                      done ? tr.downloaded : (busy ? tr.stopDownload : tr.download),
                      done
                          ? () {}
                          : busy
                          ? () => c.youtube.cancel(job)
                          : then((host) => TrackMenuButton.download(host, c, [track])),
                      on: done || busy,
                      subtitle: done ? tr.playsOffline : (busy ? tr.downloading : null),
                    );
                  },
                ),
              // "Download with MV": only for a song with a music video, while it isn't downloaded or downloading.
              if (track.isRemote && Features.downloads && Features.videoMode)
                ListenableBuilder(
                  listenable: Listenable.merge([c.youtube, video]),
                  builder: (context, _) {
                    video.lookUp(track);
                    final job = c.youtube.jobFor(track.videoId!);
                    if (!TrackMenuButton.offersMvDownload(c, track) ||
                        (job != null && (job.isActive || job.status == DownloadStatus.done))) {
                      return const SizedBox.shrink();
                    }
                    return pillRow(
                      Icons.video_library_outlined,
                      tr.downloadWithMv,
                      then((host) => TrackMenuButton.download(host, c, [track], withVideo: true)),
                    );
                  },
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card maker on [track]'s lyrics with the line being sung picked: a card, or (synced lyrics) a short video of the
/// lines lighting up over the song, to share.
Future<void> shareLyricMoment(BuildContext host, Track track) async {
  final c = PlayerScope.read(host);
  final messenger = ScaffoldMessenger.of(host);
  try {
    final l = await LyricsService.forTrack(track);
    if (!host.mounted) return;
    if (l.lines.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(tr.noLyricsFound)));
      return;
    }
    final shift = LyricsTiming.of(track).value;
    await showLyricCard(
      host,
      track: track,
      lines: [for (final line in l.lines) line.text],
      initial: l.synced ? l.lineAt(c.position - shift).clamp(0, l.lines.length - 1) : 0,
      timed: l.synced ? l.lines : null,
      shift: shift,
    );
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(tr.noLyricsFound)));
  }
}
