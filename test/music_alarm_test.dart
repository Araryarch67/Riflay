import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/music_alarm.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('riflay/alarm');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  String? launch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MusicAlarm.instance.resetForTest();
    MusicAlarm.debugNative = true;
    calls = [];
    launch = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'launchAction' ? launch : null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    MusicAlarm.debugNative = null;
    MusicAlarm.instance.resetForTest();
  });

  /// Dart told by the alarm's Android side, as MusicAlarm.kt does.
  Future<void> fromAndroid(String method) => messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
    (_) {},
  );

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  test('Android: turning it on hands the system the next ring, with the notification\'s words', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.load();
    await alarm.update(const MusicAlarmConfig(enabled: true, hour: 6, minute: 45));
    final schedule = calls.lastWhere((c) => c.method == 'schedule');
    final args = schedule.arguments as Map;
    expect(args['at'], alarm.config.nextTrigger(DateTime.now()).millisecondsSinceEpoch);
    expect(args['body'], startsWith('06:45'));
    expect(args['stop'], 'Stop');
    expect(args['snooze'], 'Snooze ${MusicAlarm.snoozeMinutes} min');

    await alarm.update(alarm.config.copyWith(enabled: false));
    expect(calls.last.method, 'cancel');
  });

  test('Android: it rings when the system says, and its notification stops or snoozes it', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.update(const MusicAlarmConfig(enabled: true));
    await fromAndroid('fire');
    await settle();
    expect(alarm.ringing, isTrue);

    await fromAndroid('stop');
    await settle();
    expect(alarm.ringing, isFalse);
    expect(calls.where((c) => c.method == 'dismiss'), isEmpty, reason: 'the notification already went');

    await alarm.ring();
    await alarm.snooze();
    expect(alarm.ringing, isFalse);
    expect(calls.last.method, 'snooze', reason: 'snoozed in the app: Android sets it again');
  });

  test('Android: a one-off turns itself off once it rang; a repeating one sets the next ring', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.update(const MusicAlarmConfig(enabled: true, weekdays: {}));
    await fromAndroid('fire');
    await settle();
    expect(alarm.config.enabled, isFalse);
    expect(calls.last.method, 'cancel');
    await alarm.stop();

    await alarm.update(const MusicAlarmConfig(enabled: true));
    calls.clear();
    // A minute on: not the same ring.
    await fromAndroid('fire');
    await settle();
    expect(alarm.config.enabled, isTrue);
    expect(calls.last.method, 'schedule');
  });

  test('Android: a ring that came while the app was closed plays once the app is up', () async {
    launch = 'fire';
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await settle();
    expect(alarm.ringing, isTrue);
  });

  test('elsewhere the app keeps time itself: nothing goes to Android', () async {
    MusicAlarm.debugNative = false;
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.update(const MusicAlarmConfig(enabled: true));
    expect(calls, isEmpty);
    await alarm.ring();
    expect(alarm.ringing, isTrue);
    await alarm.stop();
    expect(alarm.ringing, isFalse);
  });

  test('the song and repeat choice survive a restart', () async {
    const cfg = MusicAlarmConfig(enabled: true, trackId: 'song-1', weekdays: {});
    final back = MusicAlarmConfig.fromJson(cfg.toJson());
    expect(back.trackId, 'song-1');
    expect(back.repeats, isFalse);
  });
}
