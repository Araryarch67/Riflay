import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:shared_preferences/shared_preferences.dart';

import '../../platform/host.dart';
import 'internet.dart';

/// Where public rooms are listed, on every broker: `riflay/pub1/<room>`, one retained entry per room.
const publicRoomsPrefix = publicListingPrefix;

/// An entry older than this is a room that went without saying goodbye (the host's app killed): not shown.
const publicRoomStale = Duration(minutes: 3);

/// An entry this new is its host's own word that it's there, whatever its presence says (a broker that keeps no
/// retained messages never shows that).
const publicRoomFresh = Duration(seconds: 20);

/// At most this many rooms are kept: a public broker is anyone's to write to.
const publicRoomsMax = 100;

/// A Listen together room its host chose to show to everyone: anyone with Riflay can see it and join with its code.
///
/// Unlike everything else in a room, an entry is plain JSON (it is meant to be read by strangers), and it carries
/// the join code. A public broker is anyone's to write to, so [parse] trusts nothing in it: lengths are capped,
/// the code must point at the broker it was found on, and an entry from the future or long ago is dropped.
@immutable
class PublicRoom {
  const PublicRoom({
    required this.code,
    required this.name,
    required this.title,
    required this.artist,
    required this.listeners,
    required this.at,
    this.capacity = 0,
    this.ask = false,
  });

  /// The 10-character internet code, without the hyphen.
  final String code;

  /// What the host calls the room (their name by default).
  final String name;

  /// The song playing in it, if any.
  final String title;
  final String artist;

  /// Guests in the room now.
  final int listeners;
  final DateTime at;

  /// The most guests the host lets in; 0 for no limit.
  final int capacity;

  /// The host lets each guest in by hand.
  final bool ask;

  bool get full => capacity > 0 && listeners >= capacity;

  static const maxText = 60;

  static String topicFor(String code) => '$publicRoomsPrefix/${InternetRoomKeys.of(code).room}';

  Uint8List encode() => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': 1,
        'c': code,
        'n': _clean(name),
        't': _clean(title),
        'a': _clean(artist),
        'l': listeners,
        'm': capacity,
        'k': ask,
        'ts': at.millisecondsSinceEpoch,
      }),
    ),
  );

  /// An entry read from [broker]'s list, or null when it isn't a fresh, well-formed one of ours.
  static PublicRoom? parse(String topic, Uint8List bytes, InternetBroker broker, DateTime now) {
    if (bytes.isEmpty || bytes.length > 2048) return null;
    try {
      final j = jsonDecode(utf8.decode(bytes));
      if (j is! Map || j['v'] != 1) return null;
      final code = j['c'], ts = j['ts'], l = j['l'], m = j['m'] ?? 0, k = j['k'] ?? false;
      if (code is! String || ts is! int || l is! int || m is! int || k is! bool) return null;
      if (!identical(brokerForCode(code), broker) || topic != topicFor(code)) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(ts);
      if (now.difference(at) > publicRoomStale || at.difference(now) > internetMaxSkew) return null;
      final name = _clean(j['n']);
      if (name.isEmpty) return null;
      return PublicRoom(
        code: code,
        name: name,
        title: _clean(j['t']),
        artist: _clean(j['a']),
        listeners: l.clamp(0, 99),
        capacity: m.clamp(0, 99),
        ask: k,
        at: at,
      );
    } catch (_) {
      return null;
    }
  }

  /// One line of at most [maxText] characters, without control characters.
  static String _clean(Object? s) {
    if (s is! String) return '';
    final one = s
        .replaceAll(RegExp(r'[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069]'), ' ')
        .trim();
    final chars = one.characters;
    return chars.length > maxText ? chars.take(maxText).toString() : one;
  }
}

/// The public rooms on every broker, live while something listens (the Public rooms page).
class PublicRoomBrowser extends ChangeNotifier {
  PublicRoomBrowser({@visibleForTesting this.open = InternetLink.open, @visibleForTesting bool? network})
    : network = network ?? !Host.environment.containsKey('FLUTTER_TEST');

  /// Off in tests unless asked for, as the app's other network checks: a page opened there stays off the brokers.
  final bool network;

  final Future<InternetLink> Function(InternetBroker broker, {String? will, Duration timeout}) open;

  final _rooms = <String, PublicRoom>{};
  final _links = <InternetLink>[];
  final _linkOf = <InternetBroker, InternetLink>{};

