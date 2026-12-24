import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:window_manager/window_manager.dart';

import '../platform/host.dart';

/// Linux's tiling window managers. They place and size windows themselves, so the mini player's small window has to be
/// asked for in their own words: Hyprland, Sway, i3 and niri through their command line, any other one on X11 by
/// showing the window again at a fixed size, which tiling window managers let float.
abstract final class TilingWindow {
  /// Each of these exports its control socket to what it starts.
  static const _sockets = {
    'HYPRLAND_INSTANCE_SIGNATURE': _Hyprland(),
    'SWAYSOCK': _I3('swaymsg'),
    'I3SOCK': _I3('i3-msg'),
    'NIRI_SOCKET': _Niri(),
  };

  /// Without a socket of their own: by the session's name.
  static const _names = {
    'hyprland', 'sway', 'i3', 'niri', //
    'bspwm', 'awesome', 'dwm', 'dwl', 'qtile', 'xmonad', 'river', 'herbstluftwm', 'leftwm', 'spectrwm', //
    'mango', 'mangowc', 'miracle-wm', 'stumpwm', 'ratpoison', 'notion', 'worm', 'wmii', 'penrose',
  };

  /// Whether this session's window manager tiles.
  static final bool active = Host.isLinux && isTiling(Host.environment);

  /// Whether [environment] is a tiling window manager's session.
  @visibleForTesting
  static bool isTiling(Map<String, String> environment) =>
      _sockets.keys.any((name) => environment[name]?.isNotEmpty ?? false) ||
      ['XDG_CURRENT_DESKTOP', 'XDG_SESSION_DESKTOP', 'DESKTOP_SESSION'].any(
        (name) =>
            (environment[name] ?? '').toLowerCase().split(':').any((part) => _names.contains(part.split('/').last)),
      );

  static _Manager? _managerOf(Map<String, String> environment) =>
      _sockets.entries.where((e) => environment[e.key]?.isNotEmpty ?? false).firstOrNull?.value;

  static _Manager? get _manager => _managerOf(environment ?? Host.environment);

  @visibleForTesting
  static Map<String, String>? environment;

  /// Runs a window manager's command and gives what it printed; null when it failed.
  @visibleForTesting
  static Future<String?> Function(String program, List<String> arguments) run = _run;

  static Future<String?> _run(String program, List<String> arguments) async {
    try {
      final result = await Process.run(program, arguments).timeout(const Duration(seconds: 2));
      if (result.exitCode == 0) return '${result.stdout}';
      debugPrint('$program: ${result.stderr}');
    } catch (e) {
      debugPrint('$program: $e');
    }
    return null;
  }

  /// How the window was before it floated, to put it back.
  static _Window? _before;

  /// Shown again at a fixed size, for a manager without a command line.
  static bool _fixed = false;

  /// Only X11 takes a window away and back at any moment: on Wayland a frame still on its way then is an error that ends
  /// the app. There the mini player stays in its tile when the compositor can't be asked.
  static bool get _remaps => (Host.environment['WAYLAND_DISPLAY'] ?? '').isEmpty;

