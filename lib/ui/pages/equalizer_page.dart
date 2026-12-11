import 'package:flutter/material.dart';

import '../../services/audio_engine.dart';
import '../../services/player_controller.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../../services/language.dart';
import '../widgets/app_dialog.dart';
import '../widgets/auto_eq_picker.dart';
import '../widgets/menus.dart';
import 'sound_settings.dart' show SettingTile, SettingsCard, SettingsSection, settingsMuted;
import 'audio_lab_page.dart';
import '../widgets/app_icon.dart';

/// Ten-band equalizer with presets. Each band's frequency and width can be
/// changed too (tap its label), which makes it a parametric EQ.
class EqualizerPage extends StatelessWidget {
  const EqualizerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    return PageScaffold(
      title: tr.equalizer,
      slivers: [SliverToBoxAdapter(child: EqualizerPanel(pad: pad))],
    );
  }
}

/// The equalizer itself, shared by [EqualizerPage] and the expanded player's side panel, laid out as the settings
/// pages are: the switch, the preset and the A/B compare first; the bands under their own heading with Reset beside
/// it, every gain written over its slider and the headroom dragged or typed; the tools last. It listens to the audio
/// engine on its own and does not scroll.
class EqualizerPanel extends StatelessWidget {
  const EqualizerPanel({super.key, this.pad = 24});

  final double pad;

