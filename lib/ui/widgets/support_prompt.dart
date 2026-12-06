import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_version.dart';
import '../../platform/host.dart';
import '../../services/desktop_visibility.dart';
import '../pages/about_settings.dart' show donateUrl;
import '../../services/language.dart';
import '../theme.dart';
import 'app_dialog.dart';
import 'app_icon.dart';

const _repoUrl = 'https://github.com/Araryarch67/Riflay';

/// Respectful, infrequent "Support development" dialog (donation + GitHub star).
///
/// Rules to avoid annoying users:
/// - Never shows during the first 5 days or first 6 launches.
/// - "Later" silences it for 30 days.
/// - Donating, starring on GitHub, or choosing "Don't show again" permanently retires it.
/// - Skips if another dialog/route is already open on top of the main shell.
abstract final class SupportPrompt {
  static const _firstSeenKey = 'support.firstSeenMs.v1';
  static const _launchesKey = 'support.launches.v1';
  static const _dismissedAtKey = 'support.dismissedAtMs.v1';

  /// Set once for good (a gift, a star, "Don't show again"); a backup restore never clears it (Backup._neverUndone).
  static const _doneKey = 'support.done.v1';

  static const _minLaunches = 6;
  static const _minAge = Duration(days: 5);
  static const _cooldown = Duration(days: 30);
  static const _idleWait = Duration(seconds: 20);

  static bool _checkedThisRun = false;

  /// Records this launch and, when all cooldown/usage rules are met, waits until
  /// the user is completely idle (no pointer/scroll activity for 20s, not playing
  /// music, foreground visible, and no other modal open) before invoking [show].
  static Future<void> checkAtStart(
    Future<void> Function() show, {
    required bool Function() isIdleAndAllowed,
    DateTime? now,
  }) async {
    if (_checkedThisRun || isNightly || Host.environment.containsKey('FLUTTER_TEST')) return;
    _checkedThisRun = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_doneKey) == true) return;

      final current = now ?? DateTime.now();
      final nowMs = current.millisecondsSinceEpoch;
      final firstSeenMs = prefs.getInt(_firstSeenKey) ?? nowMs;
      if (!prefs.containsKey(_firstSeenKey)) {
        await prefs.setInt(_firstSeenKey, firstSeenMs);
      }
      final launches = (prefs.getInt(_launchesKey) ?? 0) + 1;
      await prefs.setInt(_launchesKey, launches);

      if (launches < _minLaunches) return;
      if (current.difference(DateTime.fromMillisecondsSinceEpoch(firstSeenMs)) < _minAge) return;

      final dismissedMs = prefs.getInt(_dismissedAtKey);
      if (dismissedMs != null && current.difference(DateTime.fromMillisecondsSinceEpoch(dismissedMs)) < _cooldown) {
        return;
      }

      _waitForIdleThenShow(show, isIdleAndAllowed);
    } catch (e) {
      debugPrint('Support prompt check: $e');
    }
  }

  static void _waitForIdleThenShow(Future<void> Function() show, bool Function() isIdleAndAllowed) {
    Timer? idleTimer;
    var finished = false;

    void cleanup(void Function(PointerEvent) onPointer) {
      if (finished) return;
      finished = true;
      idleTimer?.cancel();
      GestureBinding.instance.pointerRouter.removeGlobalRoute(onPointer);
    }

    late final void Function(PointerEvent) onPointer;
    void arm() {
      idleTimer?.cancel();
      idleTimer = Timer(_idleWait, () async {
        if (finished) return;
        final foreground =
            WidgetsBinding.instance.lifecycleState == null ||
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        if (!foreground || !DesktopVisibility.instance.value || !isIdleAndAllowed()) {
          // Still busy (playing music, minimized, or on another route): wait for next idle window.
          arm();
          return;
        }
        cleanup(onPointer);
        await show();
      });
    }

    onPointer = (PointerEvent event) {
      if (event is PointerDownEvent || event is PointerMoveEvent || event is PointerScrollEvent) {
        arm();
      }
    };

    GestureBinding.instance.pointerRouter.addGlobalRoute(onPointer);
    arm();
  }

  /// Exposed for testing the gating logic directly without waiting 25s.
  @visibleForTesting
  static Future<bool> shouldShowNow({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_doneKey) == true) return false;
    final current = now ?? DateTime.now();
    final firstSeenMs = prefs.getInt(_firstSeenKey);
    final launches = prefs.getInt(_launchesKey) ?? 0;
    if (firstSeenMs == null || launches < _minLaunches) return false;
    if (current.difference(DateTime.fromMillisecondsSinceEpoch(firstSeenMs)) < _minAge) return false;
    final dismissedMs = prefs.getInt(_dismissedAtKey);
    if (dismissedMs != null && current.difference(DateTime.fromMillisecondsSinceEpoch(dismissedMs)) < _cooldown) {
      return false;
    }
    return true;
  }

  static Future<void> _markLater() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_dismissedAtKey, DateTime.now().millisecondsSinceEpoch);
  }

  static Future<void> _markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_doneKey, true);
  }

  static Future<void> show(BuildContext context) async {
    // Never interrupt if another dialog or sub-route is already on top.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final result = await showDialog<_SupportAction>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const _SupportDialog(),
    );
    switch (result) {
      case _SupportAction.donate:
        await _markDone();
        await launchUrl(Uri.parse(donateUrl), mode: LaunchMode.externalApplication);
      case _SupportAction.github:
        await _markDone();
        await launchUrl(Uri.parse(_repoUrl), mode: LaunchMode.externalApplication);
      case _SupportAction.never:
        await _markDone();
      case _SupportAction.later:
      case null:
        await _markLater();
    }
  }
}

enum _SupportAction { donate, github, later, never }

class _SupportDialog extends StatelessWidget {
  const _SupportDialog();

  @override
  Widget build(BuildContext context) {
    void pick(_SupportAction a) => Navigator.of(context).pop(a);
    return AppDialog(
      icon: const AppIcon(Icons.favorite_rounded),
      title: tr.supportPromptTitle,
      width: DialogWidth.regular,
      content: Text(tr.supportPromptBody, textAlign: TextAlign.center, style: const TextStyle(height: 1.45)),
      // "Don't show again" sits apart on the left, away from the buttons people mean to press.
      destructive: TextButton(
        style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
        onPressed: () => pick(_SupportAction.never),
        child: Text(tr.supportPromptNever),
      ),
      actions: [
        TextButton(onPressed: () => pick(_SupportAction.later), child: Text(tr.notNow)),
        FilledButton.tonalIcon(
          onPressed: () => pick(_SupportAction.github),
          icon: const AppIcon(Icons.star_rounded, size: 18),
          label: Text(tr.supportPromptStar),
        ),
        FilledButton.icon(
          onPressed: () => pick(_SupportAction.donate),
          icon: const AppIcon(Icons.coffee_rounded, size: 18),
          label: Text(tr.supportPromptDonate),
        ),
      ],
    );
  }
}
