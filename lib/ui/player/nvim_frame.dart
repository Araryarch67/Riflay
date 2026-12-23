import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/lyric_code.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart' show formatDuration;

/// What an editor says of a word half typed: the language server's error, and the names it could become.
typedef CodeHint = ({String? error, List<String> names});

const CodeHint noHint = (error: null, names: []);

/// The red of an error, whatever the cover.
const codeError = Color(0xFFFF6B6B);

/// Where the cursor of the Lyric code mode is: its line (-1 before the first), how much of it is typed, whether the
/// cursor shows, what the editor says, and whether the line is done.
typedef CodeCursor = ({int line, int characters, bool cursor, CodeHint hint, bool saved, bool normal});

/// What the player calls itself as a plugin: a name, the same in every language.
const _plugin = 'riflay.nvim';

/// Narrower than this the Lyric code mode is laid out for a phone.
const codeNarrow = 600.0;

bool _narrow(BuildContext context) => MediaQuery.sizeOf(context).width < codeNarrow;

/// The type of the Lyric code mode.
TextStyle codeStyle(double size) => TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: const ['Cascadia Mono', 'Consolas', 'Menlo', 'DejaVu Sans Mono', 'Courier New'],
  fontSize: size,
  height: 1.2,
  letterSpacing: 0,
);

/// Neovim around the Lyric code mode's page: the open file's tab, the player as a plugin's window (it stands in for the
/// player bar, which is hidden here), and the status line.
class NvimFrame extends StatelessWidget {
  const NvimFrame({
    super.key,
    required this.track,
    required this.file,
    required this.color,
    required this.background,
    required this.cursor,
    this.leading,
    this.trailing,
    required this.child,
  });

  final Track track;
  final String file;
  final Color Function(CodeKind kind) color;
  final Color background;
  final ValueListenable<CodeCursor> cursor;