  /// Time for the window manager to take the last change in.
  static Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 150));

  /// Before the window first shows: it will open floating at [size] in the middle of the screen, with nothing drawn
  /// around it, for the see-through intro. False where the window manager can't be told ahead: floated only once it
  /// shows, it would first flash as a tile.
  static Future<bool> openIntro(Size size) async => switch (_manager) {
    final _Hyprland manager => await manager.openIntro(size),
    _ => false,
  };

  /// After the intro: the window takes its tile, border and shadow.
  static Future<void> closeIntro() async {
    if (_manager case final _Hyprland manager) await manager.closeIntro(_settle);
  }

  /// Floats the window at [size], [at] a side of the screen's free part, [gap] from its edges; [pin]: above the
  /// others on every workspace. The window must be resizable and its own minimum size allow [size]. False when only the
  /// window itself can say where it goes.
  static Future<bool> float(Size size, {required Alignment at, required double gap, required bool pin}) async {
    final manager = _manager;
    if (manager == null) {
      if (!_remaps) return true;
      if (!_fixed) {
        // Unmapped and mapped again as a window that can't be resized: those float. GTK opens it at the size the app
        // starts with; once it floats it may be resized as any window.
        await windowManager.hide();
        await windowManager.setResizable(false);
        await _settle();
        await windowManager.show();
        await _settle();
        await windowManager.setResizable(true);
        _fixed = true;
      }
      await windowManager.setMinimumSize(size);
      await windowManager.setSize(size);
      return false;
    }
    final window = await manager.find();
    if (window == null) return true;
    _before ??= window;
    await manager.float(window, at.inscribe(size, window.area.deflate(gap)), pin: pin);
    return true;
  }

  /// Gives the window back to the layout (or its old size, when it floated before).
  static Future<void> restore() async {
    final manager = _manager;
    if (manager == null) {
      if (!_remaps) return;
      _fixed = false;
      await _settle();
      await windowManager.hide();
      await _settle();
      await windowManager.show();
      return;
    }
    final before = _before;
    _before = null;
    if (before != null) await manager.restore(before);
  }
}

/// Riflay's window as its manager knows it. [area]: the free part of its screen, in the manager's coordinates.
typedef _Window = ({String id, bool floating, bool pinned, Rect bounds, Rect area, String border});

Map<String, Object?>? _object(Object? json) => json is Map ? json.cast<String, Object?>() : null;
double _number(Object? json) => json is num ? json.toDouble() : 0;
Rect _rect(Object? json) {
  final r = _object(json) ?? const {};
  return Rect.fromLTWH(_number(r['x']), _number(r['y']), _number(r['width']), _number(r['height']));
}

sealed class _Manager {
  const _Manager();

  Future<_Window?> find();
  Future<void> float(_Window window, Rect to, {required bool pin});
  Future<void> restore(_Window before);

  static Future<Object?> _json(String program, List<String> arguments) async {
    final out = await TilingWindow.run(program, arguments);
    if (out == null) return null;
    try {
      return jsonDecode(out);
    } on FormatException catch (e) {
      debugPrint('$program: ${e.message}');
      return null;
    }
  }
}

class _Hyprland extends _Manager {
  const _Hyprland();

  static String get _pid => 'pid:$pid';

  @override
  Future<_Window?> find() async {
    final clients = await _Manager._json('hyprctl', const ['-j', 'clients']);
    final monitors = await _Manager._json('hyprctl', const ['-j', 'monitors']);
    if (clients is! List || monitors is! List) return null;
    final client = clients.map(_object).where((c) => c?['pid'] == pid).firstOrNull;
    final monitor = monitors.map(_object).where((m) => m?['id'] == client?['monitor']).firstOrNull;
    if (client == null || monitor == null) return null;
    final at = client['at'], size = client['size'], reserved = monitor['reserved'];
    if (at is! List || size is! List) return null;
    final scale = _number(monitor['scale']);
    var screen = Size(_number(monitor['width']), _number(monitor['height'])) / (scale > 0 ? scale : 1);
    // Odd transforms are the ones turned by 90 degrees.
    if (_number(monitor['transform']).toInt().isOdd) screen = screen.flipped;
    final edges = reserved is List && reserved.length == 4
        ? reserved.map(_number).toList()
        : const [0.0, 0.0, 0.0, 0.0];
    return (
      id: _pid,
      floating: client['floating'] == true,
      pinned: client['pinned'] == true,
      bounds: Rect.fromLTWH(_number(at[0]), _number(at[1]), _number(size[0]), _number(size[1])),
      area: EdgeInsets.fromLTRB(
        edges[0],
        edges[1],
        edges[2],
        edges[3],
      ).deflateRect(Offset(_number(monitor['x']), _number(monitor['y'])) & screen),
      border: '',
    );
  }

