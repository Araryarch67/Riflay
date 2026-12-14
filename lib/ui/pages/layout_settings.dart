import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/appearance.dart';
import '../../services/lyrics_translation.dart';
import '../widgets/app_dialog.dart';
import '../../services/layout_prefs.dart';
import '../../services/media_session.dart';
import '../../services/lock_screen_lyrics.dart';
import '../../services/player_presets.dart';
import '../../services/beta_features.dart';
import '../../services/video_mode.dart';
import '../theme.dart';
import '../widgets/title_bar.dart' show hasNativeWindow;
import '../../platform/features.dart';
import '../../platform/host.dart';
import '../player/mini_window.dart' show miniPlayer, refreshMiniPlayer, setMiniPlayer;
import 'player_presets_page.dart';
import 'sound_settings.dart';
import '../widgets/menus.dart';
import '../widgets/video_quality.dart';
import '../player_scope.dart';
import '../widgets/audio_reactive_view.dart';
import '../../services/language.dart';
import '../../services/glass_image.dart';
import '../widgets/app_icon.dart';

/// Settings › Look & feel › Now Playing: presets, the cover, the top, the title's buttons, the progress bar, the
/// controls, Liquid Glass and the visualizer.
class NowPlayingSettings extends StatelessWidget {
  const NowPlayingSettings({super.key, this.showPresetsSection = true});

