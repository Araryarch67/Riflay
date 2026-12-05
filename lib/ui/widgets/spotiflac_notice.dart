import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import 'app_icon.dart';

/// Explains why extension search results need to be downloaded before playback.
class SpotiflacNotice extends StatelessWidget {
  const SpotiflacNotice({super.key}) : risk = false;

  /// Warns that extensions are third-party code run at the user's own risk.
  const SpotiflacNotice.risk({super.key}) : risk = true;

  final bool risk;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onColor = risk ? scheme.onTertiaryContainer : scheme.onSecondaryContainer;
    return Material(
      color: risk ? scheme.tertiaryContainer : scheme.secondaryContainer,
      borderRadius: LayoutPrefs.corner(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(risk ? Icons.warning_amber_rounded : Icons.info_outline_rounded, color: onColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                risk ? tr.spotiflacThirdPartyRisk : tr.spotiflacDownloadOnly,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: onColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
