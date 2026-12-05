import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/listening_stats.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../../services/wrap.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_row.dart';
import 'wrap_page.dart';
import '../../services/language.dart';
import '../widgets/app_icon.dart';

/// "Your listening": what was played most this month, this year or ever, worked out from the history kept on this
/// device.
class ListeningStatsPage extends StatefulWidget {
  const ListeningStatsPage({super.key, this.history, this.now});

  /// For tests; the app's history by default.
  final PlayHistory? history;
  final DateTime? now;

  @override
  State<ListeningStatsPage> createState() => _ListeningStatsPageState();
}

class _ListeningStatsPageState extends State<ListeningStatsPage> {
  StatsPeriod _period = StatsPeriod.thisYear;
  (int, StatsPeriod, ListeningStats)? _cache;

  PlayHistory get _history => widget.history ?? PlayHistory.instance;

  ListeningStats _stats(DateTime now) {
    final cached = _cache;
    if (cached != null && cached.$1 == _history.revision && cached.$2 == _period) return cached.$3;
    final stats = ListeningStats.compute(_history, _period, now: now);
    _cache = (_history.revision, _period, stats);
    return stats;
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_history, c.libraryRevision]),
      builder: (context, _) => _build(context, c),
    );
  }

  Widget _build(BuildContext context, PlayerController c) {
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;
    final now = widget.now ?? DateTime.now();
    final stats = _stats(now);
    final library = {for (final t in c.library) t.id: t};
    Track trackFor(SongInfo s) => library[s.key] ?? s.toTrack();
    final pastYears = _history.years.where((y) => y != now.year).toList();
    final periods = [
      StatsPeriod.thisMonth,
      StatsPeriod.thisYear,
      StatsPeriod.allTime,
      for (final y in pastYears) StatsPeriod.ofYear(y),
    ];
    final wraps = MonthlyWrap.available(_history, now: now);
    final years = MonthlyWrap.yearsAvailable(_history, now: now);
    final thisMonth = WrapMonth.of(now);
    final soFarReady = MonthlyWrap.playsIn(_history, thisMonth) >= MonthlyWrap.minPlaysSoFar;

    return PageScaffold(
      title: tr.yourListening,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.yourListening, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(tr.yourListeningBody, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in periods)
                      ChoiceChip(
                        label: Text(p.label),
                        selected: _period == p,
                        onSelected: (_) => setState(() => _period = p),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                if (stats.isEmpty)
                  _Empty(history: _history)
                else ...[
                  _Totals(stats: stats),
                  const SizedBox(height: 24),
                  Text(tr.listeningTime, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  _BarChart(bars: stats.bars),
                  const SizedBox(height: 24),
                  _ListeningHeatmap(
                    history: _history,
                    now: now,
                    trackFor: trackFor,
                    onPlay: (tracks, index, label) => c.playList(tracks, index, from: label),
                  ),
                  const SizedBox(height: 28),
                  _Section(
                    title: tr.topSongs,
                    children: [
                      for (final (i, s) in stats.topSongs.indexed)
                        _Row(
                          rank: i + 1,
                          art: Artwork(track: trackFor(s.sample), size: 48),
                          title: s.title,
                          subtitle: s.subtitle,
                          trailing: _plays(s.plays),
                          onTap: () {
                            if (s.sample.imported) {
                              _playImported(context, c, s.sample, tr.wrapTopSongs);
                              return;
                            }
                            final playable = [
                              for (final t in stats.topSongs)
                                if (!t.sample.imported) t.sample,
                            ];
                            c.playList(
                              [for (final t in playable) trackFor(t)],
                              playable.indexOf(s.sample),
                              from: tr.wrapTopSongs,
                            );
                          },
                        ),
                    ],
                  ),
                  _Section(
                    title: tr.topArtists,
                    children: [
                      for (final (i, a) in stats.topArtists.take(6).indexed)
                        _Row(
                          rank: i + 1,
                          art: Artwork(track: trackFor(a.sample), size: 48, circle: true),
                          title: a.title,
                          subtitle: formatListened(a.listened),
                          trailing: _plays(a.plays),
                          onTap: () => _openArtist(context, c, a, trackFor(a.sample)),
                        ),
                    ],
                  ),
                  _Section(
                    title: tr.topAlbums,
                    children: [
                      for (final (i, a) in stats.topAlbums.take(6).indexed)
                        _Row(
                          rank: i + 1,
                          art: Artwork(track: trackFor(a.sample), size: 48),
                          title: a.title,
                          subtitle: a.subtitle,
                          trailing: _plays(a.plays),
                          onTap: () => _openAlbum(context, c, a, trackFor(a.sample)),
                        ),
                    ],
                  ),
                ],
                if (years.isNotEmpty)
                  _Section(
                    title: tr.yourYearlyWraps,
                    children: [
                      for (final y in years)
                        _Row(
                          art: const _Glyph(Icons.celebration_outlined),
                          title: tr.wrapMonthInMusic(y.name),
                          subtitle: y.year == now.year ? tr.thisYearUpToNow : y.label,
                          onTap: () => openWrap(
                            context,
                            // The running year: its Wrap up to this moment.
                            WrapPage(month: y, history: widget.history, now: y.year == now.year ? now : null),
                          ),
                        ),
                    ],
                  ),
                _Section(
                  title: tr.yourMonthlyWraps,
                  children: [
                    // Recomputed each time it is opened, up to that moment.
                    _Row(
                      art: const _Glyph(Icons.auto_awesome_motion_outlined),
                      title: tr.wrapSoFar(thisMonth.name),
                      subtitle: soFarReady ? tr.thisMonthUpToNow : tr.playFewSongsWrapShort,
                      onTap: soFarReady
                          ? () => openWrap(
                              context,
                              WrapPage(month: thisMonth, history: widget.history, now: widget.now ?? DateTime.now()),
                            )
                          : null,
                    ),
                    for (final m in wraps.take(24))
                      _Row(
                        art: const _Glyph(Icons.auto_awesome_motion_outlined),
                        title: tr.wrapMonthInMusic(m.name),
                        subtitle: m.label,
                        onTap: () => openWrap(context, WrapPage(month: m, history: widget.history)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static String _plays(int n) => tr.playsPlural(n);

  void _openArtist(BuildContext context, PlayerController c, RankedItem item, Track sample) {
    final open = openArtist(context, c, sample);
    if (open != null) {
      open();
    } else {
      _playSample(context, c, sample, item.title);
    }
  }

  void _playSample(BuildContext context, PlayerController c, Track sample, String from) {
    if (sample.id.startsWith('imported:')) {
      _playImported(context, c, SongInfo.of(sample), from);
    } else {
      c.playList([sample], 0, from: from);
    }
  }

  /// A song brought in from Last.fm or ListenBrainz with no file or video here: found on YouTube Music first.
  Future<void> _playImported(BuildContext context, PlayerController c, SongInfo song, String from) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final found = (await c.ytMusic.searchSongs('${song.artist} ${song.title}')).firstOrNull;
      if (found != null) return await c.playList([found], 0, from: from);
    } catch (e) {
      debugPrint('Looking up ${song.title}: $e');
    }
    messenger?.showSnackBar(SnackBar(content: Text(tr.couldntFindSong(song.title))));
  }

  void _openAlbum(BuildContext context, PlayerController c, RankedItem item, Track sample) {
    final album =
        c.albums.where((a) => a.title == item.title && a.subtitle == item.subtitle).firstOrNull ??
        c.albums.where((a) => a.title == item.title).firstOrNull;
    if (album != null) {
      ShellScope.of(context).openCollection(album);
    } else {
      _playSample(context, c, sample, item.title);
    }
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.history});
  final PlayHistory history;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      history.enabled ? tr.statsNothingYet : tr.historyOff,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals({required this.stats});
  final ListeningStats stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget cell(String value, String label) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        Text(label, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
      ],
    );
    return Wrap(
      spacing: 40,
      runSpacing: 16,
      children: [
        cell(formatListened(stats.listened), tr.statsListened),
        cell('${stats.songs}', tr.statsSongsUnit(stats.songs)),
        cell('${stats.plays}', tr.statsPlaysUnit(stats.plays)),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => children.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        );
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: DecoratedBox(
      decoration: BoxDecoration(color: AppColors.hover, borderRadius: BorderRadius.circular(4)),
      child: AppIcon(icon, color: AppColors.textPrimary),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.art,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.rank,
    this.trailing,
  });

  final int? rank;
  final Widget art;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final row = InkWell(
      borderRadius: BorderRadius.circular(6),
      hoverColor: AppColors.tile,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            if (rank != null)
              SizedBox(
                width: 28,
                child: Text('$rank', style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
              ),
            art,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (trailing != null) Text(trailing!, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
    return onTap == null ? Opacity(opacity: 0.5, child: row) : row;
  }
}

/// Listening time as plain bars: a month by day, a year by month, all time by year.
class _BarChart extends StatelessWidget {
  const _BarChart({required this.bars});
  final List<StatsBar> bars;

  @override
  Widget build(BuildContext context) {
    final peak = bars.fold<int>(0, (m, b) => b.listened.inSeconds > m ? b.listened.inSeconds : m);
    return Semantics(
      label: tr.listeningTimeChart(
        bars.where((b) => b.listened > Duration.zero).map((b) => '${b.name}: ${formatListened(b.listened)}').join('. '),
      ),
      child: ExcludeSemantics(
        child: SizedBox(
          height: 150,
          width: double.infinity,
          child: CustomPaint(
            painter: _BarPainter(
              bars: bars,
              bar: AppColors.accent,
              empty: AppColors.tile,
              label: AppColors.textSecondary,
              peak: peak,
              labelStyle: Theme.of(context).textTheme.labelSmall ?? const TextStyle(fontSize: 11),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.bars,
    required this.bar,
    required this.empty,
    required this.label,
    required this.peak,
    required this.labelStyle,
  });

  final List<StatsBar> bars;
  final Color bar;
  final Color empty;
  final Color label;
  final int peak;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    const labelHeight = 20.0;
    final chartHeight = size.height - labelHeight;
    final slot = size.width / bars.length;
    final barWidth = (slot * 0.62).clamp(2.0, 36.0);
    // Dense charts (a month by day) name every few bars only.
    final every = slot >= 28 ? 1 : (slot >= 14 ? 2 : 5);
    for (final (i, b) in bars.indexed) {
      final x = i * slot + (slot - barWidth) / 2;
      final h = peak == 0 ? 0.0 : chartHeight * (b.listened.inSeconds / peak);
      final minimum = b.listened > Duration.zero ? 3.0 : 2.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, chartHeight - (h < minimum ? minimum : h), barWidth, h < minimum ? minimum : h),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, Paint()..color = b.listened > Duration.zero ? bar : empty);
      if (i % every == 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: b.label,
            style: labelStyle.copyWith(color: label),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(i * slot + (slot - tp.width) / 2, chartHeight + 6));
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.bars != bars || old.bar != bar || old.empty != empty || old.label != label || old.peak != peak;
}

/// GitHub-style Material 3 Listening Calendar Heatmap: tap any day to inspect & replay songs heard that day.
class _ListeningHeatmap extends StatefulWidget {
  const _ListeningHeatmap({required this.history, required this.now, required this.trackFor, required this.onPlay});

  final PlayHistory history;
  final DateTime now;
  final Track Function(SongInfo) trackFor;
  final void Function(List<Track> tracks, int index, String from) onPlay;

  @override
  State<_ListeningHeatmap> createState() => _ListeningHeatmapState();
}

class _ListeningHeatmapState extends State<_ListeningHeatmap> {
  DateTime? _selectedDay;

  static int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static String _formatDate(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    // 26 full weeks ending on the current week's Sunday.
    final endSunday = today.add(Duration(days: DateTime.sunday - today.weekday));
    const weeks = 26;
    final startMonday = endSunday.subtract(const Duration(days: weeks * 7 - 1));
    final startEpoch = startMonday.millisecondsSinceEpoch ~/ 1000;

    final counts = <int, int>{};
    final heard = <int, int>{};
    var maxCount = 0;
    for (var i = 0; i < widget.history.length; i++) {
      final sec = widget.history.atSec(i);
      if (sec < startEpoch) continue;
      final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
      final k = _dayKey(dt);
      final next = (counts[k] ?? 0) + 1;
      counts[k] = next;
      heard[k] = (heard[k] ?? 0) + widget.history.heardSec(i);
      if (next > maxCount) maxCount = next;
    }

    Color cellColor(int count) {
      if (count <= 0 || maxCount == 0) return cs.surfaceContainerHighest;
      final ratio = count / maxCount;
      if (ratio <= 0.25) return cs.primaryContainer.withValues(alpha: 0.55);
      if (ratio <= 0.5) return cs.primaryContainer;
      if (ratio <= 0.75) return cs.primary.withValues(alpha: 0.72);
      return cs.primary;
    }

    final activeDays = counts.length;
    final selected = _selectedDay;
    List<({SongInfo song, int plays, int seconds})> selectedSongs = const [];
    if (selected != null) {
      final targetKey = _dayKey(selected);
      final map = <String, ({SongInfo song, int plays, int seconds})>{};
      for (var i = 0; i < widget.history.length; i++) {
        final dt = DateTime.fromMillisecondsSinceEpoch(widget.history.atSec(i) * 1000);
        if (_dayKey(dt) != targetKey) continue;
        final info = widget.history.songInfo(widget.history.songIndex(i));
        final prev = map[info.key];
        map[info.key] = (
          song: info,
          plays: (prev?.plays ?? 0) + 1,
          seconds: (prev?.seconds ?? 0) + widget.history.heardSec(i),
        );
      }
      selectedSongs = map.values.toList()..sort((a, b) => b.plays.compareTo(a.plays));
    }

    const dayLabels = ['M', '', 'W', '', 'F', '', 'S'];

    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppIcon(Icons.calendar_month_rounded, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Music Calendar', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Text(tr.activeDaysCount(activeDays), style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      for (final label in dayLabels)
                        SizedBox(
                          width: 18,
                          height: 16,
                          child: Center(
                            child: Text(
                              label,
                              style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontSize: 10),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  for (var w = 0; w < weeks; w++)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Column(
                        children: [
                          for (var d = 0; d < 7; d++)
                            Builder(
                              builder: (context) {
                                final date = startMonday.add(Duration(days: w * 7 + d));
                                final future = date.isAfter(today);
                                final k = _dayKey(date);
                                final count = future ? 0 : (counts[k] ?? 0);
                                final isSelected = selected != null && _dayKey(selected) == k;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Tooltip(
                                    message: future
                                        ? ''
                                        : '${_formatDate(date)} • $count ${count == 1 ? 'play' : 'plays'}',
                                    child: GestureDetector(
                                      onTap: future
                                          ? null
                                          : () => setState(() => _selectedDay = isSelected ? null : date),
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          color: future ? Colors.transparent : cellColor(count),
                                          borderRadius: BorderRadius.circular(3.5),
                                          border: isSelected ? Border.all(color: cs.onSurface, width: 1.5) : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.heatmapTapHint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 8),
                Text(tr.heatmapLess, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontSize: 10)),
                const SizedBox(width: 4),
                for (final c in [
                  cs.surfaceContainerHighest,
                  cs.primaryContainer.withValues(alpha: 0.55),
                  cs.primaryContainer,
                  cs.primary.withValues(alpha: 0.72),
                  cs.primary,
                ])
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2.5)),
                  ),
                const SizedBox(width: 4),
                Text(tr.heatmapMore, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontSize: 10)),
              ],
            ),
            if (selected != null) ...[
              const SizedBox(height: 12),
              Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_formatDate(selected)} • ${counts[_dayKey(selected)] ?? 0} plays (${formatListened(Duration(seconds: heard[_dayKey(selected)] ?? 0))})',
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const AppIcon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _selectedDay = null),
                  ),
                ],
              ),
              if (selectedSongs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No plays recorded on this day.',
                    style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                )
              else
                for (final (idx, entry) in selectedSongs.take(8).indexed)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Artwork(track: widget.trackFor(entry.song), size: 40),
                    title: Text(entry.song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(entry.song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text(
                      '${entry.plays}×',
                      style: text.labelMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
                    ),
                    onTap: () {
                      final tracks = [for (final s in selectedSongs) widget.trackFor(s.song)];
                      widget.onPlay(tracks, idx, _formatDate(selected));
                    },
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
