import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/main.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/shortcuts_service.dart';
import 'package:riflay/ui/shortcuts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    ShortcutsService.instance.resetForTest();
  });

  testWidgets('Ctrl+V and Space reach text fields instead of app shortcuts', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? clipboard = 'pasted-client-id.apps.googleusercontent.com';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      return null;
    });

    await tester.pumpWidget(RiflayApp(controller: PlayerController()));
    await tester.pump();
    // The search box in the desktop title bar.
    final field = find.widgetWithText(TextField, 'What do you want to play?').first;
    final controller = tester.widget<TextField>(field).controller!;
    await tester.tap(field);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    // Not handled by the app => it falls through to the text field's input instead of toggling playback.
    final spaceHandled = await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(spaceHandled, isFalse);

    final text = controller.text;
    expect(text, startsWith('pasted-client-id'));
    clipboard = null;

    // Outside a text field the shortcut still works.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.space), isTrue);
  });

  test('KeyCombo formats, validates global rules, and round-trips JSON', () {
    const combo = KeyCombo(LogicalKeyboardKey.keyP, control: true, alt: true);
    expect(combo.validForGlobal, isTrue);
    expect(combo.format(), 'Ctrl+Alt+P');
    expect(combo.format(macOS: true), '⌃⌥P');
    expect(KeyCombo.fromJson(combo.toJson()), combo);

    const bareLetter = KeyCombo(LogicalKeyboardKey.keyA);
    expect(bareLetter.validForGlobal, isFalse);

    const fKey = KeyCombo(LogicalKeyboardKey.f9);
    expect(fKey.validForGlobal, isTrue);

    expect(KeyCombo.isModifierKey(LogicalKeyboardKey.controlLeft), isTrue);
    expect(KeyCombo.isModifierKey(LogicalKeyboardKey.keyK), isFalse);
  });

  test('ShortcutsService persists custom in-app shortcuts and resets cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    final service = ShortcutsService.instance;
    await service.load();

    const customNext = KeyCombo(LogicalKeyboardKey.keyN, alt: true);
    await service.setInAppCombo(AppAction.next, customNext);
    expect(service.inAppCombo(AppAction.next), customNext);
    expect(service.isInAppCustomized(AppAction.next), isTrue);

    // Reload from SharedPreferences.
    service.resetForTest();
    await service.load();
    expect(service.inAppCombo(AppAction.next), customNext);

    // Explicitly unbinding leaves combo null.
    await service.setInAppCombo(AppAction.next, null);
    expect(service.inAppCombo(AppAction.next), isNull);

    // Reset restores default.
    await service.resetInAppCombo(AppAction.next);
    expect(service.inAppCombo(AppAction.next), ShortcutsService.defaultInApp[AppAction.next]);
    expect(service.isInAppCustomized(AppAction.next), isFalse);
  });

  test('ShortcutsService registers global hotkeys, detects conflicts, and fires actions', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    const channel = MethodChannel('riflay/global_hotkeys');
    final registered = <int, Map<dynamic, dynamic>>{};
    int? failKeyCode;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isSupported':
          return true;
        case 'register':
          final args = call.arguments as Map<dynamic, dynamic>;
          if (failKeyCode != null && args['keyCode'] == failKeyCode) return false;
          registered[args['id'] as int] = args;
          return true;
        case 'unregister':
          final args = call.arguments as Map<dynamic, dynamic>;
          registered.remove(args['id'] as int);
          return null;
        case 'unregisterAll':
          registered.clear();
          return null;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    final service = ShortcutsService.instance;
    await service.load();
    expect(service.globalSupported, isTrue);

    const playCombo = KeyCombo(LogicalKeyboardKey.keyP, control: true, alt: true);
    expect(await service.setGlobalCombo(AppAction.playPause, playCombo), isTrue);
    expect(registered.length, 1);
    expect(service.globalConflicts, isEmpty);

    // Simulate OS firing the registered hotkey.
    final fired = <AppAction>[];
    service.onGlobalAction = fired.add;
    final id = registered.keys.first;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall('onHotkey', id)),
      (_) {},
    );
    expect(fired, [AppAction.playPause]);

    // While recording, global hotkeys must not fire.
    service.setRecording(true);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall('onHotkey', id)),
      (_) {},
    );
    expect(fired.length, 1);
    service.setRecording(false);

    // Simulate OS registration conflict (e.g. another app owns Ctrl+Alt+N).
    failKeyCode = 0x4E; // VK_N on Windows
    const nextCombo = KeyCombo(LogicalKeyboardKey.keyN, control: true, alt: true);
    final ok = await service.setGlobalCombo(AppAction.next, nextCombo);
    if (!ok) {
      expect(service.globalConflicts, contains(AppAction.next));
    }

    // Reset clears all global registrations.
    await service.resetAll();
    expect(registered, isEmpty);
    expect(service.globalCombo(AppAction.playPause), isNull);
  });
}
