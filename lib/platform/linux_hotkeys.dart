import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One system-wide hotkey, by the id the app knows it by.
@immutable
class Hotkey {
  const Hotkey(
    this.id,
    this.key, {
    this.control = false,
    this.alt = false,
    this.shift = false,
    this.meta = false,
    this.label = '',
  });

  final int id;
  final LogicalKeyboardKey key;
  final bool control, alt, shift, meta;

  /// What it does, in the listener's language: desktops list it in their own settings.
  final String label;
}

/// System-wide hotkeys where the X server can't give them: a Wayland compositor keeps the keyboard to itself, so each
/// has to be asked in its own way.
abstract class LinuxHotkeys {
  void Function(int id)? onPressed;

  /// The desktop turned a hotkey down later than [register] could tell.
  void Function(int id)? onRejected;

  Future<bool> register(Hotkey hotkey);
  Future<void> unregister(int id);
  Future<void> unregisterAll();

  /// What this session offers; null on X11 (the runner grabs keys there) and where there is nothing.
  static Future<LinuxHotkeys?> find() async {
    final env = Platform.environment;
    // Tests must not touch the hotkeys of the desktop they run on.
    if (env.containsKey('FLUTTER_TEST')) return null;
    final hyprland = await HyprlandHotkeys.open(env);
    if (hyprland != null) return hyprland;
    return (env['WAYLAND_DISPLAY'] ?? '').isEmpty ? null : PortalHotkeys.open();
  }

  /// [key]'s name in xkbcommon, which Hyprland and the portal go by; null for a key without one here.
  static String? keyName(LogicalKeyboardKey key) {
    if (_names[key] case final name?) return name;
    final label = key.keyLabel;
    return RegExp(r'^([A-Z0-9]|F[0-9]{1,2})$').hasMatch(label) ? label : null;
  }

  static final _names = {
    LogicalKeyboardKey.space: 'space',
    LogicalKeyboardKey.enter: 'Return',
    LogicalKeyboardKey.tab: 'Tab',
    LogicalKeyboardKey.backspace: 'BackSpace',
    LogicalKeyboardKey.delete: 'Delete',
    LogicalKeyboardKey.insert: 'Insert',
    LogicalKeyboardKey.home: 'Home',
    LogicalKeyboardKey.end: 'End',
    LogicalKeyboardKey.pageUp: 'Prior',
    LogicalKeyboardKey.pageDown: 'Next',
    LogicalKeyboardKey.arrowLeft: 'Left',
    LogicalKeyboardKey.arrowUp: 'Up',
    LogicalKeyboardKey.arrowRight: 'Right',
    LogicalKeyboardKey.arrowDown: 'Down',
    LogicalKeyboardKey.minus: 'minus',
    LogicalKeyboardKey.equal: 'equal',
    LogicalKeyboardKey.bracketLeft: 'bracketleft',
    LogicalKeyboardKey.bracketRight: 'bracketright',
    LogicalKeyboardKey.backslash: 'backslash',
    LogicalKeyboardKey.semicolon: 'semicolon',
    LogicalKeyboardKey.quote: 'apostrophe',
    LogicalKeyboardKey.comma: 'comma',
    LogicalKeyboardKey.period: 'period',
    LogicalKeyboardKey.slash: 'slash',
    LogicalKeyboardKey.backquote: 'grave',
    LogicalKeyboardKey.numpad0: 'KP_0',
    LogicalKeyboardKey.numpad1: 'KP_1',
    LogicalKeyboardKey.numpad2: 'KP_2',
    LogicalKeyboardKey.numpad3: 'KP_3',
    LogicalKeyboardKey.numpad4: 'KP_4',
    LogicalKeyboardKey.numpad5: 'KP_5',
    LogicalKeyboardKey.numpad6: 'KP_6',
    LogicalKeyboardKey.numpad7: 'KP_7',
    LogicalKeyboardKey.numpad8: 'KP_8',
    LogicalKeyboardKey.numpad9: 'KP_9',
    LogicalKeyboardKey.numpadMultiply: 'KP_Multiply',
    LogicalKeyboardKey.numpadAdd: 'KP_Add',
    LogicalKeyboardKey.numpadSubtract: 'KP_Subtract',
    LogicalKeyboardKey.numpadDecimal: 'KP_Decimal',
    LogicalKeyboardKey.numpadDivide: 'KP_Divide',
    LogicalKeyboardKey.numpadEnter: 'KP_Enter',
    LogicalKeyboardKey.mediaPlayPause: 'XF86AudioPlay',
    LogicalKeyboardKey.mediaStop: 'XF86AudioStop',
    LogicalKeyboardKey.mediaTrackNext: 'XF86AudioNext',
    LogicalKeyboardKey.mediaTrackPrevious: 'XF86AudioPrev',
    LogicalKeyboardKey.audioVolumeUp: 'XF86AudioRaiseVolume',
    LogicalKeyboardKey.audioVolumeDown: 'XF86AudioLowerVolume',
    LogicalKeyboardKey.audioVolumeMute: 'XF86AudioMute',
  };
}

