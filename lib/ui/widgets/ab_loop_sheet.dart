import 'package:flutter/material.dart';

import '../../services/ab_loop.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import 'frosted.dart';
import 'app_icon.dart';

String _fmt(Duration d) {
  final totalSec = d.inSeconds.clamp(0, 359999);
  final min = totalSec ~/ 60;
  final sec = totalSec % 60;
  final tenths = (d.inMilliseconds.abs() % 1000) ~/ 100;
  return '$min:${sec.toString().padLeft(2, '0')}.$tenths';
}

/// Compact summary for More sheet subtitle (e.g. "0:42.0 – 1:05.5").
String? abLoopLabel(AbLoop loop) {
  if (loop.active) return '${_fmt(loop.pointA!)} – ${_fmt(loop.pointB!)}';
  if (loop.hasA) return 'A: ${_fmt(loop.pointA!)}';
  return null;
}

/// Bottom sheet for setting A-B Loop markers and quick practice speed.
Future<void> showAbLoopSheet(BuildContext context) {
  final c = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => PlayerScope(
      controller: c,
      child: const SafeArea(child: _AbLoopSheet()),
    ),
  );
}

class _AbLoopSheet extends StatelessWidget {
  const _AbLoopSheet();

  static const _practiceSpeeds = [0.5, 0.75, 0.85, 1.0];

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final loop = c.abLoop;
    final audio = c.audio;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return ListenableBuilder(
      listenable: Listenable.merge([loop, audio]),
      builder: (context, _) {
        final duration = c.duration ?? Duration.zero;
        final maxMs = duration.inMilliseconds.toDouble();
        final hasDuration = maxMs >= 1000;
        final aMs = (loop.pointA?.inMilliseconds.toDouble() ?? 0.0).clamp(0.0, hasDuration ? maxMs : 1.0);
        final bMs = (loop.pointB?.inMilliseconds.toDouble() ?? (hasDuration ? maxMs : 1.0)).clamp(
          aMs,
          hasDuration ? maxMs : 1.0,
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr.abLoopTitle, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                        if (loop.active && loop.loopCount > 0) Text(tr.abLoopCount(loop.loopCount), style: muted),
                      ],
                    ),
                  ),
                  TextButton(onPressed: (loop.hasA || loop.hasB) ? loop.clear : null, child: Text(tr.abLoopClear)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PointCard(
                      label: tr.abLoopPointA,
                      value: loop.pointA == null ? '—' : _fmt(loop.pointA!),
                      active: loop.hasA,
                      onSetNow: () => loop.setA(c.position, trackId: c.currentTrack?.id),
                      onMinus: loop.hasA ? () => loop.nudgeA(const Duration(milliseconds: -500), duration) : null,
                      onPlus: loop.hasA ? () => loop.nudgeA(const Duration(milliseconds: 500), duration) : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PointCard(
                      label: tr.abLoopPointB,
                      value: loop.pointB == null ? '—' : _fmt(loop.pointB!),
                      active: loop.hasB,
                      onSetNow: () => loop.setB(c.position, trackId: c.currentTrack?.id),
                      onMinus: loop.hasB ? () => loop.nudgeB(const Duration(milliseconds: -500), duration) : null,
                      onPlus: loop.hasB ? () => loop.nudgeB(const Duration(milliseconds: 500), duration) : null,
                    ),
                  ),
                ],
              ),
              if (hasDuration) ...[
                const SizedBox(height: 12),
                RangeSlider(
                  values: RangeValues(aMs, bMs),
                  min: 0,
                  max: maxMs,
                  labels: RangeLabels(
                    _fmt(Duration(milliseconds: aMs.round())),
                    _fmt(Duration(milliseconds: bMs.round())),
                  ),
                  onChanged: (values) => loop.setRange(
                    Duration(milliseconds: values.start.round()),
                    Duration(milliseconds: values.end.round()),
                    trackId: c.currentTrack?.id,
                  ),
                ),
              ],
              if (loop.hasA) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: () => c.seek(loop.pointA!),
                    icon: const AppIcon(Icons.replay_rounded, size: 18),
                    label: Text(tr.abLoopJumpToA),
                  ),
                ),
              ],
              if (audio.tempoPitchActive) ...[
                const SizedBox(height: 16),
                Text(tr.abLoopPracticeSpeed, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final speed in _practiceSpeeds)
                      ChoiceChip(
                        label: Text('${speed.toStringAsFixed(speed == 1.0 ? 1 : 2)}×'),
                        selected: (audio.tempo - speed).abs() < 0.01,
                        selectedColor: cs.primaryContainer,
                        onSelected: (_) => audio.setTempo(speed),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _PointCard extends StatelessWidget {
  const _PointCard({
    required this.label,
    required this.value,
    required this.active,
    required this.onSetNow,
    this.onMinus,
    this.onPlus,
  });

  final String label;
  final String value;
  final bool active;
  final VoidCallback onSetNow;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active ? cs.primaryContainer.withValues(alpha: 0.35) : cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: text.labelLarge)),
              Text(
                value,
                style: text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: onSetNow,
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: Text(tr.abLoopSetNow),
                ),
              ),
              if (onMinus != null && onPlus != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  icon: const AppIcon(Icons.remove_rounded, size: 16),
                  tooltip: '-0.5s',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMinus,
                ),
                IconButton(
                  icon: const AppIcon(Icons.add_rounded, size: 16),
                  tooltip: '+0.5s',
                  visualDensity: VisualDensity.compact,
                  onPressed: onPlus,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
