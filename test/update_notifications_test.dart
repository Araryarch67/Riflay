import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/app_updates.dart';
import 'package:riflay/services/update_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final noon = DateTime(2026, 12, 6, 12);
  AppRelease release(String v, {int? build}) => AppRelease(v, Uri.parse('https://x'), const [], build: build);

  group('shouldNotify', () {
    bool check({String release = '2.2.3', String? last, DateTime? lastAt, DateTime? now}) =>
        UpdateNotifier.shouldNotify(
          release: release,
          lastRelease: last,
          lastAt: lastAt?.millisecondsSinceEpoch,
          now: now ?? noon,
        );

    test('a new release in the day', () {
      expect(check(), isTrue);
      expect(check(last: '2.2.2', lastAt: noon.subtract(const Duration(days: 1))), isTrue);
    });

    test('once per release, at most one a day, never at night', () {
      expect(check(last: '2.2.3', lastAt: noon.subtract(const Duration(days: 9))), isFalse);
      expect(check(last: '2.2.2', lastAt: noon.subtract(const Duration(hours: 3))), isFalse);
      expect(check(now: DateTime(2026, 12, 6, 22)), isFalse);
      expect(check(now: DateTime(2026, 12, 6, 7, 59)), isFalse);
      expect(check(now: DateTime(2026, 12, 6, 8)), isTrue);
    });
  });

  test('a rebuilt release is a new one', () {
    expect(UpdateNotifier.keyOf(release('2.2.2', build: 228)), '2.2.2+228');
    expect(UpdateNotifier.keyOf(release('2.2.3')), '2.2.3');
  });

  test('offer shows once per release and remembers it; the popup at start counts', () async {
    SharedPreferences.setMockInitialValues({});
    final shown = <String>[];
    final n = UpdateNotifier(show: (r) async => shown.add(r.version));

    expect(await n.offer(release('2.2.3'), now: noon), isTrue);
    expect(await n.offer(release('2.2.3'), now: noon.add(const Duration(days: 2))), isFalse);
    expect(await n.offer(release('2.2.4'), now: noon.add(const Duration(hours: 1))), isFalse, reason: 'one a day');
    expect(await n.offer(release('2.2.4'), now: noon.add(const Duration(days: 1))), isTrue);

    await UpdateNotifier.markSeen(release('2.2.5'), now: noon.subtract(const Duration(days: 5)));
    expect(await n.offer(release('2.2.5'), now: noon.add(const Duration(days: 5))), isFalse);
    expect(shown, ['2.2.3', '2.2.4']);
  });
}
