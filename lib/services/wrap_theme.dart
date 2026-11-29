import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How a Wrap looks: its colours, background, type and motion. Saved by [name], so a value is never renamed.
enum WrapTheme {
  /// The top song's cover, glowing behind every card (the original look).
  cover,
  coverColors,
  neon,
  vaporwave,
  editorial,
  cassette,
  vinyl,
  poster,
  mono,
  pastel,
  galaxy,
  riso,
  terminal;

  /// The theme saved as [key]; the original look for anything unknown (an older or newer app's value).
  static WrapTheme parse(String? key) => values.asNameMap()[key] ?? cover;

  /// The theme in use; [load] reads the saved one.
  static final chosen = ValueNotifier(cover);

  static const _key = 'wrap.theme';

  static Future<void>? _loading;

  /// Reads the saved theme, once; the original look when it can't be read.
  static Future<void> load() => _loading ??= () async {
    try {
      chosen.value = parse((await SharedPreferences.getInstance()).getString(_key));
    } catch (_) {}
  }();

  static Future<void> choose(WrapTheme theme) async {
    chosen.value = theme;
    await (await SharedPreferences.getInstance()).setString(_key, theme.name);
  }
}
