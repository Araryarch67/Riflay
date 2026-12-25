@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/platform/linux_hotkeys.dart';

/// Answers on Hyprland's two sockets as Hyprland 0.57 does.
class _Hyprland {
  _Hyprland(this.lua);

  final bool lua;
  final binds = <Map<String, dynamic>>[];
  final requests = <String>[];
  final _listeners = <Socket>[];
  late final Directory runtime;
  late final List<ServerSocket> _servers;

  Map<String, String> get env => {'XDG_RUNTIME_DIR': runtime.path, 'HYPRLAND_INSTANCE_SIGNATURE': 'test'};

  Future<void> start() async {
    runtime = await Directory.systemTemp.createTemp('hy');
    final folder = await Directory('${runtime.path}/hypr/test').create(recursive: true);
    Future<ServerSocket> bind(String name) =>
        ServerSocket.bind(InternetAddress('${folder.path}/$name', type: InternetAddressType.unix), 0);
    _servers = [await bind('.socket.sock'), await bind('.socket2.sock')];
    _servers[0].listen((s) async {
      final request = utf8.decode(await s.first);
      requests.add(request);
      s.write(_answer(request));
      await s.flush();
      s.destroy();
    });
    _servers[1].listen(_listeners.add);
  }

  Future<void> stop() async {
    for (final s in _servers) {
      await s.close();
    }
    for (final s in _listeners) {
      s.destroy();
    }
    await runtime.delete(recursive: true);
  }

  void emit(String line) => _listeners.single.write('$line\n');

  void add(String mods, String key, String description) =>
      binds.add({'modmask': _mask(mods), 'key': key, 'description': description});

  static int _mask(String mods) =>
      (mods.contains('SHIFT') ? 1 : 0) |
      (mods.contains('CTRL') ? 4 : 0) |
      (mods.contains('ALT') ? 8 : 0) |
      (mods.contains('SUPER') ? 64 : 0);

  String _answer(String request) {
    if (request == 'j/binds') return jsonEncode(binds);
    if (request.startsWith('/eval') != lua) return "error: can't work with this config";
    if (request == '/eval return 1') return 'ok';
    final add = lua
        ? RegExp(
            r'^/eval hl\.bind\("(?:(.*) \+ )?([^ "]+)", hl\.dsp\.event\("[^"]+"\), \{ description = "([^"]*)" \}\)$',
          )
        : RegExp(r'^/keyword bindd ([^,]*),([^,]+),([^,]*),event,[^,]+$');
    final remove = lua
        ? RegExp(r'^/eval hl\.unbind\("(?:(.*) \+ )?([^ "]+)"\)$')
        : RegExp(r'^/keyword unbind ([^,]*),([^,]+)$');
    if (add.firstMatch(request) case final m?) {
      this.add(m[1] ?? '', m[2]!, m[3]!);
      return 'ok';
    }
    if (remove.firstMatch(request) case final m?) {
      binds.removeWhere((b) => b['modmask'] == _mask(m[1] ?? '') && b['key'] == m[2]);
      return 'ok';
    }
    return 'error: $request';
  }
}

/// The desktop's side of the Global Shortcuts portal; [refuse] are the ids the user leaves without keys.
class _Portal extends DBusObject {
  _Portal() : super(DBusObjectPath('/org/freedesktop/portal/desktop'));

  final refuse = <String>{};
  final bound = <String, String>{};
  final sessions = <DBusObjectPath>[];

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      DBusGetPropertyResponse(const DBusUint32(1));

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    final options = call.values.last.asStringVariantDict();
    final token = options['handle_token']!.asString();
    final sender = call.sender!.substring(1).replaceAll('.', '_');
    final request = DBusObjectPath('/org/freedesktop/portal/desktop/request/$sender/$token');
    final Map<String, DBusValue> results;
    if (call.name == 'CreateSession') {
      final session = _Session(
        DBusObjectPath(
          '/org/freedesktop/portal/desktop/session/$sender/${options['session_handle_token']!.asString()}',
        ),
        this,
      );
      await client!.registerObject(session);
      sessions.add(session.path);
      results = {'session_handle': DBusString(session.path.value)};
    } else {
      expect(call.values.first, sessions.last);
      final asked = [for (final s in call.values[1].asArray()) s.asStruct()];
      bound.clear();
      for (final s in asked) {
        final id = s[0].asString();
        if (!refuse.contains(id)) bound[id] = s[1].asStringVariantDict()['preferred_trigger']!.asString();
      }
      results = {
        'shortcuts': DBusArray(DBusSignature('(sa{sv})'), [
          for (final s in asked)
            if (bound.containsKey(s[0].asString())) DBusStruct(s),
        ]),
      };
    }
    await client!.emitSignal(
      path: request,
      interface: 'org.freedesktop.portal.Request',
      name: 'Response',
      values: [const DBusUint32(0), DBusDict.stringVariant(results)],
    );
    return DBusMethodSuccessResponse([request]);
  }

  Future<void> press(String id) => emitSignal('org.freedesktop.portal.GlobalShortcuts', 'Activated', [
    sessions.last,
    DBusString(id),
    const DBusUint64(0),
    DBusDict.stringVariant(const {}),
  ]);
}

