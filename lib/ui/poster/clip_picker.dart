import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/language.dart';
import '../widgets/app_icon.dart';

/// Where a clip of [lengthSec] seconds from [start] starts once kept inside a [total]-long song.
Duration clipStartIn(Duration start, int lengthSec, Duration total) {
  final last = math.max(0, total.inSeconds - lengthSec);
  return Duration(seconds: start.inSeconds.clamp(0, last));
}

/// The share-clip picker of music apps: a pill with the clip's length, and the song's waveform dragged under a
/// window that stays in the middle; a fill sweeps the window while the clip plays.
class ClipPicker extends StatefulWidget {
  const ClipPicker({
    super.key,
    required this.lengthSec,
    required this.onLength,
    this.total,
    this.start = Duration.zero,
    this.onStart,
    this.onSettled,
    this.bars,
    this.progress,
    this.lengths = const [5, 10, 15, 30],
  });

  final int lengthSec;
  final ValueChanged<int> onLength;

  /// The song's length; null shows only the length pill (no song picked).
  final Duration? total;
  final Duration start;
  final ValueChanged<Duration>? onStart;

  /// Called when a drag or wheel turn has moved the start, to replay the preview from there.
  final VoidCallback? onSettled;

  /// The song's loudness, 0-255 per bar over its whole length; null draws a flat placeholder (a stream).
  final Uint8List? bars;

  /// How far through the clip the preview is, 0-1; null while it isn't playing.
  final double? progress;
  final List<int> lengths;

  @override
  State<ClipPicker> createState() => _ClipPickerState();
}

class _ClipPickerState extends State<ClipPicker> {
  static const _height = 56.0;

  /// The start while dragging, in fractional seconds, so slow drags still add up.
  double? _drag;

  double _pxPerSec(double width) => width * 0.85 / widget.lengths.reduce(math.max);

  void _moveBy(double seconds) {
    final total = widget.total!;
    final last = math.max(0, total.inSeconds - widget.lengthSec).toDouble();
    final before = widget.start.inSeconds;
    final next = ((_drag ?? before.toDouble()) + seconds).clamp(0.0, last);
    _drag = next;
    final whole = next.round();
    if (whole == before) return;
    if (defaultTargetPlatform case TargetPlatform.android || TargetPlatform.iOS) {
      HapticFeedback.selectionClick();
    }
    widget.onStart?.call(Duration(seconds: whole));
  }

  void _settle() {
    _drag = null;
    widget.onSettled?.call();
  }

  String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pill = PopupMenuButton<int>(
      key: const ValueKey('posterClipLength'),
      tooltip: tr.posterClipLength,
      initialValue: widget.lengthSec,
      onSelected: widget.onLength,
      itemBuilder: (_) => [
        for (final sec in widget.lengths)
          PopupMenuItem(value: sec, key: ValueKey('posterClipLength$sec'), child: Text(tr.posterClipSeconds(sec))),
      ],
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr.posterClipSeconds(widget.lengthSec), style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              const AppIcon(Icons.expand_more_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
    final total = widget.total;
    if (total == null) return Center(child: pill);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final end = widget.start + Duration(seconds: widget.lengthSec);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        pill,
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            final pps = _pxPerSec(box.maxWidth);
            return Semantics(
              slider: true,
              label: tr.posterClipDrag,
              value: '${_mmss(widget.start)} → ${_mmss(end)}',
              increasedValue: '${_mmss(widget.start + const Duration(seconds: 1))} → ${_mmss(end + const Duration(seconds: 1))}',
              decreasedValue: '${_mmss(widget.start - const Duration(seconds: 1))} → ${_mmss(end - const Duration(seconds: 1))}',
              onIncrease: () {
                _moveBy(1);
                _settle();
              },
              onDecrease: () {
                _moveBy(-1);
                _settle();
              },
              child: Listener(
                onPointerSignal: (e) {
                  if (e is! PointerScrollEvent) return;
                  GestureBinding.instance.pointerSignalResolver.register(e, (e) {
                    final d = (e as PointerScrollEvent).scrollDelta;
                    final delta = d.dy != 0 ? d.dy : d.dx;
                    if (delta == 0) return;
                    _moveBy(delta.sign);
                    _settle();
                  });
                },
                child: GestureDetector(
                  key: const ValueKey('posterClipWave'),
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  // Dragging left brings later music under the window, as in the reference.
                  onHorizontalDragUpdate: (d) => _moveBy(-d.delta.dx / pps),
                  onHorizontalDragEnd: (_) => _settle(),
                  onHorizontalDragCancel: _settle,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: widget.lengthSec.toDouble()),
                    duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    builder: (context, window, _) => CustomPaint(
                      size: Size(box.maxWidth, _height),
                      painter: _WavePainter(
                        bars: widget.bars,
                        total: total.inMilliseconds / 1000,
                        start: widget.start.inMilliseconds / 1000,
                        window: window,
                        pxPerSec: pps,
                        progress: widget.progress,
                        outside: scheme.outline,
                        inside: scheme.onSurface,
                        fill: scheme.primary,
                        onFill: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.bars,
    required this.total,
    required this.start,
    required this.window,
    required this.pxPerSec,
    required this.progress,
    required this.outside,
    required this.inside,
    required this.fill,
    required this.onFill,
  });

  final Uint8List? bars;
  final double total, start, window, pxPerSec;
  final double? progress;
  final Color outside, inside, fill, onFill;

  @override
  void paint(Canvas canvas, Size size) {
    final winW = window * pxPerSec;
    final win = Rect.fromLTWH((size.width - winW) / 2, 0, winW, size.height);
    final frame = RRect.fromRectAndRadius(win.deflate(1.5), const Radius.circular(12));
    final fillRight = win.left + winW * (progress ?? 0).clamp(0.0, 1.0);
    if (progress != null) {
      canvas.save();
      canvas.clipRRect(frame);
      canvas.drawRect(Rect.fromLTRB(win.left, 0, fillRight, size.height), Paint()..color = fill);
      canvas.restore();
    }
    const step = 6.0, barW = 2.5;
    final pen = Paint();
    final mid = size.height / 2;
    final maxH = size.height - 18;
    final b = bars;
    for (var x = step / 2; x < size.width; x += step) {
      final t = start + (x - win.left) / pxPerSec;
      if (t < 0 || t > total) continue;
      final level = b == null || b.isEmpty ? 40 : b[(t / total * b.length).floor().clamp(0, b.length - 1)];
      final h = math.max(4.0, maxH * level / 255);
      final inWindow = x > win.left && x < win.right;
      pen.color = !inWindow ? outside : (x < fillRight ? onFill : inside);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, mid), width: barW, height: h), const Radius.circular(2)),
        pen,
      );
    }
    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = inside,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.bars != bars ||
      old.total != total ||
      old.start != start ||
      old.window != window ||
      old.pxPerSec != pxPerSec ||
      old.progress != progress ||
      old.inside != inside ||
      old.fill != fill;
}