  /// [lua] for a Lua config (Hyprland 0.55 and later), [old] for the config language before it, which answers `eval`
  /// with an error.
  Future<void> _send(List<String> lua, List<String> old) async {
    final answer = await TilingWindow.run('hyprctl', [
      'eval',
      lua.map((l) => 'hl.dispatch(hl.dsp.window.$l)').join('\n'),
    ]);
    if (answer?.trim() == 'ok') return;
    await TilingWindow.run('hyprctl', ['--batch', old.map((l) => 'dispatch $l').join(' ; ')]);
  }

  /// The intro's window rule, kept in Hyprland's own Lua state: one rule for every launch, on only during the intro.
  /// The user's config file is not touched, and a reload of it drops the rule. The config language before Lua can't
  /// take a rule back, so there the answer isn't "ok" and the intro plays in the tile.
  static const _introRule = 'riflay_intro_rule';

  Future<bool> _eval(String lua) async => (await TilingWindow.run('hyprctl', ['eval', lua]))?.trim() == 'ok';

  Future<bool> openIntro(Size size) => _eval(
    'if $_introRule then $_introRule:set_enabled(true) else '
    '$_introRule = hl.window_rule({ name = "riflay-intro", match = { class = "^dev\\\\.riflay\\\\.riflay\$" }, '
    'float = true, center = true, size = { ${size.width.round()}, ${size.height.round()} }, '
    'border_size = 0, no_shadow = true, no_blur = true, no_anim = true }) end',
  );

  /// The tile first, while nothing is drawn yet, then what Hyprland draws around it.
  Future<void> closeIntro(Future<void> Function() settle) async {
    await _eval('hl.dispatch(hl.dsp.window.float({ action = "off", window = "$_pid" }))');
    await settle();
    await _eval('if $_introRule then $_introRule:set_enabled(false) end');
  }

  static List<String> _luaBounds(Rect to) => [
    'resize({ x = ${to.width.round()}, y = ${to.height.round()}, window = "$_pid" })',
    'move({ x = ${to.left.round()}, y = ${to.top.round()}, window = "$_pid" })',
  ];
  static List<String> _oldBounds(Rect to) => [
    'resizewindowpixel exact ${to.width.round()} ${to.height.round()},$_pid',
    'movewindowpixel exact ${to.left.round()} ${to.top.round()},$_pid',
  ];

  /// What Hyprland draws around the see-through window. The names before 0.53 come last: only one set is known.
  static List<(String, String)> _props({required bool clear}) => [
    for (final (name, value) in const [
      ('border_size', '0'),
      ('no_shadow', '1'),
      ('no_blur', '1'),
      ('bordersize', '0'),
      ('noshadow', '1'),
      ('noblur', '1'),
    ])
      (name, clear ? value : 'unset'),
  ];
  static List<String> _luaProps({required bool clear}) => [
    for (final (name, value) in _props(clear: clear).take(3))
      'set_prop({ prop = "$name", value = "$value", window = "$_pid" })',
  ];
  static List<String> _oldProps({required bool clear}) => [
    for (final (name, value) in _props(clear: clear)) 'setprop $_pid $name $value',
  ];

  @override
  Future<void> float(_Window window, Rect to, {required bool pin}) => _send(
    [
      'float({ action = "on", window = "$_pid" })',
      ..._luaBounds(to),
      'pin({ action = "${pin ? 'on' : 'off'}", window = "$_pid" })',
      ..._luaProps(clear: true),
    ],
    [
      'setfloating $_pid',
      ..._oldBounds(to),
      // It only toggles.
      if (window.pinned != pin) 'pin $_pid',
      ..._oldProps(clear: true),
    ],
  );

  @override
  Future<void> restore(_Window before) async {
    final now = await find();
    await _send(
      [
        'pin({ action = "${before.pinned ? 'on' : 'off'}", window = "$_pid" })',
        if (before.floating) ..._luaBounds(before.bounds) else 'float({ action = "off", window = "$_pid" })',
        ..._luaProps(clear: false),
      ],
      [
        if (now != null && now.pinned != before.pinned) 'pin $_pid',
        if (before.floating) ..._oldBounds(before.bounds) else 'settiled $_pid',
        ..._oldProps(clear: false),
      ],
    );
  }
}

