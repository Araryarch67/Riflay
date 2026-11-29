import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/connect/connect_channel.dart';
import 'package:riflay/services/connect/connect_controller.dart';
import 'package:riflay/services/connect/connect_protocol.dart';
import 'package:riflay/services/connect/connect_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_support.dart';

void main() {
  test('ConnectState and new ConnectCommands round-trip JSON cleanly', () {
    const state = ConnectState(
      playing: true,
      positionMs: 12000,
      durationMs: 360000,
      volume: 0.7,
      shuffle: false,
      repeat: ConnectRepeat.all,
      queue: [ConnectTrack(ref: 'a', title: 'Song A', artist: 'Artist A')],
      queueIndex: 0,
      atMs: 1000,
      outputDevice: 'wasapi/k7',
      outputDevices: [ConnectOutputDevice(id: 'wasapi/k7', label: 'FiiO K7')],
      bitPerfect: true,
      hasBitPerfect: true,
      eqEnabled: true,
      eqPreset: 'Bass Boost',
      eqPresets: ['Flat', 'Bass Boost'],
      ack: 42,
    );

    final decoded = ConnectState.fromJson(state.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.outputDevice, 'wasapi/k7');
    expect(decoded.outputDevices.single.label, 'FiiO K7');
    expect(decoded.bitPerfect, isTrue);
    expect(decoded.hasBitPerfect, isTrue);
    expect(decoded.eqEnabled, isTrue);
    expect(decoded.eqPreset, 'Bass Boost');
    expect(decoded.eqPresets, ['Flat', 'Bass Boost']);
    expect(decoded.ack, 42);

    for (final cmd in const <ConnectCommand>[
      ConnectJumpQueue(3),
      ConnectMoveQueue(2, 1),
      ConnectRemoveQueue(4),
      ConnectSetDevice('wasapi/k7'),
      ConnectSetEq(enabled: true, preset: 'Flat'),
      ConnectSetBitPerfect(true),
    ]) {
      final parsed = ConnectCommand.fromJson(cmd.toJson());
      expect(parsed.runtimeType, cmd.runtimeType);
    }
  });

  test('ConnectController seek is optimistic and resists stale in-flight desktop states', () async {
    SharedPreferences.setMockInitialValues({});
    final broker = FakeBroker();
    final secret = Uint8List.fromList(List.generate(32, (i) => i + 1));
    final hostPeer = ConnectPeer(id: 'host-1', name: 'Desktop', secret: secret, broker: 0, addedAtMs: 0);
    final keys = ConnectKeys.paired(secret);

    var now = 10000;
    final store = await ConnectStore.open();
    await store.saveHosts([hostPeer]);

    final controller = ConnectController(openStore: () async => store, opener: broker.open, clock: () => now);
    addTearDown(controller.dispose);

    // Fake desktop channel listening on the same broker.
    final desktopLink = broker.connect();
    final desktopChannel = ConnectChannel(
      desktopLink,
      keys.key,
      sendTopic: keys.toController,
      receiveTopic: keys.toHost,
    );
    final receivedCommands = <Map<String, dynamic>>[];
    desktopChannel.messages.listen(receivedCommands.add);

    await controller.load();
    await controller.connect(hostPeer);

    // Initial state from desktop: playing at 0:00 of a 6-minute track.
    desktopChannel.send(
      const ConnectState(
        playing: true,
        track: ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist', durationMs: 360000),
        positionMs: 0,
        durationMs: 360000,
        volume: 0.5,
        shuffle: false,
        repeat: ConnectRepeat.off,
        queue: [
          ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist'),
          ConnectTrack(ref: 'r2', title: 'Next Track', artist: 'Artist'),
          ConnectTrack(ref: 'r3', title: 'Third Track', artist: 'Artist'),
        ],
        queueIndex: 0,
        atMs: 10000,
        outputDevice: 'auto',
        outputDevices: [
          ConnectOutputDevice(id: 'auto', label: 'System default'),
          ConnectOutputDevice(id: 'dac', label: 'USB DAC'),
        ],
        bitPerfect: false,
        hasBitPerfect: true,
        eqEnabled: false,
        eqPreset: 'Flat',
        eqPresets: ['Flat', 'Rock'],
      ).toJson(),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.state, ConnectLinkState.connected);
    expect(controller.position, Duration.zero);

    // User scrubs forward to 5:00 (300,000 ms).
    now = 10500;
    expect(controller.seek(const Duration(minutes: 5)), isTrue);
    // Immediately optimistic: 5:00 with zero wait!
    expect(controller.position, const Duration(minutes: 5));

    final seekSeq = receivedCommands.last['n'] as int;

    // 200ms later, a stale in-flight desktop state arrives (generated BEFORE desktop processed seek: pos=500ms, ack < seekSeq).
    now = 10700;
    desktopChannel.send(
      ConnectState(
        playing: true,
        track: const ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist', durationMs: 360000),
        positionMs: 500,
        durationMs: 360000,
        volume: 0.5,
        shuffle: false,
        repeat: ConnectRepeat.off,
        queue: const [
          ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist'),
          ConnectTrack(ref: 'r2', title: 'Next Track', artist: 'Artist'),
          ConnectTrack(ref: 'r3', title: 'Third Track', artist: 'Artist'),
        ],
        queueIndex: 0,
        atMs: 10600,
        ack: seekSeq - 1,
      ).toJson(),
    );
    await Future<void>.delayed(Duration.zero);

    // Must NOT snap back to 0:00! Should stay at 5:00.200 (optimistic + 200ms elapsed).
    expect(controller.position.inMilliseconds, closeTo(300200, 10));

    // Desktop now processes seek and replies with ack == seekSeq at 300,500ms.
    now = 11000;
    desktopChannel.send(
      ConnectState(
        playing: true,
        track: const ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist', durationMs: 360000),
        positionMs: 300500,
        durationMs: 360000,
        volume: 0.5,
        shuffle: false,
        repeat: ConnectRepeat.off,
        queue: const [
          ConnectTrack(ref: 'r1', title: 'Long Track', artist: 'Artist'),
          ConnectTrack(ref: 'r2', title: 'Next Track', artist: 'Artist'),
          ConnectTrack(ref: 'r3', title: 'Third Track', artist: 'Artist'),
        ],
        queueIndex: 0,
        atMs: 11000,
        ack: seekSeq,
      ).toJson(),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.position.inMilliseconds, 300500);

    // Optimistic output device, EQ, bit-perfect, and queue reorder/remove.
    expect(controller.setOutputDevice('dac'), isTrue);
    expect(controller.remote!.outputDevice, 'dac');

    expect(controller.setEq(preset: 'Rock'), isTrue);
    expect(controller.remote!.eqEnabled, isTrue);
    expect(controller.remote!.eqPreset, 'Rock');

    expect(controller.setBitPerfect(true), isTrue);
    expect(controller.remote!.bitPerfect, isTrue);

    expect(controller.moveQueue(2, 1), isTrue);
    expect(controller.remote!.queue[1].ref, 'r3');

    expect(controller.removeFromQueue(1), isTrue);
    expect(controller.remote!.queue.length, 2);

    await desktopChannel.close();
  });
}
