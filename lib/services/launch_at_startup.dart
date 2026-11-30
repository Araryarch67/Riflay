import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../app_version.dart';
import '../platform/host.dart';

/// Launches Riflay automatically when the user signs in to their computer.
/// Always OFF by default; only touches OS startup entries when explicitly toggled by the user.
abstract final class LaunchAtStartup {
  static const _prefKey = 'system.launchAtStartup.v1';

  static bool get supported => !kIsWeb && (Host.isWindows || Host.isMacOS || Host.isLinux);

  /// Current state (always defaults to `false` / OFF).
  static final enabled = ValueNotifier<bool>(false);
  static Future<void>? _loading;

  static String get _windowsRunKey => r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static String get _windowsValueName => appName;

  static File _linuxDesktopFile() {
    final home = Platform.environment['HOME'] ?? '';
    final configHome = Platform.environment['XDG_CONFIG_HOME'] ?? p.join(home, '.config');
    final fileName = isNightly ? 'riflay-nightly.desktop' : 'riflay.desktop';
    return File(p.join(configHome, 'autostart', fileName));
  }

  static File _macLaunchAgentFile() {
    final home = Platform.environment['HOME'] ?? '';
    final label = isNightly ? 'dev.riflay.riflay.nightly' : 'dev.riflay.riflay';
    return File(p.join(home, 'Library', 'LaunchAgents', '$label.plist'));
  }

  /// Loads current startup state from the OS (falls back to saved pref, default `false`).
  static Future<void> load() => _loading ??= _doLoad();

  static Future<void> _doLoad() async {
    if (!supported) {
      enabled.value = false;
      return;
    }
    try {
      final osState = await _queryOs();
      if (osState != null) {
        enabled.value = osState;
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_prefKey) ?? false;
    } catch (e) {
      debugPrint('LaunchAtStartup load: $e');
      enabled.value = false;
    }
  }

  /// Enables or disables starting Riflay at OS login. Returns `true` if the OS update succeeded.
  static Future<bool> setEnabled(bool on) async {
    if (!supported) return false;
    try {
      if (Host.isWindows) {
        final exe = Platform.resolvedExecutable;
        final result = on
            ? await Process.run('reg', [
                'add',
                _windowsRunKey,
                '/v',
                _windowsValueName,
                '/t',
                'REG_SZ',
                '/d',
                '"$exe"',
                '/f',
              ])
            : await Process.run('reg', ['delete', _windowsRunKey, '/v', _windowsValueName, '/f']);
        // `reg delete` returns exitCode 1 if the value was already absent; treat disabling an absent key as success.
        if (on && result.exitCode != 0) return false;
      } else if (Host.isLinux) {
        final file = _linuxDesktopFile();
        if (on) {
          await file.parent.create(recursive: true);
          final exe = Platform.resolvedExecutable;
          await file.writeAsString(
            '[Desktop Entry]\n'
            'Type=Application\n'
            'Name=$appName\n'
            'Exec="$exe"\n'
            'X-GNOME-Autostart-enabled=true\n',
          );
        } else if (await file.exists()) {
          await file.delete();
        }
      } else if (Host.isMacOS) {
        final file = _macLaunchAgentFile();
        if (on) {
          await file.parent.create(recursive: true);
          final label = isNightly ? 'dev.riflay.riflay.nightly' : 'dev.riflay.riflay';
          final exe = Platform.resolvedExecutable
              .replaceAll('&', '&amp;')
              .replaceAll('<', '&lt;')
              .replaceAll('>', '&gt;');
          await file.writeAsString(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
            '<plist version="1.0">\n'
            '<dict>\n'
            '  <key>Label</key>\n'
            '  <string>$label</string>\n'
            '  <key>ProgramArguments</key>\n'
            '  <array>\n'
            '    <string>$exe</string>\n'
            '  </array>\n'
            '  <key>RunAtLoad</key>\n'
            '  <true/>\n'
            '</dict>\n'
            '</plist>\n',
          );
        } else if (await file.exists()) {
          await file.delete();
        }
      }
      enabled.value = on;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, on);
      return true;
    } catch (e) {
      debugPrint('LaunchAtStartup setEnabled($on): $e');
      return false;
    }
  }

  static Future<bool?> _queryOs() async {
    try {
      if (Host.isWindows) {
        final res = await Process.run('reg', ['query', _windowsRunKey, '/v', _windowsValueName]);
        return res.exitCode == 0;
      }
      if (Host.isLinux) return await _linuxDesktopFile().exists();
      if (Host.isMacOS) return await _macLaunchAgentFile().exists();
    } catch (_) {}
    return null;
  }
}
