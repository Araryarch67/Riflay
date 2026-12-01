// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show StreamAudioSource;
import 'package:path/path.dart' as p;

import '../platform/host.dart';
import 'ffmpeg.dart';
import 'lyrics.dart';

/// The canvas a lyric card is drawn on. [width] × [height] is the card's own (logical) size; saved images and
/// videos are that times a pixel ratio.
enum LyricCardSize {
  story(360, 640),
  square(360, 360),
  portrait(360, 450),
  landscape(640, 360);

  const LyricCardSize(this.width, this.height);

  final double width;
  final double height;

  double get aspect => width / height;
}

/// How a lyric card looks.
enum LyricCardStyle { wrap, blur, gradient, minimal, block, polaroid, cassette, poster }

/// The lines' typeface: the app's own, Figtree, a serif or a typewriter's.
enum LyricCardFont { app, figtree, serif, mono }

enum LyricCardAlign { start, center, end }

/// Everything chosen about a lyric card besides its lines.
class LyricCardLook {
  const LyricCardLook({
    this.size = LyricCardSize.story,
    this.style = LyricCardStyle.wrap,
    this.font = LyricCardFont.app,
    this.align = LyricCardAlign.start,
    this.cover = true,
    this.title = true,
    this.artist = true,
  });

  final LyricCardSize size;
  final LyricCardStyle style;
  final LyricCardFont font;
  final LyricCardAlign align;
  final bool cover;
  final bool title;
  final bool artist;

  LyricCardLook copyWith({
    LyricCardSize? size,
    LyricCardStyle? style,
    LyricCardFont? font,
    LyricCardAlign? align,
    bool? cover,
    bool? title,
    bool? artist,
  }) => LyricCardLook(
    size: size ?? this.size,
    style: style ?? this.style,
    font: font ?? this.font,
    align: align ?? this.align,
    cover: cover ?? this.cover,
    title: title ?? this.title,
    artist: artist ?? this.artist,
  );
}

/// The lines' font size on a card: longer quotes come smaller, so four lines still fit; a wide card has less
/// height for them, and the poster style sets them as large as it can.
double lyricFontSize(int characters, LyricCardSize size, LyricCardStyle style) {
  var s = characters > 150
      ? 22.0
      : characters > 90
      ? 26.0
      : characters > 45
      ? 30.0
      : 34.0;
  if (style == LyricCardStyle.poster) s *= characters > 90 ? 1.15 : 1.45;
  if (style == LyricCardStyle.polaroid || style == LyricCardStyle.cassette) s *= 0.8;
  // The lines get roughly the card's height less its header and footer.
  final room = switch (size) {
    LyricCardSize.story => 1.0,
    LyricCardSize.portrait => 0.8,
    LyricCardSize.square => 0.68,
    LyricCardSize.landscape => 0.72,
  };
  return (s * room).roundToDouble();
}

/// What is lit on a card in a lyric video: the shown lines before [line] are sung, [line] is being sung (its first
/// [words] timed words lit, or all of it when it has no timed words), the rest are still to come. [line] -1 is
/// before the first line; [line] equal to the number of lines is after the last.
typedef LyricLit = ({int line, int words});

/// A lyric video's cut of the song: from [start], [length] long, and what is lit from each moment on (relative to
/// [start], in order, the first at zero).
class LyricVideoPlan {
  const LyricVideoPlan(this.start, this.length, this.steps);

  final Duration start;
  final Duration length;
  final List<({Duration at, LyricLit lit})> steps;

  /// How long each step stays on screen.
  List<Duration> get durations => [
    for (var i = 0; i < steps.length; i++) (i + 1 < steps.length ? steps[i + 1].at : length) - steps[i].at,
  ];
}

/// The video for [picked] (indexes into [all], the song's timed lines): it opens [lead] before the first picked
/// line and ends when the last one does (its own end, the next line's start, or [tail] after its last word), at
/// most [max] long. Null when there is nothing timed to show.
LyricVideoPlan? planLyricVideo(
  List<LyricLine> all,
  List<int> picked, {
  Duration lead = const Duration(milliseconds: 400),
  Duration tail = const Duration(seconds: 2),
  Duration max = const Duration(seconds: 30),
}) {
  final order = [
    for (final i in {...picked}.toList()..sort())
      if (i >= 0 && i < all.length) i,
  ];
  if (order.isEmpty) return null;
  final first = all[order.first];
  final start = first.time > lead ? first.time - lead : Duration.zero;
  final last = order.last;
  final endOf =
      all[last].end ??
      (last + 1 < all.length ? all[last + 1].time : null) ??
      (all[last].words.isNotEmpty ? all[last].words.last.end + tail : all[last].time + const Duration(seconds: 5));
  var length = endOf - start;
  if (length > max) length = max;
  if (length <= Duration.zero) return null;

  final raw = <({Duration at, LyricLit lit})>[(at: Duration.zero, lit: (line: -1, words: 0))];
  for (var k = 0; k < order.length; k++) {
    final line = all[order[k]];
    raw.add((at: line.time - start, lit: (line: k, words: 0)));
    for (var j = 0; j < line.words.length; j++) {
      raw.add((at: line.words[j].start - start, lit: (line: k, words: j + 1)));
    }
  }
  raw.add((at: endOf - start, lit: (line: order.length, words: 0)));

  // Words timed before their line (or before the cut) start with it; a later moment wins over an earlier one at
  // the same time, and nothing after the cut's end is kept.
  final steps = <({Duration at, LyricLit lit})>[];
  for (final s in raw) {
    var at = s.at.isNegative ? Duration.zero : s.at;
    if (steps.isNotEmpty && at < steps.last.at) at = steps.last.at;
    if (at >= length) continue;
    if (steps.isNotEmpty && at == steps.last.at) steps.removeLast();
    steps.add((at: at, lit: s.lit));
  }
  return LyricVideoPlan(start, length, steps);
}

