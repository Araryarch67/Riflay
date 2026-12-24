import 'package:flutter/material.dart';

import '../widgets/top_bar_surface.dart';

import '../../services/appearance.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_presets.dart';
import '../theme.dart';
import '../../services/language.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

/// Settings › Look & feel › Now Playing › Presets: separated into Media Player Presets (Now Playing only,
/// signature Riflay editorial & audiophile styles) and App & Theme Presets (whole app look).
class PlayerPresetsPage extends StatefulWidget {
  const PlayerPresetsPage({super.key, this.initialTab = 0});

  /// 0 = Media Player Presets, 1 = App & Theme Presets.
  final int initialTab;

  @override
  State<PlayerPresetsPage> createState() => _PlayerPresetsPageState();
}

class _PlayerPresetsPageState extends State<PlayerPresetsPage> {
  late int _tab = widget.initialTab.clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final p = LayoutPrefs.instance;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: RiflayAppBar(title: Text(_tab == 0 ? tr.mediaPlayerPresets : tr.playerPresets)),
      body: ListenableBuilder(
        listenable: Listenable.merge([p, Appearance.instance, CustomPresets.instance]),
        builder: (context, _) {
          final currentApp = playerPresetName(p);
          final currentMobile = mobilePlayerPresetName(p);
          final own = CustomPresets.instance.presets;
          Widget heading(String label) => Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(label, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          );
          return SmoothWheel(
            builder: (_, wheel) => ListView(
              controller: wheel, // Clears the phone's floating player and tab bar, so the last preset scrolls out from under them.
              padding: EdgeInsets.fromLTRB(16, 16, 16, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 0,
                      icon: AppIcon(Icons.play_circle_outline_rounded, size: 18),
                      label: Text(tr.mediaPlayer),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: AppIcon(Icons.auto_awesome_mosaic_rounded, size: 18),
                      label: Text(tr.presetsTabAppTheme),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                const SizedBox(height: 14),
                if (_tab == 0) ...[
                  Text(
                    currentMobile != null ? tr.mediaPlayerPresetActive(currentMobile) : tr.mediaPlayerPresetHint,
                    style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  for (final preset in PlayerPreset.mobilePlayerPresets) ...[
                    _PresetCard(preset: preset, current: preset.name == currentMobile),
                    const SizedBox(height: 12),
                  ],
                ] else ...[
                  Text(
                    currentApp == null ? tr.presetsCustomMix : tr.presetsMatch(currentApp),
                    style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      onPressed: () => savePresetFromCurrent(context),
                      icon: const AppIcon(Icons.add_rounded),
                      label: Text(tr.saveAsPreset),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (own.isNotEmpty) ...[
                    heading(tr.yourPresets),
                    for (final preset in own) ...[
                      _PresetCard(preset: preset, current: preset.name == currentApp),
                      const SizedBox(height: 12),
                    ],
                    heading(tr.riflayPresets),
                  ],
                  for (final preset in PlayerPreset.all) ...[
                    _PresetCard(preset: preset, current: preset.name == currentApp),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Asks for a name and saves the player as it is now under it; null when the person cancels.
Future<PlayerPreset?> savePresetFromCurrent(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _PresetNameDialog(title: tr.saveAsPreset, body: tr.saveAsPresetBody, action: tr.save),
  );
  if (name == null) return null;
  final preset = await CustomPresets.instance.saveCurrent(name);
  messenger.showSnackBar(SnackBar(content: Text(tr.presetSaved(preset.name))));
  return preset;
}

/// A preset's name: not one of Riflay's own; another of the user's is replaced when saving, refused when renaming.
class _PresetNameDialog extends StatefulWidget {
  const _PresetNameDialog({required this.title, required this.action, this.body, this.initial, this.renaming});

  final String title;
  final String? body;
  final String action;
  final String? initial;

  /// The preset being renamed: its own name is free, another of the user's is taken.
  final PlayerPreset? renaming;

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  late final name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  String get _value => name.text.trim();

  bool get _builtIn => CustomPresets.isBuiltIn(_value);

  bool get _another => CustomPresets.instance.presets.any(
    (p) => p.name.toLowerCase() == _value.toLowerCase() && p.name != widget.renaming?.name,
  );

  bool get _valid => _value.isNotEmpty && !_builtIn && !(widget.renaming != null && _another);

  void _submit() {
    if (_valid) Navigator.pop(context, _value);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: widget.title,
    width: DialogWidth.compact,
    scrollable: false,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.body != null) ...[Text(widget.body!), const SizedBox(height: 16)],
        TextField(
          controller: name,
          autofocus: true,
          maxLength: 40,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: tr.presetName,
            border: const OutlineInputBorder(),
            errorText: _builtIn
                ? tr.presetNameBuiltIn
                : widget.renaming != null && _another
                ? tr.presetNameTaken
                : null,
            helperText: widget.renaming == null && _another ? tr.presetNameReplaces : null,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
      FilledButton(onPressed: _valid ? _submit : null, child: Text(widget.action)),
    ],
  );
}

/// Rename, save the current look into it, or delete: a preset of the user's own.
class _CustomPresetMenu extends StatelessWidget {
  const _CustomPresetMenu({required this.preset});

  final PlayerPreset preset;

  Future<void> _pick(BuildContext context, String choice) async {
    final presets = CustomPresets.instance;
    switch (choice) {
      case 'rename':
        final name = await showDialog<String>(
          context: context,
          builder: (_) =>
              _PresetNameDialog(title: tr.renamePreset, action: tr.rename, initial: preset.name, renaming: preset),
        );
        if (name != null && name != preset.name) await presets.rename(preset, name);
      case 'update':
        await presets.saveCurrent(preset.name);
      case 'delete':
        final ok = await confirmDialog(
          context,
          title: tr.deletePresetQuestion(preset.name),
          body: tr.deletePresetBody,
          confirmLabel: tr.delete,
          destructive: true,
        );
        if (ok) await presets.remove(preset);
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: tr.more,
    icon: const AppIcon(Icons.more_vert_rounded),
    onSelected: (choice) => _pick(context, choice),
    itemBuilder: (_) => [
      PopupMenuItem(value: 'rename', child: Text(tr.renamePreset)),
      PopupMenuItem(value: 'update', child: Text(tr.updatePresetToCurrent)),
      PopupMenuItem(value: 'delete', child: Text(tr.delete)),
    ],
  );
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({required this.preset, required this.current});

  final PlayerPreset preset;
  final bool current;

  Future<void> _apply(BuildContext context) async {
    final n = preset.changesTo(LayoutPrefs.instance);
    if (n == 0) return;
    final ok = await confirmDialog(
      context,
      title: tr.applyPresetQuestion(preset.name),
      body: tr.applyPresetBody(n),
      confirmLabel: tr.apply,
    );
    if (ok == true) await preset.apply(LayoutPrefs.instance);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: colors.elevated,
      shape: RoundedRectangleBorder(
        borderRadius: LayoutPrefs.corner(12),
        side: BorderSide(color: current ? colors.accent : Colors.transparent, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _apply(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              PresetSchematic(preset: preset),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(preset.name, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(presetNote(preset), style: text.bodySmall?.copyWith(color: colors.textSecondary)),
                    const SizedBox(height: 8),
                    Text(
                      current ? tr.inUse : tr.tapToApply,
                      style: text.labelMedium?.copyWith(color: current ? colors.accent : colors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (preset.custom) _CustomPresetMenu(preset: preset),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tiny drawing of a preset's Now Playing, made of plain boxes.
class PresetSchematic extends StatelessWidget {
  const PresetSchematic({super.key, required this.preset});

  final PlayerPreset preset;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final line = c.textPrimary.withValues(alpha: 0.6);
    final soft = c.textPrimary.withValues(alpha: 0.2);
    final art = c.accent.withValues(alpha: 0.6);
    Widget bar(double w, double h, Color color, {double r = 2}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(r)),
    );
    Widget gap(double w) => SizedBox(width: w);
    // Distinct miniature cover schematics so every preset is visually unmistakable at a glance.
    final Widget cover = switch (preset.cover) {
      PlayerCover.background => SizedBox(
        height: 62,
        child: OverflowBox(
          minWidth: 96,
          maxWidth: 96,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [art, art.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
      PlayerCover.vinyl => SizedBox(
        height: 54,
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF141518),
                  border: Border.all(color: soft, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: art),
                ),
              ),
              Positioned(
                right: 12,
                top: 4,
                child: Transform.rotate(angle: 0.35, child: Container(width: 2.5, height: 34, color: line)),
              ),
            ],
          ),
        ),
      ),
      PlayerCover.cassette => Container(
        height: 46,
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFF23262D),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: soft),
        ),
        child: Column(
          children: [
            Container(
              height: 10,
              decoration: BoxDecoration(color: art, borderRadius: BorderRadius.circular(2)),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: line, width: 2),
                  ),
                ),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: line, width: 2),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      PlayerCover.cd => Container(
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: soft),
          color: Colors.white.withValues(alpha: 0.05),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [art, const Color(0x88A8E6FF), const Color(0x88FF9EEB), art]),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.palette.background),
          ),
        ),
      ),
      PlayerCover.polaroid => SizedBox(
        height: 54,
        child: Center(
          child: Transform.rotate(
            angle: -0.07,
            child: Container(
              width: 44,
              height: 50,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
              decoration: BoxDecoration(color: const Color(0xFFF2EFE8), borderRadius: BorderRadius.circular(2)),
              child: Container(color: art),
            ),
          ),
        ),
      ),
      PlayerCover.arcWave => SizedBox(
        height: 56,
        child: CustomPaint(
          size: const Size(double.infinity, 56),
          painter: _ArcWaveMiniPainter(art: art, line: line, soft: soft),
        ),
      ),
      PlayerCover.clock => SizedBox(
        height: 52,
        child: Center(
          child: Text(
            '12:30',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: line),
          ),
        ),
      ),
      _ => Container(
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: art,
          borderRadius: BorderRadius.circular(preset.cover == PlayerCover.flower ? 22 : 6),
        ),
      ),
    };
    final seek = switch (preset.progressShape) {
      ProgressBarShape.pill => Row(
        children: [
          bar(22, 6, c.textPrimary, r: 3),
          gap(2),
          bar(2, 12, c.textPrimary, r: 1),
          gap(2),
          Expanded(child: bar(double.infinity, 6, soft, r: 3)),
        ],
      ),
      ProgressBarShape.waveform => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final h in const [4.0, 9.0, 6.0, 11.0, 8.0, 12.0, 5.0, 9.0, 7.0, 4.0, 8.0, 5.0])
            bar(3, h, h > 8 ? c.textPrimary : soft, r: 1.5),
        ],
      ),
      ProgressBarShape.thin => bar(double.infinity, 2, soft, r: 1),
      _ => bar(double.infinity, 2, soft, r: 1),
    };
    return Container(
      width: 96,
      height: 176,
      padding: const EdgeInsets.all(6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: soft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (preset.header == PlayerHeader.classic)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [bar(8, 3, line), bar(22, 3, soft), bar(8, 3, line)],
            )
          else
            Center(child: bar(preset.header == PlayerHeader.centered ? 30 : 38, 3, soft)),
          const SizedBox(height: 4),
          cover,
          const SizedBox(height: 6),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [bar(34, 4, line), const SizedBox(height: 3), bar(22, 3, soft)],
              ),
              const Spacer(),
              if (preset.titleActions == TitleActions.boxed) ...[
                // A joined pair: outer corners rounder than the inner ones.
                Container(
                  width: 11,
                  height: 12,
                  decoration: BoxDecoration(
                    color: c.textPrimary,
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(6), right: Radius.circular(2)),
                  ),
                ),
                gap(1),
                Container(
                  width: 11,
                  height: 12,
                  decoration: BoxDecoration(
                    color: c.textPrimary,
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(6)),
                  ),
                ),
              ] else
                bar(9, 9, line, r: 4.5),
            ],
          ),
          const SizedBox(height: 8),
          seek,
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [bar(8, 2, soft), bar(8, 2, soft)]),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: switch (preset.transport) {
              PlayerTransport.pill => [
                bar(14, 14, soft, r: 7),
                gap(3),
                bar(34, 14, c.textPrimary, r: 7),
                gap(3),
                bar(14, 14, soft, r: 7),
              ],
              PlayerTransport.plain => [
                bar(10, 8, line),
                gap(10),
                bar(8, 13, c.textPrimary),
                gap(10),
                bar(10, 8, line),
              ],
              PlayerTransport.classic => [
                bar(7, 7, soft),
                gap(5),
                bar(15, 15, c.textPrimary, r: 8),
                gap(5),
                bar(7, 7, soft),
              ],
            },
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: preset.bottomRow == PlayerBottomRow.classic
                ? MainAxisAlignment.spaceBetween
                : preset.bottomRow == PlayerBottomRow.chips
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.center,
            children: switch (preset.bottomRow) {
              PlayerBottomRow.chips => [
                // One outlined group, and a round white More.
                Container(
                  width: 54,
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: line, width: 1),
                  ),
                ),
                bar(12, 12, c.textPrimary, r: 6),
              ],
              PlayerBottomRow.minimal => [bar(7, 7, line), gap(8), bar(26, 10, soft, r: 5), gap(8), bar(7, 7, line)],
              PlayerBottomRow.classic => [bar(7, 7, line), bar(7, 7, line)],
            },
          ),
        ],
      ),
    );
  }
}

class _ArcWaveMiniPainter extends CustomPainter {
  const _ArcWaveMiniPainter({required this.art, required this.line, required this.soft});

  final Color art;
  final Color line;
  final Color soft;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cover = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.44)
      ..quadraticBezierTo(w * 0.58, h * 0.78, 0, h * 0.72)
      ..close();
    canvas.drawPath(cover, Paint()..color = art);

    final track = Path()
      ..moveTo(w * 0.08, h * 0.84)
      ..quadraticBezierTo(w * 0.58, h * 0.90, w * 0.94, h * 0.56);
    canvas.drawPath(
      track,
      Paint()
        ..color = soft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    final metrics = track.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final active = metrics.first.extractPath(0, metrics.first.length * 0.48);
      canvas.drawPath(
        active,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcWaveMiniPainter old) => old.art != art || old.line != line || old.soft != soft;
}
