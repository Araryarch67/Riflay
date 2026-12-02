// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

import 'jiosaavn.dart';

/// Lazily resolves expiring JioSaavn AAC stream URLs when playback starts.
class JiosaavnAudioSource extends StreamAudioSource {
  JiosaavnAudioSource(
    this.songId, {
    this.encryptedMediaUrl,
    JiosaavnClient? client,
    super.tag,
    this.retryDelays = const [Duration(milliseconds: 300), Duration(seconds: 1)],
    this.resolveTimeout = const Duration(seconds: 10),
  }) : client = client ?? JiosaavnClient.instance;

  final String songId;
  final String? encryptedMediaUrl;
  final JiosaavnClient client;
  final List<Duration> retryDelays;
  final Duration resolveTimeout;
  Future<String>? _url;

  Future<String> _resolve() async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await client
            .streamUrl(songId, encryptedMediaUrl: encryptedMediaUrl)
            .timeout(resolveTimeout);
      } catch (error) {
        final transient =
            error is SocketException ||
            error is TimeoutException ||
            error is HttpException ||
            error is http.ClientException ||
            error is FormatException;
        final permanent =
            error is http.ClientException && RegExp(r'HTTP (400|401|403|404|410)\b').hasMatch(error.message);
        if (!transient || permanent || attempt >= retryDelays.length) rethrow;
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final resolved = await (_url ??= _resolve().catchError((Object error) {
      _url = null;
      throw error;
    }));
    final bytes = utf8.encode('#EXTM3U\n#EXTINF:-1,\n$resolved\n#EXT-X-ENDLIST\n');
    final from = (start ?? 0).clamp(0, bytes.length);
    final to = (end ?? bytes.length).clamp(from, bytes.length);
    return StreamAudioResponse(
      sourceLength: bytes.length,
      contentLength: to - from,
      offset: from,
      contentType: 'application/vnd.apple.mpegurl',
      stream: Stream.value(bytes.sublist(from, to)),
    );
  }
}
