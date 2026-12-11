import 'dart:async';

import 'package:flutter/material.dart';

import '../../platform/features.dart';
import '../../platform/host.dart';
import '../widgets/discord_preview.dart';
import '../widgets/power_settings.dart';
import '../../services/beta_features.dart';
import '../../services/language.dart';
import '../../services/discord_mobile.dart';
import '../../services/discord_presence.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../../services/spotify_account.dart';
import '../../services/play_history.dart';
import '../../services/wrap.dart';
import 'wrap_page.dart';
import '../../services/system_tray.dart';
import '../navigation.dart';
import '../shell_scope.dart';
import '../shortcuts.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../../services/audio_engine.dart';
import '../../app_version.dart';
import '../../services/launch_at_startup.dart';
import '../../services/layout_prefs.dart';
import 'appearance_settings.dart';
import 'settings_index.dart';
import 'backup_settings.dart';
import 'storage_settings.dart';
import 'search/search_input.dart';
import 'about_settings.dart';
import 'android_auto_settings_page.dart';
import 'connect_page.dart';
import 'listen_together_page.dart';
import 'layout_settings.dart';
import 'library_settings.dart';
import 'download_settings.dart';
import 'music_sources_settings.dart';
import 'privacy_settings.dart';
import 'scrobble_settings.dart';
import '../../services/appearance.dart';
import '../../services/player_presets.dart';
import 'equalizer_page.dart';
import 'sound_settings.dart';
import '../widgets/visual_setting_card.dart';
import 'spotify_page.dart';
import 'youtube_music_page.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';

/// The few groups on the first Settings page; each opens a page that lists its [SettingsTopic]s.
enum SettingsGroup {
  sound('sound', 'Sound', Icons.graphic_eq_rounded, 'Playback, sound effects (DSP), output and quality'),
  look('look', 'Look & feel', Icons.palette_outlined, 'Themes, colours, text size, what the screens show'),
  library(
    'library',
    'Library & downloads',
    Icons.library_music_outlined,
    'Music folders, downloads, listening history, backups',
  ),
  accounts(
    'accounts',
    'Accounts & services',
    Icons.manage_accounts_outlined,
    'YouTube Music, Spotify, Last.fm, Discord, lyrics, music sources',
  );

  const SettingsGroup(this.id, this._english, this.icon, this._englishSummary);
  final String id;
  // The English words, as a reading aid here; [label] and [summary] are in the language shown.
  // ignore: unused_field
  final String _english;
  final IconData icon;
  // ignore: unused_field
  final String _englishSummary;

  String get label => switch (this) {
    sound => tr.groupSound,
    look => tr.groupLook,
    library => tr.groupLibrary,
    accounts => tr.groupAccounts,
  };

  String get _summary => switch (this) {
    sound => tr.groupSoundSummary,
    look => tr.groupLookSummary,
    library => tr.groupLibrarySummary,
    accounts => tr.groupAccountsSummary,
  };

  /// One plain line; where this build leaves sections out (the web build), the names of those it shows.
  String get summary => sections.length == SettingsTopic.values.where((s) => s.group == this).length
      ? _summary
      : sections.map((s) => s.label).join(', ');

  String get location => Locations.settingsTopic(id);

  /// The sections shown on this group's page, in order, for what this device allows.
  List<SettingsTopic> get sections => [
    for (final s in SettingsTopic.values)
      if (s.group == this && s.available) s,
  ];
}

/// One page of settings, opened from the list on a [SettingsGroup] page.
enum SettingsTopic {
  playback(
    SettingsGroup.sound,
    'playback',
    'Playback',
    Icons.play_circle_outline_rounded,
    'Autoplay and gapless playback',
  ),
  dsp(
    SettingsGroup.sound,
    'dsp',
    'Sound effects (DSP)',
    Icons.equalizer_rounded,
    'Equalizer, volume leveling, crossfade, spatial audio and room correction',
  ),
  advanced(
    SettingsGroup.sound,
    'hifi',
    'Output & quality',
    Icons.tune_rounded,
    'Output device, bit-perfect mode, sample rate',
  ),
  appearance(
    SettingsGroup.look,
    'appearance',
    'Theme & colours',
    Icons.palette_outlined,
    'Theme, mode, accent colour, cover colours, frosted glass',
  ),
  text(SettingsGroup.look, 'text', 'Language & text', Icons.translate_rounded, 'Language, text size, font'),
  nowPlaying(
    SettingsGroup.look,
    'now-playing',
    'Now Playing',
    Icons.play_circle_outline_rounded,
    'Cover, controls, progress bar, Liquid Glass, visualizer',
  ),
  lyrics(SettingsGroup.look, 'lyrics', 'Lyrics', Icons.lyrics_outlined, 'How lyrics look, and where they come from'),
  layout(
    SettingsGroup.look,
    'layout',
    'Pages & navigation',
    Icons.dashboard_customize_outlined,
    'Home, the bars, corners, spacing, cover size, motion',
  ),
  beta(SettingsGroup.look, 'beta', 'Beta features', Icons.science_outlined, 'Experimental features, off by default'),
  library(
    SettingsGroup.library,
    'library',
    'Library',
    Icons.folder_outlined,
    'Keep music folders up to date, find songs you have twice',
  ),
  downloads(
    SettingsGroup.library,
    'downloads',
    'Downloads',
    Icons.download_rounded,
    'Format, quality, where songs are saved',
  ),
  storage(SettingsGroup.library, 'storage', 'Storage & cache', Icons.storage, 'Offline cache sizes'),
  privacy(SettingsGroup.library, 'privacy', 'Privacy', Icons.privacy_tip_outlined, 'Search history on this device'),
  history(
    SettingsGroup.library,
    'history',
    'Listening history & Wrap',
    Icons.history_rounded,
    'The history behind your stats, kept on this device',
  ),
  backup(
    SettingsGroup.library,
    'backup',
    'Backup & restore',
    Icons.settings_backup_restore_rounded,
    'Your settings, playlists and history in one file',
  ),
  account(
    SettingsGroup.accounts,
    'youtube-music',
    'YouTube Music account',
    Icons.person_outline_rounded,
    'Sign in with Google',
  ),
  spotify(
    SettingsGroup.accounts,
    'spotify',
    'Spotify',
    Icons.library_music_outlined,
    'Bring your playlists, Liked Songs and albums over',
  ),
  scrobbling(
    SettingsGroup.accounts,
    'scrobbling',
    'Last.fm & ListenBrainz',
    Icons.query_stats_rounded,
    'Add the songs you play to your profile there',
  ),
  integrations(SettingsGroup.accounts, 'services', 'Discord', Icons.discord, 'Show what you play on Discord'),
  sources(
    SettingsGroup.accounts,
    'sources',
    'Music sources',
    Icons.library_music_outlined,
    'SoundCloud, Monochrome and SpotiFLAC extensions: more places to search and play from',
  );

  const SettingsTopic(this.group, this.id, this._english, this.icon, this._englishSummary);
  final SettingsGroup group;
  final String id;
  // The English name, as a reading aid here; [label] is in the language shown.
  // ignore: unused_field
  final String _english;

