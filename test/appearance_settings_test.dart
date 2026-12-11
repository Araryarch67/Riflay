import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/appearance.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/widgets/menus.dart';
import 'package:riflay/ui/pages/appearance_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final look = Appearance.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await look.reset();
  });

  Future<void> open(WidgetTester tester, {double width = 1000}) async {
    tester.view.physicalSize = Size(width, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: const AppearanceSettings())),
      ),
    );
    await tester.pump();
  }

  testWidgets('Default follows the cover and replaces the old theme choice', (tester) async {
    await look.setTheme(ThemeChoice.nord);
    await open(tester);
    expect(find.text('Default'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
    expect(find.text('Dynamic'), findsNothing);
    expect(find.text('Colours from cover art'), findsOneWidget);
    expect(find.text('Colour strength'), findsNothing);

    await tester.tap(find.text('Default'));
    await tester.pump();
    expect(look.theme, ThemeChoice.dynamic);
    expect(find.text('Colours from cover art'), findsNothing);
    expect(find.text('Colour strength'), findsOneWidget);
    expect(find.text('Colours come from the cover of what\'s playing'), findsOneWidget);
  });

  testWidgets('theme cards sit two to a row on a phone', (tester) async {
    await open(tester, width: 360);
    final first = tester.getRect(find.bySemanticsLabel(RegExp('^Default theme')));
    final next = find.bySemanticsLabel(RegExp('^Matugen theme'));
    final second = tester.getRect(
      next.evaluate().isNotEmpty ? next : find.bySemanticsLabel(RegExp('^Monochrome theme')),
    );
    expect(second.top, first.top);
    expect(second.right, lessThanOrEqualTo(360 - 16 + 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mode picker switches brightness and is hidden for Custom', (tester) async {
    await open(tester);
    expect(find.text('Mode'), findsOneWidget);
    // A menu: its choices show once it is opened.
    final picker = find.byType(OptionPicker<ThemeBrightness>);
    Future<void> pick(String label) async {
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await pick('Dark');
    expect(look.brightness, ThemeBrightness.dark);
    await pick('Light');
    expect(look.brightness, ThemeBrightness.light);

    await look.setTheme(ThemeChoice.custom);
    await tester.pump();
    expect(find.text('Mode'), findsNothing);
  });

  testWidgets('Liquid Glass tint offers White independent of the theme', (tester) async {
    final prefs = LayoutPrefs.instance;
    await prefs.setGlassTint(GlassTint.black);
    addTearDown(() => prefs.setGlassTint(GlassTint.theme));
    await open(tester);
    final picker = find.byType(OptionPicker<GlassTint>).first;
    expect(picker, findsOneWidget);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final white = find.widgetWithText(MenuItemButton, 'White');
    expect(white, findsOneWidget);
    await tester.tap(white);
    await tester.pumpAndSettle();
    expect(prefs.glassTint, GlassTint.light);
  });
  testWidgets('High contrast toggles', (tester) async {
    await open(tester);
    expect(look.highContrast, isFalse);
    await tester.tap(find.text('High contrast'));
    await tester.pump();
    expect(look.highContrast, isTrue);
  });
}
