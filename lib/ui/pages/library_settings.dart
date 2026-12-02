import 'package:flutter/material.dart';

import '../../services/folder_watch.dart';
import '../../platform/features.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../widgets/menus.dart';
import '../navigation.dart';
import '../shell_scope.dart';
import 'batch_lyrics_page.dart';
import 'duplicates_page.dart';
import 'library_tools_page.dart';
import 'replaygain_scanner_page.dart';
import 'smart_playlist_builder_page.dart';
import 'sound_settings.dart';
import 'spotify_page.dart';
import 'youtube_music_page.dart';
import '../../services/language.dart';
import '../widgets/how_to_steps.dart';

/// Settings › Library & downloads › Library: keeping the music folders up to date, and finding songs you have twice.
class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key});

  @override
  Widget build(BuildContext context) {
    final watch = FolderWatch.instance;
    final shell = ShellScope.of(context);
    final account = PlayerScope.read(context).ytMusic;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: Listenable.merge([watch, LayoutPrefs.instance, account]),
      builder: (context, _) {
        final folders = watch.folders;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SettingsSection(
              title: tr.addMusic,
              child: SettingsCard(
                children: [
                  if (Features.playlistImport) ...[
                    ListTile(
                      leading: const Icon(Icons.file_upload_outlined),
                      title: Text(tr.importPlaylist),
                      onTap: () => importPlaylist(context),
                    ),
                    if (Features.playlistFileImport)
                      ListTile(
                        leading: const Icon(Icons.file_open_outlined),
                        title: Text(tr.importPlaylistFile),
                        onTap: () => importPlaylist(context, fromFile: true),
                      ),
                    ListTile(
                      leading: const Icon(Icons.library_music_outlined),
                      title: Text(tr.spotifyLibrary),
                      onTap: () => shell.open(const SpotifyPage(), location: Locations.spotify),
                    ),
                  ],
                  if (account.canEdit)
                    ListTile(
                      leading: const Icon(Icons.group_add_outlined),
                      title: Text(tr.joinSharedPlaylist),
                      onTap: () => joinSharedPlaylist(context),
                    ),
                  ListTile(
                    leading: const Icon(Icons.audio_file_outlined),
                    title: Text(tr.addSongs),
                    onTap: shell.addFiles,
                  ),
                  ListTile(
                    leading: const Icon(Icons.add_link_rounded),
                    title: Text(tr.importFromYouTube),
                    onTap: shell.importFromYoutube,
                  ),
                ],
              ),
            ),
            SettingsSection(
              title: 'Library View & Collections',
              icon: Icons.view_list_rounded,
              child: SettingsCard(
                children: [
                  SettingTile(
                    icon: Icons.filter_list,
                    title: Text(tr.defaultLibraryFilter),
                    control: OptionPicker<String>(
                      value: LayoutPrefs.instance.libraryChip,
                      onChanged: LayoutPrefs.instance.setLibraryChip,
                      options: [
                        ('', tr.all),
                        ('playlists', tr.playlists),
                        ('downloaded', tr.downloaded),
                        ('albums', tr.albums),
                        ('artists', tr.artists),
                        ('local', tr.local),
                      ],
                    ),
                  ),
                  for (final (id, label) in [
                    ('liked', tr.likedMusic),
                    ('downloaded', tr.downloaded),
                    ('top', tr.mostPlayed),
                  ])
                    SwitchListTile(
                      title: Text(label),
                      value: !LayoutPrefs.instance.hiddenCollections.contains(id),
                      onChanged: (on) => LayoutPrefs.instance.showCollection(id, on),
                    ),
                ],
              ),
            ),
            SettingsSection(
              title: tr.musicFolders,
              child: SettingsCard(
                children: [
                  if (shell.addFolder != null) HowToSteps(steps: [tr.howFolder1, tr.howFolder2, tr.howFolder3]),
                  if (shell.addFolder != null)
                    ListTile(
                      leading: const Icon(Icons.create_new_folder_outlined),
                      title: Text(tr.addFolder),
                      onTap: shell.addFolder,
                    ),
                  SwitchListTile(
                    secondary: const Icon(Icons.sync_rounded),
                    title: Text(tr.keepLibraryUpToDate),
                    subtitle: Text(FolderWatch.isPhone ? tr.keepLibraryOpen : tr.keepLibraryWatch, style: muted),
                    value: watch.keepUpToDate,
                    onChanged: watch.setKeepUpToDate,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.radar_rounded),
                    title: const Text('Auto scan only chosen folders'),
                    subtitle: Text(
                      'Restrict Auto scan to the folders listed below instead of scanning the whole device',
                      style: muted,
                    ),
                    value: watch.autoScanOnlyWatched,
                    onChanged: watch.setAutoScanOnlyWatched,
                  ),
                  ListTile(
                    leading: const Icon(Icons.refresh_rounded),
                    title: Text(tr.checkNow),
                    subtitle: Text(
                      folders.isEmpty
                          ? tr.addFolderFirst
                          : watch.checking
                          ? tr.checkingDots
                          : tr.lookAtFoldersAgain(folders.length),
                      style: muted,
                    ),
                    enabled: folders.isNotEmpty && !watch.checking,
                    onTap: watch.checkNow,
                  ),
                  for (final dir in folders)
                    ListTile(
                      leading: const Icon(Icons.folder_rounded),
                      title: Text(dir, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Hide folder & remove from library',
                            icon: const Icon(Icons.visibility_off_outlined),
                            onPressed: () => watch.hideFolder(dir),
                          ),
                          TextButton(onPressed: () => watch.forget(dir), child: Text(tr.stopWatching)),
                        ],
                      ),
                    ),
                  if (watch.hiddenFolders.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        'Hidden folders (excluded from auto scan)',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final hidden in watch.hiddenFolders)
                      ListTile(
                        leading: const Icon(Icons.folder_off_outlined),
                        title: Text(hidden, maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: TextButton(
                          onPressed: () => watch.unhideFolder(hidden),
                          child: const Text('Restore'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            SettingsSection(
              title: tr.tidyUp,
              child: SettingsCard(
                children: [
                  ListTile(
                    leading: const Icon(Icons.library_music_outlined),
                    title: Text(tr.findDuplicates),
                    subtitle: Text(tr.findDuplicatesSubtitle, style: muted),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    // Its own location: the shell skips opening a page at the location already on screen.
                    onTap: () => shell.open(
                      const DuplicatesPage(),
                      location: Locations.settingsTopic('library/library/duplicates'),
                    ),
                  ),
                  if (Features.downloadedTools)
                    ListTile(
                      leading: const Icon(Icons.graphic_eq_rounded),
                      title: Text(tr.replayGainScannerTitle),
                      subtitle: Text(tr.replayGainScannerSummary, style: muted),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => shell.open(
                        const ReplayGainScannerPage(),
                        location: Locations.settingsTopic('library/library/replaygain'),
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_rounded),
                    title: Text(tr.customSmartPlaylistsTitle),
                    subtitle: Text(tr.customSmartPlaylistsSubtitle, style: muted),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => shell.open(
                      const SmartPlaylistBuilderPage(),
                      location: Locations.settingsTopic('library/library/smart-playlists'),
                    ),
                  ),
                  if (Features.localLibrary) ...[
                    ListTile(
                      leading: const Icon(Icons.lyrics_outlined),
                      title: Text(tr.batchLyricsTitle),
                      subtitle: Text(tr.batchLyricsSubtitle, style: muted),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => shell.open(
                        const BatchLyricsPage(),
                        location: Locations.settingsTopic('library/library/batch-lyrics'),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.build_outlined),
                      title: Text(tr.libraryToolsTitle),
                      subtitle: Text(tr.exportPlaylistSubtitle, style: muted),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => shell.open(
                        const LibraryToolsPage(),
                        location: Locations.settingsTopic('library/library/tools'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SettingsSection(
              title: tr.optionalTools,
              child: SettingsCard(
                children: [
                  for (final feature in ExtraFeature.values)
                    if (feature != ExtraFeature.playlistDownloadStatus || Features.downloads)
                      SwitchListTile(
                        title: Text(feature.label),
                        value: feature.enabled,
                        onChanged: (value) => LayoutPrefs.instance.setExtraFeature(feature, value),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
