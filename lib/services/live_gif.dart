import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Encodes captured PNG frames into a compact looping animated GIF on a background isolate,
/// working identically across Android, iOS, Windows, Linux, macOS, and Web without ffmpeg.
abstract final class LiveGif {
  /// Encodes [frames] — each a `(pngBytes, delayCentiseconds)` pair — into a looping GIF.
  /// Resizes frames to at most [maxWidth] px wide so file sizes stay fast and shareable.
  static Future<Uint8List> encode(
    List<(Uint8List png, int delayCs)> frames, {
    int maxWidth = 540,
  }) async {
    if (frames.isEmpty) throw StateError('No frames to encode');
    return Isolate.run(() => _encodeSync(frames, maxWidth));
  }

  static Uint8List _encodeSync(List<(Uint8List png, int delayCs)> frames, int maxWidth) {
    final encoder = img.GifEncoder(repeat: 0, samplingFactor: 15);
    for (final (png, delayCs) in frames) {
      var decoded = img.decodePng(png);
      if (decoded == null) continue;
      if (decoded.width > maxWidth) {
        decoded = img.copyResize(decoded, width: maxWidth, interpolation: img.Interpolation.linear);
      }
      // GifEncoder takes duration in centiseconds (1/100 s), minimum 2 (20 ms).
      final cs = delayCs < 2 ? 2 : delayCs;
      encoder.addFrame(decoded, duration: cs);
    }
    final bytes = encoder.finish();
    if (bytes == null || bytes.isEmpty) throw StateError('GIF encoding produced no bytes');
    return bytes;
  }
}