  /// Each listed room's presence topic → its code. An entry outlives a host whose app was killed (up to
  /// [publicRoomStale]), its presence doesn't (the broker empties it), so a room shows only once its host
  /// answers there: no tapping a room that can't be joined.
  final _presence = <String, String>{};
  final _alive = <String>{};
  Timer? _prune;
  var _started = false;
  var _closed = false;

  /// Still connecting to the brokers.
  bool loading = true;

  /// No broker could be reached.
  bool unreachable = false;

  /// The rooms, the fullest first.
  List<PublicRoom> get rooms {
    final now = DateTime.now();
    return _rooms.values
        .where((r) => _alive.contains(r.code) && now.difference(r.at) <= publicRoomStale && !_isHidden(r))
        .toList()
      ..sort((a, b) => b.listeners != a.listeners ? b.listeners - a.listeners : b.at.compareTo(a.at));
  }

  static const _hiddenKey = 'listen.hiddenRooms';

  /// Rooms the owner hid, by code and by their host's name (a room opened again gets a new code), kept on the
  /// device: a public list is anyone's to put a name on.
  final _hidden = <String>{};

  bool _isHidden(PublicRoom r) => _hidden.contains(r.code) || _hidden.contains('name:${r.name.toLowerCase()}');

  /// Takes [room] off this device's list, now and next time.
  Future<void> hide(PublicRoom room) async {
    _hidden.addAll([room.code, 'name:${room.name.toLowerCase()}']);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      // The newest 200: an old troll's name needn't be kept for ever.
      final kept = _hidden.toList();
      await prefs.setStringList(_hiddenKey, kept.sublist((kept.length - 200).clamp(0, kept.length)));
    } catch (_) {}
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      _hidden.addAll((await SharedPreferences.getInstance()).getStringList(_hiddenKey) ?? const []);
    } catch (_) {}
    if (!network) {
      loading = false;
      return notifyListeners();
    }
    await Future.wait([for (final b in internetBrokers) _listen(b)]);
    if (_closed) return;
    loading = false;
    unreachable = _links.isEmpty;
    _prune = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
    notifyListeners();
  }

  Future<void> _listen(InternetBroker broker) async {
    try {
      final link = await open(broker, timeout: const Duration(seconds: 8));
      if (_closed) return unawaited(link.close());
      _links.add(link);
      _linkOf[broker] = link;
      link.messages.stream.listen((m) => heard(broker, m.$1, m.$2));
      link.subscribe('$publicRoomsPrefix/+');
      // Who's there: every public host answers with a fresh entry (a broker may keep no retained ones).
      link.publish(publicQueryTopic, Uint8List.fromList(const [1]));
    } catch (e) {
      debugPrint('Public rooms: ${broker.host}: $e');
    }
  }

  /// One entry from [broker]: added, refreshed, or (empty, its host stopped) taken away.
  @visibleForTesting
  void heard(InternetBroker broker, String topic, Uint8List bytes) {
    if (_closed) return;
    final live = _presence[topic];
    if (live != null) {
      final open =
          InternetCrypto.decrypt(InternetRoomKeys.of(live).key, topic, bytes, maxSkew: null)?.message == 'open';
      if (open ? _alive.add(live) : _alive.remove(live)) notifyListeners();
      return;
    }
    if (bytes.isEmpty) {
      final gone = [
        for (final r in _rooms.values)
          if (PublicRoom.topicFor(r.code) == topic) r.code,
      ];
      for (final code in gone) {
        _rooms.remove(code);
        _alive.remove(code);
        _presence.remove(InternetRoomKeys.of(code).presenceTopic);
      }
      if (gone.isNotEmpty) notifyListeners();
      return;
    }
    final room = PublicRoom.parse(topic, bytes, broker, DateTime.now());
    if (room == null) return;
    if (!_rooms.containsKey(room.code) && _rooms.length >= publicRoomsMax) return;
    if (!_rooms.containsKey(room.code)) {
      final p = InternetRoomKeys.of(room.code).presenceTopic;
      _presence[p] = room.code;
      _linkOf[broker]?.subscribe(p);
    }
    // Just written (an answer to the list's question, or the host's minute): its host is there.
    if (DateTime.now().difference(room.at) < publicRoomFresh) _alive.add(room.code);
    _rooms[room.code] = room;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _prune?.cancel();
    for (final l in _links) {
      unawaited(l.close());
    }
    super.dispose();
  }
}
