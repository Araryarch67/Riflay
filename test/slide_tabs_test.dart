import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/home_shell.dart' show SlideTabs;
import 'package:riflay/ui/shell/phone_navigation.dart' show PhoneTab, shownPhoneTabs;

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

Widget _tabs(int index, {List<int>? order, TextDirection direction = TextDirection.ltr}) => Directionality(
  textDirection: direction,
  child: SlideTabs(index: index, order: order, children: const [_Page('Home'), _Page('Search'), _Page('Library')]),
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

  // The bar order: Home, Library, Search, while the pages are kept as Home, Search, Library.
  const barOrder = [0, 2, 1];

  Future<double> slideIn(WidgetTester tester, int from, int to, {TextDirection direction = TextDirection.ltr}) async {
    await tester.pumpWidget(_tabs(from, order: barOrder, direction: direction));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_tabs(to, order: barOrder, direction: direction));
    await tester.pump(const Duration(milliseconds: 60));
    final label = const ['Home', 'Search', 'Library'][to];
    final dx = _dx(tester, label);
    await tester.pumpAndSettle();
    return dx;
  }

  testWidgets('the slide follows the bar order: a tab to the right comes in from the right, every time', (
    tester,
  ) async {
    expect(await slideIn(tester, 2, 1), greaterThan(0), reason: 'Library -> Search: Search is right of Library');
    expect(await slideIn(tester, 1, 2), lessThan(0), reason: 'Search -> Library comes in from the left');
    expect(await slideIn(tester, 1, 0), lessThan(0));
    // Home -> Search jumps past Library in one slide, without showing it.
    await tester.pumpWidget(_tabs(1, order: barOrder));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_dx(tester, 'Search'), greaterThan(0));
    expect(find.text('Library'), findsNothing);
  });

  testWidgets('right to left, the slide is mirrored with the bar', (tester) async {
    expect(await slideIn(tester, 2, 1, direction: TextDirection.rtl), lessThan(0));
    expect(await slideIn(tester, 1, 2, direction: TextDirection.rtl), greaterThan(0));
  });

  test("the shell's order is the bars' order", () {
    expect(shownPhoneTabs.indexOf(PhoneTab.search), greaterThan(shownPhoneTabs.indexOf(PhoneTab.library)));
    expect(shownPhoneTabs.first, PhoneTab.home);
  });
}