  String get label => switch (this) {
    playback => tr.topicPlayback,
    dsp => tr.topicDsp,
    advanced => tr.topicOutput,
    appearance => tr.topicAppearance,
    text => tr.topicText,
    nowPlaying => tr.topicNowPlaying,
    lyrics => tr.topicLyrics,
    layout => tr.topicLayout,
    beta => tr.betaFeatures,
    library => tr.topicLibrary,
    downloads => tr.topicDownloads,
    storage => tr.storageCache,
    privacy => tr.privacySearch,
    history => tr.topicHistory,
    backup => tr.topicBackup,
    account => tr.topicAccount,
    spotify => tr.topicSpotify,
    scrobbling => tr.topicScrobbling,
    integrations => tr.topicIntegrations,
    sources => tr.topicSources,
  };
  final IconData icon;
  // ignore: unused_field
  final String _englishSummary;

  /// One plain line. Without the sound engine (the web build) Playback has only Autoplay.
  String get summary => switch (this) {
    playback when !AudioEngine.supported => tr.topicPlaybackSummaryWeb,
    playback => tr.topicPlaybackSummary,
    dsp => tr.topicDspSummary,
    advanced => tr.topicOutputSummary,
    appearance => tr.topicAppearanceSummary,
    text => tr.topicTextSummary,
    nowPlaying => tr.topicNowPlayingSummary,
    lyrics => tr.topicLyricsSummary,
    layout => tr.topicLayoutSummary,
    beta => tr.betaFeaturesSummary,
    library => tr.topicLibrarySummary,
    downloads => tr.topicDownloadsSummary,
    storage => tr.storageCacheHint,
    privacy => tr.clearSearches,
    history => tr.topicHistorySummary,
    backup => tr.topicBackupSummary,
    account => tr.topicAccountSummary,
    spotify => tr.topicSpotifySummary,
    scrobbling => tr.topicScrobblingSummary,
    integrations => tr.topicIntegrationsSummary,
    sources => tr.topicSourcesSummary,
  };

  bool get available => switch (this) {
    beta => Features.audioVisualizer,
    advanced => AudioEngine.supported,
    dsp => AudioEngine.supported || AudioEngine.webEffects,
    library => Features.localLibrary,
    storage => !Host.isWeb,
    downloads => Features.downloads,
    history => Features.listeningHistory,
    account => Features.youtubeSignIn,
    spotify => Features.playlistImport,
    scrobbling => Features.scrobbling,
    backup => Features.backup,
    integrations => DiscordPresence.supported,
    _ => true,
  };

  /// This section's own page, such as `settings:sound/playback`.
  String get location => Locations.settingsTopic('${group.id}/$id');
}

/// Where each page of settings sits, to draw the "Settings › Sound › Playback" trail.
class _Crumb {
  const _Crumb(this.label, this.page, this.location);
  final String label;
  final Widget page;
  final String location;
}

_Crumb get _settingsCrumb => _Crumb(tr.navSettings, const SettingsPage(), Locations.settings);

/// A row that opens another page of settings: icon, title, one plain line, chevron.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.icon, required this.title, required this.summary, required this.onTap});

  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      // Material 3: the destination's icon on a tonal squircle.
      leading: SettingsIcon(icon),
      title: Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(summary, style: settingsMuted(context), maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      trailing: AppIcon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
      onTap: onTap,
    );
  }
}

/// The first page of settings: a search over every option, then a handful of groups, Listen together and About.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  static const searchKey = ValueKey('settings-search');

  /// The light over an option a search result opened.
  static const highlightKey = ValueKey('settings-highlight');

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: tr.navSettings,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_freshWrap() case final month?) ...[
          MascotSettingBanner(
            title: tr.wrapReadyTitle(month.name),
            subtitle: tr.wrapReadySubtitle,
            badge: 'Wrapped',
            onTap: () => openWrap(context, WrapPage(month: month)),
          ),
          const SizedBox(height: 16),
        ],
        _SearchField(controller: _query, onSubmitted: _openFirst),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: _query,
          builder: (context, _) =>
              _query.text.trim().isEmpty ? const _SettingsGroups() : _SearchResults(query: _query.text),
        ),
      ],
    ),
  );

  /// Last month, in the first week of a new one, when it has enough plays for a Wrap.
  static WrapMonth? _freshWrap([DateTime? now]) {
    now ??= DateTime.now();
    if (now.day > 7) return null;
    final last = WrapMonth.of(now).previous;
    return MonthlyWrap.playsIn(PlayHistory.instance, last) >= MonthlyWrap.minPlays ? last : null;
  }

  void _openFirst(String query) {
    final first = searchSettings(query).firstOrNull;
    if (first != null) openSettingsOption(ShellScope.of(context), first);
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onSubmitted});

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Material You pill search bar: 56 high, tonal fill, full stadium pill even on glass.
    final glass = AppColors.glass;
    const pill = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(500)), borderSide: BorderSide.none);
    return TextField(
      key: SettingsPage.searchKey,
      controller: controller,
      textInputAction: TextInputAction.search,
      onSubmitted: onSubmitted,
      style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurface),
      decoration: InputDecoration(
        hintText: tr.searchSettings,
        hintStyle: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 8, right: 4),
          child: AppIcon(Icons.search_rounded, color: scheme.onSurfaceVariant),
        ),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(tooltip: tr.clear, onPressed: controller.clear, icon: const AppIcon(Icons.close_rounded)),
        ),
        filled: true,
        fillColor: glass
            ? Color.lerp(scheme.surfaceContainerHigh, scheme.primaryContainer, 0.18)!.withValues(alpha: 0.44)
            : scheme.surfaceContainerHigh,
        hoverColor: scheme.onSurface.withValues(alpha: 0.08),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: pill,
        enabledBorder: pill,
        focusedBorder: pill,
      ),
    );
  }
}

/// The options matching [query], each opening its page at the option.
class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final found = searchSettings(query);
    if (found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Text(tr.searchSettingsNone('“${query.trim()}”'), style: settingsMuted(context)),
      );
    }
    final shell = ShellScope.of(context);
    return SettingsCard(
      children: [
        for (final o in found.take(40))
          _SettingsRow(
            icon:
                o.place.topic?.icon ??
                switch (o.place) {
                  SettingsPlace.power => Icons.battery_saver_outlined,
                  SettingsPlace.connect => Icons.devices_rounded,
                  SettingsPlace.androidAuto => Icons.directions_car_rounded,
                  SettingsPlace.musicAlarm => Icons.alarm_rounded,
                  _ => Icons.info_outline_rounded,
                },
            title: o.title(tr),
            summary: o.place.trail,
            onTap: () => openSettingsOption(shell, o),
          ),
      ],
    );
  }
}

