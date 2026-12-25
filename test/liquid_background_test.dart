import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/cover_palette.dart';
import 'package:riflay/ui/player/liquid_background.dart';

void main() {
  test('white words read on the liquid whatever the cover, and a grey cover stays grey', () {
    for (final cover in const [
      CoverColors(Colors.yellow, Colors.cyanAccent),
      CoverColors(Colors.white, Colors.lime),
      CoverColors(Colors.black, Colors.black),
      CoverColors(Color(0xFFB0305A), Color(0xFF3050D0)),
    ]) {
      final c = liquidColors(cover);
      for (final color in [c.deep, c.base, c.accent, c.light]) {
        expect(1.05 / (color.computeLuminance() + 0.05), greaterThan(4.5), reason: '$cover');
      }
    }
    final grey = liquidColors(const CoverColors(Color(0xFF777777), Color(0xFF999999)));
    expect(HSLColor.fromColor(grey.accent).saturation, lessThan(0.05));
  });
}
