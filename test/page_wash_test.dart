import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/widgets/page_scaffold.dart';

void main() {
  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ShellScope(
          compact: true,
          width: 400,
          open: (_, {location}) {},
          openCollection: (_) {},
          openQueue: () {},
          openNowPlaying: () {},
          openLyrics: () {},
          openDownloads: () {},
          importFromYoutube: ({url}) {},
          addFiles: () {},
          addFolder: null,
          child: PageScaffold(
            title: 'Home',
            gradientColor: Colors.purple,
            slivers: [
              SliverList.list(children: [for (var i = 0; i < 60; i++) SizedBox(height: 60, child: Text('Row $i'))]),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('with the Liquid glass tab bar, a phone page\'s top bar fills in as glass on scroll', (tester) async {
    final before = LayoutPrefs.instance.tabBar;
    addTearDown(() => LayoutPrefs.instance.tabBar = before);
    for (final style in [TabBarStyle.capsule, TabBarStyle.glass]) {
      LayoutPrefs.instance.tabBar = style;
      await pumpPage(tester);
      expect(find.byType(BackdropFilter), findsNothing, reason: 'nothing is blurred while the bar is clear');
      await tester.drag(find.text('Row 3'), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), style == TabBarStyle.glass ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the colour wash behind a page\'s header scrolls away with the page', (tester) async {
    await pumpPage(tester);
    final wash = find.byWidgetPredicate(
      (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.gradient != null,
    );
    expect(wash, findsOneWidget);
    final top = tester.getRect(wash).top;
    await tester.drag(find.text('Row 3'), const Offset(0, -200));
    await tester.pumpAndSettle();
    final moved = tester.getRect(find.text('Row 3')).top;
    expect(moved, lessThan(top + 3 * 60 + 100), reason: 'the page did scroll');
    // Up with it at a slower, parallax pace (0.42x), not held in place.
    expect(tester.getRect(wash).top, lessThan(top - 60), reason: 'the wash went up with it, not held in place');
  });
}