/// Material 3 grouped settings home: organized into clear sections per domain.
class _SettingsGroups extends StatelessWidget {
  const _SettingsGroups();

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final c = PlayerScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c.audio,
        Appearance.instance,
        LayoutPrefs.instance,
        c.ytMusic,
        SpotifyAccount.instance,
        BetaFeatures.instance,
      ]),
      builder: (context, _) {
        final audio = c.audio;
        final soundStatus = audio.bitPerfect
            ? 'Bit-Perfect'
            : audio.eqEnabled
            ? '${eqPresetLabel(audio.eqPreset)} · ${audio.preamp.toStringAsFixed(1)} dB'
            : audio.crossfeedActive
            ? 'Crossfeed'
            : 'Hi-Fi Engine';
        final lookStatus = mobilePlayerPresetName() ?? Appearance.instance.theme.label;
        final libStatus = '${c.library.length} lagu · ${c.playlists.length} playlist';
        final accStatus = c.ytMusic.isSignedIn
            ? (c.ytMusic.accountName ?? 'YouTube Music')
            : SpotifyAccount.instance.isSignedIn
            ? (SpotifyAccount.instance.name ?? 'Spotify')
            : 'Sync & Akun';

        VisualSettingCard groupCard(SettingsGroup g, {bool compact = false}) {
          final (status, art, tone, active) = switch (g) {
            SettingsGroup.sound => (
              soundStatus,
              VisualCardArt.eqSliders,
              VisualCardTone.primary,
              audio.eqEnabled || audio.bitPerfect || audio.crossfeedActive,
            ),
            SettingsGroup.look => (lookStatus, VisualCardArt.palette, VisualCardTone.secondary, true),
            SettingsGroup.library => (
              libStatus,
              VisualCardArt.downloads,
              VisualCardTone.tertiary,
              c.library.isNotEmpty,
            ),
            SettingsGroup.accounts => (
              accStatus,
              VisualCardArt.cloudSync,
              VisualCardTone.primary,
              c.ytMusic.isSignedIn || SpotifyAccount.instance.isSignedIn,
            ),
          };
          return VisualSettingCard(
            title: g.label,
            subtitle: g.summary,
            status: status,
            art: art,
            tone: tone,
            active: active,
            compact: compact,
            onTap: () => shell.open(SettingsGroupPage(group: g), location: g.location),
          );
        }

        final availableGroups = SettingsGroup.values.where((g) => g.sections.isNotEmpty).toSet();
        final hasAudioLook =
            availableGroups.contains(SettingsGroup.sound) || availableGroups.contains(SettingsGroup.look);
        final hasLibAcc =
            availableGroups.contains(SettingsGroup.library) || availableGroups.contains(SettingsGroup.accounts);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SuggestedSettingsCard(
              heading: tr.suggestedSettings,
              items: [
                SuggestedSettingItem(
                  title: SettingsTopic.nowPlaying.label,
                  trail: '${tr.navSettings} › ${SettingsGroup.look.label}',
                  art: VisualCardArt.playerPhone,
                  tone: VisualCardTone.primary,
                  onTap: () => shell.open(
                    const SettingsTopicPage(section: SettingsTopic.nowPlaying),
                    location: SettingsTopic.nowPlaying.location,
                  ),
                ),
                SuggestedSettingItem(
                  title: SettingsTopic.appearance.label,
                  trail: '${tr.navSettings} › ${SettingsGroup.look.label}',
                  art: VisualCardArt.palette,
                  tone: VisualCardTone.secondary,
                  onTap: () => shell.open(
                    const SettingsTopicPage(section: SettingsTopic.appearance),
                    location: SettingsTopic.appearance.location,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MascotSettingBanner(
              title: SettingsTopic.sources.label,
              subtitle: 'JioSaavn, Monochrome, SoundCloud & SpotiFLAC',
              badge: tr.extensionsBadge,
              onTap: () => shell.open(
                const SettingsTopicPage(section: SettingsTopic.sources),
                location: SettingsTopic.sources.location,
              ),
            ),
            const SizedBox(height: 22),
            if (hasAudioLook)
              SettingsSection(
                title: 'Audio & Appearance',
                icon: Icons.auto_awesome_rounded,
                child: VisualSettingGroup(
                  children: [
                    if (availableGroups.contains(SettingsGroup.sound)) groupCard(SettingsGroup.sound),
                    if (availableGroups.contains(SettingsGroup.look)) groupCard(SettingsGroup.look),
                  ],
                ),
              ),
            if (hasLibAcc)
              SettingsSection(
                title: 'Library & Accounts',
                icon: Icons.library_music_rounded,
                child: VisualSettingGroup(
                  children: [
                    if (availableGroups.contains(SettingsGroup.library))
                      groupCard(SettingsGroup.library, compact: true),
                    if (availableGroups.contains(SettingsGroup.accounts))
                      groupCard(SettingsGroup.accounts, compact: true),
                  ],
                ),
              ),
            SettingsSection(
              title: tr.settingsGroupDevices,
              icon: Icons.devices_rounded,
              child: VisualSettingGroup(
                children: [
                  VisualSettingCard(
                    title: tr.listenTogether,
                    subtitle: tr.listenTogetherSummary,
                    status: '',
                    art: VisualCardArt.listenTogether,
                    tone: VisualCardTone.secondary,
                    compact: true,
                    onTap: () => shell.open(const ListenTogetherPage(), location: Locations.listen),
                  ),
                  VisualSettingCard(
                    title: tr.connectTitle,
                    subtitle: tr.connectSummary,
                    status: '',
                    art: VisualCardArt.connect,
                    tone: VisualCardTone.primary,
                    compact: true,
                    onTap: () => shell.open(const ConnectPage(), location: Locations.settingsTopic('connect')),
                  ),
                  VisualSettingCard(
                    title: tr.androidAutoTitle,
                    subtitle: tr.androidAutoSummary,
                    status: '',
                    art: VisualCardArt.androidAuto,
                    tone: VisualCardTone.tertiary,
                    compact: true,
                    onTap: () =>
                        shell.open(const AndroidAutoSettingsPage(), location: Locations.settingsTopic('android-auto')),
                  ),
                  VisualSettingCard(
                    title: tr.musicAlarmTitle,
                    subtitle: tr.musicAlarmSummary,
                    status: '',
                    art: VisualCardArt.playback,
                    icon: Icons.alarm_rounded,
                    tone: VisualCardTone.primary,
                    compact: true,
                    onTap: () => SettingsPlace.musicAlarm.open(shell),
                  ),
                  if (hasKeyboardShortcuts)
                    VisualSettingCard(
                      title: tr.keyboardShortcuts,
                      subtitle: tr.keyboardShortcutsSummary,
                      status: '',
                      art: VisualCardArt.playback,
                      icon: Icons.keyboard_rounded,
                      tone: VisualCardTone.secondary,
                      compact: true,
                      onTap: () => showShortcutsDialog(context),
                    ),
                ],
              ),
            ),
            SettingsSection(
              title: tr.settingsGroupSystem,
              icon: Icons.tune_rounded,
              child: VisualSettingGroup(
                children: [
                  if (!Host.isWeb)
                    VisualSettingCard(
                      title: tr.settingsPower,
                      subtitle: SystemTray.offered ? tr.settingsPowerSummaryTray : tr.settingsPowerSummary,
                      status: '',
                      art: VisualCardArt.power,
                      tone: VisualCardTone.tertiary,
                      compact: true,
                      onTap: () => shell.open(const SettingsPowerPage(), location: Locations.settingsTopic('power')),
                    ),
                  if (SettingsTopic.beta.available)
                    () {
                      final activeCount = BetaFeature.values.where(BetaFeatures.instance.isOn).length;
                      return VisualSettingCard(
                        title: SettingsTopic.beta.label,
                        subtitle: SettingsTopic.beta.summary,
                        status: activeCount > 0 ? '$activeCount active' : '',
                        art: VisualCardArt.power,
                        icon: Icons.science_rounded,
                        tone: VisualCardTone.secondary,
                        active: activeCount > 0,
                        compact: true,
                        onTap: () => shell.open(
                          const SettingsTopicPage(section: SettingsTopic.beta),
                          location: SettingsTopic.beta.location,
                        ),
                      );
                    }(),
                  VisualSettingCard(
                    title: tr.about,
                    subtitle: tr.aboutSummary,
                    status: 'v$appVersion',
                    art: VisualCardArt.about,
                    tone: VisualCardTone.primary,
                    compact: true,
                    onTap: () => shell.open(const SettingsAboutPage(), location: Locations.settingsTopic('about')),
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

/// Opens the page [option] is on, scrolled to it and lit up for a moment; a part hidden until its switch is on
/// shows that switch instead.
void openSettingsOption(ShellScope shell, SettingsOption option) {
  final open = _SettingsFrameState._live[option.place];
  if (open != null && open.mounted && (ModalRoute.isCurrentOf(open.context) ?? false)) {
    open._jumpTo(option);
    return;
  }
  _SettingsFrameState._pending = option;
  option.place.open(shell);
  // Taken by the page as it is built; never left for a page opened later some other way. The shell opens pages
  // after this frame (a post-frame callback), so the page is built in the next one: cleared after that.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => WidgetsBinding.instance.addPostFrameCallback((_) => _SettingsFrameState._pending = null),
  );
}

/// Power settings have their own destination, separate from sound processing.
class SettingsPowerPage extends StatelessWidget {
  const SettingsPowerPage({super.key});
  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: tr.settingsPower,
    crumbs: [_settingsCrumb],
    place: SettingsPlace.power,
    child: Column(
      children: [
        SettingsCard(children: PowerSettings.rows(context)),
        if (LaunchAtStartup.supported) ...[const SizedBox(height: 28), const _StartupSection()],
        if (SystemTray.offered) ...[const SizedBox(height: 28), const CloseWindowSection()],
      ],
    ),
  );
}

/// About: one page straight under Settings.
class SettingsAboutPage extends StatelessWidget {
  const SettingsAboutPage({super.key});

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: tr.about,
    crumbs: [_settingsCrumb],
    place: SettingsPlace.about,
    child: const AboutSettings(),
  );
}

/// One group: its sections organized into clear M3 Expressive config hubs.
class SettingsGroupPage extends StatelessWidget {
  const SettingsGroupPage({super.key, required this.group});

  final SettingsGroup group;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final shell = ShellScope.of(context);
    if (group == SettingsGroup.accounts) {
      unawaited(SpotifyAccount.instance.load());
    }
    return _SettingsFrame(
      title: group.label,
      crumbs: [_settingsCrumb],
      child: ListenableBuilder(
        listenable: Listenable.merge([
          c,
          c.ytMusic,
          c.audio,
          Appearance.instance,
          LayoutPrefs.instance,
          SpotifyAccount.instance,
          BetaFeatures.instance,
        ]),
        builder: (context, _) {
          final available = group.sections.toSet();
          void openTopic(SettingsTopic s) => shell.open(SettingsTopicPage(section: s), location: s.location);

          // ── 1. Sound ────────────────────────────────────────────────────────────────
          if (group == SettingsGroup.sound) {
            final audio = c.audio;
            final activeFx = <String>[
              if (audio.crossfeedActive) 'Crossfeed',
              if (audio.virtualSpeakersActive) 'Virtual',
              if (audio.monoActive) 'Mono',
              if (audio.convolutionActive) 'Room EQ',
            ];
            final hasProcessing =
                AudioEngine.supported || AudioEngine.webEffects || available.contains(SettingsTopic.dsp);
            final hasPlaybackOut =
                available.contains(SettingsTopic.playback) || available.contains(SettingsTopic.advanced);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasProcessing)
                  SettingsSection(
                    title: 'Audio Processing',
                    icon: Icons.equalizer_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (AudioEngine.supported || AudioEngine.webEffects)
                          VisualSettingCard(
                            title: tr.equalizer,
                            subtitle: tr.peqSubtitle,
                            status: audio.eqEnabled
                                ? '${eqPresetLabel(audio.eqPreset)} · ${audio.preamp.toStringAsFixed(1)} dB'
                                : 'Off',
                            art: VisualCardArt.eqSliders,
                            tone: VisualCardTone.primary,
                            active: audio.eqEnabled && !audio.bitPerfect,
                            onTap: () => shell.open(const EqualizerPage()),
                          ),
                        if (available.contains(SettingsTopic.dsp))
                          VisualSettingCard(
                            title: SettingsTopic.dsp.label,
                            subtitle: SettingsTopic.dsp.summary,
                            status: activeFx.isEmpty ? 'DSP & Spatial' : activeFx.join(', '),
                            art: VisualCardArt.fxOutline,
                            tone: VisualCardTone.secondary,
                            active: activeFx.isNotEmpty || audio.eqEnabled,
                            onTap: () => openTopic(SettingsTopic.dsp),
                          ),
                      ],
                    ),
                  ),
                if (hasPlaybackOut)
                  SettingsSection(
                    title: 'Playback & Output',
                    icon: Icons.speaker_group_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (available.contains(SettingsTopic.playback))
                          VisualSettingCard(
                            title: SettingsTopic.playback.label,
                            subtitle: SettingsTopic.playback.summary,
                            status: audio.crossfade ? 'Crossfade ${audio.crossfadeSeconds}s' : 'Gapless · Auto',
                            art: VisualCardArt.crossfade,
                            tone: VisualCardTone.primary,
                            active: audio.crossfade,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.playback),
                          ),
                        if (available.contains(SettingsTopic.advanced))
                          VisualSettingCard(
                            title: SettingsTopic.advanced.label,
                            subtitle: SettingsTopic.advanced.summary,
                            status: audio.bitPerfect ? 'Bit-Perfect' : 'Hi-Fi · Auto',
                            art: VisualCardArt.soundwave,
                            tone: VisualCardTone.tertiary,
                            active: audio.bitPerfect,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.advanced),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          }

          // ── 2. Look & feel ──────────────────────────────────────────────────────────
          if (group == SettingsGroup.look) {
            final npPreset = mobilePlayerPresetName() ?? playerPresetName() ?? 'Custom';
            final hasThemeText = available.contains(SettingsTopic.appearance) || available.contains(SettingsTopic.text);
            final hasPlayerLyrics =
                available.contains(SettingsTopic.nowPlaying) || available.contains(SettingsTopic.lyrics);
            final hasNav = available.contains(SettingsTopic.layout);
            final hasBeta = available.contains(SettingsTopic.beta);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasThemeText)
                  SettingsSection(
                    title: 'Theme & Typography',
                    icon: Icons.palette_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (available.contains(SettingsTopic.appearance))
                          VisualSettingCard(
                            title: SettingsTopic.appearance.label,
                            subtitle: SettingsTopic.appearance.summary,
                            status: Appearance.instance.theme.label,
                            art: VisualCardArt.palette,
                            tone: VisualCardTone.secondary,
                            active: true,
                            onTap: () => openTopic(SettingsTopic.appearance),
                          ),
                        if (available.contains(SettingsTopic.text))
                          VisualSettingCard(
                            title: SettingsTopic.text.label,
                            subtitle: SettingsTopic.text.summary,
                            status: '',
                            art: VisualCardArt.palette,
                            icon: Icons.translate_rounded,
                            tone: VisualCardTone.tertiary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.text),
                          ),
                      ],
                    ),
                  ),
                if (hasPlayerLyrics)
                  SettingsSection(
                    title: 'Player & Lyrics',
                    icon: Icons.play_circle_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (available.contains(SettingsTopic.nowPlaying))
                          VisualSettingCard(
                            title: SettingsTopic.nowPlaying.label,
                            subtitle: SettingsTopic.nowPlaying.summary,
                            status: npPreset,
                            art: VisualCardArt.playerPhone,
                            tone: VisualCardTone.primary,
                            active: true,
                            onTap: () => openTopic(SettingsTopic.nowPlaying),
                          ),
                        if (available.contains(SettingsTopic.lyrics))
                          VisualSettingCard(
                            title: SettingsTopic.lyrics.label,
                            subtitle: SettingsTopic.lyrics.summary,
                            status: 'Synced & Translation',
                            art: VisualCardArt.soundwave,
                            icon: Icons.lyrics_rounded,
                            tone: VisualCardTone.tertiary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.lyrics),
                          ),
                      ],
                    ),
                  ),
                if (hasNav)
                  SettingsSection(
                    title: 'Navigation & Layout',
                    icon: Icons.dashboard_customize_rounded,
                    child: VisualSettingGroup(
                      children: [
                        VisualSettingCard(
                          title: SettingsTopic.layout.label,
                          subtitle: SettingsTopic.layout.summary,
                          status: 'Tabs · Home · Rail',
                          art: VisualCardArt.crossfade,
                          icon: Icons.dashboard_customize_rounded,
                          tone: VisualCardTone.primary,
                          compact: true,
                          onTap: () => openTopic(SettingsTopic.layout),
                        ),
                      ],
                    ),
                  ),
                if (hasBeta)
                  SettingsSection(
                    title: tr.experimental,
                    icon: Icons.science_rounded,
                    child: VisualSettingGroup(
                      children: [
                        () {
                          final activeCount = BetaFeature.values.where(BetaFeatures.instance.isOn).length;
                          return VisualSettingCard(
                            title: SettingsTopic.beta.label,
                            subtitle: SettingsTopic.beta.summary,
                            status: activeCount > 0 ? '$activeCount active' : 'Off',
                            art: VisualCardArt.power,
                            icon: Icons.science_rounded,
                            tone: VisualCardTone.secondary,
                            active: activeCount > 0,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.beta),
                          );
                        }(),
                      ],
                    ),
                  ),
              ],
            );
          }

          // ── 3. Library & downloads ──────────────────────────────────────────────────
          if (group == SettingsGroup.library) {
            final hasLocalOffline =
                available.contains(SettingsTopic.library) ||
                available.contains(SettingsTopic.downloads) ||
                available.contains(SettingsTopic.storage);
            final hasHistoryData =
                available.contains(SettingsTopic.history) ||
                available.contains(SettingsTopic.privacy) ||
                available.contains(SettingsTopic.backup);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasLocalOffline)
                  SettingsSection(
                    title: 'Local Library & Offline',
                    icon: Icons.folder_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (available.contains(SettingsTopic.library))
                          VisualSettingCard(
                            title: SettingsTopic.library.label,
                            subtitle: SettingsTopic.library.summary,
                            status: '${c.library.length} lagu',
                            art: VisualCardArt.downloads,
                            icon: Icons.folder_rounded,
                            tone: VisualCardTone.primary,
                            active: c.library.isNotEmpty,
                            onTap: () => openTopic(SettingsTopic.library),
                          ),
                        if (available.contains(SettingsTopic.downloads))
                          VisualSettingCard(
                            title: SettingsTopic.downloads.label,
                            subtitle: SettingsTopic.downloads.summary,
                            status: '',
                            art: VisualCardArt.downloads,
                            icon: Icons.download_rounded,
                            tone: VisualCardTone.secondary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.downloads),
                          ),
                        if (available.contains(SettingsTopic.storage))
                          VisualSettingCard(
                            title: SettingsTopic.storage.label,
                            subtitle: SettingsTopic.storage.summary,
                            status: '',
                            art: VisualCardArt.downloads,
                            icon: Icons.storage_rounded,
                            tone: VisualCardTone.tertiary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.storage),
                          ),
                      ],
                    ),
                  ),
                if (hasHistoryData)
                  SettingsSection(
                    title: 'History, Privacy & Backup',
                    icon: Icons.history_rounded,
                    child: VisualSettingGroup(
                      children: [
                        if (available.contains(SettingsTopic.history))
                          VisualSettingCard(
                            title: SettingsTopic.history.label,
                            subtitle: SettingsTopic.history.summary,
                            status: 'Wrap & Stats',
                            art: VisualCardArt.playback,
                            icon: Icons.history_rounded,
                            tone: VisualCardTone.primary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.history),
                          ),
                        if (available.contains(SettingsTopic.privacy))
                          VisualSettingCard(
                            title: SettingsTopic.privacy.label,
                            subtitle: SettingsTopic.privacy.summary,
                            status: '',
                            art: VisualCardArt.about,
                            icon: Icons.privacy_tip_rounded,
                            tone: VisualCardTone.secondary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.privacy),
                          ),
                        if (available.contains(SettingsTopic.backup))
                          VisualSettingCard(
                            title: SettingsTopic.backup.label,
                            subtitle: SettingsTopic.backup.summary,
                            status: 'Export · Restore',
                            art: VisualCardArt.cloudSync,
                            icon: Icons.settings_backup_restore_rounded,
                            tone: VisualCardTone.tertiary,
                            compact: true,
                            onTap: () => openTopic(SettingsTopic.backup),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          }

          // ── 4. Accounts & services ──────────────────────────────────────────────────
          final hasStreaming = available.contains(SettingsTopic.account) || available.contains(SettingsTopic.spotify);
          final hasSocial =
              available.contains(SettingsTopic.scrobbling) || available.contains(SettingsTopic.integrations);
          final hasExtensions = available.contains(SettingsTopic.sources);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasStreaming)
                SettingsSection(
                  title: 'Streaming Accounts',
                  icon: Icons.manage_accounts_rounded,
                  child: VisualSettingGroup(
                    children: [
                      if (available.contains(SettingsTopic.account))
                        VisualSettingCard(
                          title: SettingsTopic.account.label,
                          subtitle: c.ytMusic.isSignedIn
                              ? tr.signedInAs(c.ytMusic.accountName ?? 'YouTube Music')
                              : SettingsTopic.account.summary,
                          status: c.ytMusic.isSignedIn ? 'Connected' : 'Sign in',
                          art: VisualCardArt.cloudSync,
                          tone: VisualCardTone.primary,
                          active: c.ytMusic.isSignedIn,
                          leading: _ServiceLeadingBadge(
                            avatarUrl: c.ytMusic.avatarUrl,
                            brand: _ServiceBrand.youtubeMusic,
                          ),
                          onTap: () => openTopic(SettingsTopic.account),
                        ),
                      if (available.contains(SettingsTopic.spotify))
                        VisualSettingCard(
                          title: SettingsTopic.spotify.label,
                          subtitle: SpotifyAccount.instance.isSignedIn
                              ? (SpotifyAccount.instance.name != null
                                    ? tr.signedInAs(SpotifyAccount.instance.name!)
                                    : tr.signedInToSpotify)
                              : SettingsTopic.spotify.summary,
                          status: SpotifyAccount.instance.isSignedIn ? 'Connected' : 'Import',
                          art: VisualCardArt.cloudSync,
                          tone: VisualCardTone.secondary,
                          active: SpotifyAccount.instance.isSignedIn,
                          leading: _ServiceLeadingBadge(
                            avatarUrl: SpotifyAccount.instance.avatarUrl,
                            brand: _ServiceBrand.spotify,
                          ),
                          onTap: () => shell.open(const SpotifyPage(), location: Locations.spotify),
                        ),
                    ],
                  ),
                ),
              if (hasSocial)
                SettingsSection(
                  title: 'Scrobbling & Presence',
                  icon: Icons.sensors_rounded,
                  child: VisualSettingGroup(
                    children: [
                      if (available.contains(SettingsTopic.scrobbling))
                        VisualSettingCard(
                          title: SettingsTopic.scrobbling.label,
                          subtitle: SettingsTopic.scrobbling.summary,
                          status: '',
                          art: VisualCardArt.cloudSync,
                          tone: VisualCardTone.tertiary,
                          compact: true,
                          leading: const _ServiceLeadingBadge(brand: _ServiceBrand.lastfm),
                          onTap: () => openTopic(SettingsTopic.scrobbling),
                        ),
                      if (available.contains(SettingsTopic.integrations))
                        VisualSettingCard(
                          title: SettingsTopic.integrations.label,
                          subtitle: SettingsTopic.integrations.summary,
                          status: c.discordEnabled ? 'Active' : 'Off',
                          art: VisualCardArt.cloudSync,
                          tone: VisualCardTone.primary,
                          active: c.discordEnabled,
                          compact: true,
                          leading: const _ServiceLeadingBadge(brand: _ServiceBrand.discord),
                          onTap: () => openTopic(SettingsTopic.integrations),
                        ),
                    ],
                  ),
                ),
              if (hasExtensions)
                SettingsSection(
                  title: 'Extensions & Sources',
                  icon: Icons.extension_rounded,
                  child: VisualSettingGroup(
                    children: [
                      VisualSettingCard(
                        title: SettingsTopic.sources.label,
                        subtitle: SettingsTopic.sources.summary,
                        status: 'Extensions',
                        art: VisualCardArt.downloads,
                        icon: Icons.extension_rounded,
                        tone: VisualCardTone.secondary,
                        compact: true,
                        onTap: () => openTopic(SettingsTopic.sources),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One section of settings on its own page.
class SettingsTopicPage extends StatelessWidget {
  const SettingsTopicPage({super.key, required this.section});

  final SettingsTopic section;

  @override
  Widget build(BuildContext context) {
    final body = switch (section) {
      SettingsTopic.account => const _AccountSettings(),
      SettingsTopic.appearance => const AppearanceSettings(),
      SettingsTopic.text => const TextSettings(),
      SettingsTopic.nowPlaying => const NowPlayingSettings(),
      SettingsTopic.lyrics => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [LyricsSettings(), SizedBox(height: 22), _LyricsServices()],
      ),
      SettingsTopic.layout => const LayoutSettings(),
      SettingsTopic.beta => const BetaSettings(),
      SettingsTopic.playback => const PlaybackSettings(),
      SettingsTopic.dsp => const DspSettings(),
      SettingsTopic.advanced => const AdvancedAudioSettings(),
      SettingsTopic.library => const LibrarySettings(),
      SettingsTopic.storage => const StorageSettings(),
      SettingsTopic.downloads => const DownloadSettings(),
      SettingsTopic.privacy => SettingsCard(
        children: [
          ListTile(
            leading: const AppIcon(Icons.history),
            title: Text(tr.clearSearches),
            onTap: () async {
              if (!await confirmDialog(
                context,
                title: tr.clearSearches,
                body: tr.clearSearchesBody,
                confirmLabel: tr.clear,
                destructive: true,
              )) {
                return;
              }
              await RecentSearches.clear();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.historyCleared)));
              }
            },
          ),
        ],
      ),
      SettingsTopic.history => const PrivacySettings(),
      SettingsTopic.backup => const BackupSettings(),
      SettingsTopic.integrations => const _IntegrationsSettings(),
      SettingsTopic.scrobbling => const ScrobbleSettings(),
      SettingsTopic.sources => const MusicSourcesSettings(),
      // Opened from its row as the Spotify page itself, so this body is never shown.
      SettingsTopic.spotify => const SizedBox.shrink(),
    };
    return _SettingsFrame(
      title: section.label,
      crumbs: [
        _settingsCrumb,
        _Crumb(section.group.label, SettingsGroupPage(group: section.group), section.group.location),
      ],
      place: SettingsPlace.values.where((p) => p.topic == section).firstOrNull,
      child: body,
    );
  }
}

