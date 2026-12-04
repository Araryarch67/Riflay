// StreamAudioSource/Response are just_audio's documented way to feed custom byte streams (see spotify_audio_source.dart).
// ignore_for_file: experimental_member_use

import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

/// A Spotify song Soloist plays, as Riflay's player holds it: silence of the song's length (8 kHz mono 8-bit
/// WAV, about 0.5 MB a minute, made on request). [SoloistFollower] keeps Soloist on [uri] in step with it.
class SoloistAudioSource extends StreamAudioSource {
  SoloistAudioSource(this.trackId, Duration length, {super.tag})
    : _samples = (length.inMilliseconds * _rate / 1000).ceil();

  final String trackId;
  final int _samples;

  String get uri => 'spotify:track:$trackId';

  static const _rate = 8000;
  static const _header = 44;

  int get length => _header + _samples;

  /// The bytes from [start] up to (not including) [end] of the WAV.
  Uint8List bytes(int start, int end) {
    final out = Uint8List(end - start)..fillRange(0, end - start, 0x80); // unsigned 8-bit silence
    if (start < _header) {
      final h = _wavHeader();
      out.setRange(0, (_header - start).clamp(0, out.length), h.sublist(start));
    }
    return out;
  }

  Uint8List _wavHeader() {
    final b = ByteData(_header);
    void tag(int at, String s) {
      for (var i = 0; i < 4; i++) {
        b.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    b.setUint32(4, 36 + _samples, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, _rate, Endian.little);
    b.setUint32(28, _rate, Endian.little); // bytes a second
    b.setUint16(32, 1, Endian.little); // block
    b.setUint16(34, 8, Endian.little); // bits
    tag(36, 'data');
    b.setUint32(40, _samples, Endian.little);
    return b.buffer.asUint8List();
  }

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    final to = (end ?? length).clamp(from, length);
    return StreamAudioResponse(
      sourceLength: length,
      contentLength: to - from,
      offset: from,
      contentType: 'audio/wav',
      stream: Stream.value(bytes(from, to)),
    );
  }
}
