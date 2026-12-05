import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/home_shell.dart' show SlideTabs;

class _Page extends StatefulWidget {
  const _Page(this.label);

  final String label;
  static int built = 0;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    _Page.built++;
  }

  @override
  Widget build(BuildContext context) => ColoredBox(color: Colors.white, child: Text(widget.label));
}

Widget _tabs(int index) => Directionality(
  textDirection: TextDirection.ltr,
  child: SlideTabs(index: index, children: const [_Page('Home'), _Page('Search'), _Page('Library')]),
);

double _dx(WidgetTester tester, String label) => tester
    .widget<FractionalTranslation>(find.ancestor(of: find.text(label), matching: find.byType(FractionalTranslation)))
    .translation
    .dx;

void main() {
  setUp(() {
    _Page.built = 0;
    LayoutPrefs.instance.motion = Motion.full;
  });
  tearDown(() => LayoutPrefs.instance.motion = Motion.full);

  testWidgets('a tab switch slides the pages sideways and keeps every page alive', (tester) async {
    await tester.pumpWidget(_tabs(0));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsNothing, reason: 'hidden tabs are offstage');

    await tester.pumpWidget(_tabs(2));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Home'), findsOneWidget, reason: 'the old page is still sliding out');
    expect(_dx(tester, 'Library'), inExclusiveRange(0, 1), reason: 'a tab to the right comes in from the right');
    expect(_dx(tester, 'Home'), inExclusiveRange(-1, 0));

    await tester.pumpAndSettle();
    expect(find.text('Home'), findsNothing);
    expect(_dx(tester, 'Library'), 0);

    await tester.pumpWidget(_tabs(1));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_dx(tester, 'Search'), inExclusiveRange(-1, 0), reason: 'a tab to the left comes in from the left');
    await tester.pumpAndSettle();
    expect(_Page.built, 3, reason: 'switching never rebuilds a page from scratch');
  });

  testWidgets('with motion off the tab switches at once', (tester) async {
    LayoutPrefs.instance.motion = Motion.off;
    await tester.pumpWidget(_tabs(0));
    await tester.pumpWidget(_tabs(1));
    await tester.pump();
    expect(find.text('Home'), findsNothing);
    expect(_dx(tester, 'Search'), 0);
  });
}
