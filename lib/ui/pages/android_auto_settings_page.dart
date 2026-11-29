import 'package:flutter/material.dart';

import '../../platform/host.dart';
import '../../services/language.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import 'car_mode_page.dart';
import 'sound_settings.dart' show SettingsCard, SettingsIcon, settingsMuted;

/// Settings › Android Auto & Car mode: configure driving mode and inspect Android Auto browse integration.
class AndroidAutoSettingsPage extends StatelessWidget {
  const AndroidAutoSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return PageScaffold(
      title: tr.androidAutoTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr.androidAutoIntro, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 20),
                SettingsCard(
                  children: [
                    ListTile(
                      leading: const SettingsIcon(Icons.directions_car_rounded),
                      title: Text(tr.carModeTitle, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      subtitle: Text(tr.carModeGestureHint, style: muted),
                      trailing: FilledButton.tonal(onPressed: () => openCarMode(context), child: Text(tr.openItem)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    'Android Auto',
                    style: text.labelLarge?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
                  ),
                ),
                SettingsCard(
                  children: [
                    ListTile(
                      leading: const SettingsIcon(Icons.check_circle_outline_rounded),
                      title: Text(tr.androidAutoStatusTitle),
                      subtitle: Text(
                        Host.isAndroid ? tr.androidAutoStatusReady : tr.androidAutoStatusAndroidOnly,
                        style: muted,
                      ),
                    ),
                    ListTile(
                      leading: const SettingsIcon(Icons.folder_copy_outlined),
                      title: Text(tr.androidAutoBrowseTitle),
                      subtitle: Text(tr.androidAutoBrowseSubtitle, style: muted),
                    ),
                    ListTile(
                      leading: const SettingsIcon(Icons.mic_none_rounded),
                      title: Text(tr.androidAutoVoiceTitle),
                      subtitle: Text(tr.androidAutoVoiceSubtitle, style: muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
