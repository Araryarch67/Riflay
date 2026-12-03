import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/services/metadata.dart';

/// Real files from FFmpeg, one per container the scanner writes: only the ReplayGain fields may change.
void main() {
  final hasFfmpeg = () {
    try {
      return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
    } catch (_) {
      return false;
    }
  }();

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('rg-write'));
  tearDown(() => dir.deleteSync(recursive: true));

  String probe(String path, String entries) =>
      '${Process.runSync('ffprobe', ['-v', 'error', '-show_entries', entries, '-of', 'default=nw=1', path], stdoutEncoding: utf8).stdout}';

  String audioHash(String path) => '${Process.runSync('ffmpeg', ['-v', 'error', '-i', path, '-map', '0:a', '-c', 'copy', '-f', 'md5', '-']).stdout}';

  // name, extension, codec args, whether the container keeps a cover stream FFmpeg can see.
  final cases = <(String, String, List<String>, bool)>[
    ('FLAC in .m4a', 'm4a', ['-c:a', 'flac', '-f', 'mp4'], true),
    ('AAC in .m4a', 'm4a', ['-c:a', 'aac', '-f', 'ipod'], true),
    ('FLAC', 'flac', ['-c:a', 'flac'], true),
    ('MP3', 'mp3', ['-c:a', 'libmp3lame', '-id3v2_version', '3'], true),
    ('Opus', 'opus', ['-c:a', 'libopus'], false),
    ('Vorbis', 'ogg', ['-c:a', 'libvorbis'], false),
    ('WAV', 'wav', ['-c:a', 'pcm_s16le'], false),
    ('AIFF', 'aiff', ['-c:a', 'pcm_s16be', '-write_id3v2', '1'], false),
    ('WavPack', 'wv', ['-c:a', 'wavpack'], false),
  ];

  for (final (name, ext, codec, cover) in cases) {
    test('$name: ReplayGain written, audio, cover and title untouched', () async {
      final cover0 = p.join(dir.path, 'cover.jpg');
      Process.runSync('ffmpeg', ['-v', 'error', '-y', '-f', 'lavfi', '-i', 'color=red:s=64x64:d=1', '-frames:v', '1', cover0]);
      final path = p.join(dir.path, 'song.$ext');
      final made = Process.runSync('ffmpeg', [
        '-v', 'error', '-y', '-f', 'lavfi', '-i', 'sine=d=2:sample_rate=48000',
        if (cover) ...['-i', cover0, '-map', '0', '-map', '1', '-c:v', 'mjpeg', '-disposition:v', 'attached_pic'],
        ...codec, '-metadata', 'title=きゃぴ - Kyapi', '-metadata', 'artist=Houshou Marine', path, //
      ]);
      expect(made.exitCode, 0, reason: '${made.stderr}');
      final audioBefore = audioHash(path);
      final streamsBefore = probe(path, 'stream=codec_type');

      await Metadata.tagFile(
        path,
        TagEdit()
          ..onlyExtra = true
          ..extra = {'REPLAYGAIN_TRACK_GAIN': '-12.30 dB', 'REPLAYGAIN_TRACK_PEAK': '1.188502'},
      );

      final tags = probe(path, 'format_tags:stream_tags').toUpperCase();
      expect(tags, contains('REPLAYGAIN_TRACK_GAIN=-12.30 DB'));
      expect(tags, contains('REPLAYGAIN_TRACK_PEAK=1.188502'));
      expect(probe(path, 'format_tags=title:stream_tags=title'), contains('きゃぴ - Kyapi'));
      expect(probe(path, 'format_tags=artist:stream_tags=artist'), contains('Houshou Marine'));
      expect(audioHash(path), audioBefore);
      expect(probe(path, 'stream=codec_type'), streamsBefore);

      // Written again: replaced, not added twice.
      await Metadata.tagFile(
        path,
        TagEdit()
          ..onlyExtra = true
          ..extra = {'REPLAYGAIN_TRACK_GAIN': '-3.00 dB'},
      );
      final again = probe(path, 'format_tags:stream_tags').toUpperCase();
      expect('REPLAYGAIN_TRACK_GAIN='.allMatches(again).length, 1);
      expect(again, contains('REPLAYGAIN_TRACK_GAIN=-3.00 DB'));
    }, skip: hasFfmpeg ? false : 'needs ffmpeg');
  }
}