/// A page one step below a topic (Check lossless files, under Output & quality): the same frame and breadcrumb.
class SettingsSubpage extends StatelessWidget {
  const SettingsSubpage({super.key, required this.topic, required this.title, required this.child});

  final SettingsTopic topic;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: title,
    crumbs: [
      _settingsCrumb,
      _Crumb(topic.group.label, SettingsGroupPage(group: topic.group), topic.group.location),
      _Crumb(topic.label, SettingsTopicPage(section: topic), topic.location),
    ],
    child: child,
  );
}

class _AccountSettings extends StatelessWidget {
  const _AccountSettings();

  @override
  Widget build(BuildContext context) {
    final account = PlayerScope.of(context).ytMusic;
    final muted = settingsMuted(context);
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => SettingsCard(
        children: [
          // Stacks the button under the text on narrow windows.
          SettingTile(
            leading: CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.hover,
              foregroundImage: account.avatarUrl == null
                  ? null
                  : ResizeImage(NetworkImage(account.avatarUrl!), width: 80, allowUpscaling: false),
              child: AppIcon(Icons.person_rounded, color: AppColors.textSecondary),
            ),
            title: Text(account.isSignedIn ? account.accountName ?? 'YouTube Music' : 'YouTube Music'),
            subtitle: Text(account.isSignedIn ? tr.ytSignedInBody : tr.ytSignedOutBody, style: muted),
            control: account.isSignedIn
                ? TextButton(onPressed: account.signOut, child: Text(tr.disconnect))
                : FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.inverse,
                      foregroundColor: AppColors.onInverse,
                    ),
                    onPressed: account.connecting ? null : () => signInToYoutubeMusic(context),
                    child: Text(tr.signInWithGoogle),
                  ),
          ),
          if (account.isSignedIn)
            SwitchListTile(
              title: Text(tr.addToYtHistory),
              subtitle: Text(tr.addToYtHistorySubtitle, style: muted),
              value: account.reportPlays,
              onChanged: account.setReportPlays,
            ),
        ],
      ),
    );
  }
}

