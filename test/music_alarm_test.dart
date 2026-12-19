import 'dart:async';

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

  MusicAlarmConfig alarm0({String id = 'a', int hour = 6, int minute = 45, Set<int>? days, bool on = true}) =>
      MusicAlarmConfig(id: id, enabled: on, hour: hour, minute: minute, weekdays: days ?? const {1, 2, 3, 4, 5, 6, 7});

  /// An alarm whose time is this very minute: the one that's due when Android says "fire".
  MusicAlarmConfig dueNow({String id = 'now', Set<int>? days}) {
    final n = DateTime.now();
    return alarm0(id: id, hour: n.hour, minute: n.minute, days: days);
  }

  test('Android: the system is handed the soonest ring and the ones after, with the notification\'s words', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.load();
    await alarm.save(alarm0(id: 'late', hour: 9, minute: 30));
    await alarm.save(alarm0(id: 'early', hour: 6, minute: 45));
    expect(alarm.alarms.map((a) => a.id), ['early', 'late'], reason: 'earliest in the day first');
    final args = calls.lastWhere((c) => c.method == 'schedule').arguments as Map;
    final times = (args['times'] as List).cast<int>();
    expect(args['at'], times.first);
    expect(times.first, alarm.nextFire!.millisecondsSinceEpoch);
    expect(times, orderedEquals([...times]..sort()));
    expect(times.length, greaterThanOrEqualTo(26), reason: 'two alarms a day for two weeks');
    expect((args['bodies'] as List).length, times.length);
    expect(args['stop'], 'Stop');
    expect(args['snooze'], 'Snooze ${MusicAlarm.snoozeMinutes} min');
    expect(args['soonMinutes'], MusicAlarm.headsUpMinutes);

    await alarm.save(alarm0(id: 'late', hour: 9, minute: 30, on: false));
    await alarm.remove('early');
    expect(calls.last.method, 'cancel', reason: 'no alarm on');
  });

  test('Android: it rings the alarm whose time it is, and its notification stops or snoozes it', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.save(alarm0(id: 'other', hour: (DateTime.now().hour + 3) % 24));
    await alarm.save(dueNow());
    await fromAndroid('fire');
    await settle();
    expect(alarm.ringing, isTrue);
    expect(alarm.ringingAlarm?.id, 'now');

    await fromAndroid('stop');
    await settle();
    expect(alarm.ringing, isFalse);
    expect(calls.where((c) => c.method == 'dismiss'), isEmpty, reason: 'the notification already went');

    await alarm.ring('other');
    expect(alarm.ringingAlarm?.id, 'other', reason: 'Try it now rings that alarm');
    await alarm.snooze();
    expect(alarm.ringing, isFalse);
    expect(calls.last.method, 'snooze', reason: 'snoozed in the app: Android sets it again');
  });

  test('an alarm stopped while it fades in gives the player its own volume back', () async {
    final player = PlayerController();
    final alarm = MusicAlarm.instance..attach(player);
    await player.setVolume(0.8);
    await alarm.save(dueNow());
    await alarm.ring('now');
    expect(player.volume, 0.05, reason: 'the fade starts low');
    await alarm.stop();
    expect(player.volume, 0.8);
  });

  test('Android: a one-off turns itself off once it rang; a repeating one stays on', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.save(dueNow(days: const {}));
    await fromAndroid('fire');
    await settle();
    expect(alarm.byId('now')!.enabled, isFalse);
    expect(calls.last.method, 'cancel');
    await alarm.stop();

    await alarm.save(dueNow(id: 'daily'));
    calls.clear();
    await alarm.ring();
    await alarm.stop();
    // Past the one-minute guard against the same ring twice.
    await fromAndroid('fire');
    await settle();
    expect(alarm.byId('daily')!.enabled, isTrue);
  });

  test('Android: skipping a one-off from its heads-up turns it off', () async {
    final alarm = MusicAlarm.instance..attach(PlayerController());
    final once = alarm0(id: 'once', days: const {});
    await alarm.save(once);
    final at = once.nextTrigger(DateTime.now()).millisecondsSinceEpoch;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'skipped' ? [at] : null;
    });
    await fromAndroid('skip');
    await settle();
    expect(alarm.byId('once')!.enabled, isFalse);
  });

  test('Android: a ring that came while the app was closed plays once the app is up', () async {
    launch = 'fire';
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await settle();
    expect(alarm.ringing, isTrue);
  });

  test('a ring that started the app waits for the library, or it had nothing to play', () async {
    launch = 'fire';
    final library = Completer<void>();
    final alarm = MusicAlarm.instance..attach(PlayerController(), ready: library.future);
    await settle();
    expect(alarm.ringing, isFalse, reason: 'the library is still being read');
    library.complete();
    await settle();
    expect(alarm.ringing, isTrue);
  });

  test('elsewhere the app keeps time itself: nothing goes to Android', () async {
    MusicAlarm.debugNative = false;
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.save(alarm0());
    expect(calls, isEmpty);
    await alarm.ring('a');
    expect(alarm.ringing, isTrue);
    await alarm.stop();
    expect(alarm.ringing, isFalse);
  });

  test('the one alarm from before there could be several comes along', () async {
    SharedPreferences.setMockInitialValues({
      'alarm.music.v1': '{"on":true,"h":5,"m":30,"fade":20,"days":[],"tr":"song-1"}',
    });
    final alarm = MusicAlarm.instance..attach(PlayerController());
    await alarm.load();
    final a = alarm.alarms.single;
    expect((a.enabled, a.formattedTime(), a.repeats, a.trackId), (true, '05:30', false, 'song-1'));
    expect(a.id, isNotEmpty);
  });

  test('an alarm\'s label, song and days survive a restart', () async {
    const cfg = MusicAlarmConfig(id: 'x', label: 'Gym', enabled: true, trackId: 'song-1', weekdays: {1, 3});
    final back = MusicAlarmConfig.fromJson(cfg.toJson());
    expect((back.id, back.label, back.trackId), ('x', 'Gym', 'song-1'));
    expect(back.weekdays, {1, 3});
  });

  group('iPhone and Mac (the system\'s notifications)', () {
    setUp(() {
      MusicAlarm.debugNative = false;
      MusicAlarm.debugNotes = true;
    });
    tearDown(() => MusicAlarm.debugNotes = null);

    test('a one-off whose time came while the app was closed is off, not ringing tomorrow', () async {
      final n = DateTime.now();
      final past = n.subtract(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'alarm.music.v2':
            '[{"id":"once","on":true,"h":${past.hour},"m":${past.minute},"days":[]},'
            '{"id":"daily","on":true,"h":${past.hour},"m":${past.minute}}]',
        'alarm.music.armedAt': n.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      });
      final alarm = MusicAlarm.instance..attach(PlayerController());
      await alarm.load();
      expect(alarm.byId('once')!.enabled, isFalse);
      expect(alarm.byId('daily')!.enabled, isTrue, reason: 'a repeating one rings again on its next day');
    });

    test('a tap on its notification rings only near an alarm\'s time', () async {
      final alarm = MusicAlarm.instance..attach(PlayerController());
      await alarm.load();
      final later = DateTime.now().add(const Duration(hours: 3));
      await alarm.save(alarm0(id: 'later', hour: later.hour, minute: later.minute));
      await alarm.fromNote();
      expect(alarm.ringing, isFalse, reason: 'hours away: the tap only opens the app');
      await alarm.save(dueNow());
      await alarm.fromNote();
      expect(alarm.ringing, isTrue);
      await alarm.stop();
    });
  });
}
