import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_id.dart';
import 'app_localizations_ja.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('id'), Locale('ja')];

  /// No description provided for @temporaryRadio.
  ///
  /// In en, this message translates to:
  /// **'Temporary radio playlist'**
  String get temporaryRadio;

  /// No description provided for @showHomeToolbar.
  ///
  /// In en, this message translates to:
  /// **'Show Home toolbar'**
  String get showHomeToolbar;

  /// No description provided for @manageLibrary.
  ///
  /// In en, this message translates to:
  /// **'Manage library'**
  String get manageLibrary;

  /// No description provided for @lyricsDesktopBackground.
  ///
  /// In en, this message translates to:
  /// **'Desktop lyrics background'**
  String get lyricsDesktopBackground;

  /// No description provided for @lyricsDesktopBackgroundHint.
  ///
  /// In en, this message translates to:
  /// **'Choose an album cover blur or a solid colour for the desktop lyrics page'**
  String get lyricsDesktopBackgroundHint;

  /// No description provided for @lyricsBackgroundColor.
  ///
  /// In en, this message translates to:
  /// **'Solid colour'**
  String get lyricsBackgroundColor;

  /// No description provided for @lyricsBackgroundCover.
  ///
  /// In en, this message translates to:
  /// **'Blurred cover'**
  String get lyricsBackgroundCover;

  /// No description provided for @desktopSidebarStyle.
  ///
  /// In en, this message translates to:
  /// **'Desktop sidebar'**
  String get desktopSidebarStyle;

  /// No description provided for @desktopSidebarStyleHint.
  ///
  /// In en, this message translates to:
  /// **'Show the library list or a narrow rail with shortcuts'**
  String get desktopSidebarStyleHint;

  /// No description provided for @desktopSidebarLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library list'**
  String get desktopSidebarLibrary;

  /// No description provided for @desktopSidebarShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcut rail'**
  String get desktopSidebarShortcuts;

  /// No description provided for @desktopLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get desktopLayout;

  /// No description provided for @desktopLayoutHint.
  ///
  /// In en, this message translates to:
  /// **'Sets Home, Search and, on desktop, the sidebar and player bar at once; each can still be changed below'**
  String get desktopLayoutHint;

  /// No description provided for @desktopLayoutRail.
  ///
  /// In en, this message translates to:
  /// **'Rail'**
  String get desktopLayoutRail;

  /// No description provided for @fullHeightRail.
  ///
  /// In en, this message translates to:
  /// **'Full-height rail'**
  String get fullHeightRail;

  /// No description provided for @fullHeightRailHint.
  ///
  /// In en, this message translates to:
  /// **'The shortcut rail also runs beside the player bar'**
  String get fullHeightRailHint;

  /// No description provided for @greetingChip.
  ///
  /// In en, this message translates to:
  /// **'Greeting chip'**
  String get greetingChip;

  /// No description provided for @greetingChipHint.
  ///
  /// In en, this message translates to:
  /// **'Shows Home\'s greeting small, with an icon for the time of day'**
  String get greetingChipHint;

  /// No description provided for @sectionIcons.
  ///
  /// In en, this message translates to:
  /// **'Section icons'**
  String get sectionIcons;

  /// No description provided for @sectionIconsHint.
  ///
  /// In en, this message translates to:
  /// **'An icon before each shelf title on Home'**
  String get sectionIconsHint;

  /// No description provided for @detailedQuickAccess.
  ///
  /// In en, this message translates to:
  /// **'Detailed quick access'**
  String get detailedQuickAccess;

  /// No description provided for @detailedQuickAccessHint.
  ///
  /// In en, this message translates to:
  /// **'Three columns, each tile with its subtitle and a menu'**
  String get detailedQuickAccessHint;

  /// No description provided for @centeredSearch.
  ///
  /// In en, this message translates to:
  /// **'Centered search'**
  String get centeredSearch;

  /// No description provided for @centeredSearchHint.
  ///
  /// In en, this message translates to:
  /// **'The search box above the results, centered on the page'**
  String get centeredSearchHint;

  /// No description provided for @openItem.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openItem;

  /// No description provided for @coverGlass.
  ///
  /// In en, this message translates to:
  /// **'Glass over the cover'**
  String get coverGlass;

  /// No description provided for @coverGlassHint.
  ///
  /// In en, this message translates to:
  /// **'Panels turn to see-through glass over the song\'s blurred cover (a random one before anything plays)'**
  String get coverGlassHint;

  /// No description provided for @glassBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get glassBackground;

  /// No description provided for @glassBackgroundHint.
  ///
  /// In en, this message translates to:
  /// **'What shows behind the glass'**
  String get glassBackgroundHint;

  /// No description provided for @glassBackgroundPlaying.
  ///
  /// In en, this message translates to:
  /// **'Playing cover'**
  String get glassBackgroundPlaying;

  /// No description provided for @glassBackgroundRandom.
  ///
  /// In en, this message translates to:
  /// **'Random cover'**
  String get glassBackgroundRandom;

  /// No description provided for @glassBackgroundImage.
  ///
  /// In en, this message translates to:
  /// **'Your image'**
  String get glassBackgroundImage;

  /// No description provided for @glassChooseImage.
  ///
  /// In en, this message translates to:
  /// **'Choose an image'**
  String get glassChooseImage;

  /// No description provided for @glassBlur.
  ///
  /// In en, this message translates to:
  /// **'Blur the background'**
  String get glassBlur;

  /// No description provided for @glassBlurHint.
  ///
  /// In en, this message translates to:
  /// **'Off shows it sharp'**
  String get glassBlurHint;

  /// No description provided for @setupLookTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your look'**
  String get setupLookTitle;

  /// No description provided for @setupLookIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick a layout and a player style. Everything can be changed later in Settings.'**
  String get setupLookIntro;

  /// No description provided for @setupLayoutClassicNote.
  ///
  /// In en, this message translates to:
  /// **'The library beside your pages, the search box on top'**
  String get setupLayoutClassicNote;

  /// No description provided for @setupLayoutRailNote.
  ///
  /// In en, this message translates to:
  /// **'A slim icon rail, search in the middle, a compact player'**
  String get setupLayoutRailNote;

  /// No description provided for @playerStyle.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get playerStyle;

  /// No description provided for @layoutLabel.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get layoutLabel;

  /// No description provided for @podcasts.
  ///
  /// In en, this message translates to:
  /// **'Podcasts'**
  String get podcasts;

  /// No description provided for @podcastShows.
  ///
  /// In en, this message translates to:
  /// **'Shows'**
  String get podcastShows;

  /// No description provided for @olderEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Load older episodes'**
  String get olderEpisodes;

  /// No description provided for @podcastEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get podcastEpisodes;

  /// No description provided for @styles.
  ///
  /// In en, this message translates to:
  /// **'Styles'**
  String get styles;

  /// No description provided for @setStyle.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setStyle;

  /// No description provided for @expandLibrary.
  ///
  /// In en, this message translates to:
  /// **'Expand library'**
  String get expandLibrary;

  /// No description provided for @restoreLibrarySidebar.
  ///
  /// In en, this message translates to:
  /// **'Return to library sidebar'**
  String get restoreLibrarySidebar;

  /// No description provided for @searchYourLibrary.
  ///
  /// In en, this message translates to:
  /// **'Search your library'**
  String get searchYourLibrary;

  /// No description provided for @noLibraryMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching items in your library'**
  String get noLibraryMatches;

  /// No description provided for @homeStyle.
  ///
  /// In en, this message translates to:
  /// **'Home layout'**
  String get homeStyle;

  /// No description provided for @homeStyleClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get homeStyleClassic;

  /// No description provided for @homeStyleCarousel.
  ///
  /// In en, this message translates to:
  /// **'Artwork carousel'**
  String get homeStyleCarousel;

  /// No description provided for @customizeHome.
  ///
  /// In en, this message translates to:
  /// **'Customize Home'**
  String get customizeHome;

  /// No description provided for @speedDial.
  ///
  /// In en, this message translates to:
  /// **'Speed dial'**
  String get speedDial;

  /// No description provided for @dailyMix.
  ///
  /// In en, this message translates to:
  /// **'Daily Mix'**
  String get dailyMix;

  /// No description provided for @dailyMixDescription.
  ///
  /// In en, this message translates to:
  /// **'Recent favorites and more from those artists'**
  String get dailyMixDescription;

  /// No description provided for @madeForYou.
  ///
  /// In en, this message translates to:
  /// **'Made for you'**
  String get madeForYou;

  /// No description provided for @artistMix.
  ///
  /// In en, this message translates to:
  /// **'{artist} Mix'**
  String artistMix(String artist);

  /// No description provided for @artistMixDescription.
  ///
  /// In en, this message translates to:
  /// **'{artist} and what you play with them'**
  String artistMixDescription(String artist);

  /// No description provided for @discoveryMix.
  ///
  /// In en, this message translates to:
  /// **'Discovery Mix'**
  String get discoveryMix;

  /// No description provided for @discoveryMixDescription.
  ///
  /// In en, this message translates to:
  /// **'Artists you haven\'t played lately'**
  String get discoveryMixDescription;

  /// No description provided for @artistMusicVideos.
  ///
  /// In en, this message translates to:
  /// **'Music videos'**
  String get artistMusicVideos;

  /// No description provided for @artistSoloSongs.
  ///
  /// In en, this message translates to:
  /// **'Singles'**
  String get artistSoloSongs;

  /// No description provided for @artistCollaborations.
  ///
  /// In en, this message translates to:
  /// **'Collaborations'**
  String get artistCollaborations;

  /// No description provided for @audioSource.
  ///
  /// In en, this message translates to:
  /// **'Audio source'**
  String get audioSource;

  /// No description provided for @audioSourceHint.
  ///
  /// In en, this message translates to:
  /// **'Choose audio for this song. YouTube Music keeps its cover, lyrics and video. Your choice is remembered.'**
  String get audioSourceHint;

  /// No description provided for @audioSourceAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic (Smart Merge)'**
  String get audioSourceAutomatic;

  /// No description provided for @audioSourceSearch.
  ///
  /// In en, this message translates to:
  /// **'Find a recording in your library…'**
  String get audioSourceSearch;

  /// No description provided for @audioSourceSearchMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Search Monochrome'**
  String get audioSourceSearchMonochrome;

  /// No description provided for @audioSourceEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recordings found. Try another title or artist.'**
  String get audioSourceEmpty;

  /// No description provided for @audioSourceFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t switch audio. Check the source and try again.'**
  String get audioSourceFailed;

  /// No description provided for @betaFeatures.
  ///
  /// In en, this message translates to:
  /// **'Beta features'**
  String get betaFeatures;

  /// No description provided for @betaFeaturesSummary.
  ///
  /// In en, this message translates to:
  /// **'Experimental features, off by default'**
  String get betaFeaturesSummary;

  /// No description provided for @betaAudioVisualizerBody.
  ///
  /// In en, this message translates to:
  /// **'Experimental: audio bars and effects may not appear on every device. Off by default.'**
  String get betaAudioVisualizerBody;

  /// No description provided for @musicFolderAlreadyAdded.
  ///
  /// In en, this message translates to:
  /// **'This folder is already in your library.'**
  String get musicFolderAlreadyAdded;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The language of Riflay\'s screens'**
  String get languageSubtitle;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get languageSystem;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get navDownloads;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @yourLibrary.
  ///
  /// In en, this message translates to:
  /// **'Your Library'**
  String get yourLibrary;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @groupSound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get groupSound;

  /// No description provided for @groupSoundSummary.
  ///
  /// In en, this message translates to:
  /// **'Playback, sound effects (DSP), output and quality'**
  String get groupSoundSummary;

  /// No description provided for @groupLook.
  ///
  /// In en, this message translates to:
  /// **'Look & feel'**
  String get groupLook;

  /// No description provided for @groupLookSummary.
  ///
  /// In en, this message translates to:
  /// **'Theme, language and text, Now Playing, lyrics, pages'**
  String get groupLookSummary;

  /// No description provided for @groupLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library & downloads'**
  String get groupLibrary;

  /// No description provided for @groupLibrarySummary.
  ///
  /// In en, this message translates to:
  /// **'Music folders, downloads, smart playlists, sync and backups'**
  String get groupLibrarySummary;

  /// No description provided for @groupAccounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts & services'**
  String get groupAccounts;

  /// No description provided for @groupAccountsSummary.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music, Spotify, Navidrome, Jellyfin, radio and Discord'**
  String get groupAccountsSummary;

  /// No description provided for @topicPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get topicPlayback;

  /// No description provided for @topicPlaybackSummary.
  ///
  /// In en, this message translates to:
  /// **'Autoplay similar songs, gapless playback and transitions'**
  String get topicPlaybackSummary;

  /// No description provided for @topicDsp.
  ///
  /// In en, this message translates to:
  /// **'Sound effects'**
  String get topicDsp;

  /// No description provided for @topicDspSummary.
  ///
  /// In en, this message translates to:
  /// **'Equalizer, volume leveling, crossfeed and spatial audio'**
  String get topicDspSummary;

  /// No description provided for @topicOutput.
  ///
  /// In en, this message translates to:
  /// **'Output & quality'**
  String get topicOutput;

  /// No description provided for @topicOutputSummary.
  ///
  /// In en, this message translates to:
  /// **'Speaker or DAC, per-device profiles, bit-perfect mode and sample rate'**
  String get topicOutputSummary;

  /// No description provided for @topicAppearance.
  ///
  /// In en, this message translates to:
  /// **'Theme & colours'**
  String get topicAppearance;

  /// No description provided for @topicAppearanceSummary.
  ///
  /// In en, this message translates to:
  /// **'Theme, mode, accent colour, cover colours, frosted glass'**
  String get topicAppearanceSummary;

  /// No description provided for @topicLayout.
  ///
  /// In en, this message translates to:
  /// **'Pages & navigation'**
  String get topicLayout;

  /// No description provided for @topicLayoutSummary.
  ///
  /// In en, this message translates to:
  /// **'Choose what appears on Home and how the app looks and moves'**
  String get topicLayoutSummary;

  /// No description provided for @topicLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get topicLibrary;

  /// No description provided for @topicLibrarySummary.
  ///
  /// In en, this message translates to:
  /// **'Music folders, duplicates, ReplayGain, smart playlists and export'**
  String get topicLibrarySummary;

  /// No description provided for @topicDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get topicDownloads;

  /// No description provided for @topicDownloadsSummary.
  ///
  /// In en, this message translates to:
  /// **'Format, quality, where songs are saved'**
  String get topicDownloadsSummary;

  /// No description provided for @topicHistory.
  ///
  /// In en, this message translates to:
  /// **'Listening history & Wrap'**
  String get topicHistory;

  /// No description provided for @topicHistorySummary.
  ///
  /// In en, this message translates to:
  /// **'The history behind your stats, kept on this device'**
  String get topicHistorySummary;

  /// No description provided for @topicBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup & sync'**
  String get topicBackup;

  /// No description provided for @topicBackupSummary.
  ///
  /// In en, this message translates to:
  /// **'Backup file and cross-device auto-sync (Folder / WebDAV)'**
  String get topicBackupSummary;

  /// No description provided for @topicAccount.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music account'**
  String get topicAccount;

  /// No description provided for @topicAccountSummary.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google'**
  String get topicAccountSummary;

  /// No description provided for @topicSpotify.
  ///
  /// In en, this message translates to:
  /// **'Spotify'**
  String get topicSpotify;

  /// No description provided for @topicSpotifySummary.
  ///
  /// In en, this message translates to:
  /// **'Bring your playlists, Liked Songs and albums over'**
  String get topicSpotifySummary;

  /// No description provided for @topicScrobbling.
  ///
  /// In en, this message translates to:
  /// **'Last.fm & ListenBrainz'**
  String get topicScrobbling;

  /// No description provided for @topicScrobblingSummary.
  ///
  /// In en, this message translates to:
  /// **'Automatically scrobble what you play to your profile'**
  String get topicScrobblingSummary;

  /// No description provided for @topicIntegrations.
  ///
  /// In en, this message translates to:
  /// **'Discord'**
  String get topicIntegrations;

  /// No description provided for @topicIntegrationsSummary.
  ///
  /// In en, this message translates to:
  /// **'Show what you play on Discord'**
  String get topicIntegrationsSummary;

  /// No description provided for @topicLyricsServices.
  ///
  /// In en, this message translates to:
  /// **'Lyrics services'**
  String get topicLyricsServices;

  /// No description provided for @topicPlaybackSummaryWeb.
  ///
  /// In en, this message translates to:
  /// **'Autoplay'**
  String get topicPlaybackSummaryWeb;

  /// No description provided for @topicIntegrationsSummaryWeb.
  ///
  /// In en, this message translates to:
  /// **'A Better Lyrics key for word-by-word lyrics'**
  String get topicIntegrationsSummaryWeb;

  /// No description provided for @settingsPower.
  ///
  /// In en, this message translates to:
  /// **'Performance & power'**
  String get settingsPower;

  /// No description provided for @listenTogether.
  ///
  /// In en, this message translates to:
  /// **'Listen together'**
  String get listenTogether;

  /// No description provided for @keyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get keyboardShortcuts;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @sectionPlayer.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get sectionPlayer;

  /// No description provided for @queue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue;

  /// No description provided for @lyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get lyrics;

  /// No description provided for @closePlayer.
  ///
  /// In en, this message translates to:
  /// **'Close player'**
  String get closePlayer;

  /// No description provided for @sectionSong.
  ///
  /// In en, this message translates to:
  /// **'Song'**
  String get sectionSong;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @addToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get addToPlaylist;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get downloaded;

  /// No description provided for @stopDownload.
  ///
  /// In en, this message translates to:
  /// **'Stop download'**
  String get stopDownload;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @playsOffline.
  ///
  /// In en, this message translates to:
  /// **'Plays offline'**
  String get playsOffline;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get downloading;

  /// No description provided for @sectionListen.
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get sectionListen;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @notchSleepAfterSong.
  ///
  /// In en, this message translates to:
  /// **'Sleep after this song'**
  String get notchSleepAfterSong;

  /// No description provided for @notchSleepAfterSongs.
  ///
  /// In en, this message translates to:
  /// **'Sleep after {count} songs'**
  String notchSleepAfterSongs(int count);

  /// No description provided for @notchSleepIn.
  ///
  /// In en, this message translates to:
  /// **'Sleep in {time}'**
  String notchSleepIn(String time);

  /// No description provided for @playOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Play on a device'**
  String get playOnDevice;

  /// No description provided for @playingOn.
  ///
  /// In en, this message translates to:
  /// **'Playing on {device}'**
  String playingOn(Object device);

  /// No description provided for @sectionSound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get sectionSound;

  /// No description provided for @equalizer.
  ///
  /// In en, this message translates to:
  /// **'Equalizer'**
  String get equalizer;

  /// No description provided for @signalPath.
  ///
  /// In en, this message translates to:
  /// **'Signal path'**
  String get signalPath;

  /// No description provided for @detailStats.
  ///
  /// In en, this message translates to:
  /// **'Detail stats'**
  String get detailStats;

  /// No description provided for @playNext.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get playNext;

  /// No description provided for @addToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get addToQueue;

  /// No description provided for @goToArtist.
  ///
  /// In en, this message translates to:
  /// **'Go to artist'**
  String get goToArtist;

  /// No description provided for @goToAlbum.
  ///
  /// In en, this message translates to:
  /// **'Go to album'**
  String get goToAlbum;

  /// No description provided for @removeFromThisPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove from this playlist'**
  String get removeFromThisPlaylist;

  /// No description provided for @addToLiked.
  ///
  /// In en, this message translates to:
  /// **'Add to Liked music'**
  String get addToLiked;

  /// No description provided for @removeFromLiked.
  ///
  /// In en, this message translates to:
  /// **'Remove from Liked music'**
  String get removeFromLiked;

  /// No description provided for @startRadio.
  ///
  /// In en, this message translates to:
  /// **'Start radio'**
  String get startRadio;

  /// No description provided for @radioFrom.
  ///
  /// In en, this message translates to:
  /// **'{title} radio'**
  String radioFrom(String title);

  /// No description provided for @downloadForOffline.
  ///
  /// In en, this message translates to:
  /// **'Download for offline'**
  String get downloadForOffline;

  /// No description provided for @downloadAs.
  ///
  /// In en, this message translates to:
  /// **'Download as…'**
  String get downloadAs;

  /// No description provided for @downloadWithMv.
  ///
  /// In en, this message translates to:
  /// **'Download with MV'**
  String get downloadWithMv;

  /// No description provided for @saveToDevice.
  ///
  /// In en, this message translates to:
  /// **'Save to device'**
  String get saveToDevice;

  /// No description provided for @savingToDevice.
  ///
  /// In en, this message translates to:
  /// **'{title} is downloading in your browser'**
  String savingToDevice(Object title);

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @editInfo.
  ///
  /// In en, this message translates to:
  /// **'Edit info'**
  String get editInfo;

  /// No description provided for @removeFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Remove from library'**
  String get removeFromLibrary;

  /// No description provided for @deleteDownload.
  ///
  /// In en, this message translates to:
  /// **'Delete download'**
  String get deleteDownload;

  /// No description provided for @deleteDownloadQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this download?'**
  String get deleteDownloadQuestion;

  /// No description provided for @deleteDownloadBody.
  ///
  /// In en, this message translates to:
  /// **'{title} is removed from your library and its file is deleted from this device.'**
  String deleteDownloadBody(String title);

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @downloadDeleted.
  ///
  /// In en, this message translates to:
  /// **'Download deleted'**
  String get downloadDeleted;

  /// No description provided for @convertToFlac.
  ///
  /// In en, this message translates to:
  /// **'Convert to FLAC'**
  String get convertToFlac;

  /// No description provided for @toastPlaysNext.
  ///
  /// In en, this message translates to:
  /// **'Plays next'**
  String get toastPlaysNext;

  /// No description provided for @toastAddedToQueue.
  ///
  /// In en, this message translates to:
  /// **'Added to queue'**
  String get toastAddedToQueue;

  /// No description provided for @toastRequestedNext.
  ///
  /// In en, this message translates to:
  /// **'Requested next song'**
  String get toastRequestedNext;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @enableShuffle.
  ///
  /// In en, this message translates to:
  /// **'Enable shuffle'**
  String get enableShuffle;

  /// No description provided for @disableShuffle.
  ///
  /// In en, this message translates to:
  /// **'Disable shuffle'**
  String get disableShuffle;

  /// No description provided for @enableRepeat.
  ///
  /// In en, this message translates to:
  /// **'Enable repeat'**
  String get enableRepeat;

  /// No description provided for @enableRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'Enable repeat one'**
  String get enableRepeatOne;

  /// No description provided for @disableRepeat.
  ///
  /// In en, this message translates to:
  /// **'Disable repeat'**
  String get disableRepeat;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @sleepTimerFades.
  ///
  /// In en, this message translates to:
  /// **'The music fades out, then stops'**
  String get sleepTimerFades;

  /// No description provided for @afterAWhile.
  ///
  /// In en, this message translates to:
  /// **'After a while'**
  String get afterAWhile;

  /// No description provided for @afterSongs.
  ///
  /// In en, this message translates to:
  /// **'After songs'**
  String get afterSongs;

  /// No description provided for @minutesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} minutes'**
  String minutesCount(int count);

  /// No description provided for @songsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} songs'**
  String songsCount(int count);

  /// No description provided for @endOfThisSong.
  ///
  /// In en, this message translates to:
  /// **'End of this song'**
  String get endOfThisSong;

  /// No description provided for @customTime.
  ///
  /// In en, this message translates to:
  /// **'Custom time'**
  String get customTime;

  /// No description provided for @add10Minutes.
  ///
  /// In en, this message translates to:
  /// **'Add 10 minutes'**
  String get add10Minutes;

  /// No description provided for @cancelTimer.
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get cancelTimer;

  /// No description provided for @stopsIn.
  ///
  /// In en, this message translates to:
  /// **'The music stops in {time}'**
  String stopsIn(Object time);

  /// No description provided for @stopsWhenSongEnds.
  ///
  /// In en, this message translates to:
  /// **'The music stops when this song ends'**
  String get stopsWhenSongEnds;

  /// No description provided for @stopsAfterOneMore.
  ///
  /// In en, this message translates to:
  /// **'The music stops after this song and one more'**
  String get stopsAfterOneMore;

  /// No description provided for @stopsAfterMore.
  ///
  /// In en, this message translates to:
  /// **'The music stops after this song and {count} more'**
  String stopsAfterMore(int count);

  /// No description provided for @settingsPowerSummaryTray.
  ///
  /// In en, this message translates to:
  /// **'Performance mode, keep screen awake, background playback and tray icon'**
  String get settingsPowerSummaryTray;

  /// No description provided for @settingsPowerSummary.
  ///
  /// In en, this message translates to:
  /// **'Performance mode, keep screen awake and background playback'**
  String get settingsPowerSummary;

  /// No description provided for @listenTogetherSummary.
  ///
  /// In en, this message translates to:
  /// **'Host a session or join friends and manage sharing permissions'**
  String get listenTogetherSummary;

  /// No description provided for @keyboardShortcutsSummary.
  ///
  /// In en, this message translates to:
  /// **'Customize in-app shortcuts and desktop global hotkeys'**
  String get keyboardShortcutsSummary;

  /// No description provided for @aboutSummary.
  ///
  /// In en, this message translates to:
  /// **'Version, what\'s new, reporting a problem, licences'**
  String get aboutSummary;

  /// No description provided for @addToHostQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to {host}\'s queue'**
  String addToHostQueue(Object host);

  /// No description provided for @theHost.
  ///
  /// In en, this message translates to:
  /// **'the host'**
  String get theHost;

  /// No description provided for @goToNamedArtist.
  ///
  /// In en, this message translates to:
  /// **'Go to {artist}'**
  String goToNamedArtist(Object artist);

  /// No description provided for @aboutTheArtist.
  ///
  /// In en, this message translates to:
  /// **'About the artist'**
  String get aboutTheArtist;

  /// No description provided for @follow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get follow;

  /// No description provided for @following.
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get following;

  /// No description provided for @showMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @tempoPitch.
  ///
  /// In en, this message translates to:
  /// **'Tempo & pitch'**
  String get tempoPitch;

  /// No description provided for @tempo.
  ///
  /// In en, this message translates to:
  /// **'Tempo'**
  String get tempo;

  /// No description provided for @pitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get pitch;

  /// No description provided for @semitones.
  ///
  /// In en, this message translates to:
  /// **'{count} semitones'**
  String semitones(int count);

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @asRecorded.
  ///
  /// In en, this message translates to:
  /// **'As recorded'**
  String get asRecorded;

  /// No description provided for @tempoPitchOff.
  ///
  /// In en, this message translates to:
  /// **'Off while bit-perfect mode is on or listening together'**
  String get tempoPitchOff;

  /// No description provided for @greetingNight.
  ///
  /// In en, this message translates to:
  /// **'Good night'**
  String get greetingNight;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @restoringBackup.
  ///
  /// In en, this message translates to:
  /// **'Restoring the backup…'**
  String get restoringBackup;

  /// No description provided for @savingBackup.
  ///
  /// In en, this message translates to:
  /// **'Saving the backup: settings, playlists and history…'**
  String get savingBackup;

  /// No description provided for @howBackup3.
  ///
  /// In en, this message translates to:
  /// **'Riflay closes; open it again and your settings, playlists and history are back.'**
  String get howBackup3;

  /// No description provided for @howBackup2.
  ///
  /// In en, this message translates to:
  /// **'On a new device, or after reinstalling, choose Restore a backup and pick that file.'**
  String get howBackup2;

  /// No description provided for @howBackup1.
  ///
  /// In en, this message translates to:
  /// **'Save a backup, and keep the file somewhere safe: cloud storage, a USB drive or another computer.'**
  String get howBackup1;

  /// No description provided for @howFolder3.
  ///
  /// In en, this message translates to:
  /// **'With Keep the library up to date on, songs you put there later are added too.'**
  String get howFolder3;

  /// No description provided for @howFolder2.
  ///
  /// In en, this message translates to:
  /// **'Riflay adds the songs in it to your Library, ready to play offline.'**
  String get howFolder2;

  /// No description provided for @howFolder1.
  ///
  /// In en, this message translates to:
  /// **'Choose Add a folder and pick the folder your music is in.'**
  String get howFolder1;

  /// No description provided for @howImport3.
  ///
  /// In en, this message translates to:
  /// **'Riflay finds each song and puts the playlist in your Library. Changed your mind? Undo this import takes it back.'**
  String get howImport3;

  /// No description provided for @howImport2.
  ///
  /// In en, this message translates to:
  /// **'Paste it in the box above and press Import.'**
  String get howImport2;

  /// No description provided for @howImport1.
  ///
  /// In en, this message translates to:
  /// **'Copy the playlist\'s link in the app or site it\'s on (Spotify, Apple Music, Deezer, TIDAL or NetEase Cloud Music), or pick an M3U file.'**
  String get howImport1;

  /// No description provided for @howItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get howItWorks;

  /// No description provided for @commandLineSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Control Riflay from a terminal with riflay-cli, or play in one with riflay-tui. Run riflay-cli --help to see the commands.'**
  String get commandLineSubtitle;

  /// No description provided for @commandLine.
  ///
  /// In en, this message translates to:
  /// **'Command line'**
  String get commandLine;

  /// No description provided for @homeIntro.
  ///
  /// In en, this message translates to:
  /// **'Your songs and YouTube Music in one place. Add music from this device, search, or sign in to start.'**
  String get homeIntro;

  /// No description provided for @allSongs.
  ///
  /// In en, this message translates to:
  /// **'All Songs'**
  String get allSongs;

  /// No description provided for @likedMusic.
  ///
  /// In en, this message translates to:
  /// **'Liked music'**
  String get likedMusic;

  /// No description provided for @recentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Recently played'**
  String get recentlyPlayed;

  /// No description provided for @removeFromRecentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Remove from Recently played'**
  String get removeFromRecentlyPlayed;

  /// No description provided for @yourPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Your playlists'**
  String get yourPlaylists;

  /// No description provided for @yourAlbums.
  ///
  /// In en, this message translates to:
  /// **'Your albums'**
  String get yourAlbums;

  /// No description provided for @yourArtists.
  ///
  /// In en, this message translates to:
  /// **'Your artists'**
  String get yourArtists;

  /// No description provided for @artists.
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get artists;

  /// No description provided for @artist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get artist;

  /// No description provided for @albums.
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get albums;

  /// No description provided for @album.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get album;

  /// No description provided for @playlists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get playlists;

  /// No description provided for @playlist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get playlist;

  /// No description provided for @local.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get local;

  /// No description provided for @folder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folder;

  /// No description provided for @localEmpty.
  ///
  /// In en, this message translates to:
  /// **'Music folders you add and songs you download show up here.'**
  String get localEmpty;

  /// No description provided for @smartPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Smart playlist'**
  String get smartPlaylist;

  /// No description provided for @recentlyAdded.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get recentlyAdded;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @addMusicOffline.
  ///
  /// In en, this message translates to:
  /// **'Add music from this device to play it offline.'**
  String get addMusicOffline;

  /// No description provided for @addSongs.
  ///
  /// In en, this message translates to:
  /// **'Add songs'**
  String get addSongs;

  /// No description provided for @addFolder.
  ///
  /// In en, this message translates to:
  /// **'Add a folder'**
  String get addFolder;

  /// No description provided for @addMusic.
  ///
  /// In en, this message translates to:
  /// **'Add music'**
  String get addMusic;

  /// No description provided for @addFiles.
  ///
  /// In en, this message translates to:
  /// **'Add files'**
  String get addFiles;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @importFromYouTube.
  ///
  /// In en, this message translates to:
  /// **'Import from YouTube'**
  String get importFromYouTube;

  /// No description provided for @fromYouTube.
  ///
  /// In en, this message translates to:
  /// **'From YouTube'**
  String get fromYouTube;

  /// No description provided for @noMusicYet.
  ///
  /// In en, this message translates to:
  /// **'No music yet'**
  String get noMusicYet;

  /// No description provided for @noMusicYetBody.
  ///
  /// In en, this message translates to:
  /// **'Add audio files from this device. Albums, artists and cover art come from the files\' tags.'**
  String get noMusicYetBody;

  /// No description provided for @newPlaylist.
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get newPlaylist;

  /// No description provided for @newPlaylistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Mix your own songs and YouTube Music'**
  String get newPlaylistSubtitle;

  /// No description provided for @yourListeningStats.
  ///
  /// In en, this message translates to:
  /// **'Your listening stats'**
  String get yourListeningStats;

  /// No description provided for @yourListeningStatsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Top songs, artists and albums'**
  String get yourListeningStatsSubtitle;

  /// No description provided for @yourYouTubeMusic.
  ///
  /// In en, this message translates to:
  /// **'Your YouTube Music'**
  String get yourYouTubeMusic;

  /// No description provided for @yourYouTubeMusicBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in to see your liked songs and playlists here.'**
  String get yourYouTubeMusicBody;

  /// No description provided for @signInWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google'**
  String get signInWithGoogle;

  /// No description provided for @musicOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Music on this device'**
  String get musicOnDevice;

  /// No description provided for @musicOnDeviceBody.
  ///
  /// In en, this message translates to:
  /// **'Add audio files to play them offline.'**
  String get musicOnDeviceBody;

  /// No description provided for @joinSharedPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Join a shared playlist'**
  String get joinSharedPlaylist;

  /// No description provided for @importPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Import a playlist'**
  String get importPlaylist;

  /// No description provided for @spotifyLibrary.
  ///
  /// In en, this message translates to:
  /// **'Spotify library'**
  String get spotifyLibrary;

  /// No description provided for @libraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add songs or a playlist to start your library.'**
  String get libraryEmpty;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @songs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get songs;

  /// No description provided for @videos.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get videos;

  /// No description provided for @searchIntro.
  ///
  /// In en, this message translates to:
  /// **'Searches your own music and {source} together. Songs with a service icon stream online; the rest play offline.'**
  String searchIntro(String source);

  /// No description provided for @browseArtists.
  ///
  /// In en, this message translates to:
  /// **'Browse artists'**
  String get browseArtists;

  /// No description provided for @inYourLibrary.
  ///
  /// In en, this message translates to:
  /// **'In your library'**
  String get inYourLibrary;

  /// No description provided for @fromTheLyrics.
  ///
  /// In en, this message translates to:
  /// **'From the lyrics'**
  String get fromTheLyrics;

  /// No description provided for @writtenBy.
  ///
  /// In en, this message translates to:
  /// **'Written by {names}'**
  String writtenBy(String names);

  /// No description provided for @fromMusixmatch.
  ///
  /// In en, this message translates to:
  /// **'From Musixmatch'**
  String get fromMusixmatch;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'What do you want to play?'**
  String get searchHint;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @recentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recentSearches;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @clearFinished.
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get clearFinished;

  /// No description provided for @nothingDownloading.
  ///
  /// In en, this message translates to:
  /// **'Nothing downloading. Paste a YouTube video or playlist link to add its audio to your library.'**
  String get nothingDownloading;

  /// No description provided for @downloadsUse.
  ///
  /// In en, this message translates to:
  /// **'Downloads use {size}'**
  String downloadsUse(Object size);

  /// No description provided for @missingFiles.
  ///
  /// In en, this message translates to:
  /// **'Missing files'**
  String get missingFiles;

  /// No description provided for @downloadAllAgain.
  ///
  /// In en, this message translates to:
  /// **'Download all again'**
  String get downloadAllAgain;

  /// No description provided for @removeAllFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Remove all from library'**
  String get removeAllFromLibrary;

  /// No description provided for @missingFilesBody.
  ///
  /// In en, this message translates to:
  /// **'These songs are in your library, but their files aren\'t on this device any more.'**
  String get missingFilesBody;

  /// No description provided for @downloadAgain.
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get downloadAgain;

  /// No description provided for @waiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting…'**
  String get waiting;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get preparing;

  /// No description provided for @bytesOf.
  ///
  /// In en, this message translates to:
  /// **'{received} of {total}'**
  String bytesOf(Object received, Object total);

  /// No description provided for @addedToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Added to library'**
  String get addedToLibrary;

  /// No description provided for @failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get failed;

  /// No description provided for @cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get cancelled;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @downloadingCount.
  ///
  /// In en, this message translates to:
  /// **'Downloading {count}'**
  String downloadingCount(int count);

  /// No description provided for @saveAsPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Save as playlist'**
  String get saveAsPlaylist;

  /// No description provided for @queueEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing playing yet. Pick an album, artist or song to fill the queue.'**
  String get queueEmpty;

  /// No description provided for @nowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get nowPlaying;

  /// No description provided for @nowPlayingTitle.
  ///
  /// In en, this message translates to:
  /// **'Now Playing'**
  String get nowPlayingTitle;

  /// No description provided for @nextUp.
  ///
  /// In en, this message translates to:
  /// **'Next up'**
  String get nextUp;

  /// No description provided for @nextFrom.
  ///
  /// In en, this message translates to:
  /// **'Next from: {source}'**
  String nextFrom(Object source);

  /// No description provided for @autoplay.
  ///
  /// In en, this message translates to:
  /// **'Autoplay'**
  String get autoplay;

  /// No description provided for @autoplaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'When the queue ends, keep playing similar songs from YouTube Music'**
  String get autoplaySubtitle;

  /// No description provided for @autoplaySimilar.
  ///
  /// In en, this message translates to:
  /// **'Autoplay: similar to what you\'re playing'**
  String get autoplaySimilar;

  /// No description provided for @removeFromQueue.
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get removeFromQueue;

  /// No description provided for @dragToMove.
  ///
  /// In en, this message translates to:
  /// **'Drag to move'**
  String get dragToMove;

  /// No description provided for @shufflePlay.
  ///
  /// In en, this message translates to:
  /// **'Shuffle play'**
  String get shufflePlay;

  /// No description provided for @addAllToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add all songs to playlist'**
  String get addAllToPlaylist;

  /// No description provided for @select.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get select;

  /// No description provided for @unselect.
  ///
  /// In en, this message translates to:
  /// **'Unselect'**
  String get unselect;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @cancelSelection.
  ///
  /// In en, this message translates to:
  /// **'Cancel selection'**
  String get cancelSelection;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @playlistOnRiflay.
  ///
  /// In en, this message translates to:
  /// **'Riflay • {count} songs'**
  String playlistOnRiflay(int count);

  /// No description provided for @playlistOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music • {count} songs'**
  String playlistOnYoutubeMusic(int count);

  /// No description provided for @addedTo.
  ///
  /// In en, this message translates to:
  /// **'Added to {name}'**
  String addedTo(String name);

  /// No description provided for @addedSongsTo.
  ///
  /// In en, this message translates to:
  /// **'Added {count} songs to {name}'**
  String addedSongsTo(int count, String name);

  /// No description provided for @alreadyIn.
  ///
  /// In en, this message translates to:
  /// **'Already in {name}'**
  String alreadyIn(String name);

  /// No description provided for @notOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'This song isn\'t on YouTube Music'**
  String get notOnYoutubeMusic;

  /// No description provided for @noneOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'None of these songs are on YouTube Music'**
  String get noneOnYoutubeMusic;

  /// No description provided for @skippedNotOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'{count} not on YouTube Music, skipped'**
  String skippedNotOnYoutubeMusic(int count);

  /// No description provided for @addAllToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add all to queue'**
  String get addAllToQueue;

  /// No description provided for @downloadAllOffline.
  ///
  /// In en, this message translates to:
  /// **'Download all for offline'**
  String get downloadAllOffline;

  /// No description provided for @alreadyDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Already downloaded'**
  String get alreadyDownloaded;

  /// No description provided for @downloadingSongs.
  ///
  /// In en, this message translates to:
  /// **'Downloading {count} songs…'**
  String downloadingSongs(int count);

  /// No description provided for @disc.
  ///
  /// In en, this message translates to:
  /// **'Disc {number}'**
  String disc(Object number);

  /// No description provided for @removedFrom.
  ///
  /// In en, this message translates to:
  /// **'Removed from {playlist}'**
  String removedFrom(Object playlist);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get title;

  /// No description provided for @editPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Edit playlist'**
  String get editPlaylist;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @convertAllToFlac.
  ///
  /// In en, this message translates to:
  /// **'Convert all to FLAC'**
  String get convertAllToFlac;

  /// No description provided for @deletePlaylistQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete playlist?'**
  String get deletePlaylistQuestion;

  /// No description provided for @deletePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Delete playlist'**
  String get deletePlaylist;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @playingFromCaps.
  ///
  /// In en, this message translates to:
  /// **'PLAYING FROM'**
  String get playingFromCaps;

  /// No description provided for @yourLibrarySource.
  ///
  /// In en, this message translates to:
  /// **'Your library'**
  String get yourLibrarySource;

  /// No description provided for @yourLibraryInline.
  ///
  /// In en, this message translates to:
  /// **'your library'**
  String get yourLibraryInline;

  /// No description provided for @playingFrom.
  ///
  /// In en, this message translates to:
  /// **'Playing from {source}'**
  String playingFrom(Object source);

  /// No description provided for @nothingPlaying.
  ///
  /// In en, this message translates to:
  /// **'Nothing playing'**
  String get nothingPlaying;

  /// No description provided for @quieter.
  ///
  /// In en, this message translates to:
  /// **'Quieter'**
  String get quieter;

  /// No description provided for @louder.
  ///
  /// In en, this message translates to:
  /// **'Louder'**
  String get louder;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @songNameCopied.
  ///
  /// In en, this message translates to:
  /// **'Song name copied'**
  String get songNameCopied;

  /// No description provided for @sleepTimerWith.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer: {time}'**
  String sleepTimerWith(Object time);

  /// No description provided for @volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// No description provided for @speaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get speaker;

  /// No description provided for @expandedPlayer.
  ///
  /// In en, this message translates to:
  /// **'Expanded player'**
  String get expandedPlayer;

  /// No description provided for @closeExpandedPlayer.
  ///
  /// In en, this message translates to:
  /// **'Close expanded player'**
  String get closeExpandedPlayer;

  /// No description provided for @hideLyrics.
  ///
  /// In en, this message translates to:
  /// **'Hide lyrics'**
  String get hideLyrics;

  /// No description provided for @nowPlayingView.
  ///
  /// In en, this message translates to:
  /// **'Now playing view'**
  String get nowPlayingView;

  /// No description provided for @hideNowPlayingView.
  ///
  /// In en, this message translates to:
  /// **'Hide now playing view'**
  String get hideNowPlayingView;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// No description provided for @miniPlayer.
  ///
  /// In en, this message translates to:
  /// **'Mini player'**
  String get miniPlayer;

  /// No description provided for @fullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get fullScreen;

  /// No description provided for @exitFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get exitFullScreen;

  /// No description provided for @watchVideo.
  ///
  /// In en, this message translates to:
  /// **'Watch full screen'**
  String get watchVideo;

  /// No description provided for @showLyrics.
  ///
  /// In en, this message translates to:
  /// **'Show lyrics'**
  String get showLyrics;

  /// No description provided for @sidePanelEmpty.
  ///
  /// In en, this message translates to:
  /// **'Play something and it will show up here.'**
  String get sidePanelEmpty;

  /// No description provided for @nextInQueue.
  ///
  /// In en, this message translates to:
  /// **'Next in queue'**
  String get nextInQueue;

  /// No description provided for @openQueue.
  ///
  /// In en, this message translates to:
  /// **'Open queue'**
  String get openQueue;

  /// No description provided for @nothingAfterThisSong.
  ///
  /// In en, this message translates to:
  /// **'Nothing after this song'**
  String get nothingAfterThisSong;

  /// No description provided for @lyricsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load lyrics. Check your internet connection.'**
  String get lyricsLoadFailed;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @lyricsInstrumental.
  ///
  /// In en, this message translates to:
  /// **'This song is instrumental. Enjoy the music.'**
  String get lyricsInstrumental;

  /// No description provided for @noLyricsFound.
  ///
  /// In en, this message translates to:
  /// **'No lyrics found for this song.'**
  String get noLyricsFound;

  /// No description provided for @useMyLyricsFile.
  ///
  /// In en, this message translates to:
  /// **'Use my lyrics file'**
  String get useMyLyricsFile;

  /// No description provided for @loadingLyrics.
  ///
  /// In en, this message translates to:
  /// **'Loading lyrics'**
  String get loadingLyrics;

  /// No description provided for @lyricsFrom.
  ///
  /// In en, this message translates to:
  /// **'Lyrics from {source}'**
  String lyricsFrom(Object source);

  /// No description provided for @lyricsUntimed.
  ///
  /// In en, this message translates to:
  /// **'These lyrics don\'t follow the song.'**
  String get lyricsUntimed;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @playToSeeLyrics.
  ///
  /// In en, this message translates to:
  /// **'Play a song to see its lyrics here.'**
  String get playToSeeLyrics;

  /// No description provided for @directUsbFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct USB couldn\'t run, so songs play through Android. Turn it on to try again.'**
  String get directUsbFailed;

  /// No description provided for @directUsbClosedWhileStarting.
  ///
  /// In en, this message translates to:
  /// **'Direct USB was turned off because Riflay closed while starting it. Turn it on to try again.'**
  String get directUsbClosedWhileStarting;

  /// No description provided for @directUsbBeta.
  ///
  /// In en, this message translates to:
  /// **'Direct USB (beta)'**
  String get directUsbBeta;

  /// No description provided for @directUsbBetaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Offers Direct USB below: Riflay plays straight to your USB DAC, past Android. Experimental.'**
  String get directUsbBetaSubtitle;

  /// No description provided for @directUsbWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn on Direct USB?'**
  String get directUsbWarningTitle;

  /// No description provided for @directUsbWarningBody.
  ///
  /// In en, this message translates to:
  /// **'Direct USB is experimental. It may freeze or close Riflay, and it may not work with every phone or DAC. Your DAC can get the sound at full volume, so turn your DAC\'s volume down and take your earphones out before you play. Turning it off goes back to normal output.'**
  String get directUsbWarningBody;

  /// No description provided for @directUsbWarningConfirm.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get directUsbWarningConfirm;

  /// No description provided for @linkNotYoutube.
  ///
  /// In en, this message translates to:
  /// **'There\'s no YouTube link in what was shared.'**
  String get linkNotYoutube;

  /// No description provided for @linkOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening the link…'**
  String get linkOpening;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open that link. It may be private, removed or region-locked.'**
  String get linkFailed;

  /// No description provided for @streakTitle.
  ///
  /// In en, this message translates to:
  /// **'Listening streak'**
  String get streakTitle;

  /// No description provided for @streakDays.
  ///
  /// In en, this message translates to:
  /// **'{count}-day streak'**
  String streakDays(int count);

  /// No description provided for @streakTooltip.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Listening streak: 1 day} other{Listening streak: {count} days}}'**
  String streakTooltip(int count);

  /// No description provided for @streakSafe.
  ///
  /// In en, this message translates to:
  /// **'You\'ve listened today. See you tomorrow!'**
  String get streakSafe;

  /// No description provided for @streakKeepGoing.
  ///
  /// In en, this message translates to:
  /// **'Play a song today to keep your streak'**
  String get streakKeepGoing;

  /// No description provided for @streakStart.
  ///
  /// In en, this message translates to:
  /// **'Play a song to start a streak'**
  String get streakStart;

  /// No description provided for @streakLongest.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Longest: 1 day} other{Longest: {count} days}}'**
  String streakLongest(int count);

  /// No description provided for @streakToNext.
  ///
  /// In en, this message translates to:
  /// **'{count} more days to the {flame}'**
  String streakToNext(int count, Object flame);

  /// No description provided for @streakTop.
  ///
  /// In en, this message translates to:
  /// **'The highest flame there is'**
  String get streakTop;

  /// No description provided for @flameRed.
  ///
  /// In en, this message translates to:
  /// **'red flame'**
  String get flameRed;

  /// No description provided for @flameGold.
  ///
  /// In en, this message translates to:
  /// **'gold flame'**
  String get flameGold;

  /// No description provided for @flameBlue.
  ///
  /// In en, this message translates to:
  /// **'blue flame'**
  String get flameBlue;

  /// No description provided for @flamePurple.
  ///
  /// In en, this message translates to:
  /// **'purple flame'**
  String get flamePurple;

  /// No description provided for @flameRainbow.
  ///
  /// In en, this message translates to:
  /// **'rainbow flame'**
  String get flameRainbow;

  /// No description provided for @streakRule.
  ///
  /// In en, this message translates to:
  /// **'A day counts once you play a song for 30 seconds or more. Your history stays on this device.'**
  String get streakRule;

  /// No description provided for @songsLeft.
  ///
  /// In en, this message translates to:
  /// **'{count} songs left'**
  String songsLeft(int count);

  /// No description provided for @songEndShort.
  ///
  /// In en, this message translates to:
  /// **'Song end'**
  String get songEndShort;

  /// No description provided for @endOfSong.
  ///
  /// In en, this message translates to:
  /// **'End of song'**
  String get endOfSong;

  /// No description provided for @hours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hours;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get minutes;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @thisPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get thisPhone;

  /// No description provided for @thisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get thisComputer;

  /// No description provided for @playOn.
  ///
  /// In en, this message translates to:
  /// **'Play on'**
  String get playOn;

  /// No description provided for @lookingForDevices.
  ///
  /// In en, this message translates to:
  /// **'Looking for TVs and speakers…'**
  String get lookingForDevices;

  /// No description provided for @noDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No TVs or speakers found. They need to be on and on the same Wi-Fi.'**
  String get noDevicesFound;

  /// No description provided for @castWorksWith.
  ///
  /// In en, this message translates to:
  /// **'Works with TVs, speakers and receivers that support DLNA or AirPlay.'**
  String get castWorksWith;

  /// No description provided for @searchAgain.
  ///
  /// In en, this message translates to:
  /// **'Search again'**
  String get searchAgain;

  /// No description provided for @discordSongCover.
  ///
  /// In en, this message translates to:
  /// **'Song cover'**
  String get discordSongCover;

  /// No description provided for @discordTime.
  ///
  /// In en, this message translates to:
  /// **'Time played and left'**
  String get discordTime;

  /// No description provided for @discordSongInList.
  ///
  /// In en, this message translates to:
  /// **'Song title in the member list'**
  String get discordSongInList;

  /// No description provided for @discordListenButton.
  ///
  /// In en, this message translates to:
  /// **'\"Listen on YouTube Music\" button'**
  String get discordListenButton;

  /// No description provided for @discordWhilePaused.
  ///
  /// In en, this message translates to:
  /// **'Keep showing while paused'**
  String get discordWhilePaused;

  /// No description provided for @discordShowQuality.
  ///
  /// In en, this message translates to:
  /// **'Show the sound quality (FLAC 24/96, Opus 160 kbps)'**
  String get discordShowQuality;

  /// No description provided for @discordShowWhenIdle.
  ///
  /// In en, this message translates to:
  /// **'Show while browsing or idle'**
  String get discordShowWhenIdle;

  /// No description provided for @discordBrowsingMusic.
  ///
  /// In en, this message translates to:
  /// **'Browsing music'**
  String get discordBrowsingMusic;

  /// No description provided for @discordBrowsingLibrary.
  ///
  /// In en, this message translates to:
  /// **'Exploring library'**
  String get discordBrowsingLibrary;

  /// No description provided for @discordSearchingMusic.
  ///
  /// In en, this message translates to:
  /// **'Searching for music'**
  String get discordSearchingMusic;

  /// No description provided for @discordBrowsingDownloads.
  ///
  /// In en, this message translates to:
  /// **'Viewing downloads'**
  String get discordBrowsingDownloads;

  /// No description provided for @discordViewingQueue.
  ///
  /// In en, this message translates to:
  /// **'Viewing queue'**
  String get discordViewingQueue;

  /// No description provided for @discordViewingLyrics.
  ///
  /// In en, this message translates to:
  /// **'Viewing lyrics'**
  String get discordViewingLyrics;

  /// No description provided for @discordInSettings.
  ///
  /// In en, this message translates to:
  /// **'In settings'**
  String get discordInSettings;

  /// No description provided for @discordListeningTogether.
  ///
  /// In en, this message translates to:
  /// **'Listening together'**
  String get discordListeningTogether;

  /// No description provided for @discordViewingStats.
  ///
  /// In en, this message translates to:
  /// **'Viewing music stats'**
  String get discordViewingStats;

  /// No description provided for @shareLyrics.
  ///
  /// In en, this message translates to:
  /// **'Share lyrics'**
  String get shareLyrics;

  /// No description provided for @shareMoment.
  ///
  /// In en, this message translates to:
  /// **'Share this moment'**
  String get shareMoment;

  /// No description provided for @lyricCardPick.
  ///
  /// In en, this message translates to:
  /// **'Pick up to {count} lines for the card'**
  String lyricCardPick(int count);

  /// No description provided for @lyricCardStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get lyricCardStyle;

  /// No description provided for @lyricCardSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get lyricCardSize;

  /// No description provided for @lyricCardFont.
  ///
  /// In en, this message translates to:
  /// **'Typeface'**
  String get lyricCardFont;

  /// No description provided for @lyricSizeStory.
  ///
  /// In en, this message translates to:
  /// **'Story 9:16'**
  String get lyricSizeStory;

  /// No description provided for @lyricSizeSquare.
  ///
  /// In en, this message translates to:
  /// **'Square 1:1'**
  String get lyricSizeSquare;

  /// No description provided for @lyricSizePortrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait 4:5'**
  String get lyricSizePortrait;

  /// No description provided for @lyricSizeLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape 16:9'**
  String get lyricSizeLandscape;

  /// No description provided for @lyricStyleWrap.
  ///
  /// In en, this message translates to:
  /// **'Wrap'**
  String get lyricStyleWrap;

  /// No description provided for @lyricStyleBlur.
  ///
  /// In en, this message translates to:
  /// **'Blurred cover'**
  String get lyricStyleBlur;

  /// No description provided for @lyricStyleGradient.
  ///
  /// In en, this message translates to:
  /// **'Gradient'**
  String get lyricStyleGradient;

  /// No description provided for @lyricStyleMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get lyricStyleMinimal;

  /// No description provided for @lyricStyleBlock.
  ///
  /// In en, this message translates to:
  /// **'Colour block'**
  String get lyricStyleBlock;

  /// No description provided for @lyricStylePolaroid.
  ///
  /// In en, this message translates to:
  /// **'Polaroid'**
  String get lyricStylePolaroid;

  /// No description provided for @lyricStyleCassette.
  ///
  /// In en, this message translates to:
  /// **'Cassette'**
  String get lyricStyleCassette;

  /// No description provided for @lyricStylePoster.
  ///
  /// In en, this message translates to:
  /// **'Big type'**
  String get lyricStylePoster;

  /// No description provided for @lyricFontApp.
  ///
  /// In en, this message translates to:
  /// **'App font'**
  String get lyricFontApp;

  /// No description provided for @lyricFontSerif.
  ///
  /// In en, this message translates to:
  /// **'Serif'**
  String get lyricFontSerif;

  /// No description provided for @lyricFontMono.
  ///
  /// In en, this message translates to:
  /// **'Typewriter'**
  String get lyricFontMono;

  /// No description provided for @alignStart.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get alignStart;

  /// No description provided for @alignCenter.
  ///
  /// In en, this message translates to:
  /// **'Centre'**
  String get alignCenter;

  /// No description provided for @alignEnd.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get alignEnd;

  /// No description provided for @lyricShowCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get lyricShowCover;

  /// No description provided for @lyricShowTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get lyricShowTitle;

  /// No description provided for @lyricShowArtist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get lyricShowArtist;

  /// No description provided for @saveVideo.
  ///
  /// In en, this message translates to:
  /// **'Save video'**
  String get saveVideo;

  /// No description provided for @lyricVideoMaking.
  ///
  /// In en, this message translates to:
  /// **'Making video…'**
  String get lyricVideoMaking;

  /// No description provided for @lyricVideoNoAudio.
  ///
  /// In en, this message translates to:
  /// **'This song\'s audio isn\'t on this device. Download it first to make a video.'**
  String get lyricVideoNoAudio;

  /// No description provided for @lyricVideoFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the video'**
  String get lyricVideoFailed;

  /// No description provided for @lyricCardCaption.
  ///
  /// In en, this message translates to:
  /// **'“{lines}” — {title} by {artist}, on Riflay'**
  String lyricCardCaption(String lines, String title, String artist);

  /// No description provided for @videoQualityLower.
  ///
  /// In en, this message translates to:
  /// **'Resolution adjusted to your network ({height})'**
  String videoQualityLower(String height);

  /// No description provided for @videoQualityHigher.
  ///
  /// In en, this message translates to:
  /// **'Back up to {height}: your network keeps up'**
  String videoQualityHigher(String height);

  /// No description provided for @videoQuality.
  ///
  /// In en, this message translates to:
  /// **'Video quality'**
  String get videoQuality;

  /// No description provided for @videoQualitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Auto picks what this device and your connection handle. A set resolution stays, even when the connection is slow.'**
  String get videoQualitySubtitle;

  /// No description provided for @videoQualityAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get videoQualityAuto;

  /// No description provided for @videoQualityAutoNow.
  ///
  /// In en, this message translates to:
  /// **'Auto ({height})'**
  String videoQualityAutoNow(String height);

  /// No description provided for @showBluetoothCodec.
  ///
  /// In en, this message translates to:
  /// **'Show the Bluetooth codec'**
  String get showBluetoothCodec;

  /// No description provided for @previewYourSong.
  ///
  /// In en, this message translates to:
  /// **'Your song'**
  String get previewYourSong;

  /// No description provided for @previewItsArtist.
  ///
  /// In en, this message translates to:
  /// **'Its artist'**
  String get previewItsArtist;

  /// No description provided for @discordListeningTo.
  ///
  /// In en, this message translates to:
  /// **'Listening to'**
  String get discordListeningTo;

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// No description provided for @playerPresets.
  ///
  /// In en, this message translates to:
  /// **'Player presets'**
  String get playerPresets;

  /// No description provided for @presetsCustomMix.
  ///
  /// In en, this message translates to:
  /// **'Your settings are a custom mix'**
  String get presetsCustomMix;

  /// No description provided for @presetsMatch.
  ///
  /// In en, this message translates to:
  /// **'Your settings match {preset}'**
  String presetsMatch(String preset);

  /// No description provided for @applyPresetQuestion.
  ///
  /// In en, this message translates to:
  /// **'Apply {preset}?'**
  String applyPresetQuestion(String preset);

  /// No description provided for @applyPresetBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{This changes 1 player setting. You can still change each one after.} other{This changes {count} player settings. You can still change each one after.}}'**
  String applyPresetBody(int count);

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @inUse.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get inUse;

  /// No description provided for @tapToApply.
  ///
  /// In en, this message translates to:
  /// **'Tap to apply'**
  String get tapToApply;

  /// No description provided for @presetCustomNote.
  ///
  /// In en, this message translates to:
  /// **'Your own preset'**
  String get presetCustomNote;

  /// No description provided for @yourPresets.
  ///
  /// In en, this message translates to:
  /// **'Your presets'**
  String get yourPresets;

  /// No description provided for @riflayPresets.
  ///
  /// In en, this message translates to:
  /// **'Riflay presets'**
  String get riflayPresets;

  /// No description provided for @saveAsPreset.
  ///
  /// In en, this message translates to:
  /// **'Save this look as a preset'**
  String get saveAsPreset;

  /// No description provided for @saveAsPresetBody.
  ///
  /// In en, this message translates to:
  /// **'Keeps the player as it is set up now, to put back in one tap.'**
  String get saveAsPresetBody;

  /// No description provided for @presetName.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get presetName;

  /// No description provided for @presetNameBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Riflay already has a preset with this name'**
  String get presetNameBuiltIn;

  /// No description provided for @presetNameReplaces.
  ///
  /// In en, this message translates to:
  /// **'Replaces your preset with this name'**
  String get presetNameReplaces;

  /// No description provided for @presetNameTaken.
  ///
  /// In en, this message translates to:
  /// **'You already have a preset with this name'**
  String get presetNameTaken;

  /// No description provided for @renamePreset.
  ///
  /// In en, this message translates to:
  /// **'Rename preset'**
  String get renamePreset;

  /// No description provided for @updatePresetToCurrent.
  ///
  /// In en, this message translates to:
  /// **'Save this look into it'**
  String get updatePresetToCurrent;

  /// No description provided for @deletePresetQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete {preset}?'**
  String deletePresetQuestion(String preset);

  /// No description provided for @deletePresetBody.
  ///
  /// In en, this message translates to:
  /// **'Your player stays as it is; only the preset goes.'**
  String get deletePresetBody;

  /// No description provided for @presetSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved {preset}'**
  String presetSaved(String preset);

  /// No description provided for @autoplayKeepGoing.
  ///
  /// In en, this message translates to:
  /// **'When the queue ends, keep going with similar songs'**
  String get autoplayKeepGoing;

  /// No description provided for @autoplaySkipRates.
  ///
  /// In en, this message translates to:
  /// **'Skipped: {riflay}% in Riflay\'s order ({riflaySongs} songs), {youtube}% in YouTube Music\'s ({youtubeSongs} songs)'**
  String autoplaySkipRates(int riflay, int riflaySongs, int youtube, int youtubeSongs);

  /// No description provided for @gaplessPlayback.
  ///
  /// In en, this message translates to:
  /// **'Gapless playback'**
  String get gaplessPlayback;

  /// No description provided for @gaplessPlaybackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Songs play back to back without an added gap. Find the fade between songs below.'**
  String get gaplessPlaybackSubtitle;

  /// No description provided for @skipInstrumentals.
  ///
  /// In en, this message translates to:
  /// **'Skip instrumental versions'**
  String get skipInstrumentals;

  /// No description provided for @skipInstrumentalsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Passes over songs with “instrumental” in the title. Ones you pick yourself still play'**
  String get skipInstrumentalsSubtitle;

  /// No description provided for @skipSilence.
  ///
  /// In en, this message translates to:
  /// **'Skip silence'**
  String get skipSilence;

  /// No description provided for @offWhileBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Off while bit-perfect mode is on'**
  String get offWhileBitPerfect;

  /// No description provided for @skipSilenceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shortens silent parts of a track while keeping quiet music intact'**
  String get skipSilenceSubtitle;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @volumeLeveling.
  ///
  /// In en, this message translates to:
  /// **'Keep song volumes similar'**
  String get volumeLeveling;

  /// No description provided for @volumeLevelingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Makes quiet and loud tracks play at a more consistent volume'**
  String get volumeLevelingSubtitle;

  /// No description provided for @measureLoudness.
  ///
  /// In en, this message translates to:
  /// **'Measure songs without ReplayGain tags'**
  String get measureLoudness;

  /// No description provided for @measureLoudnessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{measured} of {total} songs on this device measured. A song without tags is leveled by what is measured'**
  String measureLoudnessSubtitle(int measured, int total);

  /// No description provided for @measuringLoudness.
  ///
  /// In en, this message translates to:
  /// **'Measuring {done} of {total}…'**
  String measuringLoudness(int done, int total);

  /// No description provided for @measure.
  ///
  /// In en, this message translates to:
  /// **'Measure'**
  String get measure;

  /// No description provided for @fadeOnPause.
  ///
  /// In en, this message translates to:
  /// **'Fade out on pause'**
  String get fadeOnPause;

  /// No description provided for @fadeOnPauseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The volume fades out when you pause. Play starts at full volume right away'**
  String get fadeOnPauseSubtitle;

  /// No description provided for @fadeOnPauseLength.
  ///
  /// In en, this message translates to:
  /// **'Pause fade length'**
  String get fadeOnPauseLength;

  /// No description provided for @kwFadeOnPause.
  ///
  /// In en, this message translates to:
  /// **'fade out, pause, resume, smooth, soft stop'**
  String get kwFadeOnPause;

  /// No description provided for @crossfade.
  ///
  /// In en, this message translates to:
  /// **'Fade between songs'**
  String get crossfade;

  /// No description provided for @crossfadeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The next song starts as the current one fades out. Unavailable in bit-perfect and exclusive modes.'**
  String get crossfadeSubtitle;

  /// No description provided for @fadeLength.
  ///
  /// In en, this message translates to:
  /// **'How long songs overlap'**
  String get fadeLength;

  /// No description provided for @skipForAlbums.
  ///
  /// In en, this message translates to:
  /// **'Keep album transitions as recorded'**
  String get skipForAlbums;

  /// No description provided for @skipForAlbumsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Songs that follow each other on an album play without a fade, as the artist made them'**
  String get skipForAlbumsSubtitle;

  /// No description provided for @virtualSpeakers.
  ///
  /// In en, this message translates to:
  /// **'Virtual speakers'**
  String get virtualSpeakers;

  /// No description provided for @offWhileMono.
  ///
  /// In en, this message translates to:
  /// **'Off while Mono audio is on'**
  String get offWhileMono;

  /// No description provided for @virtualSpeakersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'For headphones: the music plays in front of you, like from two speakers, instead of inside your head'**
  String get virtualSpeakersSubtitle;

  /// No description provided for @virtualSpeakerLevel.
  ///
  /// In en, this message translates to:
  /// **'Virtual speaker level'**
  String get virtualSpeakerLevel;

  /// No description provided for @virtualSpeakerLevelBody.
  ///
  /// In en, this message translates to:
  /// **'Adjust the simulation output level to match your other listening modes.'**
  String get virtualSpeakerLevelBody;

  /// No description provided for @headphoneCrossfeed.
  ///
  /// In en, this message translates to:
  /// **'Headphone crossfeed'**
  String get headphoneCrossfeed;

  /// No description provided for @crossfeedNotNeeded.
  ///
  /// In en, this message translates to:
  /// **'Not needed with Virtual speakers: they already do this'**
  String get crossfeedNotNeeded;

  /// No description provided for @crossfeedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Makes headphones sound more like speakers in a room'**
  String get crossfeedSubtitle;

  /// No description provided for @crossfeedSoundstage.
  ///
  /// In en, this message translates to:
  /// **'Crossfeed soundstage'**
  String get crossfeedSoundstage;

  /// No description provided for @crossfeedSoundstageBody.
  ///
  /// In en, this message translates to:
  /// **'Adjust the frequency range blended between the left and right channels. Default: 50%.'**
  String get crossfeedSoundstageBody;

  /// No description provided for @monoAudio.
  ///
  /// In en, this message translates to:
  /// **'Mono audio'**
  String get monoAudio;

  /// No description provided for @monoAudioSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Both sides as one sound. Handy when one side of your headphones doesn\'t work'**
  String get monoAudioSubtitle;

  /// No description provided for @audioPlugins.
  ///
  /// In en, this message translates to:
  /// **'Audio plugins'**
  String get audioPlugins;

  /// No description provided for @audioPluginsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'VST, LV2 and CLAP plugins, set up in Carla: add them there and save, and they play here'**
  String get audioPluginsSubtitle;

  /// No description provided for @editInCarla.
  ///
  /// In en, this message translates to:
  /// **'Edit in Carla'**
  String get editInCarla;

  /// No description provided for @needsCarlaDownload.
  ///
  /// In en, this message translates to:
  /// **'Needs Carla, a free program that holds your VST, LV2 and CLAP plugins. Download it, unzip it in your Downloads or Program Files folder, then reopen this page.'**
  String get needsCarlaDownload;

  /// No description provided for @needsCarlaInstall.
  ///
  /// In en, this message translates to:
  /// **'Needs Carla, a free program that holds your VST, LV2 and CLAP plugins. Install it, then reopen this page.'**
  String get needsCarlaInstall;

  /// No description provided for @installCarla.
  ///
  /// In en, this message translates to:
  /// **'Install Carla'**
  String get installCarla;

  /// No description provided for @roomCorrection.
  ///
  /// In en, this message translates to:
  /// **'Room correction'**
  String get roomCorrection;

  /// No description provided for @roomCorrectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Load an impulse response (WAV or FLAC, e.g. made with REW) to correct your room or headphones'**
  String get roomCorrectionSubtitle;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get chooseFile;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @roomCorrectionHeadroom.
  ///
  /// In en, this message translates to:
  /// **'Room correction headroom'**
  String get roomCorrectionHeadroom;

  /// No description provided for @roomCorrectionHeadroomBody.
  ///
  /// In en, this message translates to:
  /// **'Lower the corrected signal if the impulse response makes peaks too loud.'**
  String get roomCorrectionHeadroomBody;

  /// No description provided for @signalPathSubtitle.
  ///
  /// In en, this message translates to:
  /// **'See which effects are actually active for the current song'**
  String get signalPathSubtitle;

  /// No description provided for @resetNamed.
  ///
  /// In en, this message translates to:
  /// **'Reset {name}'**
  String resetNamed(String name);

  /// No description provided for @chooseImpulse.
  ///
  /// In en, this message translates to:
  /// **'Choose an impulse response'**
  String get chooseImpulse;

  /// No description provided for @couldntUseFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t use that file'**
  String get couldntUseFile;

  /// No description provided for @output.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get output;

  /// No description provided for @iosOutputNote.
  ///
  /// In en, this message translates to:
  /// **'A USB DAC follows each song\'s sample rate; the speaker and Bluetooth keep one rate. iOS always mixes the sound, so it can\'t be bit-perfect here.'**
  String get iosOutputNote;

  /// No description provided for @outputDevice.
  ///
  /// In en, this message translates to:
  /// **'Output device'**
  String get outputDevice;

  /// No description provided for @directDevicesNote.
  ///
  /// In en, this message translates to:
  /// **'Devices marked \"direct\" skip the system mixer: bit-perfect, but other apps go quiet'**
  String get directDevicesNote;

  /// No description provided for @phonesOwnOutput.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s own output'**
  String get phonesOwnOutput;

  /// No description provided for @usbDacNamed.
  ///
  /// In en, this message translates to:
  /// **'{name} (USB DAC)'**
  String usbDacNamed(String name);

  /// No description provided for @bitPerfectMode.
  ///
  /// In en, this message translates to:
  /// **'Bit-perfect'**
  String get bitPerfectMode;

  /// No description provided for @needsAndroid14.
  ///
  /// In en, this message translates to:
  /// **'Needs Android 14 or later'**
  String get needsAndroid14;

  /// No description provided for @androidFormatsUnplayable.
  ///
  /// In en, this message translates to:
  /// **'Android offers {dac} only in formats Riflay can\'t play bit-perfect ({bitPerfect} of {total} formats). Riflay still plays through your DAC, with Android mixing the sound first.'**
  String androidFormatsUnplayable(String dac, int bitPerfect, int total);

  /// No description provided for @phoneNoBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'This phone doesn\'t offer bit-perfect output for {dac}: its maker leaves it out (Android lists {count} formats for it, none bit-perfect). Riflay still plays through your DAC, with Android mixing the sound first.'**
  String phoneNoBitPerfect(String dac, int count);

  /// No description provided for @plugInDacForBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Plug in a USB DAC to play bit-perfect'**
  String get plugInDacForBitPerfect;

  /// No description provided for @bitPerfectAndroid.
  ///
  /// In en, this message translates to:
  /// **'Sends audio directly to the USB DAC with effects off. Other sounds are muted on the DAC. Use the DAC\'s volume control.'**
  String get bitPerfectAndroid;

  /// No description provided for @bitPerfectMac.
  ///
  /// In en, this message translates to:
  /// **'Turns off audio processing in Riflay. For unchanged output, set the volume to 100% and enable Exclusive mode.'**
  String get bitPerfectMac;

  /// No description provided for @bitPerfectWindows.
  ///
  /// In en, this message translates to:
  /// **'Turns off audio processing in Riflay. For unchanged output, set the volume to 100% and enable Exclusive mode.'**
  String get bitPerfectWindows;

  /// No description provided for @bitPerfectLinux.
  ///
  /// In en, this message translates to:
  /// **'Turns off audio processing and reserves the DAC. Set the volume to 100% for unchanged output. Other apps use another output.'**
  String get bitPerfectLinux;

  /// No description provided for @nativeDsd.
  ///
  /// In en, this message translates to:
  /// **'Native DSD (DoP)'**
  String get nativeDsd;

  /// No description provided for @nativeDsdSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sends DSD files to your DAC as DSD instead of converting them. Only for DACs that support DoP: others play a faint hiss, so turn it off then. The volume stays at 100% for DSD songs; use your DAC\'s.'**
  String get nativeDsdSubtitle;

  /// No description provided for @needsBitPerfectAndDac.
  ///
  /// In en, this message translates to:
  /// **'Needs Bit-perfect mode and a USB DAC that takes 176.4 kHz or higher'**
  String get needsBitPerfectAndDac;

  /// No description provided for @needsBitPerfectAndExclusive.
  ///
  /// In en, this message translates to:
  /// **'Needs Bit-perfect mode and Exclusive mode'**
  String get needsBitPerfectAndExclusive;

  /// No description provided for @needsBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Needs Bit-perfect mode'**
  String get needsBitPerfect;

  /// No description provided for @exclusiveMode.
  ///
  /// In en, this message translates to:
  /// **'Exclusive mode'**
  String get exclusiveMode;

  /// No description provided for @exclusiveMac.
  ///
  /// In en, this message translates to:
  /// **'Gives Riflay sole use of the output. The DAC follows each song\'s sample rate.'**
  String get exclusiveMac;

  /// No description provided for @exclusiveWindows.
  ///
  /// In en, this message translates to:
  /// **'Gives Riflay sole use of the output. The Windows volume mixer can\'t control it.'**
  String get exclusiveWindows;

  /// No description provided for @outputSampleRate.
  ///
  /// In en, this message translates to:
  /// **'Output sample rate'**
  String get outputSampleRate;

  /// No description provided for @followsEachSong.
  ///
  /// In en, this message translates to:
  /// **'Follows each song while bit-perfect mode is on'**
  String get followsEachSong;

  /// No description provided for @followOrConvert.
  ///
  /// In en, this message translates to:
  /// **'Follow the song, or convert everything to one rate'**
  String get followOrConvert;

  /// No description provided for @followTheSong.
  ///
  /// In en, this message translates to:
  /// **'Follow the song'**
  String get followTheSong;

  /// No description provided for @hqResampler.
  ///
  /// In en, this message translates to:
  /// **'High-quality resampler'**
  String get hqResampler;

  /// No description provided for @hqResamplerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SoX-grade conversion whenever the rate has to change (slightly more CPU)'**
  String get hqResamplerSubtitle;

  /// No description provided for @ditherShape.
  ///
  /// In en, this message translates to:
  /// **'Dither noise shaping'**
  String get ditherShape;

  /// No description provided for @ditherShapeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only matters when the sound is rounded to 16 bits. Shaped dither moves the faint hiss toward high frequencies where it is harder to hear'**
  String get ditherShapeSubtitle;

  /// No description provided for @ditherFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat (TPDF)'**
  String get ditherFlat;

  /// No description provided for @ditherLipshitz.
  ///
  /// In en, this message translates to:
  /// **'Lipshitz'**
  String get ditherLipshitz;

  /// No description provided for @ditherShibata.
  ///
  /// In en, this message translates to:
  /// **'Shibata'**
  String get ditherShibata;

  /// No description provided for @buffer.
  ///
  /// In en, this message translates to:
  /// **'Buffer'**
  String get buffer;

  /// No description provided for @bufferSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Increase this if sound crackles or cuts out. A larger buffer can make controls respond more slowly.'**
  String get bufferSubtitle;

  /// No description provided for @signalPathSubtitleExact.
  ///
  /// In en, this message translates to:
  /// **'See exactly what happens to the song you\'re playing'**
  String get signalPathSubtitleExact;

  /// No description provided for @directUsbIntro.
  ///
  /// In en, this message translates to:
  /// **'Send sound straight to your USB audio device instead of through Android. Experimental.'**
  String get directUsbIntro;

  /// No description provided for @directUsbPlugIn.
  ///
  /// In en, this message translates to:
  /// **'On. Plug in a USB DAC.'**
  String get directUsbPlugIn;

  /// No description provided for @directUsbAllow.
  ///
  /// In en, this message translates to:
  /// **'On. Allow Riflay to use {dac}.'**
  String directUsbAllow(String dac);

  /// No description provided for @directUsbBitPerfectTo.
  ///
  /// In en, this message translates to:
  /// **'Bit-perfect to {dac}'**
  String directUsbBitPerfectTo(String dac);

  /// No description provided for @directUsbFallback.
  ///
  /// In en, this message translates to:
  /// **'This song{format} is in a format {dac} doesn\'t take, so it plays through Android.'**
  String directUsbFallback(String format, String dac);

  /// No description provided for @directUsbOnWith.
  ///
  /// In en, this message translates to:
  /// **'On, with {dac}. Play a song.'**
  String directUsbOnWith(String dac);

  /// No description provided for @allowUsbAccess.
  ///
  /// In en, this message translates to:
  /// **'Allow USB access'**
  String get allowUsbAccess;

  /// No description provided for @problemWith.
  ///
  /// In en, this message translates to:
  /// **'Problem: {error}'**
  String problemWith(String error);

  /// No description provided for @directUsbPipe.
  ///
  /// In en, this message translates to:
  /// **'Pipe: {state} · Output: {output}'**
  String directUsbPipe(String state, String output);

  /// No description provided for @pipeOpen.
  ///
  /// In en, this message translates to:
  /// **'open'**
  String get pipeOpen;

  /// No description provided for @pipeClosed.
  ///
  /// In en, this message translates to:
  /// **'closed'**
  String get pipeClosed;

  /// No description provided for @fromThePlayer.
  ///
  /// In en, this message translates to:
  /// **'From the player: {format}'**
  String fromThePlayer(String format);

  /// No description provided for @directUsbRoute.
  ///
  /// In en, this message translates to:
  /// **'Route: {route}'**
  String directUsbRoute(String route);

  /// No description provided for @dropouts.
  ///
  /// In en, this message translates to:
  /// **'Dropouts: {count}'**
  String dropouts(String count);

  /// No description provided for @directUsb.
  ///
  /// In en, this message translates to:
  /// **'Direct USB'**
  String get directUsb;

  /// No description provided for @styleClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get styleClassic;

  /// No description provided for @styleCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get styleCompact;

  /// No description provided for @styleMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get styleMinimal;

  /// No description provided for @vizWave.
  ///
  /// In en, this message translates to:
  /// **'Wave'**
  String get vizWave;

  /// No description provided for @vizBars.
  ///
  /// In en, this message translates to:
  /// **'Bars'**
  String get vizBars;

  /// No description provided for @vizLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get vizLine;

  /// No description provided for @vizDots.
  ///
  /// In en, this message translates to:
  /// **'Dots'**
  String get vizDots;

  /// No description provided for @vizMirror.
  ///
  /// In en, this message translates to:
  /// **'Mirror'**
  String get vizMirror;

  /// No description provided for @vizTwinWaves.
  ///
  /// In en, this message translates to:
  /// **'Twin waves'**
  String get vizTwinWaves;

  /// No description provided for @vizPulse.
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get vizPulse;

  /// No description provided for @vizOrbit.
  ///
  /// In en, this message translates to:
  /// **'Orbit'**
  String get vizOrbit;

  /// No description provided for @vizPetals.
  ///
  /// In en, this message translates to:
  /// **'Petals'**
  String get vizPetals;

  /// No description provided for @vizPeaks.
  ///
  /// In en, this message translates to:
  /// **'Peaks'**
  String get vizPeaks;

  /// No description provided for @shapeFlower.
  ///
  /// In en, this message translates to:
  /// **'Flower'**
  String get shapeFlower;

  /// No description provided for @shapeSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get shapeSquare;

  /// No description provided for @shapeRounded.
  ///
  /// In en, this message translates to:
  /// **'Rounded'**
  String get shapeRounded;

  /// No description provided for @shapeExtraRound.
  ///
  /// In en, this message translates to:
  /// **'Extra round'**
  String get shapeExtraRound;

  /// No description provided for @densityComfortable.
  ///
  /// In en, this message translates to:
  /// **'Comfortable'**
  String get densityComfortable;

  /// No description provided for @sizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get sizeSmall;

  /// No description provided for @sizeMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get sizeMedium;

  /// No description provided for @sizeLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get sizeLarge;

  /// No description provided for @motionFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get motionFull;

  /// No description provided for @motionReduced.
  ///
  /// In en, this message translates to:
  /// **'Reduced'**
  String get motionReduced;

  /// No description provided for @decoderAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get decoderAuto;

  /// No description provided for @decoderGpu.
  ///
  /// In en, this message translates to:
  /// **'Graphics card'**
  String get decoderGpu;

  /// No description provided for @decoderCpu.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get decoderCpu;

  /// No description provided for @decoderAutoNote.
  ///
  /// In en, this message translates to:
  /// **'The graphics card when it is known to work, else the processor'**
  String get decoderAutoNote;

  /// No description provided for @decoderGpuNote.
  ///
  /// In en, this message translates to:
  /// **'Always try the graphics card first. Lightest, if your drivers cope'**
  String get decoderGpuNote;

  /// No description provided for @decoderCpuNote.
  ///
  /// In en, this message translates to:
  /// **'Never the graphics card. Uses more power; try it if videos look wrong'**
  String get decoderCpuNote;

  /// No description provided for @perfLight.
  ///
  /// In en, this message translates to:
  /// **'Lightweight'**
  String get perfLight;

  /// No description provided for @perfBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get perfBalanced;

  /// No description provided for @perfHeavy.
  ///
  /// In en, this message translates to:
  /// **'Heavy'**
  String get perfHeavy;

  /// No description provided for @perfLightNote.
  ///
  /// In en, this message translates to:
  /// **'Fewest effects. Best for older computers and battery.'**
  String get perfLightNote;

  /// No description provided for @perfBalancedNote.
  ///
  /// In en, this message translates to:
  /// **'Smooth animations with sensible limits.'**
  String get perfBalancedNote;

  /// No description provided for @perfHeavyNote.
  ///
  /// In en, this message translates to:
  /// **'Every effect at full speed. Uses more power.'**
  String get perfHeavyNote;

  /// No description provided for @styleThin.
  ///
  /// In en, this message translates to:
  /// **'Thin'**
  String get styleThin;

  /// No description provided for @styleThick.
  ///
  /// In en, this message translates to:
  /// **'Thick'**
  String get styleThick;

  /// No description provided for @shapeStraight.
  ///
  /// In en, this message translates to:
  /// **'Straight'**
  String get shapeStraight;

  /// No description provided for @shapeWavy.
  ///
  /// In en, this message translates to:
  /// **'Wavy'**
  String get shapeWavy;

  /// No description provided for @shapePill.
  ///
  /// In en, this message translates to:
  /// **'Pill'**
  String get shapePill;

  /// No description provided for @shapeThinLine.
  ///
  /// In en, this message translates to:
  /// **'Thin line'**
  String get shapeThinLine;

  /// No description provided for @shapeWaveform.
  ///
  /// In en, this message translates to:
  /// **'Waveform'**
  String get shapeWaveform;

  /// No description provided for @shapeCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get shapeCircle;

  /// No description provided for @shapeRoundedSquare.
  ///
  /// In en, this message translates to:
  /// **'Rounded square'**
  String get shapeRoundedSquare;

  /// No description provided for @sizeNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get sizeNormal;

  /// No description provided for @coverBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get coverBackground;

  /// No description provided for @headerCentred.
  ///
  /// In en, this message translates to:
  /// **'Centred'**
  String get headerCentred;

  /// No description provided for @headerPlayingFrom.
  ///
  /// In en, this message translates to:
  /// **'Playing from'**
  String get headerPlayingFrom;

  /// No description provided for @styleBoxed.
  ///
  /// In en, this message translates to:
  /// **'Boxed'**
  String get styleBoxed;

  /// No description provided for @stylePlain.
  ///
  /// In en, this message translates to:
  /// **'Plain'**
  String get stylePlain;

  /// No description provided for @styleChips.
  ///
  /// In en, this message translates to:
  /// **'Chips'**
  String get styleChips;

  /// No description provided for @styleIcons.
  ///
  /// In en, this message translates to:
  /// **'Icons'**
  String get styleIcons;

  /// No description provided for @styleBottomCard.
  ///
  /// In en, this message translates to:
  /// **'Bottom card'**
  String get styleBottomCard;

  /// No description provided for @styleTopHeader.
  ///
  /// In en, this message translates to:
  /// **'Top header'**
  String get styleTopHeader;

  /// No description provided for @styleFloatingPill.
  ///
  /// In en, this message translates to:
  /// **'Floating pill'**
  String get styleFloatingPill;

  /// No description provided for @styleHero.
  ///
  /// In en, this message translates to:
  /// **'Hero'**
  String get styleHero;

  /// No description provided for @badgeUnderArtist.
  ///
  /// In en, this message translates to:
  /// **'Under the artist'**
  String get badgeUnderArtist;

  /// No description provided for @badgeTimeRow.
  ///
  /// In en, this message translates to:
  /// **'In the time row'**
  String get badgeTimeRow;

  /// No description provided for @styleHighlightedCard.
  ///
  /// In en, this message translates to:
  /// **'Highlighted card'**
  String get styleHighlightedCard;

  /// No description provided for @sizeLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get sizeLargest;

  /// No description provided for @lyricsFocused.
  ///
  /// In en, this message translates to:
  /// **'Focused'**
  String get lyricsFocused;

  /// No description provided for @lyricsWordByWord.
  ///
  /// In en, this message translates to:
  /// **'Word by word'**
  String get lyricsWordByWord;

  /// No description provided for @lyricsLineByLine.
  ///
  /// In en, this message translates to:
  /// **'Line by line'**
  String get lyricsLineByLine;

  /// No description provided for @alignLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get alignLeft;

  /// No description provided for @alignCentre.
  ///
  /// In en, this message translates to:
  /// **'Centre'**
  String get alignCentre;

  /// No description provided for @styleMaterial.
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get styleMaterial;

  /// No description provided for @styleUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get styleUnderline;

  /// No description provided for @styleTextOnly.
  ///
  /// In en, this message translates to:
  /// **'Text only'**
  String get styleTextOnly;

  /// No description provided for @styleFloating.
  ///
  /// In en, this message translates to:
  /// **'Floating'**
  String get styleFloating;

  /// No description provided for @styleCapsule.
  ///
  /// In en, this message translates to:
  /// **'Capsule'**
  String get styleCapsule;

  /// No description provided for @styleDock.
  ///
  /// In en, this message translates to:
  /// **'Dock'**
  String get styleDock;

  /// No description provided for @styleLiquidGlass.
  ///
  /// In en, this message translates to:
  /// **'Liquid glass'**
  String get styleLiquidGlass;

  /// No description provided for @quickPicks.
  ///
  /// In en, this message translates to:
  /// **'Quick picks'**
  String get quickPicks;

  /// No description provided for @fromYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'From YouTube Music'**
  String get fromYoutubeMusic;

  /// No description provided for @presets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get presets;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @matchesPreset.
  ///
  /// In en, this message translates to:
  /// **'Matches {preset}'**
  String matchesPreset(String preset);

  /// No description provided for @fullScreenPlayerHint.
  ///
  /// In en, this message translates to:
  /// **'The full-screen player'**
  String get fullScreenPlayerHint;

  /// No description provided for @cover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get cover;

  /// No description provided for @coverSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Square or flower frame the cover. Background has no frame: it fills the top and fades into the page'**
  String get coverSubtitle;

  /// No description provided for @coverSizeOnPhones.
  ///
  /// In en, this message translates to:
  /// **'Cover size on phones'**
  String get coverSizeOnPhones;

  /// No description provided for @coverSizeOnPhonesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Large reaches nearly the edges of the screen'**
  String get coverSizeOnPhonesSubtitle;

  /// No description provided for @topOfPlayer.
  ///
  /// In en, this message translates to:
  /// **'Top of the player'**
  String get topOfPlayer;

  /// No description provided for @topOfPlayerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What the top shows beside the close arrow, or above the song on desktop'**
  String get topOfPlayerSubtitle;

  /// No description provided for @buttonsByTitle.
  ///
  /// In en, this message translates to:
  /// **'Buttons by the title'**
  String get buttonsByTitle;

  /// No description provided for @buttonsByTitleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Like and More as they are, a joined Share and heart pair, or plain icons. The song menu stays on desktop'**
  String get buttonsByTitleSubtitle;

  /// No description provided for @showSoundQuality.
  ///
  /// In en, this message translates to:
  /// **'Show sound quality'**
  String get showSoundQuality;

  /// No description provided for @showSoundQualitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'The small label under the song title, such as FLAC or Hi-Res'**
  String get showSoundQualitySubtitle;

  /// No description provided for @songVideoSwitch.
  ///
  /// In en, this message translates to:
  /// **'Song / Video switch'**
  String get songVideoSwitch;

  /// No description provided for @songVideoSwitchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'At the top of Now Playing and its sidebar. Adaptive shows it only when the song has a music video'**
  String get songVideoSwitchSubtitle;

  /// No description provided for @adaptive.
  ///
  /// In en, this message translates to:
  /// **'Adaptive'**
  String get adaptive;

  /// No description provided for @qualityBadge.
  ///
  /// In en, this message translates to:
  /// **'Quality badge'**
  String get qualityBadge;

  /// No description provided for @qualityBadgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose where the phone player shows audio details such as FLAC or Opus.'**
  String get qualityBadgeSubtitle;

  /// No description provided for @background.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get background;

  /// No description provided for @backgroundSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What fills the page behind the player. Cover: Background replaces it'**
  String get backgroundSubtitle;

  /// No description provided for @videoMode.
  ///
  /// In en, this message translates to:
  /// **'Video mode'**
  String get videoMode;

  /// No description provided for @videoModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Watch music videos in sync with the song'**
  String get videoModeSubtitle;

  /// No description provided for @videoDecoding.
  ///
  /// In en, this message translates to:
  /// **'Video decoding'**
  String get videoDecoding;

  /// No description provided for @decoderNow.
  ///
  /// In en, this message translates to:
  /// **'Now: {decoder}'**
  String decoderNow(String decoder);

  /// No description provided for @decoderNowCpu.
  ///
  /// In en, this message translates to:
  /// **'the processor'**
  String get decoderNowCpu;

  /// No description provided for @decoderNowGpu.
  ///
  /// In en, this message translates to:
  /// **'graphics card ({hwdec})'**
  String decoderNowGpu(String hwdec);

  /// No description provided for @playbackControls.
  ///
  /// In en, this message translates to:
  /// **'Playback controls'**
  String get playbackControls;

  /// No description provided for @playbackControlsHint.
  ///
  /// In en, this message translates to:
  /// **'The progress bar, the buttons and the row under them'**
  String get playbackControlsHint;

  /// No description provided for @progressBarShape.
  ///
  /// In en, this message translates to:
  /// **'Progress bar shape'**
  String get progressBarShape;

  /// No description provided for @progressBar.
  ///
  /// In en, this message translates to:
  /// **'Progress bar'**
  String get progressBar;

  /// No description provided for @progressBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How thick the bar you drag to skip around is'**
  String get progressBarSubtitle;

  /// No description provided for @showTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'Show time left'**
  String get showTimeLeft;

  /// No description provided for @showTimeLeftSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The right time counts down instead of showing the total, also on the desktop bar'**
  String get showTimeLeftSubtitle;

  /// No description provided for @controls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get controls;

  /// No description provided for @controlsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Previous, play and next as circles, a wide Play pill, or plain big icons, also on the desktop bar'**
  String get controlsSubtitle;

  /// No description provided for @playButton.
  ///
  /// In en, this message translates to:
  /// **'Play button'**
  String get playButton;

  /// No description provided for @playButtonSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The shape of the big play and pause button'**
  String get playButtonSubtitle;

  /// No description provided for @volumeSlider.
  ///
  /// In en, this message translates to:
  /// **'Volume slider'**
  String get volumeSlider;

  /// No description provided for @volumeSliderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'At the very bottom of the phone player. Off, it opens from the speaker button (Icons) or the desktop bar button'**
  String get volumeSliderSubtitle;

  /// No description provided for @sliderLook.
  ///
  /// In en, this message translates to:
  /// **'Slider look'**
  String get sliderLook;

  /// No description provided for @sliderLookSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every slider: volume, the equalizer and settings. Classic, a thin line, or a thick pill with a bar handle'**
  String get sliderLookSubtitle;

  /// No description provided for @bottomButtons.
  ///
  /// In en, this message translates to:
  /// **'Bottom buttons'**
  String get bottomButtons;

  /// No description provided for @bottomButtonsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lyrics and Queue; a joined row of icon buttons; or Lyrics, a speaker and person capsule and Queue. Icons only, Lyrics is always there'**
  String get bottomButtonsSubtitle;

  /// No description provided for @lyricsHint.
  ///
  /// In en, this message translates to:
  /// **'The lyrics page, and the lyrics beside the cover on desktop'**
  String get lyricsHint;

  /// No description provided for @lyricsPage.
  ///
  /// In en, this message translates to:
  /// **'Lyrics page'**
  String get lyricsPage;

  /// No description provided for @lyricsPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Where the player sits on the lyrics page. Desktop gets a song card on top or at the bottom'**
  String get lyricsPageSubtitle;

  /// No description provided for @linesShown.
  ///
  /// In en, this message translates to:
  /// **'Lines shown'**
  String get linesShown;

  /// No description provided for @linesShownSubtitle.
  ///
  /// In en, this message translates to:
  /// **'All keeps the whole song in view. Focused shows only the previous, the current and the next line'**
  String get linesShownSubtitle;

  /// No description provided for @sync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get sync;

  /// No description provided for @syncSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Word by word fills each word as it is sung, where the lyrics have word timings. Line by line lights the whole line'**
  String get syncSubtitle;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @lyricsTextSizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How big the lyrics are'**
  String get lyricsTextSizeSubtitle;

  /// No description provided for @alignment.
  ///
  /// In en, this message translates to:
  /// **'Alignment'**
  String get alignment;

  /// No description provided for @alignmentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lines start at the left edge, or sit in the middle'**
  String get alignmentSubtitle;

  /// No description provided for @dimUnsung.
  ///
  /// In en, this message translates to:
  /// **'Dim lines not yet sung'**
  String get dimUnsung;

  /// No description provided for @dimUnsungSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only the line being sung and the ones before it stay bright'**
  String get dimUnsungSubtitle;

  /// No description provided for @highlightLyricLine.
  ///
  /// In en, this message translates to:
  /// **'Highlight the line being sung'**
  String get highlightLyricLine;

  /// No description provided for @highlightLyricLineSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A faint pane of dark frosted glass behind the whole line'**
  String get highlightLyricLineSubtitle;

  /// No description provided for @lockScreenLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics on the lock screen'**
  String get lockScreenLyrics;

  /// No description provided for @lockScreenLyricsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The line being sung takes the artist\'s place in the notification, on the lock screen and on a car\'s display. With Pronunciation on in the lyrics, a line in another script shows how it\'s read too'**
  String get lockScreenLyricsSubtitle;

  /// No description provided for @lyricsOverLockScreen.
  ///
  /// In en, this message translates to:
  /// **'Lyrics over the lock screen'**
  String get lyricsOverLockScreen;

  /// No description provided for @lyricsOverLockScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When the screen goes off while a song plays, its lyrics show over the lock screen until you unlock. Needs \"Display over other apps\"; on Xiaomi also \"Show on lock screen\" in the app\'s permissions'**
  String get lyricsOverLockScreenSubtitle;

  /// No description provided for @unlockPhone.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlockPhone;

  /// No description provided for @youreOffline.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get youreOffline;

  /// No description provided for @backOnline.
  ///
  /// In en, this message translates to:
  /// **'Back online.'**
  String get backOnline;

  /// No description provided for @poster.
  ///
  /// In en, this message translates to:
  /// **'Poster'**
  String get poster;

  /// No description provided for @makePoster.
  ///
  /// In en, this message translates to:
  /// **'Make a poster'**
  String get makePoster;

  /// No description provided for @choosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// No description provided for @posterPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get posterPhoto;

  /// No description provided for @posterAddSong.
  ///
  /// In en, this message translates to:
  /// **'Add song'**
  String get posterAddSong;

  /// No description provided for @posterDepth.
  ///
  /// In en, this message translates to:
  /// **'Depth'**
  String get posterDepth;

  /// No description provided for @posterLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get posterLight;

  /// No description provided for @posterDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get posterDark;

  /// No description provided for @posterGlass.
  ///
  /// In en, this message translates to:
  /// **'Frosted glass'**
  String get posterGlass;

  /// No description provided for @posterCoverColour.
  ///
  /// In en, this message translates to:
  /// **'Cover colour'**
  String get posterCoverColour;

  /// No description provided for @posterProgressBar.
  ///
  /// In en, this message translates to:
  /// **'Progress bar'**
  String get posterProgressBar;

  /// No description provided for @posterSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get posterSize;

  /// No description provided for @posterRotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get posterRotate;

  /// No description provided for @posterTilt.
  ///
  /// In en, this message translates to:
  /// **'Tilt'**
  String get posterTilt;

  /// No description provided for @posterTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn'**
  String get posterTurn;

  /// No description provided for @posterThickness.
  ///
  /// In en, this message translates to:
  /// **'Thickness'**
  String get posterThickness;

  /// No description provided for @posterProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get posterProgress;

  /// No description provided for @posterFindingYou.
  ///
  /// In en, this message translates to:
  /// **'Finding you in the photo…'**
  String get posterFindingYou;

  /// No description provided for @posterNoCutout.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find a person in this photo. The cards stay over it.'**
  String get posterNoCutout;

  /// No description provided for @posterEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add a photo and some songs to start'**
  String get posterEmpty;

  /// No description provided for @posterHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a card to move it, pinch to resize and turn it, tap it for more'**
  String get posterHint;

  /// No description provided for @posterCaption.
  ///
  /// In en, this message translates to:
  /// **'My songs, on Riflay'**
  String get posterCaption;

  /// No description provided for @audioLab.
  ///
  /// In en, this message translates to:
  /// **'Audio Lab'**
  String get audioLab;

  /// No description provided for @eqPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get eqPresets;

  /// No description provided for @eqBands.
  ///
  /// In en, this message translates to:
  /// **'Bands'**
  String get eqBands;

  /// No description provided for @eqTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get eqTools;

  /// No description provided for @eqTapBandHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a band\'s frequency to move it or change its width.'**
  String get eqTapBandHint;

  /// No description provided for @eqBandWidth.
  ///
  /// In en, this message translates to:
  /// **'Width: {width} (Q {q})'**
  String eqBandWidth(String width, String q);

  /// No description provided for @eqWidthWide.
  ///
  /// In en, this message translates to:
  /// **'wide'**
  String get eqWidthWide;

  /// No description provided for @eqWidthMedium.
  ///
  /// In en, this message translates to:
  /// **'medium'**
  String get eqWidthMedium;

  /// No description provided for @eqWidthNarrow.
  ///
  /// In en, this message translates to:
  /// **'narrow'**
  String get eqWidthNarrow;

  /// No description provided for @firewallBlocked.
  ///
  /// In en, this message translates to:
  /// **'Windows Firewall is blocking Riflay, so friends on your Wi-Fi can\'t find or join this session. Refused it by mistake? Riflay can ask again.'**
  String get firewallBlocked;

  /// No description provided for @firewallAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow through the firewall'**
  String get firewallAllow;

  /// No description provided for @firewallAllowed.
  ///
  /// In en, this message translates to:
  /// **'Riflay is allowed through the firewall. Friends on your Wi-Fi can join now.'**
  String get firewallAllowed;

  /// No description provided for @firewallStillBlocked.
  ///
  /// In en, this message translates to:
  /// **'Still blocked: Windows asks for an administrator\'s permission to change this. Try again and choose Yes.'**
  String get firewallStillBlocked;

  /// No description provided for @expandedMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get expandedMode;

  /// No description provided for @modeCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get modeCover;

  /// No description provided for @modeVinyl.
  ///
  /// In en, this message translates to:
  /// **'Vinyl'**
  String get modeVinyl;

  /// No description provided for @modeLyricCode.
  ///
  /// In en, this message translates to:
  /// **'Lyric code'**
  String get modeLyricCode;

  /// No description provided for @modeLyricStage.
  ///
  /// In en, this message translates to:
  /// **'Lyrics only'**
  String get modeLyricStage;

  /// No description provided for @modeAmbient.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get modeAmbient;

  /// No description provided for @modeHifi.
  ///
  /// In en, this message translates to:
  /// **'Hi-Fi'**
  String get modeHifi;

  /// No description provided for @labResponse.
  ///
  /// In en, this message translates to:
  /// **'Frequency response'**
  String get labResponse;

  /// No description provided for @labTargetHeadphone.
  ///
  /// In en, this message translates to:
  /// **'Use another headphone as the target'**
  String get labTargetHeadphone;

  /// No description provided for @labNone.
  ///
  /// In en, this message translates to:
  /// **'No target (equalizer only)'**
  String get labNone;

  /// No description provided for @labFitTarget.
  ///
  /// In en, this message translates to:
  /// **'Fit to target'**
  String get labFitTarget;

  /// No description provided for @labEqOn.
  ///
  /// In en, this message translates to:
  /// **'EQ on'**
  String get labEqOn;

  /// No description provided for @labExport.
  ///
  /// In en, this message translates to:
  /// **'Copy as ParametricEQ.txt'**
  String get labExport;

  /// No description provided for @labCopied.
  ///
  /// In en, this message translates to:
  /// **'EQ copied as ParametricEQ.txt'**
  String get labCopied;

  /// No description provided for @labFrequency.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get labFrequency;

  /// No description provided for @labGain.
  ///
  /// In en, this message translates to:
  /// **'Gain'**
  String get labGain;

  /// No description provided for @labBass.
  ///
  /// In en, this message translates to:
  /// **'Bass'**
  String get labBass;

  /// No description provided for @labTilt.
  ///
  /// In en, this message translates to:
  /// **'Tilt'**
  String get labTilt;

  /// No description provided for @labDragHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a band\'s point on the graph: sideways for its frequency, up and down for its gain. Ctrl and the mouse wheel narrow or widen it.'**
  String get labDragHint;

  /// No description provided for @audioLabTile.
  ///
  /// In en, this message translates to:
  /// **'See the response graph and tune to Harman or other targets'**
  String get audioLabTile;

  /// No description provided for @audioLabSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your headphone\'s measured response set against a target curve, and the equalizer fitted to match it.'**
  String get audioLabSubtitle;

  /// No description provided for @labHeadphone.
  ///
  /// In en, this message translates to:
  /// **'Headphone'**
  String get labHeadphone;

  /// No description provided for @labTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get labTarget;

  /// No description provided for @labSourceFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get labSourceFile;

  /// No description provided for @labPick.
  ///
  /// In en, this message translates to:
  /// **'Pick a headphone'**
  String get labPick;

  /// No description provided for @labChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a file (.txt, .csv)'**
  String get labChooseFile;

  /// No description provided for @labSite.
  ///
  /// In en, this message translates to:
  /// **'squig.link site'**
  String get labSite;

  /// No description provided for @labWithEq.
  ///
  /// In en, this message translates to:
  /// **'With EQ'**
  String get labWithEq;

  /// No description provided for @labGap.
  ///
  /// In en, this message translates to:
  /// **'After EQ it stays within {db} dB of the target, up to 10 kHz.'**
  String labGap(String db);

  /// No description provided for @labApplied.
  ///
  /// In en, this message translates to:
  /// **'Equalizer set: {name}'**
  String labApplied(String name);

  /// No description provided for @labLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load it. Check the address or your connection.'**
  String get labLoadFailed;

  /// No description provided for @labKindMismatch.
  ///
  /// In en, this message translates to:
  /// **'This target is made for a different kind of headphone (in-ear or over-ear).'**
  String get labKindMismatch;

  /// No description provided for @labCredits.
  ///
  /// In en, this message translates to:
  /// **'Measurements and targets from AutoEQ (MIT) and the squig.link site you pick, fetched only when picked. Each measurement belongs to whoever measured it.'**
  String get labCredits;

  /// No description provided for @posterDecor.
  ///
  /// In en, this message translates to:
  /// **'Decor'**
  String get posterDecor;

  /// No description provided for @posterStepDecor.
  ///
  /// In en, this message translates to:
  /// **'Tap to add one. On the poster, drag it, pinch to size it, turn it with two fingers.'**
  String get posterStepDecor;

  /// No description provided for @posterDecoration.
  ///
  /// In en, this message translates to:
  /// **'Decoration'**
  String get posterDecoration;

  /// No description provided for @posterAddText.
  ///
  /// In en, this message translates to:
  /// **'Add text'**
  String get posterAddText;

  /// No description provided for @posterEditText.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get posterEditText;

  /// No description provided for @posterTextHint.
  ///
  /// In en, this message translates to:
  /// **'Your words'**
  String get posterTextHint;

  /// No description provided for @posterColour.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get posterColour;

  /// No description provided for @posterInFront.
  ///
  /// In en, this message translates to:
  /// **'Put in front of you'**
  String get posterInFront;

  /// No description provided for @posterBehind.
  ///
  /// In en, this message translates to:
  /// **'Put behind you'**
  String get posterBehind;

  /// No description provided for @posterCutoutModel.
  ///
  /// In en, this message translates to:
  /// **'Cut-out'**
  String get posterCutoutModel;

  /// No description provided for @posterModelBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get posterModelBuiltIn;

  /// No description provided for @posterModelBuiltInHint.
  ///
  /// In en, this message translates to:
  /// **'Small and quick (4 MB, fetched the first time a photo is cut out).'**
  String get posterModelBuiltInHint;

  /// No description provided for @posterModelModnetHint.
  ///
  /// In en, this message translates to:
  /// **'Made for people: finer hair and edges.'**
  String get posterModelModnetHint;

  /// No description provided for @posterModelRmbgHint.
  ///
  /// In en, this message translates to:
  /// **'BRIA\'s RMBG: the sharpest edges. Non-commercial use only.'**
  String get posterModelRmbgHint;

  /// No description provided for @posterModelDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Download {name}?'**
  String posterModelDownloadTitle(String name);

  /// No description provided for @posterModelDownloadBody.
  ///
  /// In en, this message translates to:
  /// **'About {size} MB, downloaded once and kept on this device. Your photos never leave it.'**
  String posterModelDownloadBody(int size);

  /// No description provided for @posterModelRmbgLicence.
  ///
  /// In en, this message translates to:
  /// **'RMBG-1.4 is BRIA\'s model, licensed for non-commercial use only. By downloading it you accept its licence.'**
  String get posterModelRmbgLicence;

  /// No description provided for @posterReadLicence.
  ///
  /// In en, this message translates to:
  /// **'Read the licence'**
  String get posterReadLicence;

  /// No description provided for @posterDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get posterDownload;

  /// No description provided for @posterAcceptDownload.
  ///
  /// In en, this message translates to:
  /// **'Accept and download'**
  String get posterAcceptDownload;

  /// No description provided for @posterModelDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {name}…'**
  String posterModelDownloading(String name);

  /// No description provided for @posterModelFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download the model. Try again.'**
  String get posterModelFailed;

  /// No description provided for @posterHd.
  ///
  /// In en, this message translates to:
  /// **'HD photo'**
  String get posterHd;

  /// No description provided for @posterHdFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get posterHdFast;

  /// No description provided for @posterHdBest.
  ///
  /// In en, this message translates to:
  /// **'Best'**
  String get posterHdBest;

  /// No description provided for @posterHdModel.
  ///
  /// In en, this message translates to:
  /// **'{name} · {size} MB'**
  String posterHdModel(String name, int size);

  /// No description provided for @posterHdHint.
  ///
  /// In en, this message translates to:
  /// **'Makes the photo four times larger and sharper, on this device. Pick a model to download it once.'**
  String get posterHdHint;

  /// No description provided for @posterHdFastHint.
  ///
  /// In en, this message translates to:
  /// **'Real-ESRGAN general: quick, natural detail.'**
  String get posterHdFastHint;

  /// No description provided for @posterHdBestHint.
  ///
  /// In en, this message translates to:
  /// **'Real-ESRGAN x4plus: the sharpest detail, slower.'**
  String get posterHdBestHint;

  /// No description provided for @posterMakeHd.
  ///
  /// In en, this message translates to:
  /// **'Make HD'**
  String get posterMakeHd;

  /// No description provided for @posterHdWorking.
  ///
  /// In en, this message translates to:
  /// **'Making the photo HD…'**
  String get posterHdWorking;

  /// No description provided for @posterHdDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete the downloaded model'**
  String get posterHdDelete;

  /// No description provided for @posterHdFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the photo HD.'**
  String get posterHdFailed;

  /// No description provided for @posterPickAtLeast.
  ///
  /// In en, this message translates to:
  /// **'Pick at least {count} songs'**
  String posterPickAtLeast(int count);

  /// No description provided for @posterPickSongs.
  ///
  /// In en, this message translates to:
  /// **'Pick songs ({count}/{max})'**
  String posterPickSongs(int count, int max);

  /// No description provided for @posterReplaceSong.
  ///
  /// In en, this message translates to:
  /// **'Change song'**
  String get posterReplaceSong;

  /// No description provided for @posterSectionImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get posterSectionImage;

  /// No description provided for @posterSectionLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get posterSectionLight;

  /// No description provided for @posterSectionColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get posterSectionColor;

  /// No description provided for @posterSectionEffects.
  ///
  /// In en, this message translates to:
  /// **'Effects'**
  String get posterSectionEffects;

  /// No description provided for @posterSectionTransform.
  ///
  /// In en, this message translates to:
  /// **'Transform'**
  String get posterSectionTransform;

  /// No description provided for @posterSectionCard.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get posterSectionCard;

  /// No description provided for @posterSectionMotion.
  ///
  /// In en, this message translates to:
  /// **'Animation'**
  String get posterSectionMotion;

  /// No description provided for @posterMotionNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get posterMotionNone;

  /// No description provided for @posterMotionFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get posterMotionFade;

  /// No description provided for @posterMotionSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide'**
  String get posterMotionSlide;

  /// No description provided for @posterMotionZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get posterMotionZoom;

  /// No description provided for @posterMotionPulse.
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get posterMotionPulse;

  /// No description provided for @posterMotionTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn'**
  String get posterMotionTurn;

  /// No description provided for @posterMotionLength.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get posterMotionLength;

  /// No description provided for @posterMotionDelay.
  ///
  /// In en, this message translates to:
  /// **'Delay'**
  String get posterMotionDelay;

  /// No description provided for @posterPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get posterPlay;

  /// No description provided for @posterWatermarkHint.
  ///
  /// In en, this message translates to:
  /// **'The Riflay mark at the foot of the poster'**
  String get posterWatermarkHint;

  /// No description provided for @posterGrainHint.
  ///
  /// In en, this message translates to:
  /// **'A fine film grain over the whole poster, kept in the saved picture'**
  String get posterGrainHint;

  /// No description provided for @posterLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get posterLock;

  /// No description provided for @posterUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get posterUnlock;

  /// No description provided for @posterLockedHint.
  ///
  /// In en, this message translates to:
  /// **'Locked: unlock it in Layers to change it'**
  String get posterLockedHint;

  /// No description provided for @posterResume.
  ///
  /// In en, this message translates to:
  /// **'Go on with your last poster?'**
  String get posterResume;

  /// No description provided for @posterContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get posterContinue;

  /// No description provided for @posterStartNew.
  ///
  /// In en, this message translates to:
  /// **'Start new'**
  String get posterStartNew;

  /// No description provided for @posterLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave the poster?'**
  String get posterLeaveTitle;

  /// No description provided for @posterLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'Your edits are kept as a draft. Open Poster again to go on with it.'**
  String get posterLeaveBody;

  /// No description provided for @posterKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get posterKeepEditing;

  /// No description provided for @posterLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get posterLeave;

  /// No description provided for @redo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// No description provided for @posterBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get posterBrightness;

  /// No description provided for @posterContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get posterContrast;

  /// No description provided for @posterSaturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get posterSaturation;

  /// No description provided for @posterWarmth.
  ///
  /// In en, this message translates to:
  /// **'Warmth'**
  String get posterWarmth;

  /// No description provided for @posterFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get posterFade;

  /// No description provided for @posterVignette.
  ///
  /// In en, this message translates to:
  /// **'Vignette'**
  String get posterVignette;

  /// No description provided for @posterFilterOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get posterFilterOriginal;

  /// No description provided for @posterFilterVivid.
  ///
  /// In en, this message translates to:
  /// **'Vivid'**
  String get posterFilterVivid;

  /// No description provided for @posterFilterWarm.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get posterFilterWarm;

  /// No description provided for @posterFilterCool.
  ///
  /// In en, this message translates to:
  /// **'Cool'**
  String get posterFilterCool;

  /// No description provided for @posterFilterMono.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get posterFilterMono;

  /// No description provided for @posterFilterFaded.
  ///
  /// In en, this message translates to:
  /// **'Faded'**
  String get posterFilterFaded;

  /// No description provided for @posterFilterFilm.
  ///
  /// In en, this message translates to:
  /// **'Film'**
  String get posterFilterFilm;

  /// No description provided for @posterSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get posterSongs;

  /// No description provided for @posterLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get posterLayout;

  /// No description provided for @posterStepPhoto.
  ///
  /// In en, this message translates to:
  /// **'Start with a photo of you. Riflay finds you in it, so cards can stand behind you.'**
  String get posterStepPhoto;

  /// No description provided for @posterFoundYou.
  ///
  /// In en, this message translates to:
  /// **'Found you. Cards can now go behind you (Layers).'**
  String get posterFoundYou;

  /// No description provided for @posterStepSongs.
  ///
  /// In en, this message translates to:
  /// **'The songs on your poster. Add up to 8.'**
  String get posterStepSongs;

  /// No description provided for @posterStepLayout.
  ///
  /// In en, this message translates to:
  /// **'Pick a layout: every card is placed in one tap.'**
  String get posterStepLayout;

  /// No description provided for @posterStepLayoutEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add a song first, then pick a layout.'**
  String get posterStepLayoutEmpty;

  /// No description provided for @posterStepLayers.
  ///
  /// In en, this message translates to:
  /// **'Tap a layer to pick it. Drag the handle to change what is in front.'**
  String get posterStepLayers;

  /// No description provided for @posterStepCanvas.
  ///
  /// In en, this message translates to:
  /// **'The poster\'s size, and the Riflay mark at its foot.'**
  String get posterStepCanvas;

  /// No description provided for @posterCutOut.
  ///
  /// In en, this message translates to:
  /// **'Cut out of the photo'**
  String get posterCutOut;

  /// No description provided for @posterBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get posterBackground;

  /// No description provided for @posterHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get posterHide;

  /// No description provided for @posterShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get posterShow;

  /// No description provided for @posterOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get posterOpacity;

  /// No description provided for @posterDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get posterDuplicate;

  /// No description provided for @posterPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get posterPosition;

  /// No description provided for @posterLook.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get posterLook;

  /// No description provided for @posterMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get posterMore;

  /// No description provided for @posterFlat.
  ///
  /// In en, this message translates to:
  /// **'Make flat'**
  String get posterFlat;

  /// No description provided for @posterFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get posterFit;

  /// No description provided for @posterPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get posterPresets;

  /// No description provided for @posterWatermark.
  ///
  /// In en, this message translates to:
  /// **'Watermark'**
  String get posterWatermark;

  /// No description provided for @posterPresetScatter.
  ///
  /// In en, this message translates to:
  /// **'Scatter'**
  String get posterPresetScatter;

  /// No description provided for @posterPresetStack.
  ///
  /// In en, this message translates to:
  /// **'Stack'**
  String get posterPresetStack;

  /// No description provided for @posterPresetGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get posterPresetGrid;

  /// No description provided for @posterPresetFan.
  ///
  /// In en, this message translates to:
  /// **'Fan'**
  String get posterPresetFan;

  /// No description provided for @posterPresetSpotlight.
  ///
  /// In en, this message translates to:
  /// **'Spotlight'**
  String get posterPresetSpotlight;

  /// No description provided for @posterPresetCascade.
  ///
  /// In en, this message translates to:
  /// **'Cascade'**
  String get posterPresetCascade;

  /// No description provided for @posterPresetFloat.
  ///
  /// In en, this message translates to:
  /// **'Float 3D'**
  String get posterPresetFloat;

  /// No description provided for @posterCard.
  ///
  /// In en, this message translates to:
  /// **'Song card'**
  String get posterCard;

  /// No description provided for @posterYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get posterYou;

  /// No description provided for @posterYouNone.
  ///
  /// In en, this message translates to:
  /// **'Add a photo of yourself to cut you out'**
  String get posterYouNone;

  /// No description provided for @posterYouHint.
  ///
  /// In en, this message translates to:
  /// **'Cut out of the photo. Cards above you stand in front, cards below stand behind'**
  String get posterYouHint;

  /// No description provided for @posterPhotoNone.
  ///
  /// In en, this message translates to:
  /// **'No photo yet'**
  String get posterPhotoNone;

  /// No description provided for @posterPhotoHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the photo to move it, pinch or slide to zoom'**
  String get posterPhotoHint;

  /// No description provided for @posterLayers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get posterLayers;

  /// No description provided for @posterForward.
  ///
  /// In en, this message translates to:
  /// **'Bring forward'**
  String get posterForward;

  /// No description provided for @posterBackward.
  ///
  /// In en, this message translates to:
  /// **'Send backward'**
  String get posterBackward;

  /// No description provided for @posterZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get posterZoom;

  /// No description provided for @posterReplacePhoto.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get posterReplacePhoto;

  /// No description provided for @posterCanvas.
  ///
  /// In en, this message translates to:
  /// **'Canvas'**
  String get posterCanvas;

  /// No description provided for @posterShapeStory.
  ///
  /// In en, this message translates to:
  /// **'Story'**
  String get posterShapeStory;

  /// No description provided for @posterShapePortrait.
  ///
  /// In en, this message translates to:
  /// **'Instagram post'**
  String get posterShapePortrait;

  /// No description provided for @posterShapeSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get posterShapeSquare;

  /// No description provided for @posterShapeLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get posterShapeLandscape;

  /// No description provided for @visualizer.
  ///
  /// In en, this message translates to:
  /// **'Visualizer'**
  String get visualizer;

  /// No description provided for @visualizerHint.
  ///
  /// In en, this message translates to:
  /// **'Shapes that move with the music'**
  String get visualizerHint;

  /// No description provided for @pages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pages;

  /// No description provided for @pagesHint.
  ///
  /// In en, this message translates to:
  /// **'Album, playlist and artist pages, song lists and Home'**
  String get pagesHint;

  /// No description provided for @albumPlaylistTop.
  ///
  /// In en, this message translates to:
  /// **'Album and playlist top'**
  String get albumPlaylistTop;

  /// No description provided for @albumPlaylistTopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hero: a big cover fading behind the title, round buttons around a Play pill. Also on artist pages'**
  String get albumPlaylistTopSubtitle;

  /// No description provided for @songThatIsPlaying.
  ///
  /// In en, this message translates to:
  /// **'Song that is playing'**
  String get songThatIsPlaying;

  /// No description provided for @songThatIsPlayingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'In a list of songs: coloured text, or a filled rounded card with the bars'**
  String get songThatIsPlayingSubtitle;

  /// No description provided for @bars.
  ///
  /// In en, this message translates to:
  /// **'Bars'**
  String get bars;

  /// No description provided for @barsHint.
  ///
  /// In en, this message translates to:
  /// **'The mini player and the bars that hold the controls'**
  String get barsHint;

  /// No description provided for @miniPlayerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The bar above the tabs when a song plays, on phones. Floating pill has a flower cover and round buttons'**
  String get miniPlayerSubtitle;

  /// No description provided for @tabBarOnPhones.
  ///
  /// In en, this message translates to:
  /// **'Tab bar on phones'**
  String get tabBarOnPhones;

  /// No description provided for @tabBarOnPhonesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Material sits at the bottom edge; Floating, Capsule and Liquid glass hover above it. Each brings its own mini player'**
  String get tabBarOnPhonesSubtitle;

  /// No description provided for @desktopPlayerBar.
  ///
  /// In en, this message translates to:
  /// **'Desktop player bar'**
  String get desktopPlayerBar;

  /// No description provided for @desktopPlayerBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Along the window\'s foot: full-width controls, a compact row beside the song, or a minimal strip'**
  String get desktopPlayerBarSubtitle;

  /// No description provided for @desktopMiniPlayer.
  ///
  /// In en, this message translates to:
  /// **'Desktop mini player'**
  String get desktopMiniPlayer;

  /// No description provided for @desktopMiniPlayerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The small player that stays on top: a window with the cover, or a dynamic island at the top of the screen that opens when you point at it'**
  String get desktopMiniPlayerSubtitle;

  /// No description provided for @miniStyleWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get miniStyleWindow;

  /// No description provided for @miniStyleIsland.
  ///
  /// In en, this message translates to:
  /// **'Dynamic island'**
  String get miniStyleIsland;

  /// No description provided for @kwDesktopMini.
  ///
  /// In en, this message translates to:
  /// **'mini player, island, dynamic island, always on top, picture in picture, small window'**
  String get kwDesktopMini;

  /// No description provided for @miniBackToApp.
  ///
  /// In en, this message translates to:
  /// **'Back to the full window'**
  String get miniBackToApp;

  /// No description provided for @miniSwitchToIsland.
  ///
  /// In en, this message translates to:
  /// **'Switch to the dynamic island'**
  String get miniSwitchToIsland;

  /// No description provided for @miniSwitchToWindow.
  ///
  /// In en, this message translates to:
  /// **'Switch to the mini window'**
  String get miniSwitchToWindow;

  /// No description provided for @islandPlacement.
  ///
  /// In en, this message translates to:
  /// **'Island placement'**
  String get islandPlacement;

  /// No description provided for @islandPlacementSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Floating sits a little below the top of the screen and can be dragged anywhere; Docked sticks to the top edge like a notch and slides sideways'**
  String get islandPlacementSubtitle;

  /// No description provided for @islandFloating.
  ///
  /// In en, this message translates to:
  /// **'Floating'**
  String get islandFloating;

  /// No description provided for @islandDocked.
  ///
  /// In en, this message translates to:
  /// **'Docked'**
  String get islandDocked;

  /// No description provided for @islandBars.
  ///
  /// In en, this message translates to:
  /// **'Island bars'**
  String get islandBars;

  /// No description provided for @islandBarsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Following the music works even with the audio visualizer off'**
  String get islandBarsSubtitle;

  /// No description provided for @islandBarsMusic.
  ///
  /// In en, this message translates to:
  /// **'Follow the music'**
  String get islandBarsMusic;

  /// No description provided for @islandBarsAnimated.
  ///
  /// In en, this message translates to:
  /// **'Animated'**
  String get islandBarsAnimated;

  /// No description provided for @islandOpens.
  ///
  /// In en, this message translates to:
  /// **'Island opens'**
  String get islandOpens;

  /// No description provided for @islandOpenHover.
  ///
  /// In en, this message translates to:
  /// **'On hover'**
  String get islandOpenHover;

  /// No description provided for @islandOpenClick.
  ///
  /// In en, this message translates to:
  /// **'On click'**
  String get islandOpenClick;

  /// No description provided for @islandWidth.
  ///
  /// In en, this message translates to:
  /// **'Island width'**
  String get islandWidth;

  /// No description provided for @islandWidthCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get islandWidthCompact;

  /// No description provided for @islandWidthNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get islandWidthNormal;

  /// No description provided for @islandWidthWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get islandWidthWide;

  /// No description provided for @islandColor.
  ///
  /// In en, this message translates to:
  /// **'Island colour'**
  String get islandColor;

  /// No description provided for @islandColorBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get islandColorBlack;

  /// No description provided for @islandColorTinted.
  ///
  /// In en, this message translates to:
  /// **'Cover tint'**
  String get islandColorTinted;

  /// No description provided for @islandColorCover.
  ///
  /// In en, this message translates to:
  /// **'Cover colour'**
  String get islandColorCover;

  /// No description provided for @miniOnTop.
  ///
  /// In en, this message translates to:
  /// **'Mini player stays on top'**
  String get miniOnTop;

  /// No description provided for @miniOnTopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Above other windows, for the island and the mini window'**
  String get miniOnTopSubtitle;

  /// No description provided for @miniShows.
  ///
  /// In en, this message translates to:
  /// **'In the mini window and the open island'**
  String get miniShows;

  /// No description provided for @miniShowVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get miniShowVolume;

  /// No description provided for @miniShowShuffleRepeat.
  ///
  /// In en, this message translates to:
  /// **'Shuffle and repeat'**
  String get miniShowShuffleRepeat;

  /// No description provided for @miniShowQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality badge'**
  String get miniShowQuality;

  /// No description provided for @shapesAndMotion.
  ///
  /// In en, this message translates to:
  /// **'Shapes and motion'**
  String get shapesAndMotion;

  /// No description provided for @motionOffLightweight.
  ///
  /// In en, this message translates to:
  /// **'Performance is set to Lightweight, so the motion settings stay off.'**
  String get motionOffLightweight;

  /// No description provided for @corners.
  ///
  /// In en, this message translates to:
  /// **'Corners'**
  String get corners;

  /// No description provided for @cornersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Covers, cards, menus, dialogs and the mini player'**
  String get cornersSubtitle;

  /// No description provided for @iconTheme.
  ///
  /// In en, this message translates to:
  /// **'Icons'**
  String get iconTheme;

  /// No description provided for @iconThemeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The look of every icon in the app'**
  String get iconThemeSubtitle;

  /// No description provided for @iconsOutlined.
  ///
  /// In en, this message translates to:
  /// **'Outlined'**
  String get iconsOutlined;

  /// No description provided for @iconsSharp.
  ///
  /// In en, this message translates to:
  /// **'Sharp'**
  String get iconsSharp;

  /// No description provided for @iconsFilled.
  ///
  /// In en, this message translates to:
  /// **'Filled'**
  String get iconsFilled;

  /// No description provided for @iconsSymbols.
  ///
  /// In en, this message translates to:
  /// **'Material Symbols'**
  String get iconsSymbols;

  /// No description provided for @spacing.
  ///
  /// In en, this message translates to:
  /// **'Spacing'**
  String get spacing;

  /// No description provided for @spacingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Compact fits more songs and cards on screen'**
  String get spacingSubtitle;

  /// No description provided for @coverSizeInGrids.
  ///
  /// In en, this message translates to:
  /// **'Cover size in grids'**
  String get coverSizeInGrids;

  /// No description provided for @coverSizeInGridsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The albums and playlists on Home and in \"Show all\"'**
  String get coverSizeInGridsSubtitle;

  /// No description provided for @transitionStyle.
  ///
  /// In en, this message translates to:
  /// **'Transition style'**
  String get transitionStyle;

  /// No description provided for @transitionStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Coordinated page, tab and player transitions'**
  String get transitionStyleSubtitle;

  /// No description provided for @transitionSpeed.
  ///
  /// In en, this message translates to:
  /// **'Transition speed'**
  String get transitionSpeed;

  /// No description provided for @transitionSpeedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a brisk or more relaxed pace'**
  String get transitionSpeedSubtitle;

  /// No description provided for @animations.
  ///
  /// In en, this message translates to:
  /// **'Animations'**
  String get animations;

  /// No description provided for @animationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reduced keeps quick fades only. Full follows your system when it asks for less motion'**
  String get animationsSubtitle;

  /// No description provided for @window.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get window;

  /// No description provided for @desktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Desktop only'**
  String get desktopOnly;

  /// No description provided for @windowButtons.
  ///
  /// In en, this message translates to:
  /// **'Window buttons'**
  String get windowButtons;

  /// No description provided for @windowButtonsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Minimize, maximize and close in the title bar. Turn off with a tiling window manager'**
  String get windowButtonsSubtitle;

  /// No description provided for @resetLayout.
  ///
  /// In en, this message translates to:
  /// **'Reset layout to default'**
  String get resetLayout;

  /// No description provided for @dragToReorderSections.
  ///
  /// In en, this message translates to:
  /// **'Drag the handle to put sections in a different order'**
  String get dragToReorderSections;

  /// No description provided for @audioVisualizer.
  ///
  /// In en, this message translates to:
  /// **'Audio visualizer'**
  String get audioVisualizer;

  /// No description provided for @audioVisualizerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shapes that move with the music around the cover and under it'**
  String get audioVisualizerSubtitle;

  /// No description provided for @visualizerStyle.
  ///
  /// In en, this message translates to:
  /// **'Visualizer style'**
  String get visualizerStyle;

  /// No description provided for @visualizerStyleBackground.
  ///
  /// In en, this message translates to:
  /// **'A strip under the song. Pulse, Orbit and Petals ring the cover: pick Square or Flower for them'**
  String get visualizerStyleBackground;

  /// No description provided for @visualizerStyleRings.
  ///
  /// In en, this message translates to:
  /// **'Rings the cover'**
  String get visualizerStyleRings;

  /// No description provided for @visualizerStyleEdge.
  ///
  /// In en, this message translates to:
  /// **'Moves along the cover\'s edge, with a strip under the song'**
  String get visualizerStyleEdge;

  /// No description provided for @radiusMovement.
  ///
  /// In en, this message translates to:
  /// **'Radius movement'**
  String get radiusMovement;

  /// No description provided for @radiusMovementSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · How far the shape expands with the music'**
  String radiusMovementSubtitle(String percent);

  /// No description provided for @lineThickness.
  ///
  /// In en, this message translates to:
  /// **'Line thickness'**
  String get lineThickness;

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String signedInAs(String name);

  /// No description provided for @ytSignedInBody.
  ///
  /// In en, this message translates to:
  /// **'Signed in. Your likes, playlists and followed artists are here.'**
  String get ytSignedInBody;

  /// No description provided for @ytSignedOutBody.
  ///
  /// In en, this message translates to:
  /// **'Not signed in. Search and the public home work without an account.'**
  String get ytSignedOutBody;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @addToYtHistory.
  ///
  /// In en, this message translates to:
  /// **'Add songs you play to your YouTube Music history'**
  String get addToYtHistory;

  /// No description provided for @addToYtHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Like the official app, so YouTube Music keeps learning what you like.'**
  String get addToYtHistorySubtitle;

  /// No description provided for @musixmatchLyrics.
  ///
  /// In en, this message translates to:
  /// **'Musixmatch lyrics'**
  String get musixmatchLyrics;

  /// No description provided for @musixmatchLyricsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find word-by-word lyrics when other sources have none'**
  String get musixmatchLyricsSubtitle;

  /// No description provided for @discordRichPresence.
  ///
  /// In en, this message translates to:
  /// **'Discord Rich Presence'**
  String get discordRichPresence;

  /// No description provided for @discordRichPresenceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show what you\'re listening to on your Discord profile'**
  String get discordRichPresenceSubtitle;

  /// No description provided for @discordAccount.
  ///
  /// In en, this message translates to:
  /// **'Discord account'**
  String get discordAccount;

  /// No description provided for @discordConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect Discord'**
  String get discordConnect;

  /// No description provided for @discordDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get discordDisconnect;

  /// No description provided for @discordLinkConnected.
  ///
  /// In en, this message translates to:
  /// **'Linked. What you play shows on your Discord profile.'**
  String get discordLinkConnected;

  /// No description provided for @discordLinkDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Link your Discord account once and your presence works like on a computer.'**
  String get discordLinkDisconnected;

  /// No description provided for @discordLinkConnecting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Discord…'**
  String get discordLinkConnecting;

  /// No description provided for @discordLinkOffline.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach Discord right now. Trying again.'**
  String get discordLinkOffline;

  /// No description provided for @discordLinkRevoked.
  ///
  /// In en, this message translates to:
  /// **'Discord access was removed. Connect again to bring your presence back.'**
  String get discordLinkRevoked;

  /// No description provided for @discordLinkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This build doesn\'t include Discord\'s SDK.'**
  String get discordLinkUnavailable;

  /// No description provided for @betterLyricsKey.
  ///
  /// In en, this message translates to:
  /// **'Better Lyrics API key'**
  String get betterLyricsKey;

  /// No description provided for @betterLyricsKeyOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional. Lets Better Lyrics find lyrics it hasn\'t saved yet, if you have a key.'**
  String get betterLyricsKeyOptional;

  /// No description provided for @betterLyricsKeyAdded.
  ///
  /// In en, this message translates to:
  /// **'Added. Better Lyrics can find lyrics it hasn\'t saved yet.'**
  String get betterLyricsKeyAdded;

  /// No description provided for @crumbsThen.
  ///
  /// In en, this message translates to:
  /// **'{crumbs}, then {current}'**
  String crumbsThen(String crumbs, String current);

  /// No description provided for @crumbsJoin.
  ///
  /// In en, this message translates to:
  /// **', then '**
  String get crumbsJoin;

  /// No description provided for @betterLyricsKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Better Lyrics says this key isn\'t valid.'**
  String get betterLyricsKeyInvalid;

  /// No description provided for @betterLyricsUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Better Lyrics to check the key. Try again.'**
  String get betterLyricsUnreachable;

  /// No description provided for @betterLyricsKeyBody.
  ///
  /// In en, this message translates to:
  /// **'Without a key, lyrics from Better Lyrics still work for every song it has saved. Better Lyrics isn\'t giving out new keys right now.'**
  String get betterLyricsKeyBody;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKey;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @statsNothingPlaying.
  ///
  /// In en, this message translates to:
  /// **'Nothing is playing.'**
  String get statsNothingPlaying;

  /// No description provided for @statsOtherDevice.
  ///
  /// In en, this message translates to:
  /// **'Playing on another device: the stats come from the device playing.'**
  String get statsOtherDevice;

  /// No description provided for @waitingForAudio.
  ///
  /// In en, this message translates to:
  /// **'Waiting for audio…'**
  String get waitingForAudio;

  /// No description provided for @statsCopied.
  ///
  /// In en, this message translates to:
  /// **'Stats copied'**
  String get statsCopied;

  /// No description provided for @copyStats.
  ///
  /// In en, this message translates to:
  /// **'Copy stats'**
  String get copyStats;

  /// No description provided for @statsHint.
  ///
  /// In en, this message translates to:
  /// **'Updates every second. Copy them to paste into a bug report.'**
  String get statsHint;

  /// No description provided for @themeLegacy.
  ///
  /// In en, this message translates to:
  /// **'Legacy'**
  String get themeLegacy;

  /// No description provided for @themeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get themeDefault;

  /// No description provided for @themeMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get themeMonochrome;

  /// No description provided for @modeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get modeDark;

  /// No description provided for @modeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get modeLight;

  /// No description provided for @modeBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get modeBlack;

  /// No description provided for @modeSystem.
  ///
  /// In en, this message translates to:
  /// **'Match system'**
  String get modeSystem;

  /// No description provided for @accentTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get accentTheme;

  /// No description provided for @accentTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get accentTeal;

  /// No description provided for @accentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// No description provided for @accentBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get accentBlue;

  /// No description provided for @accentViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get accentViolet;

  /// No description provided for @accentPink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get accentPink;

  /// No description provided for @accentOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get accentOrange;

  /// No description provided for @accentWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get accentWhite;

  /// No description provided for @customEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get customEllipsis;

  /// No description provided for @coverColorPlayer.
  ///
  /// In en, this message translates to:
  /// **'Player only'**
  String get coverColorPlayer;

  /// No description provided for @coverColorApp.
  ///
  /// In en, this message translates to:
  /// **'Whole app'**
  String get coverColorApp;

  /// No description provided for @npBgSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get npBgSimple;

  /// No description provided for @npBgBlurredCover.
  ///
  /// In en, this message translates to:
  /// **'Blurred cover'**
  String get npBgBlurredCover;

  /// No description provided for @npBgMusicVideo.
  ///
  /// In en, this message translates to:
  /// **'Music video'**
  String get npBgMusicVideo;

  /// No description provided for @npBgMusicVideoHint.
  ///
  /// In en, this message translates to:
  /// **'The song\'s music video, when it has one'**
  String get npBgMusicVideoHint;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @matugenColors.
  ///
  /// In en, this message translates to:
  /// **'Matugen colors'**
  String get matugenColors;

  /// No description provided for @matugenChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a generated JSON file. Colors update automatically.'**
  String get matugenChoose;

  /// No description provided for @matugenFollowing.
  ///
  /// In en, this message translates to:
  /// **'Following generated colors automatically'**
  String get matugenFollowing;

  /// No description provided for @matugenFind.
  ///
  /// In en, this message translates to:
  /// **'Find generated colors automatically'**
  String get matugenFind;

  /// No description provided for @coloursFromCover.
  ///
  /// In en, this message translates to:
  /// **'Colours come from the cover of what\'s playing'**
  String get coloursFromCover;

  /// No description provided for @backgroundColour.
  ///
  /// In en, this message translates to:
  /// **'Background colour'**
  String get backgroundColour;

  /// No description provided for @backgroundColourSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Panels, cards and menus are worked out from it'**
  String get backgroundColourSubtitle;

  /// No description provided for @textColour.
  ///
  /// In en, this message translates to:
  /// **'Text colour'**
  String get textColour;

  /// No description provided for @textColourAuto.
  ///
  /// In en, this message translates to:
  /// **'Chosen to suit the background'**
  String get textColourAuto;

  /// No description provided for @textColourAdjusted.
  ///
  /// In en, this message translates to:
  /// **'Lightened or darkened where it would be hard to read'**
  String get textColourAdjusted;

  /// No description provided for @automatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get automatic;

  /// No description provided for @mode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get mode;

  /// No description provided for @modeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Light or dark, for every theme'**
  String get modeSubtitle;

  /// No description provided for @accentColour.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accentColour;

  /// No description provided for @coloursFromCoverArt.
  ///
  /// In en, this message translates to:
  /// **'Colours from cover art'**
  String get coloursFromCoverArt;

  /// No description provided for @coverColorOffNote.
  ///
  /// In en, this message translates to:
  /// **'Colours stay as the theme has them'**
  String get coverColorOffNote;

  /// No description provided for @coverColorPlayerNote.
  ///
  /// In en, this message translates to:
  /// **'Tint the player and pages with the colour of what\'s playing'**
  String get coverColorPlayerNote;

  /// No description provided for @coverColorAppNote.
  ///
  /// In en, this message translates to:
  /// **'The whole app takes the colour of what\'s playing'**
  String get coverColorAppNote;

  /// No description provided for @colourStrength.
  ///
  /// In en, this message translates to:
  /// **'Colour strength'**
  String get colourStrength;

  /// No description provided for @colourStrengthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How much of the cover\'s colour shows in backgrounds and panels'**
  String get colourStrengthSubtitle;

  /// No description provided for @strengthSubtle.
  ///
  /// In en, this message translates to:
  /// **'Subtle'**
  String get strengthSubtle;

  /// No description provided for @strengthStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get strengthStrong;

  /// No description provided for @highContrast.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get highContrast;

  /// No description provided for @highContrastSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Brighter text and clearer edges, easier to read'**
  String get highContrastSubtitle;

  /// No description provided for @textSizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Body text, in pixels; titles and labels grow with it. {size} px is the default'**
  String textSizeSubtitle(int size);

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @openFontsFolder.
  ///
  /// In en, this message translates to:
  /// **'Open the fonts folder (put .ttf or .otf files here)'**
  String get openFontsFolder;

  /// No description provided for @nowPlayingBackground.
  ///
  /// In en, this message translates to:
  /// **'Now playing background'**
  String get nowPlayingBackground;

  /// No description provided for @nowPlayingBackgroundSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only the Now Playing and expanded player pages'**
  String get nowPlayingBackgroundSubtitle;

  /// No description provided for @frostedGlass.
  ///
  /// In en, this message translates to:
  /// **'Frosted glass'**
  String get frostedGlass;

  /// No description provided for @frostedGlassSubtitle.
  ///
  /// In en, this message translates to:
  /// **'See-through, blurred mini player and tab bar. Uses a little more GPU'**
  String get frostedGlassSubtitle;

  /// No description provided for @blurStrength.
  ///
  /// In en, this message translates to:
  /// **'Blur strength'**
  String get blurStrength;

  /// No description provided for @componentOpacity.
  ///
  /// In en, this message translates to:
  /// **'Component opacity'**
  String get componentOpacity;

  /// No description provided for @componentOpacitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'See-through backgrounds with the desktop blurred behind them. Text, covers and controls stay solid'**
  String get componentOpacitySubtitle;

  /// No description provided for @backgroundOpacity.
  ///
  /// In en, this message translates to:
  /// **'Background opacity'**
  String get backgroundOpacity;

  /// No description provided for @backgroundOpacityAndroid.
  ///
  /// In en, this message translates to:
  /// **'Below 100% your wallpaper shows through'**
  String get backgroundOpacityAndroid;

  /// No description provided for @backgroundOpacityDesktop.
  ///
  /// In en, this message translates to:
  /// **'Below 100% the desktop shows through, blurred where the system can (Windows 11, macOS, Hyprland, KDE)'**
  String get backgroundOpacityDesktop;

  /// No description provided for @resetToDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get resetToDefault;

  /// No description provided for @couldntLoadFont.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load {font}.'**
  String couldntLoadFont(String font);

  /// No description provided for @searchFonts.
  ///
  /// In en, this message translates to:
  /// **'Search fonts on this device'**
  String get searchFonts;

  /// No description provided for @riflaysOwnFont.
  ///
  /// In en, this message translates to:
  /// **'Riflay\'s own font'**
  String get riflaysOwnFont;

  /// No description provided for @fontFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files (weights and styles)}}'**
  String fontFiles(int count);

  /// No description provided for @defaultThemeFollows.
  ///
  /// In en, this message translates to:
  /// **'Default theme, follows the song that is playing'**
  String get defaultThemeFollows;

  /// No description provided for @themeNamed.
  ///
  /// In en, this message translates to:
  /// **'{name} theme'**
  String themeNamed(String name);

  /// No description provided for @smaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get smaller;

  /// No description provided for @larger.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get larger;

  /// No description provided for @levelingPerSong.
  ///
  /// In en, this message translates to:
  /// **'Per song'**
  String get levelingPerSong;

  /// No description provided for @levelingPerAlbum.
  ///
  /// In en, this message translates to:
  /// **'Per album'**
  String get levelingPerAlbum;

  /// No description provided for @bufferLow.
  ///
  /// In en, this message translates to:
  /// **'Low latency'**
  String get bufferLow;

  /// No description provided for @bufferStable.
  ///
  /// In en, this message translates to:
  /// **'Extra stable'**
  String get bufferStable;

  /// No description provided for @monoOff.
  ///
  /// In en, this message translates to:
  /// **'Off (stereo)'**
  String get monoOff;

  /// No description provided for @monoBoth.
  ///
  /// In en, this message translates to:
  /// **'Both ears'**
  String get monoBoth;

  /// No description provided for @monoLeft.
  ///
  /// In en, this message translates to:
  /// **'Left ear only'**
  String get monoLeft;

  /// No description provided for @monoRight.
  ///
  /// In en, this message translates to:
  /// **'Right ear only'**
  String get monoRight;

  /// No description provided for @eqFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get eqFlat;

  /// No description provided for @eqBassBoost.
  ///
  /// In en, this message translates to:
  /// **'Bass boost'**
  String get eqBassBoost;

  /// No description provided for @eqBassCut.
  ///
  /// In en, this message translates to:
  /// **'Bass cut'**
  String get eqBassCut;

  /// No description provided for @eqTrebleBoost.
  ///
  /// In en, this message translates to:
  /// **'Treble boost'**
  String get eqTrebleBoost;

  /// No description provided for @eqVocal.
  ///
  /// In en, this message translates to:
  /// **'Vocal'**
  String get eqVocal;

  /// No description provided for @eqRock.
  ///
  /// In en, this message translates to:
  /// **'Rock'**
  String get eqRock;

  /// No description provided for @eqPop.
  ///
  /// In en, this message translates to:
  /// **'Pop'**
  String get eqPop;

  /// No description provided for @eqJazz.
  ///
  /// In en, this message translates to:
  /// **'Jazz'**
  String get eqJazz;

  /// No description provided for @eqClassical.
  ///
  /// In en, this message translates to:
  /// **'Classical'**
  String get eqClassical;

  /// No description provided for @eqElectronic.
  ///
  /// In en, this message translates to:
  /// **'Electronic'**
  String get eqElectronic;

  /// No description provided for @eqLoudness.
  ///
  /// In en, this message translates to:
  /// **'Loudness'**
  String get eqLoudness;

  /// No description provided for @dopNote.
  ///
  /// In en, this message translates to:
  /// **'Your DAC takes up to {rate}, and DoP needs 176.4 kHz, so DSD files play as PCM on it'**
  String dopNote(String rate);

  /// No description provided for @systemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get systemDefault;

  /// No description provided for @outputNotConnected.
  ///
  /// In en, this message translates to:
  /// **'The chosen output isn\'t connected, so it plays through the system default for now.'**
  String get outputNotConnected;

  /// No description provided for @cardBusy.
  ///
  /// In en, this message translates to:
  /// **'{card} is busy, so it plays through the system mixer for now.'**
  String cardBusy(String card);

  /// No description provided for @fxRoomCorrection.
  ///
  /// In en, this message translates to:
  /// **'Room correction ({name})'**
  String fxRoomCorrection(String name);

  /// No description provided for @fxEqHeadroom.
  ///
  /// In en, this message translates to:
  /// **'Equalizer headroom'**
  String get fxEqHeadroom;

  /// No description provided for @fxHrtf.
  ///
  /// In en, this message translates to:
  /// **'Virtual speakers (HRTF)'**
  String get fxHrtf;

  /// No description provided for @fxMonoBoth.
  ///
  /// In en, this message translates to:
  /// **'Mono (both ears)'**
  String get fxMonoBoth;

  /// No description provided for @fxMonoLeft.
  ///
  /// In en, this message translates to:
  /// **'Mono (left ear only)'**
  String get fxMonoLeft;

  /// No description provided for @fxMonoRight.
  ///
  /// In en, this message translates to:
  /// **'Mono (right ear only)'**
  String get fxMonoRight;

  /// No description provided for @fxPlugins.
  ///
  /// In en, this message translates to:
  /// **'Audio plugins (Carla)'**
  String get fxPlugins;

  /// No description provided for @removedFromLiked.
  ///
  /// In en, this message translates to:
  /// **'Removed from Liked music'**
  String get removedFromLiked;

  /// No description provided for @addedToLiked.
  ///
  /// In en, this message translates to:
  /// **'Added to Liked music'**
  String get addedToLiked;

  /// No description provided for @renamePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Rename playlist'**
  String get renamePlaylist;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @playlistOnDeviceNote.
  ///
  /// In en, this message translates to:
  /// **'Kept on this device. Can mix your own files and YouTube Music songs.'**
  String get playlistOnDeviceNote;

  /// No description provided for @playlistOnYtNote.
  ///
  /// In en, this message translates to:
  /// **'Saved to your YouTube Music account, on all your devices.'**
  String get playlistOnYtNote;

  /// No description provided for @privacyPrivate.
  ///
  /// In en, this message translates to:
  /// **'Only you can see it.'**
  String get privacyPrivate;

  /// No description provided for @privacyUnlisted.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can see it.'**
  String get privacyUnlisted;

  /// No description provided for @privacyPublic.
  ///
  /// In en, this message translates to:
  /// **'Anyone can find and see it.'**
  String get privacyPublic;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @saveToYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'Save to YouTube Music'**
  String get saveToYoutubeMusic;

  /// No description provided for @lookingUpOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'Looking up {count} songs on YouTube Music…'**
  String lookingUpOnYoutubeMusic(int count);

  /// No description provided for @notFoundOnYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'{count} couldn\'t be found on YouTube Music'**
  String notFoundOnYoutubeMusic(int count);

  /// No description provided for @createdInYt.
  ///
  /// In en, this message translates to:
  /// **'Created \"{title}\" in YouTube Music'**
  String createdInYt(String title);

  /// No description provided for @createdPlaylistWith.
  ///
  /// In en, this message translates to:
  /// **'Created \"{title}\" with {count} songs'**
  String createdPlaylistWith(String title, int count);

  /// No description provided for @createdPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Created \"{title}\"'**
  String createdPlaylist(String title);

  /// No description provided for @removedFromThisPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Removed from this playlist'**
  String get removedFromThisPlaylist;

  /// No description provided for @makeUnlistedQuestion.
  ///
  /// In en, this message translates to:
  /// **'Make it unlisted?'**
  String get makeUnlistedQuestion;

  /// No description provided for @makeUnlistedBody.
  ///
  /// In en, this message translates to:
  /// **'Friends can only join a playlist that isn\'t private. It will become unlisted: hidden from search, but anyone with the link can see it.'**
  String get makeUnlistedBody;

  /// No description provided for @makeUnlisted.
  ///
  /// In en, this message translates to:
  /// **'Make unlisted'**
  String get makeUnlisted;

  /// No description provided for @inviteFriends.
  ///
  /// In en, this message translates to:
  /// **'Invite friends'**
  String get inviteFriends;

  /// No description provided for @inviteLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'The link is copied. Send it to your friends: anyone who opens it can add songs.'**
  String get inviteLinkCopied;

  /// No description provided for @copyAgain.
  ///
  /// In en, this message translates to:
  /// **'Copy again'**
  String get copyAgain;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @stopSharingQuestion.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing?'**
  String get stopSharingQuestion;

  /// No description provided for @stopSharingBody.
  ///
  /// In en, this message translates to:
  /// **'Friends won\'t be able to add songs any more, and old invite links stop working.'**
  String get stopSharingBody;

  /// No description provided for @stopSharing.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get stopSharing;

  /// No description provided for @onlyYouCanAdd.
  ///
  /// In en, this message translates to:
  /// **'Only you can add songs now'**
  String get onlyYouCanAdd;

  /// No description provided for @joinSharedPlaylistBody.
  ///
  /// In en, this message translates to:
  /// **'Paste the invite link a friend sent you. You\'ll both be able to add songs.'**
  String get joinSharedPlaylistBody;

  /// No description provided for @inviteLink.
  ///
  /// In en, this message translates to:
  /// **'Invite link'**
  String get inviteLink;

  /// No description provided for @notAnInviteLink.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t an invite link'**
  String get notAnInviteLink;

  /// No description provided for @join.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// No description provided for @unfollowedName.
  ///
  /// In en, this message translates to:
  /// **'Unfollowed {name}'**
  String unfollowedName(String name);

  /// No description provided for @followingName.
  ///
  /// In en, this message translates to:
  /// **'Following {name}'**
  String followingName(String name);

  /// No description provided for @downloadFailedTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Download failed, try again'**
  String get downloadFailedTryAgain;

  /// No description provided for @downloadHoldTooltip.
  ///
  /// In en, this message translates to:
  /// **'Download\nHold to download now as {format}'**
  String downloadHoldTooltip(String format);

  /// No description provided for @downloadingIn.
  ///
  /// In en, this message translates to:
  /// **'Downloading in {format}…'**
  String downloadingIn(String format);

  /// No description provided for @downloadingTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloading {title}…'**
  String downloadingTitle(String title);

  /// No description provided for @thisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get thisMonth;

  /// No description provided for @thisYear.
  ///
  /// In en, this message translates to:
  /// **'This year'**
  String get thisYear;

  /// No description provided for @allTime.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get allTime;

  /// No description provided for @monthJanuary.
  ///
  /// In en, this message translates to:
  /// **'January'**
  String get monthJanuary;

  /// No description provided for @monthFebruary.
  ///
  /// In en, this message translates to:
  /// **'February'**
  String get monthFebruary;

  /// No description provided for @monthMarch.
  ///
  /// In en, this message translates to:
  /// **'March'**
  String get monthMarch;

  /// No description provided for @monthApril.
  ///
  /// In en, this message translates to:
  /// **'April'**
  String get monthApril;

  /// No description provided for @monthMay.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get monthMay;

  /// No description provided for @monthJune.
  ///
  /// In en, this message translates to:
  /// **'June'**
  String get monthJune;

  /// No description provided for @monthJuly.
  ///
  /// In en, this message translates to:
  /// **'July'**
  String get monthJuly;

  /// No description provided for @monthAugust.
  ///
  /// In en, this message translates to:
  /// **'August'**
  String get monthAugust;

  /// No description provided for @monthSeptember.
  ///
  /// In en, this message translates to:
  /// **'September'**
  String get monthSeptember;

  /// No description provided for @monthOctober.
  ///
  /// In en, this message translates to:
  /// **'October'**
  String get monthOctober;

  /// No description provided for @monthNovember.
  ///
  /// In en, this message translates to:
  /// **'November'**
  String get monthNovember;

  /// No description provided for @monthDecember.
  ///
  /// In en, this message translates to:
  /// **'December'**
  String get monthDecember;

  /// No description provided for @monthInitials.
  ///
  /// In en, this message translates to:
  /// **'J F M A M J J A S O N D'**
  String get monthInitials;

  /// No description provided for @monthYear.
  ///
  /// In en, this message translates to:
  /// **'{month} {year}'**
  String monthYear(String month, String year);

  /// No description provided for @monthDay.
  ///
  /// In en, this message translates to:
  /// **'{month} {day}'**
  String monthDay(String month, String day);

  /// No description provided for @durZero.
  ///
  /// In en, this message translates to:
  /// **'0 min'**
  String get durZero;

  /// No description provided for @durOneMin.
  ///
  /// In en, this message translates to:
  /// **'1 min'**
  String get durOneMin;

  /// No description provided for @durMin.
  ///
  /// In en, this message translates to:
  /// **'{m} min'**
  String durMin(String m);

  /// No description provided for @durHours.
  ///
  /// In en, this message translates to:
  /// **'{h} h'**
  String durHours(String h);

  /// No description provided for @durHoursMin.
  ///
  /// In en, this message translates to:
  /// **'{h} h {m} min'**
  String durHoursMin(String h, String m);

  /// No description provided for @wrapSoFar.
  ///
  /// In en, this message translates to:
  /// **'{month} so far'**
  String wrapSoFar(String month);

  /// No description provided for @playFewSongsWrap.
  ///
  /// In en, this message translates to:
  /// **'Play a few songs to see your Wrap.'**
  String get playFewSongsWrap;

  /// No description provided for @notEnoughForWrap.
  ///
  /// In en, this message translates to:
  /// **'There is not enough listening in {month} for a Wrap.'**
  String notEnoughForWrap(String month);

  /// No description provided for @wrapCaption.
  ///
  /// In en, this message translates to:
  /// **'My {month} on Riflay: {listened} of music. Top song: {song}. Top artist: {artist}.'**
  String wrapCaption(String month, String listened, String song, String artist);

  /// No description provided for @wrapCaptionStreak.
  ///
  /// In en, this message translates to:
  /// **'🔥 {count} days in a row.'**
  String wrapCaptionStreak(int count);

  /// No description provided for @savedFile.
  ///
  /// In en, this message translates to:
  /// **'Saved {file}'**
  String savedFile(String file);

  /// No description provided for @couldntSaveImage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the image'**
  String get couldntSaveImage;

  /// No description provided for @savedCaptionCopied.
  ///
  /// In en, this message translates to:
  /// **'Saved {file}; the caption is copied'**
  String savedCaptionCopied(String file);

  /// No description provided for @saveImage.
  ///
  /// In en, this message translates to:
  /// **'Save image'**
  String get saveImage;

  /// No description provided for @weekdayMonday.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get weekdayMonday;

  /// No description provided for @weekdayTuesday.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get weekdayTuesday;

  /// No description provided for @weekdayWednesday.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get weekdayWednesday;

  /// No description provided for @weekdayThursday.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get weekdayThursday;

  /// No description provided for @weekdayFriday.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get weekdayFriday;

  /// No description provided for @weekdaySaturday.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get weekdaySaturday;

  /// No description provided for @weekdaySunday.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get weekdaySunday;

  /// No description provided for @weekdayMonthDay.
  ///
  /// In en, this message translates to:
  /// **'{weekday}, {month} {day}'**
  String weekdayMonthDay(String weekday, String month, String day);

  /// No description provided for @wrapSoFarKicker.
  ///
  /// In en, this message translates to:
  /// **'Your Wrap so far'**
  String get wrapSoFarKicker;

  /// No description provided for @wrapMonthlyKicker.
  ///
  /// In en, this message translates to:
  /// **'Your monthly Wrap'**
  String get wrapMonthlyKicker;

  /// No description provided for @wrapMonthInMusic.
  ///
  /// In en, this message translates to:
  /// **'Your {month} in music'**
  String wrapMonthInMusic(String month);

  /// No description provided for @wrapUpTo.
  ///
  /// In en, this message translates to:
  /// **'Up to {day}'**
  String wrapUpTo(String day);

  /// No description provided for @wrapListenedFor.
  ///
  /// In en, this message translates to:
  /// **'You listened for'**
  String get wrapListenedFor;

  /// No description provided for @wrapAcross.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{across 1 play in {month}.} other{across {count} plays in {month}.}}'**
  String wrapAcross(int count, String month);

  /// No description provided for @wrapAcrossSoFar.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{across 1 play so far in {month}.} other{across {count} plays so far in {month}.}}'**
  String wrapAcrossSoFar(int count, String month);

  /// No description provided for @wrapSummary.
  ///
  /// In en, this message translates to:
  /// **'Top song: {song}\nTop artist: {artist}\n{songs, plural, =1{1 song} other{{songs} songs}}, {artists, plural, =1{1 artist} other{{artists} artists}}'**
  String wrapSummary(int songs, int artists, String song, String artist);

  /// No description provided for @wrapYouPlayed.
  ///
  /// In en, this message translates to:
  /// **'You played'**
  String get wrapYouPlayed;

  /// No description provided for @songsPlural.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 song} other{{count} songs}}'**
  String songsPlural(int count);

  /// No description provided for @wrapByArtists.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{by 1 artist.} other{by {count} artists.}}'**
  String wrapByArtists(int count);

  /// No description provided for @wrapTopSong.
  ///
  /// In en, this message translates to:
  /// **'Your top song'**
  String get wrapTopSong;

  /// No description provided for @playsPlural.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 play} other{{count} plays}}'**
  String playsPlural(int count);

  /// No description provided for @wrapTopSongs.
  ///
  /// In en, this message translates to:
  /// **'Your top songs'**
  String get wrapTopSongs;

  /// No description provided for @wrapTopArtist.
  ///
  /// In en, this message translates to:
  /// **'Your top artist'**
  String get wrapTopArtist;

  /// No description provided for @wrapTopArtists.
  ///
  /// In en, this message translates to:
  /// **'Your top artists'**
  String get wrapTopArtists;

  /// No description provided for @wrapTopAlbum.
  ///
  /// In en, this message translates to:
  /// **'Your top album'**
  String get wrapTopAlbum;

  /// No description provided for @wrapBiggestDay.
  ///
  /// In en, this message translates to:
  /// **'Your biggest day'**
  String get wrapBiggestDay;

  /// No description provided for @wrapOfMusic.
  ///
  /// In en, this message translates to:
  /// **'{listened} of music.'**
  String wrapOfMusic(String listened);

  /// No description provided for @wrapStreakGoing.
  ///
  /// In en, this message translates to:
  /// **'Your streak, still going'**
  String get wrapStreakGoing;

  /// No description provided for @wrapLongestStreak.
  ///
  /// In en, this message translates to:
  /// **'Your longest streak'**
  String get wrapLongestStreak;

  /// No description provided for @daysInARow.
  ///
  /// In en, this message translates to:
  /// **'{count} days in a row'**
  String daysInARow(int count);

  /// No description provided for @wrapListenedOnDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{You listened on {listened} of 1 day.} other{You listened on {listened} of {count} days.}}'**
  String wrapListenedOnDays(int listened, int count);

  /// No description provided for @wrapListenedOnDaysSoFar.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{You listened on {listened} of 1 day so far.} other{You listened on {listened} of {count} days so far.}}'**
  String wrapListenedOnDaysSoFar(int listened, int count);

  /// No description provided for @wrapMostReplayed.
  ///
  /// In en, this message translates to:
  /// **'Most replayed'**
  String get wrapMostReplayed;

  /// No description provided for @wrapPlayedTimesOn.
  ///
  /// In en, this message translates to:
  /// **'{artist}\nPlayed {count} times on {day}.'**
  String wrapPlayedTimesOn(String artist, int count, String day);

  /// No description provided for @wrapTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get wrapTheme;

  /// No description provided for @wrapThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Wrap theme'**
  String get wrapThemeTitle;

  /// No description provided for @wrapThemeCover.
  ///
  /// In en, this message translates to:
  /// **'Cover glow'**
  String get wrapThemeCover;

  /// No description provided for @wrapThemeCoverColors.
  ///
  /// In en, this message translates to:
  /// **'Cover colours'**
  String get wrapThemeCoverColors;

  /// No description provided for @wrapThemeNeon.
  ///
  /// In en, this message translates to:
  /// **'Neon'**
  String get wrapThemeNeon;

  /// No description provided for @wrapThemeVaporwave.
  ///
  /// In en, this message translates to:
  /// **'Vaporwave'**
  String get wrapThemeVaporwave;

  /// No description provided for @wrapThemeEditorial.
  ///
  /// In en, this message translates to:
  /// **'Editorial'**
  String get wrapThemeEditorial;

  /// No description provided for @wrapThemeCassette.
  ///
  /// In en, this message translates to:
  /// **'Cassette'**
  String get wrapThemeCassette;

  /// No description provided for @wrapThemeVinyl.
  ///
  /// In en, this message translates to:
  /// **'Vinyl'**
  String get wrapThemeVinyl;

  /// No description provided for @wrapThemePoster.
  ///
  /// In en, this message translates to:
  /// **'80s poster'**
  String get wrapThemePoster;

  /// No description provided for @wrapThemeMono.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get wrapThemeMono;

  /// No description provided for @wrapThemePastel.
  ///
  /// In en, this message translates to:
  /// **'Pastel'**
  String get wrapThemePastel;

  /// No description provided for @wrapThemeGalaxy.
  ///
  /// In en, this message translates to:
  /// **'Galaxy'**
  String get wrapThemeGalaxy;

  /// No description provided for @wrapThemeRiso.
  ///
  /// In en, this message translates to:
  /// **'Risograph'**
  String get wrapThemeRiso;

  /// No description provided for @wrapThemeTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get wrapThemeTerminal;

  /// No description provided for @wrapThemeAurora.
  ///
  /// In en, this message translates to:
  /// **'Aurora'**
  String get wrapThemeAurora;

  /// No description provided for @wrapNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get wrapNext;

  /// No description provided for @wrapShareStory.
  ///
  /// In en, this message translates to:
  /// **'Share this story'**
  String get wrapShareStory;

  /// No description provided for @wrapSetupTime.
  ///
  /// In en, this message translates to:
  /// **'Music filled a lot of your {month}'**
  String wrapSetupTime(String month);

  /// No description provided for @wrapSetupTimeSub.
  ///
  /// In en, this message translates to:
  /// **'We kept count.'**
  String get wrapSetupTimeSub;

  /// No description provided for @wrapSetupSong.
  ///
  /// In en, this message translates to:
  /// **'One song kept coming back'**
  String get wrapSetupSong;

  /// No description provided for @wrapSetupSongSub.
  ///
  /// In en, this message translates to:
  /// **'Guess which?'**
  String get wrapSetupSongSub;

  /// No description provided for @wrapSetupArtist.
  ///
  /// In en, this message translates to:
  /// **'And one artist stood out'**
  String get wrapSetupArtist;

  /// No description provided for @wrapSetupArtistSub.
  ///
  /// In en, this message translates to:
  /// **'You already know who.'**
  String get wrapSetupArtistSub;

  /// No description provided for @wrapQuizRight.
  ///
  /// In en, this message translates to:
  /// **'You got it.'**
  String get wrapQuizRight;

  /// No description provided for @wrapQuizWrong.
  ///
  /// In en, this message translates to:
  /// **'Not quite.'**
  String get wrapQuizWrong;

  /// No description provided for @wrapSetupAge.
  ///
  /// In en, this message translates to:
  /// **'How old is your taste in music?'**
  String get wrapSetupAge;

  /// No description provided for @wrapSetupAgeSub.
  ///
  /// In en, this message translates to:
  /// **'Take a guess.'**
  String get wrapSetupAgeSub;

  /// No description provided for @wrapQuizYears.
  ///
  /// In en, this message translates to:
  /// **'{age} years'**
  String wrapQuizYears(int age);

  /// No description provided for @wrapNewThisMonth.
  ///
  /// In en, this message translates to:
  /// **'New this month'**
  String get wrapNewThisMonth;

  /// No description provided for @wrapYearlyKicker.
  ///
  /// In en, this message translates to:
  /// **'Your yearly Wrap'**
  String get wrapYearlyKicker;

  /// No description provided for @wrapNewThisYear.
  ///
  /// In en, this message translates to:
  /// **'New this year'**
  String get wrapNewThisYear;

  /// No description provided for @wrapLongestStreakOf.
  ///
  /// In en, this message translates to:
  /// **'Your longest streak of {year}'**
  String wrapLongestStreakOf(String year);

  /// No description provided for @yourYearlyWraps.
  ///
  /// In en, this message translates to:
  /// **'Your yearly Wraps'**
  String get yourYearlyWraps;

  /// No description provided for @thisYearUpToNow.
  ///
  /// In en, this message translates to:
  /// **'This year, up to now'**
  String get thisYearUpToNow;

  /// No description provided for @newSongsPlural.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new song} other{{count} new songs}}'**
  String newSongsPlural(int count);

  /// No description provided for @wrapStayedWithKnown.
  ///
  /// In en, this message translates to:
  /// **'You stayed with the songs you know.'**
  String get wrapStayedWithKnown;

  /// No description provided for @wrapNeverPlayed.
  ///
  /// In en, this message translates to:
  /// **'Songs you had never played before.'**
  String get wrapNeverPlayed;

  /// No description provided for @wrapNewCount.
  ///
  /// In en, this message translates to:
  /// **', {count} new'**
  String wrapNewCount(int count);

  /// No description provided for @madeWithRiflay.
  ///
  /// In en, this message translates to:
  /// **'Made with Riflay'**
  String get madeWithRiflay;

  /// No description provided for @yourListening.
  ///
  /// In en, this message translates to:
  /// **'Your listening'**
  String get yourListening;

  /// No description provided for @yourListeningBody.
  ///
  /// In en, this message translates to:
  /// **'Worked out from songs you played for 30 seconds or more. It stays on this device.'**
  String get yourListeningBody;

  /// No description provided for @listeningTime.
  ///
  /// In en, this message translates to:
  /// **'Listening time'**
  String get listeningTime;

  /// No description provided for @topSongs.
  ///
  /// In en, this message translates to:
  /// **'Top songs'**
  String get topSongs;

  /// No description provided for @topArtists.
  ///
  /// In en, this message translates to:
  /// **'Top artists'**
  String get topArtists;

  /// No description provided for @topAlbums.
  ///
  /// In en, this message translates to:
  /// **'Top albums'**
  String get topAlbums;

  /// No description provided for @yourMonthlyWraps.
  ///
  /// In en, this message translates to:
  /// **'Your monthly Wraps'**
  String get yourMonthlyWraps;

  /// No description provided for @thisMonthUpToNow.
  ///
  /// In en, this message translates to:
  /// **'This month up to now'**
  String get thisMonthUpToNow;

  /// No description provided for @playFewSongsWrapShort.
  ///
  /// In en, this message translates to:
  /// **'Play a few songs to see your Wrap'**
  String get playFewSongsWrapShort;

  /// No description provided for @couldntFindSong.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find {title}'**
  String couldntFindSong(String title);

  /// No description provided for @statsNothingYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet. Songs you listen to for 30 seconds or more will show up.'**
  String get statsNothingYet;

  /// No description provided for @historyOff.
  ///
  /// In en, this message translates to:
  /// **'Your listening history is off. Turn it on in Settings › Library & downloads › Listening history & Wrap.'**
  String get historyOff;

  /// No description provided for @listeningTimeChart.
  ///
  /// In en, this message translates to:
  /// **'Listening time chart. {bars}'**
  String listeningTimeChart(String bars);

  /// No description provided for @listeningWith.
  ///
  /// In en, this message translates to:
  /// **'Listening with {host}'**
  String listeningWith(String host);

  /// No description provided for @aFriend.
  ///
  /// In en, this message translates to:
  /// **'a friend'**
  String get aFriend;

  /// No description provided for @hosting.
  ///
  /// In en, this message translates to:
  /// **'Hosting'**
  String get hosting;

  /// No description provided for @publicRooms.
  ///
  /// In en, this message translates to:
  /// **'Public rooms'**
  String get publicRooms;

  /// No description provided for @publicRoomsHint.
  ///
  /// In en, this message translates to:
  /// **'Rooms people anywhere opened to everyone. Tap one to listen along.'**
  String get publicRoomsHint;

  /// No description provided for @lookingForPublicRooms.
  ///
  /// In en, this message translates to:
  /// **'Looking for public rooms…'**
  String get lookingForPublicRooms;

  /// No description provided for @noPublicRooms.
  ///
  /// In en, this message translates to:
  /// **'No public rooms right now. Start a session Anywhere and switch on Public room.'**
  String get noPublicRooms;

  /// No description provided for @publicRoomsUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the public rooms right now.'**
  String get publicRoomsUnreachable;

  /// No description provided for @publicRoom.
  ///
  /// In en, this message translates to:
  /// **'Public room'**
  String get publicRoom;

  /// No description provided for @publicRoomSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Anyone with Riflay sees this room, your name and the song, and can join'**
  String get publicRoomSubtitle;

  /// No description provided for @askToJoin.
  ///
  /// In en, this message translates to:
  /// **'Ask before letting people in'**
  String get askToJoin;

  /// No description provided for @askToJoinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'You let each person in yourself'**
  String get askToJoinSubtitle;

  /// No description provided for @roomLimit.
  ///
  /// In en, this message translates to:
  /// **'Room limit'**
  String get roomLimit;

  /// No description provided for @noLimit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get noLimit;

  /// No description provided for @guestsLimit.
  ///
  /// In en, this message translates to:
  /// **'{count} people'**
  String guestsLimit(int count);

  /// No description provided for @nameWantsToJoin.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to join'**
  String nameWantsToJoin(String name);

  /// No description provided for @letIn.
  ///
  /// In en, this message translates to:
  /// **'Let in'**
  String get letIn;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @waitingToBeLetIn.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the host to let you in…'**
  String get waitingToBeLetIn;

  /// No description provided for @joinDeclined.
  ///
  /// In en, this message translates to:
  /// **'The host didn\'t let you in.'**
  String get joinDeclined;

  /// No description provided for @roomFull.
  ///
  /// In en, this message translates to:
  /// **'This room is full.'**
  String get roomFull;

  /// No description provided for @roomFullShort.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get roomFullShort;

  /// No description provided for @askFirstShort.
  ///
  /// In en, this message translates to:
  /// **'Asks first'**
  String get askFirstShort;

  /// No description provided for @removedFromRoom.
  ///
  /// In en, this message translates to:
  /// **'The host removed you from the room.'**
  String get removedFromRoom;

  /// No description provided for @removeFromRoom.
  ///
  /// In en, this message translates to:
  /// **'Remove from the room'**
  String get removeFromRoom;

  /// No description provided for @blockFromRoom.
  ///
  /// In en, this message translates to:
  /// **'Block for this session'**
  String get blockFromRoom;

  /// No description provided for @hideRoom.
  ///
  /// In en, this message translates to:
  /// **'Hide this room'**
  String get hideRoom;

  /// No description provided for @whatsNewIn.
  ///
  /// In en, this message translates to:
  /// **'New in Riflay {version}'**
  String whatsNewIn(String version);

  /// No description provided for @listeningCount.
  ///
  /// In en, this message translates to:
  /// **'{count} listening'**
  String listeningCount(int count);

  /// No description provided for @couldntConnect.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect. Try again.'**
  String get couldntConnect;

  /// No description provided for @listenTogetherIntro.
  ///
  /// In en, this message translates to:
  /// **'Play YouTube songs together with friends.'**
  String get listenTogetherIntro;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get yourName;

  /// No description provided for @yourNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Friends see it when you join or start a session'**
  String get yourNameHelper;

  /// No description provided for @enterNameFirst.
  ///
  /// In en, this message translates to:
  /// **'Enter your name first'**
  String get enterNameFirst;

  /// No description provided for @sameWifi.
  ///
  /// In en, this message translates to:
  /// **'Same Wi-Fi'**
  String get sameWifi;

  /// No description provided for @anywhere.
  ///
  /// In en, this message translates to:
  /// **'Anywhere'**
  String get anywhere;

  /// No description provided for @anywhereNote.
  ///
  /// In en, this message translates to:
  /// **'Connects through free public servers. Everything is encrypted, but it\'s new and can sometimes fail to connect.'**
  String get anywhereNote;

  /// No description provided for @sameWifiNote.
  ///
  /// In en, this message translates to:
  /// **'Everyone needs to be on the same Wi-Fi.'**
  String get sameWifiNote;

  /// No description provided for @startSession.
  ///
  /// In en, this message translates to:
  /// **'Start a session'**
  String get startSession;

  /// No description provided for @scanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get scanQr;

  /// No description provided for @onThisWifi.
  ///
  /// In en, this message translates to:
  /// **'On this Wi-Fi'**
  String get onThisWifi;

  /// No description provided for @lookingForSessions.
  ///
  /// In en, this message translates to:
  /// **'Looking for sessions on this network…'**
  String get lookingForSessions;

  /// No description provided for @tapToJoin.
  ///
  /// In en, this message translates to:
  /// **'Tap to join'**
  String get tapToJoin;

  /// No description provided for @haveACode.
  ///
  /// In en, this message translates to:
  /// **'Have a code?'**
  String get haveACode;

  /// No description provided for @joinCodeAnywhere.
  ///
  /// In en, this message translates to:
  /// **'Friends anywhere can join with this code.'**
  String get joinCodeAnywhere;

  /// No description provided for @joinCodeWifi.
  ///
  /// In en, this message translates to:
  /// **'Friends on the same Wi-Fi can join with this code.'**
  String get joinCodeWifi;

  /// No description provided for @showQr.
  ///
  /// In en, this message translates to:
  /// **'Show QR code'**
  String get showQr;

  /// No description provided for @listening.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get listening;

  /// No description provided for @nobodyJoined.
  ///
  /// In en, this message translates to:
  /// **'Nobody has joined yet.'**
  String get nobodyJoined;

  /// No description provided for @letFriendsAdd.
  ///
  /// In en, this message translates to:
  /// **'Let friends add songs'**
  String get letFriendsAdd;

  /// No description provided for @letFriendsAddSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A song a friend plays goes into your queue, in the order they come'**
  String get letFriendsAddSubtitle;

  /// No description provided for @letFriendsSeek.
  ///
  /// In en, this message translates to:
  /// **'Let friends seek within songs'**
  String get letFriendsSeek;

  /// No description provided for @letFriendsSeekSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Changes playback position for everyone'**
  String get letFriendsSeekSubtitle;

  /// No description provided for @youPickSongs.
  ///
  /// In en, this message translates to:
  /// **'You pick the songs. Play any YouTube song and everyone follows.'**
  String get youPickSongs;

  /// No description provided for @endSession.
  ///
  /// In en, this message translates to:
  /// **'End session'**
  String get endSession;

  /// No description provided for @waitingForHost.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {host} to play something.'**
  String waitingForHost(String host);

  /// No description provided for @hostPlayingOwnFiles.
  ///
  /// In en, this message translates to:
  /// **'{host} is playing a song from their own files. It\'ll continue when they play a YouTube song.'**
  String hostPlayingOwnFiles(String host);

  /// No description provided for @playGoesToHostQueue.
  ///
  /// In en, this message translates to:
  /// **'Play any YouTube song and it goes into {host}\'s queue.'**
  String playGoesToHostQueue(String host);

  /// No description provided for @hostNotTakingSongs.
  ///
  /// In en, this message translates to:
  /// **'{host} isn\'t taking songs right now.'**
  String hostNotTakingSongs(String host);

  /// No description provided for @host.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get host;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNext;

  /// No description provided for @seekForEveryone.
  ///
  /// In en, this message translates to:
  /// **'Use the player timeline to seek for everyone.'**
  String get seekForEveryone;

  /// No description provided for @onlyHostSeeks.
  ///
  /// In en, this message translates to:
  /// **'Only the host can seek within songs.'**
  String get onlyHostSeeks;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @spMixerResamples.
  ///
  /// In en, this message translates to:
  /// **'Riflay leaves the sound alone, but the system mixer runs your DAC at {dacRate} instead of {songRate}.'**
  String spMixerResamples(String dacRate, String songRate);

  /// No description provided for @spFixedRateOutputs.
  ///
  /// In en, this message translates to:
  /// **'iPhone, iPad and Bluetooth outputs run at one fixed rate; a USB DAC usually follows each song.'**
  String get spFixedRateOutputs;

  /// No description provided for @spTurnOnBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Turn on Bit-perfect mode in Settings › Sound › Output & quality to send it as it is.'**
  String get spTurnOnBitPerfect;

  /// No description provided for @spMixerMayResample.
  ///
  /// In en, this message translates to:
  /// **'Nothing in Riflay changes the sound, but the system mixer may resample it.'**
  String get spMixerMayResample;

  /// No description provided for @spIosAlwaysMixes.
  ///
  /// In en, this message translates to:
  /// **'iOS always mixes the sound, so it is never bit-perfect here.'**
  String get spIosAlwaysMixes;

  /// No description provided for @spForBitPerfectExclusive.
  ///
  /// In en, this message translates to:
  /// **'For bit-perfect, turn on Bit-perfect mode and Exclusive mode in Settings › Sound › Output & quality (other apps go silent meanwhile).'**
  String get spForBitPerfectExclusive;

  /// No description provided for @spForBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'For bit-perfect, turn on Bit-perfect mode in Settings › Sound › Output & quality.'**
  String get spForBitPerfect;

  /// No description provided for @spDsdToPcmExclusive.
  ///
  /// In en, this message translates to:
  /// **'DSD is decoded to high-rate PCM. To send it to your DAC as DSD, turn on Bit-perfect mode, Exclusive mode and Native DSD (DoP) in Settings › Sound › Output & quality.'**
  String get spDsdToPcmExclusive;

  /// No description provided for @spDsdToPcmHowTo.
  ///
  /// In en, this message translates to:
  /// **'DSD is decoded to high-rate PCM. To send it to your DAC as DSD, turn on Bit-perfect mode and Native DSD (DoP) in Settings › Sound › Output & quality.'**
  String get spDsdToPcmHowTo;

  /// No description provided for @spUsbDacRateUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{dac} doesn\'t take {songRate}, so Android plays it at {outRate} instead.'**
  String spUsbDacRateUnsupported(String dac, String songRate, String outRate);

  /// No description provided for @qualityLossy.
  ///
  /// In en, this message translates to:
  /// **'Lossy'**
  String get qualityLossy;

  /// No description provided for @qualityLossless.
  ///
  /// In en, this message translates to:
  /// **'Lossless'**
  String get qualityLossless;

  /// No description provided for @nativeDsd2.
  ///
  /// In en, this message translates to:
  /// **'Native DSD'**
  String get nativeDsd2;

  /// No description provided for @spNativeDsdBody.
  ///
  /// In en, this message translates to:
  /// **'The DSD stream reaches your DAC as it is, packed as DoP. A DAC that supports DoP shows DSD; one that doesn\'t plays a faint hiss (then turn off Native DSD).'**
  String get spNativeDsdBody;

  /// No description provided for @spDopChanged.
  ///
  /// In en, this message translates to:
  /// **'DoP is being changed'**
  String get spDopChanged;

  /// No description provided for @spDopChangedBody.
  ///
  /// In en, this message translates to:
  /// **'Something between Riflay and your DAC changes the samples, so the DAC can\'t see the DSD. Choose a direct output in Settings › Sound › Output & quality.'**
  String get spDopChangedBody;

  /// No description provided for @spUsbBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'USB DAC, bit-perfect (Android 14): every sample reaches {dac} exactly as it is stored in the file.'**
  String spUsbBitPerfect(String dac);

  /// No description provided for @spNotBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Not bit-perfect'**
  String get spNotBitPerfect;

  /// No description provided for @spBitPerfectBody.
  ///
  /// In en, this message translates to:
  /// **'Every sample reaches your DAC exactly as it is stored in the file.'**
  String get spBitPerfectBody;

  /// No description provided for @spResampledByMixer.
  ///
  /// In en, this message translates to:
  /// **'Resampled by the system mixer'**
  String get spResampledByMixer;

  /// No description provided for @spLosslessToMixer.
  ///
  /// In en, this message translates to:
  /// **'Lossless to the system mixer'**
  String get spLosslessToMixer;

  /// No description provided for @spDsdConverted.
  ///
  /// In en, this message translates to:
  /// **'DSD converted to PCM'**
  String get spDsdConverted;

  /// No description provided for @spDsdIos.
  ///
  /// In en, this message translates to:
  /// **'DSD is decoded to high-rate PCM. iOS can\'t send DSD to a DAC as DSD.'**
  String get spDsdIos;

  /// No description provided for @spProcessed.
  ///
  /// In en, this message translates to:
  /// **'Processed'**
  String get spProcessed;

  /// No description provided for @spProcessedBody.
  ///
  /// In en, this message translates to:
  /// **'Something below changes the samples. That is fine if it is what you want.'**
  String get spProcessedBody;

  /// No description provided for @spSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get spSource;

  /// No description provided for @spLosslessParen.
  ///
  /// In en, this message translates to:
  /// **'(lossless)'**
  String get spLosslessParen;

  /// No description provided for @spDecoded.
  ///
  /// In en, this message translates to:
  /// **'Decoded'**
  String get spDecoded;

  /// No description provided for @spPadded.
  ///
  /// In en, this message translates to:
  /// **'({bits}-bit, padded losslessly)'**
  String spPadded(int bits);

  /// No description provided for @spUntouched.
  ///
  /// In en, this message translates to:
  /// **'100% (untouched)'**
  String get spUntouched;

  /// No description provided for @spMuted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get spMuted;

  /// No description provided for @spLevelingYoutube.
  ///
  /// In en, this message translates to:
  /// **'YouTube loudness, {gain}'**
  String spLevelingYoutube(String gain);

  /// No description provided for @spLevelingNoData.
  ///
  /// In en, this message translates to:
  /// **'No loudness data for this song, left as it is'**
  String get spLevelingNoData;

  /// No description provided for @spClipProtection.
  ///
  /// In en, this message translates to:
  /// **'Clip protection'**
  String get spClipProtection;

  /// No description provided for @spClipProtectionBody.
  ///
  /// In en, this message translates to:
  /// **'Softens any peak past full scale instead of cutting it off'**
  String get spClipProtectionBody;

  /// No description provided for @spResampled.
  ///
  /// In en, this message translates to:
  /// **'Resampled'**
  String get spResampled;

  /// No description provided for @spDacReceives.
  ///
  /// In en, this message translates to:
  /// **'DAC receives'**
  String get spDacReceives;

  /// No description provided for @spMono.
  ///
  /// In en, this message translates to:
  /// **'mono'**
  String get spMono;

  /// No description provided for @spStereo.
  ///
  /// In en, this message translates to:
  /// **'stereo'**
  String get spStereo;

  /// No description provided for @spChannels.
  ///
  /// In en, this message translates to:
  /// **'{count} channels'**
  String spChannels(String count);

  /// No description provided for @spPipewire.
  ///
  /// In en, this message translates to:
  /// **'PipeWire (system mixer)'**
  String get spPipewire;

  /// No description provided for @spPulse.
  ///
  /// In en, this message translates to:
  /// **'PulseAudio (system mixer)'**
  String get spPulse;

  /// No description provided for @spAlsaDirect.
  ///
  /// In en, this message translates to:
  /// **'ALSA, direct to hardware'**
  String get spAlsaDirect;

  /// No description provided for @spWasapiExclusive.
  ///
  /// In en, this message translates to:
  /// **'WASAPI exclusive'**
  String get spWasapiExclusive;

  /// No description provided for @spWasapiShared.
  ///
  /// In en, this message translates to:
  /// **'WASAPI shared'**
  String get spWasapiShared;

  /// No description provided for @spAndroidMixer.
  ///
  /// In en, this message translates to:
  /// **'Android mixer'**
  String get spAndroidMixer;

  /// No description provided for @spAndroidMixerParen.
  ///
  /// In en, this message translates to:
  /// **'(Android mixer)'**
  String get spAndroidMixerParen;

  /// No description provided for @spIosSession.
  ///
  /// In en, this message translates to:
  /// **'iOS audio session (system mixer)'**
  String get spIosSession;

  /// No description provided for @spMeasureOutput.
  ///
  /// In en, this message translates to:
  /// **'Measure output'**
  String get spMeasureOutput;

  /// No description provided for @spMeasureOutputBody.
  ///
  /// In en, this message translates to:
  /// **'Records 10 s of what Riflay sends to PipeWire and compares it, sample by sample, with the song itself. The recording is digital: it shows whether Riflay and the system mixer changed the samples, not what your DAC makes of them.'**
  String get spMeasureOutputBody;

  /// No description provided for @spMeasure.
  ///
  /// In en, this message translates to:
  /// **'Measure'**
  String get spMeasure;

  /// No description provided for @spMeasureAgain.
  ///
  /// In en, this message translates to:
  /// **'Measure again'**
  String get spMeasureAgain;

  /// No description provided for @spMeasureRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording… {seconds} / {total} s'**
  String spMeasureRecording(String seconds, String total);

  /// No description provided for @spMeasureDecoding.
  ///
  /// In en, this message translates to:
  /// **'Decoding the song…'**
  String get spMeasureDecoding;

  /// No description provided for @spMeasureComparing.
  ///
  /// In en, this message translates to:
  /// **'Comparing…'**
  String get spMeasureComparing;

  /// No description provided for @spNotBitPerfectShare.
  ///
  /// In en, this message translates to:
  /// **'NOT Bit Perfect {share}'**
  String spNotBitPerfectShare(String share);

  /// No description provided for @spGain.
  ///
  /// In en, this message translates to:
  /// **'Gain'**
  String get spGain;

  /// No description provided for @spPhaseOffset.
  ///
  /// In en, this message translates to:
  /// **'Phase Offset'**
  String get spPhaseOffset;

  /// No description provided for @spDifferenceRms.
  ///
  /// In en, this message translates to:
  /// **'Difference (rms)'**
  String get spDifferenceRms;

  /// No description provided for @spCorrelatedNull.
  ///
  /// In en, this message translates to:
  /// **'Correlated Null'**
  String get spCorrelatedNull;

  /// No description provided for @spClockDrift.
  ///
  /// In en, this message translates to:
  /// **'Clock Drift'**
  String get spClockDrift;

  /// No description provided for @spFitQuality.
  ///
  /// In en, this message translates to:
  /// **'Fit Quality'**
  String get spFitQuality;

  /// No description provided for @spFitExcellent.
  ///
  /// In en, this message translates to:
  /// **'Excellent'**
  String get spFitExcellent;

  /// No description provided for @spFitGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get spFitGood;

  /// No description provided for @spFitPoor.
  ///
  /// In en, this message translates to:
  /// **'Poor'**
  String get spFitPoor;

  /// No description provided for @spMeasuredAt.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s compared at {rate}, 32-bit float from PipeWire'**
  String spMeasuredAt(String seconds, String rate);

  /// No description provided for @spMeasureNoRecorder.
  ///
  /// In en, this message translates to:
  /// **'PipeWire\'s pw-record isn\'t installed.'**
  String get spMeasureNoRecorder;

  /// No description provided for @spMeasureNoStream.
  ///
  /// In en, this message translates to:
  /// **'None of Riflay\'s sound is playing through PipeWire. Play the song and try again.'**
  String get spMeasureNoStream;

  /// No description provided for @spMeasureTwoStreams.
  ///
  /// In en, this message translates to:
  /// **'Two songs are fading into each other. Try again in a moment.'**
  String get spMeasureTwoStreams;

  /// No description provided for @spMeasureSongMoved.
  ///
  /// In en, this message translates to:
  /// **'The song paused, moved or changed while recording. Let it play and try again.'**
  String get spMeasureSongMoved;

  /// No description provided for @spMeasureNoSource.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t decode the song again to compare.'**
  String get spMeasureNoSource;

  /// No description provided for @spMeasureNoMatch.
  ///
  /// In en, this message translates to:
  /// **'What came out didn\'t line up with the song (silence, or something else playing).'**
  String get spMeasureNoMatch;

  /// No description provided for @couldntOpenBrowser.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the browser.'**
  String get couldntOpenBrowser;

  /// No description provided for @versionNamed.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionNamed(String version);

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @whatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get whatsNew;

  /// No description provided for @whatsNewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Release notes and downloads for every platform'**
  String get whatsNewSubtitle;

  /// No description provided for @reportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get reportProblem;

  /// No description provided for @reportProblemSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Opens a new issue; paste the version details in it'**
  String get reportProblemSubtitle;

  /// No description provided for @supportArtists.
  ///
  /// In en, this message translates to:
  /// **'Support the artists'**
  String get supportArtists;

  /// No description provided for @supportArtistsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enjoying the music? YouTube Music Premium pays the people who make it'**
  String get supportArtistsSubtitle;

  /// No description provided for @supportRiflay.
  ///
  /// In en, this message translates to:
  /// **'Support Riflay'**
  String get supportRiflay;

  /// No description provided for @supportRiflaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send a gift on Tako to keep it going'**
  String get supportRiflaySubtitle;

  /// No description provided for @supportPromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Support Riflay'**
  String get supportPromptTitle;

  /// No description provided for @supportPromptBody.
  ///
  /// In en, this message translates to:
  /// **'Hi, I\'m Ararya, and I make Riflay. If it\'s part of your daily listening, a gift or a star on GitHub helps keep it growing. Thank you!'**
  String get supportPromptBody;

  /// No description provided for @supportPromptDonate.
  ///
  /// In en, this message translates to:
  /// **'Send a gift'**
  String get supportPromptDonate;

  /// No description provided for @supportPromptStar.
  ///
  /// In en, this message translates to:
  /// **'Star on GitHub'**
  String get supportPromptStar;

  /// No description provided for @supportPromptNever.
  ///
  /// In en, this message translates to:
  /// **'Don\'t show again'**
  String get supportPromptNever;

  /// No description provided for @sourceCode.
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get sourceCode;

  /// No description provided for @sourceCodeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Riflay is open source, on GitHub'**
  String get sourceCodeSubtitle;

  /// No description provided for @licence.
  ///
  /// In en, this message translates to:
  /// **'Licence'**
  String get licence;

  /// No description provided for @openSourceLicences.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get openSourceLicences;

  /// No description provided for @openSourceLicencesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The libraries Riflay is built with'**
  String get openSourceLicencesSubtitle;

  /// No description provided for @scrobbleBody.
  ///
  /// In en, this message translates to:
  /// **'Songs you listen to past the halfway mark (or 4 minutes) are added to your profile there. Listens made offline are sent once you\'re back online.'**
  String get scrobbleBody;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @connectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {user}'**
  String connectedAs(String user);

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @noNewListens.
  ///
  /// In en, this message translates to:
  /// **'No new listens to bring in'**
  String get noNewListens;

  /// No description provided for @listensAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 listen added to your history} other{{count} listens added to your history}}'**
  String listensAdded(int count);

  /// No description provided for @serviceSignedOut.
  ///
  /// In en, this message translates to:
  /// **'{service} signed you out. Connect it again.'**
  String serviceSignedOut(String service);

  /// No description provided for @couldntReachService.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {service}. Try again.'**
  String couldntReachService(String service);

  /// No description provided for @readingListens.
  ///
  /// In en, this message translates to:
  /// **'Reading your listens: {count} so far'**
  String readingListens(String count);

  /// No description provided for @turnOnHistoryFirst.
  ///
  /// In en, this message translates to:
  /// **'Turn on the listening history in Library & downloads first.'**
  String get turnOnHistoryFirst;

  /// No description provided for @bringInBody.
  ///
  /// In en, this message translates to:
  /// **'Adds the songs you played elsewhere to your stats, Wraps and Most played. Ones already here are skipped.'**
  String get bringInBody;

  /// No description provided for @bringInHistory.
  ///
  /// In en, this message translates to:
  /// **'Bring in your {service} history'**
  String bringInHistory(String service);

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @bringIn.
  ///
  /// In en, this message translates to:
  /// **'Bring in'**
  String get bringIn;

  /// No description provided for @connectService.
  ///
  /// In en, this message translates to:
  /// **'Connect {service}'**
  String connectService(String service);

  /// No description provided for @listenBrainzTokenBody.
  ///
  /// In en, this message translates to:
  /// **'Copy your user token from your ListenBrainz settings and paste it here.'**
  String get listenBrainzTokenBody;

  /// No description provided for @openListenBrainzSettings.
  ///
  /// In en, this message translates to:
  /// **'Open ListenBrainz settings'**
  String get openListenBrainzSettings;

  /// No description provided for @userToken.
  ///
  /// In en, this message translates to:
  /// **'User token'**
  String get userToken;

  /// No description provided for @signInTooLong.
  ///
  /// In en, this message translates to:
  /// **'The sign-in took too long. Try again.'**
  String get signInTooLong;

  /// No description provided for @lastfmDidntFinish.
  ///
  /// In en, this message translates to:
  /// **'Last.fm didn\'t finish the sign-in. Try again.'**
  String get lastfmDidntFinish;

  /// No description provided for @lastfmAllowBody.
  ///
  /// In en, this message translates to:
  /// **'Allow Riflay on the Last.fm page that opened in your browser. This closes by itself once you have.'**
  String get lastfmAllowBody;

  /// No description provided for @openLastfmAgain.
  ///
  /// In en, this message translates to:
  /// **'Open Last.fm again'**
  String get openLastfmAgain;

  /// No description provided for @spotifyReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read your Spotify library right now. Try again later.'**
  String get spotifyReadFailed;

  /// No description provided for @needsWebkit.
  ///
  /// In en, this message translates to:
  /// **'Signing in needs WebKitGTK (webkit2gtk-4.1). Install it and restart Riflay.'**
  String get needsWebkit;

  /// No description provided for @spotifySignInUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Signing in to Spotify isn\'t available here.'**
  String get spotifySignInUnavailable;

  /// No description provided for @spotifyIntro.
  ///
  /// In en, this message translates to:
  /// **'Copy your Spotify playlists, Liked Songs and albums into Riflay.'**
  String get spotifyIntro;

  /// No description provided for @spotifyReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Riflay only reads your library. It never changes your Spotify account.'**
  String get spotifyReadOnly;

  /// No description provided for @signInWithSpotify.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Spotify'**
  String get signInWithSpotify;

  /// No description provided for @playlistsGoToYt.
  ///
  /// In en, this message translates to:
  /// **'Playlists go to your YouTube Music library.'**
  String get playlistsGoToYt;

  /// No description provided for @playlistsBecomeRiflay.
  ///
  /// In en, this message translates to:
  /// **'Playlists become Riflay playlists.'**
  String get playlistsBecomeRiflay;

  /// No description provided for @signedInToSpotify.
  ///
  /// In en, this message translates to:
  /// **'Signed in to Spotify'**
  String get signedInToSpotify;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @nothingHereYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get nothingHereYet;

  /// No description provided for @imported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get imported;

  /// No description provided for @importAll.
  ///
  /// In en, this message translates to:
  /// **'Import all'**
  String get importAll;

  /// No description provided for @importCount.
  ///
  /// In en, this message translates to:
  /// **'Import {count}'**
  String importCount(String count);

  /// No description provided for @import.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get import;

  /// No description provided for @importing.
  ///
  /// In en, this message translates to:
  /// **'Importing'**
  String get importing;

  /// No description provided for @stopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping…'**
  String get stopping;

  /// No description provided for @findingSongsInYt.
  ///
  /// In en, this message translates to:
  /// **'Finding songs in YouTube Music: {matched} of {total}'**
  String findingSongsInYt(String matched, String total);

  /// No description provided for @findingArtistInYt.
  ///
  /// In en, this message translates to:
  /// **'Finding the artist in YouTube Music…'**
  String get findingArtistInYt;

  /// No description provided for @readingTheSongs.
  ///
  /// In en, this message translates to:
  /// **'Reading the songs…'**
  String get readingTheSongs;

  /// No description provided for @importedOf.
  ///
  /// In en, this message translates to:
  /// **'Imported {done} of {total}'**
  String importedOf(String done, String total);

  /// No description provided for @youStoppedImport.
  ///
  /// In en, this message translates to:
  /// **'You stopped the import.'**
  String get youStoppedImport;

  /// No description provided for @pronunciation.
  ///
  /// In en, this message translates to:
  /// **'Pronunciation'**
  String get pronunciation;

  /// No description provided for @translation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get translation;

  /// No description provided for @copyLyrics.
  ///
  /// In en, this message translates to:
  /// **'Copy lyrics'**
  String get copyLyrics;

  /// No description provided for @adjustTiming.
  ///
  /// In en, this message translates to:
  /// **'Adjust timing'**
  String get adjustTiming;

  /// No description provided for @adjustVideoTiming.
  ///
  /// In en, this message translates to:
  /// **'Adjust video timing'**
  String get adjustVideoTiming;

  /// No description provided for @adjustVideoTimingBody.
  ///
  /// In en, this message translates to:
  /// **'Move the video earlier or later until it matches the song and lyrics. Each tap adjusts it by 0.5 seconds. Reset restores automatic timing.'**
  String get adjustVideoTimingBody;

  /// No description provided for @removeMyLyrics.
  ///
  /// In en, this message translates to:
  /// **'Remove my lyrics'**
  String get removeMyLyrics;

  /// No description provided for @playerOptions.
  ///
  /// In en, this message translates to:
  /// **'Player options'**
  String get playerOptions;

  /// No description provided for @chooseLyricsFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a lyrics file'**
  String get chooseLyricsFile;

  /// No description provided for @lyricsFileTooBig.
  ///
  /// In en, this message translates to:
  /// **'That file is too big to be lyrics.'**
  String get lyricsFileTooBig;

  /// No description provided for @yourLyricsInUse.
  ///
  /// In en, this message translates to:
  /// **'Your lyrics are in use'**
  String get yourLyricsInUse;

  /// No description provided for @couldntReadFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that file.'**
  String get couldntReadFile;

  /// No description provided for @couldntRemoveLyrics.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove your lyrics.'**
  String get couldntRemoveLyrics;

  /// No description provided for @onTime.
  ///
  /// In en, this message translates to:
  /// **'On time'**
  String get onTime;

  /// No description provided for @secondsEarlier.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s earlier'**
  String secondsEarlier(String seconds);

  /// No description provided for @secondsLater.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s later'**
  String secondsLater(String seconds);

  /// No description provided for @adjustTimingBody.
  ///
  /// In en, this message translates to:
  /// **'If the lyrics come too early or too late, move them until they match the song.'**
  String get adjustTimingBody;

  /// No description provided for @earlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get earlier;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @lyricsCopied.
  ///
  /// In en, this message translates to:
  /// **'Lyrics copied'**
  String get lyricsCopied;

  /// No description provided for @couldntTranslateLyrics.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t translate these lyrics. Check your internet connection.'**
  String get couldntTranslateLyrics;

  /// No description provided for @privacyPublicLabel.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get privacyPublicLabel;

  /// No description provided for @privacyUnlistedLabel.
  ///
  /// In en, this message translates to:
  /// **'Unlisted'**
  String get privacyUnlistedLabel;

  /// No description provided for @privacyPrivateLabel.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get privacyPrivateLabel;

  /// No description provided for @joinedPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Joined \"{title}\"'**
  String joinedPlaylist(String title);

  /// No description provided for @thePlaylist.
  ///
  /// In en, this message translates to:
  /// **'the playlist'**
  String get thePlaylist;

  /// No description provided for @sharedPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Shared playlist'**
  String get sharedPlaylist;

  /// No description provided for @ytSignInPrompt.
  ///
  /// In en, this message translates to:
  /// **'Sign in to YouTube Music to add your liked songs, playlists and history.'**
  String get ytSignInPrompt;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @ytLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load YouTube Music. Check your internet connection.'**
  String get ytLoadFailed;

  /// No description provided for @playlistLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this playlist. Check your internet connection.'**
  String get playlistLoadFailed;

  /// No description provided for @playlistIsNow.
  ///
  /// In en, this message translates to:
  /// **'Playlist is now {privacy}'**
  String playlistIsNow(String privacy);

  /// No description provided for @deleteYtPlaylistBody.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" will be deleted from your YouTube Music library. This can\'t be undone.'**
  String deleteYtPlaylistBody(String title);

  /// No description provided for @shared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get shared;

  /// No description provided for @makePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Make {privacy}'**
  String makePrivacy(String privacy);

  /// No description provided for @chooseDownloadsFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose where downloads are saved'**
  String get chooseDownloadsFolder;

  /// No description provided for @bestSoundNote.
  ///
  /// In en, this message translates to:
  /// **'The best sound YouTube has for each song.'**
  String get bestSoundNote;

  /// No description provided for @smallerFilesNote.
  ///
  /// In en, this message translates to:
  /// **'Smaller files, with a little less full sound.'**
  String get smallerFilesNote;

  /// No description provided for @closestVersionNote.
  ///
  /// In en, this message translates to:
  /// **'{base} Uses the closest version YouTube offers.'**
  String closestVersionNote(String base);

  /// No description provided for @whatToSave.
  ///
  /// In en, this message translates to:
  /// **'What to save'**
  String get whatToSave;

  /// No description provided for @saveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as'**
  String get saveAs;

  /// No description provided for @saveAsVideoNote.
  ///
  /// In en, this message translates to:
  /// **'The music video, with its sound. Songs without a music video are saved as audio.'**
  String get saveAsVideoNote;

  /// No description provided for @saveAsAudioNote.
  ///
  /// In en, this message translates to:
  /// **'Just the sound. Choose Video to keep the music video too.'**
  String get saveAsAudioNote;

  /// No description provided for @videoFormat.
  ///
  /// In en, this message translates to:
  /// **'Video format'**
  String get videoFormat;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get size;

  /// No description provided for @videoSizeNote.
  ///
  /// In en, this message translates to:
  /// **'The tallest picture the video has, up to the one you choose. 1080p is a sharp picture without a huge file.'**
  String get videoSizeNote;

  /// No description provided for @bestAvailable.
  ///
  /// In en, this message translates to:
  /// **'Best available'**
  String get bestAvailable;

  /// No description provided for @heightRecommended.
  ///
  /// In en, this message translates to:
  /// **'{height}p (Recommended)'**
  String heightRecommended(String height);

  /// No description provided for @format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get format;

  /// No description provided for @flacUnavailable.
  ///
  /// In en, this message translates to:
  /// **'{about}\nFLAC isn\'t available on this device.'**
  String flacUnavailable(String about);

  /// No description provided for @bitDepthSampleRate.
  ///
  /// In en, this message translates to:
  /// **'Bit depth and sample rate'**
  String get bitDepthSampleRate;

  /// No description provided for @bitrate.
  ///
  /// In en, this message translates to:
  /// **'Bitrate'**
  String get bitrate;

  /// No description provided for @askEveryTime.
  ///
  /// In en, this message translates to:
  /// **'Ask every time'**
  String get askEveryTime;

  /// No description provided for @askEveryTimeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the format and quality each time you download a song.'**
  String get askEveryTimeSubtitle;

  /// No description provided for @where.
  ///
  /// In en, this message translates to:
  /// **'Where'**
  String get where;

  /// No description provided for @downloadOverMobile.
  ///
  /// In en, this message translates to:
  /// **'Download over mobile data'**
  String get downloadOverMobile;

  /// No description provided for @downloadOverMobileOn.
  ///
  /// In en, this message translates to:
  /// **'Songs download on mobile data as well as Wi-Fi.'**
  String get downloadOverMobileOn;

  /// No description provided for @downloadOverMobileOff.
  ///
  /// In en, this message translates to:
  /// **'Songs wait for Wi-Fi, so they don\'t use your data plan.'**
  String get downloadOverMobileOff;

  /// No description provided for @downloadsFolder.
  ///
  /// In en, this message translates to:
  /// **'Downloads folder'**
  String get downloadsFolder;

  /// No description provided for @phoneDownloadsFixed.
  ///
  /// In en, this message translates to:
  /// **'{path}\nPhones keep downloads in Riflay\'s own storage, so this can\'t be changed.'**
  String phoneDownloadsFixed(String path);

  /// No description provided for @downloadsFolderUnusable.
  ///
  /// In en, this message translates to:
  /// **'Riflay can\'t save downloads in that folder. On Android, choose one inside Download or Documents.'**
  String get downloadsFolderUnusable;

  /// No description provided for @openFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get openFolder;

  /// No description provided for @ytDlp.
  ///
  /// In en, this message translates to:
  /// **'YouTube downloader (yt-dlp)'**
  String get ytDlp;

  /// No description provided for @ytDlpMissing.
  ///
  /// In en, this message translates to:
  /// **'Not available. Install it (e.g. pacman -S yt-dlp) for YouTube downloads.'**
  String get ytDlpMissing;

  /// No description provided for @installed.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get installed;

  /// No description provided for @noExtensionsYet.
  ///
  /// In en, this message translates to:
  /// **'No extensions yet'**
  String get noExtensionsYet;

  /// No description provided for @available.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get available;

  /// No description provided for @reading.
  ///
  /// In en, this message translates to:
  /// **'Reading…'**
  String get reading;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @scPlayPause.
  ///
  /// In en, this message translates to:
  /// **'Play or pause'**
  String get scPlayPause;

  /// No description provided for @scNext.
  ///
  /// In en, this message translates to:
  /// **'Next song'**
  String get scNext;

  /// No description provided for @scPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous song'**
  String get scPrevious;

  /// No description provided for @scVolumeUp.
  ///
  /// In en, this message translates to:
  /// **'Volume up'**
  String get scVolumeUp;

  /// No description provided for @scVolumeDown.
  ///
  /// In en, this message translates to:
  /// **'Volume down'**
  String get scVolumeDown;

  /// No description provided for @scBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get scBack;

  /// No description provided for @scForward.
  ///
  /// In en, this message translates to:
  /// **'Go forward'**
  String get scForward;

  /// No description provided for @scPasteLink.
  ///
  /// In en, this message translates to:
  /// **'Import a copied YouTube link'**
  String get scPasteLink;

  /// No description provided for @scFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen player'**
  String get scFullScreen;

  /// No description provided for @scHelp.
  ///
  /// In en, this message translates to:
  /// **'Show this list'**
  String get scHelp;

  /// No description provided for @scSlashOr.
  ///
  /// In en, this message translates to:
  /// **'? or Ctrl+/'**
  String get scSlashOr;

  /// No description provided for @saveABackup.
  ///
  /// In en, this message translates to:
  /// **'Save a backup'**
  String get saveABackup;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get backupSaved;

  /// No description provided for @couldntSaveBackup.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the backup.'**
  String get couldntSaveBackup;

  /// No description provided for @chooseBackup.
  ///
  /// In en, this message translates to:
  /// **'Choose a Riflay backup'**
  String get chooseBackup;

  /// No description provided for @backupNeedsNewer.
  ///
  /// In en, this message translates to:
  /// **'This backup needs a newer Riflay.'**
  String get backupNeedsNewer;

  /// No description provided for @notABackup.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a Riflay backup.'**
  String get notABackup;

  /// No description provided for @restoreBackupQuestion.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get restoreBackupQuestion;

  /// No description provided for @restoreBackupBody.
  ///
  /// In en, this message translates to:
  /// **'{made}It has {playlists, plural, =1{1 playlist} other{{playlists} playlists}}, {plays, plural, =1{1 play} other{{plays} plays}} of listening history and {lyrics, plural, =1{1 lyrics file} other{{lyrics} lyrics files}}. They replace the settings, playlists and history on this device. Your sign-ins stay.'**
  String restoreBackupBody(int playlists, int plays, int lyrics, String made);

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @couldntRestoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore the backup.'**
  String get couldntRestoreBackup;

  /// No description provided for @backupRestored.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get backupRestored;

  /// No description provided for @backupRestoredIos.
  ///
  /// In en, this message translates to:
  /// **'Close Riflay from the app switcher and open it again to finish.'**
  String get backupRestoredIos;

  /// No description provided for @backupRestoredDesktop.
  ///
  /// In en, this message translates to:
  /// **'Riflay closes now. Open it again to finish.'**
  String get backupRestoredDesktop;

  /// No description provided for @closeRiflay.
  ///
  /// In en, this message translates to:
  /// **'Close Riflay'**
  String get closeRiflay;

  /// No description provided for @madeOn.
  ///
  /// In en, this message translates to:
  /// **'Made on {date}.'**
  String madeOn(String date);

  /// No description provided for @saveABackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your settings, playlists, listening history and your own lyrics, in one file. Sign-ins are left out.'**
  String get saveABackupSubtitle;

  /// No description provided for @restoreABackup.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get restoreABackup;

  /// No description provided for @restoreABackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Bring them back on this device or a new one.'**
  String get restoreABackupSubtitle;

  /// No description provided for @dupRemovedSomeFailed.
  ///
  /// In en, this message translates to:
  /// **'Removed {removed} copies. {failed} files couldn\'t be deleted.'**
  String dupRemovedSomeFailed(int removed, int failed);

  /// No description provided for @dupRemovedAndDeleted.
  ///
  /// In en, this message translates to:
  /// **'Removed {removed} copies and deleted {deleted} files, freeing {size}.'**
  String dupRemovedAndDeleted(int removed, int deleted, String size);

  /// No description provided for @dupRemovedFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Removed {removed} copies from your library.'**
  String dupRemovedFromLibrary(int removed);

  /// No description provided for @songsYouHaveTwice.
  ///
  /// In en, this message translates to:
  /// **'Songs you have twice'**
  String get songsYouHaveTwice;

  /// No description provided for @lookingThroughLibrary.
  ///
  /// In en, this message translates to:
  /// **'Looking through your library...'**
  String get lookingThroughLibrary;

  /// No description provided for @noDuplicates.
  ///
  /// In en, this message translates to:
  /// **'No song is in your library twice.'**
  String get noDuplicates;

  /// No description provided for @duplicatesBody.
  ///
  /// In en, this message translates to:
  /// **'These are the same song in more than one file. The best copy is chosen for each; pick another if you like, then remove the rest.'**
  String get duplicatesBody;

  /// No description provided for @nothingToRemove.
  ///
  /// In en, this message translates to:
  /// **'Nothing to remove'**
  String get nothingToRemove;

  /// No description provided for @removeExtraCopies.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 extra copy} other{Remove {count} extra copies}}'**
  String removeExtraCopies(int count);

  /// No description provided for @upToCanBeFreed.
  ///
  /// In en, this message translates to:
  /// **'Up to {size} can be freed.'**
  String upToCanBeFreed(String size);

  /// No description provided for @chooseOne.
  ///
  /// In en, this message translates to:
  /// **'Choose one'**
  String get chooseOne;

  /// No description provided for @keepAll.
  ///
  /// In en, this message translates to:
  /// **'Keep all'**
  String get keepAll;

  /// No description provided for @bestQuality.
  ///
  /// In en, this message translates to:
  /// **'best quality'**
  String get bestQuality;

  /// No description provided for @downloadedByRiflay.
  ///
  /// In en, this message translates to:
  /// **'Downloaded by Riflay'**
  String get downloadedByRiflay;

  /// No description provided for @yourFile.
  ///
  /// In en, this message translates to:
  /// **'Your file'**
  String get yourFile;

  /// No description provided for @keep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get keep;

  /// No description provided for @removeCopiesQuestion.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 copy?} other{Remove {count} copies?}}'**
  String removeCopiesQuestion(int count);

  /// No description provided for @removeCopiesBody.
  ///
  /// In en, this message translates to:
  /// **'They are taken out of your library, and the copy you keep stays. Playlists that had a removed copy use the one you keep.'**
  String get removeCopiesBody;

  /// No description provided for @alsoDeleteFiles.
  ///
  /// In en, this message translates to:
  /// **'Also delete the files from this device'**
  String get alsoDeleteFiles;

  /// No description provided for @freesSize.
  ///
  /// In en, this message translates to:
  /// **'Frees {size}. Deleted files can\'t be brought back.'**
  String freesSize(String size);

  /// No description provided for @ownFilesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} of your own files'**
  String ownFilesCount(int count);

  /// No description provided for @downloadsRiflaySaved.
  ///
  /// In en, this message translates to:
  /// **'{count} downloads Riflay saved'**
  String downloadsRiflaySaved(int count);

  /// No description provided for @listAnd.
  ///
  /// In en, this message translates to:
  /// **'and'**
  String get listAnd;

  /// No description provided for @filesUsedElsewhere.
  ///
  /// In en, this message translates to:
  /// **'{count} files are used by other songs and stay.'**
  String filesUsedElsewhere(int count);

  /// No description provided for @deleteFiles.
  ///
  /// In en, this message translates to:
  /// **'Delete files'**
  String get deleteFiles;

  /// No description provided for @couldntPlay.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play {title}. Check your internet connection, or that the file is still there, then try again.'**
  String couldntPlay(String title);

  /// No description provided for @ytSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'YouTube search failed. Check your connection.'**
  String get ytSearchFailed;

  /// No description provided for @noYtResults.
  ///
  /// In en, this message translates to:
  /// **'No YouTube results.'**
  String get noYtResults;

  /// No description provided for @ytSearchSource.
  ///
  /// In en, this message translates to:
  /// **'YouTube search'**
  String get ytSearchSource;

  /// No description provided for @topResult.
  ///
  /// In en, this message translates to:
  /// **'Top result'**
  String get topResult;

  /// No description provided for @nothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found.'**
  String get nothingFound;

  /// No description provided for @noYtVideos.
  ///
  /// In en, this message translates to:
  /// **'No YouTube videos found.'**
  String get noYtVideos;

  /// No description provided for @ytVideosSource.
  ///
  /// In en, this message translates to:
  /// **'YouTube videos'**
  String get ytVideosSource;

  /// No description provided for @couldntReadSongInfo.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this song\'s info'**
  String get couldntReadSongInfo;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @couldntSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the changes. Check there\'s free space on this device, then try again.'**
  String get couldntSaveChanges;

  /// No description provided for @couldntSaveTags.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the tags. Check that the file isn\'t read-only or open in another app, then try again.'**
  String get couldntSaveTags;

  /// No description provided for @chooseCoverArt.
  ///
  /// In en, this message translates to:
  /// **'Choose cover art'**
  String get chooseCoverArt;

  /// No description provided for @noCoverFound.
  ///
  /// In en, this message translates to:
  /// **'No cover found for this album'**
  String get noCoverFound;

  /// No description provided for @couldntReachCoverArchive.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the Cover Art Archive'**
  String get couldntReachCoverArchive;

  /// No description provided for @changeCover.
  ///
  /// In en, this message translates to:
  /// **'Change cover'**
  String get changeCover;

  /// No description provided for @playlistCover.
  ///
  /// In en, this message translates to:
  /// **'Playlist cover'**
  String get playlistCover;

  /// No description provided for @removeCover.
  ///
  /// In en, this message translates to:
  /// **'Remove cover'**
  String get removeCover;

  /// No description provided for @playlistCoverUpdated.
  ///
  /// In en, this message translates to:
  /// **'Cover updated'**
  String get playlistCoverUpdated;

  /// No description provided for @playlistCoverRemoved.
  ///
  /// In en, this message translates to:
  /// **'Cover removed'**
  String get playlistCoverRemoved;

  /// No description provided for @couldntUsePicture.
  ///
  /// In en, this message translates to:
  /// **'That picture couldn\'t be used'**
  String get couldntUsePicture;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searching;

  /// No description provided for @findOnline.
  ///
  /// In en, this message translates to:
  /// **'Find online'**
  String get findOnline;

  /// No description provided for @largeImageHint.
  ///
  /// In en, this message translates to:
  /// **'Use a large image (1000 px or more) for sharp artwork.'**
  String get largeImageHint;

  /// No description provided for @trackNumber.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get trackNumber;

  /// No description provided for @discNumber.
  ///
  /// In en, this message translates to:
  /// **'Disc'**
  String get discNumber;

  /// No description provided for @year.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get year;

  /// No description provided for @genre.
  ///
  /// In en, this message translates to:
  /// **'Genre'**
  String get genre;

  /// No description provided for @ytSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to YouTube Music again.'**
  String get ytSignInAgain;

  /// No description provided for @ytBusy.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music is busy. Try again in a minute.'**
  String get ytBusy;

  /// No description provided for @ytNotAnswering.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music isn\'t answering right now. Try again later.'**
  String get ytNotAnswering;

  /// No description provided for @couldntFinishSignIn.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t finish signing in. Try again.'**
  String get couldntFinishSignIn;

  /// No description provided for @signInDidntFinish.
  ///
  /// In en, this message translates to:
  /// **'Signing in didn\'t finish. Try again.'**
  String get signInDidntFinish;

  /// No description provided for @moodsAndGenres.
  ///
  /// In en, this message translates to:
  /// **'Moods & genres'**
  String get moodsAndGenres;

  /// No description provided for @performance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get performance;

  /// No description provided for @keepScreenOn.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get keepScreenOn;

  /// No description provided for @keepScreenOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Stops the screen from turning off by itself. Costs battery'**
  String get keepScreenOnPhone;

  /// No description provided for @keepScreenOnDesktop.
  ///
  /// In en, this message translates to:
  /// **'Stops the screen from turning off and locking by itself'**
  String get keepScreenOnDesktop;

  /// No description provided for @dontSleepWhilePlaying.
  ///
  /// In en, this message translates to:
  /// **'Don\'t sleep while playing'**
  String get dontSleepWhilePlaying;

  /// No description provided for @dontSleepSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The computer stays awake while music plays. The screen can still turn off'**
  String get dontSleepSubtitle;

  /// No description provided for @closeToTray.
  ///
  /// In en, this message translates to:
  /// **'Minimize to tray'**
  String get closeToTray;

  /// No description provided for @closeSettings.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get closeSettings;

  /// No description provided for @closeWindow.
  ///
  /// In en, this message translates to:
  /// **'Close window'**
  String get closeWindow;

  /// No description provided for @noTrayIcons.
  ///
  /// In en, this message translates to:
  /// **'Your desktop doesn\'t show tray icons, so closing the window quits Riflay'**
  String get noTrayIcons;

  /// No description provided for @closeToTraySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Closing the window keeps Riflay playing in the tray. Quit it from the tray icon'**
  String get closeToTraySubtitle;

  /// No description provided for @keepPlayingScreenOff.
  ///
  /// In en, this message translates to:
  /// **'Keep playing with the screen off'**
  String get keepPlayingScreenOff;

  /// No description provided for @batteryExemptOn.
  ///
  /// In en, this message translates to:
  /// **'On. Your phone won\'t put Riflay to sleep'**
  String get batteryExemptOn;

  /// No description provided for @batteryExemptOff.
  ///
  /// In en, this message translates to:
  /// **'Off. Your phone may stop the music after a while'**
  String get batteryExemptOff;

  /// No description provided for @allow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// No description provided for @openBatterySettings.
  ///
  /// In en, this message translates to:
  /// **'Open battery settings'**
  String get openBatterySettings;

  /// No description provided for @keepMusicPlaying.
  ///
  /// In en, this message translates to:
  /// **'Keep the music playing'**
  String get keepMusicPlaying;

  /// No description provided for @keepMusicPlayingBody.
  ///
  /// In en, this message translates to:
  /// **'Some phones stop music when the screen has been off for a while. Allowing Riflay to run in the background keeps it playing. You can change this later in Settings.'**
  String get keepMusicPlayingBody;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @couldntSaveChangesRetry.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the changes. Try again.'**
  String get couldntSaveChangesRetry;

  /// No description provided for @editSong.
  ///
  /// In en, this message translates to:
  /// **'Edit song'**
  String get editSong;

  /// No description provided for @artistNamesStay.
  ///
  /// In en, this message translates to:
  /// **'Artist names stay as the artist released them.'**
  String get artistNamesStay;

  /// No description provided for @yourLyrics.
  ///
  /// In en, this message translates to:
  /// **'Your lyrics'**
  String get yourLyrics;

  /// No description provided for @yourLyricsBody.
  ///
  /// In en, this message translates to:
  /// **'Shown instead of lyrics found online. Start lines with a time like [01:23.45] to have them follow the song.'**
  String get yourLyricsBody;

  /// No description provided for @pasteLyricsHere.
  ///
  /// In en, this message translates to:
  /// **'Paste lyrics here'**
  String get pasteLyricsHere;

  /// No description provided for @addFromFile.
  ///
  /// In en, this message translates to:
  /// **'Add from a file'**
  String get addFromFile;

  /// No description provided for @importedNamed.
  ///
  /// In en, this message translates to:
  /// **'Imported \"{title}\"'**
  String importedNamed(String title);

  /// No description provided for @pastePlaylistLink.
  ///
  /// In en, this message translates to:
  /// **'Paste a playlist link from Spotify, Apple Music, Deezer, TIDAL or NetEase Cloud Music.'**
  String get pastePlaylistLink;

  /// No description provided for @becomesYtPlaylist.
  ///
  /// In en, this message translates to:
  /// **'It becomes a playlist in your YouTube Music library.'**
  String get becomesYtPlaylist;

  /// No description provided for @becomesRiflayPlaylist.
  ///
  /// In en, this message translates to:
  /// **'It becomes a Riflay playlist of YouTube Music songs.'**
  String get becomesRiflayPlaylist;

  /// No description provided for @playlistLink.
  ///
  /// In en, this message translates to:
  /// **'Playlist link'**
  String get playlistLink;

  /// No description provided for @notAPlaylistLink.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a Spotify, Apple Music, Deezer, TIDAL or NetEase Cloud Music playlist link'**
  String get notAPlaylistLink;

  /// No description provided for @readingPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Reading the playlist…'**
  String get readingPlaylist;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @songsAddedOf.
  ///
  /// In en, this message translates to:
  /// **'{saved} of {total} songs added.'**
  String songsAddedOf(String saved, String total);

  /// No description provided for @songsAddedOfYt.
  ///
  /// In en, this message translates to:
  /// **'{saved} of {total} songs added to your YouTube Music library.'**
  String songsAddedOfYt(String saved, String total);

  /// No description provided for @firstSongsOnly.
  ///
  /// In en, this message translates to:
  /// **'{service} only shows the first {count} songs without signing in, so the rest were left out.'**
  String firstSongsOnly(int count, String service);

  /// No description provided for @songsNotOnYt.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 song isn\'t on YouTube Music:} other{{count} songs aren\'t on YouTube Music:}}'**
  String songsNotOnYt(int count);

  /// No description provided for @openPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Open playlist'**
  String get openPlaylist;

  /// No description provided for @fmtOpusAbout.
  ///
  /// In en, this message translates to:
  /// **'Smallest files for the same sound. Plays in Riflay and most players.'**
  String get fmtOpusAbout;

  /// No description provided for @fmtM4aAbout.
  ///
  /// In en, this message translates to:
  /// **'The most widely supported. Plays on nearly every phone, TV and speaker.'**
  String get fmtM4aAbout;

  /// No description provided for @fmtFlacAbout.
  ///
  /// In en, this message translates to:
  /// **'Lossless file for players and libraries that want FLAC. YouTube\'s sound is kept exactly; it gets no better.'**
  String get fmtFlacAbout;

  /// No description provided for @fmtMp3About.
  ///
  /// In en, this message translates to:
  /// **'For older players and car stereos. Made from YouTube\'s audio, so it never sounds better than Opus or M4A.'**
  String get fmtMp3About;

  /// No description provided for @kindAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get kindAudio;

  /// No description provided for @kindVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get kindVideo;

  /// No description provided for @vidMp4About.
  ///
  /// In en, this message translates to:
  /// **'H.264 picture and AAC sound. Plays on nearly every phone, TV and computer.'**
  String get vidMp4About;

  /// No description provided for @vidWebmAbout.
  ///
  /// In en, this message translates to:
  /// **'VP9 picture and Opus sound. Smaller files, and the tallest sizes; plays in Riflay and most computers.'**
  String get vidWebmAbout;

  /// No description provided for @flacStandardAbout.
  ///
  /// In en, this message translates to:
  /// **'Same sample rate as YouTube\'s audio. Plays everywhere.'**
  String get flacStandardAbout;

  /// No description provided for @flacCdAbout.
  ///
  /// In en, this message translates to:
  /// **'CD quality, for players and burners that want exactly that.'**
  String get flacCdAbout;

  /// No description provided for @flacHiResAbout.
  ///
  /// In en, this message translates to:
  /// **'Larger files, for libraries kept at 24-bit.'**
  String get flacHiResAbout;

  /// No description provided for @kbpsBest.
  ///
  /// In en, this message translates to:
  /// **'{kbps} kbps (best)'**
  String kbpsBest(String kbps);

  /// No description provided for @videoChoice.
  ///
  /// In en, this message translates to:
  /// **'Video · {container} · {height}'**
  String videoChoice(String container, String height);

  /// No description provided for @bestAvailableLower.
  ///
  /// In en, this message translates to:
  /// **'best available'**
  String get bestAvailableLower;

  /// No description provided for @waitingToStart.
  ///
  /// In en, this message translates to:
  /// **'Waiting to start'**
  String get waitingToStart;

  /// No description provided for @noteDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get noteDownloading;

  /// No description provided for @downloadedTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloaded {title}'**
  String downloadedTitle(String title);

  /// No description provided for @savedToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Saved to your library'**
  String get savedToLibrary;

  /// No description provided for @couldntDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download {title}'**
  String couldntDownloadTitle(String title);

  /// No description provided for @tapRetry.
  ///
  /// In en, this message translates to:
  /// **'Tap Retry to try again.'**
  String get tapRetry;

  /// No description provided for @downloadingSongsNote.
  ///
  /// In en, this message translates to:
  /// **'Downloading {count} songs'**
  String downloadingSongsNote(int count);

  /// No description provided for @openRiflay.
  ///
  /// In en, this message translates to:
  /// **'Open Riflay'**
  String get openRiflay;

  /// No description provided for @downloadsChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Progress of songs being downloaded'**
  String get downloadsChannelDescription;

  /// No description provided for @servicePlaylist.
  ///
  /// In en, this message translates to:
  /// **'{service} playlist'**
  String servicePlaylist(String service);

  /// No description provided for @clearHistoryQuestion.
  ///
  /// In en, this message translates to:
  /// **'Clear listening history?'**
  String get clearHistoryQuestion;

  /// No description provided for @clearHistoryBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{This deletes 1 play from this device. Your library and playlists stay as they are, but your stats, Wraps and lists like Most played start over.} other{This deletes {count} plays from this device. Your library and playlists stay as they are, but your stats, Wraps and lists like Most played start over.}}'**
  String clearHistoryBody(int count);

  /// No description provided for @historyCleared.
  ///
  /// In en, this message translates to:
  /// **'Listening history cleared'**
  String get historyCleared;

  /// No description provided for @keepHistory.
  ///
  /// In en, this message translates to:
  /// **'Keep a listening history on this device'**
  String get keepHistory;

  /// No description provided for @keepHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Powers Your listening stats, monthly Wraps and lists like Most played. It is never sent anywhere. Turning it off stops recording; what is saved stays until you clear it.'**
  String get keepHistorySubtitle;

  /// No description provided for @wrapNotification.
  ///
  /// In en, this message translates to:
  /// **'Monthly Wrap notification'**
  String get wrapNotification;

  /// No description provided for @wrapNotificationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On the 1st, tell me when last month\'s Wrap is ready.'**
  String get wrapNotificationSubtitle;

  /// No description provided for @streakReminder.
  ///
  /// In en, this message translates to:
  /// **'Streak reminder'**
  String get streakReminder;

  /// No description provided for @streakReminderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Once a day, if I haven\'t played anything yet, remind me before my streak ends.'**
  String get streakReminderSubtitle;

  /// No description provided for @streakReminderTime.
  ///
  /// In en, this message translates to:
  /// **'Remind me at'**
  String get streakReminderTime;

  /// No description provided for @streakReminderChannel.
  ///
  /// In en, this message translates to:
  /// **'A daily nudge before your listening streak ends'**
  String get streakReminderChannel;

  /// No description provided for @streakReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Your 1-day streak ends at midnight} other{Your {count}-day streak ends at midnight}}'**
  String streakReminderTitle(int count);

  /// No description provided for @streakReminderBody.
  ///
  /// In en, this message translates to:
  /// **'Play a song for 30 seconds to keep it going.'**
  String get streakReminderBody;

  /// No description provided for @clearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear listening history'**
  String get clearHistory;

  /// No description provided for @nothingSavedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing saved yet'**
  String get nothingSavedYet;

  /// No description provided for @playsSaved.
  ///
  /// In en, this message translates to:
  /// **'{count} plays saved on this device'**
  String playsSaved(int count);

  /// No description provided for @lyricsFile.
  ///
  /// In en, this message translates to:
  /// **'Lyrics file'**
  String get lyricsFile;

  /// No description provided for @embeddedInFile.
  ///
  /// In en, this message translates to:
  /// **'Embedded in the file'**
  String get embeddedInFile;

  /// No description provided for @addLyricsFirst.
  ///
  /// In en, this message translates to:
  /// **'Add some lyrics first.'**
  String get addLyricsFirst;

  /// No description provided for @lrcTimesWrong.
  ///
  /// In en, this message translates to:
  /// **'Some of the times in these lyrics aren\'t written correctly. Start each line with a time like [01:23.45].'**
  String get lrcTimesWrong;

  /// No description provided for @lrcTimesPastEnd.
  ///
  /// In en, this message translates to:
  /// **'These times run past the end of the song. Check that the lyrics belong to it.'**
  String get lrcTimesPastEnd;

  /// No description provided for @couldntStartSession.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start a session. Check that you\'re connected to Wi-Fi.'**
  String get couldntStartSession;

  /// No description provided for @sessionStopped.
  ///
  /// In en, this message translates to:
  /// **'The session stopped. Start it again to keep listening together.'**
  String get sessionStopped;

  /// No description provided for @nameLeft.
  ///
  /// In en, this message translates to:
  /// **'{name} left'**
  String nameLeft(String name);

  /// No description provided for @someone.
  ///
  /// In en, this message translates to:
  /// **'Someone'**
  String get someone;

  /// No description provided for @nameAddedToQueue.
  ///
  /// In en, this message translates to:
  /// **'{name} added {title} to the queue'**
  String nameAddedToQueue(String name, String title);

  /// No description provided for @sessionNotFound.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find that session. Check the code and that you\'re on the same Wi-Fi.'**
  String get sessionNotFound;

  /// No description provided for @sessionNotAnswering.
  ///
  /// In en, this message translates to:
  /// **'That session isn\'t answering. Try again in a moment.'**
  String get sessionNotAnswering;

  /// No description provided for @theHostCap.
  ///
  /// In en, this message translates to:
  /// **'The host'**
  String get theHostCap;

  /// No description provided for @hostEndedSession.
  ///
  /// In en, this message translates to:
  /// **'{host} ended the listening session'**
  String hostEndedSession(String host);

  /// No description provided for @sessionEndedOrDropped.
  ///
  /// In en, this message translates to:
  /// **'The session ended or the connection dropped.'**
  String get sessionEndedOrDropped;

  /// No description provided for @lostHostConnection.
  ///
  /// In en, this message translates to:
  /// **'Lost the connection to the host. Join again to keep listening.'**
  String get lostHostConnection;

  /// No description provided for @listeningTogetherSource.
  ///
  /// In en, this message translates to:
  /// **'Listening together'**
  String get listeningTogetherSource;

  /// No description provided for @youLeftSession.
  ///
  /// In en, this message translates to:
  /// **'You left the listening session'**
  String get youLeftSession;

  /// No description provided for @onlyYtToHostQueue.
  ///
  /// In en, this message translates to:
  /// **'Only songs from YouTube Music can be added to {host}\'s queue.'**
  String onlyYtToHostQueue(String host);

  /// No description provided for @checkGithubUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check GitHub for a newer version of Riflay'**
  String get checkGithubUpdate;

  /// No description provided for @checkingUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingUpdates;

  /// No description provided for @latestVersion.
  ///
  /// In en, this message translates to:
  /// **'You\'re using the latest version'**
  String get latestVersion;

  /// No description provided for @versionAvailable.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available'**
  String versionAvailable(String version);

  /// No description provided for @downloadingVersion.
  ///
  /// In en, this message translates to:
  /// **'Downloading version {version}…'**
  String downloadingVersion(String version);

  /// No description provided for @versionReady.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is ready to install'**
  String versionReady(String version);

  /// No description provided for @openingInstaller.
  ///
  /// In en, this message translates to:
  /// **'Opening the Android installer…'**
  String get openingInstaller;

  /// No description provided for @windowsUpdateNote.
  ///
  /// In en, this message translates to:
  /// **'Riflay will close and reopen after the update. Your library and settings will stay in place.'**
  String get windowsUpdateNote;

  /// No description provided for @windowsUpdateRestart.
  ///
  /// In en, this message translates to:
  /// **'Installing the update. Riflay will reopen when it’s ready…'**
  String get windowsUpdateRestart;

  /// No description provided for @linuxUpdatePassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password in your system\'s window to install the update. Riflay reopens afterwards.'**
  String get linuxUpdatePassword;

  /// No description provided for @linuxUpdateNoPassword.
  ///
  /// In en, this message translates to:
  /// **'The update wasn\'t installed because it needs your password. Try again'**
  String get linuxUpdateNoPassword;

  /// No description provided for @completeInInstaller.
  ///
  /// In en, this message translates to:
  /// **'Complete the update in the Android installer'**
  String get completeInInstaller;

  /// No description provided for @allowInstallUpdates.
  ///
  /// In en, this message translates to:
  /// **'Allow Riflay to install updates, then try again'**
  String get allowInstallUpdates;

  /// No description provided for @differentSigningKey.
  ///
  /// In en, this message translates to:
  /// **'This copy uses a different signing key. Back up your data before installing the release'**
  String get differentSigningKey;

  /// No description provided for @couldntVerifyUpdate.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t verify the update. Try downloading it again'**
  String get couldntVerifyUpdate;

  /// No description provided for @couldntCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates. Try again'**
  String get couldntCheckUpdates;

  /// No description provided for @couldntUpdateRiflay.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update Riflay. Try again'**
  String get couldntUpdateRiflay;

  /// No description provided for @installUpdate.
  ///
  /// In en, this message translates to:
  /// **'Install update'**
  String get installUpdate;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// Settings › About: puts the version already installed on again (shown when it is the latest release).
  ///
  /// In en, this message translates to:
  /// **'Reinstall latest version'**
  String get reinstallLatestVersion;

  /// No description provided for @downloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get downloadUpdate;

  /// No description provided for @getUpdate.
  ///
  /// In en, this message translates to:
  /// **'Get update'**
  String get getUpdate;

  /// No description provided for @spotifySignInExpired.
  ///
  /// In en, this message translates to:
  /// **'Your Spotify sign-in has expired. Sign in again.'**
  String get spotifySignInExpired;

  /// No description provided for @recommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get recommended;

  /// No description provided for @bestAvailableWith.
  ///
  /// In en, this message translates to:
  /// **'Best available ({label})'**
  String bestAvailableWith(String label);

  /// No description provided for @downloadAsTitle.
  ///
  /// In en, this message translates to:
  /// **'Download as'**
  String get downloadAsTitle;

  /// No description provided for @downloadTrackTitle.
  ///
  /// In en, this message translates to:
  /// **'Download track'**
  String get downloadTrackTitle;

  /// No description provided for @audioFormat.
  ///
  /// In en, this message translates to:
  /// **'Audio format'**
  String get audioFormat;

  /// No description provided for @bitrateQuality.
  ///
  /// In en, this message translates to:
  /// **'Bitrate quality'**
  String get bitrateQuality;

  /// No description provided for @fmtTagUniversal.
  ///
  /// In en, this message translates to:
  /// **'Universal'**
  String get fmtTagUniversal;

  /// No description provided for @fmtTagModern.
  ///
  /// In en, this message translates to:
  /// **'Modern'**
  String get fmtTagModern;

  /// No description provided for @downloadFormatAction.
  ///
  /// In en, this message translates to:
  /// **'Download {format}'**
  String downloadFormatAction(String format);

  /// No description provided for @savedToFolder.
  ///
  /// In en, this message translates to:
  /// **'Saved to {folder}'**
  String savedToFolder(String folder);

  /// No description provided for @couldntLookUpSizes.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t look up video sizes.'**
  String get couldntLookUpSizes;

  /// No description provided for @smallerFilesClosest.
  ///
  /// In en, this message translates to:
  /// **'Smaller files, with a little less full sound. Uses the closest version YouTube offers.'**
  String get smallerFilesClosest;

  /// No description provided for @musicFolders.
  ///
  /// In en, this message translates to:
  /// **'Music folders'**
  String get musicFolders;

  /// No description provided for @keepLibraryUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Keep the library up to date'**
  String get keepLibraryUpToDate;

  /// No description provided for @keepLibraryOpen.
  ///
  /// In en, this message translates to:
  /// **'New songs in your music folders are added, and songs you delete or move are taken out, each time you open Riflay.'**
  String get keepLibraryOpen;

  /// No description provided for @keepLibraryWatch.
  ///
  /// In en, this message translates to:
  /// **'New songs in your music folders are added, and songs you delete or move are taken out, without adding the folder again.'**
  String get keepLibraryWatch;

  /// No description provided for @checkNow.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get checkNow;

  /// No description provided for @addFolderFirst.
  ///
  /// In en, this message translates to:
  /// **'Add a music folder from the library first.'**
  String get addFolderFirst;

  /// No description provided for @checkingDots.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get checkingDots;

  /// No description provided for @lookAtFoldersAgain.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Look at your music folder again.} other{Look at your {count} music folders again.}}'**
  String lookAtFoldersAgain(int count);

  /// No description provided for @stopWatching.
  ///
  /// In en, this message translates to:
  /// **'Stop watching'**
  String get stopWatching;

  /// No description provided for @tidyUp.
  ///
  /// In en, this message translates to:
  /// **'Tidy up'**
  String get tidyUp;

  /// No description provided for @findDuplicates.
  ///
  /// In en, this message translates to:
  /// **'Find songs you have twice'**
  String get findDuplicates;

  /// No description provided for @findDuplicatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The same song in different files, so you can keep the best one.'**
  String get findDuplicatesSubtitle;

  /// No description provided for @sessionQr.
  ///
  /// In en, this message translates to:
  /// **'Session QR code'**
  String get sessionQr;

  /// No description provided for @sessionQrSemantics.
  ///
  /// In en, this message translates to:
  /// **'Listening session QR code'**
  String get sessionQrSemantics;

  /// No description provided for @sessionQrHowTo.
  ///
  /// In en, this message translates to:
  /// **'In Riflay on another device, open Listen together and choose Scan QR code.'**
  String get sessionQrHowTo;

  /// No description provided for @notASessionQr.
  ///
  /// In en, this message translates to:
  /// **'That QR code is not a Riflay session code.'**
  String get notASessionQr;

  /// No description provided for @noSessionInImage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find a Riflay session code in that image.'**
  String get noSessionInImage;

  /// No description provided for @couldntReadImage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that image. Try another one.'**
  String get couldntReadImage;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable. Allow camera access in your device settings, or open a QR image.'**
  String get cameraUnavailable;

  /// No description provided for @openQrImageToJoin.
  ///
  /// In en, this message translates to:
  /// **'Open an image of the session QR code to join.'**
  String get openQrImageToJoin;

  /// No description provided for @pointCamera.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the session QR code shown in Riflay.'**
  String get pointCamera;

  /// No description provided for @readingImage.
  ///
  /// In en, this message translates to:
  /// **'Reading image…'**
  String get readingImage;

  /// No description provided for @openQrImage.
  ///
  /// In en, this message translates to:
  /// **'Open QR image'**
  String get openQrImage;

  /// No description provided for @motionGlide.
  ///
  /// In en, this message translates to:
  /// **'Glide'**
  String get motionGlide;

  /// No description provided for @motionFadeThrough.
  ///
  /// In en, this message translates to:
  /// **'Fade through'**
  String get motionFadeThrough;

  /// No description provided for @motionSoftZoom.
  ///
  /// In en, this message translates to:
  /// **'Soft zoom'**
  String get motionSoftZoom;

  /// No description provided for @motionSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide'**
  String get motionSlide;

  /// No description provided for @motionCurtain.
  ///
  /// In en, this message translates to:
  /// **'Curtain reveal'**
  String get motionCurtain;

  /// No description provided for @motionCircular.
  ///
  /// In en, this message translates to:
  /// **'Circular reveal'**
  String get motionCircular;

  /// No description provided for @motionSide.
  ///
  /// In en, this message translates to:
  /// **'Side reveal'**
  String get motionSide;

  /// No description provided for @motionDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond reveal'**
  String get motionDiamond;

  /// No description provided for @speedFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get speedFast;

  /// No description provided for @speedRelaxed.
  ///
  /// In en, this message translates to:
  /// **'Relaxed'**
  String get speedRelaxed;

  /// No description provided for @serviceSignedOutSettings.
  ///
  /// In en, this message translates to:
  /// **'{service} signed you out. Connect it again in Settings.'**
  String serviceSignedOutSettings(String service);

  /// No description provided for @lostConnectionTo.
  ///
  /// In en, this message translates to:
  /// **'Lost connection to {device}'**
  String lostConnectionTo(String device);

  /// No description provided for @couldntPlayOn.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play on {device}'**
  String couldntPlayOn(String device);

  /// No description provided for @pasteYtLink.
  ///
  /// In en, this message translates to:
  /// **'Paste a YouTube link to a video or playlist.'**
  String get pasteYtLink;

  /// No description provided for @linkLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load that link. It may be private, removed or region-locked.'**
  String get linkLoadFailed;

  /// No description provided for @importFromYtBody.
  ///
  /// In en, this message translates to:
  /// **'Downloads the audio track and adds it to your library.'**
  String get importFromYtBody;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @bestQualityNote.
  ///
  /// In en, this message translates to:
  /// **'Saved in the best quality YouTube offers (up to ~160 kbps Opus/AAC), without re-encoding.'**
  String get bestQualityNote;

  /// No description provided for @downloadCount.
  ///
  /// In en, this message translates to:
  /// **'Download {count}'**
  String downloadCount(String count);

  /// No description provided for @aboutSize.
  ///
  /// In en, this message translates to:
  /// **'About {size}'**
  String aboutSize(String size);

  /// No description provided for @aboutSizeTotal.
  ///
  /// In en, this message translates to:
  /// **'About {size} total'**
  String aboutSizeTotal(String size);

  /// No description provided for @ytPlaylistLine.
  ///
  /// In en, this message translates to:
  /// **'Playlist • {author} • {count} videos'**
  String ytPlaylistLine(int count, String author);

  /// No description provided for @checkingSize.
  ///
  /// In en, this message translates to:
  /// **'Checking size…'**
  String get checkingSize;

  /// No description provided for @eqBitPerfectNote.
  ///
  /// In en, this message translates to:
  /// **'Bit-perfect mode is on, so the equalizer is bypassed. Turn it off in Settings › Sound › Output & quality.'**
  String get eqBitPerfectNote;

  /// No description provided for @eqCompareA.
  ///
  /// In en, this message translates to:
  /// **'A · EQ on'**
  String get eqCompareA;

  /// No description provided for @eqCompareB.
  ///
  /// In en, this message translates to:
  /// **'B · EQ off'**
  String get eqCompareB;

  /// No description provided for @eqCompareNote.
  ///
  /// In en, this message translates to:
  /// **'Compare with the same loudness: B is turned down {db} dB.'**
  String eqCompareNote(String db);

  /// No description provided for @eqHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a preset or drag the sliders. Tap a frequency to fine-tune it.'**
  String get eqHint;

  /// No description provided for @eqHeadroom.
  ///
  /// In en, this message translates to:
  /// **'Headroom {db} dB, so boosted bands never distort.'**
  String eqHeadroom(String db);

  /// No description provided for @eqHeadroomAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get eqHeadroomAuto;

  /// No description provided for @eqHeadroomNone.
  ///
  /// In en, this message translates to:
  /// **'0 dB, no headroom. Works even with the equalizer off.'**
  String get eqHeadroomNone;

  /// No description provided for @eqHeadroomAutoLocked.
  ///
  /// In en, this message translates to:
  /// **'Headroom is on Auto. Turn Auto off to set it by hand.'**
  String get eqHeadroomAutoLocked;

  /// No description provided for @eqAutoHeadroomOn.
  ///
  /// In en, this message translates to:
  /// **'Lowers the preamp when equalizer bands are boosted'**
  String get eqAutoHeadroomOn;

  /// No description provided for @eqAutoHeadroomOff.
  ///
  /// In en, this message translates to:
  /// **'Off: stays at 0 dB unless set above'**
  String get eqAutoHeadroomOff;

  /// No description provided for @eqHeadroomLimiter.
  ///
  /// In en, this message translates to:
  /// **'Limiter (louder)'**
  String get eqHeadroomLimiter;

  /// No description provided for @eqHeadroomLimiterHint.
  ///
  /// In en, this message translates to:
  /// **'Lowers half as much and catches the peaks with a limiter, so the equalizer stays loud without clipping'**
  String get eqHeadroomLimiterHint;

  /// No description provided for @changeFrequency.
  ///
  /// In en, this message translates to:
  /// **'Change frequency and width'**
  String get changeFrequency;

  /// No description provided for @bandNumber.
  ///
  /// In en, this message translates to:
  /// **'Band {number}'**
  String bandNumber(String number);

  /// No description provided for @defaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultLabel;

  /// No description provided for @newReleases.
  ///
  /// In en, this message translates to:
  /// **'New releases'**
  String get newReleases;

  /// No description provided for @couldntLoadPage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this page. Check your internet connection.'**
  String get couldntLoadPage;

  /// No description provided for @removedFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Removed from your library'**
  String get removedFromLibrary;

  /// No description provided for @saveToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Save to library'**
  String get saveToLibrary;

  /// No description provided for @phaseDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get phaseDownloading;

  /// No description provided for @converting.
  ///
  /// In en, this message translates to:
  /// **'Converting…'**
  String get converting;

  /// No description provided for @finishing.
  ///
  /// In en, this message translates to:
  /// **'Finishing…'**
  String get finishing;

  /// No description provided for @needsFfmpegMp3.
  ///
  /// In en, this message translates to:
  /// **'MP3 downloads need ffmpeg, which isn\'t available here. Pick another format in Settings › Library & downloads › Downloads.'**
  String get needsFfmpegMp3;

  /// No description provided for @noFlacHere.
  ///
  /// In en, this message translates to:
  /// **'FLAC downloads aren\'t available on this device. Pick another format in Settings › Library & downloads › Downloads.'**
  String get noFlacHere;

  /// No description provided for @mobileDataOff.
  ///
  /// In en, this message translates to:
  /// **'Mobile data downloads are off. Connect to Wi-Fi, or allow them in Settings › Library & downloads › Downloads.'**
  String get mobileDataOff;

  /// No description provided for @couldntDownloadSong.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download this song. Try again later.'**
  String get couldntDownloadSong;

  /// No description provided for @spotifyLinePlaylist.
  ///
  /// In en, this message translates to:
  /// **'{name}: {found} of {total} songs'**
  String spotifyLinePlaylist(String name, String found, String total);

  /// No description provided for @spotifyLineAlbumSaved.
  ///
  /// In en, this message translates to:
  /// **'{name}: saved to your library'**
  String spotifyLineAlbumSaved(String name);

  /// No description provided for @spotifyLineFollowed.
  ///
  /// In en, this message translates to:
  /// **'{name}: followed'**
  String spotifyLineFollowed(String name);

  /// No description provided for @spotifyLineArtistMissing.
  ///
  /// In en, this message translates to:
  /// **'{name}: not found on YouTube Music'**
  String spotifyLineArtistMissing(String name);

  /// No description provided for @spotifyLineNoSongs.
  ///
  /// In en, this message translates to:
  /// **'{name}: no songs found on YouTube Music'**
  String spotifyLineNoSongs(String name);

  /// No description provided for @spotifyLineFailed.
  ///
  /// In en, this message translates to:
  /// **'{name}: {problem}'**
  String spotifyLineFailed(String name, String problem);

  /// No description provided for @somethingWentWrong.
  ///
  /// In en, this message translates to:
  /// **'something went wrong'**
  String get somethingWentWrong;

  /// No description provided for @positionOf.
  ///
  /// In en, this message translates to:
  /// **'{kind} {position} of {count}'**
  String positionOf(String kind, String position, String count);

  /// No description provided for @signInYtFirst.
  ///
  /// In en, this message translates to:
  /// **'sign in to YouTube Music first'**
  String get signInYtFirst;

  /// No description provided for @hideRiflay.
  ///
  /// In en, this message translates to:
  /// **'Hide Riflay'**
  String get hideRiflay;

  /// No description provided for @showRiflay.
  ///
  /// In en, this message translates to:
  /// **'Show Riflay'**
  String get showRiflay;

  /// No description provided for @quitRiflay.
  ///
  /// In en, this message translates to:
  /// **'Quit Riflay'**
  String get quitRiflay;

  /// No description provided for @convertingToFlac.
  ///
  /// In en, this message translates to:
  /// **'Converting {title} to FLAC…'**
  String convertingToFlac(String title);

  /// No description provided for @convertingSongsToFlac.
  ///
  /// In en, this message translates to:
  /// **'Converting {count} songs to FLAC…'**
  String convertingSongsToFlac(int count);

  /// No description provided for @convertedToFlac.
  ///
  /// In en, this message translates to:
  /// **'Converted {title} to FLAC'**
  String convertedToFlac(String title);

  /// No description provided for @alreadyLossless.
  ///
  /// In en, this message translates to:
  /// **'{title} is already lossless'**
  String alreadyLossless(String title);

  /// No description provided for @couldntConvert.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t convert {title}'**
  String couldntConvert(String title);

  /// No description provided for @convertedSongsToFlac.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Converted 1 song to FLAC} other{Converted {count} songs to FLAC}}'**
  String convertedSongsToFlac(int count);

  /// No description provided for @convertedSomeFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Converted 1 song to FLAC, {failed} couldn\'t be converted} other{Converted {count} songs to FLAC, {failed} couldn\'t be converted}}'**
  String convertedSomeFailed(int count, int failed);

  /// No description provided for @couldntConvertThese.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t convert these songs'**
  String get couldntConvertThese;

  /// No description provided for @addedSongsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 song} other{Added {count} songs}}'**
  String addedSongsCount(int count);

  /// No description provided for @allowReadMusic.
  ///
  /// In en, this message translates to:
  /// **'Allow Riflay to read your music to add a folder'**
  String get allowReadMusic;

  /// No description provided for @couldntAddMusic.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add that music'**
  String get couldntAddMusic;

  /// No description provided for @pressBackToExit.
  ///
  /// In en, this message translates to:
  /// **'Press back again to exit'**
  String get pressBackToExit;

  /// No description provided for @downloadingAudio.
  ///
  /// In en, this message translates to:
  /// **'Downloading audio…'**
  String get downloadingAudio;

  /// No description provided for @view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get view;

  /// No description provided for @resizeSidebar.
  ///
  /// In en, this message translates to:
  /// **'Resize sidebar'**
  String get resizeSidebar;

  /// No description provided for @resizeSidePanel.
  ///
  /// In en, this message translates to:
  /// **'Resize side panel'**
  String get resizeSidePanel;

  /// No description provided for @signInToSpotify.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Spotify'**
  String get signInToSpotify;

  /// No description provided for @checkingSession.
  ///
  /// In en, this message translates to:
  /// **'Checking the session…'**
  String get checkingSession;

  /// No description provided for @spotifyHandlesSignIn.
  ///
  /// In en, this message translates to:
  /// **'Spotify handles the sign-in. Riflay only reads your library.'**
  String get spotifyHandlesSignIn;

  /// No description provided for @couldntLoadSignIn.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the sign-in page. Check your internet connection.'**
  String get couldntLoadSignIn;

  /// No description provided for @noSessionYet.
  ///
  /// In en, this message translates to:
  /// **'No signed-in session on this page yet. Finish signing in above, then tap Try again.'**
  String get noSessionYet;

  /// No description provided for @couldntReadSpotifySession.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the Spotify session. Try again.'**
  String get couldntReadSpotifySession;

  /// No description provided for @signInToYt.
  ///
  /// In en, this message translates to:
  /// **'Sign in to YouTube Music'**
  String get signInToYt;

  /// No description provided for @googleHandlesSignIn.
  ///
  /// In en, this message translates to:
  /// **'Google handles the sign-in. Riflay only keeps the session.'**
  String get googleHandlesSignIn;

  /// No description provided for @couldNotUseSignIn.
  ///
  /// In en, this message translates to:
  /// **'Could not use that sign-in.'**
  String get couldNotUseSignIn;

  /// No description provided for @nothingIsPlaying.
  ///
  /// In en, this message translates to:
  /// **'Nothing is playing'**
  String get nothingIsPlaying;

  /// No description provided for @pressEscToExit.
  ///
  /// In en, this message translates to:
  /// **'Press Esc to exit full screen'**
  String get pressEscToExit;

  /// No description provided for @hideEqualizer.
  ///
  /// In en, this message translates to:
  /// **'Hide equalizer'**
  String get hideEqualizer;

  /// No description provided for @videoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This video is unavailable.'**
  String get videoUnavailable;

  /// No description provided for @videoUnplayable.
  ///
  /// In en, this message translates to:
  /// **'This video can\'t be played (private, age-restricted or region-locked).'**
  String get videoUnplayable;

  /// No description provided for @muxFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t combine the picture and the sound. Try again, or pick another size in Settings › Library & downloads › Downloads.'**
  String get muxFailed;

  /// No description provided for @noInternetTryAgain.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Try again.'**
  String get noInternetTryAgain;

  /// No description provided for @flacBiggerOne.
  ///
  /// In en, this message translates to:
  /// **'The FLAC file will be bigger than the original. The sound stays the same: FLAC can\'t bring back what the original already lost.'**
  String get flacBiggerOne;

  /// No description provided for @flacBiggerEach.
  ///
  /// In en, this message translates to:
  /// **'Each FLAC file will be bigger than the original. The sound stays the same: FLAC can\'t bring back what the original already lost.'**
  String get flacBiggerEach;

  /// No description provided for @ownSongsStay.
  ///
  /// In en, this message translates to:
  /// **'Songs you added yourself stay as they are, next to their FLAC.'**
  String get ownSongsStay;

  /// No description provided for @quality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get quality;

  /// No description provided for @convert.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get convert;

  /// No description provided for @betaMusixmatchBody.
  ///
  /// In en, this message translates to:
  /// **'Look for word-by-word lyrics on Musixmatch when other sources have none.'**
  String get betaMusixmatchBody;

  /// No description provided for @betaVideoModeBody.
  ///
  /// In en, this message translates to:
  /// **'Watch a song\'s music video in the player, in step with the song.'**
  String get betaVideoModeBody;

  /// No description provided for @betaDirectUsbBody.
  ///
  /// In en, this message translates to:
  /// **'Play straight to a USB DAC, past Android. Experimental.'**
  String get betaDirectUsbBody;

  /// No description provided for @mostPlayed.
  ///
  /// In en, this message translates to:
  /// **'Most played'**
  String get mostPlayed;

  /// No description provided for @notPlayedForAWhile.
  ///
  /// In en, this message translates to:
  /// **'Not played for a while'**
  String get notPlayedForAWhile;

  /// No description provided for @thisSong.
  ///
  /// In en, this message translates to:
  /// **'this song'**
  String get thisSong;

  /// No description provided for @addMusicFolder.
  ///
  /// In en, this message translates to:
  /// **'Add music folder'**
  String get addMusicFolder;

  /// No description provided for @couldntReachDevice.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {device}'**
  String couldntReachDevice(String device);

  /// No description provided for @multiroom.
  ///
  /// In en, this message translates to:
  /// **'Play on several devices'**
  String get multiroom;

  /// No description provided for @multiroomPlayOn.
  ///
  /// In en, this message translates to:
  /// **'Play on {count} devices'**
  String multiroomPlayOn(int count);

  /// No description provided for @multiroomNote.
  ///
  /// In en, this message translates to:
  /// **'Pick two or more devices. They start on their own, so rooms can sound slightly out of step.'**
  String get multiroomNote;

  /// No description provided for @presetClassicNote.
  ///
  /// In en, this message translates to:
  /// **'The player as it has always been, the cover pulsing with the music'**
  String get presetClassicNote;

  /// No description provided for @presetStackedNote.
  ///
  /// In en, this message translates to:
  /// **'The cover as the page, joined buttons, a thick bar and a wide Play button'**
  String get presetStackedNote;

  /// No description provided for @presetKawaiiNote.
  ///
  /// In en, this message translates to:
  /// **'The cover fades into the page, with plain icons, a wavy line and the volume behind a button'**
  String get presetKawaiiNote;

  /// No description provided for @useThisColour.
  ///
  /// In en, this message translates to:
  /// **'Use this colour'**
  String get useThisColour;

  /// No description provided for @saturationBrightness.
  ///
  /// In en, this message translates to:
  /// **'Saturation and brightness'**
  String get saturationBrightness;

  /// No description provided for @hue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get hue;

  /// No description provided for @wrapReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your {month} in music is ready'**
  String wrapReadyTitle(String month);

  /// No description provided for @monthlyWrap.
  ///
  /// In en, this message translates to:
  /// **'Monthly Wrap'**
  String get monthlyWrap;

  /// No description provided for @monthlyWrapChannel.
  ///
  /// In en, this message translates to:
  /// **'Your month in music, once it is over'**
  String get monthlyWrapChannel;

  /// No description provided for @tapToSeeListened.
  ///
  /// In en, this message translates to:
  /// **'Tap to see what you listened to.'**
  String get tapToSeeListened;

  /// No description provided for @vizOffBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Off while Bit-perfect is on: nothing may change the sound on its way to your DAC'**
  String get vizOffBitPerfect;

  /// No description provided for @vizOffLightweight.
  ///
  /// In en, this message translates to:
  /// **'Off in the Lightweight performance mode'**
  String get vizOffLightweight;

  /// No description provided for @vizOffReducedMotion.
  ///
  /// In en, this message translates to:
  /// **'Off while Motion is reduced'**
  String get vizOffReducedMotion;

  /// No description provided for @vizHiddenDop.
  ///
  /// In en, this message translates to:
  /// **'Hidden while this song plays as DSD over DoP'**
  String get vizHiddenDop;

  /// No description provided for @vizHiddenCasting.
  ///
  /// In en, this message translates to:
  /// **'Hidden while playing on another device'**
  String get vizHiddenCasting;

  /// No description provided for @minimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimize;

  /// No description provided for @maximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get maximize;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// No description provided for @whilePlaying.
  ///
  /// In en, this message translates to:
  /// **'While playing'**
  String get whilePlaying;

  /// No description provided for @whileRiflayOpen.
  ///
  /// In en, this message translates to:
  /// **'While Riflay is open'**
  String get whileRiflayOpen;

  /// No description provided for @moreOptionsFor.
  ///
  /// In en, this message translates to:
  /// **'More options for {title}'**
  String moreOptionsFor(String title);

  /// No description provided for @removedFileNotDeleted.
  ///
  /// In en, this message translates to:
  /// **'Removed from your library; the file couldn\'t be deleted.'**
  String get removedFileNotDeleted;

  /// No description provided for @couldntPlayOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play {title} on {device}'**
  String couldntPlayOnDevice(String title, String device);

  /// No description provided for @tallerAsWebm.
  ///
  /// In en, this message translates to:
  /// **'{size} is available as WebM.'**
  String tallerAsWebm(String size);

  /// No description provided for @dsdUseDacVolume.
  ///
  /// In en, this message translates to:
  /// **'DSD goes to your DAC as it is: use the DAC\'s volume'**
  String get dsdUseDacVolume;

  /// No description provided for @streamsOnline.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music: needs internet'**
  String get streamsOnline;

  /// No description provided for @playsOfflineHere.
  ///
  /// In en, this message translates to:
  /// **'On this device: plays offline'**
  String get playsOfflineHere;

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @offWhileDirect.
  ///
  /// In en, this message translates to:
  /// **'Off while the sound goes straight to your DAC'**
  String get offWhileDirect;

  /// No description provided for @ffmpegOneTime.
  ///
  /// In en, this message translates to:
  /// **'Getting this ready: a one-time download (about 40 MB)…'**
  String get ffmpegOneTime;

  /// No description provided for @matugenInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose a valid Matugen JSON color file. Keeping the last working colors.'**
  String get matugenInvalid;

  /// No description provided for @couldntSignInSpotify.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in to Spotify. Try again.'**
  String get couldntSignInSpotify;

  /// No description provided for @somethingWentWrongRetry.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get somethingWentWrongRetry;

  /// No description provided for @videoCouldntLoad.
  ///
  /// In en, this message translates to:
  /// **'The video couldn\'t load, so the song plays on its own.'**
  String get videoCouldntLoad;

  /// No description provided for @keySpace.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get keySpace;

  /// No description provided for @forward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get forward;

  /// No description provided for @deletePlaylistBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be deleted. The songs stay in your library.'**
  String deletePlaylistBody(String name);

  /// No description provided for @lyricsOtherVersion.
  ///
  /// In en, this message translates to:
  /// **'These lyrics are from a different recording of the same song (for example, the studio version instead of a live performance). The words may be correct, but their timing may not match. Open the lyrics menu > Adjust timing to shift them.'**
  String get lyricsOtherVersion;

  /// No description provided for @backToCurrentLine.
  ///
  /// In en, this message translates to:
  /// **'Back to current line'**
  String get backToCurrentLine;

  /// No description provided for @signInWindowClosed.
  ///
  /// In en, this message translates to:
  /// **'The sign-in window closed unexpectedly. Try again.'**
  String get signInWindowClosed;

  /// No description provided for @spotifySignInWindowClosed.
  ///
  /// In en, this message translates to:
  /// **'The Spotify sign-in window closed unexpectedly. Try again.'**
  String get spotifySignInWindowClosed;

  /// No description provided for @deviceDidntRespond.
  ///
  /// In en, this message translates to:
  /// **'{device} didn\'t respond'**
  String deviceDidntRespond(String device);

  /// No description provided for @theDevice.
  ///
  /// In en, this message translates to:
  /// **'The device'**
  String get theDevice;

  /// No description provided for @ytReturnedNothing.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music returned nothing. Check your connection.'**
  String get ytReturnedNothing;

  /// No description provided for @signInToChangeYt.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google to change your YouTube Music library.'**
  String get signInToChangeYt;

  /// No description provided for @notYtInvite.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a YouTube Music invite link.'**
  String get notYtInvite;

  /// No description provided for @noInternetCheck.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check it and try again.'**
  String get noInternetCheck;

  /// No description provided for @ytDidntCreatePlaylist.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music did not create the playlist.'**
  String get ytDidntCreatePlaylist;

  /// No description provided for @ytDidntTakeChange.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music didn\'t take that change. Try again.'**
  String get ytDidntTakeChange;

  /// No description provided for @ytDidntMakeInvite.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music did not make an invite link.'**
  String get ytDidntMakeInvite;

  /// No description provided for @notPlaylistLinkFrom.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a playlist link from {services}.'**
  String notPlaylistLinkFrom(String services);

  /// No description provided for @playlistEmptyOrPrivate.
  ///
  /// In en, this message translates to:
  /// **'That playlist is empty, or it\'s private.'**
  String get playlistEmptyOrPrivate;

  /// No description provided for @playlistMissingOrPrivate.
  ///
  /// In en, this message translates to:
  /// **'That playlist doesn\'t exist, or it\'s private.'**
  String get playlistMissingOrPrivate;

  /// No description provided for @spotifyPageChanged.
  ///
  /// In en, this message translates to:
  /// **'Spotify changed its page; this link can\'t be read right now.'**
  String get spotifyPageChanged;

  /// No description provided for @unexpectedDeezerReply.
  ///
  /// In en, this message translates to:
  /// **'Unexpected reply from Deezer.'**
  String get unexpectedDeezerReply;

  /// No description provided for @lbTokenInvalid.
  ///
  /// In en, this message translates to:
  /// **'ListenBrainz says this token isn\'t valid.'**
  String get lbTokenInvalid;

  /// No description provided for @noneOfItsSongsOnYt.
  ///
  /// In en, this message translates to:
  /// **'None of its songs are on YouTube Music.'**
  String get noneOfItsSongsOnYt;

  /// No description provided for @accentNamed.
  ///
  /// In en, this message translates to:
  /// **'{name} accent'**
  String accentNamed(String name);

  /// No description provided for @frequencyHz.
  ///
  /// In en, this message translates to:
  /// **'Frequency: {hz}Hz'**
  String frequencyHz(String hz);

  /// No description provided for @deletedNamed.
  ///
  /// In en, this message translates to:
  /// **'Deleted \"{title}\"'**
  String deletedNamed(String title);

  /// No description provided for @spotifySongsNotFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{name}: 1 song not found} other{{name}: {count} songs not found}}'**
  String spotifySongsNotFound(int count, String name);

  /// No description provided for @statsListened.
  ///
  /// In en, this message translates to:
  /// **'listened'**
  String get statsListened;

  /// No description provided for @statsSongsUnit.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{song} other{songs}}'**
  String statsSongsUnit(int count);

  /// No description provided for @statsPlaysUnit.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{play} other{plays}}'**
  String statsPlaysUnit(int count);

  /// No description provided for @albumsPlural.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 album} other{{count} albums}}'**
  String albumsPlural(int count);

  /// No description provided for @listensWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{who}. 1 listen waiting to be sent.} other{{who}. {count} listens waiting to be sent.}}'**
  String listensWaiting(int count, String who);

  /// No description provided for @sessionCodeHint.
  ///
  /// In en, this message translates to:
  /// **'ABC123 or ABCDE-FGHJK'**
  String get sessionCodeHint;

  /// No description provided for @downloadedTools.
  ///
  /// In en, this message translates to:
  /// **'Downloaded tools'**
  String get downloadedTools;

  /// No description provided for @deleteExecutables.
  ///
  /// In en, this message translates to:
  /// **'Delete executables'**
  String get deleteExecutables;

  /// No description provided for @downloadedToolsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find and delete FFmpeg and yt-dlp downloaded by Riflay.'**
  String get downloadedToolsSubtitle;

  /// No description provided for @downloadedToolsIntro.
  ///
  /// In en, this message translates to:
  /// **'Only tools downloaded by Riflay are listed here. System-installed tools are managed separately.'**
  String get downloadedToolsIntro;

  /// No description provided for @noDownloadedTools.
  ///
  /// In en, this message translates to:
  /// **'No downloaded executables found.'**
  String get noDownloadedTools;

  /// No description provided for @deleteAllExecutables.
  ///
  /// In en, this message translates to:
  /// **'Delete all executables'**
  String get deleteAllExecutables;

  /// No description provided for @deleteExecutablesQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete downloaded executables?'**
  String get deleteExecutablesQuestion;

  /// No description provided for @deleteExecutablesBody.
  ///
  /// In en, this message translates to:
  /// **'Riflay will download these tools again when needed. Your music and settings will stay.'**
  String get deleteExecutablesBody;

  /// No description provided for @executablesDeleted.
  ///
  /// In en, this message translates to:
  /// **'Downloaded executables deleted.'**
  String get executablesDeleted;

  /// No description provided for @couldntFindExecutables.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find downloaded executables. Try again.'**
  String get couldntFindExecutables;

  /// No description provided for @couldntDeleteExecutables.
  ///
  /// In en, this message translates to:
  /// **'Some executables couldn\'t be deleted. Try again.'**
  String get couldntDeleteExecutables;

  /// No description provided for @presetLiquidStackedNote.
  ///
  /// In en, this message translates to:
  /// **'Stacked, with Liquid Glass controls and glass tabs on phones'**
  String get presetLiquidStackedNote;

  /// No description provided for @presetLiquidKawaiiNote.
  ///
  /// In en, this message translates to:
  /// **'Kawaii, with Liquid Glass controls and glass tabs on phones'**
  String get presetLiquidKawaiiNote;

  /// No description provided for @liquidGlassControls.
  ///
  /// In en, this message translates to:
  /// **'Liquid Glass controls'**
  String get liquidGlassControls;

  /// No description provided for @liquidGlassControlsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Frost the player’s buttons. Choose below which other parts are glass too.'**
  String get liquidGlassControlsSubtitle;

  /// No description provided for @glassSeekBar.
  ///
  /// In en, this message translates to:
  /// **'Glass progress bar'**
  String get glassSeekBar;

  /// No description provided for @glassTransport.
  ///
  /// In en, this message translates to:
  /// **'Glass playback buttons'**
  String get glassTransport;

  /// No description provided for @glassTransportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Previous, play/pause and next'**
  String get glassTransportSubtitle;

  /// No description provided for @glassVolume.
  ///
  /// In en, this message translates to:
  /// **'Glass volume'**
  String get glassVolume;

  /// No description provided for @setupWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Riflay'**
  String get setupWelcome;

  /// No description provided for @setupSpotifyHint.
  ///
  /// In en, this message translates to:
  /// **'Browse your playlists and liked songs. Songs play from Spotify only with Premium, otherwise from YouTube Music.'**
  String get setupSpotifyHint;

  /// No description provided for @setupSpotifyHintYt.
  ///
  /// In en, this message translates to:
  /// **'Browse your playlists and liked songs. Songs play from YouTube Music.'**
  String get setupSpotifyHintYt;

  /// No description provided for @setupImportHint.
  ///
  /// In en, this message translates to:
  /// **'Bring playlists from a link or a local M3U file.'**
  String get setupImportHint;

  /// No description provided for @importM3u.
  ///
  /// In en, this message translates to:
  /// **'Import M3U file'**
  String get importM3u;

  /// No description provided for @m3uReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read any local music files from this playlist.'**
  String get m3uReadFailed;

  /// No description provided for @coverCollage.
  ///
  /// In en, this message translates to:
  /// **'Four-cover collage'**
  String get coverCollage;

  /// No description provided for @dragCover.
  ///
  /// In en, this message translates to:
  /// **'Drag to set the focal point'**
  String get dragCover;

  /// No description provided for @playlistTools.
  ///
  /// In en, this message translates to:
  /// **'Playlist tools'**
  String get playlistTools;

  /// No description provided for @copyThrough.
  ///
  /// In en, this message translates to:
  /// **'Duplicate through song'**
  String get copyThrough;

  /// No description provided for @trackNote.
  ///
  /// In en, this message translates to:
  /// **'Playlist song note'**
  String get trackNote;

  /// No description provided for @compareLists.
  ///
  /// In en, this message translates to:
  /// **'Compare playlists'**
  String get compareLists;

  /// No description provided for @inBoth.
  ///
  /// In en, this message translates to:
  /// **'In both playlists'**
  String get inBoth;

  /// No description provided for @exportRelative.
  ///
  /// In en, this message translates to:
  /// **'Export local songs as relative M3U'**
  String get exportRelative;

  /// No description provided for @songBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Song bookmarks'**
  String get songBookmarks;

  /// No description provided for @addBookmark.
  ///
  /// In en, this message translates to:
  /// **'Name this position'**
  String get addBookmark;

  /// No description provided for @inPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists containing this song'**
  String get inPlaylists;

  /// No description provided for @copyAtTime.
  ///
  /// In en, this message translates to:
  /// **'Copy link at current time'**
  String get copyAtTime;

  /// No description provided for @insertAfter.
  ///
  /// In en, this message translates to:
  /// **'Move after song'**
  String get insertAfter;

  /// No description provided for @skipOnce.
  ///
  /// In en, this message translates to:
  /// **'Skip once'**
  String get skipOnce;

  /// No description provided for @stopAfter.
  ///
  /// In en, this message translates to:
  /// **'Stop after this song'**
  String get stopAfter;

  /// No description provided for @regenerateQueue.
  ///
  /// In en, this message translates to:
  /// **'Regenerate upcoming queue'**
  String get regenerateQueue;

  /// No description provided for @clearUpcomingQueue.
  ///
  /// In en, this message translates to:
  /// **'Clear upcoming queue'**
  String get clearUpcomingQueue;

  /// No description provided for @clearUpcomingQueueBody.
  ///
  /// In en, this message translates to:
  /// **'All upcoming songs will be removed. The current song stays in the player.'**
  String get clearUpcomingQueueBody;

  /// No description provided for @clearUpcomingQueueQuestion.
  ///
  /// In en, this message translates to:
  /// **'Clear upcoming queue?'**
  String get clearUpcomingQueueQuestion;

  /// No description provided for @clearQueueFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clear the queue. Try again.'**
  String get clearQueueFailed;

  /// No description provided for @queueRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh the queue. Try again.'**
  String get queueRefreshFailed;

  /// No description provided for @replaceFolder.
  ///
  /// In en, this message translates to:
  /// **'Replace missing folder'**
  String get replaceFolder;

  /// No description provided for @replaceMatch.
  ///
  /// In en, this message translates to:
  /// **'Replace a matched song'**
  String get replaceMatch;

  /// No description provided for @retryMissing.
  ///
  /// In en, this message translates to:
  /// **'Retry unmatched songs'**
  String get retryMissing;

  /// No description provided for @copyMissing.
  ///
  /// In en, this message translates to:
  /// **'Copy unmatched songs'**
  String get copyMissing;

  /// No description provided for @mergePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Save into playlist'**
  String get mergePlaylist;

  /// No description provided for @undoImport.
  ///
  /// In en, this message translates to:
  /// **'Undo this import'**
  String get undoImport;

  /// No description provided for @undoImportQuestion.
  ///
  /// In en, this message translates to:
  /// **'Undo this import?'**
  String get undoImportQuestion;

  /// No description provided for @duplicatesCount.
  ///
  /// In en, this message translates to:
  /// **'Duplicates'**
  String get duplicatesCount;

  /// No description provided for @glassTint.
  ///
  /// In en, this message translates to:
  /// **'Bottom bar Liquid Glass tint'**
  String get glassTint;

  /// No description provided for @followTheme.
  ///
  /// In en, this message translates to:
  /// **'Follow theme'**
  String get followTheme;

  /// No description provided for @lyricsTarget.
  ///
  /// In en, this message translates to:
  /// **'Lyrics translation language'**
  String get lyricsTarget;

  /// No description provided for @systemLanguage.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get systemLanguage;

  /// No description provided for @languageCode.
  ///
  /// In en, this message translates to:
  /// **'Other language code'**
  String get languageCode;

  /// No description provided for @privacySearch.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacySearch;

  /// No description provided for @clearSearches.
  ///
  /// In en, this message translates to:
  /// **'Clear search history'**
  String get clearSearches;

  /// No description provided for @clearSearchesBody.
  ///
  /// In en, this message translates to:
  /// **'Remove all searches saved on this device?'**
  String get clearSearchesBody;

  /// No description provided for @musicCacheLimit.
  ///
  /// In en, this message translates to:
  /// **'Music cache limit'**
  String get musicCacheLimit;

  /// No description provided for @videoCacheLimit.
  ///
  /// In en, this message translates to:
  /// **'Video cache limit'**
  String get videoCacheLimit;

  /// No description provided for @imageCacheLimit.
  ///
  /// In en, this message translates to:
  /// **'Image cache limit'**
  String get imageCacheLimit;

  /// No description provided for @offlineReady.
  ///
  /// In en, this message translates to:
  /// **'Available offline'**
  String get offlineReady;

  /// No description provided for @downloadMissing.
  ///
  /// In en, this message translates to:
  /// **'Download remaining songs'**
  String get downloadMissing;

  /// No description provided for @spaceEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated size'**
  String get spaceEstimate;

  /// No description provided for @availableSpace.
  ///
  /// In en, this message translates to:
  /// **'Available disk space'**
  String get availableSpace;

  /// No description provided for @deleteAllDownloads.
  ///
  /// In en, this message translates to:
  /// **'Delete all downloaded songs'**
  String get deleteAllDownloads;

  /// No description provided for @importPlaylistFile.
  ///
  /// In en, this message translates to:
  /// **'Import M3U or CSV file'**
  String get importPlaylistFile;

  /// No description provided for @csvReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Use a CSV with title and artist columns.'**
  String get csvReadFailed;

  /// No description provided for @truePeakLimiter.
  ///
  /// In en, this message translates to:
  /// **'True-peak limiter'**
  String get truePeakLimiter;

  /// No description provided for @truePeakLimiterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Oversamples 4× so the limiter also catches peaks between samples, with a −0.5 dBTP ceiling. Uses more CPU, and every sample is resampled, so songs are no longer bit-exact.'**
  String get truePeakLimiterSubtitle;

  /// No description provided for @kwTruePeakLimiter.
  ///
  /// In en, this message translates to:
  /// **'oversampling, clipping, inter-sample peaks, limiter, dBTP, transparent'**
  String get kwTruePeakLimiter;

  /// No description provided for @loudnessTarget.
  ///
  /// In en, this message translates to:
  /// **'Volume level to aim for'**
  String get loudnessTarget;

  /// No description provided for @defaultLibraryFilter.
  ///
  /// In en, this message translates to:
  /// **'Default library filter'**
  String get defaultLibraryFilter;

  /// No description provided for @startupTab.
  ///
  /// In en, this message translates to:
  /// **'Startup tab'**
  String get startupTab;

  /// No description provided for @swipeDistance.
  ///
  /// In en, this message translates to:
  /// **'Track swipe distance'**
  String get swipeDistance;

  /// No description provided for @varispeed.
  ///
  /// In en, this message translates to:
  /// **'Change pitch with playback speed'**
  String get varispeed;

  /// No description provided for @streamQuality.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music streaming quality'**
  String get streamQuality;

  /// No description provided for @streamSaver.
  ///
  /// In en, this message translates to:
  /// **'Save data on YouTube Music'**
  String get streamSaver;

  /// No description provided for @keepHistoryFor.
  ///
  /// In en, this message translates to:
  /// **'Keep listening history for'**
  String get keepHistoryFor;

  /// No description provided for @noTimeLimit.
  ///
  /// In en, this message translates to:
  /// **'No time limit'**
  String get noTimeLimit;

  /// No description provided for @trimHistoryNotice.
  ///
  /// In en, this message translates to:
  /// **'Older plays outside this period will be removed.'**
  String get trimHistoryNotice;

  /// No description provided for @daysCount.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String daysCount(int days);

  /// No description provided for @storageCache.
  ///
  /// In en, this message translates to:
  /// **'Storage & cache'**
  String get storageCache;

  /// No description provided for @storageCacheHint.
  ///
  /// In en, this message translates to:
  /// **'Space for streamed music, videos and artwork'**
  String get storageCacheHint;

  /// No description provided for @deviceSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up Riflay for this computer'**
  String get deviceSetupTitle;

  /// No description provided for @deviceSetupIntro.
  ///
  /// In en, this message translates to:
  /// **'Riflay looked at this computer and picked the look that suits it: fewer effects for older computers and little memory, more for powerful ones. You can change it any time in Settings › Power & background.'**
  String get deviceSetupIntro;

  /// No description provided for @deviceSetupThreads.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 processor thread} other{{count} processor threads}}'**
  String deviceSetupThreads(int count);

  /// No description provided for @deviceSetupMemory.
  ///
  /// In en, this message translates to:
  /// **'{size} GB of memory'**
  String deviceSetupMemory(String size);

  /// No description provided for @deviceSetupLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop, runs on battery'**
  String get deviceSetupLaptop;

  /// No description provided for @deviceSetupDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop, no battery'**
  String get deviceSetupDesktop;

  /// No description provided for @deviceSetupCost.
  ///
  /// In en, this message translates to:
  /// **'About {percent}% of the processor while a song plays'**
  String deviceSetupCost(String percent);

  /// No description provided for @deviceSetupRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get deviceSetupRecommended;

  /// No description provided for @deviceSetupContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get deviceSetupContinue;

  /// No description provided for @deviceSetupKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep my settings'**
  String get deviceSetupKeep;

  /// No description provided for @deviceSetupAgain.
  ///
  /// In en, this message translates to:
  /// **'Check this computer'**
  String get deviceSetupAgain;

  /// No description provided for @deviceSetupAgainNote.
  ///
  /// In en, this message translates to:
  /// **'Looks at this computer again and suggests the look that suits it'**
  String get deviceSetupAgainNote;

  /// No description provided for @sourceYoutubeMusic.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music'**
  String get sourceYoutubeMusic;

  /// No description provided for @sourceSoundcloud.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud'**
  String get sourceSoundcloud;

  /// No description provided for @sourceMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get sourceMonochrome;

  /// No description provided for @spotiflacExtensions.
  ///
  /// In en, this message translates to:
  /// **'SpotiFLAC extensions'**
  String get spotiflacExtensions;

  /// No description provided for @spotiflacAbout.
  ///
  /// In en, this message translates to:
  /// **'Install provider plugins from .sflx files or an extension repository. Enable a provider to use it in Search.'**
  String get spotiflacAbout;

  /// No description provided for @spotiflacThirdPartyRisk.
  ///
  /// In en, this message translates to:
  /// **'SpotiFLAC and its extensions are third-party plugins, not made or checked by Riflay. They run code from their authors and fetch music from outside services. Use them at your own risk.'**
  String get spotiflacThirdPartyRisk;

  /// No description provided for @spotiflacDownloadOnly.
  ///
  /// In en, this message translates to:
  /// **'SpotiFLAC is a download-only source, not a streaming source. Download songs first to play them from your library.'**
  String get spotiflacDownloadOnly;

  /// No description provided for @monochromePreviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show it as a source on Search. Its songs play a 1-minute preview; download them to play them in full.'**
  String get monochromePreviewSubtitle;

  /// No description provided for @monochromePreviewEnded.
  ///
  /// In en, this message translates to:
  /// **'Preview ended. Download the song to play it in full.'**
  String get monochromePreviewEnded;

  /// No description provided for @retryingDownload.
  ///
  /// In en, this message translates to:
  /// **'Connection interrupted. Retrying…'**
  String get retryingDownload;

  /// No description provided for @qualityNotKnown.
  ///
  /// In en, this message translates to:
  /// **'Quality unavailable'**
  String get qualityNotKnown;

  /// No description provided for @spotiflacMetadataCapability.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get spotiflacMetadataCapability;

  /// No description provided for @spotiflacMetadataOnly.
  ///
  /// In en, this message translates to:
  /// **'Provides song information, not audio downloads. Choose another enabled download provider to save songs.'**
  String get spotiflacMetadataOnly;

  /// No description provided for @spotiflacAudioProvider.
  ///
  /// In en, this message translates to:
  /// **'Provides audio downloads. Its quality settings apply to the downloaded file.'**
  String get spotiflacAudioProvider;

  /// No description provided for @spotiflacLyricsOnly.
  ///
  /// In en, this message translates to:
  /// **'Provides lyrics for songs; it does not provide audio downloads.'**
  String get spotiflacLyricsOnly;

  /// No description provided for @spotiflacNeedsDownloader.
  ///
  /// In en, this message translates to:
  /// **'Enable a download provider in SpotiFLAC settings to save songs from this catalogue.'**
  String get spotiflacNeedsDownloader;

  /// No description provided for @importSflx.
  ///
  /// In en, this message translates to:
  /// **'Import .sflx'**
  String get importSflx;

  /// No description provided for @spotiflacRepository.
  ///
  /// In en, this message translates to:
  /// **'Extension repository URL'**
  String get spotiflacRepository;

  /// No description provided for @spotiflacLoadRepository.
  ///
  /// In en, this message translates to:
  /// **'Browse repository'**
  String get spotiflacLoadRepository;

  /// No description provided for @spotiflacSettings.
  ///
  /// In en, this message translates to:
  /// **'Provider settings'**
  String get spotiflacSettings;

  /// No description provided for @spotiflacNoSettings.
  ///
  /// In en, this message translates to:
  /// **'This provider has no settings.'**
  String get spotiflacNoSettings;

  /// No description provided for @spotiflacInvalidSetting.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid value.'**
  String get spotiflacInvalidSetting;

  /// No description provided for @spotiflacFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t complete the extension request. Check the provider settings and try again.'**
  String get spotiflacFailed;

  /// No description provided for @spotiflacEmpty.
  ///
  /// In en, this message translates to:
  /// **'No provider plugins installed yet.'**
  String get spotiflacEmpty;

  /// No description provided for @spotiflacQuality.
  ///
  /// In en, this message translates to:
  /// **'Provider download quality'**
  String get spotiflacQuality;

  /// No description provided for @spotiflacLocalNetwork.
  ///
  /// In en, this message translates to:
  /// **'Allow plugins to connect to local servers'**
  String get spotiflacLocalNetwork;

  /// No description provided for @spotiflacOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original quality'**
  String get spotiflacOriginal;

  /// No description provided for @spotiflacCantCast.
  ///
  /// In en, this message translates to:
  /// **'Download this song before casting.'**
  String get spotiflacCantCast;

  /// No description provided for @noSourceResults.
  ///
  /// In en, this message translates to:
  /// **'No {source} results.'**
  String noSourceResults(String source);

  /// No description provided for @enableSourceForSearch.
  ///
  /// In en, this message translates to:
  /// **'Enable {source} in Music sources to search here.'**
  String enableSourceForSearch(String source);

  /// No description provided for @sourceSearchToggleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show as a source filter on Search; search this service when selected'**
  String get sourceSearchToggleSubtitle;

  /// No description provided for @noMonochromeResults.
  ///
  /// In en, this message translates to:
  /// **'No Monochrome results.'**
  String get noMonochromeResults;

  /// No description provided for @streamsFromSoundcloud.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud: needs internet'**
  String get streamsFromSoundcloud;

  /// No description provided for @soundcloudSearchSource.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud search'**
  String get soundcloudSearchSource;

  /// No description provided for @onSoundcloud.
  ///
  /// In en, this message translates to:
  /// **'On SoundCloud'**
  String get onSoundcloud;

  /// No description provided for @soundcloudSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud search failed. Check your connection.'**
  String get soundcloudSearchFailed;

  /// No description provided for @noSoundcloudResults.
  ///
  /// In en, this message translates to:
  /// **'No SoundCloud results.'**
  String get noSoundcloudResults;

  /// No description provided for @soundcloudCantCast.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud songs play on this device only.'**
  String get soundcloudCantCast;

  /// No description provided for @spotifyCantCast.
  ///
  /// In en, this message translates to:
  /// **'Spotify songs play on this device only.'**
  String get spotifyCantCast;

  /// No description provided for @spotifyTapToPlay.
  ///
  /// In en, this message translates to:
  /// **'Tap a playlist or album to play it here with Spotify Premium. Tick the ones to copy.'**
  String get spotifyTapToPlay;

  /// No description provided for @spotifyCantPlay.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play this song. Spotify plays songs only with Premium, and it wasn\'t found on YouTube Music.'**
  String get spotifyCantPlay;

  /// No description provided for @pasteYtOrScLink.
  ///
  /// In en, this message translates to:
  /// **'Paste a YouTube or SoundCloud link.'**
  String get pasteYtOrScLink;

  /// No description provided for @soundcloudUnplayable.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud doesn\'t let this track play here.'**
  String get soundcloudUnplayable;

  /// No description provided for @soundcloudImportNote.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud tracks stream: play them now or save them to your library.'**
  String get soundcloudImportNote;

  /// No description provided for @soundcloudLine.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud • {author} • {count, plural, =1{1 track} other{{count} tracks}}'**
  String soundcloudLine(int count, String author);

  /// No description provided for @saveCountToLibrary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Save to library} other{Save {count} to library}}'**
  String saveCountToLibrary(int count);

  /// No description provided for @soundcloudArtists.
  ///
  /// In en, this message translates to:
  /// **'Artists on SoundCloud'**
  String get soundcloudArtists;

  /// No description provided for @soundcloudPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists on SoundCloud'**
  String get soundcloudPlaylists;

  /// No description provided for @linkNotSupported.
  ///
  /// In en, this message translates to:
  /// **'There\'s no YouTube or SoundCloud link in what was shared.'**
  String get linkNotSupported;

  /// No description provided for @searchOnSource.
  ///
  /// In en, this message translates to:
  /// **'Search on {source}'**
  String searchOnSource(String source);

  /// No description provided for @searchSettings.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get searchSettings;

  /// No description provided for @searchSettingsNone.
  ///
  /// In en, this message translates to:
  /// **'No settings match {query}'**
  String searchSettingsNone(String query);

  /// No description provided for @settingsPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get settingsPreview;

  /// No description provided for @settingsPreviewHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a setting that changes the look to see it here'**
  String get settingsPreviewHint;

  /// No description provided for @closePreview.
  ///
  /// In en, this message translates to:
  /// **'Close preview'**
  String get closePreview;

  /// No description provided for @homeSectionsOption.
  ///
  /// In en, this message translates to:
  /// **'Home sections'**
  String get homeSectionsOption;

  /// No description provided for @previewLyrics.
  ///
  /// In en, this message translates to:
  /// **'The line before this one\nThe line sung right now\nThe next line comes after\nAnd one more after that'**
  String get previewLyrics;

  /// No description provided for @kwAutoplay.
  ///
  /// In en, this message translates to:
  /// **'radio, continue, keep playing, similar songs, endless'**
  String get kwAutoplay;

  /// No description provided for @kwGapless.
  ///
  /// In en, this message translates to:
  /// **'seamless, no gap, live album, continuous'**
  String get kwGapless;

  /// No description provided for @kwSkipInstrumentals.
  ///
  /// In en, this message translates to:
  /// **'instrumental, instrument, no vocals, skip'**
  String get kwSkipInstrumentals;

  /// No description provided for @kwSkipSilence.
  ///
  /// In en, this message translates to:
  /// **'silence, quiet parts, trim'**
  String get kwSkipSilence;

  /// No description provided for @kwEqualizer.
  ///
  /// In en, this message translates to:
  /// **'eq, bass, treble, tone, preset, autoeq, iem, headphone profile'**
  String get kwEqualizer;

  /// No description provided for @kwVolumeLeveling.
  ///
  /// In en, this message translates to:
  /// **'replaygain, normalize, loudness, same volume'**
  String get kwVolumeLeveling;

  /// No description provided for @kwCrossfade.
  ///
  /// In en, this message translates to:
  /// **'fade, blend, transition, mix songs'**
  String get kwCrossfade;

  /// No description provided for @kwFadeLength.
  ///
  /// In en, this message translates to:
  /// **'fade time, seconds, duration'**
  String get kwFadeLength;

  /// No description provided for @kwVirtualSpeakers.
  ///
  /// In en, this message translates to:
  /// **'spatial, surround, 3d, hrtf, headphones, dolby atmos'**
  String get kwVirtualSpeakers;

  /// No description provided for @kwCrossfeed.
  ///
  /// In en, this message translates to:
  /// **'headphones, stereo width, bs2b'**
  String get kwCrossfeed;

  /// No description provided for @kwMono.
  ///
  /// In en, this message translates to:
  /// **'one channel, single ear, accessibility'**
  String get kwMono;

  /// No description provided for @kwAudioPlugins.
  ///
  /// In en, this message translates to:
  /// **'vst, lv2, carla, effects'**
  String get kwAudioPlugins;

  /// No description provided for @kwRoomCorrection.
  ///
  /// In en, this message translates to:
  /// **'convolution, impulse response, ir, speakers'**
  String get kwRoomCorrection;

  /// No description provided for @kwSignalPath.
  ///
  /// In en, this message translates to:
  /// **'quality, bit depth, what plays, chain'**
  String get kwSignalPath;

  /// No description provided for @kwOutputDevice.
  ///
  /// In en, this message translates to:
  /// **'speaker, headphones, dac, sound card, bluetooth'**
  String get kwOutputDevice;

  /// No description provided for @kwBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'hi-res, lossless, untouched, audiophile'**
  String get kwBitPerfect;

  /// No description provided for @kwDirectUsb.
  ///
  /// In en, this message translates to:
  /// **'usb dac, android, bit-perfect'**
  String get kwDirectUsb;

  /// No description provided for @kwNativeDsd.
  ///
  /// In en, this message translates to:
  /// **'dsd, dop, sacd'**
  String get kwNativeDsd;

  /// No description provided for @kwExclusiveMode.
  ///
  /// In en, this message translates to:
  /// **'wasapi, exclusive, hog mode'**
  String get kwExclusiveMode;

  /// No description provided for @kwSampleRate.
  ///
  /// In en, this message translates to:
  /// **'hz, 44.1, 48, 96, resample'**
  String get kwSampleRate;

  /// No description provided for @kwBuffer.
  ///
  /// In en, this message translates to:
  /// **'latency, stutter, crackle, dropouts'**
  String get kwBuffer;

  /// No description provided for @kwLanguage.
  ///
  /// In en, this message translates to:
  /// **'english, indonesian, japanese, translation'**
  String get kwLanguage;

  /// No description provided for @kwTheme.
  ///
  /// In en, this message translates to:
  /// **'colors, dark mode, light mode, catppuccin, nord, dracula'**
  String get kwTheme;

  /// No description provided for @kwColours.
  ///
  /// In en, this message translates to:
  /// **'color, colour, custom, palette'**
  String get kwColours;

  /// No description provided for @kwMode.
  ///
  /// In en, this message translates to:
  /// **'dark, light, system, night'**
  String get kwMode;

  /// No description provided for @kwCoverColours.
  ///
  /// In en, this message translates to:
  /// **'dynamic, artwork colours, tint'**
  String get kwCoverColours;

  /// No description provided for @kwHighContrast.
  ///
  /// In en, this message translates to:
  /// **'contrast, readability, accessibility'**
  String get kwHighContrast;

  /// No description provided for @kwTextSize.
  ///
  /// In en, this message translates to:
  /// **'font size, bigger text, zoom, scale'**
  String get kwTextSize;

  /// No description provided for @kwFont.
  ///
  /// In en, this message translates to:
  /// **'typeface, font family'**
  String get kwFont;

  /// No description provided for @kwPlayerBackground.
  ///
  /// In en, this message translates to:
  /// **'now playing, blurred cover, black, colour'**
  String get kwPlayerBackground;

  /// No description provided for @kwFrostedGlass.
  ///
  /// In en, this message translates to:
  /// **'blur, transparent, acrylic, mica'**
  String get kwFrostedGlass;

  /// No description provided for @kwOpacity.
  ///
  /// In en, this message translates to:
  /// **'transparency, see through'**
  String get kwOpacity;

  /// No description provided for @kwPresets.
  ///
  /// In en, this message translates to:
  /// **'whole look, style, liquid, kawaii'**
  String get kwPresets;

  /// No description provided for @kwCover.
  ///
  /// In en, this message translates to:
  /// **'artwork, album art, flower, square'**
  String get kwCover;

  /// No description provided for @kwPlayerHeader.
  ///
  /// In en, this message translates to:
  /// **'top bar, playing from, header'**
  String get kwPlayerHeader;

  /// No description provided for @kwTitleButtons.
  ///
  /// In en, this message translates to:
  /// **'like, share, heart, more'**
  String get kwTitleButtons;

  /// No description provided for @kwQualityBadge.
  ///
  /// In en, this message translates to:
  /// **'hi-res, flac, lossless, badge, bitrate'**
  String get kwQualityBadge;

  /// No description provided for @kwMusicVideo.
  ///
  /// In en, this message translates to:
  /// **'video, mv, clip'**
  String get kwMusicVideo;

  /// No description provided for @kwVideoDecoding.
  ///
  /// In en, this message translates to:
  /// **'hardware, gpu, cpu, decoder'**
  String get kwVideoDecoding;

  /// No description provided for @kwVideoQuality.
  ///
  /// In en, this message translates to:
  /// **'resolution, quality, 1080p, 720p, 480p, hd, video'**
  String get kwVideoQuality;

  /// No description provided for @kwLiquidGlass.
  ///
  /// In en, this message translates to:
  /// **'glass, ios, frosted controls'**
  String get kwLiquidGlass;

  /// No description provided for @kwSeekBar.
  ///
  /// In en, this message translates to:
  /// **'progress, timeline, wavy, scrubber'**
  String get kwSeekBar;

  /// No description provided for @kwTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'remaining, countdown, duration'**
  String get kwTimeLeft;

  /// No description provided for @kwTransport.
  ///
  /// In en, this message translates to:
  /// **'play, pause, next, previous, buttons'**
  String get kwTransport;

  /// No description provided for @kwVolumeSlider.
  ///
  /// In en, this message translates to:
  /// **'volume, loudness slider'**
  String get kwVolumeSlider;

  /// No description provided for @kwBottomButtons.
  ///
  /// In en, this message translates to:
  /// **'queue, lyrics, chips, row'**
  String get kwBottomButtons;

  /// No description provided for @kwLyrics.
  ///
  /// In en, this message translates to:
  /// **'words, lyric, karaoke'**
  String get kwLyrics;

  /// No description provided for @kwKaraoke.
  ///
  /// In en, this message translates to:
  /// **'word by word, sing along, timing'**
  String get kwKaraoke;

  /// No description provided for @kwLyricsSize.
  ///
  /// In en, this message translates to:
  /// **'lyrics font, bigger lyrics'**
  String get kwLyricsSize;

  /// No description provided for @kwLyricsAlign.
  ///
  /// In en, this message translates to:
  /// **'left, centre, center, align'**
  String get kwLyricsAlign;

  /// No description provided for @kwVisualizer.
  ///
  /// In en, this message translates to:
  /// **'spectrum, bars, wave, rings, audio reactive'**
  String get kwVisualizer;

  /// No description provided for @kwAlbumHeader.
  ///
  /// In en, this message translates to:
  /// **'album page, playlist page, header'**
  String get kwAlbumHeader;

  /// No description provided for @kwPlayingRow.
  ///
  /// In en, this message translates to:
  /// **'current song, highlight, equalizer icon'**
  String get kwPlayingRow;

  /// No description provided for @kwHomeSections.
  ///
  /// In en, this message translates to:
  /// **'home, shelves, reorder, hide'**
  String get kwHomeSections;

  /// No description provided for @kwMiniPlayer.
  ///
  /// In en, this message translates to:
  /// **'mini, small player, bottom player'**
  String get kwMiniPlayer;

  /// No description provided for @kwTabBar.
  ///
  /// In en, this message translates to:
  /// **'navigation, bottom bar, tabs, dock, glass'**
  String get kwTabBar;

  /// No description provided for @kwDesktopBar.
  ///
  /// In en, this message translates to:
  /// **'player bar, bottom bar, computer'**
  String get kwDesktopBar;

  /// No description provided for @kwCorners.
  ///
  /// In en, this message translates to:
  /// **'rounded, radius, roundness, square edges'**
  String get kwCorners;

  /// No description provided for @kwDensity.
  ///
  /// In en, this message translates to:
  /// **'spacing, compact, comfortable, padding'**
  String get kwDensity;

  /// No description provided for @kwCoverSize.
  ///
  /// In en, this message translates to:
  /// **'grid, cards, tiles, thumbnails'**
  String get kwCoverSize;

  /// No description provided for @kwMotion.
  ///
  /// In en, this message translates to:
  /// **'animation, transitions, reduce motion, speed'**
  String get kwMotion;

  /// No description provided for @kwWindowButtons.
  ///
  /// In en, this message translates to:
  /// **'title bar, close, minimize, maximize'**
  String get kwWindowButtons;

  /// No description provided for @kwConnect.
  ///
  /// In en, this message translates to:
  /// **'remote, control, spotify connect, pair, phone, another device, computer'**
  String get kwConnect;

  /// No description provided for @kwConnectShare.
  ///
  /// In en, this message translates to:
  /// **'share, shared, albums, playlists, stream, my own files'**
  String get kwConnectShare;

  /// No description provided for @kwPerformance.
  ///
  /// In en, this message translates to:
  /// **'battery, cpu, lightweight, balanced, heavy, speed'**
  String get kwPerformance;

  /// No description provided for @kwScreen.
  ///
  /// In en, this message translates to:
  /// **'display, awake, screen timeout'**
  String get kwScreen;

  /// No description provided for @kwSleep.
  ///
  /// In en, this message translates to:
  /// **'standby, suspend, awake'**
  String get kwSleep;

  /// No description provided for @kwTray.
  ///
  /// In en, this message translates to:
  /// **'system tray, background, close button'**
  String get kwTray;

  /// No description provided for @kwBattery.
  ///
  /// In en, this message translates to:
  /// **'background, screen off, battery optimization'**
  String get kwBattery;

  /// No description provided for @kwMusicFolders.
  ///
  /// In en, this message translates to:
  /// **'scan, watch, folders, library, rescan'**
  String get kwMusicFolders;

  /// No description provided for @kwDuplicates.
  ///
  /// In en, this message translates to:
  /// **'duplicates, same song twice, cleanup'**
  String get kwDuplicates;

  /// No description provided for @kwDownloadFormat.
  ///
  /// In en, this message translates to:
  /// **'mp3, flac, opus, m4a, video, audio'**
  String get kwDownloadFormat;

  /// No description provided for @kwDownloadQuality.
  ///
  /// In en, this message translates to:
  /// **'bitrate, kbps, bit depth, quality'**
  String get kwDownloadQuality;

  /// No description provided for @kwMobileData.
  ///
  /// In en, this message translates to:
  /// **'cellular, data, wifi only'**
  String get kwMobileData;

  /// No description provided for @kwDownloadsFolder.
  ///
  /// In en, this message translates to:
  /// **'save location, where, path'**
  String get kwDownloadsFolder;

  /// No description provided for @kwYtDlp.
  ///
  /// In en, this message translates to:
  /// **'ffmpeg, tools, executables, downloader'**
  String get kwYtDlp;

  /// No description provided for @kwHistory.
  ///
  /// In en, this message translates to:
  /// **'listening history, privacy, recently played'**
  String get kwHistory;

  /// No description provided for @kwWrap.
  ///
  /// In en, this message translates to:
  /// **'stats, wrapped, year in review, top songs'**
  String get kwWrap;

  /// No description provided for @kwBackup.
  ///
  /// In en, this message translates to:
  /// **'export, import, restore, transfer, save'**
  String get kwBackup;

  /// No description provided for @kwYoutubeAccount.
  ///
  /// In en, this message translates to:
  /// **'google, sign in, login, account'**
  String get kwYoutubeAccount;

  /// No description provided for @kwScrobbling.
  ///
  /// In en, this message translates to:
  /// **'scrobble, last.fm, listenbrainz, profile'**
  String get kwScrobbling;

  /// No description provided for @kwLyricsServices.
  ///
  /// In en, this message translates to:
  /// **'musixmatch, better lyrics, api key'**
  String get kwLyricsServices;

  /// No description provided for @kwDiscord.
  ///
  /// In en, this message translates to:
  /// **'rich presence, status, activity'**
  String get kwDiscord;

  /// No description provided for @kwUpdates.
  ///
  /// In en, this message translates to:
  /// **'new version, upgrade, update'**
  String get kwUpdates;

  /// No description provided for @kwVersion.
  ///
  /// In en, this message translates to:
  /// **'about, licence, license, open source'**
  String get kwVersion;

  /// No description provided for @discordAppButton.
  ///
  /// In en, this message translates to:
  /// **'\"Download Riflay\" button'**
  String get discordAppButton;

  /// No description provided for @topicText.
  ///
  /// In en, this message translates to:
  /// **'Language & text'**
  String get topicText;

  /// No description provided for @topicTextSummary.
  ///
  /// In en, this message translates to:
  /// **'Language, text size, font'**
  String get topicTextSummary;

  /// No description provided for @topicNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now Playing'**
  String get topicNowPlaying;

  /// No description provided for @topicNowPlayingSummary.
  ///
  /// In en, this message translates to:
  /// **'Cover, controls, progress bar, Liquid Glass'**
  String get topicNowPlayingSummary;

  /// No description provided for @topicLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get topicLyrics;

  /// No description provided for @topicLyricsSummary.
  ///
  /// In en, this message translates to:
  /// **'How lyrics look, and where they come from'**
  String get topicLyricsSummary;

  /// No description provided for @losslessCheck.
  ///
  /// In en, this message translates to:
  /// **'Check lossless files'**
  String get losslessCheck;

  /// No description provided for @losslessCheckSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find FLACs made from an MP3, fake hi-res and 24-bit files padded from 16-bit'**
  String get losslessCheckSubtitle;

  /// No description provided for @losslessCheckAbout.
  ///
  /// In en, this message translates to:
  /// **'Reads each FLAC, WAV, AIFF, WavPack and APE once: its spectrum and the bits it really uses'**
  String get losslessCheckAbout;

  /// No description provided for @losslessCheckFiles.
  ///
  /// In en, this message translates to:
  /// **'{checked} of {total} lossless files checked'**
  String losslessCheckFiles(int checked, int total);

  /// No description provided for @losslessCheckHow.
  ///
  /// In en, this message translates to:
  /// **'Press Check and Riflay reads every lossless file of your library on this device (FLAC, WAV, AIFF, WavPack, APE), one after another. The ones that are probably not real lossless are listed below with the reason; tap one to hear it. Streams are not checked.'**
  String get losslessCheckHow;

  /// No description provided for @losslessCheckNoFiles.
  ///
  /// In en, this message translates to:
  /// **'Your library has no lossless files on this device yet. Add a folder with FLAC or WAV files first.'**
  String get losslessCheckNoFiles;

  /// No description provided for @losslessCheckNeedsFfmpeg.
  ///
  /// In en, this message translates to:
  /// **'On Windows the check reads the files with ffmpeg: it is downloaded once when you start.'**
  String get losslessCheckNeedsFfmpeg;

  /// No description provided for @losslessCheckRun.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get losslessCheckRun;

  /// No description provided for @losslessCheckAllGood.
  ///
  /// In en, this message translates to:
  /// **'Every checked file looks genuine'**
  String get losslessCheckAllGood;

  /// No description provided for @losslessCheckFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file is probably not what it claims} other{{count} files are probably not what they claim}}'**
  String losslessCheckFound(int count);

  /// No description provided for @losslessCheckLossyCut.
  ///
  /// In en, this message translates to:
  /// **'cut at {khz} kHz: made from an MP3 or AAC'**
  String losslessCheckLossyCut(String khz);

  /// No description provided for @losslessCheckUpsampled.
  ///
  /// In en, this message translates to:
  /// **'nothing above 22 kHz: upsampled from 44.1 / 48 kHz'**
  String get losslessCheckUpsampled;

  /// No description provided for @losslessCheckPadded.
  ///
  /// In en, this message translates to:
  /// **'{bits}-bit holding only 16 bits'**
  String losslessCheckPadded(int bits);

  /// No description provided for @downloadNeedsSignIn.
  ///
  /// In en, this message translates to:
  /// **'This song needs a signed-in viewer (age-restricted). Sign in to YouTube Music in Settings › Accounts & services and try again.'**
  String get downloadNeedsSignIn;

  /// No description provided for @kwLosslessCheck.
  ///
  /// In en, this message translates to:
  /// **'fake flac, upscaled, transcoded, spectrum, genuine lossless, bit depth'**
  String get kwLosslessCheck;

  /// No description provided for @dsSong.
  ///
  /// In en, this message translates to:
  /// **'Song'**
  String get dsSong;

  /// No description provided for @dsSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get dsSource;

  /// No description provided for @dsSignal.
  ///
  /// In en, this message translates to:
  /// **'Signal'**
  String get dsSignal;

  /// No description provided for @dsAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Analysis'**
  String get dsAnalysis;

  /// No description provided for @dsSound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get dsSound;

  /// No description provided for @dsOutput.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get dsOutput;

  /// No description provided for @dsNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get dsNetwork;

  /// No description provided for @dsReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get dsReading;

  /// No description provided for @dsTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get dsTitle;

  /// No description provided for @dsArtist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get dsArtist;

  /// No description provided for @dsAlbum.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get dsAlbum;

  /// No description provided for @dsPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get dsPosition;

  /// No description provided for @dsPlaysFrom.
  ///
  /// In en, this message translates to:
  /// **'Plays from'**
  String get dsPlaysFrom;

  /// No description provided for @dsPlaysStream.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music stream'**
  String get dsPlaysStream;

  /// No description provided for @dsPlaysSpotifyFallback.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music stream (Spotify plays songs only with Premium)'**
  String get dsPlaysSpotifyFallback;

  /// No description provided for @dsPlaysDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded copy'**
  String get dsPlaysDownloaded;

  /// No description provided for @dsPlaysFile.
  ///
  /// In en, this message translates to:
  /// **'File on this device'**
  String get dsPlaysFile;

  /// No description provided for @dsPlaysMerged.
  ///
  /// In en, this message translates to:
  /// **'{source} (Smart merge)'**
  String dsPlaysMerged(String source);

  /// No description provided for @dsVideoIdItag.
  ///
  /// In en, this message translates to:
  /// **'Video ID / itag'**
  String get dsVideoIdItag;

  /// No description provided for @dsVideoId.
  ///
  /// In en, this message translates to:
  /// **'Video ID'**
  String get dsVideoId;

  /// No description provided for @dsFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get dsFile;

  /// No description provided for @dsQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get dsQuality;

  /// No description provided for @dsFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get dsFormat;

  /// No description provided for @dsSampleRate.
  ///
  /// In en, this message translates to:
  /// **'Sample rate'**
  String get dsSampleRate;

  /// No description provided for @dsBitDepth.
  ///
  /// In en, this message translates to:
  /// **'Bit depth'**
  String get dsBitDepth;

  /// No description provided for @dsBits.
  ///
  /// In en, this message translates to:
  /// **'{bits}-bit'**
  String dsBits(int bits);

  /// No description provided for @dsBitrate.
  ///
  /// In en, this message translates to:
  /// **'Bitrate'**
  String get dsBitrate;

  /// No description provided for @dsKbpsAvg.
  ///
  /// In en, this message translates to:
  /// **'{avg} kbps (avg)'**
  String dsKbpsAvg(int avg);

  /// No description provided for @dsKbpsNowAvg.
  ///
  /// In en, this message translates to:
  /// **'{now} kbps (avg {avg})'**
  String dsKbpsNowAvg(int now, int avg);

  /// No description provided for @dsChannels.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get dsChannels;

  /// No description provided for @dsMono.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get dsMono;

  /// No description provided for @dsStereo.
  ///
  /// In en, this message translates to:
  /// **'Stereo'**
  String get dsStereo;

  /// No description provided for @dsChannelCount.
  ///
  /// In en, this message translates to:
  /// **'{count} channels'**
  String dsChannelCount(int count);

  /// No description provided for @dsContainer.
  ///
  /// In en, this message translates to:
  /// **'Container'**
  String get dsContainer;

  /// No description provided for @dsFileSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get dsFileSize;

  /// No description provided for @dsFrequencyRange.
  ///
  /// In en, this message translates to:
  /// **'Frequency range'**
  String get dsFrequencyRange;

  /// No description provided for @dsUpToNyquist.
  ///
  /// In en, this message translates to:
  /// **'Up to {khz} (Nyquist)'**
  String dsUpToNyquist(String khz);

  /// No description provided for @dsTheoreticalRange.
  ///
  /// In en, this message translates to:
  /// **'Theoretical dynamic range'**
  String get dsTheoreticalRange;

  /// No description provided for @dsMeasuring.
  ///
  /// In en, this message translates to:
  /// **'Measuring'**
  String get dsMeasuring;

  /// No description provided for @dsReadingFile.
  ///
  /// In en, this message translates to:
  /// **'Reading the whole file…'**
  String get dsReadingFile;

  /// No description provided for @dsSpectrum.
  ///
  /// In en, this message translates to:
  /// **'Spectrum'**
  String get dsSpectrum;

  /// No description provided for @dsCutLossless.
  ///
  /// In en, this message translates to:
  /// **'Cut at {khz}: probably made from an MP3 or AAC'**
  String dsCutLossless(String khz);

  /// No description provided for @dsCutLossy.
  ///
  /// In en, this message translates to:
  /// **'Cut at {khz}, as lossy files are'**
  String dsCutLossy(String khz);

  /// No description provided for @dsUpsampled.
  ///
  /// In en, this message translates to:
  /// **'Nothing above about 22 kHz: upsampled from 44.1 / 48 kHz'**
  String get dsUpsampled;

  /// No description provided for @dsFullBand.
  ///
  /// In en, this message translates to:
  /// **'Full band, up to {khz}'**
  String dsFullBand(String khz);

  /// No description provided for @dsBitsUsed.
  ///
  /// In en, this message translates to:
  /// **'Bits used'**
  String get dsBitsUsed;

  /// No description provided for @dsBitsPadded.
  ///
  /// In en, this message translates to:
  /// **'{used} of {stored}: padded from a 16-bit file'**
  String dsBitsPadded(int used, int stored);

  /// No description provided for @dsBitsAll.
  ///
  /// In en, this message translates to:
  /// **'All {stored}'**
  String dsBitsAll(int stored);

  /// No description provided for @dsBitsOf.
  ///
  /// In en, this message translates to:
  /// **'{used} of {stored}'**
  String dsBitsOf(int used, int stored);

  /// No description provided for @dsDynamicRange.
  ///
  /// In en, this message translates to:
  /// **'Dynamic range'**
  String get dsDynamicRange;

  /// No description provided for @dsDrDynamic.
  ///
  /// In en, this message translates to:
  /// **'dynamic'**
  String get dsDrDynamic;

  /// No description provided for @dsDrModerate.
  ///
  /// In en, this message translates to:
  /// **'moderately compressed'**
  String get dsDrModerate;

  /// No description provided for @dsDrHeavy.
  ///
  /// In en, this message translates to:
  /// **'heavily compressed'**
  String get dsDrHeavy;

  /// No description provided for @dsLoudness.
  ///
  /// In en, this message translates to:
  /// **'Loudness'**
  String get dsLoudness;

  /// No description provided for @dsPeak.
  ///
  /// In en, this message translates to:
  /// **'peak {db} dBFS'**
  String dsPeak(String db);

  /// No description provided for @dsTruePeak.
  ///
  /// In en, this message translates to:
  /// **'true peak {db} dBTP'**
  String dsTruePeak(String db);

  /// No description provided for @dsMeasuredGain.
  ///
  /// In en, this message translates to:
  /// **'Measured gain'**
  String get dsMeasuredGain;

  /// No description provided for @dsMeasuredGainValue.
  ///
  /// In en, this message translates to:
  /// **'{gain} dB (leveling uses it without ReplayGain tags)'**
  String dsMeasuredGainValue(String gain);

  /// No description provided for @dsDecoded.
  ///
  /// In en, this message translates to:
  /// **'Decoded'**
  String get dsDecoded;

  /// No description provided for @dsEffects.
  ///
  /// In en, this message translates to:
  /// **'Effects'**
  String get dsEffects;

  /// No description provided for @dsNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get dsNone;

  /// No description provided for @dsVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get dsVolume;

  /// No description provided for @dsMuted.
  ///
  /// In en, this message translates to:
  /// **'muted'**
  String get dsMuted;

  /// No description provided for @dsLeveling.
  ///
  /// In en, this message translates to:
  /// **'Leveling'**
  String get dsLeveling;

  /// No description provided for @dsOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get dsOff;

  /// No description provided for @dsOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get dsOn;

  /// No description provided for @dsNoReplayGain.
  ///
  /// In en, this message translates to:
  /// **'no ReplayGain tag'**
  String get dsNoReplayGain;

  /// No description provided for @dsLoudnessTarget.
  ///
  /// In en, this message translates to:
  /// **'{lufs} LUFS (target {target} LUFS)'**
  String dsLoudnessTarget(String lufs, String target);

  /// No description provided for @dsTempoPitch.
  ///
  /// In en, this message translates to:
  /// **'Tempo / pitch'**
  String get dsTempoPitch;

  /// No description provided for @dsTempoPitchValue.
  ///
  /// In en, this message translates to:
  /// **'{tempo}× / {pitch} semitones'**
  String dsTempoPitchValue(String tempo, String pitch);

  /// No description provided for @dsCrossfade.
  ///
  /// In en, this message translates to:
  /// **'Crossfade'**
  String get dsCrossfade;

  /// No description provided for @dsClipProtection.
  ///
  /// In en, this message translates to:
  /// **'Clip protection'**
  String get dsClipProtection;

  /// No description provided for @dsResampled.
  ///
  /// In en, this message translates to:
  /// **'Resampled'**
  String get dsResampled;

  /// No description provided for @dsDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get dsDevice;

  /// No description provided for @dsBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get dsBluetooth;

  /// No description provided for @dsBtAllow.
  ///
  /// In en, this message translates to:
  /// **'codec: allow Nearby devices'**
  String get dsBtAllow;

  /// No description provided for @dsBtUnknown.
  ///
  /// In en, this message translates to:
  /// **'codec unknown'**
  String get dsBtUnknown;

  /// No description provided for @dsDacReceives.
  ///
  /// In en, this message translates to:
  /// **'DAC receives'**
  String get dsDacReceives;

  /// No description provided for @dsDirectUsb.
  ///
  /// In en, this message translates to:
  /// **'Direct USB'**
  String get dsDirectUsb;

  /// No description provided for @dsBitPerfect.
  ///
  /// In en, this message translates to:
  /// **'Bit-perfect'**
  String get dsBitPerfect;

  /// No description provided for @dsYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get dsYes;

  /// No description provided for @dsNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get dsNo;

  /// No description provided for @dsConnectionSpeed.
  ///
  /// In en, this message translates to:
  /// **'Connection speed'**
  String get dsConnectionSpeed;

  /// No description provided for @dsReadingNow.
  ///
  /// In en, this message translates to:
  /// **'Reading now'**
  String get dsReadingNow;

  /// No description provided for @dsReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get dsReceived;

  /// No description provided for @dsReceivedOf.
  ///
  /// In en, this message translates to:
  /// **'{received} of {total}'**
  String dsReceivedOf(String received, String total);

  /// No description provided for @dsBufferHealth.
  ///
  /// In en, this message translates to:
  /// **'Buffer health'**
  String get dsBufferHealth;

  /// No description provided for @dsStreamUrlFrom.
  ///
  /// In en, this message translates to:
  /// **'Stream URL from'**
  String get dsStreamUrlFrom;

  /// No description provided for @dsSpectrogram.
  ///
  /// In en, this message translates to:
  /// **'Spectrogram'**
  String get dsSpectrogram;

  /// No description provided for @surroundUpmix.
  ///
  /// In en, this message translates to:
  /// **'Surround upmix'**
  String get surroundUpmix;

  /// No description provided for @surroundUpmixSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stereo songs fill a 7.1 room around you: the voice stays in front, the space moves to the sides and back. 5.1 / 7.1 songs, Dolby Atmos too, always get each channel in its place.'**
  String get surroundUpmixSubtitle;

  /// No description provided for @bassManagement.
  ///
  /// In en, this message translates to:
  /// **'Bass management'**
  String get bassManagement;

  /// No description provided for @bassManagementSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sends the bass below the crossover to the subwoofer and the rest to the main speakers. Needs an output with a subwoofer channel (2.1 or more); stereo songs only.'**
  String get bassManagementSubtitle;

  /// No description provided for @bassCrossover.
  ///
  /// In en, this message translates to:
  /// **'Crossover frequency'**
  String get bassCrossover;

  /// No description provided for @bassCrossoverBody.
  ///
  /// In en, this message translates to:
  /// **'Below this, the sound goes to the subwoofer. 80 Hz is the usual choice.'**
  String get bassCrossoverBody;

  /// No description provided for @passthrough.
  ///
  /// In en, this message translates to:
  /// **'Dolby Atmos'**
  String get passthrough;

  /// No description provided for @passthroughSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sends supported Dolby and DTS audio directly to your receiver or soundbar, bypassing Riflay\'s volume and effects.'**
  String get passthroughSubtitle;

  /// No description provided for @kwSurroundUpmix.
  ///
  /// In en, this message translates to:
  /// **'dolby atmos, spatial audio, surround, 7.1, 3d, upmix'**
  String get kwSurroundUpmix;

  /// No description provided for @kwPassthrough.
  ///
  /// In en, this message translates to:
  /// **'dolby atmos, hdmi, spdif, optical, receiver, soundbar, bitstream, dts, truehd'**
  String get kwPassthrough;

  /// No description provided for @fxUpmix.
  ///
  /// In en, this message translates to:
  /// **'Surround upmix'**
  String get fxUpmix;

  /// No description provided for @dsAtmosBed.
  ///
  /// In en, this message translates to:
  /// **'{channels}-channel bed decoded; the height objects need a receiver (passthrough)'**
  String dsAtmosBed(int channels);

  /// No description provided for @dsPassthrough.
  ///
  /// In en, this message translates to:
  /// **'Passthrough'**
  String get dsPassthrough;

  /// No description provided for @dsPassthroughValue.
  ///
  /// In en, this message translates to:
  /// **'{codec} to the receiver, undecoded'**
  String dsPassthroughValue(String codec);

  /// No description provided for @dsVirtualRoom.
  ///
  /// In en, this message translates to:
  /// **'Virtual speakers'**
  String get dsVirtualRoom;

  /// No description provided for @dsRoomStereo.
  ///
  /// In en, this message translates to:
  /// **'2 speakers (stereo)'**
  String get dsRoomStereo;

  /// No description provided for @dsRoomSurround.
  ///
  /// In en, this message translates to:
  /// **'7.1 room, each channel in its place'**
  String get dsRoomSurround;

  /// No description provided for @dsRoomUpmix.
  ///
  /// In en, this message translates to:
  /// **'7.1 room, upmixed from stereo'**
  String get dsRoomUpmix;

  /// No description provided for @autoEq.
  ///
  /// In en, this message translates to:
  /// **'EQ for your headphones or earphones'**
  String get autoEq;

  /// No description provided for @autoEqSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search for your exact model to adjust its sound using measured profiles.'**
  String get autoEqSubtitle;

  /// No description provided for @autoEqPick.
  ///
  /// In en, this message translates to:
  /// **'Pick your headphones or IEM'**
  String get autoEqPick;

  /// No description provided for @autoEqSearch.
  ///
  /// In en, this message translates to:
  /// **'Search a model, e.g. KZ ZSN Pro'**
  String get autoEqSearch;

  /// No description provided for @autoEqLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the list of models…'**
  String get autoEqLoading;

  /// No description provided for @autoEqModels.
  ///
  /// In en, this message translates to:
  /// **'{count} profiles available. Search by brand and model.'**
  String autoEqModels(int count);

  /// No description provided for @autoEqNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching model. Try the brand and model name, without extra words.'**
  String get autoEqNoResults;

  /// No description provided for @autoEqLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the EQ profiles. Check your connection and try again.'**
  String get autoEqLoadFailed;

  /// No description provided for @autoEqFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load AutoEQ: {error}'**
  String autoEqFailed(String error);

  /// No description provided for @autoEqApplied.
  ///
  /// In en, this message translates to:
  /// **'Equalizer set for {name}'**
  String autoEqApplied(String name);

  /// No description provided for @autoEqAppliedFitted.
  ///
  /// In en, this message translates to:
  /// **'Equalizer set for {name} (within ±{db} dB of its profile)'**
  String autoEqAppliedFitted(String name, String db);

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get clearCache;

  /// No description provided for @clearCacheSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{size} of covers, lyrics found online and other things Riflay fetches again. Your music stays.'**
  String clearCacheSubtitle(String size);

  /// No description provided for @clearCacheCounting.
  ///
  /// In en, this message translates to:
  /// **'Counting…'**
  String get clearCacheCounting;

  /// No description provided for @clearCacheConfirm.
  ///
  /// In en, this message translates to:
  /// **'Clear {size} of cache?'**
  String clearCacheConfirm(String size);

  /// No description provided for @clearCacheConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Covers and lyrics are downloaded again when they are needed. Your library, downloads, playlists, settings, your own lyrics and the loudness measurements stay.'**
  String get clearCacheConfirmBody;

  /// No description provided for @clearCacheAction.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearCacheAction;

  /// No description provided for @clearCacheDone.
  ///
  /// In en, this message translates to:
  /// **'Freed {size}'**
  String clearCacheDone(String size);

  /// No description provided for @kwClearCache.
  ///
  /// In en, this message translates to:
  /// **'cache, storage, space, free up, clean, temporary files'**
  String get kwClearCache;

  /// No description provided for @cleanUpData.
  ///
  /// In en, this message translates to:
  /// **'Clean up data'**
  String get cleanUpData;

  /// No description provided for @cleanUpDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start over as if Riflay was just installed. Songs you downloaded stay.'**
  String get cleanUpDataSubtitle;

  /// No description provided for @cleanUpDataQuestion.
  ///
  /// In en, this message translates to:
  /// **'Clean up all data?'**
  String get cleanUpDataQuestion;

  /// No description provided for @cleanUpDataBody.
  ///
  /// In en, this message translates to:
  /// **'Settings, the library, playlists, history, saved Blends, your streak, Wrap, caches and Riflay\'s other files are deleted, and scheduled notifications are cancelled. Songs you downloaded stay in their folder. This can\'t be undone.'**
  String get cleanUpDataBody;

  /// No description provided for @cleanUpSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out too'**
  String get cleanUpSignOut;

  /// No description provided for @cleanUpSignOutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off: YouTube Music, Spotify, scrobbling, your servers and Discord stay signed in.'**
  String get cleanUpSignOutSubtitle;

  /// No description provided for @cleanUpAction.
  ///
  /// In en, this message translates to:
  /// **'Clean up'**
  String get cleanUpAction;

  /// No description provided for @cleaningUpData.
  ///
  /// In en, this message translates to:
  /// **'Cleaning up…'**
  String get cleaningUpData;

  /// No description provided for @cleanUpDone.
  ///
  /// In en, this message translates to:
  /// **'Data cleaned up'**
  String get cleanUpDone;

  /// No description provided for @couldntCleanUp.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t clean up the data'**
  String get couldntCleanUp;

  /// No description provided for @kwCleanUpData.
  ///
  /// In en, this message translates to:
  /// **'reset, factory reset, wipe, delete all data, start over, fresh install, sign out'**
  String get kwCleanUpData;

  /// No description provided for @cleanUpConfirmWord.
  ///
  /// In en, this message translates to:
  /// **'DELETE'**
  String get cleanUpConfirmWord;

  /// No description provided for @cleanUpTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type {word} to confirm'**
  String cleanUpTypeToConfirm(String word);

  /// No description provided for @dsDeviceRate.
  ///
  /// In en, this message translates to:
  /// **'Device sample rate'**
  String get dsDeviceRate;

  /// No description provided for @dsDeviceFormat.
  ///
  /// In en, this message translates to:
  /// **'Device format'**
  String get dsDeviceFormat;

  /// No description provided for @dsMixerBuffer.
  ///
  /// In en, this message translates to:
  /// **'Mixer buffer'**
  String get dsMixerBuffer;

  /// No description provided for @dsMixerBufferValue.
  ///
  /// In en, this message translates to:
  /// **'{ms} ms · {frames} frames'**
  String dsMixerBufferValue(String ms, int frames);

  /// No description provided for @dsLowLatency.
  ///
  /// In en, this message translates to:
  /// **'Low-latency audio'**
  String get dsLowLatency;

  /// No description provided for @dsProAudio.
  ///
  /// In en, this message translates to:
  /// **'Pro audio'**
  String get dsProAudio;

  /// No description provided for @dsSpatialAudio.
  ///
  /// In en, this message translates to:
  /// **'Spatial audio'**
  String get dsSpatialAudio;

  /// No description provided for @dsSystemVolume.
  ///
  /// In en, this message translates to:
  /// **'System volume'**
  String get dsSystemVolume;

  /// No description provided for @dsSupported.
  ///
  /// In en, this message translates to:
  /// **'Supported'**
  String get dsSupported;

  /// No description provided for @dsNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Not supported'**
  String get dsNotSupported;

  /// No description provided for @topicSources.
  ///
  /// In en, this message translates to:
  /// **'Music sources'**
  String get topicSources;

  /// No description provided for @topicSourcesSummary.
  ///
  /// In en, this message translates to:
  /// **'SoundCloud, Monochrome, OpenSubsonic, Jellyfin, Internet radio and extensions'**
  String get topicSourcesSummary;

  /// No description provided for @sourcesAbout.
  ///
  /// In en, this message translates to:
  /// **'Additional music services. Each one is off until you turn it on.'**
  String get sourcesAbout;

  /// No description provided for @sourceMonochromeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Monochrome\'s music catalog, in FLAC when available, on search\'s All'**
  String get sourceMonochromeSubtitle;

  /// No description provided for @openMusicLink.
  ///
  /// In en, this message translates to:
  /// **'Open a music link'**
  String get openMusicLink;

  /// No description provided for @monochromeCantCast.
  ///
  /// In en, this message translates to:
  /// **'Download this Monochrome song before casting.'**
  String get monochromeCantCast;

  /// No description provided for @openMusicLinkBody.
  ///
  /// In en, this message translates to:
  /// **'Paste a YouTube, SoundCloud or Monochrome link to play or import music.'**
  String get openMusicLinkBody;

  /// No description provided for @kwSources.
  ///
  /// In en, this message translates to:
  /// **'flac, lossless, soundcloud, monochrome, spotiflac, extensions, smart merge, best quality, sources'**
  String get kwSources;

  /// No description provided for @smartMerge.
  ///
  /// In en, this message translates to:
  /// **'Smart merge'**
  String get smartMerge;

  /// No description provided for @smartMergeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Plays a YouTube Music song from a lossless file of the same recording in your library, when you have one. Keeps its cover, lyrics and video. Uses YouTube otherwise. Choose a source manually from the song menu.'**
  String get smartMergeSubtitle;

  /// No description provided for @smartMergeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get smartMergeToday;

  /// No description provided for @smartMergeTodayStats.
  ///
  /// In en, this message translates to:
  /// **'{lossless} in lossless · {youtube} from YouTube Music · {limited} held back by a request limit · {kept} from the disk cache'**
  String smartMergeTodayStats(String lossless, String youtube, String limited, String kept);

  /// No description provided for @smartMergeCache.
  ///
  /// In en, this message translates to:
  /// **'Keep played songs on disk'**
  String get smartMergeCache;

  /// No description provided for @smartMergeCacheSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A song played again opens from here at once, without asking the source (so its request limit is spent less). Using {size} now'**
  String smartMergeCacheSubtitle(String size);

  /// No description provided for @smartMergeCacheClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get smartMergeCacheClear;

  /// No description provided for @smartMergeBadge.
  ///
  /// In en, this message translates to:
  /// **'Audio from {source}'**
  String smartMergeBadge(String source);

  /// No description provided for @smartMergeLossierBadge.
  ///
  /// In en, this message translates to:
  /// **'{source} only has this song in lower quality, so it plays from YouTube Music'**
  String smartMergeLossierBadge(String source);

  /// No description provided for @smartMergePendingBadge.
  ///
  /// In en, this message translates to:
  /// **'Getting the lossless sound from {source}: the song moves over to it where it is, as soon as it\'s ready'**
  String smartMergePendingBadge(String source);

  /// No description provided for @smartMergeLimitedBadge.
  ///
  /// In en, this message translates to:
  /// **'{source} is limiting requests right now, so this plays from YouTube Music. It moves over to {source} by itself once the limit is over'**
  String smartMergeLimitedBadge(String source);

  /// No description provided for @spotifyCanvas.
  ///
  /// In en, this message translates to:
  /// **'Canvas'**
  String get spotifyCanvas;

  /// No description provided for @spotifyCanvasSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The looping video Spotify shows with a song, in Video mode instead of its music video (turn Video mode on in Beta features)'**
  String get spotifyCanvasSubtitle;

  /// No description provided for @spotifyHistory.
  ///
  /// In en, this message translates to:
  /// **'Add to Spotify history'**
  String get spotifyHistory;

  /// No description provided for @spotifyHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Songs played from Spotify count in Recently played and Wrapped. Riflay reports them the way the Spotify desktop app does, which Spotify doesn\'t allow other apps to do: the risk is on your account.'**
  String get spotifyHistorySubtitle;

  /// No description provided for @spotifyHistoryDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Needs Riflay on a computer: here Spotify songs play from YouTube Music, and those don\'t count on Spotify.'**
  String get spotifyHistoryDesktopOnly;

  /// No description provided for @spotifyListenSent.
  ///
  /// In en, this message translates to:
  /// **'Sent to Spotify: {title}'**
  String spotifyListenSent(String title);

  /// No description provided for @spotifyListenNotFromSpotify.
  ///
  /// In en, this message translates to:
  /// **'Not sent: {title} played from YouTube Music, not Spotify'**
  String spotifyListenNotFromSpotify(String title);

  /// No description provided for @spotifyListenFailed.
  ///
  /// In en, this message translates to:
  /// **'Not sent: {title} ({reason})'**
  String spotifyListenFailed(String title, String reason);

  /// No description provided for @soloist.
  ///
  /// In en, this message translates to:
  /// **'Spotify Soloist'**
  String get soloist;

  /// No description provided for @soloistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Spotify\'s own player, for Spotify songs in place of the built-in one. It also plays on accounts the built-in player can\'t. Spotify doesn\'t let apps include it: download it and make your key on Spotify\'s site. Riflay\'s EQ and effects don\'t apply to its sound.'**
  String get soloistSubtitle;

  /// No description provided for @soloistDownloadPage.
  ///
  /// In en, this message translates to:
  /// **'Download page'**
  String get soloistDownloadPage;

  /// No description provided for @soloistChooseProgram.
  ///
  /// In en, this message translates to:
  /// **'Choose program'**
  String get soloistChooseProgram;

  /// No description provided for @soloistProgramChosen.
  ///
  /// In en, this message translates to:
  /// **'Program: {name}'**
  String soloistProgramChosen(String name);

  /// No description provided for @soloistKey.
  ///
  /// In en, this message translates to:
  /// **'Your Soloist key'**
  String get soloistKey;

  /// No description provided for @soloistGetKey.
  ///
  /// In en, this message translates to:
  /// **'Get a key'**
  String get soloistGetKey;

  /// No description provided for @soloistUse.
  ///
  /// In en, this message translates to:
  /// **'Use Soloist for Spotify songs'**
  String get soloistUse;

  /// No description provided for @soloistStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting Soloist…'**
  String get soloistStarting;

  /// No description provided for @soloistNeedsPairing.
  ///
  /// In en, this message translates to:
  /// **'In a Spotify app on this network, choose “{device}” as the device once.'**
  String soloistNeedsPairing(String device);

  /// No description provided for @soloistReady.
  ///
  /// In en, this message translates to:
  /// **'Ready: Spotify songs play through Soloist'**
  String get soloistReady;

  /// No description provided for @soloistExpired.
  ///
  /// In en, this message translates to:
  /// **'This Soloist build has expired. Download a new one from Spotify and choose it.'**
  String get soloistExpired;

  /// No description provided for @soloistFailed.
  ///
  /// In en, this message translates to:
  /// **'Soloist stopped ({reason})'**
  String soloistFailed(String reason);

  /// No description provided for @sourceInSearch.
  ///
  /// In en, this message translates to:
  /// **'{source} in search'**
  String sourceInSearch(String source);

  /// No description provided for @fromSource.
  ///
  /// In en, this message translates to:
  /// **'From {source}'**
  String fromSource(String source);

  /// No description provided for @sourceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {source}. Try again.'**
  String sourceUnavailable(String source);

  /// No description provided for @addFolderNamed.
  ///
  /// In en, this message translates to:
  /// **'Add “{name}”'**
  String addFolderNamed(String name);

  /// No description provided for @folderOnlyAdd.
  ///
  /// In en, this message translates to:
  /// **'Only add'**
  String get folderOnlyAdd;

  /// No description provided for @folderOnlyAddSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Its songs go into your library'**
  String get folderOnlyAddSubtitle;

  /// No description provided for @folderAsPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add as playlist'**
  String get folderAsPlaylist;

  /// No description provided for @folderAsPlaylistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A playlist that follows this folder'**
  String get folderAsPlaylistSubtitle;

  /// No description provided for @folderPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Folder playlist'**
  String get folderPlaylist;

  /// No description provided for @makeFolderPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Show as a playlist'**
  String get makeFolderPlaylist;

  /// No description provided for @removeFolderPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove from playlists'**
  String get removeFolderPlaylist;

  /// No description provided for @folderPlaylistRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from playlists. The folder and its songs stay.'**
  String get folderPlaylistRemoved;

  /// No description provided for @spotiflacDownloadToPlay.
  ///
  /// In en, this message translates to:
  /// **'This song can only be played after downloading.'**
  String get spotiflacDownloadToPlay;

  /// No description provided for @spotiflacVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify source'**
  String get spotiflacVerify;

  /// No description provided for @spotiflacVerificationRequired.
  ///
  /// In en, this message translates to:
  /// **'Verify this source in your browser, then retry the download.'**
  String get spotiflacVerificationRequired;

  /// No description provided for @showPlayerClose.
  ///
  /// In en, this message translates to:
  /// **'Show player close button'**
  String get showPlayerClose;

  /// No description provided for @showPlayerCloseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show the top arrow in player styles other than Classic. Swipe down to close when hidden.'**
  String get showPlayerCloseSubtitle;

  /// No description provided for @catalogueDownloader.
  ///
  /// In en, this message translates to:
  /// **'Download provider for metadata-only catalogues'**
  String get catalogueDownloader;

  /// No description provided for @downloadSource.
  ///
  /// In en, this message translates to:
  /// **'Download source'**
  String get downloadSource;

  /// No description provided for @downloadMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Find a match on {source}'**
  String downloadMatchTitle(String source);

  /// No description provided for @downloadMatchReview.
  ///
  /// In en, this message translates to:
  /// **'Choose the recording to download. Check the artist, version and duration.'**
  String get downloadMatchReview;

  /// No description provided for @downloadMatchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t search this source. Try again or choose another source.'**
  String get downloadMatchFailed;

  /// No description provided for @downloadMatchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching songs found. Try a shorter title or a different source.'**
  String get downloadMatchEmpty;

  /// No description provided for @introSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip intro'**
  String get introSkip;

  /// No description provided for @trayShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get trayShuffle;

  /// No description provided for @trayRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get trayRepeat;

  /// No description provided for @trayRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'One song'**
  String get trayRepeatOne;

  /// No description provided for @roomChat.
  ///
  /// In en, this message translates to:
  /// **'Room chat'**
  String get roomChat;

  /// No description provided for @roomChatEmpty.
  ///
  /// In en, this message translates to:
  /// **'Say hello to everyone listening.'**
  String get roomChatEmpty;

  /// No description provided for @roomChatHint.
  ///
  /// In en, this message translates to:
  /// **'Write a message…'**
  String get roomChatHint;

  /// No description provided for @roomChatSend.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get roomChatSend;

  /// No description provided for @copySongTitle.
  ///
  /// In en, this message translates to:
  /// **'Copy song title'**
  String get copySongTitle;

  /// No description provided for @copyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy. Try again.'**
  String get copyFailed;

  /// No description provided for @networkProxy.
  ///
  /// In en, this message translates to:
  /// **'Network proxy'**
  String get networkProxy;

  /// No description provided for @networkProxyAbout.
  ///
  /// In en, this message translates to:
  /// **'Use a proxy server if your network requires it. Each music service still applies its own request limits.'**
  String get networkProxyAbout;

  /// No description provided for @networkProxyAddress.
  ///
  /// In en, this message translates to:
  /// **'HTTP proxy address'**
  String get networkProxyAddress;

  /// No description provided for @networkProxyBypass.
  ///
  /// In en, this message translates to:
  /// **'Bypass proxy for these domains'**
  String get networkProxyBypass;

  /// No description provided for @networkProxyBypassHint.
  ///
  /// In en, this message translates to:
  /// **'Separate domains with commas or new lines. Includes subdomains. Local devices and LAN addresses always connect directly.'**
  String get networkProxyBypassHint;

  /// No description provided for @networkProxyScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to new app HTTP requests and yt-dlp. Restart playback after changing it. Sign-in browsers use their own network settings.'**
  String get networkProxyScope;

  /// No description provided for @networkProxyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter http://host:port without a username or password, and valid bypass domains.'**
  String get networkProxyInvalid;

  /// No description provided for @networkProxySaved.
  ///
  /// In en, this message translates to:
  /// **'Proxy settings saved. New requests use the updated rules.'**
  String get networkProxySaved;

  /// No description provided for @networkProxySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save proxy settings. Try again.'**
  String get networkProxySaveFailed;

  /// No description provided for @seekStep.
  ///
  /// In en, this message translates to:
  /// **'Seek step'**
  String get seekStep;

  /// No description provided for @seekStepHint.
  ///
  /// In en, this message translates to:
  /// **'How far Shift + Left or Right Arrow jumps within a song. Off disables those shortcuts.'**
  String get seekStepHint;

  /// No description provided for @scSeekBackward.
  ///
  /// In en, this message translates to:
  /// **'Seek backward'**
  String get scSeekBackward;

  /// No description provided for @scSeekForward.
  ///
  /// In en, this message translates to:
  /// **'Seek forward'**
  String get scSeekForward;

  /// No description provided for @seekStepSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String seekStepSeconds(int seconds);

  /// No description provided for @seekSkipSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} seconds'**
  String seekSkipSeconds(int seconds);

  /// No description provided for @coverAppLogo.
  ///
  /// In en, this message translates to:
  /// **'Riflay logo'**
  String get coverAppLogo;

  /// No description provided for @keepPhoneNavOpen.
  ///
  /// In en, this message translates to:
  /// **'Keep navigation expanded'**
  String get keepPhoneNavOpen;

  /// No description provided for @coverZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get coverZoomIn;

  /// No description provided for @coverZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get coverZoomOut;

  /// No description provided for @coverPreview.
  ///
  /// In en, this message translates to:
  /// **'Cover thumbnail preview'**
  String get coverPreview;

  /// No description provided for @coverRotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate right'**
  String get coverRotate;

  /// No description provided for @coverFlip.
  ///
  /// In en, this message translates to:
  /// **'Flip horizontally'**
  String get coverFlip;

  /// No description provided for @coverReset.
  ///
  /// In en, this message translates to:
  /// **'Reset crop'**
  String get coverReset;

  /// No description provided for @coverGestureHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to position the photo. Pinch, scroll or use the slider to zoom.'**
  String get coverGestureHint;

  /// No description provided for @playlistOptions.
  ///
  /// In en, this message translates to:
  /// **'Playlist options'**
  String get playlistOptions;

  /// No description provided for @pinPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Pin playlist'**
  String get pinPlaylist;

  /// No description provided for @unpinPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Unpin playlist'**
  String get unpinPlaylist;

  /// No description provided for @movePlaylistUp.
  ///
  /// In en, this message translates to:
  /// **'Move playlist up'**
  String get movePlaylistUp;

  /// No description provided for @movePlaylistDown.
  ///
  /// In en, this message translates to:
  /// **'Move playlist down'**
  String get movePlaylistDown;

  /// No description provided for @sortPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Sort playlists'**
  String get sortPlaylists;

  /// No description provided for @playlistLibraryOrder.
  ///
  /// In en, this message translates to:
  /// **'Library order'**
  String get playlistLibraryOrder;

  /// No description provided for @playlistCustomOrder.
  ///
  /// In en, this message translates to:
  /// **'Custom order'**
  String get playlistCustomOrder;

  /// No description provided for @hidePhoneNavLabels.
  ///
  /// In en, this message translates to:
  /// **'Hide bottom navigation labels'**
  String get hidePhoneNavLabels;

  /// No description provided for @notchLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics on the island'**
  String get notchLyrics;

  /// No description provided for @notchLyricsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The line being sung, at the top of the screen while the player is closed'**
  String get notchLyricsSubtitle;

  /// No description provided for @notchNotificationsOnly.
  ///
  /// In en, this message translates to:
  /// **'Island for notifications only'**
  String get notchNotificationsOnly;

  /// No description provided for @notchNotificationsOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'No live status (downloads, sleep timer, Listen together, alarm, lyrics) and no player on a long press'**
  String get notchNotificationsOnlySubtitle;

  /// No description provided for @removeSelectedTracksBody.
  ///
  /// In en, this message translates to:
  /// **'Remove {count} selected songs from this playlist?'**
  String removeSelectedTracksBody(int count);

  /// No description provided for @editPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Edit playlists'**
  String get editPlaylists;

  /// No description provided for @pinTrack.
  ///
  /// In en, this message translates to:
  /// **'Pin song'**
  String get pinTrack;

  /// No description provided for @unpinTrack.
  ///
  /// In en, this message translates to:
  /// **'Unpin song'**
  String get unpinTrack;

  /// No description provided for @miniGlassTint.
  ///
  /// In en, this message translates to:
  /// **'Mini-player Liquid Glass tint'**
  String get miniGlassTint;

  /// No description provided for @playerGlassTint.
  ///
  /// In en, this message translates to:
  /// **'Now Playing Liquid Glass tint'**
  String get playerGlassTint;

  /// No description provided for @followCover.
  ///
  /// In en, this message translates to:
  /// **'Match artwork'**
  String get followCover;

  /// No description provided for @playingFromLabel.
  ///
  /// In en, this message translates to:
  /// **'Playing from'**
  String get playingFromLabel;

  /// No description provided for @optionalTools.
  ///
  /// In en, this message translates to:
  /// **'Optional tools'**
  String get optionalTools;

  /// No description provided for @playlistSearch.
  ///
  /// In en, this message translates to:
  /// **'Search within playlists'**
  String get playlistSearch;

  /// No description provided for @recentPlaylistPicker.
  ///
  /// In en, this message translates to:
  /// **'Remember the last playlist'**
  String get recentPlaylistPicker;

  /// No description provided for @undoRemoval.
  ///
  /// In en, this message translates to:
  /// **'Undo track removals'**
  String get undoRemoval;

  /// No description provided for @resumeLongTracks.
  ///
  /// In en, this message translates to:
  /// **'Resume long tracks'**
  String get resumeLongTracks;

  /// No description provided for @playlistDownloadStatus.
  ///
  /// In en, this message translates to:
  /// **'Playlist download status'**
  String get playlistDownloadStatus;

  /// No description provided for @jumpToPlaying.
  ///
  /// In en, this message translates to:
  /// **'Jump to the playing song'**
  String get jumpToPlaying;

  /// No description provided for @copyLyricsLines.
  ///
  /// In en, this message translates to:
  /// **'Copy lyric lines on long press'**
  String get copyLyricsLines;

  /// No description provided for @hideRecommendations.
  ///
  /// In en, this message translates to:
  /// **'Hide songs from recommendations'**
  String get hideRecommendations;

  /// No description provided for @noMatchingSongs.
  ///
  /// In en, this message translates to:
  /// **'No matching songs'**
  String get noMatchingSongs;

  /// No description provided for @searchPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Search playlists'**
  String get searchPlaylists;

  /// No description provided for @dontRecommendAgain.
  ///
  /// In en, this message translates to:
  /// **'Don\'t recommend again'**
  String get dontRecommendAgain;

  /// No description provided for @resumeAt.
  ///
  /// In en, this message translates to:
  /// **'Resume at {time}'**
  String resumeAt(String time);

  /// No description provided for @playlistOfflineProgress.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {total} songs available offline'**
  String playlistOfflineProgress(int ready, int total);

  /// No description provided for @playlistDownloadsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed downloads: {count}'**
  String playlistDownloadsFailed(int count);

  /// No description provided for @autoDownloadLiked.
  ///
  /// In en, this message translates to:
  /// **'Automatically download liked songs'**
  String get autoDownloadLiked;

  /// No description provided for @dailySleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Daily sleep timer'**
  String get dailySleepTimer;

  /// No description provided for @dailyPlaylistAlarm.
  ///
  /// In en, this message translates to:
  /// **'Daily playlist alarm'**
  String get dailyPlaylistAlarm;

  /// No description provided for @scheduleWhileRunning.
  ///
  /// In en, this message translates to:
  /// **'Works while Riflay is running'**
  String get scheduleWhileRunning;

  /// No description provided for @karaoke.
  ///
  /// In en, this message translates to:
  /// **'Karaoke'**
  String get karaoke;

  /// No description provided for @karaokeHint.
  ///
  /// In en, this message translates to:
  /// **'Turn the song\'s vocals down or off and sing along. Each song is split once, on this device.'**
  String get karaokeHint;

  /// No description provided for @karaokeDownloadNote.
  ///
  /// In en, this message translates to:
  /// **'Turning it on downloads the vocal separation model once (about {size} MB).'**
  String karaokeDownloadNote(int size);

  /// No description provided for @karaokeDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading the separation model… {percent}%'**
  String karaokeDownloading(int percent);

  /// No description provided for @karaokeReading.
  ///
  /// In en, this message translates to:
  /// **'Reading the song…'**
  String get karaokeReading;

  /// No description provided for @karaokeSeparating.
  ///
  /// In en, this message translates to:
  /// **'Separating the vocals… {percent}%'**
  String karaokeSeparating(int percent);

  /// No description provided for @karaokeReady.
  ///
  /// In en, this message translates to:
  /// **'Vocals separated. Next time this song starts at once.'**
  String get karaokeReady;

  /// No description provided for @karaokeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This song\'s source can\'t be separated. Try it after downloading the song.'**
  String get karaokeUnsupported;

  /// No description provided for @karaokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t separate this song.'**
  String get karaokeFailed;

  /// No description provided for @karaokeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Karaoke isn\'t available on iPhone and iPad yet.'**
  String get karaokeUnavailable;

  /// No description provided for @karaokeVocals.
  ///
  /// In en, this message translates to:
  /// **'Vocals'**
  String get karaokeVocals;

  /// No description provided for @karaokeMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get karaokeMusic;

  /// No description provided for @audiobook.
  ///
  /// In en, this message translates to:
  /// **'Audiobook / podcast'**
  String get audiobook;

  /// No description provided for @audiobookOn.
  ///
  /// In en, this message translates to:
  /// **'Remember place and speed'**
  String get audiobookOn;

  /// No description provided for @audiobookHint.
  ///
  /// In en, this message translates to:
  /// **'Picks up where you stopped, at the speed you set for this book.'**
  String get audiobookHint;

  /// No description provided for @audiobookSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed for this book'**
  String get audiobookSpeed;

  /// No description provided for @audiobookBack.
  ///
  /// In en, this message translates to:
  /// **'Back 15 s'**
  String get audiobookBack;

  /// No description provided for @audiobookForward.
  ///
  /// In en, this message translates to:
  /// **'Forward 30 s'**
  String get audiobookForward;

  /// No description provided for @bookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarks;

  /// No description provided for @bookmarkAdd.
  ///
  /// In en, this message translates to:
  /// **'Bookmark here'**
  String get bookmarkAdd;

  /// No description provided for @bookmarkNote.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get bookmarkNote;

  /// No description provided for @bookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet.'**
  String get bookmarksEmpty;

  /// No description provided for @connectTitle.
  ///
  /// In en, this message translates to:
  /// **'Riflay Connect'**
  String get connectTitle;

  /// No description provided for @connectSummary.
  ///
  /// In en, this message translates to:
  /// **'Control Riflay on a computer from another device'**
  String get connectSummary;

  /// No description provided for @connectIntro.
  ///
  /// In en, this message translates to:
  /// **'Play, pause and queue songs on a computer from your phone or another computer. The music stays on that computer; only commands and what\'s playing travel over the internet, encrypted.'**
  String get connectIntro;

  /// No description provided for @connectThisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get connectThisComputer;

  /// No description provided for @connectAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow remote control'**
  String get connectAllow;

  /// No description provided for @connectAllowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Paired devices can control playback while Riflay is open.'**
  String get connectAllowSubtitle;

  /// No description provided for @connectUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the servers. Trying again…'**
  String get connectUnreachable;

  /// No description provided for @connectPairDevice.
  ///
  /// In en, this message translates to:
  /// **'Pair a device'**
  String get connectPairDevice;

  /// No description provided for @connectPairingCode.
  ///
  /// In en, this message translates to:
  /// **'Pairing code'**
  String get connectPairingCode;

  /// No description provided for @connectPairingHowTo.
  ///
  /// In en, this message translates to:
  /// **'On the other device, open Riflay Connect and enter this code or scan the QR code. The code works once and expires in 5 minutes.'**
  String get connectPairingHowTo;

  /// No description provided for @connectPairingQrSemantics.
  ///
  /// In en, this message translates to:
  /// **'QR code with the pairing code'**
  String get connectPairingQrSemantics;

  /// No description provided for @connectCancelPairing.
  ///
  /// In en, this message translates to:
  /// **'Stop pairing'**
  String get connectCancelPairing;

  /// No description provided for @connectRequest.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to control Riflay on this computer.'**
  String connectRequest(String name);

  /// No description provided for @connectDeny.
  ///
  /// In en, this message translates to:
  /// **'Don\'t allow'**
  String get connectDeny;

  /// No description provided for @connectPairedDevices.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get connectPairedDevices;

  /// No description provided for @connectNoControllers.
  ///
  /// In en, this message translates to:
  /// **'No device is paired yet.'**
  String get connectNoControllers;

  /// No description provided for @connectActiveNow.
  ///
  /// In en, this message translates to:
  /// **'Active now'**
  String get connectActiveNow;

  /// No description provided for @connectRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke access'**
  String get connectRevoke;

  /// No description provided for @connectControlTitle.
  ///
  /// In en, this message translates to:
  /// **'Control a computer'**
  String get connectControlTitle;

  /// No description provided for @connectControlIntro.
  ///
  /// In en, this message translates to:
  /// **'On the computer, open Settings › Riflay Connect, turn on remote control and choose Pair a device. Then enter its code here.'**
  String get connectControlIntro;

  /// No description provided for @connectPair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get connectPair;

  /// No description provided for @connectWaitingConfirm.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the computer to confirm…'**
  String get connectWaitingConfirm;

  /// No description provided for @connectYourComputers.
  ///
  /// In en, this message translates to:
  /// **'Your computers'**
  String get connectYourComputers;

  /// No description provided for @connectForget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get connectForget;

  /// No description provided for @connectConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connectConnected;

  /// No description provided for @connectConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connectConnecting;

  /// No description provided for @connectDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected. Trying again…'**
  String get connectDisconnected;

  /// No description provided for @connectStopControlling.
  ///
  /// In en, this message translates to:
  /// **'Stop controlling'**
  String get connectStopControlling;

  /// No description provided for @connectNothingPlaying.
  ///
  /// In en, this message translates to:
  /// **'Nothing is playing'**
  String get connectNothingPlaying;

  /// No description provided for @connectAddHere.
  ///
  /// In en, this message translates to:
  /// **'Add the song playing on this device'**
  String get connectAddHere;

  /// No description provided for @connectAddHint.
  ///
  /// In en, this message translates to:
  /// **'Only YouTube songs can be added to another computer\'s queue for now.'**
  String get connectAddHint;

  /// No description provided for @connectRepeatOff.
  ///
  /// In en, this message translates to:
  /// **'Repeat off'**
  String get connectRepeatOff;

  /// No description provided for @connectRepeatAll.
  ///
  /// In en, this message translates to:
  /// **'Repeat all'**
  String get connectRepeatAll;

  /// No description provided for @connectRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'Repeat one'**
  String get connectRepeatOne;

  /// No description provided for @connectShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get connectShuffle;

  /// No description provided for @connectBadCode.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a pairing code. Check it and try again.'**
  String get connectBadCode;

  /// No description provided for @connectPairUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the servers. Check your internet connection.'**
  String get connectPairUnreachable;

  /// No description provided for @connectPairNotFound.
  ///
  /// In en, this message translates to:
  /// **'No answer from the computer. Check the code, and that it is still showing it.'**
  String get connectPairNotFound;

  /// No description provided for @connectPairDenied.
  ///
  /// In en, this message translates to:
  /// **'The computer didn\'t allow it.'**
  String get connectPairDenied;

  /// No description provided for @connectRevokedNotice.
  ///
  /// In en, this message translates to:
  /// **'This device was removed from the computer.'**
  String get connectRevokedNotice;

  /// No description provided for @notAConnectQr.
  ///
  /// In en, this message translates to:
  /// **'That QR code is not a Riflay Connect pairing code.'**
  String get notAConnectQr;

  /// No description provided for @connectQrHowTo.
  ///
  /// In en, this message translates to:
  /// **'In Riflay on the other device, open Riflay Connect and choose Scan QR code.'**
  String get connectQrHowTo;

  /// No description provided for @connectShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared music'**
  String get connectShareTitle;

  /// No description provided for @connectShareSummary.
  ///
  /// In en, this message translates to:
  /// **'Share albums, artists and playlists with a paired device'**
  String get connectShareSummary;

  /// No description provided for @connectShareIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick what to share. Only names, artists, years and song titles are sent, never files or where they are stored. The other person can look but not change anything, and you can stop sharing at any time. Both devices must be connected.'**
  String get connectShareIntro;

  /// No description provided for @connectShareByYou.
  ///
  /// In en, this message translates to:
  /// **'Shared by you'**
  String get connectShareByYou;

  /// No description provided for @connectShareWithYou.
  ///
  /// In en, this message translates to:
  /// **'Shared with you'**
  String get connectShareWithYou;

  /// No description provided for @connectShareNothingYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing is shared with you yet.'**
  String get connectShareNothingYet;

  /// No description provided for @connectShareNoneOnDevice.
  ///
  /// In en, this message translates to:
  /// **'There are no albums, artists or playlists on this device to share.'**
  String get connectShareNoneOnDevice;

  /// No description provided for @connectShareOffline.
  ///
  /// In en, this message translates to:
  /// **'Not connected. Showing what was received last.'**
  String get connectShareOffline;

  /// No description provided for @connectShareLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading songs…'**
  String get connectShareLoading;

  /// No description provided for @connectShareSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save a copy'**
  String get connectShareSaveCopy;

  /// No description provided for @connectShareCopies.
  ///
  /// In en, this message translates to:
  /// **'Your copies'**
  String get connectShareCopies;

  /// No description provided for @connectShareCopiesHint.
  ///
  /// In en, this message translates to:
  /// **'A copy is yours to rename or remove. It no longer follows the person who shared it.'**
  String get connectShareCopiesHint;

  /// No description provided for @connectShareReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Shared by {name}. You can look, not change.'**
  String connectShareReadOnly(String name);

  /// No description provided for @connectOwnTitle.
  ///
  /// In en, this message translates to:
  /// **'Stream these as my own files'**
  String get connectOwnTitle;

  /// No description provided for @connectOwnHint.
  ///
  /// In en, this message translates to:
  /// **'Paired devices can play these songs from this computer. Only files you mark as yours are ever streamed; songs from streaming services or downloaded from a service never are.'**
  String get connectOwnHint;

  /// No description provided for @connectStreamFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the computer. Try again on the same Wi-Fi or network, or set up a relay in Riflay Connect.'**
  String get connectStreamFailed;

  /// No description provided for @chords.
  ///
  /// In en, this message translates to:
  /// **'Chords'**
  String get chords;

  /// No description provided for @chordsGuessed.
  ///
  /// In en, this message translates to:
  /// **'These chords are guessed from the song\'s sound and may be wrong. A ChordPro file of the song gives exact chords.'**
  String get chordsGuessed;

  /// No description provided for @useMyChordFile.
  ///
  /// In en, this message translates to:
  /// **'Use my chord file (ChordPro)'**
  String get useMyChordFile;

  /// No description provided for @removeMyChordFile.
  ///
  /// In en, this message translates to:
  /// **'Remove my chord file'**
  String get removeMyChordFile;

  /// No description provided for @chooseChordFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a ChordPro file'**
  String get chooseChordFile;

  /// No description provided for @yourChordsInUse.
  ///
  /// In en, this message translates to:
  /// **'Your chords are in use'**
  String get yourChordsInUse;

  /// No description provided for @chordsNotFound.
  ///
  /// In en, this message translates to:
  /// **'No chords for this song: add a ChordPro file, or play it from a file on this device'**
  String get chordsNotFound;

  /// No description provided for @chordsUnheard.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this song\'s sound to work out its chords'**
  String get chordsUnheard;

  /// No description provided for @chordsAnalyzing.
  ///
  /// In en, this message translates to:
  /// **'Working out the chords…'**
  String get chordsAnalyzing;

  /// No description provided for @chordsOriginalKey.
  ///
  /// In en, this message translates to:
  /// **'Original key'**
  String get chordsOriginalKey;

  /// No description provided for @chordsCapo.
  ///
  /// In en, this message translates to:
  /// **'Capo {capo}'**
  String chordsCapo(int capo);

  /// No description provided for @chordsEasy.
  ///
  /// In en, this message translates to:
  /// **'Easy'**
  String get chordsEasy;

  /// No description provided for @chordsEasyHint.
  ///
  /// In en, this message translates to:
  /// **'Shows every chord as a plain major or minor chord: Cmaj7 plays as C, Am7 as Am, D/F# as D'**
  String get chordsEasyHint;

  /// No description provided for @chordsUseCapo.
  ///
  /// In en, this message translates to:
  /// **'Capo {capo}: open shapes'**
  String chordsUseCapo(int capo);

  /// No description provided for @chordsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit chords'**
  String get chordsEdit;

  /// No description provided for @chordsEditHint.
  ///
  /// In en, this message translates to:
  /// **'Put each chord in brackets just before the word it starts on, like [C]hello [G]world. Saved chords are used instead of the automatic ones.'**
  String get chordsEditHint;

  /// No description provided for @chordsGuessedShort.
  ///
  /// In en, this message translates to:
  /// **'Chords detected automatically'**
  String get chordsGuessedShort;

  /// No description provided for @chordsTapForDiagram.
  ///
  /// In en, this message translates to:
  /// **'Tap a chord for its diagram'**
  String get chordsTapForDiagram;

  /// No description provided for @chordsAutoWarning.
  ///
  /// In en, this message translates to:
  /// **'These chords were generated automatically and can be wrong'**
  String get chordsAutoWarning;

  /// No description provided for @chordsChange.
  ///
  /// In en, this message translates to:
  /// **'Change chord'**
  String get chordsChange;

  /// No description provided for @chordsChanged.
  ///
  /// In en, this message translates to:
  /// **'Chord changed'**
  String get chordsChanged;

  /// No description provided for @chordsRoot.
  ///
  /// In en, this message translates to:
  /// **'Root'**
  String get chordsRoot;

  /// No description provided for @chordsQuality.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get chordsQuality;

  /// No description provided for @chordsBass.
  ///
  /// In en, this message translates to:
  /// **'Bass note'**
  String get chordsBass;

  /// No description provided for @chordsBassNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get chordsBassNone;

  /// No description provided for @chordsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type a chord like Am7 or G/B'**
  String get chordsInvalid;

  /// No description provided for @chordsBackToOriginal.
  ///
  /// In en, this message translates to:
  /// **'Back to {chord}'**
  String chordsBackToOriginal(String chord);

  /// No description provided for @chordsEditModeOn.
  ///
  /// In en, this message translates to:
  /// **'Fix chords'**
  String get chordsEditModeOn;

  /// No description provided for @chordsEditModeOff.
  ///
  /// In en, this message translates to:
  /// **'Done fixing chords'**
  String get chordsEditModeOff;

  /// No description provided for @chordsEditModeHint.
  ///
  /// In en, this message translates to:
  /// **'Edit mode: tap a chord to change it'**
  String get chordsEditModeHint;

  /// No description provided for @appIcon.
  ///
  /// In en, this message translates to:
  /// **'App icon'**
  String get appIcon;

  /// No description provided for @appIconSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the Riflay icon on your home screen.'**
  String get appIconSubtitle;

  /// No description provided for @appIconOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get appIconOriginal;

  /// No description provided for @appIconViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get appIconViolet;

  /// No description provided for @appIconMidnight.
  ///
  /// In en, this message translates to:
  /// **'Midnight blue'**
  String get appIconMidnight;

  /// No description provided for @appIconJade.
  ///
  /// In en, this message translates to:
  /// **'Jade green'**
  String get appIconJade;

  /// No description provided for @appIconRose.
  ///
  /// In en, this message translates to:
  /// **'Dusty rose'**
  String get appIconRose;

  /// No description provided for @appIconAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get appIconAmber;

  /// No description provided for @appIconPlumPop.
  ///
  /// In en, this message translates to:
  /// **'Plum Pop'**
  String get appIconPlumPop;

  /// No description provided for @appIconCreamMix.
  ///
  /// In en, this message translates to:
  /// **'Cream Mix'**
  String get appIconCreamMix;

  /// No description provided for @appIconFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change the app icon.'**
  String get appIconFailed;

  /// No description provided for @scShowWindow.
  ///
  /// In en, this message translates to:
  /// **'Show or hide Riflay'**
  String get scShowWindow;

  /// No description provided for @scInAppSection.
  ///
  /// In en, this message translates to:
  /// **'In-app shortcuts'**
  String get scInAppSection;

  /// No description provided for @scGlobalSection.
  ///
  /// In en, this message translates to:
  /// **'Global hotkeys'**
  String get scGlobalSection;

  /// No description provided for @scGlobalSummary.
  ///
  /// In en, this message translates to:
  /// **'Control playback even when Riflay is minimized to the tray'**
  String get scGlobalSummary;

  /// No description provided for @scGlobalUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Global hotkeys aren\'t available in this desktop session.'**
  String get scGlobalUnsupported;

  /// No description provided for @scPressKeys.
  ///
  /// In en, this message translates to:
  /// **'Press keys…'**
  String get scPressKeys;

  /// No description provided for @scClickToBind.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get scClickToBind;

  /// No description provided for @scGlobalNeedModifier.
  ///
  /// In en, this message translates to:
  /// **'Include Ctrl, Alt, Shift, or Win (or use an F-key / media key).'**
  String get scGlobalNeedModifier;

  /// No description provided for @scGlobalConflict.
  ///
  /// In en, this message translates to:
  /// **'Already used by another app'**
  String get scGlobalConflict;

  /// No description provided for @scResetDefaults.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get scResetDefaults;

  /// No description provided for @scClearShortcut.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get scClearShortcut;

  /// No description provided for @scEditHint.
  ///
  /// In en, this message translates to:
  /// **'Click any shortcut to change it. Press Esc to cancel.'**
  String get scEditHint;

  /// No description provided for @abLoopTitle.
  ///
  /// In en, this message translates to:
  /// **'A-B loop & practice'**
  String get abLoopTitle;

  /// No description provided for @abLoopCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Looped 1 time} other{Looped {count} times}}'**
  String abLoopCount(int count);

  /// No description provided for @abLoopClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get abLoopClear;

  /// No description provided for @abLoopPointA.
  ///
  /// In en, this message translates to:
  /// **'Point A'**
  String get abLoopPointA;

  /// No description provided for @abLoopPointB.
  ///
  /// In en, this message translates to:
  /// **'Point B'**
  String get abLoopPointB;

  /// No description provided for @abLoopSetNow.
  ///
  /// In en, this message translates to:
  /// **'Set now'**
  String get abLoopSetNow;

  /// No description provided for @abLoopJumpToA.
  ///
  /// In en, this message translates to:
  /// **'Jump to A'**
  String get abLoopJumpToA;

  /// No description provided for @abLoopPracticeSpeed.
  ///
  /// In en, this message translates to:
  /// **'Practice speed'**
  String get abLoopPracticeSpeed;

  /// No description provided for @deviceProfilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Per-device audio profiles'**
  String get deviceProfilesTitle;

  /// No description provided for @deviceProfilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically switch EQ, crossfeed and bit-perfect mode per output device'**
  String get deviceProfilesSubtitle;

  /// No description provided for @deviceProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved audio profile for {name}'**
  String deviceProfileSaved(String name);

  /// No description provided for @deviceProfileSaveCurrent.
  ///
  /// In en, this message translates to:
  /// **'Save current settings for {name}'**
  String deviceProfileSaveCurrent(String name);

  /// No description provided for @deviceProfilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved device profiles yet. Tune your sound, then tap Save above.'**
  String get deviceProfilesEmpty;

  /// No description provided for @replayGainScannerTitle.
  ///
  /// In en, this message translates to:
  /// **'ReplayGain / LUFS scanner'**
  String get replayGainScannerTitle;

  /// No description provided for @replayGainScannerSummary.
  ///
  /// In en, this message translates to:
  /// **'Scan local audio files and write ReplayGain tags without re-encoding'**
  String get replayGainScannerSummary;

  /// No description provided for @replayGainWriteTags.
  ///
  /// In en, this message translates to:
  /// **'Write tags to files'**
  String get replayGainWriteTags;

  /// No description provided for @replayGainWriteTagsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Losslessly updates REPLAYGAIN_TRACK_GAIN and peak metadata'**
  String get replayGainWriteTagsSubtitle;

  /// No description provided for @replayGainAlbumGain.
  ///
  /// In en, this message translates to:
  /// **'Compute album gain'**
  String get replayGainAlbumGain;

  /// No description provided for @replayGainAlbumGainSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Measures albums together so relative track loudness is preserved'**
  String get replayGainAlbumGainSubtitle;

  /// No description provided for @replayGainScanLibrary.
  ///
  /// In en, this message translates to:
  /// **'Scan {count} local tracks'**
  String replayGainScanLibrary(int count);

  /// No description provided for @replayGainDone.
  ///
  /// In en, this message translates to:
  /// **'Finished: {succeeded} tagged, {failed} failed'**
  String replayGainDone(int succeeded, int failed);

  /// No description provided for @carModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Car mode'**
  String get carModeTitle;

  /// No description provided for @carModeExit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get carModeExit;

  /// No description provided for @carModeGestureHint.
  ///
  /// In en, this message translates to:
  /// **'Swipe left/right to skip · Double-tap to play or pause'**
  String get carModeGestureHint;

  /// No description provided for @subsonicTitle.
  ///
  /// In en, this message translates to:
  /// **'OpenSubsonic / Navidrome'**
  String get subsonicTitle;

  /// No description provided for @subsonicSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stream lossless FLAC and library playlists from your self-hosted media server'**
  String get subsonicSubtitle;

  /// No description provided for @subsonicServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get subsonicServerUrl;

  /// No description provided for @subsonicUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get subsonicUsername;

  /// No description provided for @subsonicPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get subsonicPassword;

  /// No description provided for @subsonicLosslessRaw.
  ///
  /// In en, this message translates to:
  /// **'Stream original lossless (raw)'**
  String get subsonicLosslessRaw;

  /// No description provided for @subsonicLosslessRawSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Requests untouched FLAC / ALAC / DSD from the server'**
  String get subsonicLosslessRawSubtitle;

  /// No description provided for @subsonicConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get subsonicConnect;

  /// No description provided for @subsonicFillAllFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in server URL, username and password.'**
  String get subsonicFillAllFields;

  /// No description provided for @subsonicConnectedTo.
  ///
  /// In en, this message translates to:
  /// **'Connected to {server}'**
  String subsonicConnectedTo(String server);

  /// No description provided for @subsonicSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search your server library…'**
  String get subsonicSearchHint;

  /// No description provided for @autoSyncTitle.
  ///
  /// In en, this message translates to:
  /// **'Cross-device auto-sync'**
  String get autoSyncTitle;

  /// No description provided for @autoSyncSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sync playlists, stats, EQ presets and shortcuts via a synced folder or WebDAV'**
  String get autoSyncSubtitle;

  /// No description provided for @autoSyncFolder.
  ///
  /// In en, this message translates to:
  /// **'Sync folder'**
  String get autoSyncFolder;

  /// No description provided for @autoSyncPickFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a Syncthing, Nextcloud or cloud-synced folder'**
  String get autoSyncPickFolderHint;

  /// No description provided for @autoSyncWebdavUrl.
  ///
  /// In en, this message translates to:
  /// **'WebDAV folder URL'**
  String get autoSyncWebdavUrl;

  /// No description provided for @autoSyncOnLaunch.
  ///
  /// In en, this message translates to:
  /// **'Sync automatically on launch'**
  String get autoSyncOnLaunch;

  /// No description provided for @autoSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get autoSyncNow;

  /// No description provided for @autoSyncNever.
  ///
  /// In en, this message translates to:
  /// **'Never synced yet'**
  String get autoSyncNever;

  /// No description provided for @autoSyncLast.
  ///
  /// In en, this message translates to:
  /// **'Last synced: {when}'**
  String autoSyncLast(String when);

  /// No description provided for @autoSyncPushed.
  ///
  /// In en, this message translates to:
  /// **'Synced local changes to remote'**
  String get autoSyncPushed;

  /// No description provided for @autoSyncPulled.
  ///
  /// In en, this message translates to:
  /// **'Restored newer snapshot from remote'**
  String get autoSyncPulled;

  /// No description provided for @choose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get choose;

  /// No description provided for @jellyfinTitle.
  ///
  /// In en, this message translates to:
  /// **'Jellyfin'**
  String get jellyfinTitle;

  /// No description provided for @jellyfinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stream lossless audio and playlists from your self-hosted Jellyfin server'**
  String get jellyfinSubtitle;

  /// No description provided for @serverOfflinePin.
  ///
  /// In en, this message translates to:
  /// **'Pin for offline listening'**
  String get serverOfflinePin;

  /// No description provided for @serverOfflinePinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned {count} tracks for offline listening'**
  String serverOfflinePinned(int count);

  /// No description provided for @internetRadioTitle.
  ///
  /// In en, this message translates to:
  /// **'Internet radio'**
  String get internetRadioTitle;

  /// No description provided for @internetRadioSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Listen to FLAC lossless and live radio stations from Radio Browser'**
  String get internetRadioSubtitle;

  /// No description provided for @internetRadioSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search radio stations…'**
  String get internetRadioSearchHint;

  /// No description provided for @internetRadioFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorite stations'**
  String get internetRadioFavorites;

  /// No description provided for @internetRadioStations.
  ///
  /// In en, this message translates to:
  /// **'Stations'**
  String get internetRadioStations;

  /// No description provided for @libraryToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Library tools'**
  String get libraryToolsTitle;

  /// No description provided for @exportPlaylistTitle.
  ///
  /// In en, this message translates to:
  /// **'Export playlists (M3U8 / XSPF)'**
  String get exportPlaylistTitle;

  /// No description provided for @exportPlaylistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save your playlists in standard formats for other players'**
  String get exportPlaylistSubtitle;

  /// No description provided for @noPlaylistsYet.
  ///
  /// In en, this message translates to:
  /// **'No playlists yet.'**
  String get noPlaylistsYet;

  /// No description provided for @autoOrganizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-organize local files'**
  String get autoOrganizeTitle;

  /// No description provided for @autoOrganizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Arrange local tracks into folders using metadata tags'**
  String get autoOrganizeSubtitle;

  /// No description provided for @autoOrganizePattern.
  ///
  /// In en, this message translates to:
  /// **'Folder & file pattern'**
  String get autoOrganizePattern;

  /// No description provided for @autoOrganizeCopyOnly.
  ///
  /// In en, this message translates to:
  /// **'Copy instead of moving originals'**
  String get autoOrganizeCopyOnly;

  /// No description provided for @autoOrganizeRun.
  ///
  /// In en, this message translates to:
  /// **'Choose destination folder'**
  String get autoOrganizeRun;

  /// No description provided for @autoOrganizeDone.
  ///
  /// In en, this message translates to:
  /// **'Organized {count} files'**
  String autoOrganizeDone(int count);

  /// No description provided for @musicBrainzTitle.
  ///
  /// In en, this message translates to:
  /// **'MusicBrainz metadata lookup'**
  String get musicBrainzTitle;

  /// No description provided for @musicBrainzSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Look up album, year and Cover Art Archive metadata'**
  String get musicBrainzSubtitle;

  /// No description provided for @musicBrainzLookup.
  ///
  /// In en, this message translates to:
  /// **'Look up'**
  String get musicBrainzLookup;

  /// No description provided for @customSmartPlaylistsTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom smart playlists'**
  String get customSmartPlaylistsTitle;

  /// No description provided for @customSmartPlaylistsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Build rule-based playlists from your library'**
  String get customSmartPlaylistsSubtitle;

  /// No description provided for @playlistName.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get playlistName;

  /// No description provided for @smartRuleValueHint.
  ///
  /// In en, this message translates to:
  /// **'Value…'**
  String get smartRuleValueHint;

  /// No description provided for @smartRuleMatchAll.
  ///
  /// In en, this message translates to:
  /// **'Match all rules'**
  String get smartRuleMatchAll;

  /// No description provided for @batchLyricsTitle.
  ///
  /// In en, this message translates to:
  /// **'Batch offline lyrics'**
  String get batchLyricsTitle;

  /// No description provided for @batchLyricsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Download synced .lrc sidecar files for your local library'**
  String get batchLyricsSubtitle;

  /// No description provided for @batchLyricsOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite existing .lrc files'**
  String get batchLyricsOverwrite;

  /// No description provided for @batchLyricsStart.
  ///
  /// In en, this message translates to:
  /// **'Download for {count} tracks'**
  String batchLyricsStart(int count);

  /// No description provided for @batchLyricsDone.
  ///
  /// In en, this message translates to:
  /// **'Done: {downloaded} saved, {skipped} skipped, {notFound} not found'**
  String batchLyricsDone(int downloaded, int skipped, int notFound);

  /// No description provided for @connectHandoffHere.
  ///
  /// In en, this message translates to:
  /// **'Continue on computer'**
  String get connectHandoffHere;

  /// No description provided for @musicAlarmTitle.
  ///
  /// In en, this message translates to:
  /// **'Music alarm'**
  String get musicAlarmTitle;

  /// No description provided for @musicAlarmSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Wake up with a gentle fade-in'**
  String get musicAlarmSubtitle;

  /// No description provided for @musicAlarmFadeIn.
  ///
  /// In en, this message translates to:
  /// **'Fade-in duration'**
  String get musicAlarmFadeIn;

  /// No description provided for @musicAlarmCurrentQueue.
  ///
  /// In en, this message translates to:
  /// **'Current queue'**
  String get musicAlarmCurrentQueue;

  /// No description provided for @musicAlarmSummary.
  ///
  /// In en, this message translates to:
  /// **'Wake up to your music, even with the app in the background'**
  String get musicAlarmSummary;

  /// No description provided for @musicAlarmRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get musicAlarmRepeat;

  /// No description provided for @musicAlarmRepeatOnce.
  ///
  /// In en, this message translates to:
  /// **'Rings once, then turns itself off'**
  String get musicAlarmRepeatOnce;

  /// No description provided for @musicAlarmRepeatDays.
  ///
  /// In en, this message translates to:
  /// **'Rings on the days picked'**
  String get musicAlarmRepeatDays;

  /// No description provided for @musicAlarmSound.
  ///
  /// In en, this message translates to:
  /// **'What plays'**
  String get musicAlarmSound;

  /// No description provided for @musicAlarmSong.
  ///
  /// In en, this message translates to:
  /// **'A song'**
  String get musicAlarmSong;

  /// No description provided for @musicAlarmPickSong.
  ///
  /// In en, this message translates to:
  /// **'Pick a song'**
  String get musicAlarmPickSong;

  /// No description provided for @musicAlarmStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get musicAlarmStop;

  /// No description provided for @musicAlarmSlideToStop.
  ///
  /// In en, this message translates to:
  /// **'Slide to stop'**
  String get musicAlarmSlideToStop;

  /// No description provided for @musicAlarmSnooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze {minutes} min'**
  String musicAlarmSnooze(int minutes);

  /// No description provided for @musicAlarmRinging.
  ///
  /// In en, this message translates to:
  /// **'Alarm {time} · tap to stop'**
  String musicAlarmRinging(String time);

  /// No description provided for @musicAlarmNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {when}'**
  String musicAlarmNext(String when);

  /// No description provided for @musicAlarmTest.
  ///
  /// In en, this message translates to:
  /// **'Try it now'**
  String get musicAlarmTest;

  /// No description provided for @musicAlarmClosedHint.
  ///
  /// In en, this message translates to:
  /// **'If Riflay was closed, the alarm rings from its notification. Allow display over other apps to start the music straight away.'**
  String get musicAlarmClosedHint;

  /// No description provided for @musicAlarmSoon.
  ///
  /// In en, this message translates to:
  /// **'Alarm in {minutes} minutes'**
  String musicAlarmSoon(int minutes);

  /// No description provided for @musicAlarmSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get musicAlarmSkip;

  /// No description provided for @musicAlarmAdd.
  ///
  /// In en, this message translates to:
  /// **'Add alarm'**
  String get musicAlarmAdd;

  /// No description provided for @musicAlarmLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get musicAlarmLabel;

  /// No description provided for @musicAlarmDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete alarm'**
  String get musicAlarmDelete;

  /// No description provided for @musicAlarmEmpty.
  ///
  /// In en, this message translates to:
  /// **'No alarms yet. Add one to wake up to your music.'**
  String get musicAlarmEmpty;

  /// No description provided for @musicAlarmEveryDay.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get musicAlarmEveryDay;

  /// No description provided for @musicAlarmOnce.
  ///
  /// In en, this message translates to:
  /// **'Once'**
  String get musicAlarmOnce;

  /// No description provided for @musicAlarmEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit alarm'**
  String get musicAlarmEdit;

  /// No description provided for @musicAlarmHeadsUpHint.
  ///
  /// In en, this message translates to:
  /// **'On Android, a notification 10 minutes before each alarm lets you skip it if you are already up.'**
  String get musicAlarmHeadsUpHint;

  /// No description provided for @floatingLyricsTitle.
  ///
  /// In en, this message translates to:
  /// **'Floating mini-lyrics'**
  String get floatingLyricsTitle;

  /// No description provided for @floatingLyricsPin.
  ///
  /// In en, this message translates to:
  /// **'Keep on top'**
  String get floatingLyricsPin;

  /// No description provided for @settingsGroupGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGroupGeneral;

  /// No description provided for @settingsGroupDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices & controls'**
  String get settingsGroupDevices;

  /// No description provided for @settingsGroupSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsGroupSystem;

  /// No description provided for @updateReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Remind about updates'**
  String get updateReminderTitle;

  /// No description provided for @updateReminderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Check quietly when Riflay starts and every few hours while it runs, and notify when a new version is available'**
  String get updateReminderSubtitle;

  /// No description provided for @updateNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Riflay {version} is available'**
  String updateNoteTitle(String version);

  /// No description provided for @updateNoteBody.
  ///
  /// In en, this message translates to:
  /// **'Tap to see what\'s new and update.'**
  String get updateNoteBody;

  /// No description provided for @updateNoteChannel.
  ///
  /// In en, this message translates to:
  /// **'When a new version of Riflay is out'**
  String get updateNoteChannel;

  /// No description provided for @importPlaylistUrlTab.
  ///
  /// In en, this message translates to:
  /// **'Link (URL)'**
  String get importPlaylistUrlTab;

  /// No description provided for @importPlaylistFileTab.
  ///
  /// In en, this message translates to:
  /// **'File (M3U / CSV)'**
  String get importPlaylistFileTab;

  /// No description provided for @importPlaylistFromUrl.
  ///
  /// In en, this message translates to:
  /// **'Import playlist from link'**
  String get importPlaylistFromUrl;

  /// No description provided for @importPlaylistFileHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a local .m3u, .m3u8 or .csv playlist file from your device.'**
  String get importPlaylistFileHint;

  /// No description provided for @androidAutoTitle.
  ///
  /// In en, this message translates to:
  /// **'Android Auto & Car mode'**
  String get androidAutoTitle;

  /// No description provided for @androidAutoSummary.
  ///
  /// In en, this message translates to:
  /// **'Car display browsing, voice search and distraction-free driving UI'**
  String get androidAutoSummary;

  /// No description provided for @androidAutoIntro.
  ///
  /// In en, this message translates to:
  /// **'Use Riflay safely on the road with Android Auto or the built-in high-contrast Car mode.'**
  String get androidAutoIntro;

  /// No description provided for @androidAutoStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'MediaBrowser integration'**
  String get androidAutoStatusTitle;

  /// No description provided for @androidAutoStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready — connect your phone to an Android Auto head unit to browse and play Riflay.'**
  String get androidAutoStatusReady;

  /// No description provided for @androidAutoStatusAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Available on Android phones connected to an Android Auto head unit.'**
  String get androidAutoStatusAndroidOnly;

  /// No description provided for @androidAutoBrowseTitle.
  ///
  /// In en, this message translates to:
  /// **'Car library folders'**
  String get androidAutoBrowseTitle;

  /// No description provided for @androidAutoBrowseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Exposes Playlists, Albums, Artists, Liked music, Recently played and Songs.'**
  String get androidAutoBrowseSubtitle;

  /// No description provided for @androidAutoVoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice commands'**
  String get androidAutoVoiceTitle;

  /// No description provided for @androidAutoVoiceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Supports Google Assistant play-by-name voice search across your library.'**
  String get androidAutoVoiceSubtitle;

  /// No description provided for @showInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show in folder'**
  String get showInFolder;

  /// No description provided for @onThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get onThisDevice;

  /// No description provided for @yourDownloads.
  ///
  /// In en, this message translates to:
  /// **'Your downloads'**
  String get yourDownloads;

  /// No description provided for @artistsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 artist} other{{count} artists}}'**
  String artistsCount(int count);

  /// No description provided for @albumsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 album} other{{count} albums}}'**
  String albumsCount(int count);

  /// No description provided for @listView.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get listView;

  /// No description provided for @gridView.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get gridView;

  /// No description provided for @importShortLink.
  ///
  /// In en, this message translates to:
  /// **'From link'**
  String get importShortLink;

  /// No description provided for @connectSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Play this device\'s music on the computer'**
  String get connectSpeaker;

  /// No description provided for @connectSpeakerHint.
  ///
  /// In en, this message translates to:
  /// **'Songs you play here, from search, your library or the queue, play on {device}. YouTube songs play there directly; your own files only once marked as yours in Shared music.'**
  String connectSpeakerHint(String device);

  /// No description provided for @musicGacha.
  ///
  /// In en, this message translates to:
  /// **'Music Gacha'**
  String get musicGacha;

  /// No description provided for @gachaIntro.
  ///
  /// In en, this message translates to:
  /// **'Can\'t pick a song? Roll the dice and let the board choose.'**
  String get gachaIntro;

  /// No description provided for @gachaRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll the dice'**
  String get gachaRoll;

  /// No description provided for @gachaEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add songs to your library, then come back and roll.'**
  String get gachaEmpty;

  /// No description provided for @gachaRolled.
  ///
  /// In en, this message translates to:
  /// **'You rolled {total}'**
  String gachaRolled(int total);

  /// No description provided for @gachaRollAgain.
  ///
  /// In en, this message translates to:
  /// **'Bonus! Roll again.'**
  String get gachaRollAgain;

  /// No description provided for @gachaFallback.
  ///
  /// In en, this message translates to:
  /// **'None of that kind in your library, so here\'s a random song.'**
  String get gachaFallback;

  /// No description provided for @gachaAddedToQueue.
  ///
  /// In en, this message translates to:
  /// **'Added to queue'**
  String get gachaAddedToQueue;

  /// No description provided for @gachaSpaceStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get gachaSpaceStart;

  /// No description provided for @gachaSpaceRandom.
  ///
  /// In en, this message translates to:
  /// **'Random song'**
  String get gachaSpaceRandom;

  /// No description provided for @gachaSpaceArtist.
  ///
  /// In en, this message translates to:
  /// **'Random artist'**
  String get gachaSpaceArtist;

  /// No description provided for @gachaSpaceAlbum.
  ///
  /// In en, this message translates to:
  /// **'Random album'**
  String get gachaSpaceAlbum;

  /// No description provided for @gachaSpaceForgotten.
  ///
  /// In en, this message translates to:
  /// **'Long forgotten'**
  String get gachaSpaceForgotten;

  /// No description provided for @gachaSpaceFavorite.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get gachaSpaceFavorite;

  /// No description provided for @gachaSpaceChance.
  ///
  /// In en, this message translates to:
  /// **'Chance card'**
  String get gachaSpaceChance;

  /// No description provided for @gachaSpaceShort.
  ///
  /// In en, this message translates to:
  /// **'Quick hits'**
  String get gachaSpaceShort;

  /// No description provided for @gachaSpaceLong.
  ///
  /// In en, this message translates to:
  /// **'Long journey'**
  String get gachaSpaceLong;

  /// No description provided for @gachaSpaceLossless.
  ///
  /// In en, this message translates to:
  /// **'Hi-Fi'**
  String get gachaSpaceLossless;

  /// No description provided for @gachaSpaceRecent.
  ///
  /// In en, this message translates to:
  /// **'Just added'**
  String get gachaSpaceRecent;

  /// No description provided for @gachaChanceThreeRandom.
  ///
  /// In en, this message translates to:
  /// **'Three random songs'**
  String get gachaChanceThreeRandom;

  /// No description provided for @gachaChanceRecent.
  ///
  /// In en, this message translates to:
  /// **'Three fresh additions'**
  String get gachaChanceRecent;

  /// No description provided for @gachaChanceAlbum.
  ///
  /// In en, this message translates to:
  /// **'A whole album'**
  String get gachaChanceAlbum;

  /// No description provided for @gachaChanceArtistTrio.
  ///
  /// In en, this message translates to:
  /// **'Three from one artist'**
  String get gachaChanceArtistTrio;

  /// No description provided for @gachaChanceRollAgain.
  ///
  /// In en, this message translates to:
  /// **'Lucky break: roll again'**
  String get gachaChanceRollAgain;

  /// No description provided for @blendSongsYt.
  ///
  /// In en, this message translates to:
  /// **'{count} songs • YouTube Music'**
  String blendSongsYt(int count);

  /// No description provided for @blendOnlineSongsRiflay.
  ///
  /// In en, this message translates to:
  /// **'{count} online songs • Riflay playlist'**
  String blendOnlineSongsRiflay(int count);

  /// No description provided for @blendYtPlaylist.
  ///
  /// In en, this message translates to:
  /// **'YouTube Music playlist'**
  String get blendYtPlaylist;

  /// No description provided for @blendAllOnlineSongs.
  ///
  /// In en, this message translates to:
  /// **'All online songs'**
  String get blendAllOnlineSongs;

  /// No description provided for @blendSongsLibrary.
  ///
  /// In en, this message translates to:
  /// **'{count} songs • Riflay library'**
  String blendSongsLibrary(int count);

  /// No description provided for @blendLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load playlist songs: {error}'**
  String blendLoadFailed(String error);

  /// No description provided for @blendEnterCodeFirst.
  ///
  /// In en, this message translates to:
  /// **'Enter your friend\'s Blend code first.'**
  String get blendEnterCodeFirst;

  /// No description provided for @blendQrInvalid.
  ///
  /// In en, this message translates to:
  /// **'This QR is not a Riflay Blend Playlist code.'**
  String get blendQrInvalid;

  /// No description provided for @blendPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Blend Playlist'**
  String get blendPlaylist;

  /// No description provided for @blendLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blend playlists with a code'**
  String get blendLibrarySubtitle;

  /// No description provided for @blendViaCode.
  ///
  /// In en, this message translates to:
  /// **'Blend Playlist with a code'**
  String get blendViaCode;

  /// No description provided for @blendIntro.
  ///
  /// In en, this message translates to:
  /// **'Share a code with a friend to swap playlists and mix them into one Blend.'**
  String get blendIntro;

  /// No description provided for @blendCreateCode.
  ///
  /// In en, this message translates to:
  /// **'Create code'**
  String get blendCreateCode;

  /// No description provided for @blendEnterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter code'**
  String get blendEnterCode;

  /// No description provided for @blendYourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get blendYourName;

  /// No description provided for @blendNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get blendNameHint;

  /// No description provided for @blendPickPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Choose playlists to share'**
  String get blendPickPlaylist;

  /// No description provided for @blendNoOnlineSongs.
  ///
  /// In en, this message translates to:
  /// **'No online (YouTube Music) songs in your library or playlists yet. Add online songs or sign in to YouTube Music first.'**
  String get blendNoOnlineSongs;

  /// No description provided for @blendPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing playlist…'**
  String get blendPreparing;

  /// No description provided for @blendCreateBlendCode.
  ///
  /// In en, this message translates to:
  /// **'Create Blend code'**
  String get blendCreateBlendCode;

  /// No description provided for @blendFriendCode.
  ///
  /// In en, this message translates to:
  /// **'Your friend\'s Blend code'**
  String get blendFriendCode;

  /// No description provided for @blendScanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan Blend QR'**
  String get blendScanQr;

  /// No description provided for @blendConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect & Blend'**
  String get blendConnect;

  /// No description provided for @blendShareCode.
  ///
  /// In en, this message translates to:
  /// **'Share Blend code'**
  String get blendShareCode;

  /// No description provided for @blendShareHint.
  ///
  /// In en, this message translates to:
  /// **'Ask your friend to open Blend Playlist, then enter this code or scan the QR below.'**
  String get blendShareHint;

  /// No description provided for @blendWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your friend to connect… (end-to-end encrypted)'**
  String get blendWaiting;

  /// No description provided for @blendCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Blend code copied to clipboard'**
  String get blendCodeCopied;

  /// No description provided for @blendCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get blendCopyCode;

  /// No description provided for @blendExchanging.
  ///
  /// In en, this message translates to:
  /// **'Swapping playlists with your friend…'**
  String get blendExchanging;

  /// No description provided for @blendConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the Blend code…'**
  String get blendConnecting;

  /// No description provided for @blendEncrypted.
  ///
  /// In en, this message translates to:
  /// **'All songs are sent encrypted with AES-256.'**
  String get blendEncrypted;

  /// No description provided for @blendTasteMatch.
  ///
  /// In en, this message translates to:
  /// **'{percent}% Taste Match'**
  String blendTasteMatch(int percent);

  /// No description provided for @blendSongCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Blend songs'**
  String blendSongCount(int count);

  /// No description provided for @blendSharedSongCount.
  ///
  /// In en, this message translates to:
  /// **'{count} songs in common'**
  String blendSharedSongCount(int count);

  /// No description provided for @blendSharedArtistCount.
  ///
  /// In en, this message translates to:
  /// **'{count} artists in common'**
  String blendSharedArtistCount(int count);

  /// No description provided for @blendPlay.
  ///
  /// In en, this message translates to:
  /// **'Play Blend'**
  String get blendPlay;

  /// No description provided for @blendSave.
  ///
  /// In en, this message translates to:
  /// **'Save Blend'**
  String get blendSave;

  /// No description provided for @blendNew.
  ///
  /// In en, this message translates to:
  /// **'New Blend'**
  String get blendNew;

  /// No description provided for @blendTabShared.
  ///
  /// In en, this message translates to:
  /// **'In common ({count})'**
  String blendTabShared(int count);

  /// No description provided for @blendModeSmart.
  ///
  /// In en, this message translates to:
  /// **'Smart Blend'**
  String get blendModeSmart;

  /// No description provided for @blendModeHarmony.
  ///
  /// In en, this message translates to:
  /// **'Shared taste'**
  String get blendModeHarmony;

  /// No description provided for @blendModeDiscovery.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get blendModeDiscovery;

  /// No description provided for @blendReshuffle.
  ///
  /// In en, this message translates to:
  /// **'Reshuffle the flow'**
  String get blendReshuffle;

  /// No description provided for @blendPartnerPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlist from {name} • {count} songs'**
  String blendPartnerPlaylist(String name, int count);

  /// No description provided for @blendSavePartner.
  ///
  /// In en, this message translates to:
  /// **'Save {name}\'s playlist'**
  String blendSavePartner(String name);

  /// No description provided for @blendSharedArtists.
  ///
  /// In en, this message translates to:
  /// **'Artists in common'**
  String get blendSharedArtists;

  /// No description provided for @blendSharedSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs in common'**
  String get blendSharedSongs;

  /// No description provided for @blendNoSharedSongs.
  ///
  /// In en, this message translates to:
  /// **'No exact song matches yet, but all your songs are already mixed in the Blend tab!'**
  String get blendNoSharedSongs;

  /// No description provided for @blendBoth.
  ///
  /// In en, this message translates to:
  /// **'Both of you'**
  String get blendBoth;

  /// No description provided for @blendMutualArtist.
  ///
  /// In en, this message translates to:
  /// **'Shared artist • {name}'**
  String blendMutualArtist(String name);

  /// No description provided for @blendFriend.
  ///
  /// In en, this message translates to:
  /// **'Friend'**
  String get blendFriend;

  /// No description provided for @blendYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get blendYou;

  /// No description provided for @blendTasteSource.
  ///
  /// In en, this message translates to:
  /// **'Your taste'**
  String get blendTasteSource;

  /// No description provided for @blendTasteSourceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count} songs you played most lately'**
  String blendTasteSourceSubtitle(int count);

  /// No description provided for @blendStory.
  ///
  /// In en, this message translates to:
  /// **'Story'**
  String get blendStory;

  /// No description provided for @blendStoryReady.
  ///
  /// In en, this message translates to:
  /// **'Your Blend is ready'**
  String get blendStoryReady;

  /// No description provided for @blendStoryMatch.
  ///
  /// In en, this message translates to:
  /// **'Your taste match'**
  String get blendStoryMatch;

  /// No description provided for @blendStorySong.
  ///
  /// In en, this message translates to:
  /// **'The song that brings you together'**
  String get blendStorySong;

  /// No description provided for @blendStoryArtists.
  ///
  /// In en, this message translates to:
  /// **'Artists you both love'**
  String get blendStoryArtists;

  /// No description provided for @blendStoryNoArtists.
  ///
  /// In en, this message translates to:
  /// **'No artists in common yet, so there\'s plenty to discover in each other\'s music.'**
  String get blendStoryNoArtists;

  /// No description provided for @blendUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Blend'**
  String get blendUpdate;

  /// No description provided for @blendUpdated.
  ///
  /// In en, this message translates to:
  /// **'Blend updated'**
  String get blendUpdated;

  /// No description provided for @blendSavedToast.
  ///
  /// In en, this message translates to:
  /// **'Blend saved in your Library'**
  String get blendSavedToast;

  /// No description provided for @blendDailyNote.
  ///
  /// In en, this message translates to:
  /// **'New songs every day. Sync to get {name}\'s latest.'**
  String blendDailyNote(String name);

  /// No description provided for @blendSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get blendSync;

  /// No description provided for @blendCopyToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Copy to playlist'**
  String get blendCopyToPlaylist;

  /// No description provided for @blendRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove Blend'**
  String get blendRemove;

  /// No description provided for @blendRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s songs in this Blend are only on this device. To get them back, you\'ll need to swap codes again.'**
  String blendRemoveBody(String name);

  /// No description provided for @blendSavedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blend • New songs every day'**
  String get blendSavedSubtitle;

  /// No description provided for @copyInviteLink.
  ///
  /// In en, this message translates to:
  /// **'Copy invite link'**
  String get copyInviteLink;

  /// No description provided for @codeInviteCopied.
  ///
  /// In en, this message translates to:
  /// **'Invite copied. Paste it in a chat with your friend.'**
  String get codeInviteCopied;

  /// No description provided for @listenInviteMessage.
  ///
  /// In en, this message translates to:
  /// **'Listen with me on Riflay: {link}'**
  String listenInviteMessage(String link);

  /// No description provided for @connectLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied. Open it on the phone or computer that will be the remote.'**
  String get connectLinkCopied;

  /// No description provided for @blendInviteMessage.
  ///
  /// In en, this message translates to:
  /// **'Let\'s make a Blend of our music on Riflay: {link}'**
  String blendInviteMessage(String link);

  /// No description provided for @blendAutoNote.
  ///
  /// In en, this message translates to:
  /// **'New songs every day. Updates itself with {name}\'s latest whenever you both open Riflay.'**
  String blendAutoNote(String name);

  /// No description provided for @blendGotLatest.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s latest songs are in your Blend'**
  String blendGotLatest(String name);

  /// No description provided for @blendErrNoOnline.
  ///
  /// In en, this message translates to:
  /// **'This playlist has no online (YouTube Music) songs to share yet.'**
  String get blendErrNoOnline;

  /// No description provided for @blendErrDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Connection lost while waiting for your friend.'**
  String get blendErrDisconnected;

  /// No description provided for @blendErrInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'Invalid Blend code. It must be 10 characters (e.g. ABCDE-FGHJK).'**
  String get blendErrInvalidCode;

  /// No description provided for @blendErrUnknownCode.
  ///
  /// In en, this message translates to:
  /// **'Blend code not recognized.'**
  String get blendErrUnknownCode;

  /// No description provided for @blendErrPickedNoOnline.
  ///
  /// In en, this message translates to:
  /// **'The playlist you picked has no online (YouTube Music) songs to blend yet.'**
  String get blendErrPickedNoOnline;

  /// No description provided for @blendErrNotFound.
  ///
  /// In en, this message translates to:
  /// **'Blend code not found, or your friend hasn\'t opened the waiting screen yet.'**
  String get blendErrNotFound;

  /// No description provided for @autoScale.
  ///
  /// In en, this message translates to:
  /// **'Scale with the window'**
  String get autoScale;

  /// No description provided for @autoScaleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything grows on a big or full-screen window, so it doesn\'t look tiny'**
  String get autoScaleSubtitle;

  /// No description provided for @kwAutoScale.
  ///
  /// In en, this message translates to:
  /// **'zoom, scale, full screen, big screen, size, adaptive'**
  String get kwAutoScale;

  /// No description provided for @cachedMusic.
  ///
  /// In en, this message translates to:
  /// **'Cached music'**
  String get cachedMusic;

  /// No description provided for @playOffline.
  ///
  /// In en, this message translates to:
  /// **'Play offline'**
  String get playOffline;

  /// No description provided for @onboardingReplayHint.
  ///
  /// In en, this message translates to:
  /// **'Replay the basic look tutorial and the hold/swipe gestures'**
  String get onboardingReplayHint;

  /// No description provided for @abxRunAnother.
  ///
  /// In en, this message translates to:
  /// **'Run another test'**
  String get abxRunAnother;

  /// No description provided for @grainTexture.
  ///
  /// In en, this message translates to:
  /// **'Grain texture'**
  String get grainTexture;

  /// No description provided for @coverGlassRails.
  ///
  /// In en, this message translates to:
  /// **'Cover glass (Rails mode)'**
  String get coverGlassRails;

  /// No description provided for @decreaseFontSize.
  ///
  /// In en, this message translates to:
  /// **'Decrease font size'**
  String get decreaseFontSize;

  /// No description provided for @increaseFontSize.
  ///
  /// In en, this message translates to:
  /// **'Increase font size'**
  String get increaseFontSize;

  /// No description provided for @tapTempo.
  ///
  /// In en, this message translates to:
  /// **'Tap tempo'**
  String get tapTempo;

  /// No description provided for @audioOutput.
  ///
  /// In en, this message translates to:
  /// **'Audio output'**
  String get audioOutput;

  /// No description provided for @connectPcAndThisDevice.
  ///
  /// In en, this message translates to:
  /// **'PC + This device'**
  String get connectPcAndThisDevice;

  /// No description provided for @discoverySaveCount.
  ///
  /// In en, this message translates to:
  /// **'Save {count}'**
  String discoverySaveCount(int count);

  /// No description provided for @discoverySaveAsPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Save {count} as playlist'**
  String discoverySaveAsPlaylist(int count);

  /// No description provided for @discoveryNewDeck.
  ///
  /// In en, this message translates to:
  /// **'New deck'**
  String get discoveryNewDeck;

  /// No description provided for @discoveryFamiliar.
  ///
  /// In en, this message translates to:
  /// **'Familiar'**
  String get discoveryFamiliar;

  /// No description provided for @discoveryBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get discoveryBalanced;

  /// No description provided for @discoveryExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get discoveryExplore;

  /// No description provided for @discoverySkipHint.
  ///
  /// In en, this message translates to:
  /// **'Skip (swipe left)'**
  String get discoverySkipHint;

  /// No description provided for @discoveryReplayChorus.
  ///
  /// In en, this message translates to:
  /// **'Replay chorus preview'**
  String get discoveryReplayChorus;

  /// No description provided for @discoveryLikeHint.
  ///
  /// In en, this message translates to:
  /// **'Like (swipe right)'**
  String get discoveryLikeHint;

  /// No description provided for @autoScanChosenOnly.
  ///
  /// In en, this message translates to:
  /// **'Auto scan only chosen folders'**
  String get autoScanChosenOnly;

  /// No description provided for @hideFolderRemove.
  ///
  /// In en, this message translates to:
  /// **'Hide folder & remove from library'**
  String get hideFolderRemove;

  /// No description provided for @activeDaysCount.
  ///
  /// In en, this message translates to:
  /// **'{count} active days'**
  String activeDaysCount(int count);

  /// No description provided for @heatmapLess.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get heatmapLess;

  /// No description provided for @heatmapMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get heatmapMore;

  /// No description provided for @gameEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get gameEnd;

  /// No description provided for @listenTogetherEnded.
  ///
  /// In en, this message translates to:
  /// **'The Listen Together session has ended.'**
  String get listenTogetherEnded;

  /// No description provided for @gameGuessTimePerStage.
  ///
  /// In en, this message translates to:
  /// **'Guess time per stage'**
  String get gameGuessTimePerStage;

  /// No description provided for @gameBackToRoom.
  ///
  /// In en, this message translates to:
  /// **'Back to room'**
  String get gameBackToRoom;

  /// No description provided for @gameGuessHint.
  ///
  /// In en, this message translates to:
  /// **'Type a title or artist (↑/↓ to pick, Enter)...'**
  String get gameGuessHint;

  /// No description provided for @autoScan.
  ///
  /// In en, this message translates to:
  /// **'Auto scan'**
  String get autoScan;

  /// No description provided for @chordSheetMetronome.
  ///
  /// In en, this message translates to:
  /// **'Chord sheet & metronome'**
  String get chordSheetMetronome;

  /// No description provided for @learnVocab.
  ///
  /// In en, this message translates to:
  /// **'Learn vocab (tap to translate)'**
  String get learnVocab;

  /// No description provided for @vocabFlashcards.
  ///
  /// In en, this message translates to:
  /// **'Vocab flashcards'**
  String get vocabFlashcards;

  /// No description provided for @guitar.
  ///
  /// In en, this message translates to:
  /// **'Guitar'**
  String get guitar;

  /// No description provided for @piano.
  ///
  /// In en, this message translates to:
  /// **'Piano'**
  String get piano;

  /// No description provided for @flashcards.
  ///
  /// In en, this message translates to:
  /// **'Flashcards'**
  String get flashcards;

  /// No description provided for @saveToFlashcards.
  ///
  /// In en, this message translates to:
  /// **'Save to Flashcards'**
  String get saveToFlashcards;

  /// No description provided for @jioSaavnHint.
  ///
  /// In en, this message translates to:
  /// **'Search and stream from JioSaavn (up to 320 kbps AAC)'**
  String get jioSaavnHint;

  /// No description provided for @smartSortQueue.
  ///
  /// In en, this message translates to:
  /// **'Smart sort queue'**
  String get smartSortQueue;

  /// No description provided for @sortEnergyUp.
  ///
  /// In en, this message translates to:
  /// **'Energy ramp up (Chill → Hype)'**
  String get sortEnergyUp;

  /// No description provided for @sortWindDown.
  ///
  /// In en, this message translates to:
  /// **'Wind down (Hype → Chill)'**
  String get sortWindDown;

  /// No description provided for @sortShortestFirst.
  ///
  /// In en, this message translates to:
  /// **'Shortest first'**
  String get sortShortestFirst;

  /// No description provided for @sortLongestFirst.
  ///
  /// In en, this message translates to:
  /// **'Longest first'**
  String get sortLongestFirst;

  /// No description provided for @queueSorted.
  ///
  /// In en, this message translates to:
  /// **'Queue sorted: {label}'**
  String queueSorted(String label);

  /// No description provided for @auddToken.
  ///
  /// In en, this message translates to:
  /// **'api.audd.io token'**
  String get auddToken;

  /// No description provided for @wrapReadySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Replay your month in music, story by story'**
  String get wrapReadySubtitle;

  /// No description provided for @suggestedSettings.
  ///
  /// In en, this message translates to:
  /// **'Suggested settings'**
  String get suggestedSettings;

  /// No description provided for @peqSubtitle.
  ///
  /// In en, this message translates to:
  /// **'10-band parametric EQ & preamp'**
  String get peqSubtitle;

  /// No description provided for @experimental.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get experimental;

  /// No description provided for @startup.
  ///
  /// In en, this message translates to:
  /// **'Startup'**
  String get startup;

  /// No description provided for @startOnStartup.
  ///
  /// In en, this message translates to:
  /// **'Start on startup'**
  String get startOnStartup;

  /// No description provided for @addCustomTagHint.
  ///
  /// In en, this message translates to:
  /// **'Add a custom tag (e.g. coding, rain)...'**
  String get addCustomTagHint;

  /// No description provided for @abxTitle.
  ///
  /// In en, this message translates to:
  /// **'Blind ABX Test'**
  String get abxTitle;

  /// No description provided for @abxSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Test lossless vs lossy (MP3/AAC/Opus) with a p-value'**
  String get abxSubtitle;

  /// No description provided for @playAgain.
  ///
  /// In en, this message translates to:
  /// **'Play again'**
  String get playAgain;

  /// No description provided for @wrapTopGenres.
  ///
  /// In en, this message translates to:
  /// **'Your top genres'**
  String get wrapTopGenres;

  /// No description provided for @wrapListeningAge.
  ///
  /// In en, this message translates to:
  /// **'Your listening age'**
  String get wrapListeningAge;

  /// No description provided for @wrapAudioAura.
  ///
  /// In en, this message translates to:
  /// **'Your audio aura'**
  String get wrapAudioAura;

  /// No description provided for @searchSongsOrArtists.
  ///
  /// In en, this message translates to:
  /// **'Search songs or artists...'**
  String get searchSongsOrArtists;

  /// No description provided for @exclusive.
  ///
  /// In en, this message translates to:
  /// **'Exclusive'**
  String get exclusive;

  /// No description provided for @aboutThisMusic.
  ///
  /// In en, this message translates to:
  /// **'About this music'**
  String get aboutThisMusic;

  /// No description provided for @posterMp4Unsupported.
  ///
  /// In en, this message translates to:
  /// **'MP4 video export isn\'t supported on this platform.'**
  String get posterMp4Unsupported;

  /// No description provided for @posterMp4Failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the MP4 video: {error}'**
  String posterMp4Failed(String error);

  /// No description provided for @posterAdjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get posterAdjust;

  /// No description provided for @posterLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get posterLive;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @zoomMode.
  ///
  /// In en, this message translates to:
  /// **'Zoom mode'**
  String get zoomMode;

  /// No description provided for @posterRotateHint.
  ///
  /// In en, this message translates to:
  /// **'Rotate (double-tap to reset)'**
  String get posterRotateHint;

  /// No description provided for @posterTiltHint.
  ///
  /// In en, this message translates to:
  /// **'3D tilt (drag X/Y, double-tap to reset)'**
  String get posterTiltHint;

  /// No description provided for @posterRemoveBacksound.
  ///
  /// In en, this message translates to:
  /// **'Remove background music'**
  String get posterRemoveBacksound;

  /// No description provided for @posterAudioClip.
  ///
  /// In en, this message translates to:
  /// **'Audio clip'**
  String get posterAudioClip;

  /// No description provided for @posterClipSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} sec'**
  String posterClipSeconds(int n);

  /// No description provided for @posterClipLength.
  ///
  /// In en, this message translates to:
  /// **'Clip length'**
  String get posterClipLength;

  /// No description provided for @posterClipDrag.
  ///
  /// In en, this message translates to:
  /// **'Drag the waveform to choose where the clip starts'**
  String get posterClipDrag;

  /// No description provided for @couldNotPostComment.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t post the comment: {error}'**
  String couldNotPostComment(String error);

  /// No description provided for @dislike.
  ///
  /// In en, this message translates to:
  /// **'Dislike'**
  String get dislike;

  /// No description provided for @postComment.
  ///
  /// In en, this message translates to:
  /// **'Post comment'**
  String get postComment;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Riflay'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Is this your first time using Riflay? We can set up the basic look and show you the key gestures in a moment.'**
  String get onboardingWelcomeBody;

  /// No description provided for @onboardingCustomizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Basic customization'**
  String get onboardingCustomizeTitle;

  /// No description provided for @onboardingCustomizeBody.
  ///
  /// In en, this message translates to:
  /// **'Every change shows live. You can adjust the rest any time in Settings.'**
  String get onboardingCustomizeBody;

  /// No description provided for @onboardingThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get onboardingThemeMode;

  /// No description provided for @onboardingCorners.
  ///
  /// In en, this message translates to:
  /// **'Card & cover corners'**
  String get onboardingCorners;

  /// No description provided for @onboardingGlass.
  ///
  /// In en, this message translates to:
  /// **'Frosted glass'**
  String get onboardingGlass;

  /// No description provided for @onboardingGlassHint.
  ///
  /// In en, this message translates to:
  /// **'Soft see-through panels that take the colour of the song\'s cover'**
  String get onboardingGlassHint;

  /// No description provided for @onboardingGesturesTitle.
  ///
  /// In en, this message translates to:
  /// **'Gestures & quick tips'**
  String get onboardingGesturesTitle;

  /// No description provided for @onboardingGesturesBody.
  ///
  /// In en, this message translates to:
  /// **'Riflay has lots of quick actions behind press-and-hold and swipes, so getting around feels instant.'**
  String get onboardingGesturesBody;

  /// No description provided for @onboardingHoldTry.
  ///
  /// In en, this message translates to:
  /// **'Try pressing & holding here'**
  String get onboardingHoldTry;

  /// No description provided for @onboardingHoldDone.
  ///
  /// In en, this message translates to:
  /// **'Nice! That\'s how you hold'**
  String get onboardingHoldDone;

  /// No description provided for @onboardingHoldHint.
  ///
  /// In en, this message translates to:
  /// **'Press & hold a song card, a playlist or Now Playing to open quick actions and switch player presets.'**
  String get onboardingHoldHint;

  /// No description provided for @onboardingSwipeTitle.
  ///
  /// In en, this message translates to:
  /// **'Swipe the mini player & bottom bar'**
  String get onboardingSwipeTitle;

  /// No description provided for @onboardingDesktopTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick search (Ctrl + K) & right-click'**
  String get onboardingDesktopTitle;

  /// No description provided for @onboardingDesktopHint.
  ///
  /// In en, this message translates to:
  /// **'Press Ctrl+K any time to find a song fast, and right-click a song to queue or download it.'**
  String get onboardingDesktopHint;

  /// No description provided for @onboardingMobileTitle.
  ///
  /// In en, this message translates to:
  /// **'Earbud controls & Car Mode'**
  String get onboardingMobileTitle;

  /// No description provided for @onboardingMobileHint.
  ///
  /// In en, this message translates to:
  /// **'Your earbuds\' play/next buttons work right away, and a full-screen Car Mode is there for driving.'**
  String get onboardingMobileHint;

  /// No description provided for @onboardingStart.
  ///
  /// In en, this message translates to:
  /// **'Start using Riflay'**
  String get onboardingStart;

  /// No description provided for @onboardingBackTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back!'**
  String get onboardingBackTitle;

  /// No description provided for @onboardingBackBody.
  ///
  /// In en, this message translates to:
  /// **'Restore your old settings or sign in first?'**
  String get onboardingBackBody;

  /// No description provided for @onboardingRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore backup'**
  String get onboardingRestore;

  /// No description provided for @onboardingSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to YouTube Music'**
  String get onboardingSignIn;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Go straight in'**
  String get onboardingSkip;

  /// No description provided for @onboardingFirstTime.
  ///
  /// In en, this message translates to:
  /// **'Yes, it\'s my first time'**
  String get onboardingFirstTime;

  /// No description provided for @onboardingFirstTimeHint.
  ///
  /// In en, this message translates to:
  /// **'Set a basic theme & try the hold / swipe gestures (±20 seconds)'**
  String get onboardingFirstTimeHint;

  /// No description provided for @onboardingReturning.
  ///
  /// In en, this message translates to:
  /// **'I\'ve used it before'**
  String get onboardingReturning;

  /// No description provided for @onboardingReturningHint.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup, sign in to YouTube Music, or go straight in'**
  String get onboardingReturningHint;

  /// No description provided for @onboardingToGestures.
  ///
  /// In en, this message translates to:
  /// **'On to gestures'**
  String get onboardingToGestures;

  /// No description provided for @onboardingGestureHint.
  ///
  /// In en, this message translates to:
  /// **'Swipe the mini player up for full screen, or swipe the bottom bar to glide between tabs.'**
  String get onboardingGestureHint;

  /// No description provided for @onboardingRestoreHint.
  ///
  /// In en, this message translates to:
  /// **'Restore playlists, history and every setting from a backup file'**
  String get onboardingRestoreHint;

  /// No description provided for @onboardingSyncHint.
  ///
  /// In en, this message translates to:
  /// **'Sync your Liked Songs, playlists and personal recommendations'**
  String get onboardingSyncHint;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @mediaPlayerPresets.
  ///
  /// In en, this message translates to:
  /// **'Media Player Presets'**
  String get mediaPlayerPresets;

  /// No description provided for @estimateWordSync.
  ///
  /// In en, this message translates to:
  /// **'Smooth word animation for line-synced lyrics'**
  String get estimateWordSync;

  /// No description provided for @estimateWordSyncSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Estimates word timing on line-synced LRC so lines glide smoothly into the next.'**
  String get estimateWordSyncSubtitle;

  /// No description provided for @kineticLyrics.
  ///
  /// In en, this message translates to:
  /// **'Kinetic motion'**
  String get kineticLyrics;

  /// No description provided for @kineticLyricsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Word-timed lyrics light up word by word; lines blur out upward as the next one rises in. Untimed lyrics stay still.'**
  String get kineticLyricsSubtitle;

  /// No description provided for @kineticLyricsNeedsTiming.
  ///
  /// In en, this message translates to:
  /// **'Needs timed lyrics'**
  String get kineticLyricsNeedsTiming;

  /// No description provided for @onboardingGuide.
  ///
  /// In en, this message translates to:
  /// **'Guide & first setup'**
  String get onboardingGuide;

  /// No description provided for @continuePlaying.
  ///
  /// In en, this message translates to:
  /// **'Continue Playing'**
  String get continuePlaying;

  /// No description provided for @heatmapTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap any day to see what you played'**
  String get heatmapTapHint;

  /// No description provided for @presetsTabAppTheme.
  ///
  /// In en, this message translates to:
  /// **'App & Theme'**
  String get presetsTabAppTheme;

  /// No description provided for @mediaPlayer.
  ///
  /// In en, this message translates to:
  /// **'Media Player'**
  String get mediaPlayer;

  /// No description provided for @mediaPlayerPresetActive.
  ///
  /// In en, this message translates to:
  /// **'Active: {name} (changes only the Now Playing look)'**
  String mediaPlayerPresetActive(String name);

  /// No description provided for @mediaPlayerPresetHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a Media Player (Now Playing) style without changing Home or the Tab Bar'**
  String get mediaPlayerPresetHint;

  /// No description provided for @stylesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 style} other{{count} styles}}'**
  String stylesCount(int count);

  /// No description provided for @grainTextureSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A fine film grain over solid and gradient backgrounds so they feel alive'**
  String get grainTextureSubtitle;

  /// No description provided for @coverGlassRailsOn.
  ///
  /// In en, this message translates to:
  /// **'On (Rails mode / see-through cover). Turn it off for a solid background'**
  String get coverGlassRailsOn;

  /// No description provided for @coverGlassRailsOff.
  ///
  /// In en, this message translates to:
  /// **'See-through cover background behind the panels'**
  String get coverGlassRailsOff;

  /// No description provided for @autoScanChosenOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Restrict Auto scan to the folders listed below instead of scanning the whole device'**
  String get autoScanChosenOnlySubtitle;

  /// No description provided for @startOnStartupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Launch {appName} automatically when you sign in to your computer'**
  String startOnStartupSubtitle(String appName);

  /// No description provided for @extensionsBadge.
  ///
  /// In en, this message translates to:
  /// **'Extensions'**
  String get extensionsBadge;

  /// No description provided for @connectPlayingOnBoth.
  ///
  /// In en, this message translates to:
  /// **'Playing on {host} and this device at the same time.'**
  String connectPlayingOnBoth(String host);

  /// No description provided for @connectHostOnlyPlays.
  ///
  /// In en, this message translates to:
  /// **'Only {host} plays audio (this device stays silent).'**
  String connectHostOnlyPlays(String host);

  /// No description provided for @connectHostOnly.
  ///
  /// In en, this message translates to:
  /// **'{host} only'**
  String connectHostOnly(String host);

  /// No description provided for @sortArtistAZ.
  ///
  /// In en, this message translates to:
  /// **'Artist A–Z'**
  String get sortArtistAZ;

  /// No description provided for @sortTitleAZ.
  ///
  /// In en, this message translates to:
  /// **'Title A–Z'**
  String get sortTitleAZ;

  /// No description provided for @folderUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get folderUp;

  /// No description provided for @foldersCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 folder} other{{count} folders}}'**
  String foldersCount(int count);

  /// No description provided for @dsIntegrated.
  ///
  /// In en, this message translates to:
  /// **'Integrated (EBU R128)'**
  String get dsIntegrated;

  /// No description provided for @dsLoudnessRange.
  ///
  /// In en, this message translates to:
  /// **'Loudness range'**
  String get dsLoudnessRange;

  /// No description provided for @dsMaxMomentary.
  ///
  /// In en, this message translates to:
  /// **'Max momentary'**
  String get dsMaxMomentary;

  /// No description provided for @dsMaxShortTerm.
  ///
  /// In en, this message translates to:
  /// **'Max short-term'**
  String get dsMaxShortTerm;

  /// No description provided for @dsTruePeakLabel.
  ///
  /// In en, this message translates to:
  /// **'True peak'**
  String get dsTruePeakLabel;

  /// No description provided for @dsSamplePeak.
  ///
  /// In en, this message translates to:
  /// **'Sample peak'**
  String get dsSamplePeak;

  /// No description provided for @dsValueAt.
  ///
  /// In en, this message translates to:
  /// **'{value} at {time}'**
  String dsValueAt(String value, String time);

  /// No description provided for @dsPeakToLoudness.
  ///
  /// In en, this message translates to:
  /// **'Peak to loudness (PLR)'**
  String get dsPeakToLoudness;

  /// No description provided for @dsSuggestedGain.
  ///
  /// In en, this message translates to:
  /// **'Suggested gain'**
  String get dsSuggestedGain;

  /// No description provided for @dsSuggestedGainValue.
  ///
  /// In en, this message translates to:
  /// **'{gain} dB to -18 LUFS'**
  String dsSuggestedGainValue(String gain);

  /// No description provided for @dsHotMaster.
  ///
  /// In en, this message translates to:
  /// **'Hot master: peaks between the samples go past 0 dBFS, so they can clip in the DAC or after volume and effects.'**
  String get dsHotMaster;

  /// No description provided for @dsDynamics.
  ///
  /// In en, this message translates to:
  /// **'Dynamics'**
  String get dsDynamics;

  /// No description provided for @dsCrestFactor.
  ///
  /// In en, this message translates to:
  /// **'Crest factor'**
  String get dsCrestFactor;

  /// No description provided for @dsClipping.
  ///
  /// In en, this message translates to:
  /// **'Clipping'**
  String get dsClipping;

  /// No description provided for @dsClippedRuns.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None} =1{1 clipped run} other{{count} clipped runs}}'**
  String dsClippedRuns(int count);

  /// No description provided for @dsInterSampleOvers.
  ///
  /// In en, this message translates to:
  /// **'Inter-sample overs'**
  String get dsInterSampleOvers;

  /// No description provided for @dsInterSampleOversValue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None} =1{1 point} other{{count} points}}'**
  String dsInterSampleOversValue(int count);

  /// No description provided for @dsDcOffset.
  ///
  /// In en, this message translates to:
  /// **'DC offset'**
  String get dsDcOffset;

  /// No description provided for @dsChannelLeft.
  ///
  /// In en, this message translates to:
  /// **'Left channel'**
  String get dsChannelLeft;

  /// No description provided for @dsChannelRight.
  ///
  /// In en, this message translates to:
  /// **'Right channel'**
  String get dsChannelRight;

  /// No description provided for @dsChannelN.
  ///
  /// In en, this message translates to:
  /// **'Channel {n}'**
  String dsChannelN(int n);

  /// No description provided for @dsStereoImage.
  ///
  /// In en, this message translates to:
  /// **'Stereo image'**
  String get dsStereoImage;

  /// No description provided for @dsCorrelation.
  ///
  /// In en, this message translates to:
  /// **'Phase correlation'**
  String get dsCorrelation;

  /// No description provided for @dsStereoNarrow.
  ///
  /// In en, this message translates to:
  /// **'nearly mono'**
  String get dsStereoNarrow;

  /// No description provided for @dsStereoWide.
  ///
  /// In en, this message translates to:
  /// **'wide and safe on one speaker'**
  String get dsStereoWide;

  /// No description provided for @dsStereoVeryWide.
  ///
  /// In en, this message translates to:
  /// **'very wide, thinner on one speaker'**
  String get dsStereoVeryWide;

  /// No description provided for @dsStereoOutOfPhase.
  ///
  /// In en, this message translates to:
  /// **'out of phase, cancels on one speaker'**
  String get dsStereoOutOfPhase;

  /// No description provided for @dsBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get dsBalance;

  /// No description provided for @dsBalanceCentered.
  ///
  /// In en, this message translates to:
  /// **'Centered'**
  String get dsBalanceCentered;

  /// No description provided for @dsSideVsMid.
  ///
  /// In en, this message translates to:
  /// **'Side vs mid'**
  String get dsSideVsMid;

  /// No description provided for @dsOutOfPhase.
  ///
  /// In en, this message translates to:
  /// **'Out of phase'**
  String get dsOutOfPhase;

  /// No description provided for @dsToneBalance.
  ///
  /// In en, this message translates to:
  /// **'Tone balance'**
  String get dsToneBalance;

  /// No description provided for @dsBandSub.
  ///
  /// In en, this message translates to:
  /// **'Sub (20–60 Hz)'**
  String get dsBandSub;

  /// No description provided for @dsBandBass.
  ///
  /// In en, this message translates to:
  /// **'Bass (60–250 Hz)'**
  String get dsBandBass;

  /// No description provided for @dsBandLowMids.
  ///
  /// In en, this message translates to:
  /// **'Low mids (250 Hz–2 kHz)'**
  String get dsBandLowMids;

  /// No description provided for @dsBandHighMids.
  ///
  /// In en, this message translates to:
  /// **'High mids (2–6 kHz)'**
  String get dsBandHighMids;

  /// No description provided for @dsBandHighs.
  ///
  /// In en, this message translates to:
  /// **'Highs (6 kHz and up)'**
  String get dsBandHighs;

  /// No description provided for @dsPeakHold.
  ///
  /// In en, this message translates to:
  /// **'Peak hold'**
  String get dsPeakHold;

  /// No description provided for @dsAverage.
  ///
  /// In en, this message translates to:
  /// **'Average'**
  String get dsAverage;

  /// No description provided for @dsLoudnessOverTime.
  ///
  /// In en, this message translates to:
  /// **'Short-term loudness over the song'**
  String get dsLoudnessOverTime;

  /// No description provided for @karaokeNeedsCache.
  ///
  /// In en, this message translates to:
  /// **'Karaoke needs the whole song on this device. Download it, or play it until it\'s fully cached, then turn Karaoke on.'**
  String get karaokeNeedsCache;

  /// No description provided for @youtubeVideoMode.
  ///
  /// In en, this message translates to:
  /// **'YouTube video mode'**
  String get youtubeVideoMode;

  /// No description provided for @youtubeVideoModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Home shows YouTube videos to watch instead of music, and the Lyrics button opens the video.'**
  String get youtubeVideoModeSubtitle;

  /// No description provided for @videoHomeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Watch or search for a video, and videos like it show up here.'**
  String get videoHomeEmpty;

  /// No description provided for @videoMoreLike.
  ///
  /// In en, this message translates to:
  /// **'More like {title}'**
  String videoMoreLike(String title);

  /// No description provided for @aboutThisVideo.
  ///
  /// In en, this message translates to:
  /// **'About this video'**
  String get aboutThisVideo;

  /// No description provided for @subscribe.
  ///
  /// In en, this message translates to:
  /// **'Subscribe'**
  String get subscribe;

  /// No description provided for @subscribed.
  ///
  /// In en, this message translates to:
  /// **'Subscribed'**
  String get subscribed;

  /// No description provided for @membersOnly.
  ///
  /// In en, this message translates to:
  /// **'Members only'**
  String get membersOnly;

  /// No description provided for @videoViews.
  ///
  /// In en, this message translates to:
  /// **'{count} views'**
  String videoViews(String count);

  /// No description provided for @videoCommentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get videoCommentsTitle;

  /// No description provided for @videoCommentsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Comments'**
  String videoCommentsCount(int count);

  /// No description provided for @like.
  ///
  /// In en, this message translates to:
  /// **'Like'**
  String get like;

  /// No description provided for @videoNoComments.
  ///
  /// In en, this message translates to:
  /// **'No comments yet.'**
  String get videoNoComments;

  /// No description provided for @videoAddComment.
  ///
  /// In en, this message translates to:
  /// **'Add a comment…'**
  String get videoAddComment;

  /// No description provided for @videoChannelEmpty.
  ///
  /// In en, this message translates to:
  /// **'No videos on this channel'**
  String get videoChannelEmpty;

  /// No description provided for @liveNow.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveNow;

  /// No description provided for @liveChat.
  ///
  /// In en, this message translates to:
  /// **'Live chat'**
  String get liveChat;

  /// No description provided for @liveChatEmpty.
  ///
  /// In en, this message translates to:
  /// **'Messages will show up here.'**
  String get liveChatEmpty;

  /// No description provided for @liveChatSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get liveChatSend;

  /// No description provided for @liveChatHint.
  ///
  /// In en, this message translates to:
  /// **'Chat…'**
  String get liveChatHint;

  /// No description provided for @liveChatSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to YouTube to chat.'**
  String get liveChatSignIn;

  /// No description provided for @liveChatClosed.
  ///
  /// In en, this message translates to:
  /// **'You can\'t write in this chat.'**
  String get liveChatClosed;

  /// No description provided for @liveChatSendFailed.
  ///
  /// In en, this message translates to:
  /// **'The message wasn\'t sent. Try again.'**
  String get liveChatSendFailed;

  /// No description provided for @videoRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get videoRecommended;

  /// No description provided for @video.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get video;

  /// No description provided for @hideVideo.
  ///
  /// In en, this message translates to:
  /// **'Hide video'**
  String get hideVideo;

  /// No description provided for @notificationsOff.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off, so alarms can\'t show Stop or Snooze and downloads can\'t show their progress.'**
  String get notificationsOff;

  /// No description provided for @notificationsTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get notificationsTurnOn;

  /// No description provided for @lyricsFromAnotherSong.
  ///
  /// In en, this message translates to:
  /// **'Lyrics from another song'**
  String get lyricsFromAnotherSong;

  /// No description provided for @lyricsFromAnotherSongHint.
  ///
  /// In en, this message translates to:
  /// **'When this song\'s lyrics are wrong or missing, as on a cover, use the lyrics of the song it sings. They stay with this song.'**
  String get lyricsFromAnotherSongHint;

  /// No description provided for @searchTitleOrArtist.
  ///
  /// In en, this message translates to:
  /// **'Search a title or artist'**
  String get searchTitleOrArtist;

  /// No description provided for @suggestedForThisSong.
  ///
  /// In en, this message translates to:
  /// **'Suggested for this song'**
  String get suggestedForThisSong;

  /// No description provided for @noSongsFound.
  ///
  /// In en, this message translates to:
  /// **'No songs found. Try other words.'**
  String get noSongsFound;

  /// No description provided for @useTheseLyrics.
  ///
  /// In en, this message translates to:
  /// **'Use these lyrics'**
  String get useTheseLyrics;

  /// No description provided for @lyricsFromAnotherSongInUse.
  ///
  /// In en, this message translates to:
  /// **'These lyrics now play with this song'**
  String get lyricsFromAnotherSongInUse;

  /// No description provided for @backToAutoLyrics.
  ///
  /// In en, this message translates to:
  /// **'Back to the found lyrics'**
  String get backToAutoLyrics;

  /// No description provided for @offlinePrep.
  ///
  /// In en, this message translates to:
  /// **'Get ready for offline on Wi-Fi'**
  String get offlinePrep;

  /// No description provided for @offlinePrepHint.
  ///
  /// In en, this message translates to:
  /// **'Your next alarm\'s songs and the ones you play most are kept whole, so they play with no internet.'**
  String get offlinePrepHint;

  /// No description provided for @dataUsageThisMonth.
  ///
  /// In en, this message translates to:
  /// **'Data used this month'**
  String get dataUsageThisMonth;

  /// No description provided for @dataUsageLine.
  ///
  /// In en, this message translates to:
  /// **'Mobile data {cellular} · Wi-Fi {wifi} · saved {saved} by songs on this device'**
  String dataUsageLine(String cellular, String wifi, String saved);

  /// No description provided for @musicAlarmChallenge.
  ///
  /// In en, this message translates to:
  /// **'Solve sums to stop'**
  String get musicAlarmChallenge;

  /// No description provided for @musicAlarmChallengeHint.
  ///
  /// In en, this message translates to:
  /// **'Stop asks for two sums, and the notification has no Stop. Snooze stays one tap.'**
  String get musicAlarmChallengeHint;

  /// No description provided for @musicAlarmSolve.
  ///
  /// In en, this message translates to:
  /// **'Sum {n} of 2'**
  String musicAlarmSolve(int n);

  /// No description provided for @musicAlarmWrong.
  ///
  /// In en, this message translates to:
  /// **'Not quite. Try another.'**
  String get musicAlarmWrong;

  /// No description provided for @shareQueue.
  ///
  /// In en, this message translates to:
  /// **'Share the queue'**
  String get shareQueue;

  /// No description provided for @shareQueueCopied.
  ///
  /// In en, this message translates to:
  /// **'Link to {count} songs copied'**
  String shareQueueCopied(int count);

  /// No description provided for @playbackProblems.
  ///
  /// In en, this message translates to:
  /// **'Playback problems'**
  String get playbackProblems;

  /// No description provided for @playbackProblemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None this session} =1{1 this session} other{{count} this session}}'**
  String playbackProblemsCount(int count);

  /// No description provided for @playbackProblemsNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing stalled since the app opened.'**
  String get playbackProblemsNone;

  /// No description provided for @problemLinkRefused.
  ///
  /// In en, this message translates to:
  /// **'YouTube refused the link; a new one was used'**
  String get problemLinkRefused;

  /// No description provided for @problemServerBusy.
  ///
  /// In en, this message translates to:
  /// **'YouTube\'s server was busy'**
  String get problemServerBusy;

  /// No description provided for @problemNoData.
  ///
  /// In en, this message translates to:
  /// **'The connection sent nothing for a while'**
  String get problemNoData;

  /// No description provided for @problemRetried.
  ///
  /// In en, this message translates to:
  /// **'The song failed and was tried again'**
  String get problemRetried;

  /// No description provided for @problemReopened.
  ///
  /// In en, this message translates to:
  /// **'Stuck loading; Play opened it again'**
  String get problemReopened;

  /// No description provided for @problemGaveUp.
  ///
  /// In en, this message translates to:
  /// **'Every try failed; the song was skipped'**
  String get problemGaveUp;

  /// No description provided for @onThisDay.
  ///
  /// In en, this message translates to:
  /// **'On this day'**
  String get onThisDay;

  /// No description provided for @voiceSearchSay.
  ///
  /// In en, this message translates to:
  /// **'Say it'**
  String get voiceSearchSay;

  /// No description provided for @voiceSearchListening.
  ///
  /// In en, this message translates to:
  /// **'Say a song or an artist…'**
  String get voiceSearchListening;

  /// No description provided for @voiceSearchNotHeard.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t hear that, try again.'**
  String get voiceSearchNotHeard;

  /// No description provided for @privateSession.
  ///
  /// In en, this message translates to:
  /// **'Private session'**
  String get privateSession;

  /// No description provided for @privateSessionHint.
  ///
  /// In en, this message translates to:
  /// **'Until Riflay closes, songs aren\'t kept in your history or sent to Last.fm, ListenBrainz, YouTube Music or Spotify.'**
  String get privateSessionHint;

  /// No description provided for @songNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get songNotes;

  /// No description provided for @songNotesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Write a note at a moment of this song. Tap it later to jump back there.'**
  String get songNotesEmpty;

  /// No description provided for @songNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Your note'**
  String get songNoteHint;

  /// No description provided for @songNoteAddAt.
  ///
  /// In en, this message translates to:
  /// **'Add at {time}'**
  String songNoteAddAt(String time);

  /// No description provided for @hearingDose.
  ///
  /// In en, this message translates to:
  /// **'Hearing safety'**
  String get hearingDose;

  /// No description provided for @hearingDoseLine.
  ///
  /// In en, this message translates to:
  /// **'{percent}% of a safe week on headphones (estimated from the volume)'**
  String hearingDoseLine(int percent);

  /// No description provided for @hearingDoseWarning.
  ///
  /// In en, this message translates to:
  /// **'You\'ve had a safe week\'s worth of sound on headphones. Turning it down helps your ears.'**
  String get hearingDoseWarning;

  /// No description provided for @syncLyricsTitle.
  ///
  /// In en, this message translates to:
  /// **'Time lyrics by tapping'**
  String get syncLyricsTitle;

  /// No description provided for @syncLyricsHint.
  ///
  /// In en, this message translates to:
  /// **'Play the song and tap as each highlighted line starts. Undo goes back one line.'**
  String get syncLyricsHint;

  /// No description provided for @syncLyricsTap.
  ///
  /// In en, this message translates to:
  /// **'Tap: this line starts'**
  String get syncLyricsTap;

  /// No description provided for @syncLyricsDone.
  ///
  /// In en, this message translates to:
  /// **'Every line is timed'**
  String get syncLyricsDone;

  /// No description provided for @cacheCellularSongs.
  ///
  /// In en, this message translates to:
  /// **'On mobile data'**
  String get cacheCellularSongs;

  /// No description provided for @cacheCellularSongsHint.
  ///
  /// In en, this message translates to:
  /// **'Songs fetched ahead on mobile data. Nothing is kept afterwards; Wi-Fi does the rest.'**
  String get cacheCellularSongsHint;

  /// No description provided for @cacheThisSongOnly.
  ///
  /// In en, this message translates to:
  /// **'This song only'**
  String get cacheThisSongOnly;

  /// No description provided for @cacheThisAndNext.
  ///
  /// In en, this message translates to:
  /// **'This and the next'**
  String get cacheThisAndNext;

  /// No description provided for @cacheMinFree.
  ///
  /// In en, this message translates to:
  /// **'Keep free on the phone'**
  String get cacheMinFree;

  /// No description provided for @cacheMinFreeHint.
  ///
  /// In en, this message translates to:
  /// **'Below this, Riflay stops keeping songs and lets the oldest kept ones go.'**
  String get cacheMinFreeHint;

  /// No description provided for @cacheFreeNow.
  ///
  /// In en, this message translates to:
  /// **'Free now: {size}'**
  String cacheFreeNow(String size);

  /// No description provided for @musicCacheWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Songs are kept whole on Wi-Fi only.'**
  String get musicCacheWifiOnly;

  /// No description provided for @whatsNewLyricCode.
  ///
  /// In en, this message translates to:
  /// **'Lyric code: the song\'s lyrics written as lines of code, from the Lyrics page\'s menu.'**
  String get whatsNewLyricCode;

  /// No description provided for @whatsNewWheel.
  ///
  /// In en, this message translates to:
  /// **'On computers, every list and dialog now glides with the mouse wheel.'**
  String get whatsNewWheel;

  /// No description provided for @whatsNewLinux.
  ///
  /// In en, this message translates to:
  /// **'On Linux: crashes while playing and when closing are fixed, and the splash floats without a frame on Hyprland.'**
  String get whatsNewLinux;

  /// No description provided for @whatsNewWeakSignal.
  ///
  /// In en, this message translates to:
  /// **'Songs start sooner on a weak mobile signal.'**
  String get whatsNewWeakSignal;

  /// No description provided for @cacheExpiry.
  ///
  /// In en, this message translates to:
  /// **'Delete songs not played for'**
  String get cacheExpiry;

  /// No description provided for @cacheExpiryHint.
  ///
  /// In en, this message translates to:
  /// **'Counted from the last play, so songs you play often stay.'**
  String get cacheExpiryHint;

  /// No description provided for @cacheNoLimit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get cacheNoLimit;

  /// No description provided for @cacheDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String cacheDays(int count);

  /// No description provided for @keptSongs.
  ///
  /// In en, this message translates to:
  /// **'Kept songs'**
  String get keptSongs;

  /// No description provided for @keptSongsLine.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 song} other{{count} songs}} · {size}'**
  String keptSongsLine(int count, String size);

  /// No description provided for @keptSongsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No songs kept yet.'**
  String get keptSongsEmpty;

  /// No description provided for @keptExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'Goes in {time}'**
  String keptExpiresIn(String time);

  /// No description provided for @keptNoExpiry.
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t expire'**
  String get keptNoExpiry;

  /// No description provided for @keptDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get keptDeleteAll;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'id', 'ja'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'id':
      return AppLocalizationsId();
    case 'ja':
      return AppLocalizationsJa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
