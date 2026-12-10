import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import 'app_cache.dart';
import 'download_notifications.dart';
import 'player_controller.dart';
import 'spotify_account.dart';
import 'spotify_session.dart';

/// Settings › Storage & cache › Clean up data: Riflay as just installed. Every setting, the library, playlists,
/// history, saved Blends, the streak, Wrap, update reminders, caches and the app's own files go, and scheduled
/// notifications are cancelled. Songs downloaded to the user's folder (`Documents/Riflay` or one they chose) are
/// never touched: they are not in the app's own folders.
///
/// With [run]'s `keepSignIns` the accounts stay: YouTube Music (desktop sign-in included), Spotify, Last.fm and
/// ListenBrainz, Jellyfin, Subsonic, WebDAV sync, Connect pairings, and the keys typed for lyrics and song search.
/// The phone's Discord link lives on the native side and stays too. The app must close afterwards, as after a
/// restore, so nothing still running writes the old state back.
abstract final class CleanUp {
  /// Preferences that hold a sign-in, a token or a key the user typed.
  @visibleForTesting
  static const signInPrefs = {
    'jellyfin.config.v1',
    'subsonic.config.v1',
    'autosync.config.v1',
    'hum.auddToken.v1',
    'lyrics.betterLyricsKey',
    'musixmatch.token',
    'connect_controllers',
    'connect_hosts',
  };

  /// Files and folders in the app's support folder that hold a sign-in.
  @visibleForTesting
  static const signInFiles = {
    'youtube_music_account.json',
    'spotify_account.json',
    'spotify_bridge', // librespot's kept credentials
    'scrobbling.json', // Last.fm and ListenBrainz sessions, and listens not sent yet
    'soloist.json', // the user's own Soloist key
  };

  /// Never deleted. The preferences file (Linux, Windows) is emptied through SharedPreferences instead, the old
  /// app's data would be brought over again without its marker, and the single-instance files are in use.
  static const _alwaysKept = {
    'shared_preferences.json',
    '.from-old-name',
    'open-links',
    'open-links.lock',
    'open-links-dev',
  };

  /// Whether the preference [key] stays.
  static bool keepsPref(String key, {required bool keepSignIns}) => keepSignIns && signInPrefs.contains(key);

  /// Whether the support folder's entry [name] stays.
  static bool keepsFile(String name, {required bool keepSignIns}) =>
      _alwaysKept.contains(name) || (keepSignIns && signInFiles.contains(name));

  /// Cleans up, signing out of everything first unless [keepSignIns]. Errors on single files are skipped.
  static Future<void> run(PlayerController c, {required bool keepSignIns}) async {
    if (kIsWeb) return;
    await _try(c.pause); // the queue and position are saved as it plays
    if (!keepSignIns) {
      // Their own sign-outs revoke what can be revoked and clear the WebView's cookies.
      await _try(c.ytMusic.signOut);
      await _try(SpotifyAccount.instance.signOut);
      await _try(() async => c.discord.mobile?.disconnect());
      await _try(SpotifyLogin.clearWebViewCookies);
    }
    await _try(() async => (await DownloadNotifications.sharedPlugin())?.cancelAll());
    await AppCache.clear();

    final mobile = Host.isAndroid || Host.isIOS;
    final support = await getApplicationSupportDirectory();
    await _empty(support, keepSignIns: keepSignIns, mobile: mobile);
    await _empty(await getApplicationCacheDirectory(), keepSignIns: false, mobile: mobile);
    // A computer's temporary folder is shared with other apps: AppCache.clear took Riflay's own from it.
    if (mobile) await _empty(await getTemporaryDirectory(), keepSignIns: false, mobile: mobile);

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    for (final key in prefs.getKeys().toList()) {
      if (!keepsPref(key, keepSignIns: keepSignIns)) await prefs.remove(key);
    }
  }

  static Future<void> _empty(Directory dir, {required bool keepSignIns, required bool mobile}) async {
    // A computer's folders could be shared ones in odd setups; a phone's are the app's alone.
    if (!dir.existsSync() || (!mobile && !dir.path.toLowerCase().contains('riflay'))) return;
    for (final e in dir.listSync(followLinks: false)) {
      if (keepsFile(p.basename(e.path), keepSignIns: keepSignIns)) continue;
      try {
        await e.delete(recursive: true);
      } on FileSystemException catch (err) {
        debugPrint('Clean up: ${e.path}: $err'); // in use (Windows): left behind
      }
    }
  }

  static Future<void> _try(Future<void> Function() step) async {
    try {
      await step();
    } catch (e) {
      debugPrint('Clean up: $e');
    }
  }
}
