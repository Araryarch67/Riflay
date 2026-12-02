import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

typedef _MciSendStringWNative = Uint32 Function(
  Pointer<Utf16> lpszCommand,
  Pointer<Utf16> lpszReturnString,
  Uint32 cchReturn,
  IntPtr hwndCallback,
);
typedef _MciSendStringWDart = int Function(
  Pointer<Utf16> lpszCommand,
  Pointer<Utf16> lpszReturnString,
  int cchReturn,
  int hwndCallback,
);

_MciSendStringWDart? _mciSendStringW;
Completer<void>? _activeStop;
Process? _activeProcess;

bool get desktopMicSupported => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

int _mci(String command) {
  _mciSendStringW ??= DynamicLibrary.open('winmm.dll')
      .lookupFunction<_MciSendStringWNative, _MciSendStringWDart>('mciSendStringW');
  final cmdPtr = command.toNativeUtf16();
  try {
    return _mciSendStringW!(cmdPtr, nullptr, 0, 0);
  } finally {
    calloc.free(cmdPtr);
  }
}

/// Records a mono WAV clip from the desktop microphone and returns its file path.
Future<String?> recordDesktopWav({int seconds = 8}) async {
  await stopDesktopMic();
  final outPath = p.join(
    Directory.systemTemp.path,
    'riflay_hum_${DateTime.now().millisecondsSinceEpoch}.wav',
  );

  if (Platform.isWindows) {
    return _recordWindowsWav(outPath, seconds);
  }
  if (Platform.isLinux) {
    return _recordLinuxWav(outPath, seconds);
  }
  if (Platform.isMacOS) {
    return _recordMacWav(outPath, seconds);
  }
  return null;
}

Future<String?> _recordWindowsWav(String outPath, int seconds) async {
  final stop = Completer<void>();
  _activeStop = stop;
  try {
    _mci('close riflay_hum');
    final openErr = _mci('open new type waveaudio alias riflay_hum');
    if (openErr != 0) {
      debugPrint('DesktopMic: MCI open failed ($openErr)');
      return null;
    }
    // Prefer 16 kHz 16-bit mono (compact & ideal for AudD); ignore if driver uses default format.
    _mci('set riflay_hum time format ms bitspersample 16 channels 1 samplespersec 16000 alignment 2 bytespersec 32000');

    final recErr = _mci('record riflay_hum');
    if (recErr != 0) {
      debugPrint('DesktopMic: MCI record failed ($recErr)');
      _mci('close riflay_hum');
      return null;
    }

    await Future.any<void>([
      Future<void>.delayed(Duration(seconds: seconds)),
      stop.future,
    ]);

    _mci('stop riflay_hum');
    if (stop.isCompleted) {
      _mci('close riflay_hum');
      return null;
    }
    final saveErr = _mci('save riflay_hum "$outPath"');
    _mci('close riflay_hum');
    if (saveErr != 0) {
      debugPrint('DesktopMic: MCI save failed ($saveErr)');
      return null;
    }
    final file = File(outPath);
    if (!file.existsSync() || file.lengthSync() <= 44) return null;
    return outPath;
  } catch (e) {
    debugPrint('DesktopMic Windows error: $e');
    try {
      _mci('close riflay_hum');
    } catch (_) {}
    return null;
  } finally {
    if (identical(_activeStop, stop)) _activeStop = null;
  }
}

Future<String?> _recordLinuxWav(String outPath, int seconds) async {
  try {
    final proc = await Process.start('arecord', [
      '-q',
      '-f',
      'S16_LE',
      '-r',
      '16000',
      '-c',
      '1',
      '-d',
      '$seconds',
      outPath,
    ]);
    _activeProcess = proc;
    final code = await proc.exitCode;
    _activeProcess = null;
    if (code != 0) return null;
    final file = File(outPath);
    return file.existsSync() && file.lengthSync() > 44 ? outPath : null;
  } catch (e) {
    debugPrint('DesktopMic Linux error: $e');
    return null;
  }
}

Future<String?> _recordMacWav(String outPath, int seconds) async {
  try {
    final proc = await Process.start('ffmpeg', [
      '-y',
      '-f',
      'avfoundation',
      '-i',
      ':0',
      '-t',
      '$seconds',
      '-ar',
      '16000',
      '-ac',
      '1',
      outPath,
    ]);
    _activeProcess = proc;
    final code = await proc.exitCode;
    _activeProcess = null;
    if (code != 0) return null;
    final file = File(outPath);
    return file.existsSync() && file.lengthSync() > 44 ? outPath : null;
  } catch (e) {
    debugPrint('DesktopMic macOS error: $e');
    return null;
  }
}

/// Listens for a spoken/sung lyric phrase using Windows built-in Speech Recognition.
Future<String?> listenDesktopSpeech({String locale = 'id-ID'}) async {
  await stopDesktopMic();
  if (!Platform.isWindows) return null;

  // Uses .NET System.Speech.Recognition (built into Windows) with fallback to the
  // system's installed speech recognizer culture if the requested locale isn't installed.
  final script = '''
Add-Type -AssemblyName System.Speech
\$rec = \$null
try {
  \$rec = New-Object System.Speech.Recognition.SpeechRecognitionEngine([System.Globalization.CultureInfo]::GetCultureInfo('$locale'))
} catch {
  \$rec = New-Object System.Speech.Recognition.SpeechRecognitionEngine
}
\$rec.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
\$rec.SetInputToDefaultAudioDevice()
\$res = \$rec.Recognize([TimeSpan]::FromSeconds(9))
\$rec.Dispose()
if (\$res -ne \$null -and \$res.Text) { Write-Output \$res.Text }
''';

  try {
    final proc = await Process.start(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-Command', script],
      runInShell: false,
    );
    _activeProcess = proc;
    final stdoutFuture = proc.stdout.transform(const SystemEncoding().decoder).join();
    await proc.exitCode.timeout(
      const Duration(seconds: 12),
      onTimeout: () {
        proc.kill();
        return -1;
      },
    );
    _activeProcess = null;
    final text = (await stdoutFuture).trim();
    return text.isEmpty ? null : text;
  } catch (e) {
    debugPrint('DesktopSpeech error: $e');
    return null;
  }
}

Future<void> stopDesktopMic() async {
  final stop = _activeStop;
  if (stop != null && !stop.isCompleted) {
    stop.complete();
  }
  final proc = _activeProcess;
  _activeProcess = null;
  if (proc != null) {
    try {
      proc.kill();
    } catch (_) {}
  }
}