  @override
  Widget build(BuildContext context) {
    final audio = PlayerScope.of(context).audio;
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) =>
          LayoutBuilder(builder: (context, box) => _panel(context, audio, wide: box.maxWidth >= 600)),
    );
  }

  Widget _panel(BuildContext context, AudioEngine audio, {required bool wide}) {
    final text = Theme.of(context).textTheme;
    final on = audio.eqEnabled && !audio.bitPerfect;
    final muted = settingsMuted(context);
    // Its own Material in each row (SettingsCard's): the expanded player's side panel paints a background.
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 28),
            child: SettingsCard(
              children: [
                SwitchListTile(
                  secondary: const AppIcon(Icons.equalizer_rounded),
                  title: Text(tr.equalizer),
                  subtitle: Text(audio.bitPerfect ? tr.eqBitPerfectNote : tr.eqHint, style: muted),
                  value: audio.eqEnabled,
                  onChanged: audio.bitPerfect ? null : audio.setEqEnabled,
                ),
                SettingTile(
                  icon: Icons.tune_rounded,
                  title: Text(tr.eqPresets),
                  control: OptionPicker<String>(
                    value: audio.eqPreset,
                    options: [
                      for (final name in eqPresets.keys) (name, eqPresetLabel(name)),
                      if (audio.eqPreset == 'Custom') ('Custom', audio.eqProfile ?? tr.custom),
                    ],
                    onChanged: audio.bitPerfect
                        ? null
                        : (name) {
                            if (name != 'Custom') audio.applyPreset(name);
                          },
                  ),
                ),
                // A/B: the EQ against the song as it is, at matched loudness.
                if (on)
                  ListTile(
                    leading: const AppIcon(Icons.compare_arrows_rounded),
                    title: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: false, label: Text(tr.eqCompareA)),
                          ButtonSegment(value: true, label: Text(tr.eqCompareB)),
                        ],
                        selected: {audio.abBypass},
                        onSelectionChanged: (v) => audio.setAbBypass(v.first),
                      ),
                    ),
                    subtitle: audio.abBypass && audio.abTrim < 0
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(tr.eqCompareNote(audio.abTrim.abs().toStringAsFixed(1)), style: muted),
                          )
                        : null,
                  ),
              ],
            ),
          ),
          SettingsSection(
            title: tr.eqBands,
            trailing: TextButton.icon(
              onPressed: audio.bitPerfect ? null : () => audio.applyPreset('Flat'),
              icon: const AppIcon(Icons.restart_alt_rounded, size: 18),
              label: Text(tr.reset),
            ),
            child: SettingsCard(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Opacity(
                        opacity: on && !audio.abBypass ? 1 : 0.45,
                        child: SizedBox(
                          height: wide ? 300 : 260,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // The scale, beside the bands: their tracks run from +12 at the top to -12 at the foot.
                              Padding(
                                padding: const EdgeInsets.only(top: 22, bottom: 34),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (final db in const ['+12', '0', '-12'])
                                      Text(db, style: text.labelSmall?.copyWith(color: AppColors.textSecondary)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Stack(
                                  children: [
                                    // The 0 dB line, through the middle of the tracks.
                                    Positioned.fill(
                                      top: 22,
                                      bottom: 34,
                                      child: Center(child: Container(height: 1, color: AppColors.border)),
                                    ),
                                    Row(
                                      children: [
                                        for (var i = 0; i < audio.bands.length; i++)
                                          Expanded(
                                            child: _BandSlider(index: i, band: audio.bands[i], audio: audio),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
                        child: Text(tr.eqTapBandHint, style: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Standalone Headroom & Preamp section: works independently even when EQ is OFF.
          SettingsSection(
            title: tr.fxEqHeadroom,
            child: SettingsCard(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The value lives in one place, the slider's box; under it what it means, and a way back to
                      // the automatic value once it was set by hand.
                      // Auto owns the value: the slider only shows it, and a touch says why it won't move.
                      GestureDetector(
                        key: const ValueKey('eq-headroom-locked'),
                        behavior: HitTestBehavior.opaque,
                        onTap: audio.autoHeadroom ? () => _autoLocked(context) : null,
                        onHorizontalDragStart: audio.autoHeadroom ? (_) => _autoLocked(context) : null,
                        child: IgnorePointer(
                          ignoring: audio.autoHeadroom,
                          child: SliderRow(
                            label: tr.fxEqHeadroom,
                            value: audio.preamp.clamp(-20.0, 0.0),
                            min: -20,
                            max: 0,
                            unit: 'dB',
                            onChanged: audio.autoHeadroom
                                ? null
                                : (v) => audio.setPreampOverride((v * 2).roundToDouble() / 2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              audio.preamp < 0 ? tr.eqHeadroom(audio.preamp.toStringAsFixed(1)) : tr.eqHeadroomNone,
                              style: muted,
                            ),
                          ),
                          if (audio.preampOverride != null)
                            TextButton(onPressed: () => audio.setPreampOverride(null), child: Text(tr.reset)),
                        ],
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: Text('${tr.fxEqHeadroom} (${tr.eqHeadroomAuto})'),
                  subtitle: Text(audio.autoHeadroom ? tr.eqAutoHeadroomOn : tr.eqAutoHeadroomOff, style: muted),
                  value: audio.autoHeadroom,
                  onChanged: audio.setAutoHeadroom,
                ),
                if (AudioEngine.hasOutputChoice)
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(tr.eqHeadroomLimiter),
                    subtitle: Text(tr.eqHeadroomLimiterHint, style: muted),
                    value: audio.headroomLimiter,
                    onChanged: audio.autoHeadroom ? audio.setHeadroomLimiter : null,
                  ),
              ],
            ),
          ),
          SettingsSection(
            title: tr.eqTools,
            child: SettingsCard(
              children: [
                ListTile(
                  leading: const AppIcon(Icons.headphones_rounded),
                  title: Text(tr.autoEq),
                  subtitle: Text(audio.eqProfile ?? tr.autoEqPick, style: muted),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  enabled: !audio.bitPerfect,
                  onTap: () => showAutoEqPicker(context),
                ),
                ListTile(
                  leading: const AppIcon(Icons.science_outlined),
                  title: Text(tr.audioLab),
                  subtitle: Text(tr.audioLabTile, style: muted),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  enabled: !audio.bitPerfect,
                  onTap: () => openAudioLab(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BandSlider extends StatelessWidget {
  const _BandSlider({required this.index, required this.band, required this.audio});

  final int index;
  final EqBand band;
  final AudioEngine audio;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = audio.eqEnabled && !audio.bitPerfect && !audio.abBypass;
    return Column(
      children: [
        Text(
          '${band.gain > 0 ? '+' : ''}${band.gain.toStringAsFixed(band.gain % 1 == 0 ? 0 : 1)}',
          style: text.labelSmall?.copyWith(
            color: band.gain == 0 ? AppColors.textSecondary : AppColors.accent,
            fontWeight: band.gain == 0 ? null : FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: Slider(
              value: band.gain.clamp(-12, 12),
              min: -12,
              max: 12,
              divisions: 48,
              onChanged: enabled ? (v) => audio.setBand(index, band.copyWith(gain: v)) : null,
            ),
          ),
        ),
        Tooltip(
          message: tr.changeFrequency,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: enabled ? () => _editBand(context) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Text(hzLabel(band.frequency), style: text.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ],
    );
  }

  /// The band in numbers: its frequency, gain and width, each dragged or typed.
  Future<void> _editBand(BuildContext context) async {
    var f = band.frequency;
    var g = band.gain;
    var q = band.q;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AppDialog(
          title: Text(tr.bandNumber('${index + 1}')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SliderRow(
                label: tr.labFrequency,
                value: f,
                min: 20,
                max: 20000,
                log: true,
                digits: 0,
                unit: 'Hz',
                onChanged: (v) => setState(() => f = v),
              ),
              SliderRow(
                label: tr.labGain,
                value: g,
                min: -12,
                max: 12,
                signed: true,
                unit: 'dB',
                onChanged: (v) => setState(() => g = (v * 2).roundToDouble() / 2),
              ),
              SliderRow(
                label: 'Q',
                value: q,
                min: 0.3,
                max: 8,
                log: true,
                digits: 2,
                onChanged: (v) => setState(() => q = (v * 100).roundToDouble() / 100),
              ),
              const SizedBox(height: DialogGap.note),
              Text(
                tr.eqBandWidth(
                  q < 1
                      ? tr.eqWidthWide
                      : q > 3
                      ? tr.eqWidthNarrow
                      : tr.eqWidthMedium,
                  q.toStringAsFixed(2),
                ),
                style: settingsMuted(context),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                f = defaultEqFrequencies[index];
                q = 1.41;
                g = band.gain;
                Navigator.pop(context, true);
              },
              child: Text(tr.defaultLabel),
            ),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr.done)),
          ],
        ),
      ),
    );
    if (ok == true) await audio.setBand(index, band.copyWith(frequency: f.roundToDouble(), gain: g, q: q));
  }
}

/// The headroom slider was touched while Auto sets it: say so (a new toast replaces the last, so taps don't pile up).
void _autoLocked(BuildContext context) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.eqHeadroomAutoLocked)));
