import 'dart:io';

/// Updates the Arch package (`riflay-bin`) Riflay runs from, through pacman. pkexec asks for the password in the
/// desktop's own window: Riflay never sees it. Other Linux builds (AppImage, .deb, .rpm, the archive) link to the
/// release page.
abstract final class LinuxPackage {
  static const name = 'riflay-bin';

  /// Whether the running Riflay belongs to the installed package and pkexec can install over it.
  static Future<bool> installed() async {
    if (!Platform.isLinux || Platform.environment.containsKey('FLUTTER_TEST')) return false;
    try {
      final running = await File(Platform.resolvedExecutable).resolveSymbolicLinks();
      final owner = await Process.run('pacman', ['-Qqo', running]);
      if (owner.exitCode != 0 || (owner.stdout as String).trim() != name) return false;
      return (await Process.run('pkexec', ['--version'])).exitCode == 0;
    } on Object {
      return false;
    }
  }

  /// Installs the package file [path]. False when the password window was closed, or none could be shown.
  static Future<bool> install(String path) async {
    final result = await Process.run('pkexec', ['pacman', '-U', '--noconfirm', '--', path]);
    if (result.exitCode == 126 || result.exitCode == 127) return false;
    if (result.exitCode != 0) {
      throw ProcessException('pacman', ['-U', path], (result.stderr as String).trim(), result.exitCode);
    }
    return true;
  }

  /// Starts Riflay again once this process is gone (a second one would only bring the first to the front); not at
  /// all if it is still there after a minute.
  static Future<void> reopenAfterExit() => Process.start('sh', [
    '-c',
    r'i=0; while kill -0 "$1" 2>/dev/null; do i=$((i+1)); [ $i -gt 300 ] && exit; sleep 0.2; done; exec "$2"',
    'riflay-update',
    '$pid',
    // The file was replaced: /proc names the running one "... (deleted)".
    _executable,
  ], mode: ProcessStartMode.detached);

  static final _executable = Platform.resolvedExecutable;

  /// Reads the program's path before an update replaces it.
  static void remember() => _executable;
}
