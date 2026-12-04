import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/ui/poster/poster_card.dart';
import 'package:riflay/ui/poster/poster_editor.dart';
import 'package:riflay/ui/widgets/flower_cover.dart';
import 'package:riflay/ui/widgets/wavy_seek_track.dart';

void main() {
  final song = Track(id: 'a', uri: Uri.file('/music/a.flac'), title: 'About You', artist: 'The 1975');

  Future<void> pump(WidgetTester tester, PosterCard card) =>
      tester.pumpWidget(MaterialApp(home: Material(child: Center(child: card))));

  bool flowerButton(WidgetTester tester) => tester
      .widgetList<Container>(find.byType(Container))
      .any((c) => c.decoration is ShapeDecoration && (c.decoration as ShapeDecoration).shape is FlowerBorder);

  bool wavyBar(WidgetTester tester) =>
      tester.widgetList<SliderTheme>(find.byType(SliderTheme)).any((t) => t.data.trackShape is WavySeekTrack);

  testWidgets('the card draws a flower play button and a wavy progress bar when chosen', (tester) async {
    await pump(tester, PosterCard(track: song));
    expect(flowerButton(tester), isFalse);
    expect(wavyBar(tester), isFalse);

    await pump(tester, PosterCard(track: song, playShape: PosterPlayShape.flower, bar: PosterBarStyle.wavy));
    expect(flowerButton(tester), isTrue);
    expect(wavyBar(tester), isTrue);
    expect(tester.takeException(), isNull);
    // The cover's art loads on a timer; let it run out.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  test('a card keeps its play button and bar through save and copy', () {
    final item = PosterItem(song, at: const Offset(0.5, 0.5), playShape: PosterPlayShape.square, bar: PosterBarStyle.wavy);
    final back = PosterItem.fromJson(item.toJson());
    expect((back.playShape, back.bar), (PosterPlayShape.square, PosterBarStyle.wavy));
    expect(item.copy().playShape, PosterPlayShape.square);
    final old = PosterItem.fromJson(item.toJson()..remove('playShape')..remove('bar'));
    expect((old.playShape, old.bar), (PosterPlayShape.circle, PosterBarStyle.straight));
  });
}