/// i3 and Sway, which speak the same language.
class _I3 extends _Manager {
  const _I3(this.program);

  final String program;

  @override
  Future<_Window?> find() async {
    final tree = _object(await _Manager._json(program, const ['-t', 'get_tree']));
    if (tree == null) return null;
    Rect area = Rect.zero;
    Map<String, Object?>? found;
    void visit(Map<String, Object?> node, Rect workspace) {
      final here = node['type'] == 'workspace' ? _rect(node['rect']) : workspace;
      // i3 knows no process ids: there it goes by the window's class.
      final name = _object(node['window_properties'])?['class'];
      if (node['pid'] == pid || (name is String && name.toLowerCase() == 'dev.riflay.riflay')) {
        found = node;
        area = here;
        return;
      }
      for (final list in [node['nodes'], node['floating_nodes']]) {
        if (list is! List) continue;
        for (final child in list) {
          if (found == null && child is Map) visit(child.cast(), here);
        }
      }
    }

    visit(tree, Rect.zero);
    final node = found;
    if (node == null) return null;
    final border = '${node['border'] ?? 'normal'}';
    return (
      id: '[con_id=${node['id']}]',
      // i3 says "user_on" or "auto_on", Sway a node of its own type.
      floating: node['type'] == 'floating_con' || '${node['floating']}'.endsWith('_on'),
      pinned: node['sticky'] == true,
      bounds: _rect(node['rect']),
      area: area,
      border: const {'normal', 'pixel'}.contains(border)
          ? '$border ${_number(node['current_border_width']).round().clamp(0, 100)}'
          : border,
    );
  }

  Future<void> _send(_Window window, List<String> commands) =>
      TilingWindow.run(program, ['${window.id} ${commands.join(', ')}']);

  static List<String> _bounds(Rect to) => [
    'resize set ${to.width.round()} px ${to.height.round()} px',
    'move absolute position ${to.left.round()} px ${to.top.round()} px',
  ];

  @override
  Future<void> float(_Window window, Rect to, {required bool pin}) =>
      _send(window, ['floating enable', 'border none', 'sticky ${pin ? 'enable' : 'disable'}', ..._bounds(to)]);

  @override
  Future<void> restore(_Window before) => _send(before, [
    'sticky ${before.pinned ? 'enable' : 'disable'}',
    'border ${before.border}',
    if (before.floating) ..._bounds(before.bounds) else 'floating disable',
  ]);
}

/// niri has no way to pin a window; floating ones stay above the tiled ones on their workspace.
class _Niri extends _Manager {
  const _Niri();

  @override
  Future<_Window?> find() async {
    final windows = await _Manager._json('niri', const ['msg', '--json', 'windows']);
    final output = _object(await _Manager._json('niri', const ['msg', '--json', 'focused-output']));
    if (windows is! List || output == null) return null;
    final window = windows.map(_object).where((w) => w?['pid'] == pid).firstOrNull;
    if (window == null) return null;
    return (
      id: '${window['id']}',
      floating: window['is_floating'] == true,
      pinned: false,
      bounds: Rect.zero,
      // Floating windows are placed from the working area's corner.
      area: Offset.zero & _rect(output['logical']).size,
      border: '',
    );
  }

  static Future<void> _action(String name, _Window window, [List<String> more = const []]) =>
      TilingWindow.run('niri', ['msg', 'action', name, '--id', window.id, ...more]);

  @override
  Future<void> float(_Window window, Rect to, {required bool pin}) async {
    await _action('move-window-to-floating', window);
    await _action('set-window-width', window, ['${to.width.round()}']);
    await _action('set-window-height', window, ['${to.height.round()}']);
    await _action('move-floating-window', window, ['-x', '${to.left.round()}', '-y', '${to.top.round()}']);
  }

  @override
  Future<void> restore(_Window before) async {
    if (!before.floating) await _action('move-window-to-tiling', before);
  }
}
