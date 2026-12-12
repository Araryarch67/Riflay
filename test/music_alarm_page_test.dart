import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/music_alarm.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/pages/music_alarm_page.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MusicAlarm.debugNative = false;
    MusicAlarm.instance.resetForTest();
  });
  tearDown(() {
    MusicAlarm.debugNative = null;
    MusicAlarm.instance.resetForTest();
  });

  testWidgets('every alarm is listed with its own switch, and one can be edited away', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final player = PlayerController();
    final alarm = MusicAlarm.instance..attach(player);
    await tester.runAsync(() async {
      await alarm.load();
      await alarm.save(const MusicAlarmConfig(id: 'a', label: 'Gym', enabled: true, hour: 6, minute: 0));
      await alarm.save(const MusicAlarmConfig(id: 'b', enabled: true, hour: 7, minute: 30, weekdays: {}));
    });
    await tester.pumpWidget(
      PlayerScope(
        controller: player,
        child: MaterialApp(
          home: ShellScope(
            compact: true,
            width: 500,
            open: (_, {location}) {},
            openCollection: (_) {},
            openQueue: () {},
            openNowPlaying: () {},
            openLyrics: () {},
            openDownloads: () {},
            importFromYoutube: () {},
            addFiles: () {},
            addFolder: null,
            child: const Scaffold(body: MusicAlarmPage()),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('07:30'), findsOneWidget);
    expect(find.textContaining('Gym'), findsOneWidget);
    expect(find.textContaining('Once'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('music-alarm-switch-b')));
    });
    await tester.pump();
    expect(alarm.byId('b')!.enabled, isFalse);
    expect(alarm.byId('a')!.enabled, isTrue, reason: 'each alarm has its own switch');

    await tester.tap(find.byKey(const ValueKey('music-alarm-a')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('music-alarm-delete')));
    });
    await tester.pumpAndSettle();
    expect(alarm.alarms.map((a) => a.id), ['b']);
    expect(find.text('06:00'), findsNothing);
  });
}
