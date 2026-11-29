import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/replaygain_scanner.dart';

void main() {
  test('ReplayGainScanner parses FFmpeg ebur128 stderr summary accurately', () {
    const sampleStderr = '''
[Parsed_ebur128_0 @ 0x0] Summary:

  Integrated loudness:
    I:         -11.5 LUFS
    Threshold: -21.6 LUFS

  Loudness range:
    LRA:         6.2 LU
    Threshold: -31.6 LUFS
    LRA low:   -15.1 LUFS
    LRA high:   -8.9 LUFS

  True peak:
    Peak:       -0.4 dBFS
''';

    final m = ReplayGainScanner.parseEbur128Output('/music/song.flac', sampleStderr);
    expect(m, isNotNull);
    expect(m!.integratedLufs, closeTo(-11.5, 0.01));
    expect(m.truePeakDb, closeTo(-0.4, 0.01));
    expect(m.trackGainDb, closeTo(-6.5, 0.01));
    expect(m.trackGainTag, '-6.50 dB');
    expect(m.trackPeak, closeTo(0.95499, 0.001));
  });

  test('ReplayGainScanner computes album gain and max peak across tracks', () {
    final stats = ReplayGainScanner.computeAlbumStats([
      const ReplayGainMeasurement(path: 'a.flac', integratedLufs: -12.0, truePeakDb: -1.0),
      const ReplayGainMeasurement(path: 'b.flac', integratedLufs: -12.0, truePeakDb: -0.2),
    ]);
    expect(stats.gainDb, closeTo(-6.0, 0.01));
    expect(stats.peak, closeTo(0.97723, 0.001));
  });
}