  /// Buttons at the ends of the row of tabs.
  final Widget? leading, trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabs(),
        Expanded(child: child),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: _PlayerWindow(track: track, color: color, background: background),
            ),
          ),
        ),
        ExcludeSemantics(child: _statusLine()),
        ExcludeSemantics(child: _commandLine(_narrow(context))),
      ],
    ),
  );

  Widget _tabs() {
    final call = color(CodeKind.call), dim = color(CodeKind.comment);
    Widget tab(String text, {required bool open}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: open ? call.withValues(alpha: 0.1) : null,
        border: Border(left: BorderSide(color: open ? call : Colors.transparent, width: 2)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: codeStyle(13).copyWith(color: open ? color(CodeKind.plain) : dim),
      ),
    );
    return ColoredBox(
      color: call.withValues(alpha: 0.05),
      child: Row(
        children: [
          ?leading,
          Expanded(
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Flexible(child: tab('$file ●', open: true)),
                  // With buttons in the row the song's name needs the room.
                  if (leading == null) Flexible(child: tab(_plugin, open: false)),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _statusLine() => ValueListenableBuilder(
    valueListenable: cursor,
    builder: (context, at, _) {
      final mode = color(at.normal ? CodeKind.string : CodeKind.call);
      Widget part(String label, {Color? on, Color? text}) => Container(
        color: on,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: codeStyle(12.5).copyWith(
            color: on == mode ? background : text ?? color(CodeKind.punctuation),
            fontWeight: on == mode ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      );
      return ColoredBox(
        color: mode.withValues(alpha: 0.08),
        child: Row(
          children: [
            part(at.normal ? 'NORMAL' : 'INSERT', on: mode),
            Expanded(child: part(file)),
            part(at.hint.error == null ? 'E:0' : 'E:1', text: at.hint.error == null ? null : codeError),
            if (MediaQuery.sizeOf(context).width > 480) part('tsserver'),
            part('${at.line + 1}:${at.characters + 1}', on: mode),
          ],
        ),
      );
    },
  );

  /// The file is written each time a line is done.
  Widget _commandLine(bool narrow) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 3, 10, 5),
    child: ValueListenableBuilder(
      valueListenable: cursor,
      builder: (context, at, _) {
        // No room for it beside the code on a phone.
        final error = narrow ? at.hint.error : null;
        return Text(
          error ?? (at.saved ? ':w  "$file" ${at.line + 1}L written' : (at.normal ? '' : '-- INSERT --')),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: codeStyle(12.5).copyWith(color: error == null ? color(CodeKind.comment) : codeError),
        );
      },
    ),
  );
}

/// The player, drawn with a terminal's characters.
class _PlayerWindow extends StatelessWidget {
  const _PlayerWindow({required this.track, required this.color, required this.background});

  final Track track;
  final Color Function(CodeKind kind) color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = codeStyle(13.5);
    final narrow = _narrow(context);
    Widget key(String label, String tooltip, VoidCallback? onPressed, {bool on = false}) => Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        button: true,
        toggled: on ? true : null,
        excludeSemantics: true,
        onTap: onPressed,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: narrow ? const Size(48, 48) : const Size(44, 36),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            shape: const RoundedRectangleBorder(),
            foregroundColor: color(on ? CodeKind.string : CodeKind.call),
            disabledForegroundColor: color(CodeKind.comment).withValues(alpha: 0.5),
            textStyle: text.copyWith(fontWeight: FontWeight.w700, fontSize: narrow ? 16 : null),
          ),
          child: FittedBox(child: Text('[$label]', maxLines: 1)),
        ),
      ),
    );
    return Stack(
      children: [
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          decoration: BoxDecoration(
            border: Border.all(color: color(CodeKind.call).withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: track.title,
                      style: TextStyle(color: color(CodeKind.plain), fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: '  -- ${track.artist}',
                      style: TextStyle(color: color(CodeKind.comment)),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text,
              ),
              const SizedBox(height: 4),
              _Progress(color: color),
              PlayerSelect<
                ({bool playing, bool queue, bool next, bool shuffle, LoopMode loop, double volume, bool level})
              >(
                select: (p) => (
                  playing: p.showsPlaying,
                  queue: p.queue.isNotEmpty,
                  next: p.hasNext,
                  shuffle: p.shuffle,
                  loop: p.loopMode,
                  volume: p.volume,
                  level: p.canSetVolume,
                ),
                builder: (context, now, _) {
                  final keys = [
                    key('<<', tr.previous, now.queue ? c.previous : null),
                    key(now.playing ? '||' : '|>', now.playing ? tr.pause : tr.play, c.canPlay ? c.togglePlay : null),
                    key('>>', tr.next, now.next ? c.next : null),
                    key('~', now.shuffle ? tr.disableShuffle : tr.enableShuffle, c.toggleShuffle, on: now.shuffle),
                    key(
                      now.loop == LoopMode.one ? 'o1' : 'o',
                      switch (now.loop) {
                        LoopMode.off => tr.enableRepeat,
                        LoopMode.all => tr.enableRepeatOne,
                        LoopMode.one => tr.disableRepeat,
                      },
                      c.cycleLoopMode,
                      on: now.loop != LoopMode.off,
                    ),
                  ];
                  // A phone has keys of its own for the volume.
                  if (narrow) return Row(children: [for (final key in keys) Expanded(child: key)]);
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(children: keys),
                      _Bar(
                        label: tr.volume,
                        value: now.volume,
                        say: (v) => '${(v * 100).round()}%',
                        cells: 10,
                        full: '|',
                        knob: '|',
                        rest: '.',
                        color: color,
                        before: 'vol ',
                        step: 0.05,
                        onChanged: now.level ? (v) => c.setVolume(v) : null,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        Positioned(
          left: 14,
          child: ExcludeSemantics(
            child: ColoredBox(
              color: background,
              child: Text(' $_plugin ', style: text.copyWith(color: color(CodeKind.string))),
            ),
          ),
        ),
      ],
    );
  }
}

/// How far the song is, on the player's own ticks: none while it is paused.
class _Progress extends StatefulWidget {
  const _Progress({required this.color});

  final Color Function(CodeKind kind) color;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  StreamSubscription<Duration>? _ticks;
  PlayerController? _player;
  Duration _at = Duration.zero;

  /// While it is dragged.
  double? _held;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = PlayerScope.read(context);
    if (identical(c, _player)) return;
    _player = c;
    _ticks?.cancel();
    _at = c.position;
    _ticks = c.positionUpdates().listen((p) {
      if (p.inSeconds != _at.inSeconds) setState(() => _at = p);
    });
  }

  @override
  void dispose() {
    _ticks?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _player!;
    final total = c.duration ?? Duration.zero;
    final value = _held ?? (total > Duration.zero ? (_at.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0) : 0.0);
    final time = codeStyle(13.5).copyWith(color: widget.color(CodeKind.number));
    final at = _held == null ? _at : total * _held!;
    return Row(
      children: [
        Text(formatDuration(at), style: time),
        const SizedBox(width: 10),
        Expanded(
          child: _Bar(
            label: tr.progressBar,
            value: value,
            say: (v) => formatDuration(total * v),
            full: '=',
            knob: '>',
            rest: '-',
            color: widget.color,
            step: 0.02,
            onHeld: (v) => setState(() => _held = v),
            onChanged: total > Duration.zero
                ? (v) {
                    setState(() {
                      _held = null;
                      _at = total * v;
                    });
                    c.seek(total * v);
                  }
                : null,
          ),
        ),
        const SizedBox(width: 10),
        Text(formatDuration(total), style: time),
      ],
    );
  }
}

/// A slider of characters: `[=====>-----]`, as many as fit, or [cells].
class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.value,
    required this.say,
    this.cells,
    required this.full,
    required this.knob,
    required this.rest,
    required this.color,
    this.before = '',
    required this.step,
    this.onHeld,
    required this.onChanged,
  });

  final String label, full, knob, rest, before;
  final double value, step;

  /// A value as a screen reader says it.
  final String Function(double value) say;
  final int? cells;
  final Color Function(CodeKind kind) color;

  /// Told while it is dragged; without it every move counts.
  final ValueChanged<double>? onHeld;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final style = codeStyle(13.5);
    final painter = TextPainter(
      text: TextSpan(text: '0' * 50, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final cell = painter.width / 50;
    painter.dispose();
    Widget bar(double width) {
      final count = cells ?? math.max(4, (width / cell).floor() - 2);
      final done = (value * count).round().clamp(0, count);
      final change = onChanged;
      double at(Offset p) => ((p.dx / cell - 1 - before.length) / count).clamp(0.0, 1.0);
      var held = value;
      return Semantics(
        slider: true,
        label: label,
        value: say(value),
        increasedValue: change == null ? null : say((value + step).clamp(0.0, 1.0)),
        decreasedValue: change == null ? null : say((value - step).clamp(0.0, 1.0)),
        onIncrease: change == null ? null : () => change((value + step).clamp(0.0, 1.0)),
        onDecrease: change == null ? null : () => change((value - step).clamp(0.0, 1.0)),
        excludeSemantics: true,
        child: MouseRegion(
          cursor: change == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: change == null ? null : (d) => change(at(d.localPosition)),
            onHorizontalDragUpdate: change == null ? null : (d) => (onHeld ?? change)(held = at(d.localPosition)),
            onHorizontalDragEnd: change == null || onHeld == null ? null : (d) => change(held),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(color: color(CodeKind.comment)),
                  children: [
                    TextSpan(text: '$before['),
                    TextSpan(
                      text: done == 0 ? '' : '${full * (done - 1)}$knob',
                      style: TextStyle(color: color(CodeKind.call), fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: '${rest * (count - done)}]'),
                  ],
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: style,
              ),
            ),
          ),
        ),
      );
    }

    return cells != null ? bar(0) : LayoutBuilder(builder: (context, box) => bar(box.maxWidth));
  }
}
