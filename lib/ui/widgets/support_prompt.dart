import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_version.dart';
import '../../platform/host.dart';
import '../../services/desktop_visibility.dart';
import '../pages/about_settings.dart' show donateUrl;
import '../theme.dart';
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
      if (dismissedMs != null &&
          current.difference(DateTime.fromMillisecondsSinceEpoch(dismissedMs)) < _cooldown) {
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
        final foreground = WidgetsBinding.instance.lifecycleState == null ||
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
    if (dismissedMs != null &&
        current.difference(DateTime.fromMillisecondsSinceEpoch(dismissedMs)) < _cooldown) {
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
    final id = Localizations.maybeLocaleOf(context)?.languageCode == 'id';
    final result = await showDialog<_SupportAction>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _SupportDialog(indonesian: id),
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
  const _SupportDialog({required this.indonesian});

  final bool indonesian;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final title = indonesian ? 'Dukung pengembangan' : 'Support development';
    final body = indonesian
        ? 'Halo! Saya Ararya, pengembang Riflay. Jika Riflay telah menemani aktivitas mendengarkan musikmu sehari-hari, kamu bisa membantu agar proyek ini terus berkembang dengan cara berdonasi atau memberikan bintang (star) pada proyek ini di GitHub. Terima kasih telah mendukung proses pengembangan di balik aplikasi ini.'
        : "Hi! I'm Ararya, the developer of Riflay. If Riflay has been part of your daily listening, you can help keep the project growing by donating or starring the repository on GitHub. Thank you for supporting development!";
    final donateTitle = indonesian ? 'Donasi' : 'Donate';
    final donateSub = indonesian ? 'Dukung pengembangan yang berlangsung.' : 'Support ongoing development.';
    final githubTitle = 'GitHub';
    final githubSub = indonesian
        ? 'Beri bintang pada repositori dan ikuti rilisnya.'
        : 'Star the repository and follow new releases.';
    final donateCta = indonesian ? 'Donasi untuk mendukung pengembangan' : 'Donate to support development';
    final starCta = indonesian ? 'Bintangi di GitHub' : 'Star on GitHub';
    final laterLabel = indonesian ? 'Nanti' : 'Later';
    final neverLabel = indonesian ? 'Jangan tampilkan lagi' : "Don't show again";

    Widget card({
      required IconData icon,
      required String heading,
      required String subtitle,
      required VoidCallback onTap,
      required BorderRadius radius,
    }) {
      return Material(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                AppIcon(icon, size: 22, color: cs.onSurface),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        heading,
                        style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: cs.onSurface),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: tt.bodySmall?.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Dialog(
      backgroundColor: AppColors.elevated,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    child: AppIcon(Icons.star_outline_rounded, color: cs.onPrimaryContainer, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: tt.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                body,
                style: tt.bodyMedium?.copyWith(color: AppColors.textSecondary, height: 1.45),
              ),
              const SizedBox(height: 18),
              card(
                icon: Icons.coffee_rounded,
                heading: donateTitle,
                subtitle: donateSub,
                radius: const BorderRadius.vertical(top: Radius.circular(18), bottom: Radius.circular(4)),
                onTap: () => Navigator.of(context).pop(_SupportAction.donate),
              ),
              const SizedBox(height: 3),
              card(
                icon: Icons.code_rounded,
                heading: githubTitle,
                subtitle: githubSub,
                radius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(18)),
                onTap: () => Navigator.of(context).pop(_SupportAction.github),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.of(context).pop(_SupportAction.donate),
                icon: const AppIcon(Icons.coffee_rounded, size: 18),
                label: Text(donateCta, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_SupportAction.later),
                    child: Text(laterLabel),
                  ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.of(context).pop(_SupportAction.github),
                    icon: const AppIcon(Icons.star_rounded, size: 18),
                    label: Text(starCta),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Center(
                child: TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.textSecondary.withValues(alpha: 0.75),
                  ),
                  onPressed: () => Navigator.of(context).pop(_SupportAction.never),
                  child: Text(neverLabel, style: tt.labelSmall),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
