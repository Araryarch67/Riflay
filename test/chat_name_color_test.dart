import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/pages/video_page.dart' show chatNameColor;

void main() {
  test("a live chat writer keeps one colour, and different writers mostly differ", () {
    expect(chatNameColor('@kingzzzchannel', Brightness.dark), chatNameColor('@kingzzzchannel', Brightness.dark));
    final names = ['@a', '@bob', '@kingzzzchannel', '@DOORRIILL', '@TovicHdj', '@hasnawi1926', '@Gottaluvleo'];
    expect({for (final n in names) chatNameColor(n, Brightness.dark)}.length, greaterThanOrEqualTo(5));
    // Light on a dark page, deep on a light one.
    final dark = HSLColor.fromColor(chatNameColor('@bob', Brightness.dark));
    final light = HSLColor.fromColor(chatNameColor('@bob', Brightness.light));
    expect(dark.lightness, greaterThan(0.6));
    expect(light.lightness, lessThan(0.45));
  });
}
