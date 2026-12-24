import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/lyric_code.dart';
import '../../services/player_controller.dart';
import '../widgets/app_icon.dart';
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

/// The player, as a plugin's floating window.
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
    Widget key(IconData icon, String tooltip, VoidCallback? onPressed, {bool on = false, bool main = false}) => _Key(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
      on: on,
      main: main,
      narrow: narrow,
      color: color,
      background: background,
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
              const SizedBox(height: 2),
              PlayerSelect<({bool playing, bool queue, bool next, bool shuffle, LoopMode loop})>(
                select: (p) => (
                  playing: p.showsPlaying,
                  queue: p.queue.isNotEmpty,
                  next: p.hasNext,
                  shuffle: p.shuffle,
                  loop: p.loopMode,
                ),
                builder: (context, now, _) {
                  final keys = [
                    key(
                      Icons.shuffle_rounded,
                      now.shuffle ? tr.disableShuffle : tr.enableShuffle,
                      c.toggleShuffle,
                      on: now.shuffle,
                    ),
                    key(Icons.skip_previous_rounded, tr.previous, now.queue ? c.previous : null),
                    key(
                      now.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      now.playing ? tr.pause : tr.play,
                      c.canPlay ? c.togglePlay : null,
                      main: true,
                    ),
                    key(Icons.skip_next_rounded, tr.next, now.next ? c.next : null),
                    key(
                      now.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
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
                  if (narrow) {
                    return Row(
                      children: [for (final key in keys) Expanded(child: Center(child: key))],
                    );
                  }
                  return Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: keys),
                      _Volume(color: color, background: background),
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

/// A button of the player's window: a square key that lights up under the mouse, a solid block for play like the status
/// line's mode, and lit while what it switches is [on].
class _Key extends StatelessWidget {
  const _Key({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.on = false,
    this.main = false,
    required this.narrow,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool on, main, narrow;
  final Color Function(CodeKind kind) color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final lit = color(on ? CodeKind.string : CodeKind.call);
    final height = narrow ? 48.0 : 36.0;
    return Semantics(
      toggled: on ? true : null,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: narrow ? 26 : 22,
        padding: EdgeInsets.zero,
        style: ButtonStyle(
          fixedSize: WidgetStatePropertyAll(Size(main ? height * 1.5 : height * 1.1, height)),
          minimumSize: const WidgetStatePropertyAll(Size.zero),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(5))),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? color(CodeKind.comment).withValues(alpha: 0.45)
                : main
                ? background
                : lit,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? (main ? color(CodeKind.comment).withValues(alpha: 0.15) : Colors.transparent)
                : main
                ? lit
                : lit.withValues(alpha: on ? 0.16 : 0),
          ),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            final over = main ? background : lit;
            if (states.contains(WidgetState.pressed)) return over.withValues(alpha: 0.26);
            if (states.contains(WidgetState.hovered) || states.contains(WidgetState.focused)) {
              return over.withValues(alpha: 0.14);
            }
            return null;
          }),
        ),
        icon: AppIcon(icon),
      ),
    );
  }
}

/// The volume: mute, the bar, and how loud it is.
class _Volume extends StatelessWidget {
  const _Volume({required this.color, required this.background});

