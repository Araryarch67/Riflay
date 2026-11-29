import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'soundcloud_results.dart' show SearchSource;

/// The desktop title bar's search box, shared with the search page: typing
/// there drives the page's results.
class SearchInput {
  final controller = TextEditingController();
  final focus = FocusNode();

  /// Enter (or a picked suggestion): search now, with this text.
  final submitted = ValueNotifier<(String, int)>(('', 0));

  /// Bumped when the Liquid glass bottom bar opens Search, so the top search bar rises smoothly from the bottom.
  final opened = ValueNotifier<int>(0);
  final _sources = StreamController<SearchSource>.broadcast(sync: true);
  Stream<SearchSource> get sourceSelection => _sources.stream;

  void notifyOpened() => opened.value++;

  void submit(String query) => submitted.value = (query, submitted.value.$2 + 1);

  void selectSource(SearchSource source) {
    if (_sources.hasListener) {
      _sources.add(source);
    } else {
      source.choose();
    }
  }

  void dispose() {
    controller.dispose();
    focus.dispose();
    submitted.dispose();
    opened.dispose();
    _sources.close();
  }
}

/// Searches you made, newest first, for the empty search box.
abstract final class RecentSearches {
  static const _key = 'search.recent.v1';
  static const _max = 8;
  static final cleared = ValueNotifier(0);
  static Future<void> clear() async {
    await (await SharedPreferences.getInstance()).remove(_key);
    cleared.value++;
  }

  static Future<List<String>> load() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];

  static Future<void> add(String query) async {
    final prefs = await SharedPreferences.getInstance();
    final list = [
      query,
      ...(prefs.getStringList(_key) ?? const <String>[]).where((q) => q.toLowerCase() != query.toLowerCase()),
    ];
    await prefs.setStringList(_key, list.take(_max).toList());
  }

  static Future<void> remove(String query) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, (prefs.getStringList(_key) ?? <String>[]).where((q) => q != query).toList());
  }
}
