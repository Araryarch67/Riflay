import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/music_alarm.dart';
import '../player_scope.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart' show AccentBuilder;
import '../widgets/faded_cover.dart';

/// What a ringing Music alarm looks like: over everything (and the lock screen, on Android), the cover blurred behind
/// a big clock, the song, Snooze, and a thumb to slide to stop it. Back does nothing; stopping or snoozing closes it.
class AlarmWakePage extends StatefulWidget {
  const AlarmWakePage({super.key});

  @override
  State<AlarmWakePage> createState() => _AlarmWakePageState();
}

class _AlarmWakePageState extends State<AlarmWakePage> {
  late Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    MusicAlarm.instance.showOverLock(true);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _clock.cancel();
    MusicAlarm.instance.showOverLock(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alarm = MusicAlarm.instance;
    final time = '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    return PopScope(
      canPop: false,
      child: PlayerSelect<Track?>(
        select: (c) => c.currentTrack,
        builder: (context, track, _) => AccentBuilder(
          track: track,
          builder: (context, accent) {
            final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark);
            final text = Theme.of(context).textTheme;
            return Theme(
              data: Theme.of(context).copyWith(colorScheme: scheme),
              child: Material(
                color: scheme.surface,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (track != null) FadedCover(track: track, darken: 0.6, sharp: false),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 48, 28, 32),
                        child: Column(
                          children: [
                            AppIcon(Icons.alarm_rounded, size: 28, color: scheme.primary),
                            const SizedBox(height: 8),
                            Text(
                              time,
                              style: text.displayLarge?.copyWith(
                                fontSize: 88,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            Text(tr.musicAlarmTitle, style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
                            const Spacer(),
                            if (track != null) ...[
                              Text(
                                track.title,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: text.headlineSmall?.copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                            const SizedBox(height: 32),
                            OutlinedButton.icon(
                              key: const ValueKey('alarm-snooze'),
                              onPressed: alarm.snooze,
                              icon: const AppIcon(Icons.snooze_rounded),
                              label: Text(tr.musicAlarmSnooze(MusicAlarm.snoozeMinutes)),
                            ),
                            const SizedBox(height: 20),
                            SlideToStop(label: tr.musicAlarmSlideToStop, onDone: () => stopAlarm(context)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Stops the ringing alarm; one with a challenge only once its two sums are solved.
Future<void> stopAlarm(BuildContext context) async {
  final alarm = MusicAlarm.instance;
  if (!(alarm.ringingAlarm?.challenge ?? false)) return alarm.stop();
  final solved = await showDialog<bool>(context: context, builder: (_) => const AlarmSums());
  if (solved == true) await alarm.stop();
}

/// Two sums of two-digit numbers in a row, answered on a number pad: awake enough to add up is awake.
class AlarmSums extends StatefulWidget {
  const AlarmSums({super.key, this.random});
  final math.Random? random;

  @override
  State<AlarmSums> createState() => _AlarmSumsState();
}

class _AlarmSumsState extends State<AlarmSums> {
  late final _random = widget.random ?? math.Random();
  late (int, int) _sum = _next();
  int _solved = 0;
  String _answer = '';
  bool _wrong = false;

  String get _shown => _answer.isEmpty ? '?' : _answer;

  (int, int) _next() => (10 + _random.nextInt(90), 10 + _random.nextInt(90));

  void _press(String key) {
    setState(() {
      _wrong = false;
      if (key == '⌫') {
        if (_answer.isNotEmpty) _answer = _answer.substring(0, _answer.length - 1);
        return;
      }
      if (key != '✓') {
        if (_answer.length < 3) _answer += key;
        return;
      }
      if (int.tryParse(_answer) == _sum.$1 + _sum.$2) {
        if (++_solved == 2) return Navigator.pop(context, true);
        _sum = _next();
      } else {
        _wrong = true;
      }
      _answer = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(tr.musicAlarmSolve(_solved + 1)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${_sum.$1} + ${_sum.$2} = $_shown', style: text.headlineMedium),
          if (_wrong) Text(tr.musicAlarmWrong, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 12),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['⌫', '0', '✓'],
          ])
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final k in row)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: SizedBox(
                      width: 64,
                      height: 52,
                      child: FilledButton.tonal(
                        key: ValueKey('sum-$k'),
                        onPressed: () => _press(k),
                        child: Text(k, style: text.titleLarge),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr.cancel))],
    );
  }
}

/// A thumb slid across its track to the end to act: an alarm isn't stopped by a sleepy brush of the screen.
class SlideToStop extends StatefulWidget {
  const SlideToStop({super.key, required this.label, required this.onDone});

  final String label;
  final VoidCallback onDone;

  @override
  State<SlideToStop> createState() => _SlideToStopState();
}

class _SlideToStopState extends State<SlideToStop> {
  double _x = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const height = 64.0;
    return LayoutBuilder(
      builder: (context, box) {
        final room = (box.maxWidth - height).clamp(1.0, double.infinity);
        return Semantics(
          button: true,
          label: widget.label,
          onTap: widget.onDone,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(height / 2),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Center(
                  child: Opacity(
                    opacity: (1 - _x / room).clamp(0.0, 1.0),
                    child: Text(
                      widget.label,
                      style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Positioned(
                  left: _x,
                  child: GestureDetector(
                    key: const ValueKey('alarm-slide'),
                    onHorizontalDragUpdate: (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, room)),
                    onHorizontalDragEnd: (_) {
                      if (_x >= room * 0.85) {
                        widget.onDone();
                      } else {
                        setState(() => _x = 0);
                      }
                    },
                    child: Container(
                      width: height,
                      height: height,
                      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                      child: AppIcon(Icons.alarm_off_rounded, color: scheme.onPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
