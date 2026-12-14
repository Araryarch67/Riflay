import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/about_music_card.dart' show textTimestamps;

void main() {
  test('times in a comment are found where they are, and what they name', () {
    expect(textTimestamps('27:01').single, (start: 0, end: 5, at: const Duration(minutes: 27, seconds: 1)));
    final both = textTimestamps('intro 0:45, chorus at 1:02:03!');
    expect(
      [for (final t in both) t.at],
      [const Duration(seconds: 45), const Duration(hours: 1, minutes: 2, seconds: 3)],
    );
    expect('intro 0:45, chorus at 1:02:03!'.substring(both.last.start, both.last.end), '1:02:03');
    // Not times: seconds past 59, a ratio of longer numbers, a clock inside a longer run.
    expect(textTimestamps('skor 3:75, rasio 100:200, 1:2:3:4'), isEmpty);
  });
}
