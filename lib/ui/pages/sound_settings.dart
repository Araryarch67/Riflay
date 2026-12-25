import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/host.dart';
import '../../services/audio_analysis.dart';
import '../../services/audio_engine.dart';
import '../../services/beta_features.dart';
import '../../services/carla_locator.dart';
import '../../services/crossfade.dart';
import '../../services/data_usage.dart';
import '../../services/offline_prep.dart';
import '../../services/playback_log.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../../services/recommendation_engine.dart';
import '../../services/sources/music_sources.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/menus.dart';
import '../widgets/device_profiles_sheet.dart';
import '../widgets/signal_path.dart';
import '../widgets/visual_setting_card.dart' show FourPetalBadge;
import 'equalizer_page.dart';
import 'abx_test_page.dart';
import 'lossless_check_page.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart' show formatBytes;
import '../../services/hearing_dose.dart';
import '../widgets/smooth_scroll.dart';

/// What [PlaybackLog] kept: when, which song, and why it stalled or was tried again; newest first.
class PlaybackProblemsDialog extends StatelessWidget {
  const PlaybackProblemsDialog({super.key, required this.controller});
  final PlayerController controller;

  static String reason(PlaybackProblem p) => switch (p) {
    PlaybackProblem.linkRefused => tr.problemLinkRefused,
    PlaybackProblem.serverBusy => tr.problemServerBusy,
    PlaybackProblem.noData => tr.problemNoData,
    PlaybackProblem.retried => tr.problemRetried,
    PlaybackProblem.reopened => tr.problemReopened,
    PlaybackProblem.gaveUp => tr.problemGaveUp,
  };

  @override
  Widget build(BuildContext context) {
    final entries = PlaybackLog.instance.entries;
    final songs = {for (final t in controller.queue) ?t.videoId: t.title};
    String two(int n) => n.toString().padLeft(2, '0');
    return AppDialog(
      title: Text(tr.playbackProblems),
      content: SizedBox(
        width: 420,
        child: entries.isEmpty
            ? Text(tr.playbackProblemsNone)
            : SmoothWheel(
                builder: (_, wheel) => ListView(
                  controller: wheel,
                  shrinkWrap: true,
                  children: [
                    for (final e in entries)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Text('${two(e.at.hour)}:${two(e.at.minute)}:${two(e.at.second)}'),
                        title: Text(songs[e.song] ?? e.song, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(reason(e.problem)),
                      ),
                  ],
                ),
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.close))],
    );
  }
}

