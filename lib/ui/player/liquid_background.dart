import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/cover_palette.dart';
import '../../services/layout_prefs.dart';
import '../../services/metadata.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../widgets/grain_overlay.dart';

/// The liquid's colours: the depths, the cover's own two, and where light catches it.
typedef LiquidColors = ({Color deep, Color base, Color accent, Color light});

/// [cover]'s colours as deep as white words over them need, whatever the cover; a grey cover stays grey.
LiquidColors liquidColors(CoverColors cover) {
  Color shade(Color color, double lightness, double most) {
    var c = HSLColor.fromColor(color);
    c = c.withLightness(lightness).withSaturation(c.saturation < 0.1 ? c.saturation : c.saturation.clamp(0.4, 0.85));
    while (c.toColor().computeLuminance() > most) {
      c = c.withLightness(c.lightness * 0.94);
    }
    return c.toColor();
  }

  return (
    deep: shade(cover.base, 0.07, 0.012),
    base: shade(cover.base, 0.27, 0.07),
    accent: shade(cover.accent, 0.38, 0.12),
    light: shade(Color.lerp(cover.accent, cover.base, 0.3)!, 0.56, 0.18),
  );
}

/// Liquid that slowly turns over in the colours of [track]'s cover while the song plays; it comes to rest with it.
/// Drawn small and stretched, since it has no edges to lose: a frame of it costs the graphics card next to nothing, and
/// what moves above it only a copy.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({super.key, required this.track, required this.accent});

  final Track track;

  /// Stands in until the cover's colours are known, and for a song without a cover.
  final Color accent;

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground> {
  static ui.FragmentProgram? _program, _grained;

  /// Where in its motion it was left, so that opening it again goes on from there.
  static double _time = 40;

  final _liquid = _Liquid();
  PlayerController? _player;
  UiBeatListener? _beat;
  bool _visible = true;
  double _speed = 0;
  String? _for;
  LiquidColors? _from, _to;
  double _blend = 1;

  @override
  void initState() {
    super.initState();
    if (_program == null) {
      ui.FragmentProgram.fromAsset('shaders/liquid.frag').then((p) {
        _program = p;
        if (mounted) _show();
      }, onError: (Object e) => debugPrint('Liquid background without its shader: $e'));
    }
    if (_grained == null) {
      ui.FragmentProgram.fromAsset('shaders/grained.frag').then((p) {
        _grained = p;
        if (mounted) setState(() {});
      }, onError: (Object e) => debugPrint('Grain laid over the liquid instead: $e'));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    final c = PlayerScope.read(context);
    if (!identical(c, _player)) {
      _player?.removeListener(_sync);
      _player = c..addListener(_sync);
    }
    _load();
    _sync();
  }

  @override
  void didUpdateWidget(LiquidBackground old) {
    super.didUpdateWidget(old);
    _load();
    _sync();
  }

  void _load() {
    final track = widget.track;
    if (track.id == _for) return;
    _for = track.id;
    if (_to == null) _turnTo(CoverColors(widget.accent, widget.accent));
    Metadata.coverColors(track).then((cover) {
      if (mounted && _for == track.id) _turnTo(cover ?? CoverColors(widget.accent, widget.accent));
    });
  }

  /// The colours flow over to the next song's; at once when nothing moves.
  void _turnTo(CoverColors cover) {
    final next = liquidColors(cover);
    if (next == _to) return;
    _from = _to == null || _beat == null ? next : _now;
    _to = next;
    _blend = 0;
    _show();
  }

  LiquidColors get _now {
    final from = _from!, to = _to!, t = Curves.easeInOut.transform(_blend);
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return (
      deep: mix(from.deep, to.deep),
      base: mix(from.base, to.base),
      accent: mix(from.accent, to.accent),
      light: mix(from.light, to.light),
    );
  }

  bool get _flows => _visible && LayoutPrefs.moves && (_player?.showsPlaying ?? false);

  void _sync() {
    if (_flows) {
      _beat ??= UiBeat.listen(LayoutPrefs.heavy ? UiBeat.period : const Duration(milliseconds: 33), _onBeat);
    } else if (!_visible || !LayoutPrefs.moves) {
      _stop();
    }
  }

  void _stop() {
    _beat?.cancel();
    _beat = null;
    _speed = 0;
    if (_blend != 1) {
      _blend = 1;
      _show();
    }
  }

  void _onBeat(Duration elapsed) {
    final seconds = math.min(0.1, elapsed.inMicroseconds / 1e6);
    // Sets off and comes to rest like something heavy.
    _speed += ((_flows ? 1 : 0) - _speed) * (1 - math.exp(-seconds * 2.5));
    _time += seconds * _speed;
    _blend = math.min(1, _blend + seconds / 1.4);
    _show();
    if (!_flows && _speed < 0.01) _stop();
  }

  void _show() => _liquid.show(_program, _now, _time);

  @override
  void dispose() {
    _player?.removeListener(_sync);
    _beat?.cancel();
    _liquid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: GrainOverlay.look,
    builder: (context, look, _) {
      final program = _grained;
      final grain = program == null ? null : look;
      // The grain is laid over the window, outside the app's own zoom.
      final zoom = MediaQuery.devicePixelRatioOf(context) / View.of(context).devicePixelRatio;
      final view = CustomPaint(size: Size.infinite, painter: _LiquidPainter(_liquid, program, grain, zoom));
      return RepaintBoundary(child: grain == null ? view : GrainFree(child: view));
    },
  );
}

/// What the liquid looks like now, and its last picture.
class _Liquid extends ChangeNotifier {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  LiquidColors? colors;
  double _time = 0;
  ui.Image? _picture;
  Size _pictured = Size.zero;
  bool _stale = true;

  void show(ui.FragmentProgram? program, LiquidColors colors, double time) {
    if (!identical(program, _program)) {
      _program = program;
      _shader = program?.fragmentShader();
    }
    this.colors = colors;
    _time = time;
    _stale = true;
    notifyListeners();
  }

  ui.FragmentShader? _grained;

  ui.FragmentShader grained(ui.FragmentProgram program) => _grained ??= program.fragmentShader();

  /// Made only when a frame is really drawn: a hidden window makes none.
  ui.Image? picture(Size size) {
    final shader = _shader, colors = this.colors;
    if (shader == null || colors == null) return null;
    final scale = math.min(1.0, 288 / size.longestSide);
    final small = Size((size.width * scale).ceilToDouble(), (size.height * scale).ceilToDouble());
    if (!_stale && small == _pictured) return _picture;
    shader
      ..setFloat(0, small.width)
      ..setFloat(1, small.height)
      ..setFloat(2, _time);
    for (final (i, c) in [colors.deep, colors.base, colors.accent, colors.light].indexed) {
      shader
        ..setFloat(3 + i * 3, c.r)
        ..setFloat(4 + i * 3, c.g)
        ..setFloat(5 + i * 3, c.b);
    }
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(Offset.zero & small, Paint()..shader = shader);
    final drawn = recorder.endRecording();
    _picture?.dispose();
    _picture = drawn.toImageSync(small.width.toInt(), small.height.toInt());
    drawn.dispose();
    _pictured = small;
    _stale = false;
    return _picture;
  }

  @override
  void dispose() {
    _picture?.dispose();
    _shader?.dispose();
    _grained?.dispose();
    super.dispose();
  }
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter(this.liquid, this.program, this.grain, this.zoom) : super(repaint: liquid);

  final _Liquid liquid;

  /// Draws the liquid with [grain] on it.
  final ui.FragmentProgram? program;
  final GrainLook? grain;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = liquid.colors;
    if (size.isEmpty || colors == null) return;
    final area = Offset.zero & size;
    if (liquid.picture(size) case final picture?) {
      if ((program, grain) case (final program?, final grain?)) {
        final shader = liquid.grained(program)
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, grain.tile.width / zoom)
          ..setFloat(3, grain.strength)
          ..setFloat(4, grain.tint.r)
          ..setFloat(5, grain.tint.g)
          ..setFloat(6, grain.tint.b)
          ..setImageSampler(0, picture, filterQuality: FilterQuality.low)
          ..setImageSampler(1, grain.tile);
        canvas.drawRect(area, Paint()..shader = shader);
        return;
      }
      final from = Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble());
      canvas.drawImageRect(picture, from, area, Paint()..filterQuality = FilterQuality.low);
    } else {
      // Until the shader is there, or where it can't run.
      canvas.drawRect(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.base, colors.deep, colors.accent],
          ).createShader(area),
      );
    }
  }

  @override
  bool shouldRepaint(_LiquidPainter old) =>
      old.liquid != liquid || old.program != program || old.grain != grain || old.zoom != zoom;
}
