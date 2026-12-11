import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../platform/host.dart';
import '../../services/language.dart';
import '../../services/music_alarm.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/frosted.dart';
import '../widgets/page_scaffold.dart';
import 'sound_settings.dart' show SettingsCard, SettingsSection, settingsMuted;

/// What the alarm plays.
enum _Sound { queue, playlist, song }

/// Settings › Music alarm: when it rings, on which days (or once), what plays, and how it fades in.
class MusicAlarmPage extends StatelessWidget {
  const MusicAlarmPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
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
                final cfg = alarm.config;
                final next = alarm.nextFire;
                final song = cfg.trackId == null ? null : c.library.where((t) => t.id == cfg.trackId).firstOrNull;
                final sound = song != null
                    ? _Sound.song
                    : cfg.playlistId != null && c.playlists.any((p) => p.id == cfg.playlistId)
                    ? _Sound.playlist
                    : _Sound.queue;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsCard(
                      children: [
                        SwitchListTile(
                          key: const ValueKey('music-alarm-on'),
                          title: Text(
                            tr.musicAlarmTitle,
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            next == null
                                ? tr.musicAlarmSummary
                                : tr.musicAlarmNext('${material.formatMediumDate(next)} ${cfg.formattedTime()}'),
                            style: muted,
                          ),
                          value: cfg.enabled,
                          onChanged: (v) => alarm.update(cfg.copyWith(enabled: v)),
                        ),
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
                                await alarm.update(
                                  alarm.config.copyWith(hour: picked.hour, minute: picked.minute, enabled: true),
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
                      ],
                    ),
                    SettingsSection(
                      title: tr.musicAlarmRepeat,
                      child: SettingsCard(
                        children: [
                          SwitchListTile(
                            key: const ValueKey('music-alarm-repeat'),
                            title: Text(tr.musicAlarmRepeat),
                            subtitle: Text(
                              cfg.repeats ? tr.musicAlarmRepeatDays : tr.musicAlarmRepeatOnce,
                              style: muted,
                            ),
                            value: cfg.repeats,
                            onChanged: (on) =>
                                alarm.update(cfg.copyWith(weekdays: on ? const {1, 2, 3, 4, 5, 6, 7} : const {})),
                          ),
                          if (cfg.repeats)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  for (var day = 1; day <= 7; day++)
                                    FilterChip(
                                      // narrowWeekdays starts on Sunday; ISO days run Monday (1) to Sunday (7).
                                      label: Text(material.narrowWeekdays[day % 7]),
                                      tooltip: material.narrowWeekdays[day % 7],
                                      selected: cfg.weekdays.contains(day),
                                      showCheckmark: false,
                                      onSelected: (on) {
                                        final days = {...cfg.weekdays};
                                        on ? days.add(day) : days.remove(day);
                                        alarm.update(cfg.copyWith(weekdays: days));
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    SettingsSection(
                      title: tr.musicAlarmSound,
                      child: SettingsCard(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                            child: SegmentedButton<_Sound>(
                              showSelectedIcon: false,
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
                                    await alarm.update(cfg.copyWith(clearPlaylist: true, clearTrack: true));
                                  case _Sound.playlist:
                                    await alarm.update(
                                      cfg.copyWith(playlistId: c.playlists.first.id, clearTrack: true),
                                    );
                                  case _Sound.song:
                                    final t = await _pickSong(context, c);
                                    if (t != null) await alarm.update(cfg.copyWith(trackId: t.id, clearPlaylist: true));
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
                                  for (final pl in c.playlists) DropdownMenuItem(value: pl.id, child: Text(pl.name)),
                                ],
                                onChanged: (id) => alarm.update(cfg.copyWith(playlistId: id, clearTrack: true)),
                              ),
                            ),
                          if (sound == _Sound.song && song != null)
                            ListTile(
                              title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(song.artist, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: TextButton(
                                onPressed: () async {
                                  final t = await _pickSong(context, c);
                                  if (t != null) await alarm.update(alarm.config.copyWith(trackId: t.id));
                                },
                                child: Text(tr.musicAlarmPickSong),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: Row(
                              children: [
                                Expanded(child: Text(tr.musicAlarmFadeIn, style: text.titleSmall)),
                                Text('${cfg.fadeInSeconds} s', style: muted),
                              ],
                            ),
                          ),
                          Slider(
                            value: cfg.fadeInSeconds.toDouble(),
                            min: 0,
                            max: 60,
                            divisions: 12,
                            onChanged: (v) => alarm.update(cfg.copyWith(fadeInSeconds: v.round())),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (alarm.ringing)
                      FilledButton.icon(
                        key: const ValueKey('music-alarm-stop'),
                        onPressed: alarm.stop,
                        icon: const Icon(Icons.alarm_off_rounded),
                        label: Text(tr.musicAlarmStop),
                      )
                    else
                      OutlinedButton.icon(
                        key: const ValueKey('music-alarm-test'),
                        onPressed: alarm.ring,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(tr.musicAlarmTest),
                      ),
                    if (Host.isAndroid) ...[const SizedBox(height: 12), Text(tr.musicAlarmClosedHint, style: muted)],
                  ],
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
            child: ListView.builder(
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
        ],
      ),
    );
  }
}