/// Hyprland: binds added while it runs, over its own socket; they never reach the user's config file. Its portal only
/// lists hotkeys and leaves the binding to the user, who would have to edit that file.
///
/// A bind sends an event back over Hyprland's event socket. Reloading the config drops every bind added so, and they
/// are added again then.
class HyprlandHotkeys extends LinuxHotkeys {
  HyprlandHotkeys._(this._folder, this._lua);

  final String _folder;

  /// Whether the config is Lua (0.55 and later) and not hyprland.conf: each takes binds in its own language only.
  final bool _lua;

  final _held = <int, Hotkey>{};
  StreamSubscription<String>? _events;

  /// One change at a time: checking for a taken key and adding the bind belong together.
  Future<void> _last = Future.value();

  static const _tag = 'riflay-hotkey';

  static Future<HyprlandHotkeys?> open(Map<String, String> env) async {
    final instance = env['HYPRLAND_INSTANCE_SIGNATURE'], runtime = env['XDG_RUNTIME_DIR'];
    if (instance == null || instance.isEmpty || runtime == null) return null;
    final folder = '$runtime/hypr/$instance';
    try {
      final lua = await _ask(folder, '/eval return 1') == 'ok';
      final self = HyprlandHotkeys._(folder, lua);
      await self._listen();
      return self;
    } catch (e) {
      // Left over from another session, or out of a sandbox's reach.
      debugPrint('Hyprland hotkeys unavailable: $e');
      return null;
    }
  }

  /// Hyprland answers one request per connection, and stands still until it has been sent.
  static Future<String> _ask(String folder, String request) async {
    final socket = await Socket.connect(
      InternetAddress('$folder/.socket.sock', type: InternetAddressType.unix),
      0,
    ).timeout(const Duration(seconds: 2));
    try {
      socket.write(request);
      await socket.flush();
      return (await utf8.decodeStream(socket).timeout(const Duration(seconds: 2))).trim();
    } finally {
      socket.destroy();
    }
  }

