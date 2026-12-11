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

  testWidgets('on a computer the dynamic notch anchors flush to the top edge', (tester) async {
    await app(tester);
    key.currentState!.showSnackBar(const SnackBar(content: Text('Notch toast')));
    await tester.pumpAndSettle();
    final notch = tester.getTopLeft(find.ancestor(of: find.text('Notch toast'), matching: find.byType(Material)).first);
    expect(notch.dy, equals(0.0));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('on a phone it is a black island floating in from the top and the sides, words in white', (tester) async {
    await app(tester);
    key.currentState!.showSnackBar(const SnackBar(content: Text('Island toast')));
    await tester.pumpAndSettle();
    final island = find.ancestor(of: find.text('Island toast'), matching: find.byType(Material)).first;
    expect(tester.widget<Material>(island).color, Colors.black);
    final box = tester.getRect(island);
    expect(box.top, greaterThan(0));
    expect(box.left, greaterThan(0));
    expect(
      tester
          .widget<RichText>(find.descendant(of: find.text('Island toast'), matching: find.byType(RichText)))
          .text
          .style
          ?.color,
      Colors.white,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('dynamic notch shows live mini-status and yields to transient toasts', (tester) async {
    final live = ValueNotifier<NotchLiveStatus?>(
      const NotchLiveStatus(id: 'download', icon: Icons.downloading_rounded, label: 'Downloading · 50%', progress: 0.5),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => GlassToastMessenger(
          key: key,
          child: ToastIsland(liveStatus: live, child: child!),
        ),
        home: const Scaffold(body: Center(child: Text('Home'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Downloading · 50%'), findsOneWidget);

    // A transient toast overrides live status and morphs back once dismissed.
    key.currentState!.showSnackBar(const SnackBar(content: Text('Queued'), duration: Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.text('Queued'), findsOneWidget);
    expect(find.text('Downloading · 50%'), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Downloading · 50%'), findsOneWidget);

    live.value = null;
    await tester.pumpAndSettle();
    expect(find.text('Downloading · 50%'), findsNothing);
    live.dispose();
  });

  group('phone island player', () {
    Future<void> phone(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => GlassToastMessenger(
          key: key,
          child: ToastIsland(
            expanded: (context, keepOpen) => TextButton(onPressed: keepOpen, child: const Text('Island player')),
            child: child!,
          ),
        ),
        home: const Scaffold(body: Center(child: Text('Home'))),
      ),
    );

    testWidgets('a long press around the camera opens it, and it closes by itself after a while', (tester) async {
      await phone(tester);
      expect(find.text('Island player'), findsNothing);
      await tester.longPress(find.byKey(const ValueKey('island-camera-zone')));
      await tester.pumpAndSettle();
      expect(find.text('Island player'), findsOneWidget);

      // Using it keeps it open.
      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text('Island player'));
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Island player'), findsOneWidget);

      await tester.pump(ToastIsland.expandedFor);
      await tester.pumpAndSettle();
      expect(find.text('Island player'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a long press on a toast opens it; a swipe up closes it; a new toast takes its place', (tester) async {
      await phone(tester);
      key.currentState!.showSnackBar(const SnackBar(content: Text('Liked')));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Liked'));
      await tester.pumpAndSettle();
      expect(find.text('Island player'), findsOneWidget);

      await tester.fling(find.text('Island player'), const Offset(0, -80), 800);
      await tester.pumpAndSettle();
      expect(find.text('Island player'), findsNothing);
      // The toast, still within its time, is back on the island.
      expect(find.text('Liked'), findsOneWidget);

      await tester.longPress(find.text('Liked'));
      await tester.pumpAndSettle();
      key.currentState!.showSnackBar(const SnackBar(content: Text('Queued')));
      await tester.pumpAndSettle();
      expect(find.text('Queued'), findsOneWidget);
      expect(find.text('Island player'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('computers have neither', (tester) async {
      await phone(tester);
      expect(find.byKey(const ValueKey('island-camera-zone')), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });
}
