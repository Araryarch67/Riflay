import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:riflay/main.dart' as app;

String ms(Iterable<int> v, double q) { final l = v.toList()..sort(); return l.isEmpty ? '-' : (l[(l.length * q).floor().clamp(0, l.length - 1)] / 1000).toStringAsFixed(1); }
Future<void> run(String name, int secs) async {
  final t = <FrameTiming>[];
  void cb(List<FrameTiming> x) => t.addAll(x);
  SchedulerBinding.instance.addTimingsCallback(cb);
  final view = PlatformDispatcher.instance.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  final at = Offset(size.width * .45, size.height * .6);
  final sw = Stopwatch()..start();
  var i = 0;
  while (sw.elapsedMilliseconds < secs * 1000) {
    if (name.startsWith('scroll')) {
      final down = (sw.elapsedMilliseconds ~/ 1000).isEven;
      GestureBinding.instance.handlePointerEvent(PointerScrollEvent(position: at, scrollDelta: Offset(0, down ? 53 : -53), kind: PointerDeviceKind.mouse, device: 77));
      i++;
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
  await Future<void>.delayed(const Duration(milliseconds: 1200));
  SchedulerBinding.instance.removeTimingsCallback(cb);
  raw(t);
  final b = t.map((f) => f.buildDuration.inMicroseconds), r = t.map((f) => f.rasterDuration.inMicroseconds);
  final fin = t.map((f) => f.timestampInMicroseconds(FramePhase.rasterFinish)).toList();
  final gaps = [for (var k = 1; k < fin.length; k++) fin[k] - fin[k - 1]];
  print('PROBE $name ${(t.length / secs).toStringAsFixed(1)} fps  build p50/p95 ${ms(b, .5)}/${ms(b, .95)}  raster ${ms(r, .5)}/${ms(r, .95)}  gap ${ms(gaps, .5)}/${ms(gaps, .95)}/max ${ms(gaps, 1)}  $size x${view.devicePixelRatio}');
}

void raw(List<FrameTiming> t) {
  final z = t.first.timestampInMicroseconds(FramePhase.vsyncStart);
  for (final f in t.skip(20).take(14)) { print('RAW ' + FramePhase.values.take(5).map((p) => ((f.timestampInMicroseconds(p) - z) / 1000).toStringAsFixed(1)).join(' ')); }
}
class Box extends StatefulWidget { const Box({super.key}); @override State<Box> createState() => _B(); }
class _B extends State<Box> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  @override Widget build(BuildContext x) => Directionality(textDirection: TextDirection.ltr, child: ColoredBox(color: const Color(0xFF202020), child: Align(alignment: Alignment.topLeft, child: AnimatedBuilder(animation: c, builder: (_, _) => Padding(padding: EdgeInsets.only(left: 400 * c.value), child: const SizedBox(width: 80, height: 80, child: ColoredBox(color: Color(0xFFFF0000))))))));
}

Future<void> main(List<String> args) async {
  unawaited(Future<void>.delayed(const Duration(seconds: 17), () async { await run('still', 3); await run('scroll', 6); print('PROBE done'); }));
  if (Platform.environment['BOX'] == '1') { runApp(const Box()); return; }
  await app.main(args);
}