  final Color Function(CodeKind kind) color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    // Dragging moves the level alone; the controller only tells of a cast device's own volume.
    return PlayerSelect<({double? device, bool level})>(
      select: (p) => (
        device: p.casting ? p.volume : null,
        // DoP must reach the DAC untouched: its volume is the one to use.
        level: p.canSetVolume && (p.casting || p.audio.dopPlaying == null),
      ),
      builder: (context, now, _) => ValueListenableBuilder(
        valueListenable: c.volumeLevel,
        builder: (context, level, _) {
          final volume = (now.device ?? (now.level ? level : 1.0)).clamp(0.0, 1.0);
          return Listener(
            onPointerSignal: (e) {
              if (e is! PointerScrollEvent || e.scrollDelta.dy == 0 || !now.level) return;
              GestureBinding.instance.pointerSignalResolver.register(
                e,
                (_) => c.nudgeVolume(e.scrollDelta.dy < 0 ? 0.05 : -0.05),
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Key(
                  icon: volume == 0
                      ? Icons.volume_off_rounded
                      : volume < 0.5
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded,
                  tooltip: volume == 0 ? tr.unmute : tr.mute,
                  onPressed: now.level ? c.toggleMute : null,
                  narrow: false,
                  color: color,
                  background: background,
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 150,
                  child: _Bar(
                    label: tr.volume,
                    value: volume,
                    say: (v) => '${(v * 100).round()}%',
                    color: color,
                    step: 0.05,
                    live: true,
                    onStart: c.volumeDragStarted,
                    onChanged: now.level ? (v) => c.setVolume(v).ignore() : null,
                  ),
                ),
                ExcludeSemantics(
                  child: SizedBox(
                    width: 46,
                    child: Text(
                      '${(volume * 100).round()}%',
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      style: codeStyle(13).copyWith(color: color(CodeKind.number)),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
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

/// A slider the terminal way: a line, filled up to a block cursor. It follows the pointer from the press on.
class _Bar extends StatefulWidget {
  const _Bar({
    required this.label,
    required this.value,
    required this.say,
    required this.color,
    required this.step,
    this.live = false,
    this.onStart,
    this.onHeld,
    required this.onChanged,
  });

  final String label;
  final double value, step;

  /// A value as a screen reader says it.
  final String Function(double value) say;
  final Color Function(CodeKind kind) color;

  /// Every move of a drag counts, not only where it ends.
  final bool live;

  /// Told when a drag begins.
  final VoidCallback? onStart;

  /// Told where the pointer holds it, and null once it lets go without choosing.
  final ValueChanged<double?>? onHeld;
  final ValueChanged<double>? onChanged;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  /// Half the cursor at its widest: the line ends there, so the cursor stays inside at both ends.
  static const _inset = 5.0;

  /// Where the pointer holds it.
  double? _held;
  bool _hover = false;

  double _at(Offset p) {
    final width = (context.size?.width ?? 0) - 2 * _inset;
    return width <= 0 ? 0 : ((p.dx - _inset) / width).clamp(0.0, 1.0);
  }

  void _hold(double? at) {
    setState(() => _held = at);
    widget.onHeld?.call(at);
  }

  void _choose(double at) {
    setState(() => _held = null);
    widget.onChanged?.call(at);
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.onChanged;
    final on = change != null;
    final value = (_held ?? widget.value).clamp(0.0, 1.0);
    double by(double step) => (widget.value + step).clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: widget.label,
      value: widget.say(value),
      increasedValue: on ? widget.say(by(widget.step)) : null,
      decreasedValue: on ? widget.say(by(-widget.step)) : null,
      onIncrease: on ? () => change(by(widget.step)) : null,
      onDecrease: on ? () => change(by(-widget.step)) : null,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: on ? (d) => _choose(_at(d.localPosition)) : null,
          onHorizontalDragDown: on ? (d) => _hold(_at(d.localPosition)) : null,
          onHorizontalDragCancel: on ? () => _hold(null) : null,
          onHorizontalDragStart: on ? (_) => widget.onStart?.call() : null,
          onHorizontalDragUpdate: on
              ? (d) {
                  _hold(_at(d.localPosition));
                  if (widget.live) change(_held!);
                }
              : null,
          onHorizontalDragEnd: on ? (_) => _choose(_held ?? widget.value) : null,
          child: SizedBox(
            height: 32,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarPainter(
                value: value,
                inset: _inset,
                fill: widget.color(on ? CodeKind.call : CodeKind.comment),
                rest: widget.color(CodeKind.comment).withValues(alpha: 0.38),
                knob: widget.color(on ? CodeKind.plain : CodeKind.comment),
                big: on && (_hover || _held != null),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.value,
    required this.inset,
    required this.fill,
    required this.rest,
    required this.knob,
    required this.big,
  });

  final double value, inset;
  final Color fill, rest, knob;
  final bool big;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2, end = size.width - inset;
    final x = inset + (end - inset) * value;
    final thick = big ? 3.0 : 2.0;
    final paint = Paint();
    canvas.drawRect(Rect.fromLTRB(x, y - 1, end, y + 1), paint..color = rest);
    canvas.drawRect(Rect.fromLTRB(inset, y - thick, x, y + thick), paint..color = fill);
    final cursor = Rect.fromCenter(center: Offset(x, y), width: big ? 10 : 7, height: big ? 20 : 16);
    canvas.drawRRect(RRect.fromRectAndRadius(cursor, const Radius.circular(1.5)), paint..color = knob);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.value != value ||
      old.inset != inset ||
      old.fill != fill ||
      old.rest != rest ||
      old.knob != knob ||
      old.big != big;
}
