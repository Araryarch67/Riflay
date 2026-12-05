import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/widgets/app_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final p = LayoutPrefs.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await p.reset();
  });

  testWidgets('picking an icon theme redraws every icon at once and is kept', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Row(children: [AppIcon(Icons.play_arrow_rounded), AppIcon(Icons.home_outlined)])),
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

    await p.setIcons(IconStyle.sharp);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow_sharp), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget, reason: 'outlined on purpose stays outlined');

    await p.setIcons(IconStyle.filled);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    await p.setIcons(IconStyle.symbols);
    await tester.pump();
    expect(tester.widget<Icon>(find.byIcon(Symbols.play_arrow_rounded)).fill, 1);
    expect(tester.widget<Icon>(find.byIcon(Symbols.home_rounded)).fill, isNull, reason: 'an outline icon stays hollow');

    p.restore(const {});
    expect(LayoutPrefs.iconStyle.value, IconStyle.rounded);
    await p.load();
    expect(p.icons, IconStyle.symbols);
    expect(LayoutPrefs.iconStyle.value, IconStyle.symbols);
  });

  test('a saved theme this version no longer has (Lucide) falls back to Rounded', () {
    p.restore(const {'icons': 'lucide'});
    expect(p.icons, IconStyle.rounded);
    expect(LayoutPrefs.iconStyle.value, IconStyle.rounded);
  });
}
