import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/tiling_window.dart';

void main() {
  final calls = <String>[];
  final real = TilingWindow.run;

  /// A window manager that answers with [answers] by the start of the command.
  void answering(String socket, Map<String, Object?> answers) {
    TilingWindow.environment = {socket: 'x'};
    TilingWindow.run = (program, arguments) async {
      final line = '$program ${arguments.join(' ')}';
      for (final MapEntry(:key, :value) in answers.entries) {
        if (line.startsWith(key)) {
          if (!key.contains('-j') && !key.contains('json') && !key.contains('get_')) calls.add(line);
          return value is String ? value : jsonEncode(value);
        }
      }
      calls.add(line);
      return '';
    };
  }

  setUp(calls.clear);
  tearDown(() {
    TilingWindow.environment = null;
    TilingWindow.run = real;
  });

  Future<void> island({bool pin = true}) =>
      TilingWindow.float(const Size(500, 264), at: Alignment.topCenter, gap: 8, pin: pin);

  test('tiling window managers are known by their socket or their session name, desktops are not', () {
    for (final name in ['HYPRLAND_INSTANCE_SIGNATURE', 'SWAYSOCK', 'I3SOCK', 'NIRI_SOCKET']) {
      expect(TilingWindow.isTiling({name: 'x'}), isTrue, reason: name);
      expect(TilingWindow.isTiling({name: ''}), isFalse, reason: 'empty $name');
    }
    expect(TilingWindow.isTiling({'XDG_CURRENT_DESKTOP': 'bspwm'}), isTrue);
    expect(TilingWindow.isTiling({'XDG_CURRENT_DESKTOP': 'sway:wlroots'}), isTrue);
    expect(TilingWindow.isTiling({'DESKTOP_SESSION': '/usr/share/xsessions/awesome'}), isTrue);
    for (final desktop in ['GNOME', 'ubuntu:GNOME', 'KDE', 'XFCE', 'X-Cinnamon', 'COSMIC', '']) {
      expect(TilingWindow.isTiling({'XDG_CURRENT_DESKTOP': desktop}), isFalse, reason: desktop);
    }
  });

  Map<String, Object?> hyprland({required String eval, bool pinned = false}) => {
    'hyprctl -j clients': [
      {'pid': 1, 'monitor': 0},
      {
        'pid': pid,
        'monitor': 1,
        'floating': false,
        'pinned': pinned,
        'at': [10, 50],
        'size': [900, 1000],
      },
    ],
    'hyprctl -j monitors': [
      {'id': 0, 'x': 0, 'y': 0, 'width': 1920, 'height': 1080, 'scale': 1.0},
      {
        'id': 1,
        'x': 1920,
        'y': 0,
        'width': 3840,
        'height': 2160,
        'scale': 2.0,
        'transform': 0,
        'reserved': [0, 40, 0, 0],
      },
    ],
    'hyprctl eval': eval,
  };

  test(
    'Hyprland with a Lua config: floats at the top middle of its own screen, below the bar, then goes back',
    () async {
      answering('HYPRLAND_INSTANCE_SIGNATURE', hyprland(eval: 'ok\n'));
      await island();
      expect(calls, hasLength(1), reason: 'the old syntax is not sent too');
      expect(calls.single, contains('hl.dsp.window.float({ action = "on", window = "pid:$pid" })'));
      expect(calls.single, contains('resize({ x = 500, y = 264,'));
      expect(calls.single, contains('move({ x = 2630, y = 48,'));
      expect(calls.single, contains('pin({ action = "on"'));
      calls.clear();
      await TilingWindow.restore();
      expect(calls.single, contains('float({ action = "off"'));
      expect(calls.single, contains('prop = "border_size", value = "unset"'));
    },
  );

  test('Hyprland with the older config language gets the older commands', () async {
    answering('HYPRLAND_INSTANCE_SIGNATURE', hyprland(eval: 'eval is only supported with the lua config manager'));
    await island();
    expect(calls.last, startsWith('hyprctl --batch dispatch setfloating pid:$pid ; '));
    expect(calls.last, contains('dispatch resizewindowpixel exact 500 264,pid:$pid'));
    expect(calls.last, contains('dispatch movewindowpixel exact 2630 48,pid:$pid'));
    expect(calls.last, contains('dispatch pin pid:$pid'));
    answering('HYPRLAND_INSTANCE_SIGNATURE', hyprland(eval: 'unknown request', pinned: true));
    await island();
    expect(calls.last, isNot(contains('dispatch pin')), reason: 'pin toggles: it would unpin');
    await TilingWindow.restore();
    expect(calls.last, contains('dispatch pin pid:$pid ; dispatch settiled pid:$pid'));
  });

  test('Hyprland opens the intro floating with nothing around it, then tiles it and drops the rule', () async {
    answering('HYPRLAND_INSTANCE_SIGNATURE', hyprland(eval: 'ok\n'));
    expect(await TilingWindow.openIntro(const Size(780, 630)), isTrue);
    expect(calls.single, contains(r'class = "^dev\\.riflay\\.riflay$"'));
    expect(calls.single, contains('float = true, center = true, size = { 780, 630 }, border_size = 0'));
    calls.clear();
    await TilingWindow.closeIntro();
    expect(calls, hasLength(2));
    expect(calls.first, contains('float({ action = "off", window = "pid:$pid" })'));
    expect(calls.last, contains('set_enabled(false)'));
  });

  test('without a rule that can be taken back the intro stays in the tile', () async {
    answering('HYPRLAND_INSTANCE_SIGNATURE', hyprland(eval: 'eval is only supported with the lua config manager'));
    expect(await TilingWindow.openIntro(const Size(780, 630)), isFalse);
    for (final socket in ['SWAYSOCK', 'I3SOCK', 'NIRI_SOCKET']) {
      calls.clear();
      answering(socket, {});
      expect(await TilingWindow.openIntro(const Size(780, 630)), isFalse, reason: socket);
      await TilingWindow.closeIntro();
      expect(calls, isEmpty, reason: socket);
    }
  });

  for (final (socket, program) in [('SWAYSOCK', 'swaymsg'), ('I3SOCK', 'i3-msg')]) {
    test('$program: floats without a border and gets its border and tile back', () async {
      answering(socket, {
        '$program -t get_tree': {
          'type': 'root',
          'nodes': [
            {
              'type': 'workspace',
              'rect': {'x': 0, 'y': 30, 'width': 1920, 'height': 1050},
              'nodes': [
                {
                  'id': 7,
                  'type': 'con',
                  if (socket == 'SWAYSOCK') 'pid': pid else 'window_properties': {'class': 'Dev.riflay.riflay'},
                  'border': 'pixel',
                  'current_border_width': 2,
                  'floating': 'auto_off',
                  'sticky': false,
                },
              ],
            },
          ],
        },
      });
      await island(pin: false);
      expect(
        calls.single,
        '$program [con_id=7] floating enable, border none, sticky disable, '
        'resize set 500 px 264 px, move absolute position 710 px 38 px',
      );
      await TilingWindow.restore();
      expect(calls.last, '$program [con_id=7] sticky disable, border pixel 2, floating disable');
    });
  }

  test('a window manager that does not answer is left alone', () async {
    TilingWindow.environment = {'NIRI_SOCKET': 'x'};
    TilingWindow.run = (program, arguments) async {
      calls.add(arguments[1]);
      return null;
    };
    await island();
    await TilingWindow.restore();
    expect(calls, everyElement('--json'), reason: 'asked, but told nothing');
  });
}
