import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../platform/features.dart';
import '../../services/layout_prefs.dart';
import '../../platform/host.dart';
import '../../services/audio_analysis.dart';
import '../../services/audio_engine.dart';
import '../../services/beta_features.dart';
import '../../services/device_setup.dart';
import '../../services/discord_presence.dart';
import '../../services/language.dart';
import '../../services/launch_at_startup.dart';
import '../../services/spotiflac.dart';
import '../../services/media_session.dart';
import '../../services/stay_awake.dart';
import '../../services/system_tray.dart';
import '../../services/ytdlp.dart';
import '../navigation.dart';
import '../shell_scope.dart';
import '../widgets/title_bar.dart' show hasNativeWindow;
import 'android_auto_settings_page.dart';
import 'connect_page.dart';
import 'music_alarm_page.dart';
import 'settings_page.dart';

/// Words in one language: a getter of [AppLocalizations], so the index can read every language, not only the one
/// shown.
typedef Words = String Function(AppLocalizations t);

/// A page of settings an option can sit on: a section of a group, or one of the pages straight under Settings.
enum SettingsPlace {
  playback(SettingsTopic.playback),
  dsp(SettingsTopic.dsp),
  output(SettingsTopic.advanced),
  appearance(SettingsTopic.appearance),
  text(SettingsTopic.text),
  nowPlaying(SettingsTopic.nowPlaying),
  lyrics(SettingsTopic.lyrics),
  layout(SettingsTopic.layout),
  beta(SettingsTopic.beta),
  library(SettingsTopic.library),
  downloads(SettingsTopic.downloads),
  storage(SettingsTopic.storage),
  privacy(SettingsTopic.privacy),
  history(SettingsTopic.history),
  backup(SettingsTopic.backup),
  account(SettingsTopic.account),
  scrobbling(SettingsTopic.scrobbling),
  integrations(SettingsTopic.integrations),
  sources(SettingsTopic.sources),
  power(null),
  connect(null),
  androidAuto(null),
  musicAlarm(null),
  about(null);

  const SettingsPlace(this.topic);

  /// The section this is, or null for Performance & power, Connect, Android Auto, Music alarm and About.
  final SettingsTopic? topic;

  bool get available => topic?.available ?? (this != power || !Host.isWeb);

  String get label => switch (this) {
    power => tr.settingsPower,
    connect => tr.connectTitle,
    androidAuto => tr.androidAutoTitle,
    musicAlarm => tr.musicAlarmTitle,
    about => tr.about,
    _ => topic!.label,
  };

  /// "Look & feel › Pages & navigation", shown under a search result.
  String get trail => [?topic?.group.label, label].join(' › ');

  String get location => switch (this) {
    power => Locations.settingsTopic('power'),
    connect => Locations.settingsTopic('connect'),
    androidAuto => Locations.settingsTopic('android-auto'),
    musicAlarm => Locations.settingsTopic('music-alarm'),
    about => Locations.settingsTopic('about'),
    _ => topic!.location,
  };

  Widget get page => switch (this) {
    power => const SettingsPowerPage(),
    connect => const ConnectPage(),
    androidAuto => const AndroidAutoSettingsPage(),
    musicAlarm => const MusicAlarmPage(),
    about => const SettingsAboutPage(),
    _ => SettingsTopicPage(section: topic!),
  };

  /// Opens this page, as its row on a Settings page does.
  void open(ShellScope shell) => shell.open(page, location: location);
}

/// One option on a page of settings, as search finds it and as the page finds it again to scroll to.
///
/// Register a new option in [SettingsOptions.all] with the same words its row shows: the page needs no change.
class SettingsOption {
  const SettingsOption(
    this.id,
    this.place,
    this.title, {
    this.subtitle,
    this.find,
    this.locate,
    this.parent,
    this.available,
  });

  /// Unique, stable: tests and the jump use it.
  final String id;
  final SettingsPlace place;

  /// The row's title, word for word as the row shows it.
  final Words title;

  /// The row's plain line, when it has a fixed one.
  final Words? subtitle;

  /// A few other words people might type for it, comma-separated.
  final Words? find;

  /// Text on the page that marks the row, when not [title] (a row without a fixed title).
  final Words? locate;

  /// The option shown in its place while this one is hidden (a part only shown once its switch is on).
  final String? parent;

  /// Whether this build or device has the option at all; null for always.
  final bool Function()? available;

  bool get offered => place.available && (available?.call() ?? true);

  /// The words that mark its row on the page, in the language shown.
  String get marker => (locate ?? title)(tr);

  @override
  String toString() => 'SettingsOption($id)';
}

/// Every option search can find, in the order the pages show them.
abstract final class SettingsOptions {
  static SettingsOption? byId(String id) => _byId[id];
  static final _byId = {for (final o in all) o.id: o};

  static bool _native() => AudioEngine.supported;

  /// Performance & power lists only Performance until keeping awake has started.
  static bool _awake() => StayAwake.instance != null;

