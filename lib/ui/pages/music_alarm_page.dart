import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/host.dart';
import '../../services/language.dart';
import '../../services/music_alarm.dart';
import '../../services/player_controller.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/frosted.dart';
import '../widgets/page_scaffold.dart';
import 'alarm_wake_page.dart' show stopAlarm;
import 'sound_settings.dart' show SettingsCard, SettingsSection, settingsMuted;
import '../widgets/smooth_scroll.dart';

/// What the alarm plays.
enum _Sound { queue, playlist, song }

/// Settings › Music alarm: every alarm, each with its own switch, like a clock app's. A tap edits one; Add alarm
/// asks for a time and adds it, on.
class MusicAlarmPage extends StatelessWidget {
  const MusicAlarmPage({super.key});

  @override
  Widget build(BuildContext context) {
    final alarm = MusicAlarm.instance;
    final text = Theme.of(context).textTheme;
    final muted = settingsMuted(context);
    final material = MaterialLocalizations.of(context);

    return PageScaffold(
      title: tr.musicAlarmTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: alarm,
              builder: (context, _) {
                final next = alarm.nextFire;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      next == null
                          ? tr.musicAlarmSummary
                          : tr.musicAlarmNext(
                              '${material.formatMediumDate(next)} ${TimeOfDay.fromDateTime(next).format(context)}',
                            ),
                      style: muted,
                    ),
                    const SizedBox(height: 12),
                    if (alarm.alarms.isEmpty)
                      SettingsCard(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(tr.musicAlarmEmpty, style: muted),
                          ),
                        ],
                      ),
                    for (final a in alarm.alarms)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SettingsCard(
                          children: [
                            ListTile(
                              key: ValueKey('music-alarm-${a.id}'),
                              contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                              title: Text(
                                a.formattedTime(),
                                style: text.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                  color: a.enabled ? null : muted?.color,
                                ),
                              ),
                              subtitle: Text(
                                [if (a.label.isNotEmpty) a.label, _days(a, material)].join(' · '),
                                style: muted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Switch(
                                key: ValueKey('music-alarm-switch-${a.id}'),
                                value: a.enabled,
                                onChanged: (v) => alarm.save(a.copyWith(enabled: v)),
                              ),
                              onTap: () => _edit(context, a.id),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const ValueKey('music-alarm-add'),
                      onPressed: () async {
                        final fresh = alarm.create();
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: fresh.hour, minute: fresh.minute),
                        );
                        if (picked != null) {
                          await alarm.save(fresh.copyWith(hour: picked.hour, minute: picked.minute, enabled: true));
                        }
                      },
                      icon: const Icon(Icons.add_alarm_rounded),
                      label: Text(tr.musicAlarmAdd),
                    ),
                    if (alarm.ringing) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        key: const ValueKey('music-alarm-stop'),
                        onPressed: alarm.stop,
                        icon: const Icon(Icons.alarm_off_rounded),
                        label: Text(tr.musicAlarmStop),
                      ),
                    ],
                    if (Host.isAndroid) ...[
                      const SizedBox(height: 12),
                      Text(tr.musicAlarmHeadsUpHint, style: muted),
                      const SizedBox(height: 8),
                      Text(tr.musicAlarmClosedHint, style: muted),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// "Every day", "Once", or the days' short names, Monday first.
  static String _days(MusicAlarmConfig a, MaterialLocalizations m) {
    if (!a.repeats) return tr.musicAlarmOnce;
    if (a.weekdays.length == 7) return tr.musicAlarmEveryDay;
    return [
      for (var d = 1; d <= 7; d++)
        if (a.weekdays.contains(d)) m.narrowWeekdays[d % 7],
    ].join(' ');
  }

  static void _edit(BuildContext context, String id) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => ShellScope.of(context).wrap(_AlarmEditor(id: id))));
}