  Future<void> _listen() async {
    final socket = await Socket.connect(
      InternetAddress('$_folder/.socket2.sock', type: InternetAddressType.unix),
      0,
    ).timeout(const Duration(seconds: 2));
    _events = socket
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_onEvent, onError: (Object e) => debugPrint('Hyprland events ended: $e'), onDone: socket.destroy);
  }

  void _onEvent(String line) {
    if (line.startsWith('custom>>$_tag:')) {
      final id = int.tryParse(line.substring('custom>>$_tag:'.length));
      if (id != null && _held.containsKey(id)) onPressed?.call(id);
    } else if (line.startsWith('configreloaded>>')) {
      unawaited(
        _inTurn(() async {
          for (final hotkey in _held.values.toList()) {
            if (await _bind(hotkey)) continue;
            _held.remove(hotkey.id);
            onRejected?.call(hotkey.id);
          }
        }).catchError((Object _) {}), // logged there
      );
    }
  }

  Future<T> _inTurn<T>(Future<T> Function() change) {
    final done = _last.then((_) => change());
    _last = done.then((_) {}, onError: (Object e) => debugPrint('Hyprland hotkeys: $e'));
    return done;
  }

  static int _mask(Hotkey h) => (h.shift ? 1 : 0) | (h.control ? 4 : 0) | (h.alt ? 8 : 0) | (h.meta ? 64 : 0);

  static List<String> _modifiers(int mask) => [
    if (mask & 64 != 0) 'SUPER',
    if (mask & 4 != 0) 'CTRL',
    if (mask & 8 != 0) 'ALT',
    if (mask & 1 != 0) 'SHIFT',
  ];

  Future<List<Map<String, dynamic>>> _binds() async =>
      (jsonDecode(await _ask(_folder, 'j/binds')) as List).cast<Map<String, dynamic>>();

  static bool _ours(Map<String, dynamic> bind) => '${bind['description']}'.endsWith('($_tag)');

  static bool _same(Map<String, dynamic> bind, int mask, String key) =>
      bind['modmask'] == mask && '${bind['key']}'.toLowerCase() == key.toLowerCase();

  Future<bool> _bind(Hotkey hotkey) async {
    final key = LinuxHotkeys.keyName(hotkey.key);
    if (key == null) return false;
    final mask = _mask(hotkey);
    final taken = (await _binds()).where((b) => _same(b, mask, key)).toList();
    // Someone else's: both would run, and taking ours off again would take theirs too.
    if (taken.any((b) => !_ours(b))) return false;
    // Left by a run that crashed.
    if (taken.isNotEmpty) await _unbind(mask, key);
    final event = '$_tag:${hotkey.id}';
    final label = 'Riflay: ${hotkey.label.replaceAll(RegExp(r'[\\"\n,#]'), ' ')} ($_tag)';
    final answer = await _ask(
      _folder,
      _lua
          ? '/eval hl.bind("${[..._modifiers(mask), key].join(' + ')}", hl.dsp.event("$event"), '
                '{ description = "$label" })'
          : '/keyword bindd ${_modifiers(mask).join(' ')},$key,$label,event,$event',
    );
    if (answer != 'ok') debugPrint('Hyprland refused a hotkey: $answer');
    return answer == 'ok';
  }

  Future<void> _unbind(int mask, String key) async {
    final answer = await _ask(
      _folder,
      _lua
          ? '/eval hl.unbind("${[..._modifiers(mask), key].join(' + ')}")'
          : '/keyword unbind ${_modifiers(mask).join(' ')},$key',
    );
    if (answer != 'ok') debugPrint('Hyprland kept a hotkey: $answer');
  }

  /// Takes off the binds [which] picks among Riflay's. One sharing its keys with a bind that isn't Riflay's stays
  /// until the next reload: Hyprland only takes both off.
  Future<void> _clear(bool Function(Map<String, dynamic> bind) which) async {
    final binds = await _binds();
    for (final bind in binds.where((b) => _ours(b) && which(b))) {
      final mask = bind['modmask'] as int, key = bind['key'] as String;
      if (binds.any((b) => _same(b, mask, key) && !_ours(b))) continue;
      await _unbind(mask, key);
    }
  }

  @override
  Future<bool> register(Hotkey hotkey) => _inTurn(() async {
    if (!await _bind(hotkey)) return false;
    _held[hotkey.id] = hotkey;
    return true;
  });

  @override
  Future<void> unregister(int id) => _inTurn(() async {
    final hotkey = _held.remove(id);
    final key = hotkey == null ? null : LinuxHotkeys.keyName(hotkey.key);
    if (key != null) await _clear((b) => _same(b, _mask(hotkey!), key));
  });

  @override
  Future<void> unregisterAll() => _inTurn(() async {
    _held.clear();
    await _clear((_) => true);
  });

  @visibleForTesting
  Future<void> dispose() async => _events?.cancel();
}

/// Other Wayland desktops (KDE Plasma, GNOME 48 and later): the Global Shortcuts portal. The desktop asks the user the
/// first time, and may give a hotkey other keys than Riflay's or none.
///
/// A portal session takes its hotkeys once, all together, so every change opens a new one.
class PortalHotkeys extends LinuxHotkeys {
  PortalHotkeys._(this._bus);

  final DBusClient _bus;
  final _wanted = <int, Hotkey>{};
  Timer? _change;
  Future<void> _last = Future.value();
  DBusObjectPath? _session;
  int _tokens = 0;

  static const _name = 'org.freedesktop.portal.Desktop';
  static const _shortcuts = 'org.freedesktop.portal.GlobalShortcuts';

  late final _portal = DBusRemoteObject(_bus, name: _name, path: DBusObjectPath('/org/freedesktop/portal/desktop'));

  static Future<PortalHotkeys?> open({DBusClient? bus}) async {
    final self = PortalHotkeys._(bus ?? DBusClient.session());
    try {
      await self._portal.getProperty(_shortcuts, 'version').timeout(const Duration(seconds: 3));
      DBusSignalStream(self._bus, sender: _name, interface: _shortcuts, name: 'Activated').listen((signal) {
        if (signal.values case [final DBusObjectPath session, final DBusString id, ...] when session == self._session) {
          final known = int.tryParse(id.value);
          if (known != null && self._wanted.containsKey(known)) self.onPressed?.call(known);
        }
      });
      return self;
    } catch (e) {
      debugPrint('No Global Shortcuts portal: $e');
      if (bus == null) await self._bus.close();
      return null;
    }
  }