  static final List<SettingsOption> all = [
    // Sound › Playback
    SettingsOption(
      'autoplay',
      .playback,
      (t) => t.autoplay,
      subtitle: (t) => t.autoplayKeepGoing,
      find: (t) => t.kwAutoplay,
    ),
    SettingsOption(
      'skipInstrumentals',
      .playback,
      (t) => t.skipInstrumentals,
      subtitle: (t) => t.skipInstrumentalsSubtitle,
      find: (t) => t.kwSkipInstrumentals,
    ),
    SettingsOption(
      'gapless',
      .playback,
      (t) => t.gaplessPlayback,
      subtitle: (t) => t.gaplessPlaybackSubtitle,
      find: (t) => t.kwGapless,
      available: _native,
    ),
    SettingsOption(
      'skipSilence',
      .playback,
      (t) => t.skipSilence,
      subtitle: (t) => t.skipSilenceSubtitle,
      find: (t) => t.kwSkipSilence,
      available: () => AudioEngine.hasSkipSilence,
    ),
    // Sound › Sound effects
    SettingsOption('equalizer', .dsp, (t) => t.equalizer, find: (t) => t.kwEqualizer),
    SettingsOption(
      'truePeakLimiter',
      .dsp,
      (t) => t.truePeakLimiter,
      subtitle: (t) => t.truePeakLimiterSubtitle,
      find: (t) => t.kwTruePeakLimiter,
      available: _native,
    ),
    SettingsOption('loudnessTarget', .dsp, (t) => t.loudnessTarget, parent: 'volumeLeveling', available: _native),
    SettingsOption(
      'volumeLeveling',
      .dsp,
      (t) => t.volumeLeveling,
      subtitle: (t) => t.volumeLevelingSubtitle,
      find: (t) => t.kwVolumeLeveling,
      available: _native,
    ),
    SettingsOption(
      'fadeOnPause',
      .playback,
      (t) => t.fadeOnPause,
      subtitle: (t) => t.fadeOnPauseSubtitle,
      find: (t) => t.kwFadeOnPause,
    ),
    SettingsOption('fadeOnPauseLength', .playback, (t) => t.fadeOnPauseLength, parent: 'fadeOnPause'),
    SettingsOption(
      'crossfade',
      .playback,
      (t) => t.crossfade,
      subtitle: (t) => t.crossfadeSubtitle,
      find: (t) => t.kwCrossfade,
      available: _native,
    ),
    SettingsOption(
      'fadeLength',
      .playback,
      (t) => t.fadeLength,
      find: (t) => t.kwFadeLength,
      parent: 'crossfade',
      available: _native,
    ),
    SettingsOption(
      'skipForAlbums',
      .playback,
      (t) => t.skipForAlbums,
      subtitle: (t) => t.skipForAlbumsSubtitle,
      parent: 'crossfade',
      available: _native,
    ),
    SettingsOption(
      'virtualSpeakers',
      .dsp,
      (t) => t.virtualSpeakers,
      subtitle: (t) => t.virtualSpeakersSubtitle,
      find: (t) => t.kwVirtualSpeakers,
      available: _native,
    ),
    SettingsOption(
      'virtualSpeakerLevel',
      .dsp,
      (t) => t.virtualSpeakerLevel,
      parent: 'virtualSpeakers',
      available: _native,
    ),
    SettingsOption(
      'surroundUpmix',
      .dsp,
      (t) => t.surroundUpmix,
      find: (t) => t.kwSurroundUpmix,
      parent: 'virtualSpeakers',
      available: _native,
    ),
    SettingsOption(
      'bassManagement',
      .dsp,
      (t) => t.bassManagement,
      subtitle: (t) => t.bassManagementSubtitle,
      available: _native,
    ),
    SettingsOption('bassCrossover', .dsp, (t) => t.bassCrossover, parent: 'bassManagement', available: _native),
    SettingsOption('crossfeed', .dsp, (t) => t.headphoneCrossfeed, find: (t) => t.kwCrossfeed),
    SettingsOption('crossfeedSoundstage', .dsp, (t) => t.crossfeedSoundstage, parent: 'crossfeed'),
    SettingsOption('mono', .dsp, (t) => t.monoAudio, subtitle: (t) => t.monoAudioSubtitle, find: (t) => t.kwMono),
    SettingsOption(
      'audioPlugins',
      .dsp,
      (t) => t.audioPlugins,
      subtitle: (t) => t.audioPluginsSubtitle,
      find: (t) => t.kwAudioPlugins,
      available: () => _native() && AudioEngine.pluginBridge != null,
    ),
    SettingsOption(
      'roomCorrection',
      .dsp,
      (t) => t.roomCorrection,
      find: (t) => t.kwRoomCorrection,
      available: _native,
    ),
    SettingsOption(
      'roomCorrectionHeadroom',
      .dsp,
      (t) => t.roomCorrectionHeadroom,
      parent: 'roomCorrection',
      available: _native,
    ),
    SettingsOption(
      'dspSignalPath',
      .dsp,
      (t) => t.signalPath,
      subtitle: (t) => t.signalPathSubtitle,
      find: (t) => t.kwSignalPath,
      available: _native,
    ),
    // Sound › Output & quality
    SettingsOption(
      'output',
      .output,
      (t) => t.output,
      find: (t) => t.kwOutputDevice,
      available: () => AudioEngine.hasRoutePicker,
    ),
    SettingsOption(
      'outputDevice',
      .output,
      (t) => t.outputDevice,
      find: (t) => t.kwOutputDevice,
      available: () => AudioEngine.hasOutputChoice || Host.isAndroid,
    ),
    SettingsOption('bitPerfect', .output, (t) => t.bitPerfectMode, find: (t) => t.kwBitPerfect),
    SettingsOption(
      'directUsb',
      .output,
      (t) => t.directUsbBeta,
      find: (t) => t.kwDirectUsb,
      available: () => Host.isAndroid,
    ),
    SettingsOption('nativeDsd', .output, (t) => t.nativeDsd, find: (t) => t.kwNativeDsd, parent: 'bitPerfect'),
    SettingsOption(
      'exclusiveMode',
      .output,
      (t) => t.exclusiveMode,
      find: (t) => t.kwExclusiveMode,
      available: () => AudioEngine.hasExclusiveMode,
    ),
    SettingsOption(
      'passthrough',
      .output,
      (t) => t.passthrough,
      subtitle: (t) => t.passthroughSubtitle,
      find: (t) => t.kwPassthrough,
      available: _native,
    ),
    SettingsOption('sampleRate', .output, (t) => t.outputSampleRate, find: (t) => t.kwSampleRate),
    SettingsOption(
      'hqResampler',
      .output,
      (t) => t.hqResampler,
      subtitle: (t) => t.hqResamplerSubtitle,
      find: (t) => t.kwSampleRate,
    ),
    SettingsOption('dither', .output, (t) => t.ditherShape, subtitle: (t) => t.ditherShapeSubtitle),
    SettingsOption('buffer', .output, (t) => t.buffer, subtitle: (t) => t.bufferSubtitle, find: (t) => t.kwBuffer),
    SettingsOption(
      'outputSignalPath',
      .output,
      (t) => t.signalPath,
      subtitle: (t) => t.signalPathSubtitleExact,
      find: (t) => t.kwSignalPath,
    ),
    SettingsOption(
      'losslessCheck',
      .output,
      (t) => t.losslessCheck,
      subtitle: (t) => t.losslessCheckSubtitle,
      find: (t) => t.kwLosslessCheck,
      available: () => AudioAnalysis.supported,
    ),
    SettingsOption(
      'abxTest',
      .output,
      (t) => t.abxTitle,
      subtitle: (t) => t.abxSubtitle,
      available: () => AudioAnalysis.supported,
    ),
    // Look & feel › Theme & colours
    SettingsOption(
      'language',
      .text,
      (t) => t.language,
      subtitle: (t) => t.languageSubtitle,
      find: (t) => t.kwLanguage,
    ),
    SettingsOption('theme', .appearance, (t) => t.theme, find: (t) => t.kwTheme),
    SettingsOption(
      'matugen',
      .appearance,
      (t) => t.matugenColors,
      find: (t) => t.kwTheme,
      parent: 'theme',
      available: () => Host.isLinux,
    ),
    SettingsOption(
      'backgroundColour',
      .appearance,
      (t) => t.backgroundColour,
      subtitle: (t) => t.backgroundColourSubtitle,
      find: (t) => t.kwColours,
      parent: 'theme',
    ),
    SettingsOption('textColour', .appearance, (t) => t.textColour, find: (t) => t.kwColours, parent: 'theme'),
    SettingsOption(
      'mode',
      .appearance,
      (t) => t.mode,
      subtitle: (t) => t.modeSubtitle,
      find: (t) => t.kwMode,
      parent: 'theme',
    ),
    SettingsOption('accent', .appearance, (t) => t.accentColour, find: (t) => t.kwColours, parent: 'theme'),
    SettingsOption(
      'coverColours',
      .appearance,
      (t) => t.coloursFromCoverArt,
      find: (t) => t.kwCoverColours,
      parent: 'theme',
    ),
    SettingsOption(
      'colourStrength',
      .appearance,
      (t) => t.colourStrength,
      subtitle: (t) => t.colourStrengthSubtitle,
      find: (t) => t.kwCoverColours,
      parent: 'coverColours',
    ),
    SettingsOption('grainTexture', .appearance, (t) => t.grainTexture),
    SettingsOption('coverGlassRails', .appearance, (t) => t.coverGlassRails, available: () => Features.desktopLayout),
    SettingsOption(
      'highContrast',
      .appearance,
      (t) => t.highContrast,
      subtitle: (t) => t.highContrastSubtitle,
      find: (t) => t.kwHighContrast,
    ),
    SettingsOption('textSize', .text, (t) => t.textSize, find: (t) => t.kwTextSize),
    SettingsOption(
      'autoScale',
      .text,
      (t) => t.autoScale,
      subtitle: (t) => t.autoScaleSubtitle,
      find: (t) => t.kwAutoScale,
      available: () => Host.isLinux || Host.isWindows || Host.isMacOS,
    ),
    SettingsOption('font', .text, (t) => t.font, find: (t) => t.kwFont),
    SettingsOption(
      'frostedGlass',
      .appearance,
      (t) => t.frostedGlass,
      subtitle: (t) => t.frostedGlassSubtitle,
      find: (t) => t.kwFrostedGlass,
    ),
    SettingsOption(
      'blurStrength',
      .appearance,
      (t) => t.blurStrength,
      find: (t) => t.kwFrostedGlass,
      parent: 'frostedGlass',
    ),
    SettingsOption(
      'componentOpacity',
      .appearance,
      (t) => t.componentOpacity,
      subtitle: (t) => t.componentOpacitySubtitle,
      find: (t) => t.kwOpacity,
      parent: 'frostedGlass',
    ),
    SettingsOption(
      'backgroundOpacity',
      .appearance,
      (t) => t.backgroundOpacity,
      find: (t) => t.kwOpacity,
      parent: 'frostedGlass',
    ),
    // Look & feel › Pages & navigation
    SettingsOption('presets', .nowPlaying, (t) => t.presets, find: (t) => t.kwPresets),
    SettingsOption('mediaPlayerPresets', .nowPlaying, (t) => t.mediaPlayerPresets, find: (t) => t.kwPresets),
    SettingsOption('cover', .nowPlaying, (t) => t.cover, subtitle: (t) => t.coverSubtitle, find: (t) => t.kwCover),
    SettingsOption(
      'phoneCover',
      .nowPlaying,
      (t) => t.coverSizeOnPhones,
      subtitle: (t) => t.coverSizeOnPhonesSubtitle,
      find: (t) => t.kwCover,
      available: () => Features.phoneLayout,
    ),
    SettingsOption(
      'playerHeader',
      .nowPlaying,
      (t) => t.topOfPlayer,
      subtitle: (t) => t.topOfPlayerSubtitle,
      find: (t) => t.kwPlayerHeader,
    ),
    SettingsOption(
      'titleActions',
      .nowPlaying,
      (t) => t.buttonsByTitle,
      subtitle: (t) => t.buttonsByTitleSubtitle,
      find: (t) => t.kwTitleButtons,
    ),
    SettingsOption(
      'showPlayerClose',
      .nowPlaying,
      (t) => t.showPlayerClose,
      subtitle: (t) => t.showPlayerCloseSubtitle,
      find: (t) => t.kwPlayerHeader,
    ),
    SettingsOption(
      'showQualityBadge',
      .nowPlaying,
      (t) => t.showSoundQuality,
      subtitle: (t) => t.showSoundQualitySubtitle,
      find: (t) => t.kwQualityBadge,
    ),
    SettingsOption(
      'videoSwitch',
      .nowPlaying,
      (t) => t.songVideoSwitch,
      subtitle: (t) => t.songVideoSwitchSubtitle,
      find: (t) => t.kwMusicVideo,
    ),
    SettingsOption(
      'qualityBadgePlace',
      .nowPlaying,
      (t) => t.qualityBadge,
      subtitle: (t) => t.qualityBadgeSubtitle,
      find: (t) => t.kwQualityBadge,
      available: () => Features.phoneLayout,
    ),
    SettingsOption('playerBackground', .nowPlaying, (t) => t.background, find: (t) => t.kwPlayerBackground),
    SettingsOption(
      'videoMode',
      .nowPlaying,
      (t) => t.videoMode,
      subtitle: (t) => t.videoModeSubtitle,
      find: (t) => t.kwMusicVideo,
      available: () => BetaFeature.videoMode.available,
    ),
    SettingsOption(
      'youtubeVideoMode',
      .nowPlaying,
      (t) => t.youtubeVideoMode,
      subtitle: (t) => t.youtubeVideoModeSubtitle,
      find: (t) => t.kwMusicVideo,
      available: () => BetaFeature.videoMode.available,
    ),
    SettingsOption(
      'videoDecoding',
      .nowPlaying,
      (t) => t.videoDecoding,
      find: (t) => t.kwVideoDecoding,
      available: () => BetaFeature.videoMode.available,
    ),
    SettingsOption(
      'videoQuality',
      .nowPlaying,
      (t) => t.videoQuality,
      subtitle: (t) => t.videoQualitySubtitle,
      find: (t) => t.kwVideoQuality,
      available: () => BetaFeature.videoMode.available,
    ),
    SettingsOption(
      'glassControls',
      .nowPlaying,
      (t) => t.liquidGlassControls,
      subtitle: (t) => t.liquidGlassControlsSubtitle,
      find: (t) => t.kwLiquidGlass,
    ),
    SettingsOption(
      'glassSeekBar',
      .nowPlaying,
      (t) => t.glassSeekBar,
      find: (t) => t.kwLiquidGlass,
      parent: 'glassControls',
    ),
    SettingsOption(
      'glassTransport',
      .nowPlaying,
      (t) => t.glassTransport,
      subtitle: (t) => t.glassTransportSubtitle,
      find: (t) => t.kwLiquidGlass,
      parent: 'glassControls',
    ),
    SettingsOption(
      'glassVolume',
      .nowPlaying,
      (t) => t.glassVolume,
      find: (t) => t.kwLiquidGlass,
      parent: 'glassControls',
    ),
    SettingsOption('progressShape', .nowPlaying, (t) => t.progressBarShape, find: (t) => t.kwSeekBar),
    SettingsOption(
      'progressBar',
      .nowPlaying,
      (t) => t.progressBar,
      subtitle: (t) => t.progressBarSubtitle,
      find: (t) => t.kwSeekBar,
    ),
    SettingsOption(
      'showTimeLeft',
      .nowPlaying,
      (t) => t.showTimeLeft,
      subtitle: (t) => t.showTimeLeftSubtitle,
      find: (t) => t.kwTimeLeft,
    ),
    SettingsOption(
      'transport',
      .nowPlaying,
      (t) => t.controls,
      subtitle: (t) => t.controlsSubtitle,
      find: (t) => t.kwTransport,
    ),
    SettingsOption(
      'playButton',
      .nowPlaying,
      (t) => t.playButton,
      subtitle: (t) => t.playButtonSubtitle,
      find: (t) => t.kwTransport,
    ),
    SettingsOption(
      'volumeRow',
      .nowPlaying,
      (t) => t.volumeSlider,
      subtitle: (t) => t.volumeSliderSubtitle,
      find: (t) => t.kwVolumeSlider,
      available: () => Features.phoneLayout,
    ),
    SettingsOption(
      'sliderLook',
      .nowPlaying,
      (t) => t.sliderLook,
      subtitle: (t) => t.sliderLookSubtitle,
      find: (t) => t.kwVolumeSlider,
    ),
    SettingsOption(
      'bottomRow',
      .nowPlaying,
      (t) => t.bottomButtons,
      subtitle: (t) => t.bottomButtonsSubtitle,
      find: (t) => t.kwBottomButtons,
    ),
    SettingsOption('clearSearches', .privacy, (t) => t.clearSearches),
    SettingsOption('glassTint', .appearance, (t) => t.glassTint),
    SettingsOption('miniGlassTint', .appearance, (t) => t.miniGlassTint),
    SettingsOption('playerGlassTint', .appearance, (t) => t.playerGlassTint),
    SettingsOption('lyricsTarget', .lyrics, (t) => t.lyricsTarget),
    SettingsOption('musicCacheLimit', .storage, (t) => t.musicCacheLimit),
    SettingsOption('cacheExpiry', .storage, (t) => t.cacheExpiry, subtitle: (t) => t.cacheExpiryHint),
    SettingsOption('keptSongs', .storage, (t) => t.keptSongs),
    SettingsOption(
      'cacheCellularSongs',
      .storage,
      (t) => t.cacheCellularSongs,
      subtitle: (t) => t.cacheCellularSongsHint,
    ),
    SettingsOption(
      'cacheMinFree',
      .storage,
      (t) => t.cacheMinFree,
      subtitle: (t) => t.cacheMinFreeHint,
      available: () => Host.isAndroid,
    ),
    SettingsOption('videoCacheLimit', .storage, (t) => t.videoCacheLimit),
    SettingsOption('imageCacheLimit', .storage, (t) => t.imageCacheLimit),
    SettingsOption(
      'lyricsLayout',
      .lyrics,
      (t) => t.lyricsPage,
      subtitle: (t) => t.lyricsPageSubtitle,
      find: (t) => t.kwLyrics,
    ),
    SettingsOption(
      'desktopLyricsBackground',
      .lyrics,
      (t) => t.lyricsDesktopBackground,
      subtitle: (t) => t.lyricsDesktopBackgroundHint,
      available: () => Features.desktopLayout && !LayoutPrefs.lightweight,
    ),
    SettingsOption(
      'lyricsLines',
      .lyrics,
      (t) => t.linesShown,
      subtitle: (t) => t.linesShownSubtitle,
      find: (t) => t.kwLyrics,
    ),
    SettingsOption('lyricsSync', .lyrics, (t) => t.sync, subtitle: (t) => t.syncSubtitle, find: (t) => t.kwKaraoke),
    SettingsOption(
      'estimateWordSync',
      .lyrics,
      (t) => t.estimateWordSync,
      subtitle: (t) => t.estimateWordSyncSubtitle,
      find: (t) => t.kwKaraoke,
      parent: 'lyricsSync',
    ),
    SettingsOption(
      'kineticLyrics',
      .lyrics,
      (t) => t.kineticLyrics,
      subtitle: (t) => t.kineticLyricsSubtitle,
      find: (t) => t.kwKaraoke,
    ),
    SettingsOption(
      'lyricsSize',
      .lyrics,
      (t) => t.textSize,
      subtitle: (t) => t.lyricsTextSizeSubtitle,
      find: (t) => t.kwLyricsSize,
    ),
    SettingsOption(
      'lyricsAlign',
      .lyrics,
      (t) => t.alignment,
      subtitle: (t) => t.alignmentSubtitle,
      find: (t) => t.kwLyricsAlign,
    ),
    SettingsOption(
      'dimUnsung',
      .lyrics,
      (t) => t.dimUnsung,
      subtitle: (t) => t.dimUnsungSubtitle,
      find: (t) => t.kwKaraoke,
    ),
    SettingsOption(
      'highlightLine',
      .lyrics,
      (t) => t.highlightLyricLine,
      subtitle: (t) => t.highlightLyricLineSubtitle,
      find: (t) => t.kwLyrics,
    ),
    SettingsOption(
      'lockScreenLyrics',
      .lyrics,
      (t) => t.lockScreenLyrics,
      subtitle: (t) => t.lockScreenLyricsSubtitle,
      find: (t) => t.kwLyrics,
      available: () => MediaSession.lyricsSupported,
    ),
    SettingsOption(
      'visualizer',
      .beta,
      (t) => t.audioVisualizer,
      find: (t) => t.kwVisualizer,
      available: () => Features.audioVisualizer,
    ),
    SettingsOption(
      'visualizerStyle',
      .beta,
      (t) => t.visualizerStyle,
      find: (t) => t.kwVisualizer,
      parent: 'visualizer',
      available: () => Features.audioVisualizer,
    ),
    SettingsOption(
      'visualizerRadius',
      .beta,
      (t) => t.radiusMovement,
      find: (t) => t.kwVisualizer,
      parent: 'visualizerStyle',
      available: () => Features.audioVisualizer,
    ),
    SettingsOption(
      'visualizerThickness',
      .beta,
      (t) => t.lineThickness,
      find: (t) => t.kwVisualizer,
      parent: 'visualizerStyle',
      available: () => Features.audioVisualizer,
    ),
    SettingsOption(
      'albumHeader',
      .layout,
      (t) => t.albumPlaylistTop,
      subtitle: (t) => t.albumPlaylistTopSubtitle,
      find: (t) => t.kwAlbumHeader,
    ),
    SettingsOption(
      'playingRow',
      .layout,
      (t) => t.songThatIsPlaying,
      subtitle: (t) => t.songThatIsPlayingSubtitle,
      find: (t) => t.kwPlayingRow,
    ),
    SettingsOption(
      'homeSections',
      .layout,
      (t) => t.homeSectionsOption,
      subtitle: (t) => t.dragToReorderSections,
      find: (t) => t.kwHomeSections,
      locate: (t) => t.dragToReorderSections,
    ),
    SettingsOption('homeStyle', .layout, (t) => t.homeStyle, find: (t) => t.kwHomeSections),
    SettingsOption('showHomeToolbar', .layout, (t) => t.showHomeToolbar),
    SettingsOption('startupTab', .layout, (t) => t.startupTab, available: () => Features.phoneLayout),
    SettingsOption('swipeDistance', .layout, (t) => t.swipeDistance, available: () => Features.phoneLayout),
    SettingsOption('defaultLibraryFilter', .library, (t) => t.defaultLibraryFilter),
    SettingsOption('playlistSearch', .library, (t) => t.playlistSearch),
    SettingsOption('recentPlaylistPicker', .library, (t) => t.recentPlaylistPicker),
    SettingsOption('undoRemoval', .library, (t) => t.undoRemoval),
    SettingsOption('resumeLongTracks', .library, (t) => t.resumeLongTracks),
    SettingsOption(
      'playlistDownloadStatus',
      .library,
      (t) => t.playlistDownloadStatus,
      available: () => Features.downloads,
    ),
    SettingsOption('jumpToPlaying', .library, (t) => t.jumpToPlaying),
    SettingsOption('copyLyricsLines', .library, (t) => t.copyLyricsLines),
    SettingsOption('hideRecommendations', .library, (t) => t.hideRecommendations),
    SettingsOption('likedVisibility', .library, (t) => t.likedMusic),
    SettingsOption('downloadedVisibility', .library, (t) => t.downloaded),
    SettingsOption('topVisibility', .library, (t) => t.mostPlayed),
    SettingsOption('varispeed', .dsp, (t) => t.varispeed, available: _native),
    SettingsOption(
      'miniPlayer',
      .layout,
      (t) => t.miniPlayer,
      subtitle: (t) => t.miniPlayerSubtitle,
      find: (t) => t.kwMiniPlayer,
      available: () => Features.phoneLayout,
    ),
    SettingsOption(
      'tabBar',
      .layout,
      (t) => t.tabBarOnPhones,
      subtitle: (t) => t.tabBarOnPhonesSubtitle,
      find: (t) => t.kwTabBar,
      available: () => Features.phoneLayout,
    ),
    SettingsOption('hidePhoneNavLabels', .layout, (t) => t.hidePhoneNavLabels, available: () => Features.phoneLayout),
    SettingsOption(
      'notchNotificationsOnly',
      .layout,
      (t) => t.notchNotificationsOnly,
      subtitle: (t) => t.notchNotificationsOnlySubtitle,
      available: () => Features.phoneLayout,
    ),
    SettingsOption(
      'notchLyrics',
      .layout,
      (t) => t.notchLyrics,
      subtitle: (t) => t.notchLyricsSubtitle,
      available: () => Features.phoneLayout,
    ),
    SettingsOption(
      'keepPhoneNavOpen',
      .layout,
      (t) => t.keepPhoneNavOpen,
      available: () => Features.phoneLayout,
      parent: 'tabBar',
    ),
    SettingsOption(
      'desktopLayout',
      .layout,
      (t) => t.desktopLayout,
      subtitle: (t) => t.desktopLayoutHint,
      available: () => Features.desktopLayout,
    ),
    SettingsOption(
      'fullHeightRail',
      .layout,
      (t) => t.fullHeightRail,
      subtitle: (t) => t.fullHeightRailHint,
      available: () => Features.desktopLayout,
    ),
    SettingsOption(
      'centeredSearch',
      .layout,
      (t) => t.centeredSearch,
      subtitle: (t) => t.centeredSearchHint,
      available: () => Features.desktopLayout,
    ),
    SettingsOption('coverGlass', .layout, (t) => t.coverGlass, subtitle: (t) => t.coverGlassHint),
    SettingsOption(
      'glassBackground',
      .layout,
      (t) => t.glassBackground,
      subtitle: (t) => t.glassBackgroundHint,
      available: () => LayoutPrefs.instance.coverGlass,
      parent: 'coverGlass',
    ),
    SettingsOption(
      'glassBlur',
      .layout,
      (t) => t.glassBlur,
      subtitle: (t) => t.glassBlurHint,
      available: () => LayoutPrefs.instance.coverGlass,
      parent: 'coverGlass',
    ),
    SettingsOption('greetingChip', .layout, (t) => t.greetingChip, subtitle: (t) => t.greetingChipHint),
    SettingsOption('sectionIcons', .layout, (t) => t.sectionIcons, subtitle: (t) => t.sectionIconsHint),
    SettingsOption(
      'detailedQuickAccess',
      .layout,
      (t) => t.detailedQuickAccess,
      subtitle: (t) => t.detailedQuickAccessHint,
    ),
    SettingsOption(
      'desktopSidebarStyle',
      .layout,
      (t) => t.desktopSidebarStyle,
      subtitle: (t) => t.desktopSidebarStyleHint,
      available: () => Features.desktopLayout,
    ),
    SettingsOption(
      'desktopBar',
      .layout,
      (t) => t.desktopPlayerBar,
      subtitle: (t) => t.desktopPlayerBarSubtitle,
      find: (t) => t.kwDesktopBar,
      available: () => Features.desktopLayout,
    ),
    SettingsOption(
      'desktopMini',
      .layout,
      (t) => t.desktopMiniPlayer,
      subtitle: (t) => t.desktopMiniPlayerSubtitle,
      find: (t) => t.kwDesktopMini,
      available: () => Features.miniPlayer,
    ),
    for (final (id, title, subtitle)
        in <(String, String Function(AppLocalizations), String Function(AppLocalizations)?)>[
          ('islandPlacement', (t) => t.islandPlacement, (t) => t.islandPlacementSubtitle),
          ('islandBars', (t) => t.islandBars, (t) => t.islandBarsSubtitle),
          ('islandOpen', (t) => t.islandOpens, null),
          ('islandWidth', (t) => t.islandWidth, null),
          ('islandColor', (t) => t.islandColor, null),
          ('miniOnTop', (t) => t.miniOnTop, (t) => t.miniOnTopSubtitle),
          ('miniVolume', (t) => t.miniShowVolume, (t) => t.miniShows),
          ('miniShuffleRepeat', (t) => t.miniShowShuffleRepeat, (t) => t.miniShows),
          ('miniQuality', (t) => t.miniShowQuality, (t) => t.miniShows),
        ])
      SettingsOption(
        id,
        .layout,
        title,
        subtitle: subtitle,
        find: (t) => t.kwDesktopMini,
        available: () => Features.miniPlayer,
      ),
    SettingsOption('corners', .layout, (t) => t.corners, subtitle: (t) => t.cornersSubtitle, find: (t) => t.kwCorners),
    SettingsOption('icons', .layout, (t) => t.iconTheme, subtitle: (t) => t.iconThemeSubtitle),
    SettingsOption('density', .layout, (t) => t.spacing, subtitle: (t) => t.spacingSubtitle, find: (t) => t.kwDensity),
    SettingsOption(
      'coverSize',
      .layout,
      (t) => t.coverSizeInGrids,
      subtitle: (t) => t.coverSizeInGridsSubtitle,
      find: (t) => t.kwCoverSize,
    ),
    SettingsOption(
      'pageMotion',
      .layout,
      (t) => t.transitionStyle,
      subtitle: (t) => t.transitionStyleSubtitle,
      find: (t) => t.kwMotion,
    ),
    SettingsOption(
      'pageSpeed',
      .layout,
      (t) => t.transitionSpeed,
      subtitle: (t) => t.transitionSpeedSubtitle,
      find: (t) => t.kwMotion,
    ),
    SettingsOption(
      'motion',
      .layout,
      (t) => t.animations,
      subtitle: (t) => t.animationsSubtitle,
      find: (t) => t.kwMotion,
    ),
    SettingsOption(
      'windowButtons',
      .layout,
      (t) => t.windowButtons,
      subtitle: (t) => t.windowButtonsSubtitle,
      find: (t) => t.kwWindowButtons,
      available: () => hasNativeWindow && !Host.isMacOS,
    ),
    // Riflay Connect
    SettingsOption(
      'connect',
      .connect,
      (t) => t.connectTitle,
      subtitle: (t) => t.connectSummary,
      find: (t) => t.kwConnect,
    ),
    SettingsOption(
      'connectAllow',
      .connect,
      (t) => t.connectAllow,
      subtitle: (t) => t.connectAllowSubtitle,
      find: (t) => t.kwConnect,
      available: () => Features.connectHost,
    ),
    SettingsOption('connectControl', .connect, (t) => t.connectControlTitle, find: (t) => t.kwConnect),
    SettingsOption(
      'connectShare',
      .connect,
      (t) => t.connectShareTitle,
      subtitle: (t) => t.connectShareSummary,
      find: (t) => t.kwConnectShare,
    ),
    // Performance & power
    SettingsOption('performance', .power, (t) => t.performance, find: (t) => t.kwPerformance),
    SettingsOption('startOnStartup', .power, (t) => t.startOnStartup, available: () => LaunchAtStartup.supported),
    SettingsOption(
      'deviceSetup',
      .power,
      (t) => t.deviceSetupAgain,
      subtitle: (t) => t.deviceSetupAgainNote,
      find: (t) => t.kwPerformance,
      available: () => DeviceSetup.offered,
    ),
    SettingsOption('keepScreenOn', .power, (t) => t.keepScreenOn, find: (t) => t.kwScreen, available: _awake),
    SettingsOption(
      'dontSleep',
      .power,
      (t) => t.dontSleepWhilePlaying,
      subtitle: (t) => t.dontSleepSubtitle,
      find: (t) => t.kwSleep,
      available: () => _awake() && StayAwake.isDesktop,
    ),
    SettingsOption(
      'closeToTray',
      .power,
      (t) => t.closeWindow,
      subtitle: (t) => t.closeToTraySubtitle,
      find: (t) => t.kwTray,
      available: () => _awake() && SystemTray.offered,
    ),
    SettingsOption(
      'closeToTrayMinimize',
      .power,
      (t) => t.closeToTray,
      find: (t) => t.kwTray,
      available: () => _awake() && SystemTray.offered,
    ),
    SettingsOption(
      'closeToTrayQuit',
      .power,
      (t) => t.quitRiflay,
      find: (t) => t.kwTray,
      available: () => _awake() && SystemTray.offered,
    ),
    SettingsOption(
      'keepPlayingScreenOff',
      .power,
      (t) => t.keepPlayingScreenOff,
      find: (t) => t.kwBattery,
      available: () => _awake() && BatteryExemption.supported,
    ),
    // Library & downloads
    SettingsOption(
      'libraryImportPlaylist',
      .library,
      (t) => t.importPlaylist,
      available: () => Features.playlistImport,
    ),
    SettingsOption(
      'libraryImportPlaylistFile',
      .library,
      (t) => t.importPlaylistFile,
      available: () => Features.playlistFileImport,
    ),
    SettingsOption('librarySpotify', .library, (t) => t.spotifyLibrary, available: () => Features.playlistImport),
    SettingsOption('libraryAddSongs', .library, (t) => t.addSongs),
    SettingsOption('libraryImportYouTube', .library, (t) => t.importFromYouTube),
    SettingsOption('keepLibrary', .library, (t) => t.keepLibraryUpToDate, find: (t) => t.kwMusicFolders),
    SettingsOption('autoScanChosenOnly', .library, (t) => t.autoScanChosenOnly, find: (t) => t.kwMusicFolders),
    SettingsOption('checkNow', .library, (t) => t.checkNow, find: (t) => t.kwMusicFolders),
    SettingsOption(
      'duplicates',
      .library,
      (t) => t.findDuplicates,
      subtitle: (t) => t.findDuplicatesSubtitle,
      find: (t) => t.kwDuplicates,
    ),
    SettingsOption('downloadSource', .downloads, (t) => t.downloadSource),
    SettingsOption('autoDownloadLiked', .downloads, (t) => t.autoDownloadLiked),
    SettingsOption(
      'catalogueDownloader',
      .downloads,
      (t) => t.catalogueDownloader,
      available: () => Spotiflac.instance.downloadProviders.isNotEmpty,
    ),
    SettingsOption('saveAs', .downloads, (t) => t.saveAs, find: (t) => t.kwDownloadFormat),
    SettingsOption('videoFormat', .downloads, (t) => t.videoFormat, find: (t) => t.kwDownloadFormat, parent: 'saveAs'),
    SettingsOption('format', .downloads, (t) => t.format, find: (t) => t.kwDownloadFormat),
    SettingsOption(
      'bitDepth',
      .downloads,
      (t) => t.bitDepthSampleRate,
      find: (t) => t.kwDownloadQuality,
      parent: 'format',
    ),
    SettingsOption('bitrate', .downloads, (t) => t.bitrate, find: (t) => t.kwDownloadQuality, parent: 'format'),
    SettingsOption(
      'askEveryTime',
      .downloads,
      (t) => t.askEveryTime,
      subtitle: (t) => t.askEveryTimeSubtitle,
      find: (t) => t.kwDownloadFormat,
    ),
    SettingsOption(
      'mobileData',
      .downloads,
      (t) => t.downloadOverMobile,
      find: (t) => t.kwMobileData,
      available: () => Host.isAndroid || Host.isIOS,
    ),
    SettingsOption('downloadsFolder', .downloads, (t) => t.downloadsFolder, find: (t) => t.kwDownloadsFolder),
    SettingsOption('ytDlp', .downloads, (t) => t.ytDlp, find: (t) => t.kwYtDlp, available: () => YtDlp.supported),
    SettingsOption('seekStep', .playback, (t) => t.seekStep, find: (t) => '${t.scSeekForward} ${t.scSeekBackward}'),
    SettingsOption('streamQuality', .playback, (t) => t.streamQuality),
    SettingsOption('streamSaver', .playback, (t) => t.streamSaver),
    SettingsOption('offlinePrep', .playback, (t) => t.offlinePrep),
    SettingsOption('dataUsageThisMonth', .playback, (t) => t.dataUsageThisMonth),
    SettingsOption('playbackProblems', .playback, (t) => t.playbackProblems),
    SettingsOption('hearingDose', .playback, (t) => t.hearingDose, available: () => Host.isAndroid),
    SettingsOption('keepHistoryFor', .history, (t) => t.keepHistoryFor),
    SettingsOption('privateSession', .history, (t) => t.privateSession, subtitle: (t) => t.privateSessionHint),
    SettingsOption(
      'keepHistory',
      .history,
      (t) => t.keepHistory,
      subtitle: (t) => t.keepHistorySubtitle,
      find: (t) => t.kwHistory,
    ),
    SettingsOption(
      'wrapNotification',
      .history,
      (t) => t.wrapNotification,
      subtitle: (t) => t.wrapNotificationSubtitle,
      find: (t) => t.kwWrap,
      available: () => Features.systemNotifications,
    ),
    SettingsOption(
      'streakReminder',
      .history,
      (t) => t.streakReminder,
      subtitle: (t) => t.streakReminderSubtitle,
      available: () => Features.systemNotifications,
    ),
    SettingsOption(
      'streakReminderTime',
      .history,
      (t) => t.streakReminderTime,
      parent: 'streakReminder',
      available: () => Features.systemNotifications,
    ),
    SettingsOption(
      'listeningStats',
      .history,
      (t) => t.yourListeningStats,
      subtitle: (t) => t.yourListeningStatsSubtitle,
      find: (t) => t.kwWrap,
    ),
    SettingsOption('clearHistory', .history, (t) => t.clearHistory, find: (t) => t.kwHistory),
    SettingsOption(
      'saveBackup',
      .backup,
      (t) => t.saveABackup,
      subtitle: (t) => t.saveABackupSubtitle,
      find: (t) => t.kwBackup,
    ),
    SettingsOption(
      'restoreBackup',
      .backup,
      (t) => t.restoreABackup,
      subtitle: (t) => t.restoreABackupSubtitle,
      find: (t) => t.kwBackup,
    ),
    // Accounts & services
    SettingsOption(
      'youtubeMusic',
      .account,
      (t) => t.topicAccount,
      subtitle: (t) => t.topicAccountSummary,
      find: (t) => t.kwYoutubeAccount,
      locate: (t) => t.signInWithGoogle,
    ),
    SettingsOption(
      'ytHistory',
      .account,
      (t) => t.addToYtHistory,
      subtitle: (t) => t.addToYtHistorySubtitle,
      find: (t) => t.kwYoutubeAccount,
      parent: 'youtubeMusic',
    ),
    SettingsOption(
      'scrobbling',
      .scrobbling,
      (t) => t.topicScrobbling,
      subtitle: (t) => t.topicScrobblingSummary,
      find: (t) => t.kwScrobbling,
      locate: (t) => t.scrobbleBody,
    ),
    SettingsOption(
      'musixmatch',
      .lyrics,
      (t) => t.musixmatchLyrics,
      subtitle: (t) => t.musixmatchLyricsSubtitle,
      find: (t) => t.kwLyricsServices,
    ),
    SettingsOption(
      'discord',
      .integrations,
      (t) => t.discordRichPresence,
      subtitle: (t) => t.discordRichPresenceSubtitle,
      find: (t) => t.kwDiscord,
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordCover',
      .integrations,
      (t) => t.discordSongCover,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordTime',
      .integrations,
      (t) => t.discordTime,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordSongInList',
      .integrations,
      (t) => t.discordSongInList,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordListenButton',
      .integrations,
      (t) => t.discordListenButton,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordAppButton',
      .integrations,
      (t) => t.discordAppButton,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordWhilePaused',
      .integrations,
      (t) => t.discordWhilePaused,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordQuality',
      .integrations,
      (t) => t.discordShowQuality,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption(
      'discordShowWhenIdle',
      .integrations,
      (t) => t.discordShowWhenIdle,
      find: (t) => t.kwDiscord,
      parent: 'discord',
      available: () => DiscordPresence.supported,
    ),
    SettingsOption('betterLyrics', .lyrics, (t) => t.betterLyricsKey, find: (t) => t.kwLyricsServices),
    SettingsOption(
      'sourceSoundcloud',
      .sources,
      (t) => t.sourceInSearch(t.sourceSoundcloud),
      subtitle: (t) => t.sourceSearchToggleSubtitle,
      find: (t) => '${t.kwSources}, soundcloud',
      available: () => Features.soundcloud,
    ),
    SettingsOption(
      'sourceJioSaavn',
      .sources,
      (t) => t.sourceInSearch('JioSaavn'),
      subtitle: (t) => t.jioSaavnHint,
      find: (t) => '${t.kwSources}, jiosaavn',
    ),
    SettingsOption(
      'sourceMonochrome',
      .sources,
      (t) => t.sourceInSearch(t.sourceMonochrome),
      subtitle: (t) => t.sourceSearchToggleSubtitle,
      find: (t) => '${t.kwSources}, monochrome',
    ),
    SettingsOption(
      'smartMerge',
      .sources,
      (t) => t.smartMerge,
      subtitle: (t) => t.smartMergeSubtitle,
      available: () => Features.smartMerge,
      find: (t) => '${t.kwSources}, youtube music',
    ),
    SettingsOption(
      'smartMergeToday',
      .sources,
      (t) => t.smartMergeToday,
      // Shown once Smart merge is on (off by default).
      parent: 'smartMerge',
      available: () => Features.smartMerge,
      find: (t) => '${t.smartMerge}, ${t.kwSources}',
    ),
    SettingsOption(
      'smartMergeCache',
      .storage,
      (t) => t.smartMergeCache,
      subtitle: (t) => t.smartMergeCacheSubtitle(''),
      available: () => Features.smartMerge,
      find: (t) => '${t.smartMerge}, cache, ${t.kwSources}',
    ),
    SettingsOption(
      'networkProxy',
      .sources,
      (t) => t.networkProxy,
      subtitle: (t) => t.networkProxyAbout,
      find: (t) => '${t.networkProxyAddress}, ${t.networkProxyBypass}, HTTP, proxy, network',
      available: () => Features.networkProxy,
    ),
    SettingsOption(
      'spotiflac',
      .sources,
      (t) => t.spotiflacExtensions,
      subtitle: (t) => t.spotiflacAbout,
      find: (_) => 'spotiflac, sflx, plugin, extension, repository',
      available: () => Spotiflac.supported,
    ),
    // About
    SettingsOption(
      'updates',
      .about,
      (t) => t.checkForUpdates,
      find: (t) => t.kwUpdates,
      available: () => Features.appUpdates,
    ),
    SettingsOption(
      'deleteExecutables',
      .about,
      (t) => t.deleteExecutables,
      subtitle: (t) => t.downloadedToolsSubtitle,
      find: (t) => t.kwYtDlp,
      available: () => Features.downloadedTools,
    ),
    SettingsOption('clearCache', .storage, (t) => t.clearCache, find: (t) => t.kwClearCache, available: () => !kIsWeb),
    SettingsOption(
      'cleanUpData',
      .storage,
      (t) => t.cleanUpData,
      subtitle: (t) => t.cleanUpDataSubtitle,
      find: (t) => t.kwCleanUpData,
      available: () => !kIsWeb,
    ),
    SettingsOption(
      'deviceProfiles',
      .output,
      (t) => t.deviceProfilesTitle,
      subtitle: (t) => t.deviceProfilesSubtitle,
      available: () => AudioEngine.hasOutputChoice,
    ),
    SettingsOption(
      'replayGainScanner',
      .library,
      (t) => t.replayGainScannerTitle,
      subtitle: (t) => t.replayGainScannerSummary,
      available: () => Features.downloadedTools,
    ),
    SettingsOption('subsonic', .sources, (t) => t.subsonicTitle, subtitle: (t) => t.subsonicSubtitle),
    SettingsOption('jellyfin', .sources, (t) => t.jellyfinTitle, subtitle: (t) => t.jellyfinSubtitle),
    SettingsOption('internetRadio', .sources, (t) => t.internetRadioTitle, subtitle: (t) => t.internetRadioSubtitle),
    SettingsOption(
      'customSmartPlaylists',
      .library,
      (t) => t.customSmartPlaylistsTitle,
      subtitle: (t) => t.customSmartPlaylistsSubtitle,
    ),
    SettingsOption(
      'batchLyrics',
      .library,
      (t) => t.batchLyricsTitle,
      subtitle: (t) => t.batchLyricsSubtitle,
      available: () => Features.localLibrary,
    ),
    SettingsOption(
      'libraryTools',
      .library,
      (t) => t.libraryToolsTitle,
      subtitle: (t) => t.exportPlaylistSubtitle,
      available: () => Features.localLibrary,
    ),
    SettingsOption(
      'autoSync',
      .backup,
      (t) => t.autoSyncTitle,
      subtitle: (t) => t.autoSyncSubtitle,
      available: () => Features.backup,
    ),
    SettingsOption(
      'musicAlarm',
      .musicAlarm,
      (t) => t.musicAlarmTitle,
      subtitle: (t) => t.musicAlarmSummary,
      find: (t) => '${t.musicAlarmRepeat}, ${t.musicAlarmSound}, ${t.musicAlarmAdd}, alarm, wake, bangun',
    ),
    SettingsOption(
      'androidAuto',
      .androidAuto,
      (t) => t.carModeTitle,
      subtitle: (t) => t.androidAutoSummary,
      find: (t) => '${t.androidAutoTitle}, car, driving, mobil',
    ),
    SettingsOption(
      'androidAutoStatus',
      .androidAuto,
      (t) => t.androidAutoStatusTitle,
      subtitle: (t) => t.androidAutoStatusReady,
      find: (t) => t.androidAutoTitle,
    ),
    SettingsOption(
      'androidAutoBrowse',
      .androidAuto,
      (t) => t.androidAutoBrowseTitle,
      subtitle: (t) => t.androidAutoBrowseSubtitle,
      find: (t) => t.androidAutoTitle,
    ),
    SettingsOption(
      'androidAutoVoice',
      .androidAuto,
      (t) => t.androidAutoVoiceTitle,
      subtitle: (t) => t.androidAutoVoiceSubtitle,
      find: (t) => t.androidAutoTitle,
    ),
    SettingsOption(
      'updateReminder',
      .about,
      (t) => t.updateReminderTitle,
      subtitle: (t) => t.updateReminderSubtitle,
      available: () => Features.appUpdates,
    ),
    SettingsOption('version', .about, (t) => t.version, find: (t) => t.kwVersion),
    SettingsOption('commandLine', .about, (t) => t.commandLine),
    SettingsOption('onboardingGuide', .about, (t) => t.onboardingGuide, subtitle: (t) => t.onboardingReplayHint),
    SettingsOption('whatsNew', .about, (t) => t.whatsNew, find: (t) => t.kwVersion),
    SettingsOption('reportProblem', .about, (t) => t.reportProblem, find: (t) => t.kwVersion),
    SettingsOption('supportArtists', .about, (t) => t.supportArtists, find: (t) => t.kwVersion),
    SettingsOption('supportRiflay', .about, (t) => t.supportRiflay, find: (t) => t.kwVersion),
    SettingsOption('sourceCode', .about, (t) => t.sourceCode, find: (t) => t.kwVersion),
    SettingsOption('licence', .about, (t) => t.licence, find: (t) => t.kwVersion),
    SettingsOption('licences', .about, (t) => t.openSourceLicences, find: (t) => t.kwVersion),
  ];
}

/// One search result: the option, and how well it matched.
typedef SettingsHit = ({SettingsOption option, int score});

/// Lower case, without the accents a person may leave out ("Rosé", "café").
String _fold(String s) {
  const from = 'àáâäãåèéêëìíîïòóôöõùúûüñç', to = 'aaaaaaeeeeiiiiooooouuuunc';
  final lower = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString();
}

/// Every language, looked up once: an option is found by its words in any of them (an Indonesian speaker typing
/// "equalizer", a Japanese one typing "lyrics").
final _languages = [for (final l in AppLocalizations.supportedLocales) lookupAppLocalizations(l)];

/// The options whose words match [query], best first: the title in the language shown, then the other words for
/// it, the line under it and the page it is on, then the same in the other languages.
List<SettingsOption> searchSettings(String query) {
  final words = _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];
  final whole = words.join(' ');
  final shown = tr;
  final hits = <SettingsHit>[];
  for (final o in SettingsOptions.all) {
    if (!o.offered) continue;
    var best = 0;
    for (final t in [
      shown,
      for (final l in _languages)
        if (l.localeName != shown.localeName) l,
    ]) {
      // The language shown counts for more than another.
      final weight = identical(t, shown) ? 2 : 1;
      final title = _fold(o.title(t));
      final rest = _fold([o.find?.call(t), o.subtitle?.call(t), o.place.topic?.label].nonNulls.join(' '));
      final int score;
      if (title.startsWith(whole)) {
        score = 50;
      } else if (title.contains(whole)) {
        score = 40;
      } else if (words.every(title.contains)) {
        score = 30;
      } else if (words.every((w) => title.contains(w) || rest.contains(w))) {
        score = 10;
      } else {
        continue;
      }
      if (score * weight > best) best = score * weight;
    }
    if (best > 0) hits.add((option: o, score: best));
  }
  // Stable: equal scores keep the pages' order.
  final ranked = [for (final (i, h) in hits.indexed) (i, h)]
    ..sort((a, b) => b.$2.score != a.$2.score ? b.$2.score - a.$2.score : a.$1 - b.$1);
  return [for (final (_, h) in ranked) h.option];
}