class _Session extends DBusObject {
  _Session(super.path, this.portal);
  final _Portal portal;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    portal.sessions.remove(path);
    portal.bound.clear();
    return DBusMethodSuccessResponse();
  }
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}

const _play = Hotkey(1, LogicalKeyboardKey.keyP, control: true, alt: true, label: 'Play "now", or not');
const _next = Hotkey(2, LogicalKeyboardKey.mediaTrackNext, label: 'Next');

void main() {
  test("a test never reaches the desktop's own hotkeys", () async => expect(await LinuxHotkeys.find(), isNull));

  for (final lua in [true, false]) {
    group('Hyprland with ${lua ? 'a Lua config' : 'hyprland.conf'}', () {
      late _Hyprland desktop;
      late HyprlandHotkeys hotkeys;
      final pressed = <int>[], rejected = <int>[];

      setUp(() async {
        pressed.clear();
        rejected.clear();
        desktop = _Hyprland(lua);
        await desktop.start();
        hotkeys = (await HyprlandHotkeys.open(desktop.env))!
          ..onPressed = pressed.add
          ..onRejected = rejected.add;
        await _until(() => desktop._listeners.isNotEmpty);
      });
      tearDown(() async {
        await hotkeys.dispose();
        await desktop.stop();
      });

      test('binds the keys, hears them, and lets go', () async {
        expect(await hotkeys.register(_play), isTrue);
        expect(await hotkeys.register(_next), isTrue);
        expect(desktop.binds.map((b) => (b['modmask'], b['key'])), [(12, 'P'), (0, 'XF86AudioNext')]);
        desktop
          ..emit('workspace>>2')
          ..emit('custom>>riflay-hotkey:1')
          ..emit('custom>>riflay-hotkey:77')
          ..emit('custom>>someone:2');
        await _until(() => pressed.isNotEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(pressed, [1]);
        await hotkeys.unregister(1);
        expect(desktop.binds.single['key'], 'XF86AudioNext');
        await hotkeys.unregisterAll();
        expect(desktop.binds, isEmpty);
      });

      test("keys the user's own config holds are left alone", () async {
        desktop.add('CTRL ALT', 'p', 'mine');
        expect(await hotkeys.register(_play), isFalse);
        await hotkeys.unregisterAll();
        expect(desktop.binds.single['description'], 'mine');
      });

      test('binds left by a crash are replaced, not doubled', () async {
        desktop.add('CTRL ALT', 'P', 'Riflay: old (riflay-hotkey)');
        expect(await hotkeys.register(_play), isTrue);
        expect(desktop.binds, hasLength(1));
      });

      test('reloading the config brings them back, unless it now holds the keys itself', () async {
        await hotkeys.register(_play);
        await hotkeys.register(_next);
        desktop.binds.clear();
        desktop.add('', 'XF86AudioNext', '');
        desktop.emit('configreloaded>>');
        await _until(() => rejected.isNotEmpty);
        expect(rejected, [2]);
        expect(desktop.binds.map((b) => b['key']), ['XF86AudioNext', 'P']);
      });
    });
  }

  test('no Hyprland, or one that is gone: nothing', () async {
    expect(await HyprlandHotkeys.open(const {}), isNull);
    expect(
      await HyprlandHotkeys.open(const {'XDG_RUNTIME_DIR': '/nonexistent', 'HYPRLAND_INSTANCE_SIGNATURE': 'x'}),
      isNull,
    );
  });

  group('the Global Shortcuts portal', () {
    late DBusServer server;
    late DBusClient desktop, app;

    setUp(() async {
      server = DBusServer();
      final address = await server.listenAddress(DBusAddress.unix(dir: Directory.systemTemp));
      desktop = DBusClient(address);
      app = DBusClient(address);
    });
    tearDown(() async {
      await app.close();
      await desktop.close();
      await server.close();
    });

    test('is not there: nothing', () async => expect(await PortalHotkeys.open(bus: app), isNull));

    test('asks for all at once, hears them, and tells of a refused one', () async {
      final portal = _Portal();
      await desktop.requestName('org.freedesktop.portal.Desktop');
      await desktop.registerObject(portal);
      final pressed = <int>[], rejected = <int>[];
      final hotkeys = (await PortalHotkeys.open(bus: app))!
        ..onPressed = pressed.add
        ..onRejected = rejected.add;

      portal.refuse.add('2');
      expect(await hotkeys.register(_play), isTrue);
      expect(await hotkeys.register(_next), isTrue);
      await _until(() => rejected.isNotEmpty);
      expect(portal.bound, {'1': 'CTRL+ALT+p'});
      expect(rejected, [2]);
      await portal.press('1');
      await _until(() => pressed.isNotEmpty);
      expect(pressed, [1]);

      // A change: the old session goes, a new one takes them all.
      portal.refuse.clear();
      await hotkeys.register(_next);
      await _until(() => portal.bound.length == 2);
      expect(portal.sessions, hasLength(1));
      await portal.press('2');
      await _until(() => pressed.length == 2);

      await hotkeys.unregisterAll();
      await _until(() => portal.sessions.isEmpty);
    });
  });
}
