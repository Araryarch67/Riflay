import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app_version.dart';
import '../../platform/host.dart';
import '../../services/language.dart' show tr;
import 'app_icon.dart';

/// "New in Riflay 2.2.4": once per version, after an update, the few things worth knowing are there, since Settings
/// alone keeps them out of sight. Someone new to Riflay gets the welcome instead ([showFor] says who).
abstract final class WhatsNew {
  static const _seenKey = 'whatsnew.seen';

  /// The onboarding's mark: set, this is someone who used Riflay before this start.
  static const _onboardedKey = 'onboarding.completed.v1';

  /// Whether [prefs] belong to someone updated to this version who hasn't seen what's new in it. Marks it seen.
  @visibleForTesting
  static bool showFor(SharedPreferences prefs) {
    final seen = prefs.getString(_seenKey);
    if (seen == appVersion) return false;
    prefs.setString(_seenKey, appVersion);
    return prefs.getBool(_onboardedKey) == true;
  }

  /// Called before the onboarding, so a first start (no onboarding done yet) is told apart from an update.
  static Future<void> offerOnce(BuildContext context) async {
    if (Host.environment.containsKey('FLUTTER_TEST')) return;
    try {
      if (!showFor(await SharedPreferences.getInstance())) return;
    } catch (_) {
      return;
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => const _WhatsNewSheet(),
    );
  }
}

class _WhatsNewSheet extends StatelessWidget {
  const _WhatsNewSheet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget item(IconData icon, String line) => ListTile(
      leading: CircleAvatar(
        backgroundColor: cs.secondaryContainer,
        foregroundColor: cs.onSecondaryContainer,
        child: AppIcon(icon, size: 20),
      ),
      title: Text(line),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(tr.whatsNewIn(appVersion), style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
            item(Icons.signal_cellular_alt_rounded, tr.whatsNewCache),
            item(Icons.account_circle_outlined, tr.whatsNewChannels),
            item(Icons.sticky_note_2_outlined, tr.whatsNewNotes),
            item(Icons.touch_app_rounded, tr.whatsNewSyncLyrics),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr.done)),
          ],
        ),
      ),
    );
  }
}
