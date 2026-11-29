import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/music_alarm.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/frosted.dart';

/// Bottom sheet to configure the wake-up Music Alarm (time, repeat days, fade-in duration, and playlist).
Future<void> showMusicAlarmSheet(BuildContext context) {
  final c = PlayerScope.read(context);
  MusicAlarm.instance.attach(c);
  unawaited(MusicAlarm.instance.load());
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => PlayerScope(
      controller: c,
      child: const SafeArea(child: _MusicAlarmSheet()),
    ),
  );
}

class _MusicAlarmSheet extends StatelessWidget {
  const _MusicAlarmSheet();

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final alarm = MusicAlarm.instance;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return ListenableBuilder(
      listenable: alarm,
      builder: (context, _) {
        final cfg = alarm.config;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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
                        Text(tr.musicAlarmTitle, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                        Text(tr.musicAlarmSubtitle, style: muted),
                      ],
                    ),
                  ),
                  Switch(
                    value: cfg.enabled,
                    onChanged: (v) => alarm.update(cfg.copyWith(enabled: v)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: cfg.hour, minute: cfg.minute),
                    );
                    if (picked != null) {
                      await alarm.update(cfg.copyWith(hour: picked.hour, minute: picked.minute, enabled: true));
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Text(
                      cfg.formattedTime(),
                      style: text.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      label: Text(_dayLabels[day - 1]),
                      selected: cfg.weekdays.contains(day),
                      selectedColor: cs.primaryContainer,
                      showCheckmark: false,
                      onSelected: (on) {
                        final next = Set<int>.from(cfg.weekdays);
                        if (on) {
                          next.add(day);
                        } else {
                          next.remove(day);
                        }
                        alarm.update(cfg.copyWith(weekdays: next));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text(tr.musicAlarmFadeIn, style: text.titleSmall)),
                  Text('${cfg.fadeInSeconds}s', style: muted),
                ],
              ),
              Slider(
                value: cfg.fadeInSeconds.toDouble(),
                min: 0,
                max: 60,
                divisions: 12,
                onChanged: (v) => alarm.update(cfg.copyWith(fadeInSeconds: v.round())),
              ),
              if (c.playlists.isNotEmpty) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: c.playlists.any((p) => p.id == cfg.playlistId) ? cfg.playlistId : null,
                  decoration: InputDecoration(labelText: tr.playlists, border: const OutlineInputBorder()),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(tr.musicAlarmCurrentQueue)),
                    for (final pl in c.playlists) DropdownMenuItem<String?>(value: pl.id, child: Text(pl.name)),
                  ],
                  onChanged: (id) =>
                      alarm.update(id == null ? cfg.copyWith(clearPlaylist: true) : cfg.copyWith(playlistId: id)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
