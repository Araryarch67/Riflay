import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/desktop_mic.dart';
import '../platform/host.dart';

/// A song match found by humming, audio recognition, or singing/speaking a lyric snippet.
@immutable
class HumMatch {
  const HumMatch({
    required this.title,
    required this.artist,
    this.album,
    this.snippet,
    this.source = 'LRCLIB',
  });

  final String title;
  final String artist;
  final String? album;
  final String? snippet;
  final String source;

  String get query => '$artist $title'.trim();
}

/// Service powering Sing-to-Search (lyric snippet -> LRCLIB, 100% free) and
/// Hum / Song Recognition (mic clip -> AudD API).
abstract final class HumSearch {
  static const _channel = MethodChannel('riflay/hum_search');
  static const _auddTokenKey = 'hum.auddToken.v1';

  static bool get nativeMicSupported => Host.isAndroid || desktopMicSupported;

  static Future<bool> hasMicPermission() async {
    if (desktopMicSupported) return true;
    if (!Host.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestMicPermission() async {
    if (desktopMicSupported) return true;
    if (!Host.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Listens for spoken/sung lyrics using the OS speech recognizer (Android & Windows).
  static Future<String?> listenLyrics({String locale = 'id-ID'}) async {
    if (desktopMicSupported) return listenDesktopSpeech(locale: locale);
    if (!Host.isAndroid) return null;
    return await _channel.invokeMethod<String>('listenSpeech', {'locale': locale});
  }

  /// Records a short mono WAV clip from the device microphone (Android & Desktop).
  static Future<String?> recordClip({int seconds = 8}) async {
    if (desktopMicSupported) return recordDesktopWav(seconds: seconds);
    if (!Host.isAndroid) return null;
    return await _channel.invokeMethod<String>('recordClip', {'seconds': seconds});
  }

  static Future<void> stop() async {
    if (desktopMicSupported) {
      await stopDesktopMic();
      return;
    }
    if (!Host.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }

  static Future<String> loadAuddToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_auddTokenKey) ?? '';
  }

  static Future<void> saveAuddToken(String token) async {
    final p = await SharedPreferences.getInstance();
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await p.remove(_auddTokenKey);
    } else {
      await p.setString(_auddTokenKey, trimmed);
    }
  }

  /// Searches LRCLIB for songs whose lyrics match a sung/spoken snippet (100% free, no API key).
  static Future<List<HumMatch>> searchByLyrics(String snippet, {http.Client? client}) async {
    final q = snippet.trim();
    if (q.length < 3) return const [];
    final c = client ?? http.Client();
    try {
      final res = await c
          .get(
            Uri.https('lrclib.net', '/api/search', {'q': q}),
            headers: const {'User-Agent': 'Riflay (https://github.com/Araryarch67/Riflay)'},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final list = (jsonDecode(utf8.decode(res.bodyBytes)) as List? ?? const []).whereType<Map<String, dynamic>>();
      final seen = <String>{};
      final out = <HumMatch>[];
      for (final item in list) {
        final title = (item['trackName'] as String? ?? '').trim();
        final artist = (item['artistName'] as String? ?? '').trim();
        if (title.isEmpty || artist.isEmpty) continue;
        final key = '${artist.toLowerCase()}\u0000${title.toLowerCase()}';
        if (!seen.add(key)) continue;
        final plain = (item['plainLyrics'] as String? ?? '').trim();
        out.add(
          HumMatch(
            title: title,
            artist: artist,
            album: (item['albumName'] as String?)?.trim(),
            snippet: _excerptAround(plain, q),
            source: 'Lyrics',
          ),
        );
        if (out.length >= 8) break;
      }
      return out;
    } finally {
      if (client == null) c.close();
    }
  }

  /// Identifies a hummed or recorded audio clip via AudD (`api.audd.io`).
  /// Uses the user's optional free API token if configured, or AudD's public trial token.
  static Future<HumMatch?> recognizeAudio(String wavPath, {String? apiToken}) async {
    final file = File(wavPath);
    if (!file.existsSync()) return null;
    try {
      final token = (apiToken ?? await loadAuddToken()).trim();
      final req = http.MultipartRequest('POST', Uri.https('api.audd.io', '/'));
      if (token.isNotEmpty) {
        req.fields['api_token'] = token;
      }
      req.fields['return'] = 'spotify,apple_music';
      req.files.add(await http.MultipartFile.fromPath('file', wavPath));
      final streamed = await req.send().timeout(const Duration(seconds: 20));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) return null;
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (data['status'] != 'success') return null;
      final r = data['result'];
      if (r is! Map<String, dynamic>) return null;
      final title = (r['title'] as String? ?? '').trim();
      final artist = (r['artist'] as String? ?? '').trim();
      if (title.isEmpty || artist.isEmpty) return null;
      return HumMatch(
        title: title,
        artist: artist,
        album: (r['album'] as String?)?.trim(),
        source: 'AudD',
      );
    } finally {
      try {
        if (file.existsSync()) await file.delete();
      } catch (_) {}
    }
  }

  static String? _excerptAround(String lyrics, String query) {
    if (lyrics.isEmpty) return null;
    final lines = lyrics.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final lowerQ = query.toLowerCase();
    for (final line in lines) {
      if (line.toLowerCase().contains(lowerQ)) return line;
    }
    return lines.isNotEmpty ? lines.first : null;
  }
}
