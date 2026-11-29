import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/audio_engine.dart';
import 'package:riflay/services/device_audio_profiles.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    DeviceAudioProfiles.instance.resetForTest();
  });

  test('DeviceAudioProfile round-trips JSON and builds readable summary', () {
    const profile = DeviceAudioProfile(
      deviceId: 'wasapi/dac-1',
      deviceName: 'FiiO K7',
      eqEnabled: true,
      eqPreset: 'Custom',
      eqProfile: 'Moondrop Blessing 2',
      bands: [EqBand(100, 2.5, q: 1.4)],
      crossfeed: 0.4,
      virtualSpeakers: false,
      bitPerfect: true,
      exclusive: true,
    );

    final decoded = DeviceAudioProfile.fromJson(profile.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.deviceId, 'wasapi/dac-1');
    expect(decoded.deviceName, 'FiiO K7');
    expect(decoded.eqProfile, 'Moondrop Blessing 2');
    expect(decoded.bands.length, 1);
    expect(decoded.bands.first.gain, 2.5);
    expect(decoded.bitPerfect, isTrue);
    expect(decoded.summary(), contains('Bit-perfect'));
    expect(decoded.summary(), contains('Moondrop Blessing 2'));
    expect(decoded.summary(), contains('Crossfeed 40%'));
  });

  test('DeviceAudioProfiles persists saved profiles and autoSwitch flag', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DeviceAudioProfiles.instance;
    await store.load();

    const p = DeviceAudioProfile(
      deviceId: 'bt/xm5',
      deviceName: 'WH-1000XM5',
      eqEnabled: true,
      eqPreset: 'Bass Boost',
      bands: [],
      crossfeed: 0,
      virtualSpeakers: false,
      bitPerfect: false,
      exclusive: false,
    );
    await store.saveProfile(p);
    await store.setAutoSwitch(false);

    store.resetForTest();
    await store.load();
    expect(store.autoSwitch, isFalse);
    expect(store.profileFor('bt/xm5')?.deviceName, 'WH-1000XM5');

    await store.removeProfile('bt/xm5');
    expect(store.profileFor('bt/xm5'), isNull);
  });
}