  final bool showPresetsSection;

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([p, BetaFeatures.instance, Appearance.instance]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showPresetsSection) ...[
            _Header(
              tr.presets,
              hint: 'Pisahkan gaya Media Player (Now Playing) dengan preset tampilan seluruh aplikasi',
            ),
            SettingsCard(
              children: [
                ListTile(
                  leading: const AppIcon(Icons.play_circle_outline_rounded),
                  title: Text(tr.mediaPlayerPresets),
                  subtitle: Text(
                    mobilePlayerPresetName() == null
                        ? '${tr.stylesCount(PlayerPreset.mobilePlayerPresets.length)} '
                              '(${PlayerPreset.mobilePlayerPresets.take(5).map((p) => p.name).join(', ')}…)'
                        : tr.matchesPreset('${mobilePlayerPresetName()}'),
                    style: muted,
                  ),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => const PlayerPresetsPage(initialTab: 0))),
                ),
                ListTile(
                  leading: const AppIcon(Icons.auto_awesome_mosaic_rounded),
                  title: Text(tr.presets),
                  subtitle: Text(
                    playerPresetName() == null ? tr.custom : tr.matchesPreset('${playerPresetName()}'),
                    style: muted,
                  ),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => const PlayerPresetsPage(initialTab: 1))),
                ),
              ],
            ),
          ],
          _Header(tr.nowPlayingTitle, hint: tr.fullScreenPlayerHint),
          SettingsCard(
            children: [
              SettingTile(
                icon: Icons.wallpaper_rounded,
                title: Text(tr.cover),
                subtitle: Text(tr.coverSubtitle, style: muted),
                control: OptionPicker<PlayerCover>(
                  value: p.playerCover,
                  onChanged: p.setPlayerCover,
                  options: [for (final v in p.playerCoverChoices) (v, v.label)],
                ),
              ),
              if (Features.phoneLayout)
                SettingTile(
                  icon: Icons.fit_screen_rounded,
                  title: Text(tr.coverSizeOnPhones),
                  subtitle: Text(tr.coverSizeOnPhonesSubtitle, style: muted),
                  control: OptionPicker<PhoneCoverSize>(
                    value: p.phoneCover,
                    onChanged: p.setPhoneCover,
                    options: [for (final v in PhoneCoverSize.values) (v, v.label)],
                  ),
                ),
              SettingTile(
                icon: Icons.vertical_align_top_rounded,
                title: Text(tr.topOfPlayer),
                subtitle: Text(tr.topOfPlayerSubtitle, style: muted),
                control: OptionPicker<PlayerHeader>(
                  value: p.playerHeader,
                  onChanged: p.setPlayerHeader,
                  options: [for (final v in PlayerHeader.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.smart_button_rounded,
                title: Text(tr.buttonsByTitle),
                subtitle: Text(tr.buttonsByTitleSubtitle, style: muted),
                control: OptionPicker<TitleActions>(
                  value: p.titleActions,
                  onChanged: p.setTitleActions,
                  options: [for (final v in TitleActions.values) (v, v.label)],
                ),
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.keyboard_arrow_down_rounded),
                title: Text(tr.showPlayerClose),
                subtitle: Text(tr.showPlayerCloseSubtitle, style: muted),
                value: p.showPlayerClose,
                onChanged: p.setShowPlayerClose,
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.high_quality_outlined),
                title: Text(tr.showSoundQuality),
                subtitle: Text(tr.showSoundQualitySubtitle, style: muted),
                value: p.showQualityBadge,
                onChanged: p.setShowQualityBadge,
              ),
              SettingTile(
                icon: Icons.music_video_outlined,
                title: Text(tr.songVideoSwitch),
                subtitle: Text(tr.songVideoSwitchSubtitle, style: muted),
                // Not On / Off: even "on", it follows the song (nothing to switch to without a video).
                control: OptionPicker<bool>(
                  value: p.showVideoSwitch,
                  onChanged: p.setShowVideoSwitch,
                  options: [(true, tr.adaptive), (false, tr.off)],
                ),
              ),
              if (Features.phoneLayout)
                SettingTile(
                  icon: Icons.high_quality_outlined,
                  title: Text(tr.qualityBadge),
                  subtitle: Text(tr.qualityBadgeSubtitle, style: muted),
                  control: OptionPicker<QualityBadgePlace>(
                    value: p.qualityBadgePlace,
                    onChanged: p.setQualityBadgePlace,
                    options: [for (final v in QualityBadgePlace.values) (v, v.label)],
                  ),
                ),
              SettingTile(
                icon: Icons.wallpaper_rounded,
                title: Text(tr.background),
                subtitle: Text(Appearance.instance.nowPlaying.hint ?? tr.backgroundSubtitle, style: muted),
                control: OptionPicker<NowPlayingBackground>(
                  value: Appearance.instance.nowPlaying,
                  onChanged: Appearance.instance.setNowPlaying,
                  options: [for (final v in NowPlayingBackground.values) (v, v.label)],
                ),
              ),
              if (BetaFeature.videoMode.available) ...[
                SwitchListTile(
                  title: Text(tr.videoMode),
                  subtitle: Text(tr.videoModeSubtitle),
                  value: BetaFeatures.instance.isOn(BetaFeature.videoMode),
                  onChanged: (value) => BetaFeatures.instance.set(BetaFeature.videoMode, value),
                ),
                ValueListenableBuilder(
                  valueListenable: VideoMode.youtube,
                  builder: (context, on, _) => SwitchListTile(
                    title: Text(tr.youtubeVideoMode),
                    subtitle: Text(tr.youtubeVideoModeSubtitle),
                    value: on,
                    onChanged: VideoMode.setYoutube,
                  ),
                ),
                ListenableBuilder(
                  listenable: VideoMode.instance,
                  builder: (context, _) {
                    final now = VideoMode.instance.decoderInUse;
                    return SettingTile(
                      icon: Icons.memory_rounded,
                      title: Text(tr.videoDecoding),
                      subtitle: Text(
                        [
                          p.videoDecoder.note,
                          if (now != null) tr.decoderNow(now == 'no' ? tr.decoderNowCpu : tr.decoderNowGpu(now)),
                        ].join('. '),
                        style: muted,
                      ),
                      control: OptionPicker<VideoDecoder>(
                        value: p.videoDecoder,
                        onChanged: p.setVideoDecoder,
                        options: [for (final v in VideoDecoder.values) (v, v.label)],
                      ),
                    );
                  },
                ),
                SettingTile(
                  icon: Icons.hd_outlined,
                  title: Text(tr.videoQuality),
                  subtitle: Text(tr.videoQualitySubtitle, style: muted),
                  control: OptionPicker<int>(
                    value: p.videoQuality,
                    onChanged: VideoMode.instance.setQuality,
                    options: [
                      (0, tr.videoQualityAuto),
                      for (final h in {
                        ...videoQualitySteps,
                        if (p.videoQuality > 0) p.videoQuality,
                      }.toList()..sort((a, b) => b.compareTo(a)))
                        (h, videoQualityLabel(h)),
                    ],
                  ),
                ),
              ],
            ],
          ),
          _Header(tr.playbackControls, hint: tr.playbackControlsHint),
          SettingsCard(
            children: [
              SwitchListTile(
                secondary: const AppIcon(Icons.blur_on_rounded),
                title: Text(tr.liquidGlassControls),
                subtitle: Text(tr.liquidGlassControlsSubtitle, style: muted),
                value: p.playerGlassControls,
                onChanged: p.setPlayerGlassControls,
              ),
              // Which solid parts glass reaches too; only while the controls are glass at all.
              if (p.playerGlassControls) ...[
                SwitchListTile(
                  secondary: const AppIcon(Icons.linear_scale_rounded),
                  title: Text(tr.glassSeekBar),
                  value: p.glassSeekBar,
                  onChanged: p.setGlassSeekBar,
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.play_circle_outline_rounded),
                  title: Text(tr.glassTransport),
                  subtitle: Text(tr.glassTransportSubtitle, style: muted),
                  value: p.glassTransport,
                  onChanged: p.setGlassTransport,
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.volume_up_rounded),
                  title: Text(tr.glassVolume),
                  value: p.glassVolume,
                  onChanged: p.setGlassVolume,
                ),
              ],
              SettingTile(
                icon: Icons.waves_rounded,
                title: Text(tr.progressBarShape),
                subtitle: Text(
                  'Wavy curves the part played. Pill is a thick bar with a tall handle. Thin line is flat, with no handle until you drag',
                  style: muted,
                ),
                control: OptionPicker<ProgressBarShape>(
                  value: p.progressShape,
                  onChanged: p.setProgressShape,
                  options: [for (final v in ProgressBarShape.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.linear_scale_rounded,
                title: Text(tr.progressBar),
                subtitle: Text(tr.progressBarSubtitle, style: muted),
                control: OptionPicker<ProgressBarStyle>(
                  value: p.progressBar,
                  onChanged: p.setProgressBar,
                  options: [for (final v in ProgressBarStyle.values) (v, v.label)],
                ),
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.timelapse_rounded),
                title: Text(tr.showTimeLeft),
                subtitle: Text(tr.showTimeLeftSubtitle, style: muted),
                value: p.showTimeLeft,
                onChanged: p.setShowTimeLeft,
              ),
              SettingTile(
                icon: Icons.play_circle_outline_rounded,
                title: Text(tr.controls),
                subtitle: Text(tr.controlsSubtitle, style: muted),
                control: OptionPicker<PlayerTransport>(
                  value: p.transport,
                  onChanged: p.setTransport,
                  options: [for (final v in PlayerTransport.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.play_circle_outline_rounded,
                title: Text(tr.playButton),
                subtitle: Text(tr.playButtonSubtitle, style: muted),
                control: OptionPicker<PlayButtonShape>(
                  value: p.playButton,
                  onChanged: p.setPlayButton,
                  options: [for (final v in PlayButtonShape.values) (v, v.label)],
                ),
              ),
              if (Features.phoneLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.volume_up_rounded),
                  title: Text(tr.volumeSlider),
                  subtitle: Text(tr.volumeSliderSubtitle, style: muted),
                  value: p.showVolumeRow,
                  onChanged: p.setShowVolumeRow,
                ),
              SettingTile(
                icon: Icons.tune_rounded,
                title: Text(tr.sliderLook),
                subtitle: Text(tr.sliderLookSubtitle, style: muted),
                control: OptionPicker<VolumeSliderShape>(
                  value: p.volumeSlider,
                  onChanged: p.setVolumeSlider,
                  options: [for (final v in VolumeSliderShape.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.view_week_rounded,
                title: Text(tr.bottomButtons),
                subtitle: Text(tr.bottomButtonsSubtitle, style: muted),
                control: OptionPicker<PlayerBottomRow>(
                  value: p.bottomRow,
                  onChanged: p.setBottomRow,
                  options: [for (final v in p.bottomRowChoices) (v, v.label)],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings › Look & feel › Lyrics: how the lyrics page looks (the lyrics services follow it on the page).
class LyricsSettings extends StatelessWidget {
  const LyricsSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([p, BetaFeatures.instance, Appearance.instance]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(tr.lyrics, hint: tr.lyricsHint),
          SettingsCard(
            children: [
              ValueListenableBuilder<String>(
                valueListenable: LyricsTranslation.language,
                builder: (context, value, _) {
                  final names = {
                    '': tr.systemLanguage,
                    'id': 'Bahasa Indonesia',
                    'en': 'English',
                    'ja': '日本語',
                    'ko': '한국어',
                    'zh-CN': '简体中文',
                    'zh-TW': '繁體中文',
                    'es': 'Español',
                    'de': 'Deutsch',
                    'fr': 'Français',
                    'pt': 'Português',
                    'ar': 'العربية',
                    'hi': 'हिन्दी',
                  };
                  return SettingTile(
                    icon: Icons.translate,
                    title: Text(tr.lyricsTarget),
                    control: OptionPicker<String>(
                      value: value,
                      options: [
                        for (final e in names.entries) (e.key, e.value),
                        if (!names.containsKey(value)) (value, value),
                        ('*', tr.languageCode),
                      ],
                      onChanged: (v) async {
                        if (v != '*') {
                          LyricsTranslation.language.value = v;
                          return;
                        }
                        final code = await showDialog<String>(
                          context: context,
                          builder: (dialog) {
                            var code = '';
                            return StatefulBuilder(
                              builder: (_, update) => AppDialog(
                                title: tr.languageCode,
                                content: TextField(
                                  autofocus: true,
                                  decoration: const InputDecoration(hintText: 'es, pt-BR, zh-TW'),
                                  onChanged: (s) => update(() => code = s.trim()),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialog), child: Text(tr.cancel)),
                                  FilledButton(
                                    onPressed: RegExp(r'^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})*$').hasMatch(code)
                                        ? () => Navigator.pop(dialog, code)
                                        : null,
                                    child: Text(tr.save),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                        if (code != null) LyricsTranslation.language.value = code;
                      },
                    ),
                  );
                },
              ),
              SettingTile(
                icon: Icons.lyrics_outlined,
                title: Text(tr.lyricsPage),
                subtitle: Text(tr.lyricsPageSubtitle, style: muted),
                control: OptionPicker<LyricsLayout>(
                  value: p.lyricsLayout,
                  onChanged: p.setLyricsLayout,
                  options: [for (final v in LyricsLayout.values) (v, v.label)],
                ),
              ),
              if (Features.desktopLayout && !LayoutPrefs.lightweight)
                SettingTile(
                  icon: Icons.wallpaper_rounded,
                  title: Text(tr.lyricsDesktopBackground),
                  subtitle: Text(tr.lyricsDesktopBackgroundHint, style: muted),
                  control: OptionPicker<LyricsBackground>(
                    value: p.desktopLyricsBackground,
                    onChanged: p.setDesktopLyricsBackground,
                    options: [for (final background in LyricsBackground.values) (background, background.label)],
                  ),
                ),
              SettingTile(
                icon: Icons.view_agenda_outlined,
                title: Text(tr.linesShown),
                subtitle: Text(tr.linesShownSubtitle, style: muted),
                control: OptionPicker<LyricsLines>(
                  value: p.lyricsLines,
                  onChanged: p.setLyricsLines,
                  options: [for (final v in LyricsLines.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.mic_external_on_outlined,
                title: Text(tr.sync),
                subtitle: Text(tr.syncSubtitle, style: muted),
                control: OptionPicker<LyricsSync>(
                  value: p.lyricsSync,
                  onChanged: p.setLyricsSync,
                  options: [for (final v in LyricsSync.values) (v, v.label)],
                ),
              ),
              if (p.lyricsSync == LyricsSync.word)
                SwitchListTile(
                  secondary: const AppIcon(Icons.auto_awesome_rounded),
                  title: Text(tr.estimateWordSync),
                  subtitle: Text(tr.estimateWordSyncSubtitle, style: muted),
                  value: p.estimateWordSync,
                  onChanged: p.setEstimateWordSync,
                ),
              SwitchListTile(
                secondary: const AppIcon(Icons.animation_rounded),
                title: Text(tr.kineticLyrics),
                subtitle: Text(tr.kineticLyricsSubtitle, style: muted),
                value: p.kineticLyrics,
                onChanged: p.setKineticLyrics,
              ),
              SettingTile(
                icon: Icons.format_size_rounded,
                title: Text(tr.textSize),
                subtitle: Text(tr.lyricsTextSizeSubtitle, style: muted),
                control: OptionPicker<LyricsSize>(
                  value: p.lyricsSize,
                  onChanged: p.setLyricsSize,
                  options: [for (final v in LyricsSize.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.format_align_left_rounded,
                title: Text(tr.alignment),
                subtitle: Text(tr.alignmentSubtitle, style: muted),
                control: OptionPicker<LyricsAlign>(
                  value: p.lyricsAlign,
                  onChanged: p.setLyricsAlign,
                  options: [for (final v in LyricsAlign.values) (v, v.label)],
                ),
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.contrast_rounded),
                title: Text(tr.dimUnsung),
                subtitle: Text(tr.dimUnsungSubtitle, style: muted),
                value: p.dimUnsungLyrics,
                onChanged: p.setDimUnsungLyrics,
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.highlight_rounded),
                title: Text(tr.highlightLyricLine),
                subtitle: Text(tr.highlightLyricLineSubtitle, style: muted),
                value: p.highlightLyricLine,
                onChanged: p.setHighlightLyricLine,
              ),
              if (MediaSession.lyricsSupported)
                ValueListenableBuilder(
                  valueListenable: MediaSession.showLyrics,
                  builder: (context, on, _) => SwitchListTile(
                    secondary: const AppIcon(Icons.lock_clock_rounded),
                    title: Text(tr.lockScreenLyrics),
                    subtitle: Text(tr.lockScreenLyricsSubtitle, style: muted),
                    value: on,
                    onChanged: (v) => MediaSession.showLyrics.value = v,
                  ),
                ),
              if (LockScreenLyrics.supported)
                ValueListenableBuilder(
                  valueListenable: LockScreenLyrics.enabled,
                  builder: (context, on, _) => SwitchListTile(
                    secondary: const AppIcon(Icons.screen_lock_portrait_rounded),
                    title: Text(tr.lyricsOverLockScreen),
                    subtitle: Text(tr.lyricsOverLockScreenSubtitle, style: muted),
                    value: on,
                    onChanged: (v) async {
                      LockScreenLyrics.enabled.value = v;
                      // Brought up from the background only with "Display over other apps".
                      if (v && !await LockScreenLyrics.canOverlay()) await LockScreenLyrics.askOverlay();
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings › Look & feel › Pages & navigation: album pages, Home's sections, the bars, corners, spacing, cover
/// size and motion.
class LayoutSettings extends StatelessWidget {
  const LayoutSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([p, BetaFeatures.instance, Appearance.instance]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(tr.pages, hint: tr.pagesHint),
          SettingsCard(
            children: [
              SettingTile(
                icon: Icons.album_rounded,
                title: Text(tr.albumPlaylistTop),
                subtitle: Text(tr.albumPlaylistTopSubtitle, style: muted),
                control: OptionPicker<AlbumHeaderStyle>(
                  value: p.albumHeader,
                  onChanged: p.setAlbumHeader,
                  options: [for (final v in AlbumHeaderStyle.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.equalizer_rounded,
                title: Text(tr.songThatIsPlaying),
                subtitle: Text(tr.songThatIsPlayingSubtitle, style: muted),
                control: OptionPicker<PlayingRowStyle>(
                  value: p.playingRow,
                  onChanged: p.setPlayingRow,
                  options: [for (final v in PlayingRowStyle.values) (v, v.label)],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const HomeCustomization(),
          _Header(tr.bars, hint: tr.barsHint),
          SettingsCard(
            children: [
              if (Features.phoneLayout) ...[
                SettingTile(
                  icon: Icons.home_outlined,
                  title: Text(tr.startupTab),
                  control: OptionPicker<String>(
                    value: p.startupTab,
                    options: [
                      ('home', tr.navHome),
                      ('search', tr.navSearch),
                      ('library', tr.navLibrary),
                      ('settings', tr.navSettings),
                    ],
                    onChanged: p.setStartupTab,
                  ),
                ),
                SettingTile(
                  icon: Icons.swipe,
                  title: Text(tr.swipeDistance),
                  control: OptionPicker<int>(
                    value: p.swipeDistance,
                    options: [
                      for (final n in [40, 72, 104]) (n, '$n dp'),
                    ],
                    onChanged: p.setSwipeDistance,
                  ),
                ),
              ],
              if (Features.phoneLayout)
                SettingTile(
                  icon: Icons.call_to_action_rounded,
                  title: Text(tr.miniPlayer),
                  subtitle: Text(tr.miniPlayerSubtitle, style: muted),
                  control: OptionPicker<MiniPlayerStyle>(
                    value: p.miniPlayer,
                    onChanged: p.setMiniPlayer,
                    options: [for (final v in MiniPlayerStyle.values) (v, v.label)],
                  ),
                ),
              if (Features.phoneLayout)
                SettingTile(
                  icon: Icons.call_to_action_outlined,
                  title: Text(tr.tabBarOnPhones),
                  subtitle: Text(tr.tabBarOnPhonesSubtitle, style: muted),
                  control: OptionPicker<TabBarStyle>(
                    value: p.tabBar,
                    onChanged: p.setTabBar,
                    options: [for (final v in TabBarStyle.values) (v, v.label)],
                  ),
                ),
              if (Features.phoneLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.label_off_outlined),
                  title: Text(tr.hidePhoneNavLabels),
                  value: p.hidePhoneNavLabels,
                  onChanged: p.setHidePhoneNavLabels,
                ),
              if (Features.phoneLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.notifications_none_rounded),
                  title: Text(tr.notchNotificationsOnly),
                  subtitle: Text(tr.notchNotificationsOnlySubtitle, style: muted),
                  value: p.notchNotificationsOnly,
                  onChanged: p.setNotchNotificationsOnly,
                ),
              if (Features.phoneLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.lyrics_outlined),
                  title: Text(tr.notchLyrics),
                  subtitle: Text(tr.notchLyricsSubtitle, style: muted),
                  value: p.notchLyrics && !p.notchNotificationsOnly,
                  onChanged: p.notchNotificationsOnly ? null : p.setNotchLyrics,
                ),
              if (Features.phoneLayout && p.tabBar == TabBarStyle.glass)
                SwitchListTile(
                  secondary: const AppIcon(Icons.visibility_outlined),
                  title: Text(tr.keepPhoneNavOpen),
                  value: p.keepPhoneNavOpen,
                  onChanged: p.setKeepPhoneNavOpen,
                ),
              // Not on phones: Rail's dock and centred search didn't fit them.
              if (Features.desktopLayout)
                SettingTile(
                  icon: Icons.dashboard_customize_outlined,
                  title: Text(tr.desktopLayout),
                  subtitle: Text(tr.desktopLayoutHint, style: muted),
                  control: OptionPicker<DesktopLayout>(
                    value: p.desktopLayout,
                    options: [for (final v in DesktopLayout.values) (v, v.label)],
                    onChanged: p.applyDesktopLayout,
                  ),
                ),
              if (Features.desktopLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.vertical_split_outlined),
                  title: Text(tr.fullHeightRail),
                  subtitle: Text(tr.fullHeightRailHint, style: muted),
                  value: p.fullHeightRail,
                  onChanged: p.setFullHeightRail,
                ),
              if (Features.desktopLayout)
                SwitchListTile(
                  secondary: const AppIcon(Icons.manage_search_rounded),
                  title: Text(tr.centeredSearch),
                  subtitle: Text(tr.centeredSearchHint, style: muted),
                  value: p.centeredSearch,
                  onChanged: p.setCenteredSearch,
                ),
              SwitchListTile(
                secondary: const AppIcon(Icons.blur_on_rounded),
                title: Text(tr.coverGlass),
                subtitle: Text(tr.coverGlassHint, style: muted),
                value: p.coverGlass,
                onChanged: p.setCoverGlass,
              ),
              if (p.coverGlass) ...[
                SettingTile(
                  icon: Icons.wallpaper_rounded,
                  title: Text(tr.glassBackground),
                  subtitle: Text(
                    p.glassBackground == GlassBackground.image && p.glassImage != null
                        ? p.glassImage!.split(RegExp(r'[\\/]')).last
                        : tr.glassBackgroundHint,
                    style: muted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  control: OptionPicker<GlassBackground>(
                    value: p.glassBackground,
                    options: [for (final v in GlassBackground.values) (v, v.label)],
                    onChanged: (v) async {
                      if (v != GlassBackground.image) return p.setGlassBackground(v);
                      // Your image: a picture file, chosen each time this is picked (it can be changed so).
                      final file = (await FilePicker.pickFiles(
                        type: FileType.image,
                        dialogTitle: tr.glassChooseImage,
                      )).firstOrNull;
                      final path = file?.path;
                      if (path != null) await p.setGlassBackground(v, image: await keepGlassImage(path));
                    },
                  ),
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.blur_linear_rounded),
                  title: Text(tr.glassBlur),
                  subtitle: Text(tr.glassBlurHint, style: muted),
                  value: p.glassBlur,
                  onChanged: p.setGlassBlur,
                ),
              ],
              SwitchListTile(
                secondary: const AppIcon(Icons.wb_sunny_outlined),
                title: Text(tr.greetingChip),
                subtitle: Text(tr.greetingChipHint, style: muted),
                value: p.greetingChip,
                onChanged: p.setGreetingChip,
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.local_fire_department_outlined),
                title: Text(tr.sectionIcons),
                subtitle: Text(tr.sectionIconsHint, style: muted),
                value: p.sectionIcons,
                onChanged: p.setSectionIcons,
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.grid_view_rounded),
                title: Text(tr.detailedQuickAccess),
                subtitle: Text(tr.detailedQuickAccessHint, style: muted),
                value: p.detailedQuickAccess,
                onChanged: p.setDetailedQuickAccess,
              ),
              if (Features.desktopLayout)
                SettingTile(
                  icon: Icons.view_sidebar_outlined,
                  title: Text(tr.desktopSidebarStyle),
                  subtitle: Text(tr.desktopSidebarStyleHint, style: muted),
                  control: OptionPicker<DesktopSidebarStyle>(
                    value: p.desktopSidebarStyle,
                    options: [for (final style in DesktopSidebarStyle.values) (style, style.label)],
                    onChanged: p.setDesktopSidebarStyle,
                  ),
                ),
              if (Features.desktopLayout)
                SettingTile(
                  icon: Icons.view_stream_rounded,
                  title: Text(tr.desktopPlayerBar),
                  subtitle: Text(tr.desktopPlayerBarSubtitle, style: muted),
                  control: OptionPicker<DesktopBarStyle>(
                    value: p.desktopBar,
                    onChanged: p.setDesktopBar,
                    options: [for (final v in DesktopBarStyle.values) (v, v.label)],
                  ),
                ),
              if (Features.miniPlayer)
                SettingTile(
                  icon: Icons.picture_in_picture_alt_rounded,
                  title: Text(tr.desktopMiniPlayer),
                  subtitle: Text(tr.desktopMiniPlayerSubtitle, style: muted),
                  control: OptionPicker<DesktopMiniStyle>(
                    value: p.desktopMini,
                    onChanged: (v) {
                      p.setDesktopMini(v);
                      // Already small: it takes the new shape at once.
                      if (miniPlayer.value) setMiniPlayer(true);
                    },
                    options: [for (final v in DesktopMiniStyle.values) (v, v.label)],
                  ),
                ),
              // The mini player, made one's own: the island's place, bars, colour, width and how it opens, and what
              // the mini window shows. A change shows at once on a mini player that is on.
              if (Features.miniPlayer) ...[
                SettingTile(
                  icon: Icons.vertical_align_top_rounded,
                  title: Text(tr.islandPlacement),
                  subtitle: Text(tr.islandPlacementSubtitle, style: muted),
                  control: OptionPicker<IslandPlacement>(
                    value: p.islandPlacement,
                    onChanged: (v) => p.setIslandPlacement(v).then((_) => refreshMiniPlayer()),
                    options: [for (final v in IslandPlacement.values) (v, v.label)],
                  ),
                ),
                SettingTile(
                  icon: Icons.equalizer_rounded,
                  title: Text(tr.islandBars),
                  subtitle: Text(tr.islandBarsSubtitle, style: muted),
                  control: OptionPicker<IslandBars>(
                    value: p.islandBars,
                    onChanged: p.setIslandBars,
                    options: [for (final v in IslandBars.values) (v, v.label)],
                  ),
                ),
                SettingTile(
                  icon: Icons.touch_app_outlined,
                  title: Text(tr.islandOpens),
                  control: OptionPicker<IslandOpen>(
                    value: p.islandOpen,
                    onChanged: p.setIslandOpen,
                    options: [for (final v in IslandOpen.values) (v, v.label)],
                  ),
                ),
                SettingTile(
                  icon: Icons.width_normal_rounded,
                  title: Text(tr.islandWidth),
                  control: OptionPicker<IslandWidth>(
                    value: p.islandWidth,
                    onChanged: p.setIslandWidth,
                    options: [for (final v in IslandWidth.values) (v, v.label)],
                  ),
                ),
                SettingTile(
                  icon: Icons.palette_outlined,
                  title: Text(tr.islandColor),
                  control: OptionPicker<IslandColor>(
                    value: p.islandColor,
                    onChanged: p.setIslandColor,
                    options: [for (final v in IslandColor.values) (v, v.label)],
                  ),
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.push_pin_outlined),
                  title: Text(tr.miniOnTop),
                  subtitle: Text(tr.miniOnTopSubtitle, style: muted),
                  value: p.miniOnTop,
                  onChanged: (v) => p.setMiniOnTop(v).then((_) => refreshMiniPlayer()),
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.volume_up_outlined),
                  title: Text(tr.miniShowVolume),
                  subtitle: Text(tr.miniShows, style: muted),
                  value: p.miniVolume,
                  onChanged: p.setMiniVolume,
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.shuffle_rounded),
                  title: Text(tr.miniShowShuffleRepeat),
                  subtitle: Text(tr.miniShows, style: muted),
                  value: p.miniShuffleRepeat,
                  onChanged: p.setMiniShuffleRepeat,
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.high_quality_outlined),
                  title: Text(tr.miniShowQuality),
                  subtitle: Text(tr.miniShows, style: muted),
                  value: p.miniQuality,
                  onChanged: p.setMiniQuality,
                ),
              ],
            ],
          ),
          _Header(tr.shapesAndMotion),
          if (LayoutPrefs.lightweight)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr.motionOffLightweight, style: muted),
            ),
          SettingsCard(
            children: [
              SettingTile(
                icon: Icons.rounded_corner_rounded,
                title: Text(tr.corners),
                subtitle: Text(tr.cornersSubtitle, style: muted),
                control: OptionPicker<CornerStyle>(
                  value: p.corners,
                  onChanged: p.setCorners,
                  options: [for (final v in CornerStyle.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.interests_rounded,
                title: Text(tr.iconTheme),
                subtitle: Text(tr.iconThemeSubtitle, style: muted),
                control: OptionPicker<IconStyle>(
                  value: p.icons,
                  onChanged: p.setIcons,
                  options: [for (final v in IconStyle.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.density_medium_rounded,
                title: Text(tr.spacing),
                subtitle: Text(tr.spacingSubtitle, style: muted),
                control: OptionPicker<Density>(
                  value: p.density,
                  onChanged: p.setDensity,
                  options: [for (final v in Density.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.photo_size_select_large_rounded,
                title: Text(tr.coverSizeInGrids),
                subtitle: Text(tr.coverSizeInGridsSubtitle, style: muted),
                control: OptionPicker<CoverSize>(
                  value: p.coverSize,
                  onChanged: p.setCoverSize,
                  options: [for (final v in CoverSize.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.auto_awesome_motion_rounded,
                title: Text(tr.transitionStyle),
                subtitle: Text(tr.transitionStyleSubtitle, style: muted),
                control: OptionPicker<PageMotionStyle>(
                  value: p.pageMotion,
                  onChanged: LayoutPrefs.lightweight ? null : p.setPageMotion,
                  options: [for (final v in PageMotionStyle.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.speed_rounded,
                title: Text(tr.transitionSpeed),
                subtitle: Text(tr.transitionSpeedSubtitle, style: muted),
                control: OptionPicker<PageMotionSpeed>(
                  value: p.pageSpeed,
                  onChanged: LayoutPrefs.lightweight ? null : p.setPageSpeed,
                  options: [for (final v in PageMotionSpeed.values) (v, v.label)],
                ),
              ),
              SettingTile(
                icon: Icons.animation_rounded,
                title: Text(tr.animations),
                subtitle: Text(tr.animationsSubtitle, style: muted),
                control: OptionPicker<Motion>(
                  value: p.motion,
                  onChanged: LayoutPrefs.lightweight ? null : p.setMotion,
                  options: [for (final v in Motion.values) (v, v.label)],
                ),
              ),
            ],
          ),
          if (hasNativeWindow && !Host.isMacOS) ...[
            _Header(tr.window, hint: tr.desktopOnly),
            SettingsCard(
              children: [
                SwitchListTile(
                  secondary: const AppIcon(Icons.web_asset_rounded),
                  title: Text(tr.windowButtons),
                  subtitle: Text(tr.windowButtonsSubtitle, style: muted),
                  value: p.windowButtons,
                  onChanged: p.setWindowButtons,
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: p.isCustomised ? p.reset : null,
              icon: const AppIcon(Icons.restart_alt_rounded),
              label: Text(tr.resetLayout),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.label, {this.hint});

  final String label;

  /// One plain line under the label, for a group that needs it.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: settingsHeading(context)),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(hint!, style: text.bodySmall?.copyWith(color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }
}

/// Home's sections: a switch to show or hide each, a handle to drag it to a new place.
class HomeCustomization extends StatelessWidget {
  const HomeCustomization({super.key});

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsCard(
            children: [
              SettingTile(
                icon: Icons.view_carousel_outlined,
                title: Text(tr.homeStyle),
                control: OptionPicker<HomeStyle>(
                  value: p.homeStyle,
                  onChanged: p.setHomeStyle,
                  options: [for (final style in HomeStyle.values) (style, style.label)],
                ),
              ),
              SwitchListTile(
                secondary: const AppIcon(Icons.web_asset_outlined),
                title: Text(tr.showHomeToolbar),
                value: p.showHomeToolbar,
                onChanged: p.setShowHomeToolbar,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _HomeSections(),
        ],
      ),
    );
  }
}

class _HomeSections extends StatelessWidget {
  const _HomeSections();

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    final muted = settingsMuted(context);
    return Material(
      color: AppColors.elevated,
      borderRadius: LayoutPrefs.corner(12),
      clipBehavior: Clip.antiAlias,
      child: ReorderableListView(
        shrinkWrap: true,
        buildDefaultDragHandles: false,
        physics: const NeverScrollableScrollPhysics(),
        onReorderItem: p.moveHomeSection,
        children: [
          for (final (i, s) in p.homeOrder.indexed)
            SwitchListTile(
              key: ValueKey(s),
              contentPadding: const EdgeInsets.only(left: 6, right: 18),
              secondary: ReorderableDragStartListener(
                index: i,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Tooltip(
                    message: tr.dragToMove,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: AppIcon(Icons.drag_handle_rounded, color: AppColors.textMuted),
                    ),
                  ),
                ),
              ),
              title: Text(s.label),
              subtitle: i == 0 ? Text(tr.dragToReorderSections, style: muted) : null,
              value: !p.homeHidden.contains(s),
              onChanged: (v) => p.setHomeSectionShown(s, v),
            ),
        ],
      ),
    );
  }
}

/// The visualizer's switch and style. Says why it can't show (Bit-perfect, Lightweight, reduced motion grey the switch
/// out; a music video or DoP hides it for one song), and offers only the styles the Cover setting can show.
class BetaSettings extends StatelessWidget {
  const BetaSettings({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LayoutPrefs.instance,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(tr.visualizer, hint: tr.betaAudioVisualizerBody),
        _VisualizerSettings(prefs: LayoutPrefs.instance),
      ],
    ),
  );
}

class _VisualizerSettings extends StatelessWidget {
  const _VisualizerSettings({required this.prefs});
  final LayoutPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    final muted = settingsMuted(context);
    final c = context.getInheritedWidgetOfExactType<PlayerScope>()?.notifier;
    return ListenableBuilder(
      listenable: Listenable.merge([?c?.audio, ?c, VideoMode.instance]),
      builder: (context, _) {
        final blocked = c == null
            ? null
            : visualizerBlockedBy(c, reduceMotion: MediaQuery.disableAnimationsOf(context));
        final hidden = c == null || blocked != null || !p.visualizer ? null : visualizerHiddenBy(c);
        final on = p.visualizerEnabled && blocked == null;
        final styles = VisualizerStyle.fitting(p.playerCover);
        return SettingsCard(
          children: [
            SwitchListTile(
              secondary: const AppIcon(Icons.graphic_eq_rounded),
              title: Text(tr.audioVisualizer),
              subtitle: Text(blocked ?? hidden ?? tr.betaAudioVisualizerBody, style: muted),
              value: on,
              onChanged: blocked == null ? p.setVisualizer : null,
            ),
            if (on) ...[
              SettingTile(
                icon: Icons.multiline_chart_rounded,
                title: Text(tr.visualizerStyle),
                subtitle: Text(
                  p.playerCover == PlayerCover.background
                      ? tr.visualizerStyleBackground
                      : p.visualizerStyle.radial
                      ? tr.visualizerStyleRings
                      : tr.visualizerStyleEdge,
                  style: muted,
                ),
                control: OptionPicker<VisualizerStyle>(
                  value: p.visualizerStyle,
                  onChanged: p.setVisualizerStyle,
                  options: [for (final style in styles) (style, style.label)],
                ),
              ),
              if (p.visualizerStyle.radial) ...[
                SettingTile(
                  icon: Icons.open_in_full_rounded,
                  title: Text(tr.radiusMovement),
                  subtitle: Text(tr.radiusMovementSubtitle('${(p.visualizerRadius * 100).round()}'), style: muted),
                  control: SizedBox(
                    width: 220,
                    child: Slider(
                      value: p.visualizerRadius,
                      min: 0.5,
                      max: 2.5,
                      divisions: 20,
                      label: '${(p.visualizerRadius * 100).round()}%',
                      onChanged: p.setVisualizerRadius,
                    ),
                  ),
                ),
                SettingTile(
                  icon: Icons.line_weight_rounded,
                  title: Text(tr.lineThickness),
                  subtitle: Text('${p.visualizerThickness.toStringAsFixed(1)} px', style: muted),
                  control: SizedBox(
                    width: 220,
                    child: Slider(
                      value: p.visualizerThickness,
                      min: 1,
                      max: 8,
                      divisions: 14,
                      label: '${p.visualizerThickness.toStringAsFixed(1)} px',
                      onChanged: p.setVisualizerThickness,
                    ),
                  ),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}
