import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:lpinyin/lpinyin.dart';

import '../ui/debug_switches.dart';
import 'latin_phonetics.dart';
import 'lyrics.dart';
import 'romanizer.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// What can be shown under one lyric line.
@immutable
class LineExtras {
  const LineExtras({this.romanized, this.translation});

  /// The line in Latin letters ("kyō mo mata hajimaru"), only for lines in
  /// another script.
  final String? romanized;

  /// The line in the reader's language, only when it is in another one.
  final String? translation;

  static const none = LineExtras();
}

/// Pronunciation and translation of lyrics, the way the Better Lyrics extension
/// does it: Google Translate's free endpoint returns both in one request, and
/// Better Lyrics' own translation service stands in when that fails.
abstract final class LyricsTranslation {
  /// Whether to show each line's pronunciation / translation. Saved.
  static final romanize = ValueNotifier(true);
  static final translate = ValueNotifier(false);

  static final language = ValueNotifier('');
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= _load();

  /// Lets [load] read the settings again (tests that change them between loads).
  @visibleForTesting
  static void debugForgetLoad() => _loading = null;
  static Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    language.value = p.getString('lyrics.targetLanguage') ?? '';
    language.addListener(() => p.setString('lyrics.targetLanguage', language.value));
    romanize.value = p.getBool('lyrics.romanize') ?? true;
    translate.value = p.getBool('lyrics.translate') ?? false;
    romanize.addListener(() => p.setBool('lyrics.romanize', romanize.value));
    translate.addListener(() => p.setBool('lyrics.translate', translate.value));
  }

  /// The device's language ("id", "en"…).
  static String get targetLanguage =>
      language.value.isEmpty ? PlatformDispatcher.instance.locale.languageCode : language.value;

  /// Letters outside the Latin script: kana, kanji, hangul, Cyrillic, Arabic…
  static final _nonLatin = RegExp(r'(?![\p{Script=Latin}])\p{L}', unicode: true);
  static final _kana = RegExp(r'[぀-ヿ]');
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);

  static bool hasNonLatin(String s) => _nonLatin.hasMatch(s);

  /// Whether [s] can show a Pronunciation line: any non-Latin script OR a
  /// foreign Latin-script language with non-obvious spelling (French, German,
  /// Spanish, Portuguese, Italian, Vietnamese, Turkish, Polish, accented Latin).
  static bool canPronounce(String s) => hasNonLatin(s) || LatinPhonetics.likelyForeignLatin(s);

  static final _http = http.Client();
  static final _cache = <String, Future<List<LineExtras>>>{};

  /// Extras for each of [lines], in order. Lines that need nothing get
  /// [LineExtras.none]; throws when neither service could be reached.
  static Future<List<LineExtras>> of(List<String> lines, {String? to, http.Client? client}) {
    final lang = to ?? targetLanguage;
    final key = '$lang\u0000${lines.join('\n')}';
    final future = _cache[key] ??= _of(lines, lang, client ?? _http);
    while (_cache.length > 16) {
      _cache.remove(_cache.keys.first);
    }
    return future.catchError((Object e) {
      _cache.remove(key);
      throw e;
    });
  }

  static Future<List<LineExtras>> _of(List<String> lines, String to, http.Client c) async {
    // Choruses repeat: ask for each distinct line once.
    final unique = {
      for (final l in lines.map((l) => l.trim()))
        if (l.isNotEmpty) l,
    }.toList();
    if (unique.isEmpty) return [for (final _ in lines) LineExtras.none];
    Map<String, LineExtras> found;
    String? detectedLang;
    try {
      final res = await _google(unique, to, c);
      found = res.extras;
      detectedLang = res.lang;
    } catch (_) {
      final res = await _unison(unique, to, c);
      found = res.extras;
      detectedLang = res.lang;
    }

    // When Google is rate-limited (429) or fails to split romanization, Unison still translates
    // but returns null romanization. Fill missing Japanese Kanji readings via ichi.moe, missing
    // Chinese Hanzi readings offline via Pinyin, and foreign Latin-script lines via offline
    // phonetic rules so Pronunciation works reliably across scripts even without Google Translate.
    final isJapanese = detectedLang == 'ja' || unique.any(_kana.hasMatch);
    if (isJapanese) {
      final missingRomaji = [
        for (final l in unique)
          if (hasNonLatin(l) && _han.hasMatch(l) && found[l]?.romanized == null) l,
      ];
      if (missingRomaji.isNotEmpty) {
        try {
          final romaji = await _ichiMoe(missingRomaji, c);
          for (final l in missingRomaji) {
            final r = _useful(romaji[l], l);
            if (r != null) {
              final cur = found[l] ?? LineExtras.none;
              found[l] = LineExtras(romanized: r, translation: cur.translation);
            }
          }
        } catch (e) {
          debugPrint('ichi.moe romaji fallback failed: $e');
        }
      }
    } else {
      // Offline Mandarin Pinyin fallback for Chinese (Hanzi without Kana).
      for (final l in unique) {
        if (_han.hasMatch(l) && found[l]?.romanized == null) {
          final py = _useful(_pinyin(l), l);
          if (py != null) {
            final cur = found[l] ?? LineExtras.none;
            found[l] = LineExtras(romanized: py, translation: cur.translation);
          }
        }
      }
    }

    // Offline fallback for Arabic, Hindi (Devanagari), Thai, or any remaining non-Latin line
    // when Google Translate is rate-limited (429).
    for (final l in unique) {
      if (hasNonLatin(l) && !_han.hasMatch(l) && found[l]?.romanized == null) {
        final fb = _useful(Romanizer.fallback(l), l);
        if (fb != null) {
          final cur = found[l] ?? LineExtras.none;
          found[l] = LineExtras(romanized: fb, translation: cur.translation);
        }
      }
    }

    // Offline phonetic pronunciation guide for foreign Latin-script songs (French, German,
    // Spanish, Portuguese, Italian, Vietnamese, Turkish, Polish, accented European scripts).
    final latinLang = detectedLang ?? LatinPhonetics.detectLanguage(unique.join('\n'));
    if (latinLang != null && LatinPhonetics.supportedLanguages.contains(latinLang.split('-').first.toLowerCase())) {
      for (final l in unique) {
        if (!hasNonLatin(l) && found[l]?.romanized == null) {
          final guide = _useful(LatinPhonetics.pronounce(l, lang: latinLang, targetLanguage: to), l);
          if (guide != null) {
            final cur = found[l] ?? LineExtras.none;
            found[l] = LineExtras(romanized: guide, translation: cur.translation);
          }
        }
      }
    }

    return [for (final l in lines) found[l.trim()] ?? LineExtras.none];
  }

  static String? _pinyin(String line) {
    try {
      final out = PinyinHelper.getPinyinE(line, separator: ' ', defPinyin: '', format: PinyinFormat.WITH_TONE_MARK);
      final cleaned = out.replaceAll(RegExp(r'\s+'), ' ').trim();
      return cleaned.isEmpty ? null : cleaned;
    } catch (_) {
      return null;
    }
  }

  /// [line]'s pronunciation: worked out here for Korean, kana, Cyrillic and Greek (as fans write it, and the same
  /// every time), else [google]'s, tidied ([Romanizer.clean]). `RIFLAY_GOOGLE_ROMANIZATION` keeps Google's as it is.
  static String? romanizedOf(String line, String? google) {
    if (DebugSwitches.googleRomanization) return google;
    return Romanizer.local(line) ?? (google == null ? null : Romanizer.clean(google, line));
  }

  /// Keeps a value only when it adds something to [line].
  static String? _useful(String? value, String line) {
    final v = value?.trim();
    return v == null || v.isEmpty || v.toLowerCase() == line.toLowerCase() ? null : v;
  }

  /// Lines go out joined by a separator that survives both translation and
  /// romanization, chunked to keep the URL short enough.
  static Future<({Map<String, LineExtras> extras, String? lang})> _google(
    List<String> lines,
    String to,
    http.Client c,
  ) async {
    var sep = '0000';
    while (lines.any((l) => l.contains(sep))) {
      sep += '0';
    }
    final chunks = <List<String>>[[]];
    var size = 0;
    for (final l in lines) {
      final cost = Uri.encodeQueryComponent('$l\n$sep\n').length;
      if (size + cost > 4000 && chunks.last.isNotEmpty) {
        chunks.add([]);
        size = 0;
      }
      chunks.last.add(l);
      size += cost;
    }
    final out = <String, LineExtras>{};
    String? detectedLang;
    for (final chunk in chunks) {
      final res = await c
          .get(
            Uri.https('translate.googleapis.com', '/translate_a/single', {
              'client': 'dict-chrome-ex',
              'sl': 'auto',
              'tl': to,
              'dt': ['t', 'rm'],
              'q': chunk.join('\n$sep\n'),
            }),
            headers: const {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 10));
      // A blocked client gets an HTML "Sorry" page, still with a 200 now and then.
      if (res.statusCode != 200 || !res.body.startsWith('[')) throw HttpException('Google Translate ${res.statusCode}');
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as List;
      final parts = (data[0] as List? ?? const []).whereType<List>();
      final translated = parts.where((p) => p.isNotEmpty && p[0] is String).map((p) => p[0] as String).join();
      final romanized = parts
          .where((p) => p.length > 2 && p[0] == null)
          .map((p) => (p.length > 3 ? p[3] : null) ?? p[2] ?? '')
          .join();
      if (data.length > 2 && data[2] is String) detectedLang ??= data[2] as String;
      final sameLanguage = data.length > 2 && data[2] == to;
      List<String>? split(String s) {
        final pieces = s.split(RegExp('\\s*$sep\\s*')).map((p) => p.trim()).toList();
        return pieces.length == chunk.length ? pieces : null;
      }

      // A reply that doesn't split back into the same lines can't be lined up.
      final t = sameLanguage ? null : split(translated);
      final r = split(romanized);
      for (var i = 0; i < chunk.length; i++) {
        final line = chunk[i];
        out[line] = LineExtras(
          romanized: hasNonLatin(line) ? _useful(romanizedOf(line, r?[i]), line) : null,
          translation: _useful(t?[i], line),
        );
      }
    }
    return (extras: out, lang: detectedLang);
  }

  /// [lyrics] as an `.lrc` file to keep beside a downloaded song, each line followed by its pronunciation and its
  /// translation (into the language last picked for lyrics) on lines of their own with the same time, as most players
  /// show them; Riflay folds them back in when it reads the file ([Lyrics.parse]). When neither service answers, the
  /// pronunciations worked out here are still written. Plain lyrics are written as they are.
  static Future<String?> lrcWithExtras(Lyrics lyrics, {String? to, http.Client? client}) async {
    final lrc = lyrics.toLrc();
    if (lrc == null || lyrics.lines.isEmpty) return lrc;
    final texts = [for (final l in lyrics.lines) l.text];
    List<LineExtras> extras;
    try {
      // The language last picked for lyrics is a saved setting: read before it is used.
      if (to == null) await load();
      extras = await of(texts, to: to, client: client);
    } catch (_) {
      extras = [for (final t in texts) LineExtras(romanized: hasNonLatin(t) ? _useful(Romanizer.local(t), t) : null)];
    }
    // toLrc writes one row per line, each starting with the line's time.
    final rows = lrc.split('\n');
    if (rows.length != texts.length) return lrc;
    final out = StringBuffer();
    final stamp = RegExp(r'^\[\d+:\d{2}\.\d{2}\]');
    for (final (i, row) in rows.indexed) {
      out.writeln(row);
      final time = stamp.stringMatch(row);
      if (time == null) continue;
      if (extras[i].romanized case final r?) out.writeln('$time$r');
      if (extras[i].translation case final t?) out.writeln('$time$t');
    }
    return out.toString().trimRight();
  }

  /// Better Lyrics' translation service: translations (and romanization if returned).
  static Future<({Map<String, LineExtras> extras, String? lang})> _unison(
    List<String> lines,
    String to,
    http.Client c,
  ) async {
    for (var attempt = 0; ; attempt++) {
      final res = await c
          .post(
            Uri.https('unison.betterlyrics.org', '/translate'),
            headers: const {
              'content-type': 'application/json',
              'User-Agent': 'Riflay (https://github.com/Araryarch67/Riflay)',
            },
            body: jsonEncode({'lines': lines, 'to': to}),
          )
          .timeout(const Duration(seconds: 15));
      // Its gateway answers 502/503/504 now and then; a short retry usually works.
      if ((res.statusCode == 502 || res.statusCode == 503 || res.statusCode == 504) && attempt < 2) {
        await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
        continue;
      }
      if (res.statusCode != 200) throw HttpException('Better Lyrics translate ${res.statusCode}');
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final out = (data['lines'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (out.length != lines.length) throw const HttpException('Better Lyrics translate: lines don\'t match');
      final detectedLang = data['detectedLang'] as String?;
      return (
        extras: {
          for (var i = 0; i < lines.length; i++)
            lines[i]: LineExtras(
              romanized: hasNonLatin(lines[i])
                  ? _useful(romanizedOf(lines[i], out[i]['romanization'] as String?), lines[i])
                  : null,
              translation: out[i]['needsTranslation'] == false
                  ? null
                  : _useful(out[i]['translation'] as String?, lines[i]),
            ),
        },
        lang: detectedLang,
      );
    }
  }

  /// Japanese Kanji-aware romaji fallback via ichi.moe (word-segmented Hepburn romaji, no API key or Google 429).
  static Future<Map<String, String>> _ichiMoe(List<String> lines, http.Client c) async {
    final chunks = <List<String>>[[]];
    var size = 0;
    for (final l in lines) {
      final cost = Uri.encodeQueryComponent('$l\n').length;
      if (size + cost > 1500 && chunks.last.isNotEmpty) {
        chunks.add([]);
        size = 0;
      }
      chunks.last.add(l);
      size += cost;
    }

    final result = <String, String>{};
    final romajiSpanRe = RegExp(
      r'class="ds-text[^"]*"[^>]*data-part="(\d+)"[^>]*data-pick="0"[^>]*>(.*?)</span>(?=<span class="ds-text|</)',
      dotAll: true,
    );
    final queryFullRe = RegExp(r'<h2 class="query-text-full">(.*?)</h2>', dotAll: true);
    final queryPartRe = RegExp(r'<span class="query-text (query-word|query-misc)"[^>]*data-part="(\d+)"[^>]*>(.*?)</span>', dotAll: true);
    final tagRe = RegExp(r'<[^>]+>');
    final altRe = RegExp(r'([A-Za-zāīūēōĀĪŪĒŌ]+)/[A-Za-zāīūēōĀĪŪĒŌ/]+');

    for (final chunk in chunks) {
      final res = await c
          .get(
            Uri.https('ichi.moe', '/cl/qr/', {'q': chunk.join('\n'), 'r': 'romaji'}),
            headers: const {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) continue;
      final html = utf8.decode(res.bodyBytes);
      final romajiByPart = <int, String>{};
      for (final m in romajiSpanRe.allMatches(html)) {
        final part = int.tryParse(m.group(1)!);
        if (part == null) continue;
        var text = _unescapeHtml(m.group(2)!.replaceAll(tagRe, ''));
        // Ambiguous kanji readings appear as "sora/kara"; pick the primary reading.
        text = text.replaceAllMapped(altRe, (am) => am.group(1)!);
        romajiByPart[part] = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      }
      if (romajiByPart.isEmpty) continue;

      final fullMatch = queryFullRe.firstMatch(html);
      if (fullMatch == null) continue;
      final buf = StringBuffer();
      for (final pm in queryPartRe.allMatches(fullMatch.group(1)!)) {
        final kind = pm.group(1)!;
        final part = int.tryParse(pm.group(2)!);
        if (kind == 'query-word' && part != null && romajiByPart.containsKey(part)) {
          buf.write(romajiByPart[part]);
        } else {
          buf.write(_unescapeHtml(pm.group(3)!));
        }
      }
      final reconstructed = buf.toString().split('\n');
      if (reconstructed.length == chunk.length) {
        for (var i = 0; i < chunk.length; i++) {
          final cleaned = Romanizer.clean(reconstructed[i].replaceAll(RegExp(r'[ \t]+'), ' ').trim(), chunk[i]);
          if (cleaned.isNotEmpty) result[chunk[i]] = cleaned;
        }
      }
    }
    return result;
  }

  static String _unescapeHtml(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&nbsp;', ' ');
}