/// One alarm: its switch and time, a label, the days it repeats on, what plays and how it fades in.
class _AlarmEditor extends StatelessWidget {
  const _AlarmEditor({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final alarm = MusicAlarm.instance;
    final text = Theme.of(context).textTheme;
    final muted = settingsMuted(context);
    final material = MaterialLocalizations.of(context);

    return PageScaffold(
      title: tr.musicAlarmEdit,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: alarm,
              builder: (context, _) {
                final cfg = alarm.byId(id);
                if (cfg == null) return const SizedBox.shrink();
                final next = cfg.enabled ? cfg.nextTrigger(DateTime.now()) : null;
                final song = cfg.trackId == null ? null : c.library.where((t) => t.id == cfg.trackId).firstOrNull;
                final sound = song != null
                    ? _Sound.song
                    : cfg.playlistId != null && c.playlists.any((p) => p.id == cfg.playlistId)
                    ? _Sound.playlist
                    : _Sound.queue;
                // A readable width on a wide window.
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SettingsCard(
                          children: [
                            SwitchListTile(
                              key: const ValueKey('music-alarm-on'),
                              title: Text(
                                cfg.label.isEmpty ? tr.musicAlarmTitle : cfg.label,
                                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                next == null
                                    ? tr.musicAlarmSummary
                                    : tr.musicAlarmNext('${material.formatMediumDate(next)} ${cfg.formattedTime()}'),
                                style: muted,
                              ),
                              value: cfg.enabled,
                              onChanged: (v) => alarm.save(cfg.copyWith(enabled: v)),
                            ),
                            // One row: the time and its label.
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: InkWell(
                                      key: const ValueKey('music-alarm-time'),
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: TimeOfDay(hour: cfg.hour, minute: cfg.minute),
                                        );
                                        if (picked != null) {
                                          await alarm.save(
                                            (alarm.byId(id) ?? cfg).copyWith(
                                              hour: picked.hour,
                                              minute: picked.minute,
                                              enabled: true,
                                            ),
                                          );
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                                        child: Text(
                                          cfg.formattedTime(),
                                          style: text.displayMedium?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    key: const ValueKey('music-alarm-label'),
                                    initialValue: cfg.label,
                                    maxLength: 30,
                                    decoration: InputDecoration(
                                      labelText: tr.musicAlarmLabel,
                                      border: const OutlineInputBorder(),
                                      counterText: '',
                                    ),
                                    onChanged: (v) => alarm.save((alarm.byId(id) ?? cfg).copyWith(label: v.trim())),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SettingsSection(
                          title: tr.musicAlarmRepeat,
                          child: SettingsCard(
                            children: [
                              Column(
                                children: [
                                  SwitchListTile(
                                    key: const ValueKey('music-alarm-repeat'),
                                    title: Text(cfg.repeats ? tr.musicAlarmRepeatDays : tr.musicAlarmRepeatOnce),
                                    value: cfg.repeats,
                                    onChanged: (on) =>
                                        alarm.save(cfg.copyWith(weekdays: on ? const {1, 2, 3, 4, 5, 6, 7} : const {})),
                                  ),
                                  if (cfg.repeats)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                                      // One bar the width of the card: seven chips wrapped to a second line on a phone.
                                      child: SegmentedButton<int>(
                                        multiSelectionEnabled: true,
                                        emptySelectionAllowed: true,
                                        showSelectedIcon: false,
                                        expandedInsets: EdgeInsets.zero,
                                        segments: [
                                          for (var day = 1; day <= 7; day++)
                                            ButtonSegment(
                                              value: day,
                                              // narrowWeekdays starts on Sunday; ISO days run Monday (1) to Sunday (7).
                                              label: Text(material.narrowWeekdays[day % 7]),
                                              tooltip: material.narrowWeekdays[day % 7],
                                            ),
                                        ],
                                        selected: cfg.weekdays,
                                        onSelectionChanged: (days) => alarm.save(cfg.copyWith(weekdays: days)),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SettingsSection(
                          title: tr.musicAlarmSound,
                          child: SettingsCard(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                                    child: SegmentedButton<_Sound>(
                                      showSelectedIcon: false,
                                      expandedInsets: EdgeInsets.zero,
                                      segments: [
                                        ButtonSegment(value: _Sound.queue, label: Text(tr.musicAlarmCurrentQueue)),
                                        if (c.playlists.isNotEmpty)
                                          ButtonSegment(value: _Sound.playlist, label: Text(tr.playlists)),
                                        ButtonSegment(value: _Sound.song, label: Text(tr.musicAlarmSong)),
                                      ],
                                      selected: {sound},
                                      onSelectionChanged: (picked) async {
                                        switch (picked.single) {
                                          case _Sound.queue:
                                            await alarm.save(cfg.copyWith(clearPlaylist: true, clearTrack: true));
                                          case _Sound.playlist:
                                            await alarm.save(
                                              cfg.copyWith(playlistId: c.playlists.first.id, clearTrack: true),
                                            );
                                          case _Sound.song:
                                            final t = await _pickSong(context, c);
                                            if (t != null) {
                                              await alarm.save(cfg.copyWith(trackId: t.id, clearPlaylist: true));
                                            }
                                        }
                                      },
                                    ),
                                  ),
                                  if (sound == _Sound.playlist)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                                      child: DropdownButtonFormField<String>(
                                        initialValue: cfg.playlistId,
                                        decoration: InputDecoration(
                                          labelText: tr.playlists,
                                          border: const OutlineInputBorder(),
                                        ),
                                        items: [
                                          for (final pl in c.playlists)
                                            DropdownMenuItem(value: pl.id, child: Text(pl.name)),
                                        ],
                                        onChanged: (id) => alarm.save(cfg.copyWith(playlistId: id, clearTrack: true)),
                                      ),
                                    ),
                                  if (sound == _Sound.song && song != null)
                                    ListTile(
                                      title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      subtitle: Text(
                                        song.artist,
                                        style: muted,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: TextButton(
                                        onPressed: () async {
                                          final t = await _pickSong(context, c);
                                          if (t != null) {
                                            await alarm.save((alarm.byId(id) ?? cfg).copyWith(trackId: t.id));
                                          }
                                        },
                                        child: Text(tr.musicAlarmPickSong),
                                      ),
                                    ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: Text(tr.musicAlarmFadeIn, style: text.titleSmall)),
                                        Text('${cfg.fadeInSeconds} s', style: muted),
                                      ],
                                    ),
                                    // Snaps to 5 s without a row of tick dots.
                                    SliderTheme(
                                      data: SliderTheme.of(context)
                                          .copyWith(tickMarkShape: SliderTickMarkShape.noTickMark),
                                      child: Slider(
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        value: cfg.fadeInSeconds.toDouble(),
                                        min: 0,
                                        max: 60,
                                        divisions: 12,
                                        onChanged: (v) => alarm.save(cfg.copyWith(fadeInSeconds: v.round())),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SwitchListTile(
                                key: const ValueKey('music-alarm-challenge'),
                                title: Text(tr.musicAlarmChallenge),
                                subtitle: Text(tr.musicAlarmChallengeHint, style: muted),
                                value: cfg.challenge,
                                onChanged: (v) => alarm.save(cfg.copyWith(challenge: v)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (alarm.ringing)
                          FilledButton.icon(
                            key: const ValueKey('music-alarm-stop'),
                            onPressed: () => stopAlarm(context),
                            icon: const Icon(Icons.alarm_off_rounded),
                            label: Text(tr.musicAlarmStop),
                          )
                        else
                          OutlinedButton.icon(
                            key: const ValueKey('music-alarm-test'),
                            onPressed: () => alarm.ring(id),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(tr.musicAlarmTest),
                          ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          key: const ValueKey('music-alarm-delete'),
                          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                          onPressed: () {
                            Navigator.of(context).pop();
                            alarm.remove(id);
                          },
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: Text(tr.musicAlarmDelete),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// A song from the library, searched by title or artist.
  static Future<Track?> _pickSong(BuildContext context, PlayerController c) => showAppSheet<Track>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => _SongPicker(library: c.library),
  );
}

class _SongPicker extends StatefulWidget {
  const _SongPicker({required this.library});

  final List<Track> library;

  @override
  State<_SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<_SongPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final found = q.isEmpty
        ? widget.library
        : widget.library.where((t) => t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q)).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: tr.musicAlarmPickSong,
                prefixIcon: const Icon(Icons.search_rounded),
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: SmoothWheel(
              builder: (_, wheel) => ListView.builder(
                controller: wheel,
                itemCount: found.length,
                itemBuilder: (context, i) {
                  final t = found[i];
                  return ListTile(
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.of(context).pop(t),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
