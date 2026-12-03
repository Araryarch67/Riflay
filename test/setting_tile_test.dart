import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/pages/sound_settings.dart';
import 'package:riflay/ui/widgets/menus.dart';

void main() {
  testWidgets('a dropdown row opens from a tap anywhere on it, not only on the dropdown', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360, // narrow: the dropdown still sits on the right
            child: SettingTile(
              title: const Text('Cover'),
              subtitle: const Text('How the cover is framed'),
              control: OptionPicker<String>(
                value: 'square',
                options: const [('square', 'Square'), ('crescent', 'Crescent')],
                onChanged: (v) => picked = v,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Crescent'), findsNothing);
    await tester.tap(find.text('Cover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crescent'));
    await tester.pumpAndSettle();
    expect(picked, 'crescent');
  });
}
