import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How a Wrap looks: its colours, background, type and motion. Saved by [name], so a value is never renamed.
enum WrapTheme {
  /// Near-black with grain, blurred light bands at the edges, one pastel per card: the story look.
  aurora,
  mono,
  vinyl;

  /// The theme saved as [key]; the story look for anything else (a theme since taken out, or a newer app's).
  static WrapTheme parse(String? key) => values.asNameMap()[key] ?? aurora;

  /// The theme in use; [load] reads the saved one.
  static final chosen = ValueNotifier(aurora);

  // v2: the story look became the default, so an older saved pick is not carried over.
  static const _key = 'wrap.theme.v2';

  static Future<void>? _loading;

  /// Reads the saved theme, once; the story look when it can't be read.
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
