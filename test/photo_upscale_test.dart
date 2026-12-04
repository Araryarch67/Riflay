import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:riflay/services/photo_upscale.dart';

void main() {
  test('a photo read in overlapping tiles comes out whole, four times larger, without seams', () {
    const tile = 32, s = PhotoUpscale.scale;
    // An odd size, so the last tiles run past the photo's edge.
    final source = img.Image(width: 45, height: 70);
    for (final px in source) {
      px
        ..r = px.x * 5
        ..g = px.y * 3
        ..b = (px.x * px.y) % 256;
    }
    // A stand-in model: each pixel repeated s × s (nearest neighbour), so the answer is known exactly.
    Float32List nearest(Float32List input) {
      final out = Float32List(input.length * s * s);
      const side = tile * s;
      for (var c = 0; c < 3; c++) {
        for (var y = 0; y < side; y++) {
          for (var x = 0; x < side; x++) {
            out[c * side * side + y * side + x] = input[c * tile * tile + (y ~/ s) * tile + x ~/ s];
          }
        }
      }
      return out;
    }

    final steps = <double>[];
    final out = PhotoUpscale.upscaleTiles(source, tile, nearest, steps.add);
    expect((out.width, out.height), (45 * s, 70 * s));
    for (final px in out) {
      final from = source.getPixel(px.x ~/ s, px.y ~/ s);
      expect((px.r, px.g, px.b), (from.r, from.g, from.b), reason: 'at ${px.x}, ${px.y}');
    }
    expect(steps.last, 1);
  });
}
