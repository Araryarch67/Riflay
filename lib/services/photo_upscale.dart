import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'subject_cutout.dart';

/// A super-resolution model that makes a photo four times larger and sharper. None ships with the app: each is
/// fetched once, on request, checked against its SHA-256, and kept in the app's folder. Both are Real-ESRGAN
/// (BSD-3-Clause, xinntao/Real-ESRGAN), exported to ONNX with a fixed square input, [tile] pixels a side.
enum UpscaleModel {
  /// realesr-general-x4v3 (SRVGGNetCompact): small and quick, natural detail.
  fast(
    tile: 128,
    url: 'https://huggingface.co/tamnvcc/Real-ESRGAN-General-x4v3_float/resolve/5d54986bf904e8d88e3b0a26957ff40e3af7463c/onnx/model.onnx',
    sha256: '83adcbbe5f96dc323c839abef6ca540e719bbdbd4c1bc91ffc7526f83073bedf',
    bytes: 4876654,
  ),

  /// RealESRGAN_x4plus (RRDBNet): the sharpest, much slower.
  best(
    tile: 64,
    url: 'https://huggingface.co/imgdesignart/realesrgan-x4-onnx/resolve/138909edd364e7da67b5803c3918281e0428d19b/onnx/model.onnx',
    sha256: 'fa18ce70de3a55f3149d0cc898d335d2d69fca29edc0692cb362c856b2942c3f',
    bytes: 67051787,
  );

  const UpscaleModel({required this.tile, required this.url, required this.sha256, required this.bytes});

  /// The side of the square the model reads; its output is [PhotoUpscale.scale] times that.
  final int tile;
  final String url, sha256;
  final int bytes;

  bool get downloaded => _file(this)?.existsSync() == true;
}

File? _file(UpscaleModel m) =>
    PhotoUpscale._dir == null ? null : File(p.join(PhotoUpscale._dir!.path, '${m.name}.onnx'));

/// A photo made larger and sharper on this device with an [UpscaleModel]. The photo never leaves the device.
abstract final class PhotoUpscale {
  static const _key = 'poster.upscaleModel';
  static const scale = 4;

  /// The photo is read at most this long on its longer side, so the result is at most [SubjectCutout.maxSide]
  /// (what the poster works with anyway).
  // shortcut: a larger photo is shrunk to this first; read it at full size if 2048 px posters stop being enough.
  static const maxInput = SubjectCutout.maxSide ~/ scale;

  /// Overlap read around each tile and thrown away, so tiles meet without seams.
  static const _pad = 8;

  static Directory? _dir;

