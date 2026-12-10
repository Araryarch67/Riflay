import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_updates.dart';
import 'download_notifications.dart';
import 'language.dart';

/// What a tap on the update notification carries: it opens the app and its update popup.
const updateNotePayload = 'update';

/// A system notification for a newer release that the check every few hours finds while Riflay runs in the
/// background (tray, playback on a phone): once per release, at most one a day, never at night.
class UpdateNotifier {
  UpdateNotifier({this.show = _showSystem});

  /// Shows the notification for a release (the system's; a fake in tests).
  final Future<void> Function(AppRelease release) show;

  static const notifiedKey = 'updates.notified';
  static const notifiedAtKey = 'updates.notifiedAt';

  static final instance = UpdateNotifier();

  /// 22:00 to 08:00 local.
  static bool quietAt(DateTime now) => now.hour >= 22 || now.hour < 8;

  /// "2.2.2+227": a rebuilt release under the same number is a new one.
  static String keyOf(AppRelease r) => r.build == null ? r.version : '${r.version}+${r.build}';

  /// Whether [release] gets a notification at [now]: not told about yet, nothing told in the last day, not at night.
  static bool shouldNotify({required String release, String? lastRelease, int? lastAt, required DateTime now}) =>
      release != lastRelease &&
      (lastAt == null || now.difference(DateTime.fromMillisecondsSinceEpoch(lastAt)) >= const Duration(hours: 20)) &&
      !quietAt(now);

  /// The popup at start told about [release]: no notification for it later.
  static Future<void> markSeen(AppRelease release, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(notifiedKey, keyOf(release));
    await prefs.setInt(notifiedAtKey, (now ?? DateTime.now()).millisecondsSinceEpoch);
  }

  /// Notifies about [release] when [shouldNotify] lets it; true when it did.
  Future<bool> offer(AppRelease release, {DateTime? now}) async {
    now ??= DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final key = keyOf(release);
    if (!shouldNotify(
      release: key,
      lastRelease: prefs.getString(notifiedKey),
      lastAt: prefs.getInt(notifiedAtKey),
      now: now,
    )) {
      return false;
    }
    await show(release);
    await markSeen(release, now: now);
    return true;
  }

  static Future<void> _showSystem(AppRelease release) async {
    try {
      final plugin = await DownloadNotifications.sharedPlugin();
      await plugin?.show(
        id: 7300,
        title: tr.updateNoteTitle(release.version),
        body: tr.updateNoteBody,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'updates',
            tr.updateReminderTitle,
            channelDescription: tr.updateNoteChannel,
            icon: 'ic_stat_download',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentList: true),
          macOS: const DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentList: true),
          linux: const LinuxNotificationDetails(),
        ),
        payload: updateNotePayload,
      );
    } catch (e) {
      debugPrint('Update notification: $e');
    }
  }
}