/// Discord: the switch, then what it shows and a preview of the profile card.
class _IntegrationsSettings extends StatelessWidget {
  const _IntegrationsSettings();

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    return SettingsCard(
      children: [
        SwitchListTile(
          secondary: const AppIcon(Icons.discord),
          title: Text(tr.discordRichPresence),
          subtitle: Text(tr.discordRichPresenceSubtitle, style: settingsMuted(context)),
          value: c.discordEnabled,
          onChanged: c.setDiscordEnabled,
        ),
        if (c.discordEnabled && c.discord.mobile != null) _DiscordLink(c.discord.mobile!),
        if (c.discordEnabled) const DiscordPresenceSettings(),
      ],
    );
  }
}

/// Phones: the one-time Discord account link (Social SDK) that the presence needs there.
class _DiscordLink extends StatelessWidget {
  const _DiscordLink(this.link);

  final DiscordMobile link;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: link,
    builder: (context, _) {
      final state = link.state;
      final linked = state == DiscordLinkState.connected || state == DiscordLinkState.offline;
      return ListTile(
        leading: const AppIcon(Icons.link_rounded),
        title: Text(tr.discordAccount),
        subtitle: Text(switch (state) {
          DiscordLinkState.unavailable => tr.discordLinkUnavailable,
          DiscordLinkState.disconnected => tr.discordLinkDisconnected,
          DiscordLinkState.connecting => tr.discordLinkConnecting,
          DiscordLinkState.connected => tr.discordLinkConnected,
          DiscordLinkState.offline => tr.discordLinkOffline,
          DiscordLinkState.revoked => tr.discordLinkRevoked,
        }, style: settingsMuted(context)),
        trailing: switch (state) {
          DiscordLinkState.unavailable => null,
          DiscordLinkState.connecting => const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          _ when linked => OutlinedButton(onPressed: link.disconnect, child: Text(tr.discordDisconnect)),
          _ => FilledButton(onPressed: link.connect, child: Text(tr.discordConnect)),
        },
      );
    },
  );
}

