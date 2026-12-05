import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/smart_merge_stats.dart';
import '../../services/sources/music_sources.dart';
import '../../platform/features.dart';
import '../../services/spotiflac.dart';
import '../shell_scope.dart';
import 'internet_radio_page.dart';
import 'jellyfin_page.dart';
import 'spotiflac_page.dart';
import 'subsonic_page.dart';
import '../widgets/brand_logo.dart';
import '../widgets/monochrome_mark.dart';
import '../widgets/network_proxy_settings.dart';
import 'sound_settings.dart' show SettingsCard, settingsMuted;
import '../widgets/app_icon.dart';

/// Settings › Accounts & services › Music sources: SoundCloud, Monochrome and the SpotiFLAC extensions
/// ([MusicSources]).
class MusicSourcesSettings extends StatefulWidget {
  const MusicSourcesSettings({super.key});

  @override
  State<MusicSourcesSettings> createState() => _MusicSourcesSettingsState();
}

class _MusicSourcesSettingsState extends State<MusicSourcesSettings> {
  final _sources = MusicSources.instance;

  @override
  void initState() {
    super.initState();
    _sources.load().ignore();
    SmartMergeStats.instance.load().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: _sources,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(tr.sourcesAbout, style: muted),
          ),
          if (Features.networkProxy) ...[const NetworkProxySettings(), const SizedBox(height: 16)],
          SettingsCard(
            children: [
              if (Features.soundcloud)
                SwitchListTile(
                  secondary: const BrandLogo(Brand.soundcloud),
                  title: Text(tr.sourceInSearch(tr.sourceSoundcloud)),
                  subtitle: Text(tr.sourceSearchToggleSubtitle, style: muted),
                  value: _sources.soundcloud,
                  onChanged: _sources.setSoundcloud,
                ),
              SwitchListTile(
                secondary: const AppIcon(Icons.music_note_rounded),
                title: Text(tr.sourceInSearch('JioSaavn')),
                subtitle: Text(tr.jioSaavnHint, style: muted),
                value: _sources.jiosaavn,
                onChanged: _sources.setJiosaavn,
              ),
              SwitchListTile(
                secondary: const MonochromeMark(size: 24),
                title: Text(tr.sourceInSearch(tr.sourceMonochrome)),
                subtitle: Text(tr.monochromePreviewSubtitle, style: muted),
                value: _sources.monochrome,
                onChanged: _sources.setMonochrome,
              ),
              if (Features.smartMerge)
                SwitchListTile(
                  secondary: const AppIcon(Icons.merge_rounded),
                  title: Text(tr.smartMerge),
                  subtitle: Text(tr.smartMergeSubtitle, style: muted),
                  value: _sources.smartMerge,
                  onChanged: _sources.setSmartMerge,
                ),
              if (Features.smartMerge && _sources.smartMerge) ...[
                // Today's merges: how many played in lossless, from YouTube, held back by a limit, from disk.
                ListenableBuilder(
                  listenable: SmartMergeStats.instance,
                  builder: (context, _) {
                    final s = SmartMergeStats.instance;
                    return ListTile(
                      leading: const AppIcon(Icons.insights_outlined),
                      title: Text(tr.smartMergeToday),
                      subtitle: Text(
                        tr.smartMergeTodayStats('${s.lossless}', '${s.youtube}', '${s.limited}', '${s.kept}'),
                        style: muted,
                      ),
                    );
                  },
                ),
              ],
              if (Spotiflac.supported)
                ListTile(
                  leading: const AppIcon(Icons.extension_outlined),
                  title: Text(tr.spotiflacExtensions),
                  subtitle: Text(tr.spotiflacDownloadOnly, style: muted),
                  trailing: const AppIcon(Icons.chevron_right),
                  onTap: () => ShellScope.of(context).open(const SpotiflacPage()),
                ),
              ListTile(
                leading: const BrandLogo(Brand.navidrome),
                title: Text(tr.subsonicTitle),
                subtitle: Text(tr.subsonicSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right),
                onTap: () => ShellScope.of(context).open(const SubsonicPage()),
              ),
              ListTile(
                leading: const BrandLogo(Brand.jellyfin),
                title: Text(tr.jellyfinTitle),
                subtitle: Text(tr.jellyfinSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right),
                onTap: () => ShellScope.of(context).open(const JellyfinPage()),
              ),
              ListTile(
                leading: const AppIcon(Icons.radio_rounded),
                title: Text(tr.internetRadioTitle),
                subtitle: Text(tr.internetRadioSubtitle, style: muted),
                trailing: const AppIcon(Icons.chevron_right),
                onTap: () => ShellScope.of(context).open(const InternetRadioPage()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
