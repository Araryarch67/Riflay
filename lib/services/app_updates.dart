import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_version.dart';
import '../platform/host.dart';
import '../platform/linux_package.dart';
import '../platform/windows_setup.dart';
import 'system_tray.dart';

/// A verified download advertised by the official GitHub release.
class UpdateAsset {
  const UpdateAsset(this.name, this.url, this.bytes, this.sha256Digest);
  final String name;
  final Uri url;
  final int bytes;
  final String sha256Digest;
}

/// Stable release metadata; downloads are restricted to this repository.
class AppRelease {
  const AppRelease(this.version, this.url, this.assets, {this.build});
  final String version;

  /// The build after the version in the release's title (v1.9.0+126); null when the title has none.
  final int? build;
  final Uri url;
  final List<UpdateAsset> assets;

  static const repository = 'https://github.com/Araryarch67/Riflay';
  static const windowsInstallerName = 'Riflay-windows-x64-setup.exe';
  static const linuxPackageName = 'Riflay-linux-x86_64.pkg.tar.zst';

  static AppRelease parse(Map<String, dynamic> json) {
    final tag = json['tag_name'] as String? ?? '';
    if (!RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag) || json['draft'] != false || json['prerelease'] != false) {
      throw const FormatException('Not a stable release');
    }
    final page = Uri.parse('$repository/releases/tag/$tag');
    if (json['html_url'] != page.toString()) throw const FormatException('Unexpected release repository');
    final assets = <UpdateAsset>[];
    for (final raw in json['assets'] as List? ?? const []) {
      if (raw is! Map<String, dynamic> || raw['state'] != 'uploaded') continue;
      final name = raw['name'];
      final size = raw['size'];
      final digest = raw['digest'];
      if (name is! String ||
          name != windowsInstallerName &&
              name != linuxPackageName &&
              !RegExp(r'^Riflay-android(?:-arm64|-arm32|-x86_64)?\.apk$').hasMatch(name)) {
        continue;
      }
      if (size is! int || size <= 0 || size > 512 * 1024 * 1024) continue;
      if (digest is! String || !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest)) continue;
      final url = Uri.parse('$repository/releases/download/$tag/$name');
      if (raw['browser_download_url'] != url.toString()) continue;
      assets.add(UpdateAsset(name, url, size, digest.substring(7).toLowerCase()));
    }
    final titled = RegExp(r'^v(\d+\.\d+\.\d+)\+(\d+)$').firstMatch(json['name'] as String? ?? '');
    final build = titled != null && titled[1] == tag.substring(1) ? int.parse(titled[2]!) : null;
    return AppRelease(tag.substring(1), page, List.unmodifiable(assets), build: build);
  }

  /// Use numeric components, so 1.10.0 is newer than 1.9.9. The same version is newer with a higher [build] than
  /// the installed one (a release rebuilt with a fix: 1.9.0+126 over 1.9.0+125).
  bool newerThan(String installed, {int? build}) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$').firstMatch(installed);
    if (match == null) throw const FormatException('Unknown installed version');
    final latest = version.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final current = int.parse(match.group(i + 1)!);
      if (latest[i] != current) return latest[i] > current;
    }
    if (installed.contains('-')) return true;
    return build != null && this.build != null && this.build! > build;
  }

  /// Newer than [installed] by its patch number only (1.5.0 to 1.5.1): fixes, not worth interrupting for. It is
  /// still offered in Settings › About.
  bool patchAbove(String installed) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(installed);
    if (match == null || !newerThan(installed)) return false;
    final latest = version.split('.').map(int.parse).toList();
    return latest[0] == int.parse(match.group(1)!) && latest[1] == int.parse(match.group(2)!);
  }

  /// Prefer the first supported ABI reported by Android, then the universal APK.
  UpdateAsset? androidAsset(List<String> abis) {
    for (final abi in abis) {
      final suffix = switch (abi) {
        'arm64-v8a' => 'arm64',
        'armeabi-v7a' => 'arm32',
        'x86_64' => 'x86_64',
        _ => null,
      };
      if (suffix == null) continue;
      for (final asset in assets) {
        if (asset.name == 'Riflay-android-$suffix.apk') return asset;
      }
    }
    for (final asset in assets) {
      if (asset.name == 'Riflay-android.apk') return asset;
    }
    return null;
  }

  UpdateAsset? get windowsAsset => assets.where((asset) => asset.name == windowsInstallerName).firstOrNull;
  UpdateAsset? get linuxAsset => assets.where((asset) => asset.name == linuxPackageName).firstOrNull;
}