/// Settings > Sound > Playback: queue behavior and track changes (gapless, crossfade).
class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({super.key});

  /// Once autoplay has data from both orders, how often each got skipped.
  static String _autoplaySubtitle() {
    final engine = RecommendationEngine.instance;
    final riflay = engine.armStats(control: false);
    final youtube = engine.armStats(control: true);
    if (riflay.plays == 0 || youtube.plays == 0) return tr.autoplayKeepGoing;
    int pct(({int plays, int skips, int engaged}) s) => (100 * s.skips / s.plays).round();
    return '${tr.autoplayKeepGoing}\n${tr.autoplaySkipRates(pct(riflay), riflay.plays, pct(youtube), youtube.plays)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        c.audio,
        MusicSources.instance,
        DataUsage.instance,
        OfflinePrep.instance,
        PlaybackLog.instance,
        HearingDose.instance,
      ]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsSection(
            title: 'Streaming & Bandwidth',
            icon: Icons.wifi_tethering_rounded,
            child: SettingsCard(
              children: [
                SettingTile(
                  icon: Icons.high_quality,
                  title: Text(tr.streamQuality),
                  control: OptionPicker<int>(
                    value: MusicSources.instance.audioCap,
                    options: [
                      (0, tr.adaptive),
                      for (final n in [64, 128, 256]) (n, '≤ $n kbps'),
                    ],
                    onChanged: MusicSources.instance.dataSaver ? null : MusicSources.instance.setAudioCap,
                  ),
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.data_saver_on),
                  title: Text(tr.streamSaver),
                  value: MusicSources.instance.dataSaver,
                  onChanged: MusicSources.instance.setDataSaver,
                ),
                if (!kIsWeb)
                  SwitchListTile(
                    secondary: const AppIcon(Icons.offline_pin_outlined),
                    title: Text(tr.offlinePrep),
                    subtitle: Text(tr.offlinePrepHint, style: muted),
                    value: OfflinePrep.instance.enabled,
                    onChanged: OfflinePrep.instance.setEnabled,
                  ),
                ListTile(
                  key: const ValueKey('playback-problems'),
                  leading: const AppIcon(Icons.report_gmailerrorred_rounded),
                  title: Text(tr.playbackProblems),
                  subtitle: Text(tr.playbackProblemsCount(PlaybackLog.instance.entries.length), style: muted),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => PlaybackProblemsDialog(controller: c),
                  ),
                ),
                if (!kIsWeb)
                  ListTile(
                    leading: const AppIcon(Icons.data_usage_rounded),
                    title: Text(tr.dataUsageThisMonth),
                    subtitle: Text(
                      tr.dataUsageLine(
                        formatBytes(DataUsage.instance.cellular),
                        formatBytes(DataUsage.instance.wifi),
                        formatBytes(DataUsage.instance.saved),
                      ),
                      style: muted,
                    ),
                  ),
                if (Host.isAndroid)
                  SwitchListTile(
                    key: const ValueKey('hearing-dose'),
                    secondary: const AppIcon(Icons.hearing_rounded),
                    title: Text(tr.hearingDose),
                    subtitle: Text(tr.hearingDoseLine((HearingDose.instance.dose * 100).round()), style: muted),
                    value: HearingDose.instance.enabled,
                    onChanged: HearingDose.instance.setEnabled,
                  ),
              ],
            ),
          ),
          SettingsSection(
            title: 'Queue & Controls',
            icon: Icons.queue_music_rounded,
            child: SettingsCard(
              children: [
                SwitchListTile(
                  secondary: const AppIcon(Icons.radio_rounded),
                  title: Text(tr.autoplay),
                  subtitle: Text(_autoplaySubtitle()),
                  value: c.autoplay,
                  onChanged: c.setAutoplay,
                ),
                SwitchListTile(
                  secondary: const AppIcon(Icons.mic_off_rounded),
                  title: Text(tr.skipInstrumentals),
                  subtitle: Text(tr.skipInstrumentalsSubtitle, style: muted),
                  value: c.skipInstrumentals,
                  onChanged: c.setSkipInstrumentals,
                ),
                SettingTile(
                  icon: Icons.fast_forward_rounded,
                  title: Text(tr.seekStep),
                  subtitle: Text(tr.seekStepHint, style: muted),
                  control: OptionPicker<int>(
                    value: c.seekStepSeconds,
                    options: [
                      for (final step in PlayerController.seekSteps)
                        (step, step == 0 ? tr.off : tr.seekStepSeconds(step)),
                    ],
                    onChanged: c.setSeekStepSeconds,
                  ),
                ),
              ],
            ),
          ),
          SettingsSection(
            title: 'Track Transitions',
            icon: Icons.compare_arrows_rounded,
            child: SettingsCard(
              children: [
                SwitchListTile(
                  secondary: const AppIcon(Icons.graphic_eq_rounded),
                  title: Text(tr.fadeOnPause),
                  subtitle: Text(c.audio.bitPerfect ? tr.offWhileBitPerfect : tr.fadeOnPauseSubtitle, style: muted),
                  value: c.fadeOnPause && !c.audio.bitPerfect,
                  onChanged: c.audio.bitPerfect ? null : c.setFadeOnPause,
                ),
                if (c.fadeOnPause && !c.audio.bitPerfect)
                  SettingTile(
                    icon: Icons.timelapse_rounded,
                    title: Text(tr.fadeOnPauseLength),
                    control: SizedBox(
                      width: 220,
                      child: Row(
                        children: [
                          Expanded(
                            child: Slider(
                              value: c.fadeOnPauseMs.toDouble(),
                              min: PlayerController.minFadeOnPauseMs.toDouble(),
                              max: PlayerController.maxFadeOnPauseMs.toDouble(),
                              divisions: 28,
                              label: '${(c.fadeOnPauseMs / 1000).toStringAsFixed(1)} s',
                              onChanged: (v) => c.setFadeOnPauseMs((v / 100).round() * 100),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: Text('${(c.fadeOnPauseMs / 1000).toStringAsFixed(1)} s', style: muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (AudioEngine.supported)
                  SwitchListTile(
                    secondary: const AppIcon(Icons.join_inner_rounded),
                    title: Text(tr.gaplessPlayback),
                    subtitle: Text(tr.gaplessPlaybackSubtitle),
                    value: c.audio.gapless,
                    onChanged: c.audio.setGapless,
                  ),
                if (AudioEngine.hasSkipSilence)
                  SwitchListTile(
                    secondary: const AppIcon(Icons.fast_forward_rounded),
                    title: Text(tr.skipSilence),
                    subtitle: Text(c.audio.bitPerfect ? tr.offWhileBitPerfect : tr.skipSilenceSubtitle),
                    value: c.audio.skipSilence && !c.audio.bitPerfect,
                    onChanged: c.audio.bitPerfect ? null : c.audio.setSkipSilence,
                  ),
                if (AudioEngine.supported) ...[
                  SwitchListTile(
                    secondary: const AppIcon(Icons.compare_arrows_rounded),
                    title: Text(tr.crossfade),
                    subtitle: Text(c.audio.crossfadeBlock ?? tr.crossfadeSubtitle, style: muted),
                    value: c.audio.crossfade,
                    onChanged: c.audio.crossfadeBlock != null ? null : c.audio.setCrossfade,
                  ),
                  if (c.audio.crossfade && c.audio.crossfadeBlock == null) ...[
                    SettingTile(
                      icon: Icons.timelapse_rounded,
                      title: Text(tr.fadeLength),
                      control: SizedBox(
                        width: 220,
                        child: Row(
                          children: [
                            Expanded(
                              child: Slider(
                                value: c.audio.crossfadeSeconds.toDouble(),
                                min: CrossfadeRules.minSeconds.toDouble(),
                                max: CrossfadeRules.maxSeconds.toDouble(),
                                divisions: CrossfadeRules.maxSeconds - CrossfadeRules.minSeconds,
                                label: '${c.audio.crossfadeSeconds} s',
                                onChanged: (v) => c.audio.setCrossfadeSeconds(v.round()),
                              ),
                            ),
                            SizedBox(width: 40, child: Text('${c.audio.crossfadeSeconds} s', style: muted)),
                          ],
                        ),
                      ),
                    ),
                    SwitchListTile(
                      secondary: const AppIcon(Icons.album_outlined),
                      title: Text(tr.skipForAlbums),
                      subtitle: Text(tr.skipForAlbumsSubtitle, style: muted),
                      value: c.audio.crossfadeSkipAlbums,
                      onChanged: c.audio.setCrossfadeSkipAlbums,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings > Sound > Sound effects (DSP): processors, with their parameters.
class DspSettings extends StatelessWidget {
  const DspSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final audio = c.audio;
    final shell = ShellScope.of(context);
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final locked = audio.bitPerfect;
        final monoOn = audio.monoActive;
        final speakersOn = audio.virtualSpeakersActive;
        String lockedNote(String normal) => locked ? tr.offWhileBitPerfect : normal;
        // The web build has the equalizer, crossfeed and mono audio (Web Audio); the rest needs mpv.
        final native = AudioEngine.supported;
        if (!native && !AudioEngine.webEffects) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SettingsSection(
              title: 'Tone & Dynamics',
              icon: Icons.equalizer_rounded,
              child: SettingsCard(
                children: [
                  ListTile(
                    leading: const AppIcon(Icons.equalizer_rounded),
                    title: Text(tr.equalizer),
                    subtitle: Text(
                      lockedNote(
                        audio.eqActive
                            ? eqPresetLabel(audio.eqPreset)
                            : audio.preamp < 0
                            ? '${eqPresetLabel(audio.eqPreset)} (${audio.preamp.toStringAsFixed(1)} dB)'
                            : tr.off,
                      ),
                      style: muted,
                    ),
                    trailing: const AppIcon(Icons.chevron_right_rounded),
                    onTap: () => shell.open(const EqualizerPage()),
                  ),
                  if (native) ...[
                    SettingTile(
                      icon: Icons.graphic_eq_rounded,
                      title: Text(tr.volumeLeveling),
                      subtitle: Text(lockedNote(tr.volumeLevelingSubtitle), style: muted),
                      control: OptionPicker<VolumeLeveling>(
                        value: audio.leveling,
                        onChanged: locked ? null : audio.setLeveling,
                        options: [for (final v in VolumeLeveling.values) (v, v.label)],
                      ),
                    ),
                    if (audio.leveling != VolumeLeveling.off)
                      SettingTile(
                        icon: Icons.volume_up_outlined,
                        title: Text(tr.loudnessTarget),
                        control: OptionPicker<int>(
                          value: audio.levelingTarget,
                          onChanged: locked ? null : audio.setLevelingTarget,
                          options: [
                            for (var lu = -30; lu <= -7; lu++)
                              (lu, '$lu LUFS (${lu - (-18) > 0 ? "+" : ""}${lu + 18} dB)'),
                          ],
                        ),
                      ),
                    if (audio.leveling != VolumeLeveling.off && AudioAnalysis.supported) const _MeasureLoudness(),
                    SwitchListTile(
                      secondary: const AppIcon(Icons.vertical_align_top_rounded),
                      title: Text(tr.truePeakLimiter),
                      subtitle: Text(lockedNote(tr.truePeakLimiterSubtitle), style: muted),
                      value: audio.truePeakLimiter && !locked,
                      onChanged: locked ? null : audio.setTruePeakLimiter,
                    ),
                    SwitchListTile(
                      secondary: const AppIcon(Icons.speed),
                      title: Text(tr.varispeed),
                      value: audio.varispeed,
                      onChanged: locked ? null : audio.setVarispeed,
                    ),
                  ],
                ],
              ),
            ),
            SettingsSection(
              title: 'Spatial & Headphones',
              icon: Icons.headphones_rounded,
              child: SettingsCard(
                children: [
                  if (native) ...[
                    SwitchListTile(
                      secondary: const AppIcon(Icons.spatial_audio_rounded),
                      title: Text(tr.virtualSpeakers),
                      subtitle: Text(lockedNote(monoOn ? tr.offWhileMono : tr.virtualSpeakersSubtitle), style: muted),
                      value: speakersOn,
                      onChanged: locked || monoOn ? null : audio.setVirtualSpeakers,
                    ),
                    if (audio.virtualSpeakers)
                      _DspSlider(
                        title: tr.virtualSpeakerLevel,
                        description: tr.virtualSpeakerLevelBody,
                        value: audio.virtualSpeakerGain,
                        min: -12,
                        max: 6,
                        defaultValue: 0,
                        label: '${audio.virtualSpeakerGain.toStringAsFixed(1)} dB',
                        onChanged: locked || monoOn ? null : audio.setVirtualSpeakerGain,
                      ),
                    if (audio.virtualSpeakers)
                      SwitchListTile(
                        secondary: const AppIcon(Icons.surround_sound_rounded),
                        title: Text(tr.surroundUpmix),
                        subtitle: Text(lockedNote(monoOn ? tr.offWhileMono : tr.surroundUpmixSubtitle), style: muted),
                        value: audio.surroundUpmix && speakersOn,
                        onChanged: locked || monoOn ? null : audio.setSurroundUpmix,
                      ),
                    SwitchListTile(
                      secondary: const AppIcon(Icons.speaker_rounded),
                      title: Text(tr.bassManagement),
                      subtitle: Text(lockedNote(tr.bassManagementSubtitle), style: muted),
                      value: audio.bassManagement && !locked,
                      onChanged: locked ? null : audio.setBassManagement,
                    ),
                    if (audio.bassManagement)
                      _DspSlider(
                        title: tr.bassCrossover,
                        description: tr.bassCrossoverBody,
                        value: audio.bassCrossover,
                        min: AudioEngine.minBassCrossover,
                        max: AudioEngine.maxBassCrossover,
                        defaultValue: AudioEngine.defaultBassCrossover,
                        label: '${audio.bassCrossover.round()} Hz',
                        onChanged: locked ? null : audio.setBassCrossover,
                      ),
                  ],
                  SettingTile(
                    icon: Icons.headphones_rounded,
                    title: Text(tr.headphoneCrossfeed),
                    subtitle: Text(
                      lockedNote(
                        monoOn
                            ? tr.offWhileMono
                            : speakersOn
                            ? tr.crossfeedNotNeeded
                            : tr.crossfeedSubtitle,
                      ),
                      style: muted,
                    ),
                    control: SizedBox(
                      width: 200,
                      child: Row(
                        children: [
                          Expanded(
                            child: Slider(
                              value: audio.crossfeed,
                              divisions: 10,
                              onChanged: locked || monoOn || speakersOn ? null : audio.setCrossfeed,
                            ),
                          ),
                          SizedBox(
                            width: 40,
                            child: Text(
                              audio.crossfeed == 0 ? tr.off : '${(audio.crossfeed * 100).round()}%',
                              style: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (audio.crossfeed > 0)
                    _DspSlider(
                      title: tr.crossfeedSoundstage,
                      description: tr.crossfeedSoundstageBody,
                      value: audio.crossfeedRange,
                      min: 0,
                      max: 1,
                      defaultValue: 0.5,
                      label: '${(audio.crossfeedRange * 100).round()}%',
                      onChanged: locked || monoOn || speakersOn ? null : audio.setCrossfeedRange,
                    ),
                  SettingTile(
                    icon: Icons.hearing_rounded,
                    title: Text(tr.monoAudio),
                    subtitle: Text(lockedNote(tr.monoAudioSubtitle), style: muted),
                    control: OptionPicker<MonoAudio>(
                      value: locked ? MonoAudio.off : audio.mono,
                      onChanged: locked ? null : audio.setMono,
                      options: [for (final m in MonoAudio.values) (m, m.label)],
                    ),
                  ),
                ],
              ),
            ),
            if (native)
              SettingsSection(
                title: 'Room Correction & Plugins',
                icon: Icons.tune_rounded,
                child: SettingsCard(
                  children: [
                    if (AudioEngine.pluginBridge != null)
                      if (AudioEngine.hasPlugins)
                        SettingTile(
                          icon: Icons.extension_outlined,
                          title: Text(tr.audioPlugins),
                          subtitle: Text(locked ? tr.offWhileBitPerfect : tr.audioPluginsSubtitle, style: muted),
                          control: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(onPressed: locked ? null : audio.editPlugins, child: Text(tr.editInCarla)),
                              Switch(value: audio.plugins && !locked, onChanged: locked ? null : audio.setPlugins),
                            ],
                          ),
                        )
                      else
                        SettingTile(
                          icon: Icons.extension_outlined,
                          title: Text(tr.audioPlugins),
                          subtitle: Text(Host.isWindows ? tr.needsCarlaDownload : tr.needsCarlaInstall, style: muted),
                          control: TextButton(
                            onPressed: () => launchUrl(Uri.parse(CarlaLocator.downloadPage)),
                            child: Text(tr.installCarla),
                          ),
                        ),
                    SettingTile(
                      icon: Icons.surround_sound_rounded,
                      title: Text(tr.roomCorrection),
                      subtitle: Text(
                        locked
                            ? tr.offWhileBitPerfect
                            : audio.impulseName == null
                            ? tr.roomCorrectionSubtitle
                            : audio.impulseName!,
                        style: muted,
                      ),
                      control: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: locked ? null : () => AdvancedAudioSettings._pickImpulse(context, audio),
                            child: Text(audio.impulseName == null ? tr.chooseFile : tr.change),
                          ),
                          Switch(
                            value: audio.convolution && !locked,
                            onChanged: locked || audio.impulsePath == null ? null : audio.setConvolution,
                          ),
                        ],
                      ),
                    ),
                    if (audio.impulsePath != null)
                      _DspSlider(
                        title: tr.roomCorrectionHeadroom,
                        description: tr.roomCorrectionHeadroomBody,
                        value: audio.convolutionGain,
                        min: -24,
                        max: 0,
                        defaultValue: 0,
                        label: '${audio.convolutionGain.toStringAsFixed(1)} dB',
                        onChanged: locked || !audio.convolution ? null : audio.setConvolutionGain,
                      ),
                    ListenableBuilder(
                      listenable: c,
                      builder: (context, _) {
                        final hasTrack = c.currentTrack != null;
                        return ListTile(
                          leading: const AppIcon(Icons.account_tree_outlined),
                          title: Text(tr.signalPath),
                          subtitle: Text(hasTrack ? tr.signalPathSubtitle : tr.statsNothingPlaying),
                          trailing: const AppIcon(Icons.chevron_right_rounded),
                          enabled: hasTrack,
                          onTap: hasTrack ? () => showSignalPath(context) : null,
                        );
                      },
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A labeled DSP parameter with its current value and a one-tap default.
class _DspSlider extends StatelessWidget {
  const _DspSlider({
    required this.title,
    required this.description,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.label,
    required this.onChanged,
  });
  final String title;
  final String description;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final String label;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) => SettingTile(
    title: Text(title),
    subtitle: Text(description, style: settingsMuted(context)),
    control: SizedBox(
      width: 280,
      child: Row(
        children: [
          Expanded(
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: max <= 1 ? 20 : ((max - min) * 2).round(),
              label: label,
              semanticFormatterCallback: (_) => label,
              onChanged: onChanged,
            ),
          ),
          SizedBox(width: 64, child: Text(label, textAlign: TextAlign.end)),
          IconButton(
            tooltip: tr.resetNamed(title),
            onPressed: onChanged == null || value == defaultValue ? null : () => onChanged!(defaultValue),
            icon: const AppIcon(Icons.restart_alt_rounded),
          ),
        ],
      ),
    ),
  );
}

/// Settings > Sound > Output & quality: DACs and hi-fi setups, folded until opened.
class AdvancedAudioSettings extends StatefulWidget {
  const AdvancedAudioSettings({super.key});

  static Future<void> _pickImpulse(BuildContext context, AudioEngine audio) async {
    final messenger = ScaffoldMessenger.of(context);
    final file = (await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['wav', 'flac'],
      dialogTitle: tr.chooseImpulse,
    )).firstOrNull;
    final path = file?.path;
    if (file == null || path == null) return;
    try {
      await audio.setImpulse(File(path), name: file.name, into: await getApplicationSupportDirectory());
    } catch (e) {
      debugPrint('Impulse response: $e');
      messenger.showSnackBar(SnackBar(content: Text(tr.couldntUseFile)));
    }
  }

  static const _rates = [44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000];

  @override
  State<AdvancedAudioSettings> createState() => _AdvancedAudioSettingsState();
}

class _AdvancedAudioSettingsState extends State<AdvancedAudioSettings> {
  AudioEngine? _audio;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final audio = PlayerScope.read(context).audio;
    if (identical(_audio, audio)) return;
    _audio = audio;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) audio.refreshDevices();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!AudioEngine.supported) return const SizedBox.shrink();
    final audio = PlayerScope.of(context).audio;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final locked = audio.bitPerfect;
        final dopReady = audio.bitPerfect && audio.bypassesMixer;
        final android = Host.isAndroid;
        final usbName = audio.usb.device?.name;
        // Plugged in, but this phone offers no bit-perfect format for it: say so, rather than "plug in a DAC".
        final pluggedName = audio.usb.plugged?.name;
        return SettingsCard(
          children: [
            if (AudioEngine.hasRoutePicker)
              SettingTile(
                icon: Icons.speaker_rounded,
                title: Text(tr.output),
                subtitle: Text(
                  '${audio.route?.name.isNotEmpty == true ? audio.route!.name : 'iPhone'}'
                  '${audio.route == null ? '' : ' · ${SignalPath.formatRate(audio.route!.rate)}'}. '
                  '${tr.iosOutputNote}',
                  style: muted,
                ),
                control: const RoutePickerButton(),
              ),
            if (AudioEngine.hasOutputChoice)
              SettingTile(
                icon: Icons.speaker_rounded,
                title: Text(tr.outputDevice),
                subtitle: Text(
                  audio.deviceError ?? tr.directDevicesNote,
                  style: audio.deviceError == null
                      ? muted
                      : muted?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
                control: OptionPicker<String>(
                  maxWidth: 200,
                  value: audio.devices.any((d) => d.name == audio.device) ? audio.device : 'auto',
                  onChanged: audio.setDevice,
                  options: [
                    for (final d in audio.devices) (d.name, d.direct ? '${d.description} (direct)' : d.description),
                  ],
                ),
              ),
            if (AudioEngine.hasOutputChoice)
              ListTile(
                leading: const AppIcon(Icons.tune_rounded),
                title: Text(tr.deviceProfilesTitle),
                subtitle: Text(tr.deviceProfilesSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right_rounded),
                onTap: () {
                  final match = audio.devices.where((d) => d.name == audio.device).firstOrNull;
                  showDeviceProfilesSheet(context, currentDeviceName: match?.description);
                },
              ),
            // Android routes media to a plugged-in USB DAC by itself: say which one, no picker.
            if (android && audio.usb.supported)
              ListTile(
                leading: const AppIcon(Icons.speaker_rounded),
                title: Text(tr.outputDevice),
                subtitle: Text(
                  pluggedName == null ? tr.phonesOwnOutput : tr.usbDacNamed(usbName ?? pluggedName),
                  style: muted,
                ),
              ),
            if (audio.hasBitPerfect || android)
              SwitchListTile(
                secondary: const AppIcon(Icons.verified_outlined),
                title: Text(tr.bitPerfectMode),
                subtitle: Text(
                  android
                      ? !audio.usb.supported
                            ? tr.needsAndroid14
                            : usbName == null && pluggedName != null
                            ? (audio.usb.plugged?.bitPerfectReported ?? 0) > 0
                                  ? tr.androidFormatsUnplayable(
                                      pluggedName,
                                      audio.usb.plugged!.bitPerfectReported ?? 0,
                                      audio.usb.plugged!.reported ?? 0,
                                    )
                                  : tr.phoneNoBitPerfect(pluggedName, audio.usb.plugged?.reported ?? 0)
                            : usbName == null
                            ? tr.plugInDacForBitPerfect
                            : tr.bitPerfectAndroid
                      : Host.isMacOS
                      ? tr.bitPerfectMac
                      : AudioEngine.hasExclusiveMode
                      ? tr.bitPerfectWindows
                      : tr.bitPerfectLinux,
                  style: muted,
                ),
                value: audio.bitPerfectWanted,
                onChanged: android && usbName == null ? null : audio.setBitPerfect,
              ),
            if (android) _DirectUsbBeta(audio: audio),
            if (audio.hasBitPerfect)
              SwitchListTile(
                secondary: const AppIcon(Icons.graphic_eq_rounded),
                title: Text(tr.nativeDsd),
                subtitle: Text(
                  dopReady && audio.dopNote != null
                      ? audio.dopNote!
                      : dopReady
                      ? tr.nativeDsdSubtitle
                      : android
                      ? tr.needsBitPerfectAndDac
                      : AudioEngine.hasExclusiveMode
                      ? tr.needsBitPerfectAndExclusive
                      : tr.needsBitPerfect,
                  style: muted,
                ),
                value: audio.nativeDsd && dopReady,
                onChanged: dopReady ? audio.setNativeDsd : null,
              ),
            if (AudioEngine.hasExclusiveMode)
              SwitchListTile(
                secondary: const AppIcon(Icons.lock_outline_rounded),
                title: Text(tr.exclusiveMode),
                subtitle: Text(Host.isMacOS ? tr.exclusiveMac : tr.exclusiveWindows, style: muted),
                value: audio.exclusive,
                onChanged: audio.setExclusive,
              ),
            SwitchListTile(
              secondary: const AppIcon(Icons.settings_input_hdmi_rounded),
              title: Text(tr.passthrough),
              subtitle: Text(tr.passthroughSubtitle, style: muted),
              value: audio.passthroughActive,
              onChanged: audio.directUsbActive ? null : audio.setPassthrough,
            ),
            SettingTile(
              icon: Icons.multiline_chart_rounded,
              title: Text(tr.outputSampleRate),
              subtitle: Text(locked ? tr.followsEachSong : tr.followOrConvert, style: muted),
              control: OptionPicker<int>(
                value: locked ? 0 : audio.outputRate ?? 0,
                onChanged: locked ? null : (v) => audio.setOutputRate(v == 0 ? null : v),
                options: [
                  (0, tr.followTheSong),
                  for (final r in AdvancedAudioSettings._rates) (r, SignalPath.formatRate(r)),
                ],
              ),
            ),
            SwitchListTile(
              secondary: const AppIcon(Icons.high_quality_outlined),
              title: Text(tr.hqResampler),
              subtitle: Text(tr.hqResamplerSubtitle, style: muted),
              value: audio.hqResamplerActive,
              onChanged: locked && audio.bypassesMixer ? null : audio.setHqResampler,
            ),
            SettingTile(
              icon: Icons.grain_rounded,
              title: Text(tr.ditherShape),
              subtitle: Text(tr.ditherShapeSubtitle, style: muted),
              control: OptionPicker<DitherShape>(
                value: audio.dither,
                onChanged: audio.setDither,
                options: [for (final d in DitherShape.values) (d, d.label)],
              ),
            ),
            SettingTile(
              icon: Icons.timer_outlined,
              title: Text(tr.buffer),
              subtitle: Text(tr.bufferSubtitle, style: muted),
              control: OptionPicker<BufferSize>(
                value: audio.buffer,
                onChanged: audio.setBuffer,
                options: [for (final b in BufferSize.values) (b, '${b.label} (${(b.seconds * 1000).round()} ms)')],
              ),
            ),
            ListenableBuilder(
              listenable: PlayerScope.read(context),
              builder: (context, _) {
                final hasTrack = PlayerScope.read(context).currentTrack != null;
                return ListTile(
                  leading: const AppIcon(Icons.account_tree_outlined),
                  title: Text(tr.signalPath),
                  subtitle: Text(hasTrack ? tr.signalPathSubtitleExact : tr.statsNothingPlaying, style: muted),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  enabled: hasTrack,
                  onTap: hasTrack ? () => showSignalPath(context) : null,
                );
              },
            ),
            if (AudioAnalysis.supported) ...[
              ListTile(
                leading: const AppIcon(Icons.verified_outlined),
                title: Text(tr.losslessCheck),
                subtitle: Text(tr.losslessCheckSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right_rounded),
                onTap: () => ShellScope.of(context).open(const LosslessCheckPage()),
              ),
              ListTile(
                leading: const AppIcon(Icons.hearing_rounded),
                title: Text(tr.abxTitle),
                subtitle: Text(tr.abxSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right_rounded),
                onTap: () => ShellScope.of(context).open(const AbxTestPage(), location: 'abx-test'),
              ),
            ],
          ],
        );
      },
    );
  }
}

TextStyle? settingsMuted(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary);

/// The heading over a group of settings, as Material 3 lists label a section: small, in the theme's primary colour.
TextStyle? settingsHeading(BuildContext context) => Theme.of(context).textTheme.labelLarge
    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600, letterSpacing: 0.25);

class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.child, this.trailing, this.subtitle, this.icon});

  final String title;
  final Widget child;

  /// Optional short description shown directly beneath the section heading.
  final String? subtitle;

  /// Optional crisp icon leading the section heading.
  final IconData? icon;

  /// At the end of the heading: the section's own action (Reset, Copy).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final headerText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              AppIcon(icon, size: 14, color: cs.onSurfaceVariant.withValues(alpha: 0.85)),
              const SizedBox(width: 7),
            ],
            Flexible(child: Text(title, style: settingsHeading(context))),
          ],
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Padding(
            padding: EdgeInsets.only(left: icon != null ? 21 : 0),
            child: Text(subtitle!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (trailing == null)
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: headerText)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: headerText),
                  TextButtonTheme(
                    data: TextButtonThemeData(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.standard,
                      ).merge(Theme.of(context).textButtonTheme.style),
                    ),
                    child: trailing!,
                  ),
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// A row's leading icon on a Material 3 Expressive 4-petal flower badge, matching [VisualSettingCard].
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FourPetalBadge(
      icon: icon,
      size: 42,
      backgroundColor: cs.onSurface.withValues(alpha: 0.08),
      borderColor: cs.onSurface.withValues(alpha: 0.09),
      iconColor: cs.onSurface.withValues(alpha: 0.90),
    );
  }
}

/// Rows as a clean, refined Material 3 segmented list: calm neutral or translucent glass surfaces
/// with hairline borders, large outer corners and small inner corners.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final outer = Radius.circular(LayoutPrefs.radius(24));
    final inner = Radius.circular(LayoutPrefs.radius(7));
    final last = children.length - 1;
    final cs = Theme.of(context).colorScheme;
    final isGlass = AppColors.glass;
    final rowBg = isGlass ? cs.surfaceContainerHigh.withValues(alpha: 0.36) : cs.surfaceContainerLow;
    final borderColor = cs.onSurface.withValues(alpha: 0.07);

    return ListTileTheme(
      iconColor: cs.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Column(
        children: [
          for (final (i, row) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 3),
            Container(
              decoration: BoxDecoration(
                color: rowBg,
                borderRadius: BorderRadius.vertical(top: i == 0 ? outer : inner, bottom: i == last ? outer : inner),
                border: Border.all(color: borderColor, width: 0.75),
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                type: MaterialType.transparency,
                // Full width whatever the row; a row narrower than the group stays centred.
                child: Align(heightFactor: 1, child: row),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Apple's route picker (iPhone speaker, Bluetooth, AirPlay, a USB DAC): the system button, tapped as usual.
class RoutePickerButton extends StatelessWidget {
  const RoutePickerButton({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: UiKitView(
      viewType: 'riflay/route-picker',
      creationParamsCodec: const StandardMessageCodec(),
      gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
    ),
  );
}

class SettingTile extends StatefulWidget {
  const SettingTile({super.key, required this.title, this.subtitle, required this.control, this.icon, this.leading});

  final IconData? icon;

  /// Instead of [icon] (e.g. an avatar).
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget control;

  @override
  State<SettingTile> createState() => _SettingTileState();
}

class _SettingTileState extends State<SettingTile> {
  /// A dropdown's menu, so a tap anywhere on the row opens it (where the dropdown is).
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final picker = switch (widget.control) {
      final OptionPicker p => p,
      _ => null,
    };
    final open = picker?.enabled != true ? null : () => _menu.isOpen ? _menu.close() : _menu.open();
    final control = picker?.withController(_menu) ?? widget.control;
    return LayoutBuilder(
      // A dropdown is small enough to sit on the right even on a narrow page; wider controls go under the words.
      builder: (context, constraints) => constraints.maxWidth >= 520 || picker != null
          ? ListTile(
              leading: widget.leading ?? (widget.icon == null ? null : AppIcon(widget.icon)),
              title: widget.title,
              subtitle: widget.subtitle,
              trailing: control,
              onTap: open,
            )
          : ListTile(
              leading: widget.leading ?? (widget.icon == null ? null : AppIcon(widget.icon)),
              title: widget.title,
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ?widget.subtitle,
                  Align(alignment: Alignment.centerLeft, child: control),
                ],
              ),
            ),
    );
  }
}

/// Android: Direct USB's beta switch ([BetaFeature.directUsb]), and the option itself once it is on. Turning the
/// beta on asks first ([confirmDirectUsb]); turning it off stops Direct USB, back to Android's output.
class _DirectUsbBeta extends StatelessWidget {
  const _DirectUsbBeta({required this.audio});

  final AudioEngine audio;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BetaFeatures.instance,
    builder: (context, _) {
      final on = BetaFeatures.instance.isOn(BetaFeature.directUsb);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            secondary: const AppIcon(Icons.science_outlined),
            title: Text(tr.directUsbBeta),
            subtitle: Text(tr.directUsbBetaSubtitle, style: settingsMuted(context)),
            value: on,
            onChanged: (v) async {
              if (v) {
                if (await confirmDirectUsb(context)) await BetaFeatures.instance.set(BetaFeature.directUsb, true);
              } else {
                await audio.setDirectUsb(false);
                await BetaFeatures.instance.set(BetaFeature.directUsb, false);
              }
            },
          ),
          if (on) _DirectUsbTile(audio: audio),
        ],
      );
    },
  );
}

/// The warning before Direct USB's beta goes on. True when the person chose to turn it on.
@visibleForTesting
Future<bool> confirmDirectUsb(BuildContext context) => confirmDialog(
  context,
  title: tr.directUsbWarningTitle,
  body: tr.directUsbWarningBody,
  confirmLabel: tr.directUsbWarningConfirm,
  icon: const AppIcon(Icons.warning_amber_rounded),
);

/// Android: Direct USB, bit-perfect to a USB DAC on any phone (`DirectUsb.kt`, libusbdac). Experimental: it says
/// what it does at every step (the DAC, the permission, where the song goes and in what format, dropouts), so a
/// screenshot is enough to tell what happened.
class _DirectUsbTile extends StatelessWidget {
  const _DirectUsbTile({required this.audio});

  final AudioEngine audio;

  @override
  Widget build(BuildContext context) {
    final d = audio.directUsb;
    final muted = settingsMuted(context);
    final text = Theme.of(context).textTheme;
    final dac = d.devices.firstOrNull?.name;
    final on = audio.directUsbWanted;
    final status = !on && d.closedWhileStarting
        ? tr.directUsbClosedWhileStarting
        : !on && d.failed
        ? tr.directUsbFailed
        : !on
        ? tr.directUsbIntro
        : dac == null
        ? tr.directUsbPlugIn
        : d.needsPermission
        ? tr.directUsbAllow(dac)
        : switch (d.route) {
            'direct' => '${tr.directUsbBitPerfectTo(dac)}${d.routeFormat == null ? '' : ': ${d.routeFormat}'}',
            'fallback' => tr.directUsbFallback(d.routeFormat == null ? '' : ' (${d.routeFormat})', dac),
            _ => tr.directUsbOnWith(dac),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          secondary: const AppIcon(Icons.usb_rounded),
          title: Text(tr.directUsb),
          subtitle: Text(status, style: muted),
          value: on,
          onChanged: audio.setDirectUsb,
        ),
        if (on && d.needsPermission)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
            child: OutlinedButton(onPressed: d.requestPermission, child: Text(tr.allowUsbAccess)),
          ),
        // What stopped it, after it turned itself off.
        if (!on && d.failed && d.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
            child: Text(
              tr.problemWith('${d.error}'),
              style: (text.bodySmall ?? const TextStyle()).copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (on)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
            child: DefaultTextStyle(
              style: (text.bodySmall ?? const TextStyle()).copyWith(
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr.directUsbPipe(
                      d.running ? tr.pipeOpen : tr.pipeClosed,
                      audio.directUsbActive ? tr.directUsb : 'Android',
                    ),
                  ),
                  if (d.streamFormat != null) Text(tr.fromThePlayer('${d.streamFormat}')),
                  Text(tr.directUsbRoute('${d.route}${d.routeFormat == null ? '' : ' (${d.routeFormat})'}')),
                  if (d.underruns > 0) Text(tr.dropouts('${d.underruns}')),
                  if (d.error != null)
                    Text(tr.problemWith('${d.error}'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  if (d.log.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    for (final l in d.log.take(6)) Text(l, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Leveling's helper for songs without ReplayGain tags: measures the library's files, one at a time, and says how
/// many are done. Songs that play are measured anyway (and the next one), so this is for all of them at once.
class _MeasureLoudness extends StatelessWidget {
  const _MeasureLoudness();

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final muted = settingsMuted(context);
    final files = [
      for (final t in c.library)
        if (AudioAnalysis.fileOf(t) != null) t,
    ];
    if (files.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: AudioAnalysis.scan,
      builder: (context, progress, _) => ListTile(
        leading: const AppIcon(Icons.multitrack_audio_rounded),
        title: Text(tr.measureLoudness),
        subtitle: Text(
          progress == null
              ? tr.measureLoudnessSubtitle(AudioAnalysis.measuredOf(files), files.length)
              : tr.measuringLoudness(progress.$1, progress.$2),
          style: muted,
        ),
        trailing: progress == null
            ? FilledButton.tonal(onPressed: () => AudioAnalysis.scanAll(files), child: Text(tr.measure))
            : OutlinedButton(onPressed: AudioAnalysis.stopScan, child: Text(tr.stop)),
      ),
    );
  }
}
