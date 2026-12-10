import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/glass_toast.dart';

void main() {
  final key = GlobalKey<ScaffoldMessengerState>();

  Future<void> app(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => GlassToastMessenger(
        key: key,
        child: ToastIsland(child: child!),
      ),
      home: const Scaffold(body: Center(child: Text('Home'))),
    ),
  );

  testWidgets('the island shows a toast and lets it go after its time', (tester) async {
    await app(tester);
    key.currentState!.showSnackBar(const SnackBar(content: Text('Saved'), duration: Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byType(ToastIsland), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('a new toast replaces the one on screen instead of queueing behind it', (tester) async {
    await app(tester);
    key.currentState!.showSnackBar(const SnackBar(content: Text('First')));
    await tester.pumpAndSettle();
    key.currentState!.showSnackBar(const SnackBar(content: Text('Second')));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('linked toasts open their page when tapped and keep their action', (tester) async {
    await app(tester);
    var opened = false;
    var restored = false;
    key.currentState!.showSnackBar(
      LinkedToast('Download ready', label: 'Downloads', open: () => opened = true, icon: Icons.download_done_rounded),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
    await tester.tap(find.text('Download ready'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.text('Download ready'), findsNothing);
    key.currentState!.showSnackBar(
      SnackBar(
        content: const Text('Removed'),
        action: SnackBarAction(label: 'Undo', onPressed: () => restored = true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(restored, isTrue);
    expect(find.text('Removed'), findsNothing);
  });

  testWidgets('dynamic notch anchors flush to the top edge', (tester) async {
    await app(tester);
    key.currentState!.showSnackBar(const SnackBar(content: Text('Notch toast')));
    await tester.pumpAndSettle();
    final notch = tester.getTopLeft(find.ancestor(of: find.text('Notch toast'), matching: find.byType(Material)).first);
    expect(notch.dy, equals(0.0));
  });
}