  static Future<void> prepare() async {
    if (_dir != null) return;
    try {
      _dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'upscale-models'));
    } catch (_) {
      // No app folder (tests): nothing downloaded.
    }
  }

  /// The model picked, or null before one is.
  static Future<UpscaleModel?> picked() async {
    await prepare();
    return UpscaleModel.values.asNameMap()[(await SharedPreferences.getInstance()).getString(_key)];
  }

  static Future<void> pick(UpscaleModel m) async => (await SharedPreferences.getInstance()).setString(_key, m.name);

  static Future<void> download(UpscaleModel m, {void Function(double)? progress}) async {
    await prepare();
    final target = _file(m);
    if (target == null) return;
    await target.parent.create(recursive: true);
    await downloadModel(m.url, sha256: m.sha256, bytes: m.bytes, target: target, progress: progress);
  }

  static Future<void> delete(UpscaleModel m) async {
    final f = _file(m);
    if (f != null && f.existsSync()) await f.delete();
  }

  /// [photo] four times larger (as a JPEG) with [m], in its own isolate, [progress] 0–1 on the way; null when it
  /// can't be read or [cancel] is called.
  static ({Future<Uint8List?> result, void Function() cancel}) upscale(
    Uint8List photo,
    UpscaleModel m, {
    void Function(double)? progress,
  }) {
    final done = Completer<Uint8List?>();
    final port = ReceivePort();
    Isolate? isolate;
    var cancelled = false;
    void finish(Uint8List? v, [Object? error]) {
      if (done.isCompleted) return;
      port.close();
      error == null ? done.complete(v) : done.completeError(error);
    }

    port.listen((msg) {
      if (msg is double) {
        progress?.call(msg);
      } else if (msg is Uint8List || msg == null) {
        finish(msg as Uint8List?);
      } else {
        finish(null, StateError('$msg'));
      }
    });
    Isolate.spawn(_run, (port.sendPort, _file(m)!.path, photo, m.tile), onError: port.sendPort).then((i) {
      if (cancelled) i.kill(priority: Isolate.immediate);
      isolate = i;
    }, onError: (Object e) => finish(null, e));
    return (
      result: done.future,
      cancel: () {
        cancelled = true;
        isolate?.kill(priority: Isolate.immediate);
        finish(null);
      },
    );
  }

  static Future<void> _run((SendPort, String, Uint8List, int) args) async {
    final (port, model, photo, tile) = args;
    var source = img.decodeImage(photo);
    if (source == null) {
      port.send(null);
      return;
    }
    source = img.bakeOrientation(source);
    if (math.max(source.width, source.height) > maxInput) {
      source = source.width >= source.height
          ? img.copyResize(source, width: maxInput, interpolation: img.Interpolation.average)
          : img.copyResize(source, height: maxInput, interpolation: img.Interpolation.average);
    }
    OrtEnv.instance.init();
    final session = OrtSession.fromBuffer(await File(model).readAsBytes(), OrtSessionOptions());
    final options = OrtRunOptions();
    try {
      final out = upscaleTiles(source, tile, (input) {
        final tensor = OrtValueTensor.createTensorWithDataList(input, [1, 3, tile, tile]);
        final outputs = session.run(options, {session.inputNames.first: tensor});
        tensor.release();
        try {
          final planes = (outputs.first!.value as List)[0] as List;
          final flat = Float32List(input.length * scale * scale);
          var i = 0;
          for (final plane in planes) {
            for (final row in plane as List) {
              for (final v in row as List) {
                flat[i++] = v as double;
              }
            }
          }
          return flat;
        } finally {
          for (final o in outputs) {
            o?.release();
          }
        }
      }, port.send);
      port.send(img.encodeJpg(out, quality: 92));
    } finally {
      options.release();
      session.release();
      OrtEnv.instance.release();
    }
  }

  /// [source] [scale] times larger, read [tile] pixels at a time through [model] (channels first, 0–1 in and out),
  /// each tile with [_pad] pixels of overlap read around it and thrown away; the edges repeat the photo's last pixels.
  @visibleForTesting
  static img.Image upscaleTiles(
    img.Image source,
    int tile,
    Float32List Function(Float32List) model, [
    void Function(double)? progress,
  ]) {
    final w = source.width, h = source.height, step = tile - 2 * _pad, side = tile * scale;
    final out = img.Image(width: w * scale, height: h * scale);
    final across = (w / step).ceil(), down = (h / step).ceil();
    final input = Float32List(3 * tile * tile);
    final plane = tile * tile, outPlane = side * side;
    for (var ty = 0; ty < down; ty++) {
      for (var tx = 0; tx < across; tx++) {
        final x0 = tx * step - _pad, y0 = ty * step - _pad;
        for (var y = 0; y < tile; y++) {
          for (var x = 0; x < tile; x++) {
            final px = source.getPixel((x0 + x).clamp(0, w - 1), (y0 + y).clamp(0, h - 1));
            final i = y * tile + x;
            input[i] = px.r / 255;
            input[plane + i] = px.g / 255;
            input[2 * plane + i] = px.b / 255;
          }
        }
        final result = model(input);
        // Only the tile's middle (its step) is kept, where it lies inside the photo.
        final keepW = math.min(step, w - tx * step) * scale, keepH = math.min(step, h - ty * step) * scale;
        for (var y = 0; y < keepH; y++) {
          for (var x = 0; x < keepW; x++) {
            final i = (y + _pad * scale) * side + x + _pad * scale;
            int c(double v) => (v * 255).round().clamp(0, 255);
            out.setPixelRgb(
              tx * step * scale + x,
              ty * step * scale + y,
              c(result[i]),
              c(result[outPlane + i]),
              c(result[2 * outPlane + i]),
            );
          }
        }
        progress?.call((ty * across + tx + 1) / (across * down));
      }
    }
    return out;
  }
}
