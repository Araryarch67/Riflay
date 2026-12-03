import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/system_volume.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The phone's media volume in 15 steps, as Android usually has it.
const _steps = 15;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('riflay/system_volume');
  const changes = EventChannel('riflay/system_volume/changes');
  late double phone;
  late bool fixed;
  final sets = <double>[];
  MockStreamHandlerEventSink? keys;

  setUp(() async {
    phone = 6 / _steps;
    fixed = false;
    sets.clear();
    SystemVolume.debugAndroid = true;
    await SystemVolume.instance.debugReset();
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'read':
          return {'level': phone, 'fixed': fixed};
        case 'set':
          final v = (call.arguments as num).toDouble();
          sets.add(v);
          phone = (v * _steps).round() / _steps;
          return phone;
      }
      return null;
    });
    messenger.setMockStreamHandler(
      changes,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          keys = sink;
        },
        onCancel: (_) {
          keys = null;
        },
      ),
    );
  });

  tearDown(() async {
    SystemVolume.debugAndroid = false;
    await SystemVolume.instance.debugReset();
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockStreamHandler(changes, null);
  });

  test('reads the media volume, sets it in the phone\'s steps, and hears the volume keys', () async {
    await SystemVolume.instance.start();
    expect(SystemVolume.instance.available, isTrue);
    expect(SystemVolume.instance.level.value, 6 / _steps);
    await SystemVolume.instance.set(0.5);
    expect(sets, [0.5]);
    expect(SystemVolume.instance.level.value, 8 / _steps, reason: 'the step the phone landed on');
    keys!.success(12 / _steps);
    await Future<void>.delayed(Duration.zero);
    expect(SystemVolume.instance.level.value, 12 / _steps);
  });

  test('a phone with a fixed volume keeps the app\'s own', () async {
    fixed = true;
    await SystemVolume.instance.start();
    expect(SystemVolume.instance.available, isFalse);
  });

  testWidgets('on a phone the player\'s slider is the media volume, and the app\'s gain stays full', (tester) async {
    SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'volume.v1': 0.3});
    final c = PlayerController();
    await tester.runAsync(c.load);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(c.volume, 6 / _steps, reason: 'the slider shows the phone\'s volume, not the saved 0.3');
    expect(c.volumeLevel.value, 6 / _steps);
    await tester.runAsync(() => c.setVolume(1));
    expect(sets.last, 1, reason: 'the slider moves the phone\'s volume');
    expect(c.volumeLevel.value, 1);
    keys!.success(3 / _steps);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero)); // a platform event needs a real turn
    expect(c.volumeLevel.value, 3 / _steps, reason: 'the volume keys move the slider');
    await tester.runAsync(c.toggleMute);
    expect(sets.last, 0, reason: 'mute is the phone at 0');
    await tester.runAsync(() async => c.dispose());
  });
}