/// Where lyrics come from: Musixmatch, and a Better Lyrics key for word-by-word lyrics.
class _LyricsServices extends StatefulWidget {
  const _LyricsServices();

  @override
  State<_LyricsServices> createState() => _LyricsServicesState();
}

class _LyricsServicesState extends State<_LyricsServices> {
  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(tr.topicLyricsServices, style: settingsHeading(context)),
        ),
        SettingsCard(
          children: [
            SwitchListTile(
              title: Text(tr.musixmatchLyrics),
              subtitle: Text(tr.musixmatchLyricsSubtitle),
              value: BetaFeatures.instance.isOn(BetaFeature.musixmatch),
              onChanged: (value) async {
                await BetaFeatures.instance.set(BetaFeature.musixmatch, value);
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              leading: const AppIcon(Icons.key_rounded),
              title: Text(tr.betterLyricsKey),
              subtitle: Text(
                LyricsService.betterLyricsKey == null ? tr.betterLyricsKeyOptional : tr.betterLyricsKeyAdded,
                style: muted,
              ),
              trailing: TextButton(
                onPressed: () async {
                  await showDialog<void>(context: context, builder: (_) => const _BetterLyricsKeyDialog());
                  if (mounted) setState(() {});
                },
                child: Text(LyricsService.betterLyricsKey == null ? tr.add : tr.change),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A settings page: on inner pages a "Settings › Sound › Playback" trail, then the heading and [child].
///
/// On a page of options ([place]) it finds an option again by the words its row shows ([SettingsOption.marker]):
/// to scroll to it and light it up after a search.
class _SettingsFrame extends StatefulWidget {
  const _SettingsFrame({required this.title, required this.child, this.crumbs = const [], this.place});

  final String title;
  final List<_Crumb> crumbs;
  final Widget child;
  final SettingsPlace? place;

  @override
  State<_SettingsFrame> createState() => _SettingsFrameState();
}

class _SettingsFrameState extends State<_SettingsFrame> with SingleTickerProviderStateMixin {
  /// The page of each place that is open, for a search result on the page shown.
  static final _live = <SettingsPlace, _SettingsFrameState>{};

  /// The option a search result opens; its page takes it as it is built.
  static SettingsOption? _pending;

  final _content = GlobalKey();

  /// The lit row, while it fades.
  Rect? _flashRect;
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? _flashOff;

  @override
  void initState() {
    super.initState();
    final place = widget.place;
    if (place == null) return;
    _live[place] = this;
    final pending = _pending;
    if (pending != null && pending.place == place) {
      _pending = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _whenSettled(() => _jumpTo(pending)));
    }
  }

  @override
  void dispose() {
    if (identical(_live[widget.place], this)) _live.remove(widget.place);
    _flashOff?.cancel();
    _flash.dispose();
    super.dispose();
  }

  /// After the page has slid in: rows found before then can still move.
  void _whenSettled(VoidCallback then) {
    if (!mounted) return;
    final anim = ModalRoute.of(context)?.animation;
    if (anim == null || anim.status != AnimationStatus.forward) return then();
    void done(AnimationStatus s) {
      if (s == AnimationStatus.forward) return;
      anim.removeStatusListener(done);
      if (mounted) then();
    }

    anim.addStatusListener(done);
  }

  /// The rows marked by [markers], found in one walk: the [ListTile] around the words, or the words themselves
  /// (a section's heading).
  Map<String, Element> _locate(Set<String> markers) {
    final root = _content.currentContext as Element?;
    final found = <String, Element>{};
    if (root == null || markers.isEmpty) return found;
    final loose = <String, Element>{};
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && markers.contains(w.data) && !found.containsKey(w.data)) {
        Element? tile;
        e.visitAncestorElements((a) {
          if (a.widget is ListTile) tile = a;
          return tile == null && !identical(a, root);
        });
        if (tile != null) {
          found[w.data!] = tile!;
        } else {
          loose.putIfAbsent(w.data!, () => e);
        }
      }
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    return {...loose, ...found};
  }

  /// [e]'s box within the page's content.
  Rect? _rectOf(Element e) {
    final box = e.renderObject, page = _content.currentContext?.findRenderObject();
    if (box is! RenderBox || page is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: page) & box.size;
  }

  /// Scrolls to [option] (or the switch that shows it) and lights it up.
  void _jumpTo(SettingsOption option) {
    SettingsOption? target = option;
    Element? row;
    while (target != null) {
      row = _locate({target.marker})[target.marker];
      if (row != null) break;
      target = target.parent == null ? null : SettingsOptions.byId(target.parent!);
    }
    if (row == null || target == null) return;
    Scrollable.ensureVisible(row, alignment: 0.3, duration: LayoutPrefs.dur(const Duration(milliseconds: 300)));
    final rect = _rectOf(row);
    if (rect == null) return;
    setState(() => _flashRect = rect);
    _flashOff?.cancel();
    if (LayoutPrefs.moves) {
      _flash.forward(from: 0).whenComplete(() {
        if (mounted) setState(() => _flashRect = null);
      });
    } else {
      // Without motion: lit, then not, with no frames in between.
      _flash.value = 0;
      _flashOff = Timer(_flash.duration!, () {
        if (mounted) setState(() => _flashRect = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final pad = shell.compact ? 16.0 : 24.0;
    final colors = AppColors.of(context);
    return PageScaffold(
      title: widget.title,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Stack(
                  key: _content,
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.crumbs.isNotEmpty) _Breadcrumb(crumbs: widget.crumbs, current: widget.title),
                        Text(widget.title, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 24),
                        widget.child,
                      ],
                    ),
                    if (_flashRect case final r?)
                      Positioned.fromRect(
                        rect: r,
                        child: IgnorePointer(
                          key: SettingsPage.highlightKey,
                          child: FadeTransition(
                            opacity: ReverseAnimation(CurvedAnimation(parent: _flash, curve: Curves.easeInCubic)),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.accent.withValues(alpha: 0.16),
                                border: Border.all(color: colors.accent, width: 2),
                                borderRadius: LayoutPrefs.corner(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Settings › Sound › Playback": every crumb but the last opens that page.
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.crumbs, required this.current});

  final List<_Crumb> crumbs;
  final String current;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    final chevron = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: AppIcon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        label: tr.crumbsThen([for (final c in crumbs) c.label].join(tr.crumbsJoin), current),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final c in crumbs) ...[
              _CrumbLink(
                label: c.label,
                style: style,
                onTap: () => ShellScope.of(context).open(c.page, location: c.location),
              ),
              chevron,
            ],
            Text(
              current,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style?.copyWith(color: AppColors.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A crumb that underlines on hover, like a link.
class _CrumbLink extends StatefulWidget {
  const _CrumbLink({required this.label, required this.style, required this.onTap});

  final String label;
  final TextStyle? style;
  final VoidCallback onTap;

  @override
  State<_CrumbLink> createState() => _CrumbLinkState();
}

class _CrumbLinkState extends State<_CrumbLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: Text(
        widget.label,
        style: widget.style?.copyWith(
          color: _hover ? AppColors.textPrimary : AppColors.textSecondary,
          decoration: _hover ? TextDecoration.underline : null,
          decorationColor: AppColors.textPrimary,
        ),
      ),
    ),
  );
}

/// Paste, check and save (or remove) a Better Lyrics API key.
class _BetterLyricsKeyDialog extends StatefulWidget {
  const _BetterLyricsKeyDialog();

  @override
  State<_BetterLyricsKeyDialog> createState() => _BetterLyricsKeyDialogState();
}

class _BetterLyricsKeyDialogState extends State<_BetterLyricsKeyDialog> {
  late final _key = TextEditingController(text: LyricsService.betterLyricsKey ?? '');
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save(String? key) async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final ok = await LyricsService.setBetterLyricsKey(key);
      if (!mounted) return;
      if (ok) return Navigator.pop(context);
      setState(() => _error = tr.betterLyricsKeyInvalid);
    } catch (_) {
      if (mounted) setState(() => _error = tr.betterLyricsUnreachable);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(tr.betterLyricsKey),
    width: DialogWidth.regular,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr.betterLyricsKeyBody,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _key,
          autofocus: true,
          obscureText: true,
          enabled: !_checking,
          decoration: InputDecoration(
            labelText: tr.apiKey,
            border: const OutlineInputBorder(),
            isDense: true,
            errorText: _error,
            errorMaxLines: 2,
          ),
          onSubmitted: (v) => _save(v),
        ),
      ],
    ),
    actions: [
      if (LyricsService.betterLyricsKey != null)
        TextButton(onPressed: _checking ? null : () => _save(null), child: Text(tr.remove)),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
      ListenableBuilder(
        listenable: _key,
        builder: (context, _) => FilledButton(
          onPressed: _checking || _key.text.trim().isEmpty ? null : () => _save(_key.text),
          child: Text(_checking ? tr.checking : tr.save),
        ),
      ),
    ],
  );
}

class _StartupSection extends StatefulWidget {
  const _StartupSection();

  @override
  State<_StartupSection> createState() => _StartupSectionState();
}

class _StartupSectionState extends State<_StartupSection> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(LaunchAtStartup.load());
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await LaunchAtStartup.setEnabled(value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(tr.startup, style: settingsHeading(context)),
        ),
        SettingsCard(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: LaunchAtStartup.enabled,
              builder: (context, on, _) => SwitchListTile(
                secondary: const SettingsIcon(Icons.power_settings_new_rounded),
                title: Text(tr.startOnStartup),
                subtitle: Text(tr.startOnStartupSubtitle(appName), style: settingsMuted(context)),
                value: on,
                onChanged: _busy ? null : _toggle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

enum _ServiceBrand { youtubeMusic, spotify, lastfm, discord }

/// Official brand mark (40x40 rounded badge) or user profile avatar with a small brand dot.
class _ServiceLeadingBadge extends StatelessWidget {
  const _ServiceLeadingBadge({required this.brand, this.avatarUrl});

  final _ServiceBrand brand;
  final String? avatarUrl;

  Color get _brandColor => switch (brand) {
    _ServiceBrand.youtubeMusic => const Color(0xFFFF0000),
    _ServiceBrand.spotify => const Color(0xFF1DB954),
    _ServiceBrand.lastfm => const Color(0xFFD51007),
    _ServiceBrand.discord => const Color(0xFF5865F2),
  };

  @override
  Widget build(BuildContext context) {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: _brandColor.withValues(alpha: 0.18),
              foregroundImage: ResizeImage(NetworkImage(avatarUrl!), width: 80, allowUpscaling: false),
              child: _BrandMark(brand: brand, size: 40),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _brandColor,
                  border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _BrandMark(brand: brand, size: 40);
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.brand, required this.size});

  final _ServiceBrand brand;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: switch (brand) {
        _ServiceBrand.discord => Container(
          decoration: BoxDecoration(color: const Color(0xFF5865F2), borderRadius: BorderRadius.circular(11)),
          alignment: Alignment.center,
          child: const AppIcon(Icons.discord, color: Colors.white, size: 22),
        ),
        _ServiceBrand.lastfm => Container(
          decoration: BoxDecoration(color: const Color(0xFFD51007), borderRadius: BorderRadius.circular(11)),
          alignment: Alignment.center,
          child: const Text(
            'as',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
              height: 1,
            ),
          ),
        ),
        _ServiceBrand.spotify => CustomPaint(painter: _SpotifyMarkPainter()),
        _ServiceBrand.youtubeMusic => CustomPaint(painter: _YouTubeMusicMarkPainter()),
      },
    );
  }
}

class _SpotifyMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(w * 0.28)),
      Paint()..color = const Color(0xFF1DB954),
    );
    final wave = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Three signature Spotify curved acoustic arcs.
    final arcs = [
      (y: 0.36, span: 0.56, lift: 0.08, width: 0.085),
      (y: 0.53, span: 0.46, lift: 0.065, width: 0.075),
      (y: 0.69, span: 0.36, lift: 0.05, width: 0.065),
    ];
    for (final a in arcs) {
      wave.strokeWidth = w * a.width;
      final left = w * (0.5 - a.span / 2);
      final right = w * (0.5 + a.span / 2);
      final y = h * a.y;
      final path = Path()
        ..moveTo(left, y + h * 0.015)
        ..quadraticBezierTo(w * 0.48, y - h * a.lift, right, y + h * 0.04);
      canvas.drawPath(path, wave);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _YouTubeMusicMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(w * 0.28)),
      Paint()..color = const Color(0xFFFF0000),
    );
    canvas.drawCircle(
      c,
      w * 0.31,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.055,
    );
    final tri = Path()
      ..moveTo(c.dx - w * 0.08, c.dy - h * 0.14)
      ..lineTo(c.dx + w * 0.15, c.dy)
      ..lineTo(c.dx - w * 0.08, c.dy + h * 0.14)
      ..close();
    canvas.drawPath(tri, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