/// Checks on request (Settings › About), and once a start in the background ([checkAtStart]). Android downloads are
/// size- and SHA-256-checked; the native installer separately checks the package, version and signing key.
class AppUpdates {
  /// Off with `RIFLAY_NO_UPDATE_CHECK`: no check at start, only the one in Settings › About. Nightly builds
  /// skip it too: the stable release is a different app, not an update.
  static const _checksAtStart = !bool.fromEnvironment('RIFLAY_NO_UPDATE_CHECK') && !isNightly;
  static const _remindKey = 'updates.remindOnStartup.v1';
  static const _lastInstalledDigestKey = 'updates.lastInstalledDigest.v1';
  static bool _checkedAtStart = false;
  static int _activeDownloads = 0;

  /// True while any in-app update download is actively running.
  static bool get isDownloading => _activeDownloads > 0;

  /// Whether Riflay checks for updates automatically on startup and reminds the user.
  static final remindOnStartup = ValueNotifier<bool>(true);
  static Future<void>? _remindLoading;

  static Future<void> loadReminderPref() => _remindLoading ??= () async {
    final prefs = await SharedPreferences.getInstance();
    remindOnStartup.value = prefs.getBool(_remindKey) ?? true;
  }();

  static Future<void> setRemindOnStartup(bool value) async {
    remindOnStartup.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_remindKey, value);
  }

  /// Once a start, a while after the window is up and quietly: one request for the latest release. [found] gets a
  /// newer one, with the checker that found it (for its download); the latest version, no connection or an error
  /// show nothing. A second call in the same run does nothing.
  static Future<void> checkAtStart(void Function(AppUpdates updates, AppRelease release) found) async {
    if (!_checksAtStart || _checkedAtStart || Host.isWeb || Host.environment.containsKey('FLUTTER_TEST')) return;
    await loadReminderPref();
    if (!remindOnStartup.value) return;
    _checkedAtStart = true;
    await Future<void>.delayed(const Duration(seconds: 10));
    await _checkOnce(found);
  }

  static Timer? _recheck;

  /// Every 6 hours while Riflay keeps running (the tray, playback in the background on a phone), the same check as
  /// at start, while "Remind about updates" is on.
  static void recheckPeriodically(void Function(AppUpdates updates, AppRelease release) found) {
    if (!_checksAtStart || _recheck != null || Host.isWeb || Host.environment.containsKey('FLUTTER_TEST')) return;
    _recheck = Timer.periodic(const Duration(hours: 6), (_) async {
      await loadReminderPref();
      if (remindOnStartup.value) await _checkOnce(found);
    });
  }

  static Future<void> _checkOnce(void Function(AppUpdates updates, AppRelease release) found) async {
    if (isDownloading) return;
    final updates = AppUpdates();
    try {
      final release = await updates.check();
      if (isDownloading) {
        updates.dispose();
        return;
      }
      final asset = updates.assetFor(release);
      final installerReady = updates.desktopInstaller && asset != null;
      if (asset != null) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getString(_lastInstalledDigestKey) == asset.sha256Digest) {
          updates.dispose();
          return;
        }
      }
      if (release.newerThan(updates.installedVersion, build: updates.installedBuild) &&
          (installerReady || !release.patchAbove(updates.installedVersion))) {
        return found(updates, release);
      }
    } catch (e) {
      debugPrint('Update check at start: $e');
    }
    updates.dispose();
  }

  AppUpdates({
    http.Client? client,
    bool? android,
    Future<Directory> Function()? cacheDirectory,
    @visibleForTesting Future<String?> Function()? findWindowsInstall,
    @visibleForTesting Future<void> Function(String, String)? launchWindowsSetup,
    @visibleForTesting Future<void> Function()? quitWindows,
    @visibleForTesting Future<bool> Function()? findLinuxPackage,
    @visibleForTesting Future<bool> Function(String)? installLinuxPackage,
    @visibleForTesting Future<void> Function()? reopenLinux,
    @visibleForTesting Future<void> Function(Duration)? retryDelay,
  }) : _client = client ?? http.Client(),
       android = android ?? Host.isAndroid,
       _findWindowsInstall = findWindowsInstall ?? WindowsSetup.installedDirectory,
       _launchWindowsSetup = launchWindowsSetup ?? WindowsSetup.install,
       _quitWindows = quitWindows ?? SystemTray.quitForUpdate,
       _findLinuxPackage = findLinuxPackage ?? LinuxPackage.installed,
       _installLinuxPackage = installLinuxPackage ?? LinuxPackage.install,
       _reopenLinux = reopenLinux ?? LinuxPackage.reopenAfterExit,
       // Not Linux's /tmp: everyone on the computer can write there.
       _cacheDirectory = cacheDirectory ?? (Host.isLinux ? getApplicationCacheDirectory : getTemporaryDirectory),
       _retryDelay = retryDelay ?? Future<void>.delayed;

  static const _channel = MethodChannel('riflay/updates');
  static const _maxAutoResumeAttempts = 3;
  final http.Client _client;
  final Future<Directory> Function() _cacheDirectory;
  final Future<String?> Function() _findWindowsInstall;
  final Future<void> Function(String, String) _launchWindowsSetup;
  final Future<void> Function() _quitWindows;
  final Future<bool> Function() _findLinuxPackage;
  final Future<bool> Function(String) _installLinuxPackage;
  final Future<void> Function() _reopenLinux;
  final Future<void> Function(Duration) _retryDelay;
  final bool android;
  String? _windowsDirectory;
  ({String path, UpdateAsset asset})? _verifiedSetup;
  String? _verifiedAndroidDigest;
  bool get windowsInstaller => _windowsDirectory != null;

  /// Riflay runs from the Arch package, which pacman can update.
  bool get linuxPackage => _linuxPackage;
  bool _linuxPackage = false;

  /// Riflay installs the update itself, closes and opens again.
  bool get desktopInstaller => windowsInstaller || linuxPackage;
  String installedVersion = appVersion;
  int installedBuild = appBuild;
  List<String> _abis = const [];

  Future<AppRelease> check() async {
    if (android) {
      final info = await _channel.invokeMapMethod<String, dynamic>('info');
      installedVersion = info?['version'] as String? ?? appVersion;
      _abis = (info?['abis'] as List? ?? const []).cast<String>();
    } else {
      _windowsDirectory = await _findWindowsInstall();
      _linuxPackage = await _findLinuxPackage();
    }
    final response = await _client
        .get(
          Uri.parse('https://api.github.com/repos/Araryarch67/Riflay/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'Riflay/$appVersion'},
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 200) {
      return AppRelease.parse(jsonDecode(response.body) as Map<String, dynamic>);
    }
    if (response.statusCode == 403 || response.statusCode == 429) {
      return _checkViaWeb();
    }
    throw StateError('Release check returned ${response.statusCode}');
  }

  /// Rate-limit-free fallback when unauthenticated `api.github.com` returns 403/429 (60 req/hr shared per IP).
  /// Resolves the latest stable tag via GitHub's web redirect and reads verified SHA-256 digests from the release's
  /// `SHA256SUMS` asset on GitHub's download CDN.
  Future<AppRelease> _checkViaWeb() async {
    final latestReq = http.Request('GET', Uri.parse('${AppRelease.repository}/releases/latest'))
      ..followRedirects = false
      ..headers['User-Agent'] = 'Riflay/$appVersion';
    final latestRes = await _client.send(latestReq).timeout(const Duration(seconds: 20));
    await latestRes.stream.drain<void>();
    final location = latestRes.headers['location'] ?? latestRes.request?.url.toString() ?? '';
    final tagMatch = RegExp('^${RegExp.escape(AppRelease.repository)}/releases/tag/(v\\d+\\.\\d+\\.\\d+)\$')
        .firstMatch(location);
    if (tagMatch == null) {
      throw StateError('Could not resolve latest release tag (HTTP ${latestRes.statusCode})');
    }
    final tag = tagMatch.group(1)!;
    final page = Uri.parse('${AppRelease.repository}/releases/tag/$tag');

    final assets = <UpdateAsset>[];
    if (android || desktopInstaller) {
      final sumNames = [
        'SHA256SUMS',
        if (android) 'SHA256SUMS-android',
        if (windowsInstaller) 'SHA256SUMS-windows',
        if (linuxPackage) 'SHA256SUMS-linux',
      ];
      final digests = <String, String>{};
      for (final sumFile in sumNames) {
        final sumRes = await _client
            .get(
              Uri.parse('${AppRelease.repository}/releases/download/$tag/$sumFile'),
              headers: {'User-Agent': 'Riflay/$appVersion'},
            )
            .timeout(const Duration(seconds: 20));
        if (sumRes.statusCode != 200) continue;
        for (final line in LineSplitter.split(sumRes.body)) {
          final m = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(\S+)$').firstMatch(line.trim());
          if (m == null) continue;
          final digest = m.group(1)!.toLowerCase();
          final name = m.group(2)!;
          if (name == AppRelease.windowsInstallerName ||
              name == AppRelease.linuxPackageName ||
              RegExp(r'^Riflay-android(?:-arm64|-arm32|-x86_64)?\.apk$').hasMatch(name)) {
            digests[name] = digest;
          }
        }
        if (digests.isNotEmpty) break;
      }

      final wantedName = _pickPreferredAssetName(digests.keys);
      if (wantedName != null) {
        final url = Uri.parse('${AppRelease.repository}/releases/download/$tag/$wantedName');
        final headRes = await _client
            .head(url, headers: {'User-Agent': 'Riflay/$appVersion'})
            .timeout(const Duration(seconds: 20));
        final length = int.tryParse(headRes.headers['content-length'] ?? '');
        if (headRes.statusCode == 200 && length != null && length > 0 && length <= 512 * 1024 * 1024) {
          assets.add(UpdateAsset(wantedName, url, length, digests[wantedName]!));
        }
      }
    }
    return AppRelease(tag.substring(1), page, List.unmodifiable(assets));
  }

  String? _pickPreferredAssetName(Iterable<String> available) {
    final names = available.toSet();
    if (android) {
      for (final abi in _abis) {
        final suffix = switch (abi) {
          'arm64-v8a' => 'arm64',
          'armeabi-v7a' => 'arm32',
          'x86_64' => 'x86_64',
          _ => null,
        };
        if (suffix != null && names.contains('Riflay-android-$suffix.apk')) {
          return 'Riflay-android-$suffix.apk';
        }
      }
      if (names.contains('Riflay-android.apk')) return 'Riflay-android.apk';
      return null;
    }
    if (windowsInstaller && names.contains(AppRelease.windowsInstallerName)) {
      return AppRelease.windowsInstallerName;
    }
    if (linuxPackage && names.contains(AppRelease.linuxPackageName)) return AppRelease.linuxPackageName;
    return null;
  }

  UpdateAsset? assetFor(AppRelease release) => android
      ? release.androidAsset(_abis)
      : windowsInstaller
      ? release.windowsAsset
      : linuxPackage
      ? release.linuxAsset
      : null;

  /// Deletes update files left from before: an installed update's APK (the installer was done with it before this
  /// version could start) and an unfinished download. Tens of megabytes each, which otherwise stayed in the cache
  /// until the next update.
  Future<int> cleanUp() async {
    if (!android && !Host.isWindows && !Host.isLinux) return 0;
    var removed = 0;
    try {
      final folder = Directory(p.join((await _cacheDirectory()).path, 'app-updates'));
      if (!folder.existsSync()) return 0;
      await for (final file in folder.list()) {
        final name = p.basename(file.path);
        final pattern =
            '\\.${android
                ? 'apk'
                : Host.isLinux
                ? r'pkg\.tar\.zst'
                : 'exe'}(?:\\.part(?:\\.sha)?)?\$';
        if (file is File && RegExp('^riflay-[0-9]+\\.[0-9]+\\.[0-9]+$pattern').hasMatch(name)) {
          try {
            await file.delete();
            removed++;
          } on FileSystemException {
            // An installer can still be exiting while the updated app starts.
          }
        }
      }
    } catch (e) {
      debugPrint('Cleaning up updates: $e');
    }
    return removed;
  }

  /// [reinstall]: the version already installed, fetched again (a release that was rebuilt under the same number).
  Future<String> download(AppRelease release, void Function(double) progress, {bool reinstall = false}) async {
    final asset = assetFor(release);
    final wanted =
        release.newerThan(installedVersion, build: installedBuild) ||
        (reinstall && release.version == installedVersion);
    if (asset == null || !wanted) throw StateError('No verified update for this device');
    if (!android) _verifiedSetup = null;
    final folder = Directory(p.join((await _cacheDirectory()).path, 'app-updates'));
    await folder.create(recursive: true);
    await for (final file in folder.list()) {
      if (android && file is File && p.basename(file.path).startsWith('riflay-') && file.path.endsWith('.apk')) {
        await file.delete();
      }
    }
    final target = File(
      p.join(
        folder.path,
        'riflay-${release.version}.${android
            ? 'apk'
            : linuxPackage
            ? 'pkg.tar.zst'
            : 'exe'}',
      ),
    );
    final partial = File('${target.path}.part');
    final partialMeta = File('${partial.path}.sha');
    _activeDownloads++;
    try {
      // Discard any stale partial from a different build/digest or corrupted size.
      var existing = 0;
      if (partial.existsSync()) {
        final savedDigest = partialMeta.existsSync() ? (await partialMeta.readAsString()).trim() : null;
        final len = await partial.length();
        if (savedDigest == asset.sha256Digest && len > 0 && len <= asset.bytes) {
          existing = len;
        } else {
          await _deleteQuietly(partial);
          await _deleteQuietly(partialMeta);
        }
      } else if (partialMeta.existsSync()) {
        await _deleteQuietly(partialMeta);
      }

      if (existing > 0) {
        progress(existing / asset.bytes);
      }

      // IDM-style resumable download: continue from the last verified byte via HTTP Range and automatically
      // retry transient network/stream interruptions without losing already-downloaded bytes.
      var received = existing;
      var attempt = 0;
      while (received < asset.bytes) {
        try {
          received = await _downloadSegment(
            asset: asset,
            partial: partial,
            partialMeta: partialMeta,
            offset: received,
            progress: progress,
          );
          if (received < asset.bytes) {
            throw const _TransientDownloadError('Incomplete update stream');
          }
        } on _TransientDownloadError {
          // Keep partial + .sha on disk so auto-retry (or a later manual retry) resumes from the last byte.
          received = partial.existsSync() ? await partial.length() : 0;
          if (attempt >= _maxAutoResumeAttempts) {
            throw const FormatException('Incomplete update');
          }
          attempt++;
          await _retryDelay(Duration(seconds: 1 << (attempt - 1)));
        } on SocketException {
          received = partial.existsSync() ? await partial.length() : 0;
          if (attempt >= _maxAutoResumeAttempts) rethrow;
          attempt++;
          await _retryDelay(Duration(seconds: 1 << (attempt - 1)));
        } on HttpException {
          received = partial.existsSync() ? await partial.length() : 0;
          if (attempt >= _maxAutoResumeAttempts) rethrow;
          attempt++;
          await _retryDelay(Duration(seconds: 1 << (attempt - 1)));
        } on http.ClientException {
          received = partial.existsSync() ? await partial.length() : 0;
          if (attempt >= _maxAutoResumeAttempts) rethrow;
          attempt++;
          await _retryDelay(Duration(seconds: 1 << (attempt - 1)));
        } on TimeoutException {
          received = partial.existsSync() ? await partial.length() : 0;
          if (attempt >= _maxAutoResumeAttempts) rethrow;
          attempt++;
          await _retryDelay(Duration(seconds: 1 << (attempt - 1)));
        }
      }

      final digest = await sha256.bind(partial.openRead()).first;
      if (digest.toString() != asset.sha256Digest) {
        await _deleteQuietly(partial);
        await _deleteQuietly(partialMeta);
        throw const FormatException('Update checksum mismatch');
      }
      await partial.rename(target.path);
      await _deleteQuietly(partialMeta);
      if (android) {
        _verifiedAndroidDigest = asset.sha256Digest;
      } else {
        _verifiedSetup = (path: target.path, asset: asset);
      }
      return target.path;
    } finally {
      _activeDownloads--;
    }
  }

  /// Downloads from [offset] (using `Range: bytes=<offset>-` when `offset > 0`), appending to [partial].
  /// Returns total bytes now saved in [partial].
  Future<int> _downloadSegment({
    required UpdateAsset asset,
    required File partial,
    required File partialMeta,
    required int offset,
    required void Function(double) progress,
  }) async {
    final request = http.Request('GET', asset.url)..headers['User-Agent'] = 'Riflay/$appVersion';
    if (offset > 0) {
      request.headers['Range'] = 'bytes=$offset-';
    }
    final response = await _client.send(request).timeout(const Duration(seconds: 20));

    var startOffset = offset;
    if (offset > 0 && response.statusCode == 206) {
      final rangeHeader = response.headers['content-range'];
      final expectedRemaining = asset.bytes - offset;
      final validRange = rangeHeader == null
          ? (response.contentLength == null || response.contentLength == expectedRemaining)
          : _matchesContentRange(rangeHeader, offset, asset.bytes);
      if (!validRange) {
        await response.stream.listen((_) {}).cancel();
        await _deleteQuietly(partial);
        await _deleteQuietly(partialMeta);
        throw const FormatException('Unexpected update range');
      }
    } else if (response.statusCode == 200) {
      if (response.contentLength != null && response.contentLength != asset.bytes) {
        await response.stream.listen((_) {}).cancel();
        throw const FormatException('Unexpected update size');
      }
      // Server ignored Range and sent full content: restart cleanly from byte 0.
      startOffset = 0;
    } else if (offset > 0 && response.statusCode == 416) {
      await response.stream.listen((_) {}).cancel();
      await _deleteQuietly(partial);
      await _deleteQuietly(partialMeta);
      return 0;
    } else {
      await response.stream.listen((_) {}).cancel();
      throw const FormatException('Unexpected update size');
    }

    await partialMeta.writeAsString(asset.sha256Digest);
    final sink = partial.openWrite(mode: startOffset > 0 ? FileMode.append : FileMode.write);
    var closed = false;
    var received = startOffset;
    try {
      await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (received > asset.bytes) {
          await sink.close();
          closed = true;
          await _deleteQuietly(partial);
          await _deleteQuietly(partialMeta);
          throw const FormatException('Update exceeds its advertised size');
        }
        sink.add(chunk);
        progress(received / asset.bytes);
      }
      await sink.flush();
      await sink.close();
      closed = true;
      return received;
    } finally {
      if (!closed) {
        try {
          await sink.flush();
        } catch (_) {}
        await sink.close();
      }
    }
  }

  static bool _matchesContentRange(String header, int offset, int total) {
    final m = RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$', caseSensitive: false).firstMatch(header.trim());
    if (m == null) return false;
    final start = int.tryParse(m.group(1)!);
    final end = int.tryParse(m.group(2)!);
    final size = m.group(3) == '*' ? total : int.tryParse(m.group(3)!);
    return start == offset && end == total - 1 && size == total;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // Ignore concurrent cleanup races.
    }
  }

  /// Opens the platform installer. Windows Setup waits for this process to exit before copying files. On Linux false
  /// means the password wasn't given: nothing changed, and Riflay stays open.
  Future<bool> install(String path) async {
    if (android) {
      if (_verifiedAndroidDigest case final digest?) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastInstalledDigestKey, digest);
      }
      return await _channel.invokeMethod<bool>('install', path) ?? false;
    }
    final setup = _verifiedSetup;
    final directory = _windowsDirectory;
    if (setup == null || path != setup.path) throw StateError('No verified update to install');
    if (linuxPackage) {
      if (!await _findLinuxPackage()) throw StateError('Riflay no longer runs from its package');
    } else if (directory == null || await _findWindowsInstall() != directory) {
      throw StateError('Could not verify the registered Windows installation');
    }
    final file = File(path);
    if (await file.length() != setup.asset.bytes ||
        (await sha256.bind(file.openRead()).first).toString() != setup.asset.sha256Digest) {
      throw const FormatException('Setup checksum mismatch');
    }
    if (linuxPackage) {
      LinuxPackage.remember();
      if (!await _installLinuxPackage(path)) return false;
      await _reopenLinux();
      await _quitWindows();
      return true;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastInstalledDigestKey, setup.asset.sha256Digest);
    await _launchWindowsSetup(path, directory!);
    await _quitWindows();
    return true;
  }

  void dispose() => _client.close();
}

class _TransientDownloadError implements Exception {
  const _TransientDownloadError(this.message);
  final String message;

  @override
  String toString() => message;
}