/// Lyric videos: still frames of the card, each held for its time, over the song's audio.
/// Desktop uses ffmpeg; Android uses the native MediaCodec + MediaMuxer encoder (`AndroidVideoEncoder.kt`).
abstract final class LyricVideo {
  static const _androidEncoder = MethodChannel('riflay/video_encoder');

  static bool get supported => Host.isAndroid || ((Host.isWindows || Host.isLinux || Host.isMacOS) && Ffmpeg.available);

  /// The ffmpeg arguments that make [out]: the frames listed in [list] (a concat file), optional audio from [audio]
  /// (a path, or `pipe:0`) from [start] for [length].
  static List<String> arguments({
    required String list,
    String? audio,
    required Duration start,
    required Duration length,
    required String out,
    bool stillImage = true,
  }) => [
    '-hide_banner', '-loglevel', 'error', '-y', //
    '-f', 'concat', '-safe', '0', '-i', list,
    if (audio != null) ...[
      if (start > Duration.zero) ...['-ss', _seconds(start)],
      '-t', _seconds(length),
      '-i', audio,
      '-map', '0:v:0', '-map', '1:a:0',
    ] else ...[
      '-map', '0:v:0',
    ],
    // fps in the filter (not -r) keeps each frame's duration, the last one's too.
    '-vf', 'fps=24,scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p',
    '-c:v', 'libx264', '-preset', 'veryfast',
    if (stillImage) ...['-tune', 'stillimage'],
    '-crf', '18',
    if (audio != null) ...['-c:a', 'aac', '-b:a', '192k'],
    '-t', _seconds(length), '-movflags', '+faststart', out,
  ];

  /// The concat file for [frames] (file names next to it), each shown for its duration.
  static String concatList(List<(String, Duration)> frames) {
    final b = StringBuffer('ffconcat version 1.0\n');
    for (final (name, d) in frames) {
      b.write("file '$name'\nduration ${_seconds(d)}\n");
    }
    // The last frame's duration only counts when the file is listed once more.
    if (frames.isNotEmpty) b.write("file '${frames.last.$1}'\n");
    return b.toString();
  }

  static String _seconds(Duration d) => (d.inMicroseconds / 1e6).toStringAsFixed(3);

  /// Writes the video to [out]: [frames] (PNGs, each held for its duration) over optional song audio from [path] or
  /// [source] (a stream), from [start] for [length].
  static Future<void> encode({
    required List<(Uint8List, Duration)> frames,
    String? path,
    StreamAudioSource? source,
    required Duration start,
    required Duration length,
    required String out,
  }) async {
    assert(path == null || source == null, 'pass at most one of path or source');
    final work = await Directory.systemTemp.createTemp('riflay-lyric-video');
    try {
      final names = <(String, Duration)>[];
      final framePaths = <String>[];
      // Deduplicate identical byte references (e.g. looped Live Poster frames) so disk writes stay tiny & fast.
      final written = <Uint8List, (String, String)>{};
      var uniqueIdx = 0;
      for (var i = 0; i < frames.length; i++) {
        final bytes = frames[i].$1;
        final cached = written[bytes];
        final String name;
        final String full;
        if (cached != null) {
          name = cached.$1;
          full = cached.$2;
        } else {
          name = 'f${uniqueIdx++}.png';
          full = p.join(work.path, name);
          await File(full).writeAsBytes(bytes);
          written[bytes] = (name, full);
        }
        names.add((name, frames[i].$2));
        framePaths.add(full);
      }
      if (Host.isAndroid) {
        var audioPath = path;
        if (audioPath == null && source != null) {
          audioPath = p.join(work.path, 'audio.m4a');
          final req = await source.request();
          final sink = File(audioPath).openWrite();
          try {
            await sink.addStream(req.stream);
          } finally {
            await sink.close();
          }
        }
        await _androidEncoder.invokeMethod<String>('encode', {
          'frames': framePaths,
          'durationsMs': [for (final (_, d) in frames) d.inMilliseconds],
          'audioPath': ?audioPath,
          'startMs': start.inMilliseconds,
          'lengthMs': length.inMilliseconds,
          'outPath': out,
        });
        return;
      }
      final ffmpeg = await Ffmpeg.executable();
      final list = p.join(work.path, 'frames.txt');
      await File(list).writeAsString(concatList(names));
      final hasAudio = path != null || source != null;
      final process = await Process.start(
        ffmpeg,
        arguments(
          list: list,
          audio: hasAudio ? (path ?? 'pipe:0') : null,
          start: start,
          length: length,
          out: out,
          stillImage: written.length <= 4,
        ),
      );
      final errors = process.stderr.transform(const SystemEncoding().decoder).join();
      if (source != null) {
        unawaited(
          Future(() async {
            await process.stdin.addStream((await source.request()).stream);
            await process.stdin.close();
          }).catchError((Object _) {}), // ffmpeg closes its input once it has the cut
        );
      } else {
        unawaited(process.stdin.close());
      }
      final code = await process.exitCode;
      if (code != 0) throw ProcessException(ffmpeg, const [], (await errors).trim(), code);
    } finally {
      work.delete(recursive: true).ignore();
    }
  }
}