  @override
  Future<bool> register(Hotkey hotkey) async {
    if (LinuxHotkeys.keyName(hotkey.key) == null) return false;
    _wanted[hotkey.id] = hotkey;
    _changed();
    // The desktop may be asking the user about it for as long as they like: [onRejected] tells of a no.
    return true;
  }

  @override
  Future<void> unregister(int id) async {
    if (_wanted.remove(id) != null) _changed();
  }

  @override
  Future<void> unregisterAll() async {
    if (_wanted.isEmpty) return;
    _wanted.clear();
    _changed();
  }

  /// Several changes come at once (every hotkey at start): one session for all of them.
  void _changed() {
    _change?.cancel();
    _change = Timer(const Duration(milliseconds: 100), () => _last = _last.then((_) => _bindAll()));
  }

  Future<void> _bindAll() async {
    final asked = Map.of(_wanted);
    try {
      if (_session case final old?) {
        _session = null;
        await DBusRemoteObject(
          _bus,
          name: _name,
          path: old,
        ).callMethod('org.freedesktop.portal.Session', 'Close', [], replySignature: DBusSignature(''));
      }
      if (asked.isEmpty) return;
      final opened = await _request(
        'CreateSession',
        (token) => [
          DBusDict.stringVariant({
            'handle_token': DBusString(token),
            'session_handle_token': DBusString('riflay_session_$token'),
          }),
        ],
      );
      final session = _session = DBusObjectPath(opened!['session_handle']!.asString());
      final bound = await _request(
        'BindShortcuts',
        (token) => [
          session,
          DBusArray(DBusSignature('(sa{sv})'), [
            for (final h in asked.values)
              DBusStruct([
                DBusString('${h.id}'),
                DBusDict.stringVariant({
                  'description': DBusString(h.label),
                  'preferred_trigger': DBusString(trigger(h)),
                }),
              ]),
          ]),
          const DBusString(''),
          DBusDict.stringVariant({'handle_token': DBusString(token)}),
        ],
      );
      final given = {
        for (final s in bound?['shortcuts']?.asArray() ?? const <DBusValue>[])
          int.tryParse(s.asStruct().first.asString()),
      };
      _reject(asked.keys.where((id) => !given.contains(id)));
    } catch (e) {
      debugPrint('Global Shortcuts portal: $e');
      _reject(asked.keys);
    }
  }

  void _reject(Iterable<int> ids) {
    for (final id in ids.toList()) {
      if (_wanted.containsKey(id)) onRejected?.call(id);
    }
  }

  /// [h]'s keys as the Shortcuts XDG specification writes them.
  @visibleForTesting
  static String trigger(Hotkey h) {
    final name = LinuxHotkeys.keyName(h.key)!;
    return [
      if (h.control) 'CTRL',
      if (h.alt) 'ALT',
      if (h.shift) 'SHIFT',
      if (h.meta) 'LOGO',
      name.length == 1 ? name.toLowerCase() : name,
    ].join('+');
  }

  /// Calls a portal method and waits for the answer it sends later, as a signal; null when the user said no.
  Future<Map<String, DBusValue>?> _request(String method, List<DBusValue> Function(String token) arguments) async {
    final token = 'riflay_${pid}_${_tokens++}';
    await _bus.ping(); // the bus gives the connection its name with the first message
    final sender = _bus.uniqueName.substring(1).replaceAll('.', '_');
    final answer = Completer<DBusSignal>();
    // Listened for before asking, or a quick answer would be missed.
    final listening = DBusSignalStream(
      _bus,
      sender: _name,
      interface: 'org.freedesktop.portal.Request',
      name: 'Response',
      path: DBusObjectPath('/org/freedesktop/portal/desktop/request/$sender/$token'),
    ).listen((signal) => answer.isCompleted ? null : answer.complete(signal));
    try {
      await _portal.callMethod(_shortcuts, method, arguments(token), replySignature: DBusSignature('o'));
      final signal = await answer.future;
      if (signal.values.first.asUint32() != 0) return null;
      return signal.values[1].asStringVariantDict();
    } finally {
      await listening.cancel();
    }
  }
}
