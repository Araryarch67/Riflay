import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/desktop_visibility.dart';
import 'package:riflay/services/window_redraw.dart';

void main() {
  testWidgets('the page is drawn again when the window comes back or changes, a few times and no more', (tester) async {
    var draws = 0;
    final redraw = WindowRedraw(draw: () => draws++);
    for (final event in ['focus', 'show', 'restore', 'resize', 'enter-full-screen', 'leave-full-screen']) {
      draws = 0;
      redraw.onWindowEvent(event);
      await tester.pump(const Duration(seconds: 5));
      expect(draws, 3, reason: event);
    }
    draws = 0;
    redraw.onWindowEvent('blur');
    redraw.onWindowEvent('move');
    await tester.pump(const Duration(seconds: 5));
    expect(draws, 0);
  });

  testWidgets('dragging an edge waits for the last size instead of piling up frames', (tester) async {
    var draws = 0;
    final redraw = WindowRedraw(draw: () => draws++);
    for (var i = 0; i < 100; i++) {
      redraw.onWindowEvent('resize');
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(draws, 0);
    await tester.pump(const Duration(seconds: 5));
    expect(draws, 3);
  });

  testWidgets('the background is behind the page only while a frame could be missing', (tester) async {
    final sent = <int>[];
    final redraw = WindowRedraw(draw: () {}, setBackdrop: sent.add);
    redraw.onWindowEvent('resize');
    expect(sent, hasLength(1));
    expect(sent.single >>> 24, 0xFF);
    await tester.pump(const Duration(seconds: 2));
    expect(sent, hasLength(1), reason: 'still there for the last redraw');
    redraw.onWindowEvent('focus');
    await tester.pump(const Duration(seconds: 2));
    expect(sent, hasLength(1), reason: 'another event keeps it');
    await tester.pump(const Duration(seconds: 2));
    expect(sent.last, 0);
    addTearDown(() => DesktopVisibility.instance.cover(false));
    DesktopVisibility.instance.cover(true);
    redraw.guard();
    await tester.pump(const Duration(seconds: 10));
    expect(sent.last >>> 24, 0xFF, reason: 'out of sight: there for the first frame back');
    DesktopVisibility.instance.cover(false);
    redraw.guard();
    await tester.pump(const Duration(seconds: 10));
    expect(sent.last, 0);
  });

  test('the window has a solid background unless something is meant to show through', () {
    int of({bool intro = false, bool mini = false, double window = 1, double component = 1}) => WindowRedraw.backdrop(
      intro: intro,
      mini: mini,
      windowOpacity: window,
      componentOpacity: component,
      background: 0xFF102030,
    );
    expect(of(), 0xFF102030);
    expect(of(intro: true), 0);
    expect(of(mini: true), 0);
    expect(of(window: .8), 0);
    expect(of(component: .8), 0);
  });
}
