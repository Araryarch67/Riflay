import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';

/// How cross-device auto-sync stores `riflay-sync.json`.
enum SyncBackend { off, folder, webdav }

/// Saved cross-device auto-sync configuration (kept device-local and excluded from backups).
@immutable
class AutoSyncConfig {
  const AutoSyncConfig({
    this.backend = SyncBackend.off,
    this.folderPath = '',
    this.webdavUrl = '',
    this.webdavUser = '',
    this.webdavPass = '',
    this.autoOnLaunch = false,
    this.lastSyncAt,
  });

  final SyncBackend backend;
  final String folderPath;
  final String webdavUrl;
  final String webdavUser;
  final String webdavPass;
  final bool autoOnLaunch;
  final DateTime? lastSyncAt;

  bool get configured => switch (backend) {
    SyncBackend.off => false,
    SyncBackend.folder => folderPath.trim().isNotEmpty,
    SyncBackend.webdav => webdavUrl.trim().isNotEmpty,
  };

  AutoSyncConfig copyWith({
    SyncBackend? backend,
    String? folderPath,
    String? webdavUrl,
    String? webdavUser,
    String? webdavPass,
    bool? autoOnLaunch,
    DateTime? lastSyncAt,
  }) => AutoSyncConfig(
    backend: backend ?? this.backend,
    folderPath: folderPath ?? this.folderPath,
    webdavUrl: webdavUrl ?? this.webdavUrl,
    webdavUser: webdavUser ?? this.webdavUser,
    webdavPass: webdavPass ?? this.webdavPass,
    autoOnLaunch: autoOnLaunch ?? this.autoOnLaunch,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
  );

  Map<String, dynamic> toJson() => {
    'backend': backend.name,
    'folder': folderPath,
    'url': webdavUrl,
    'user': webdavUser,
    'pass': webdavPass,
    'auto': autoOnLaunch,
    if (lastSyncAt != null) 'last': lastSyncAt!.toUtc().toIso8601String(),
  };

  static AutoSyncConfig fromJson(Object? raw) {
    if (raw is! Map) return const AutoSyncConfig();
    final bName = raw['backend'] as String?;
    final backend = SyncBackend.values.where((v) => v.name == bName).firstOrNull ?? SyncBackend.off;
    final last = raw['last'] is String ? DateTime.tryParse(raw['last'] as String) : null;
    return AutoSyncConfig(
      backend: backend,
      folderPath: (raw['folder'] as String?) ?? '',
      webdavUrl: (raw['url'] as String?) ?? '',
      webdavUser: (raw['user'] as String?) ?? '',
      webdavPass: (raw['pass'] as String?) ?? '',
      autoOnLaunch: raw['auto'] == true,
      lastSyncAt: last,
    );
  }
}

/// Outcome of a sync operation.
enum SyncOutcome { pushed, pulled, upToDate }

/// Privacy-first cross-device sync for playlists, listening stats, EQ presets, shortcuts and settings via a
/// Syncthing-friendly local folder or a WebDAV server (Nextcloud / OwnCloud / NAS).
class AutoSync extends ChangeNotifier {
  AutoSync._();

  static final instance = AutoSync._();

  static const _prefsKey = 'autosync.config.v1';
  static const syncFileName = 'riflay-sync.json';

  AutoSyncConfig _config = const AutoSyncConfig();
  bool _busy = false;
  String? _lastError;
  Future<void>? _loading;

