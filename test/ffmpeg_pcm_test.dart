// ignore_for_file: experimental_member_use
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/audio_analysis.dart';
import 'package:riflay/services/chords_core.dart';
import 'package:riflay/services/ffmpeg.dart';
import 'package:riflay/services/pcm_decoder.dart';

import 'support/environment.dart';

/// A song that only comes as bytes, as a streamed one does.
class _Bytes extends StreamAudioSource {
  _Bytes(this.file);

  final File file;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final length = file.lengthSync();
    return StreamAudioResponse(
      sourceLength: length,
      contentLength: (end ?? length) - (start ?? 0),
      offset: start ?? 0,
      contentType: 'audio/flac',
      stream: file.openRead(start, end),
    );
  }
}

void main() {
  test('ffmpeg decodes a streamed song from its bytes, as chords on Windows need', () async {
    if (!hasCommand('ffmpeg', ['-version'])) return markTestSkipped('ffmpeg is not on the PATH here');
    final dir = await Directory.systemTemp.createTemp('riflay-ffstream-');
    addTearDown(() => dir.delete(recursive: true));
    final song = File(p.join(dir.path, 'chord.flac'));
    // C, E and G together: a C major chord.
    final made = await Process.run('ffmpeg', [
      '-v', 'error', '-f', 'lavfi', '-i', //
      'aevalsrc=0.2*sin(2*PI*261.63*t)+0.2*sin(2*PI*329.63*t)+0.2*sin(2*PI*392*t):s=44100:d=6',
      '-c:a',
      'flac',
      song.path,
    ]);
    expect(made.exitCode, 0, reason: '${made.stderr}');
    final pcm = await FfmpegPcm.decodeInput(PcmInput.stream(_Bytes(song)), rate: 11025, bits: 16);
    final bytes = BytesBuilder();
    await pcm.data.forEach(bytes.add);
    await pcm.cancel();
    expect((pcm.rate, pcm.channels), (11025, 2));
    final raw = ByteData.sublistView(bytes.takeBytes());
    expect(raw.lengthInBytes, closeTo(6 * 11025 * 4, 4000));
    final mono = Float32List.fromList([
      for (var i = 0; i + 4 <= raw.lengthInBytes; i += 4) raw.getInt16(i, Endian.little) / 32768,
    ]);
    expect(detectChords(mono, pcm.rate).map((c) => c.$2), contains('C'));
  });

  test('Windows: ffmpeg decodes a file to stereo PCM at its own rate, capped by maxRate', () async {
    if (!Platform.isWindows) return markTestSkipped('ffmpeg PCM is the Windows path');
    if (!hasCommand('ffmpeg', ['-version'])) return markTestSkipped('ffmpeg is not on the PATH here');
    await Ffmpeg.probe();
    expect(FfmpegPcm.supported, isTrue);
    final dir = await Directory.systemTemp.createTemp('riflay-ffpcm-');
    addTearDown(() => dir.delete(recursive: true));
    Future<String> tone(int rate) async {
      final out = p.join(dir.path, 'tone-$rate.flac');
      final r = await Process.run('ffmpeg', [
        '-v', 'error', '-f', 'lavfi', '-i', 'sine=f=440:r=$rate:d=2', '-ac', '1', '-c:a', 'flac', out, //
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      return out;
    }

    Future<(int, int)> decode(String path, {int? maxRate}) async {
      final pcm = await FfmpegPcm.decode(path, maxRate: maxRate, bits: 32);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in pcm.data) {
        bytes.add(chunk);
      }
      await pcm.cancel();
      expect(pcm.channels, 2);
      return (pcm.rate, bytes.length);
    }

    // Two seconds of a 44.1 kHz mono file: stereo, 32-bit, its own rate.
    final (rate, length) = await decode(await tone(44100), maxRate: 192000);
    expect(rate, 44100);
    expect(length, closeTo(2 * 44100 * 2 * 4, 44100 * 8 * 0.05));
    // 96 kHz under a 48 kHz cap comes down to 48 kHz.
    final (capped, _) = await decode(await tone(96000), maxRate: 48000);
    expect(capped, 48000);
  });

  test('Windows: a song is measured through ffmpeg, its waveform for the seek bar included', () async {
    if (!Platform.isWindows) return markTestSkipped('ffmpeg PCM is the Windows path');
    if (!hasCommand('ffmpeg', ['-version'])) return markTestSkipped('ffmpeg is not on the PATH here');
    TestWidgetsFlutterBinding.ensureInitialized();
    await Ffmpeg.probe();
    expect(AudioAnalysis.supported, isTrue);
    final dir = await Directory.systemTemp.createTemp('riflay-ffwave-');
    addTearDown(() => dir.delete(recursive: true));
    final song = p.join(dir.path, 'song.flac');
    final r = await Process.run('ffmpeg', [
      '-v', 'error', '-f', 'lavfi', '-i', 'sine=f=220:r=44100:d=6', '-ac', '2', '-c:a', 'flac', song, //
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final report = await AudioAnalysis.of(Track.fromUri(Uri.file(song)), waveform: true);
    expect(report, isNotNull);
    expect(report!.waveform, isNotNull);
    expect(report.waveform, isNotEmpty);
  });
}