  AutoSyncConfig get config => _config;
  bool get busy => _busy;
  String? get lastError => _lastError;

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        _config = AutoSyncConfig.fromJson(jsonDecode(raw));
      } catch (e) {
        debugPrint('AutoSync: failed to parse config: $e');
      }
    }
    notifyListeners();
  }

  Future<void> saveConfig(AutoSyncConfig next) async {
    _config = next;
    _lastError = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
  }

  /// Resolves the target WebDAV file URI (`<base>/riflay-sync.json` unless the URL already ends with `.json`).
  static Uri webdavFileUri(String baseUrl) {
    var s = baseUrl.trim();
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    if (s.toLowerCase().endsWith('.json')) return Uri.parse(s);
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return Uri.parse('$s/$syncFileName');
  }

  static Map<String, String> webdavHeaders(AutoSyncConfig cfg) => {
    'Content-Type': 'application/json; charset=utf-8',
    if (cfg.webdavUser.isNotEmpty)
      'Authorization': 'Basic ${base64Encode(utf8.encode('${cfg.webdavUser}:${cfg.webdavPass}'))}',
  };

  /// Pushes the local device's backup snapshot to the configured folder or WebDAV server.
  Future<void> push({http.Client? client}) async {
    if (!_config.configured) throw StateError('Sync is not configured');
    _setBusy(true);
    try {
      final data = await Backup.create();
      switch (_config.backend) {
        case SyncBackend.folder:
          await _writeFolder(_config.folderPath, data);
        case SyncBackend.webdav:
          await _putWebdav(_config, data, client: client);
        case SyncBackend.off:
          throw StateError('Sync is off');
      }
      await _markSynced();
    } catch (e) {
      _lastError = '$e';
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  /// Pulls and restores the remote snapshot from the configured folder or WebDAV server.
  /// Returns true if a remote file existed and was restored.
  Future<bool> pull({http.Client? client}) async {
    if (!_config.configured) throw StateError('Sync is not configured');
    _setBusy(true);
    try {
      final text = await _readRemote(_config, client: client);
      if (text == null) return false;
      final summary = Backup.read(text);
      await Backup.restore(summary);
      await _markSynced();
      return true;
    } catch (e) {
      _lastError = '$e';
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  /// Smart sync: pulls if the remote snapshot is newer than [AutoSyncConfig.lastSyncAt], otherwise pushes local state.
  Future<SyncOutcome> syncNow({http.Client? client}) async {
    if (!_config.configured) throw StateError('Sync is not configured');
    _setBusy(true);
    try {
      final remoteText = await _readRemote(_config, client: client);
      if (remoteText != null) {
        final summary = Backup.read(remoteText);
        final remoteTime = summary.created;
        final localTime = _config.lastSyncAt;
        if (remoteTime != null && (localTime == null || remoteTime.isAfter(localTime))) {
          await Backup.restore(summary);
          await _markSynced();
          return SyncOutcome.pulled;
        }
      }
      final data = await Backup.create();
      switch (_config.backend) {
        case SyncBackend.folder:
          await _writeFolder(_config.folderPath, data);
        case SyncBackend.webdav:
          await _putWebdav(_config, data, client: client);
        case SyncBackend.off:
          throw StateError('Sync is off');
      }
      await _markSynced();
      return SyncOutcome.pushed;
    } catch (e) {
      _lastError = '$e';
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _writeFolder(String folderPath, String content) async {
    final dir = Directory(folderPath);
    if (!dir.existsSync()) await dir.create(recursive: true);
    final target = File(p.join(dir.path, syncFileName));
    final tmp = File(p.join(dir.path, '.$syncFileName.tmp'));
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(target.path);
  }

  Future<String?> _readRemote(AutoSyncConfig cfg, {http.Client? client}) async {
    switch (cfg.backend) {
      case SyncBackend.folder:
        final file = File(p.join(cfg.folderPath, syncFileName));
        if (!file.existsSync()) return null;
        return file.readAsString();
      case SyncBackend.webdav:
        final uri = webdavFileUri(cfg.webdavUrl);
        final httpClient = client ?? http.Client();
        try {
          final res = await httpClient.get(uri, headers: webdavHeaders(cfg)).timeout(const Duration(seconds: 15));
          if (res.statusCode == 404) return null;
          if (res.statusCode < 200 || res.statusCode >= 300) {
            throw Exception('WebDAV GET failed (HTTP ${res.statusCode})');
          }
          return utf8.decode(res.bodyBytes, allowMalformed: true);
        } finally {
          if (client == null) httpClient.close();
        }
      case SyncBackend.off:
        return null;
    }
  }

  Future<void> _putWebdav(AutoSyncConfig cfg, String content, {http.Client? client}) async {
    final uri = webdavFileUri(cfg.webdavUrl);
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .put(uri, headers: webdavHeaders(cfg), body: utf8.encode(content))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('WebDAV PUT failed (HTTP ${res.statusCode})');
      }
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<void> _markSynced() async {
    _lastError = null;
    await saveConfig(_config.copyWith(lastSyncAt: DateTime.now().toUtc()));
  }

  void _setBusy(bool v) {
    _busy = v;
    if (v) _lastError = null;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _config = const AutoSyncConfig();
    _busy = false;
    _lastError = null;
  }
}
