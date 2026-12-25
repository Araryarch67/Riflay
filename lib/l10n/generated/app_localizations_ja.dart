// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get temporaryRadio => '一時的なラジオプレイリスト';

  @override
  String get showHomeToolbar => 'ホームのツールバーを表示';

  @override
  String get manageLibrary => 'ライブラリを管理';

  @override
  String get lyricsDesktopBackground => 'デスクトップの歌詞背景';

  @override
  String get lyricsDesktopBackgroundHint => 'デスクトップの歌詞画面に、ぼかしたアルバムアートまたは単色を使用します';

  @override
  String get lyricsBackgroundColor => '単色';

  @override
  String get lyricsBackgroundCover => 'ぼかしたアルバムアート';

  @override
  String get desktopSidebarStyle => 'デスクトップのサイドバー';

  @override
  String get desktopSidebarStyleHint => 'ライブラリ一覧またはアイコンのショートカットバーを表示します';

  @override
  String get desktopSidebarLibrary => 'ライブラリ一覧';

  @override
  String get desktopSidebarShortcuts => 'ショートカットバー';

  @override
  String get desktopLayout => 'レイアウト';

  @override
  String get desktopLayoutHint => 'ホームと検索、デスクトップではサイドバーとプレーヤーバーもまとめて設定します。個別の変更も下でできます';

  @override
  String get desktopLayoutRail => 'レール';

  @override
  String get fullHeightRail => '全高のレール';

  @override
  String get fullHeightRailHint => 'ショートカットバーをプレーヤーバーの横まで伸ばします';

  @override
  String get greetingChip => 'あいさつのチップ';

  @override
  String get greetingChipHint => 'ホームのあいさつを時間帯のアイコン付きで小さく表示します';

  @override
  String get sectionIcons => 'セクションのアイコン';

  @override
  String get sectionIconsHint => 'ホームの各棚のタイトルの前にアイコンを表示します';

  @override
  String get detailedQuickAccess => '詳しいクイックアクセス';

  @override
  String get detailedQuickAccessHint => '3列で、各タイルにサブタイトルとメニューを表示します';

  @override
  String get centeredSearch => '中央の検索';

  @override
  String get centeredSearchHint => '検索ボックスと結果をページの中央に表示します';

  @override
  String get openItem => '開く';

  @override
  String get coverGlass => 'カバーの上のガラス';

  @override
  String get coverGlassHint => 'パネルが再生中の曲のぼかしたカバーの上のガラスになります（再生前はランダムなカバー）';

  @override
  String get glassBackground => '背景';

  @override
  String get glassBackgroundHint => 'ガラスの後ろに表示するもの';

  @override
  String get glassBackgroundPlaying => '再生中のカバー';

  @override
  String get glassBackgroundRandom => 'ランダムなカバー';

  @override
  String get glassBackgroundImage => '自分の画像';

  @override
  String get glassChooseImage => '画像を選択';

  @override
  String get glassBlur => '背景をぼかす';

  @override
  String get glassBlurHint => 'オフにするとくっきり表示します';

  @override
  String get setupLookTitle => '見た目を選ぶ';

  @override
  String get setupLookIntro => 'レイアウトとプレーヤーのスタイルを選んでください。あとで設定から変更できます。';

  @override
  String get setupLayoutClassicNote => 'ページの横にライブラリ、上に検索ボックス';

  @override
  String get setupLayoutRailNote => '細いアイコンバー、中央の検索、コンパクトなプレーヤー';

  @override
  String get playerStyle => 'プレーヤー';

  @override
  String get layoutLabel => 'レイアウト';

  @override
  String get podcasts => 'ポッドキャスト';

  @override
  String get podcastShows => '番組';

  @override
  String get olderEpisodes => '以前のエピソードを読み込む';

  @override
  String get podcastEpisodes => 'エピソード';

  @override
  String get styles => 'スタイル';

  @override
  String get setStyle => '設定';

  @override
  String get expandLibrary => 'ライブラリを展開';

  @override
  String get restoreLibrarySidebar => 'ライブラリのサイドバーに戻る';

  @override
  String get searchYourLibrary => 'ライブラリを検索';

  @override
  String get noLibraryMatches => 'ライブラリに一致する項目がありません';

  @override
  String get homeStyle => 'ホームのレイアウト';

  @override
  String get homeStyleClassic => 'クラシック';

  @override
  String get homeStyleCarousel => 'アートワークカルーセル';

  @override
  String get customizeHome => 'ホームをカスタマイズ';

  @override
  String get speedDial => 'クイックアクセス';

  @override
  String get dailyMix => 'デイリーミックス';

  @override
  String get dailyMixDescription => '最近聴いた曲と同じアーティストのほかの曲';

  @override
  String get madeForYou => 'あなたへのおすすめ';

  @override
  String artistMix(String artist) {
    return '$artist ミックス';
  }

  @override
  String artistMixDescription(String artist) {
    return '$artistと一緒によく聴く曲';
  }

  @override
  String get discoveryMix => 'ディスカバリーミックス';

  @override
  String get discoveryMixDescription => '最近聴いていないアーティスト';

  @override
  String get artistMusicVideos => 'ミュージックビデオ';

  @override
  String get artistSoloSongs => 'シングル';

  @override
  String get artistCollaborations => 'コラボ曲';

  @override
  String get audioSource => '音声ソース';

  @override
  String get audioSourceHint => 'この曲の音声を選択します。カバー、歌詞、動画はYouTube Musicのままです。選択は保存されます。';

  @override
  String get audioSourceAutomatic => '自動（Smart Merge）';

  @override
  String get audioSourceSearch => 'ライブラリの音源を検索…';

  @override
  String get audioSourceSearchMonochrome => 'Monochromeで検索';

  @override
  String get audioSourceEmpty => '音源が見つかりません。別の曲名やアーティスト名でお試しください。';

  @override
  String get audioSourceFailed => '音声を切り替えられませんでした。ソースを確認して再試行してください。';

  @override
  String get betaFeatures => 'ベータ機能';

  @override
  String get betaFeaturesSummary => '実験的な機能。初期設定ではオフ';

  @override
  String get betaAudioVisualizerBody => '実験的な機能です。端末によってはオーディオのバーやエフェクトが表示されない場合があります。初期設定ではオフです。';

  @override
  String get musicFolderAlreadyAdded => 'このフォルダはすでにライブラリに追加されています。';

  @override
  String get language => '言語';

  @override
  String get languageSubtitle => 'Riflay の画面の言語';

  @override
  String get languageSystem => '端末の言語';

  @override
  String get navHome => 'ホーム';

  @override
  String get navLibrary => 'ライブラリ';

  @override
  String get navSearch => '検索';

  @override
  String get navDownloads => 'ダウンロード';

  @override
  String get navSettings => '設定';

  @override
  String get yourLibrary => 'ライブラリ';

  @override
  String get more => 'その他';

  @override
  String get groupSound => 'サウンド';

  @override
  String get groupSoundSummary => '再生、音響効果（DSP）、出力と音質';

  @override
  String get groupLook => '見た目と操作感';

  @override
  String get groupLookSummary => 'テーマ、言語と文字、再生画面、歌詞、ページ';

  @override
  String get groupLibrary => 'ライブラリとダウンロード';

  @override
  String get groupLibrarySummary => '音楽フォルダ、ダウンロード、再生履歴、バックアップ';

  @override
  String get groupAccounts => 'アカウントとサービス';

  @override
  String get groupAccountsSummary => 'YouTube Music、Spotify、Last.fm、Discord、拡張機能';

  @override
  String get topicPlayback => '再生';

  @override
  String get topicPlaybackSummary => '似た曲の自動再生や曲の切り替え方を設定';

  @override
  String get topicDsp => '音の調整';

  @override
  String get topicDspSummary => '低音や高音、曲ごとの音量、音の広がりを調整';

  @override
  String get topicOutput => '出力と音質';

  @override
  String get topicOutputSummary => '音を出す機器と、音の送り方を設定';

  @override
  String get topicAppearance => 'テーマと色';

  @override
  String get topicAppearanceSummary => 'テーマ、モード、アクセントカラー、ジャケットの色、すりガラス';

  @override
  String get topicLayout => 'ページとナビゲーション';

  @override
  String get topicLayoutSummary => 'ホームの内容やボタン、一覧、アニメーションを設定';

  @override
  String get topicLibrary => 'ライブラリ';

  @override
  String get topicLibrarySummary => '音楽フォルダを最新に保つ、重複した曲を探す';

  @override
  String get topicDownloads => 'ダウンロード';

  @override
  String get topicDownloadsSummary => '形式、音質、曲の保存先';

  @override
  String get topicHistory => '再生履歴と Wrap';

  @override
  String get topicHistorySummary => '統計のもとになる履歴。この端末だけに保存';

  @override
  String get topicBackup => 'バックアップと復元';

  @override
  String get topicBackupSummary => '設定、プレイリスト、履歴をまとめてひとつのファイルに';

  @override
  String get topicAccount => 'YouTube Music アカウント';

  @override
  String get topicAccountSummary => 'Google でログイン';

  @override
  String get topicSpotify => 'Spotify';

  @override
  String get topicSpotifySummary => 'プレイリスト、お気に入りの曲、アルバムを持ってくる';

  @override
  String get topicScrobbling => 'Last.fm と ListenBrainz';

  @override
  String get topicScrobblingSummary => '聴いた曲をそっちのプロフィールに記録する';

  @override
  String get topicIntegrations => 'Discord';

  @override
  String get topicIntegrationsSummary => '聴いてる曲を Discord に表示';

  @override
  String get topicLyricsServices => '歌詞サービス';

  @override
  String get topicPlaybackSummaryWeb => '自動再生';

  @override
  String get topicIntegrationsSummaryWeb => '単語ごとの歌詞に使う Better Lyrics のキー';

  @override
  String get settingsPower => 'パフォーマンスと電源';

  @override
  String get listenTogether => '一緒に聴く';

  @override
  String get keyboardShortcuts => 'キーボードショートカット';

  @override
  String get about => 'Riflay について';

  @override
  String get sectionPlayer => 'プレイヤー';

  @override
  String get queue => 'キュー';

  @override
  String get lyrics => '歌詞';

  @override
  String get closePlayer => 'プレイヤーを閉じる';

  @override
  String get sectionSong => '曲';

  @override
  String get share => '共有';

  @override
  String get addToPlaylist => 'プレイリストに追加';

  @override
  String get downloaded => 'ダウンロード済み';

  @override
  String get stopDownload => 'ダウンロードを止める';

  @override
  String get download => 'ダウンロード';

  @override
  String get playsOffline => 'オフラインで聴ける';

  @override
  String get downloading => 'ダウンロード中…';

  @override
  String get sectionListen => '聴く';

  @override
  String get sleepTimer => 'スリープタイマー';

  @override
  String get notchSleepAfterSong => 'この曲のあとで停止';

  @override
  String notchSleepAfterSongs(int count) {
    return '$count曲のあとで停止';
  }

  @override
  String notchSleepIn(String time) {
    return '$time後に停止';
  }

  @override
  String get playOnDevice => 'ほかのデバイスで再生';

  @override
  String playingOn(Object device) {
    return '$device で再生中';
  }

  @override
  String get sectionSound => 'サウンド';

  @override
  String get equalizer => 'イコライザー';

  @override
  String get signalPath => '信号経路';

  @override
  String get detailStats => '詳細な統計';

  @override
  String get playNext => '次に再生';

  @override
  String get addToQueue => 'キューに追加';

  @override
  String get goToArtist => 'アーティストへ';

  @override
  String get goToAlbum => 'アルバムへ';

  @override
  String get removeFromThisPlaylist => 'このプレイリストから外す';

  @override
  String get addToLiked => 'お気に入りに追加';

  @override
  String get removeFromLiked => 'お気に入りから外す';

  @override
  String get startRadio => 'ラジオを開始';

  @override
  String radioFrom(String title) {
    return '$title のラジオ';
  }

  @override
  String get downloadForOffline => 'オフライン用にダウンロード';

  @override
  String get downloadAs => '形式を選んでダウンロード…';

  @override
  String get downloadWithMv => 'MV 付きでダウンロード';

  @override
  String get saveToDevice => '端末に保存';

  @override
  String savingToDevice(Object title) {
    return '$title をブラウザでダウンロード中';
  }

  @override
  String get edit => '編集';

  @override
  String get editInfo => '情報を編集';

  @override
  String get removeFromLibrary => 'ライブラリから外す';

  @override
  String get deleteDownload => 'ダウンロードを削除';

  @override
  String get deleteDownloadQuestion => 'このダウンロードを削除しますか？';

  @override
  String deleteDownloadBody(String title) {
    return '$title がライブラリから外れて、ファイルもこの端末から削除されます。';
  }

  @override
  String get delete => '削除';

  @override
  String get downloadDeleted => 'ダウンロードを削除しました';

  @override
  String get convertToFlac => 'FLAC に変換';

  @override
  String get toastPlaysNext => '次に再生する';

  @override
  String get toastAddedToQueue => 'キューに追加した';

  @override
  String get toastRequestedNext => '次の曲をリクエストした';

  @override
  String get play => '再生';

  @override
  String get pause => '一時停止';

  @override
  String get previous => '前へ';

  @override
  String get next => '次へ';

  @override
  String get enableShuffle => 'シャッフルをオン';

  @override
  String get disableShuffle => 'シャッフルをオフ';

  @override
  String get enableRepeat => 'リピートをオン';

  @override
  String get enableRepeatOne => '1曲リピートをオン';

  @override
  String get disableRepeat => 'リピートをオフ';

  @override
  String get mute => 'ミュート';

  @override
  String get unmute => 'ミュート解除';

  @override
  String get sleepTimerFades => '音がだんだん小さくなって止まる';

  @override
  String get afterAWhile => '時間で止める';

  @override
  String get afterSongs => '曲数で止める';

  @override
  String minutesCount(int count) {
    return '$count分';
  }

  @override
  String songsCount(int count) {
    return '$count曲';
  }

  @override
  String get endOfThisSong => 'この曲が終わったら';

  @override
  String get customTime => '時間を指定';

  @override
  String get add10Minutes => '10分延長';

  @override
  String get cancelTimer => 'タイマーを取り消す';

  @override
  String stopsIn(Object time) {
    return 'あと $time で止まる';
  }

  @override
  String get stopsWhenSongEnds => 'この曲が終わったら止まる';

  @override
  String get stopsAfterOneMore => 'この曲とあと1曲で止まる';

  @override
  String stopsAfterMore(int count) {
    return 'この曲とあと$count曲で止まる';
  }

  @override
  String get settingsPowerSummaryTray => 'パフォーマンスモード、画面のタイムアウト、スリープ、バックグラウンド再生、トレイ';

  @override
  String get settingsPowerSummary => 'パフォーマンスモード、画面のタイムアウト、スリープ、バックグラウンド再生';

  @override
  String get listenTogetherSummary => 'セッションを開くか友だちに参加して、共有の権限を管理';

  @override
  String get keyboardShortcutsSummary => '再生、スキップ、検索などをマウスなしで';

  @override
  String get aboutSummary => 'バージョン、新機能、問題の報告、ライセンス';

  @override
  String addToHostQueue(Object host) {
    return '$host のキューに追加';
  }

  @override
  String get theHost => 'ホスト';

  @override
  String goToNamedArtist(Object artist) {
    return '$artist へ';
  }

  @override
  String get aboutTheArtist => 'アーティストについて';

  @override
  String get follow => 'フォロー';

  @override
  String get following => 'フォロー中';

  @override
  String get showMore => 'もっと見る';

  @override
  String get showLess => '閉じる';

  @override
  String get tempoPitch => 'テンポとピッチ';

  @override
  String get tempo => 'テンポ';

  @override
  String get pitch => 'ピッチ';

  @override
  String semitones(int count) {
    return '$count 半音';
  }

  @override
  String get reset => 'リセット';

  @override
  String get asRecorded => '原曲のまま';

  @override
  String get tempoPitchOff => 'Bit-perfect モード中と一緒に聴いてる間は使えない';

  @override
  String get greetingNight => 'おやすみ';

  @override
  String get greetingMorning => 'おはよう';

  @override
  String get greetingAfternoon => 'こんにちは';

  @override
  String get greetingEvening => 'こんばんは';

  @override
  String get restoringBackup => 'バックアップを復元中…';

  @override
  String get savingBackup => 'バックアップを保存中：設定・プレイリスト・履歴…';

  @override
  String get howBackup3 => 'Riflay が閉じます。もう一度開くと、設定・プレイリスト・履歴が戻ります。';

  @override
  String get howBackup2 => '新しい端末や再インストール後に「バックアップを復元」を選び、そのファイルを選びます。';

  @override
  String get howBackup1 => 'バックアップを保存して、クラウドや USB メモリ、別のパソコンなど安全な場所に置きます。';

  @override
  String get howFolder3 => '「ライブラリを最新に保つ」をオンにすると、あとから入れた曲も追加されます。';

  @override
  String get howFolder2 => 'フォルダ内の曲がライブラリに追加され、オフラインで再生できます。';

  @override
  String get howFolder1 => '「フォルダを追加」を選び、音楽が入っているフォルダを選びます。';

  @override
  String get howImport3 => 'Riflay が各曲を探して、プレイリストをライブラリに追加します。やめたいときは「この取り込みを元に戻す」で取り消せます。';

  @override
  String get howImport2 => '上の欄に貼り付けて「取り込む」を押します。';

  @override
  String get howImport1 =>
      'Spotify・Apple Music・Deezer・TIDAL・NetEase Cloud Music のアプリやサイトでプレイリストのリンクをコピーするか、M3U ファイルを選びます。';

  @override
  String get howItWorks => '使い方';

  @override
  String get commandLineSubtitle =>
      'riflay-cli でターミナルから Riflay を操作したり、riflay-tui でターミナル内で再生したりできます。riflay-cli --help でコマンドを確認できます。';

  @override
  String get commandLine => 'コマンドライン';

  @override
  String get homeIntro => 'この端末の曲と YouTube Music をひとつの場所で。音楽を追加するか、検索するか、ログインして始めましょう。';

  @override
  String get allSongs => 'すべての曲';

  @override
  String get likedMusic => 'お気に入り';

  @override
  String get recentlyPlayed => '最近聴いた曲';

  @override
  String get removeFromRecentlyPlayed => '最近聴いた曲から削除';

  @override
  String get yourPlaylists => 'プレイリスト';

  @override
  String get yourAlbums => 'アルバム';

  @override
  String get yourArtists => 'アーティスト';

  @override
  String get artists => 'アーティスト';

  @override
  String get artist => 'アーティスト';

  @override
  String get albums => 'アルバム';

  @override
  String get album => 'アルバム';

  @override
  String get playlists => 'プレイリスト';

  @override
  String get playlist => 'プレイリスト';

  @override
  String get local => 'ローカル';

  @override
  String get folder => 'フォルダ';

  @override
  String get localEmpty => '追加した音楽フォルダとダウンロードした曲がここに表示される。';

  @override
  String get smartPlaylist => 'スマートプレイリスト';

  @override
  String get recentlyAdded => '最近追加した曲';

  @override
  String get refresh => '更新';

  @override
  String get addMusicOffline => 'この端末の音楽を追加すれば、オフラインで聴ける。';

  @override
  String get addSongs => '曲を追加';

  @override
  String get addFolder => 'フォルダを追加';

  @override
  String get addMusic => '音楽を追加';

  @override
  String get addFiles => 'ファイルを追加';

  @override
  String get add => '追加';

  @override
  String get importFromYouTube => 'YouTube から取り込む';

  @override
  String get fromYouTube => 'YouTube から';

  @override
  String get noMusicYet => 'まだ音楽がない';

  @override
  String get noMusicYetBody => 'この端末から音声ファイルを追加しよう。アルバム、アーティスト、ジャケットはファイルのタグから読み込む。';

  @override
  String get newPlaylist => '新しいプレイリスト';

  @override
  String get newPlaylistSubtitle => '手持ちの曲と YouTube Music を混ぜて作れる';

  @override
  String get yourListeningStats => 'リスニング統計';

  @override
  String get yourListeningStatsSubtitle => 'よく聴く曲、アーティスト、アルバム';

  @override
  String get yourYouTubeMusic => 'YouTube Music';

  @override
  String get yourYouTubeMusicBody => 'ログインすると、お気に入りの曲やプレイリストがここに出る。';

  @override
  String get signInWithGoogle => 'Google でログイン';

  @override
  String get musicOnDevice => 'この端末の音楽';

  @override
  String get musicOnDeviceBody => '音声ファイルを追加してオフラインで聴こう。';

  @override
  String get joinSharedPlaylist => '共有プレイリストに参加';

  @override
  String get importPlaylist => 'プレイリストを取り込む';

  @override
  String get spotifyLibrary => 'Spotify のライブラリ';

  @override
  String get libraryEmpty => '曲かプレイリストを追加して、ライブラリを始めよう。';

  @override
  String get all => 'すべて';

  @override
  String get songs => '曲';

  @override
  String get videos => '動画';

  @override
  String searchIntro(String source) {
    return '自分の音楽と $source をまとめて検索。サービスのアイコンが付いた曲はオンラインでストリーミング、それ以外はオフラインで再生。';
  }

  @override
  String get browseArtists => 'アーティストを見る';

  @override
  String get inYourLibrary => 'ライブラリ内';

  @override
  String get fromTheLyrics => '歌詞から';

  @override
  String writtenBy(String names) {
    return '作詞・作曲: $names';
  }

  @override
  String get fromMusixmatch => 'Musixmatch より';

  @override
  String get searchHint => '何を聴く？';

  @override
  String get clear => 'クリア';

  @override
  String get recentSearches => '最近の検索';

  @override
  String get remove => '削除';

  @override
  String get clearFinished => '完了したものを消す';

  @override
  String get nothingDownloading => 'ダウンロード中のものはない。YouTube の動画かプレイリストのリンクを貼れば、その音声がライブラリに入る。';

  @override
  String downloadsUse(Object size) {
    return 'ダウンロード：$size 使用中';
  }

  @override
  String get missingFiles => '見つからないファイル';

  @override
  String get downloadAllAgain => 'すべて再ダウンロード';

  @override
  String get removeAllFromLibrary => 'すべてライブラリから外す';

  @override
  String get missingFilesBody => 'ライブラリにはあるけど、ファイルがもうこの端末にない曲。';

  @override
  String get downloadAgain => '再ダウンロード';

  @override
  String get waiting => '待機中…';

  @override
  String get preparing => '準備中…';

  @override
  String bytesOf(Object received, Object total) {
    return '$received / $total';
  }

  @override
  String get addedToLibrary => 'ライブラリに追加済み';

  @override
  String get failed => '失敗';

  @override
  String get cancelled => 'キャンセル済み';

  @override
  String get cancel => 'キャンセル';

  @override
  String get retry => '再試行';

  @override
  String downloadingCount(int count) {
    return '$count件ダウンロード中';
  }

  @override
  String get saveAsPlaylist => 'プレイリストとして保存';

  @override
  String get queueEmpty => 'まだ何も再生してない。アルバム、アーティスト、曲を選んでキューを埋めよう。';

  @override
  String get nowPlaying => '再生中';

  @override
  String get nowPlayingTitle => '再生中';

  @override
  String get nextUp => '次の曲';

  @override
  String nextFrom(Object source) {
    return '次は $source から';
  }

  @override
  String get autoplay => '自動再生';

  @override
  String get autoplaySubtitle => 'キューが終わったら、YouTube Music から似た曲を流し続ける';

  @override
  String get autoplaySimilar => '自動再生：今聴いてる曲に似た曲';

  @override
  String get removeFromQueue => 'キューから外す';

  @override
  String get dragToMove => 'ドラッグで移動';

  @override
  String get shufflePlay => 'シャッフル再生';

  @override
  String get addAllToPlaylist => 'すべての曲をプレイリストに追加';

  @override
  String get select => '選択';

  @override
  String get unselect => '選択を解除';

  @override
  String get selectAll => 'すべて選択';

  @override
  String get cancelSelection => '選択をやめる';

  @override
  String selectedCount(int count) {
    return '$count件選択中';
  }

  @override
  String playlistOnRiflay(int count) {
    return 'Riflay • $count曲';
  }

  @override
  String playlistOnYoutubeMusic(int count) {
    return 'YouTube Music • $count曲';
  }

  @override
  String addedTo(String name) {
    return '$name に追加した';
  }

  @override
  String addedSongsTo(int count, String name) {
    return '$name に$count曲追加した';
  }

  @override
  String alreadyIn(String name) {
    return 'もう $name に入ってる';
  }

  @override
  String get notOnYoutubeMusic => 'この曲は YouTube Music にない';

  @override
  String get noneOnYoutubeMusic => 'どの曲も YouTube Music にない';

  @override
  String skippedNotOnYoutubeMusic(int count) {
    return '$count曲は YouTube Music になかったのでスキップ';
  }

  @override
  String get addAllToQueue => 'すべてキューに追加';

  @override
  String get downloadAllOffline => 'すべてオフライン用にダウンロード';

  @override
  String get alreadyDownloaded => 'ダウンロード済み';

  @override
  String downloadingSongs(int count) {
    return '$count曲をダウンロード中…';
  }

  @override
  String disc(Object number) {
    return 'ディスク $number';
  }

  @override
  String removedFrom(Object playlist) {
    return '$playlist から外した';
  }

  @override
  String get undo => '元に戻す';

  @override
  String get title => 'タイトル';

  @override
  String get editPlaylist => 'プレイリストを編集';

  @override
  String get rename => '名前を変更';

  @override
  String get convertAllToFlac => 'すべて FLAC に変換';

  @override
  String get deletePlaylistQuestion => 'プレイリストを削除しますか？';

  @override
  String get deletePlaylist => 'プレイリストを削除';

  @override
  String get close => '閉じる';

  @override
  String get playingFromCaps => '再生元';

  @override
  String get yourLibrarySource => 'ライブラリ';

  @override
  String get yourLibraryInline => 'ライブラリ';

  @override
  String playingFrom(Object source) {
    return '$source から再生中';
  }

  @override
  String get nothingPlaying => '再生してない';

  @override
  String get quieter => '小さく';

  @override
  String get louder => '大きく';

  @override
  String get linkCopied => 'リンクをコピーした';

  @override
  String get songNameCopied => '曲名をコピーした';

  @override
  String sleepTimerWith(Object time) {
    return 'スリープタイマー：$time';
  }

  @override
  String get volume => '音量';

  @override
  String get speaker => 'スピーカー';

  @override
  String get expandedPlayer => '大きいプレイヤー';

  @override
  String get closeExpandedPlayer => '大きいプレイヤーを閉じる';

  @override
  String get hideLyrics => '歌詞を隠す';

  @override
  String get nowPlayingView => '再生中の画面';

  @override
  String get hideNowPlayingView => '再生中の画面を隠す';

  @override
  String get moreOptions => 'その他のオプション';

  @override
  String get miniPlayer => 'ミニプレイヤー';

  @override
  String get fullScreen => '全画面';

  @override
  String get exitFullScreen => '全画面を終了';

  @override
  String get watchVideo => '全画面で見る';

  @override
  String get showLyrics => '歌詞を表示';

  @override
  String get sidePanelEmpty => '何か再生すると、ここに出てくる。';

  @override
  String get nextInQueue => 'キューの次の曲';

  @override
  String get openQueue => 'キューを開く';

  @override
  String get nothingAfterThisSong => 'この曲のあとは何もない';

  @override
  String get lyricsLoadFailed => '歌詞を読み込めませんでした。ネット接続を確認してください。';

  @override
  String get tryAgain => 'もう一度';

  @override
  String get lyricsInstrumental => 'インストゥルメンタルの曲だよ。音楽を楽しんで。';

  @override
  String get noLyricsFound => 'この曲の歌詞は見つからなかった。';

  @override
  String get useMyLyricsFile => '自分の歌詞ファイルを使う';

  @override
  String get loadingLyrics => '歌詞を読み込み中';

  @override
  String lyricsFrom(Object source) {
    return '歌詞：$source';
  }

  @override
  String get lyricsUntimed => 'この歌詞は曲に合わせて動かない。';

  @override
  String get back => '戻る';

  @override
  String get playToSeeLyrics => '曲を再生すると、ここに歌詞が出る。';

  @override
  String get directUsbFailed => 'Direct USB が動かなかったので、Android 経由で再生してます。もう一度試すならオンにしてください。';

  @override
  String get directUsbClosedWhileStarting => '起動中に Riflay が閉じたので、Direct USB をオフにしました。もう一度試すならオンにしてください。';

  @override
  String get directUsbBeta => 'Direct USB（ベータ）';

  @override
  String get directUsbBetaSubtitle => '下に Direct USB が出る。Android を通さず、Riflay が USB DAC に直接出力する。試験的な機能。';

  @override
  String get directUsbWarningTitle => 'Direct USB をオンにしますか？';

  @override
  String get directUsbWarningBody =>
      'Direct USB は試験的な機能です。Riflay が固まったり閉じたりすることがあり、すべてのスマホや DAC で動くとは限りません。DAC に最大音量で音が届くことがあるので、再生する前に DAC の音量を下げて、イヤホンを外してください。オフにすれば通常の出力に戻ります。';

  @override
  String get directUsbWarningConfirm => 'オンにする';

  @override
  String get linkNotYoutube => '共有されたものに YouTube のリンクがない。';

  @override
  String get linkOpening => 'リンクを開いてる…';

  @override
  String get linkFailed => 'そのリンクを開けませんでした。非公開か、削除されたか、地域制限があるのかもしれません。';

  @override
  String get streakTitle => 'リスニングストリーク';

  @override
  String streakDays(int count) {
    return '$count日連続';
  }

  @override
  String streakTooltip(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'リスニングストリーク：$count日');
    return '$_temp0';
  }

  @override
  String get streakSafe => '今日はもう聴いた。また明日！';

  @override
  String get streakKeepGoing => '今日1曲聴いてストリークをつなごう';

  @override
  String get streakStart => '1曲聴いてストリークを始めよう';

  @override
  String streakLongest(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '最長：$count日');
    return '$_temp0';
  }

  @override
  String streakToNext(int count, Object flame) {
    return '$flameまであと$count日';
  }

  @override
  String get streakTop => 'これが最高の炎';

  @override
  String get flameRed => '赤い炎';

  @override
  String get flameGold => '金の炎';

  @override
  String get flameBlue => '青い炎';

  @override
  String get flamePurple => '紫の炎';

  @override
  String get flameRainbow => '虹の炎';

  @override
  String get streakRule => '曲を30秒以上聴いたら、その日はカウントされる。履歴はこの端末だけに残る。';

  @override
  String songsLeft(int count) {
    return 'あと$count曲';
  }

  @override
  String get songEndShort => '曲の終わり';

  @override
  String get endOfSong => '曲の終わりまで';

  @override
  String get hours => '時間';

  @override
  String get minutes => '分';

  @override
  String get start => '開始';

  @override
  String get thisPhone => 'このスマホ';

  @override
  String get thisComputer => 'このパソコン';

  @override
  String get playOn => '再生先';

  @override
  String get lookingForDevices => 'テレビやスピーカーを探してる…';

  @override
  String get noDevicesFound => 'テレビもスピーカーも見つからない。電源が入っていて、同じ Wi-Fi につながってるか確認してね。';

  @override
  String get castWorksWith => 'DLNA か AirPlay に対応したテレビ、スピーカー、レシーバーで使える。';

  @override
  String get searchAgain => 'もう一度探す';

  @override
  String get discordSongCover => 'ジャケット';

  @override
  String get discordTime => '経過時間と残り時間';

  @override
  String get discordSongInList => 'メンバーリストに曲名を出す';

  @override
  String get discordListenButton => '「Listen on YouTube Music」ボタン';

  @override
  String get discordWhilePaused => '一時停止中も表示する';

  @override
  String get discordShowQuality => '音質も表示する（FLAC 24/96、Opus 160 kbps）';

  @override
  String get discordShowWhenIdle => 'ブラウズ中や待機中も表示';

  @override
  String get discordBrowsingMusic => '音楽をブラウズ中';

  @override
  String get discordBrowsingLibrary => 'ライブラリを探索中';

  @override
  String get discordSearchingMusic => '音楽を検索中';

  @override
  String get discordBrowsingDownloads => 'ダウンロードを表示中';

  @override
  String get discordViewingQueue => 'キューを表示中';

  @override
  String get discordViewingLyrics => '歌詞を表示中';

  @override
  String get discordInSettings => '設定を表示中';

  @override
  String get discordListeningTogether => '一緒に聴く';

  @override
  String get discordViewingStats => '音楽の統計を表示中';

  @override
  String get shareLyrics => '歌詞をシェア';

  @override
  String get shareMoment => 'この瞬間をシェア';

  @override
  String lyricCardPick(int count) {
    return 'カードに載せる行を $count 行まで選んでね';
  }

  @override
  String get lyricCardStyle => 'スタイル';

  @override
  String get lyricCardSize => 'サイズ';

  @override
  String get lyricCardFont => '書体';

  @override
  String get lyricSizeStory => 'ストーリー 9:16';

  @override
  String get lyricSizeSquare => '正方形 1:1';

  @override
  String get lyricSizePortrait => '縦長 4:5';

  @override
  String get lyricSizeLandscape => '横長 16:9';

  @override
  String get lyricStyleWrap => 'Wrap';

  @override
  String get lyricStyleBlur => 'ぼかしジャケット';

  @override
  String get lyricStyleGradient => 'グラデーション';

  @override
  String get lyricStyleMinimal => 'ミニマル';

  @override
  String get lyricStyleBlock => 'カラーブロック';

  @override
  String get lyricStylePolaroid => 'ポラロイド';

  @override
  String get lyricStyleCassette => 'カセット';

  @override
  String get lyricStylePoster => '大きな文字';

  @override
  String get lyricFontApp => 'アプリの書体';

  @override
  String get lyricFontSerif => '明朝・セリフ';

  @override
  String get lyricFontMono => 'タイプライター';

  @override
  String get alignStart => '左揃え';

  @override
  String get alignCenter => '中央揃え';

  @override
  String get alignEnd => '右揃え';

  @override
  String get lyricShowCover => 'ジャケット';

  @override
  String get lyricShowTitle => '曲名';

  @override
  String get lyricShowArtist => 'アーティスト';

  @override
  String get saveVideo => '動画を保存';

  @override
  String get lyricVideoMaking => '動画を作成中…';

  @override
  String get lyricVideoNoAudio => 'この曲の音声が端末にありません。動画を作るには先にダウンロードしてください。';

  @override
  String get lyricVideoFailed => '動画を作成できませんでした';

  @override
  String lyricCardCaption(String lines, String title, String artist) {
    return '「$lines」— $artist「$title」、Riflay で';
  }

  @override
  String videoQualityLower(String height) {
    return '回線に合わせて画質を下げたよ（$height）';
  }

  @override
  String videoQualityHigher(String height) {
    return '回線が安定したので $height に戻したよ';
  }

  @override
  String get videoQuality => '動画の画質';

  @override
  String get videoQualitySubtitle => '自動ではこのデバイスと回線に合った画質を選ぶよ。選んだ解像度は回線が遅くてもそのまま。';

  @override
  String get videoQualityAuto => '自動';

  @override
  String videoQualityAutoNow(String height) {
    return '自動（$height）';
  }

  @override
  String get showBluetoothCodec => 'Bluetooth のコーデックを表示';

  @override
  String get previewYourSong => '曲名';

  @override
  String get previewItsArtist => 'アーティスト名';

  @override
  String get discordListeningTo => '再生中：';

  @override
  String get paused => '一時停止中';

  @override
  String get playerPresets => 'プレイヤーのプリセット';

  @override
  String get presetsCustomMix => '今の設定はカスタム';

  @override
  String presetsMatch(String preset) {
    return '今の設定は「$preset」と同じ';
  }

  @override
  String applyPresetQuestion(String preset) {
    return '「$preset」を適用しますか？';
  }

  @override
  String applyPresetBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'プレイヤーの設定が$count個変わります。あとから個別に変えられます。');
    return '$_temp0';
  }

  @override
  String get apply => '適用';

  @override
  String get inUse => '使用中';

  @override
  String get tapToApply => 'タップで適用';

  @override
  String get presetCustomNote => '自分のプリセット';

  @override
  String get yourPresets => '自分のプリセット';

  @override
  String get riflayPresets => 'Riflay のプリセット';

  @override
  String get saveAsPreset => '今の見た目をプリセットとして保存';

  @override
  String get saveAsPresetBody => '今のプレイヤーの設定を保存し、ワンタップで戻せます。';

  @override
  String get presetName => 'プリセット名';

  @override
  String get presetNameBuiltIn => 'Riflay に同じ名前のプリセットがあります';

  @override
  String get presetNameReplaces => '同じ名前の自分のプリセットを置き換えます';

  @override
  String get presetNameTaken => '同じ名前の自分のプリセットがあります';

  @override
  String get renamePreset => 'プリセット名を変更';

  @override
  String get updatePresetToCurrent => '今の見た目で上書き';

  @override
  String deletePresetQuestion(String preset) {
    return '「$preset」を削除しますか？';
  }

  @override
  String get deletePresetBody => 'プレイヤーはそのままで、プリセットだけが消えます。';

  @override
  String presetSaved(String preset) {
    return '「$preset」を保存しました';
  }

  @override
  String get autoplayKeepGoing => 'キューが終わったら、似た曲で続ける';

  @override
  String autoplaySkipRates(int riflay, int riflaySongs, int youtube, int youtubeSongs) {
    return 'スキップ率: Riflayの順 $riflay%（$riflaySongs曲）、YouTube Musicの順 $youtube%（$youtubeSongs曲）';
  }

  @override
  String get gaplessPlayback => 'ギャップレス再生';

  @override
  String get gaplessPlaybackSubtitle => '曲と曲の間に余分な無音を入れません。曲を重ねる設定はこの下にあります。';

  @override
  String get skipInstrumentals => 'インスト版をスキップ';

  @override
  String get skipInstrumentalsSubtitle => 'タイトルに「インストゥルメンタル」などと入っている曲を飛ばします。自分で選んだ曲は再生します';

  @override
  String get skipSilence => '無音をスキップ';

  @override
  String get offWhileBitPerfect => 'Bit-perfect モード中はオフ';

  @override
  String get skipSilenceSubtitle => '曲の無音部分を短くし、音の小さい演奏はそのまま残します';

  @override
  String get off => 'オフ';

  @override
  String get volumeLeveling => '曲ごとの音量をそろえる';

  @override
  String get volumeLevelingSubtitle => '音量の小さい曲と大きい曲を、近い音量で再生します';

  @override
  String get measureLoudness => 'ReplayGain タグのない曲を測る';

  @override
  String measureLoudnessSubtitle(int measured, int total) {
    return 'この端末の $total 曲中 $measured 曲を測定済み。タグのない曲は測った音量でそろえるよ';
  }

  @override
  String measuringLoudness(int done, int total) {
    return '$total 曲中 $done 曲目を測定中…';
  }

  @override
  String get measure => '測る';

  @override
  String get fadeOnPause => '一時停止でフェードアウト';

  @override
  String get fadeOnPauseSubtitle => '一時停止で音量が下がります。再生はすぐに元の音量で始まります';

  @override
  String get fadeOnPauseLength => '一時停止フェードの長さ';

  @override
  String get kwFadeOnPause => 'フェードアウト, 一時停止, 再開, なめらか';

  @override
  String get crossfade => '曲を重ねてなめらかに切り替える';

  @override
  String get crossfadeSubtitle => '今の曲が消えていく間に次の曲が始まります。ビットパーフェクトと排他出力では使えません。';

  @override
  String get fadeLength => '曲を重ねる時間';

  @override
  String get skipForAlbums => 'アルバムの曲間を録音どおりにする';

  @override
  String get skipForAlbumsSubtitle => 'アルバムで続く曲はフェードなしで、アーティストが作ったとおりに流す';

  @override
  String get virtualSpeakers => 'バーチャルスピーカー';

  @override
  String get offWhileMono => 'モノラル中はオフ';

  @override
  String get virtualSpeakersSubtitle => 'ヘッドホン向け：頭の中じゃなく、2台のスピーカーみたいに前から聞こえる';

  @override
  String get virtualSpeakerLevel => 'バーチャルスピーカーのレベル';

  @override
  String get virtualSpeakerLevelBody => 'ほかの聴き方と音量がそろうように、シミュレーションの出力レベルを調整する。';

  @override
  String get headphoneCrossfeed => 'ヘッドホンのクロスフィード';

  @override
  String get crossfeedNotNeeded => 'バーチャルスピーカーと一緒なら不要：もう同じことをしてる';

  @override
  String get crossfeedSubtitle => 'ヘッドホンを部屋のスピーカーっぽく聞こえさせる';

  @override
  String get crossfeedSoundstage => 'クロスフィードの音場';

  @override
  String get crossfeedSoundstageBody => '左右のチャンネルで混ぜる周波数の範囲を調整する。デフォルト：50%。';

  @override
  String get monoAudio => 'モノラル';

  @override
  String get monoAudioSubtitle => '左右をひとつの音に。ヘッドホンの片方が聞こえないときに便利';

  @override
  String get audioPlugins => 'オーディオプラグイン';

  @override
  String get audioPluginsSubtitle => 'Carla で設定した VST、LV2、CLAP プラグイン。そこで追加して保存すれば、ここで鳴る';

  @override
  String get editInCarla => 'Carla で編集';

  @override
  String get needsCarlaDownload =>
      'VST、LV2、CLAP プラグインをまとめる無料ソフト Carla が必要。ダウンロードして「ダウンロード」か「Program Files」フォルダに展開してから、このページを開き直してね。';

  @override
  String get needsCarlaInstall => 'VST、LV2、CLAP プラグインをまとめる無料ソフト Carla が必要。インストールしてから、このページを開き直してね。';

  @override
  String get installCarla => 'Carla をインストール';

  @override
  String get roomCorrection => 'ルーム補正';

  @override
  String get roomCorrectionSubtitle => 'インパルス応答（WAV か FLAC、REW などで作ったもの）を読み込んで、部屋やヘッドホンを補正する';

  @override
  String get chooseFile => 'ファイルを選ぶ';

  @override
  String get change => '変更';

  @override
  String get roomCorrectionHeadroom => 'ルーム補正のヘッドルーム';

  @override
  String get roomCorrectionHeadroomBody => 'インパルス応答でピークが大きくなりすぎるなら、補正後の信号を下げる。';

  @override
  String get signalPathSubtitle => '今の曲で実際に効いてるエフェクトを見る';

  @override
  String resetNamed(String name) {
    return '$nameをリセット';
  }

  @override
  String get chooseImpulse => 'インパルス応答を選ぶ';

  @override
  String get couldntUseFile => 'そのファイルは使えませんでした';

  @override
  String get output => '出力';

  @override
  String get iosOutputNote =>
      'USB DAC は曲ごとのサンプルレートに合わせる。スピーカーと Bluetooth はひとつのレートのまま。iOS は常に音をミックスするので、ここでは Bit-perfect にできない。';

  @override
  String get outputDevice => '出力デバイス';

  @override
  String get directDevicesNote => '「direct」のデバイスはシステムのミキサーを通さない。Bit-perfect になるけど、ほかのアプリの音は出なくなる';

  @override
  String get phonesOwnOutput => 'スマホ本体の出力';

  @override
  String usbDacNamed(String name) {
    return '$name（USB DAC）';
  }

  @override
  String get bitPerfectMode => 'ビットパーフェクト';

  @override
  String get needsAndroid14 => 'Android 14 以降が必要';

  @override
  String androidFormatsUnplayable(String dac, int bitPerfect, int total) {
    return 'Android が $dac に出す形式は、Riflay が Bit-perfect で再生できないものだけ（$total個中$bitPerfect個）。DAC からは鳴るけど、先に Android が音をミックスする。';
  }

  @override
  String phoneNoBitPerfect(String dac, int count) {
    return 'このスマホは $dac への Bit-perfect 出力に対応してない。メーカーが外してる（Android が出す形式は$count個で、Bit-perfect なものはなし）。DAC からは鳴るけど、先に Android が音をミックスする。';
  }

  @override
  String get plugInDacForBitPerfect => 'USB DAC をつなぐと Bit-perfect で再生できる';

  @override
  String get bitPerfectAndroid => 'エフェクトをかけずに USB DAC へ直接出力します。DAC ではほかの音がミュートされます。音量は DAC で調整してください。';

  @override
  String get bitPerfectMac => 'Riflay の音声処理をオフにします。音をそのまま出力するには、音量を 100% にして排他モードをオンにしてください。';

  @override
  String get bitPerfectWindows => 'Riflay の音声処理をオフにします。音をそのまま出力するには、音量を 100% にして排他モードをオンにしてください。';

  @override
  String get bitPerfectLinux => '音声処理をオフにして DAC を占有します。音量を 100% にすると音をそのまま出力します。ほかのアプリは別の出力を使います。';

  @override
  String get nativeDsd => 'ネイティブ DSD（DoP）';

  @override
  String get nativeDsdSubtitle =>
      'DSD ファイルを変換せず DSD のまま DAC に送る。DoP 対応の DAC 専用で、非対応だとかすかなノイズが出るのでオフにしてね。DSD の曲は音量 100% 固定なので、DAC の音量を使って。';

  @override
  String get needsBitPerfectAndDac => 'Bit-perfect モードと、176.4 kHz 以上に対応した USB DAC が必要';

  @override
  String get needsBitPerfectAndExclusive => 'Bit-perfect モードと排他モードが必要';

  @override
  String get needsBitPerfect => 'Bit-perfect モードが必要';

  @override
  String get exclusiveMode => '排他モード';

  @override
  String get exclusiveMac => 'Riflay が出力機器を専有します。DAC は曲ごとのサンプルレートに切り替わります。';

  @override
  String get exclusiveWindows => 'Riflay が出力機器を専有します。Windows の音量ミキサーでは調整できません。';

  @override
  String get outputSampleRate => '出力サンプルレート';

  @override
  String get followsEachSong => 'Bit-perfect モード中は曲ごとに合わせる';

  @override
  String get followOrConvert => '曲に合わせるか、全部ひとつのレートに変換するか';

  @override
  String get followTheSong => '曲に合わせる';

  @override
  String get hqResampler => '高品質リサンプラー';

  @override
  String get hqResamplerSubtitle => 'レートを変えるときは SoX 並みの変換をする（CPU を少し多めに使う）';

  @override
  String get ditherShape => 'ディザーのノイズシェイピング';

  @override
  String get ditherShapeSubtitle => '16bit に丸めるときだけ働く。シェイプしたディザーは小さなノイズを聞こえにくい高域へ寄せる';

  @override
  String get ditherFlat => 'フラット (TPDF)';

  @override
  String get ditherLipshitz => 'Lipshitz';

  @override
  String get ditherShibata => 'Shibata';

  @override
  String get buffer => 'バッファ';

  @override
  String get bufferSubtitle => '音が途切れたり雑音が出る場合は増やしてください。大きくすると操作への反応が遅くなることがあります。';

  @override
  String get signalPathSubtitleExact => '再生中の曲に何が起きてるか、そのまま見られる';

  @override
  String get directUsbIntro => 'Android の音声処理を通さず、USB オーディオ機器に直接音を送ります。試験機能です。';

  @override
  String get directUsbPlugIn => 'オン。USB DAC をつないでね。';

  @override
  String directUsbAllow(String dac) {
    return 'オン。Riflay に $dac の使用を許可してね。';
  }

  @override
  String directUsbBitPerfectTo(String dac) {
    return '$dac へ Bit-perfect';
  }

  @override
  String directUsbFallback(String format, String dac) {
    return 'この曲$formatは $dac が受け付けない形式なので、Android 経由で再生する。';
  }

  @override
  String directUsbOnWith(String dac) {
    return 'オン、$dac を使用中。曲を再生してね。';
  }

  @override
  String get allowUsbAccess => 'USB へのアクセスを許可';

  @override
  String problemWith(String error) {
    return '問題：$error';
  }

  @override
  String directUsbPipe(String state, String output) {
    return 'パイプ：$state · 出力：$output';
  }

  @override
  String get pipeOpen => '開いてる';

  @override
  String get pipeClosed => '閉じてる';

  @override
  String fromThePlayer(String format) {
    return 'プレイヤーから：$format';
  }

  @override
  String directUsbRoute(String route) {
    return '経路：$route';
  }

  @override
  String dropouts(String count) {
    return '途切れ：$count';
  }

  @override
  String get directUsb => 'Direct USB';

  @override
  String get styleClassic => 'クラシック';

  @override
  String get styleCompact => 'コンパクト';

  @override
  String get styleMinimal => 'ミニマル';

  @override
  String get vizWave => 'ウェーブ';

  @override
  String get vizBars => 'バー';

  @override
  String get vizLine => 'ライン';

  @override
  String get vizDots => 'ドット';

  @override
  String get vizMirror => 'ミラー';

  @override
  String get vizTwinWaves => 'ツインウェーブ';

  @override
  String get vizPulse => 'パルス';

  @override
  String get vizOrbit => 'オービット';

  @override
  String get vizPetals => '花びら';

  @override
  String get vizPeaks => 'ピーク';

  @override
  String get shapeFlower => '花';

  @override
  String get shapeSquare => '四角';

  @override
  String get shapeRounded => '角丸';

  @override
  String get shapeExtraRound => 'もっと丸く';

  @override
  String get densityComfortable => 'ゆったり';

  @override
  String get sizeSmall => '小';

  @override
  String get sizeMedium => '中';

  @override
  String get sizeLarge => '大';

  @override
  String get motionFull => 'フル';

  @override
  String get motionReduced => '控えめ';

  @override
  String get decoderAuto => '自動';

  @override
  String get decoderGpu => 'グラフィックカード';

  @override
  String get decoderCpu => 'プロセッサー';

  @override
  String get decoderAutoNote => '動くとわかってればグラフィックカード、だめならプロセッサー';

  @override
  String get decoderGpuNote => '常にまずグラフィックカードを試す。ドライバーが対応してれば一番軽い';

  @override
  String get decoderCpuNote => 'グラフィックカードは使わない。電力は多めに使うので、動画の表示がおかしいときに試してね';

  @override
  String get perfLight => '軽量';

  @override
  String get perfBalanced => 'バランス';

  @override
  String get perfHeavy => '全開';

  @override
  String get perfLightNote => 'エフェクトは最小限。古いパソコンやバッテリー持ちを優先するならこれ。';

  @override
  String get perfBalancedNote => 'ほどよく抑えた、なめらかなアニメーション。';

  @override
  String get perfHeavyNote => 'すべてのエフェクトをフルスピードで。電力は多めに使う。';

  @override
  String get styleThin => '細い';

  @override
  String get styleThick => '太い';

  @override
  String get shapeStraight => 'まっすぐ';

  @override
  String get shapeWavy => '波線';

  @override
  String get shapePill => 'ピル';

  @override
  String get shapeThinLine => '細い線';

  @override
  String get shapeWaveform => '波形';

  @override
  String get shapeCircle => '丸';

  @override
  String get shapeRoundedSquare => '角丸の四角';

  @override
  String get sizeNormal => '普通';

  @override
  String get coverBackground => '背景';

  @override
  String get headerCentred => '中央';

  @override
  String get headerPlayingFrom => '再生元';

  @override
  String get styleBoxed => '枠つき';

  @override
  String get stylePlain => 'シンプル';

  @override
  String get styleChips => 'チップ';

  @override
  String get styleIcons => 'アイコン';

  @override
  String get styleBottomCard => '下のカード';

  @override
  String get styleTopHeader => '上のヘッダー';

  @override
  String get styleFloatingPill => '浮かぶピル';

  @override
  String get styleHero => 'ヒーロー';

  @override
  String get badgeUnderArtist => 'アーティスト名の下';

  @override
  String get badgeTimeRow => '時間の行';

  @override
  String get styleHighlightedCard => '強調カード';

  @override
  String get sizeLargest => '特大';

  @override
  String get lyricsFocused => 'フォーカス';

  @override
  String get lyricsWordByWord => '単語ごと';

  @override
  String get lyricsLineByLine => '行ごと';

  @override
  String get alignLeft => '左寄せ';

  @override
  String get alignCentre => '中央';

  @override
  String get styleMaterial => 'Material';

  @override
  String get styleUnderline => '下線';

  @override
  String get styleTextOnly => '文字だけ';

  @override
  String get styleFloating => 'フローティング';

  @override
  String get styleCapsule => 'カプセル';

  @override
  String get styleDock => 'ドック';

  @override
  String get styleLiquidGlass => 'リキッドグラス';

  @override
  String get quickPicks => 'おすすめ';

  @override
  String get fromYoutubeMusic => 'YouTube Music から';

  @override
  String get presets => 'プリセット';

  @override
  String get custom => 'カスタム';

  @override
  String matchesPreset(String preset) {
    return '「$preset」と同じ';
  }

  @override
  String get fullScreenPlayerHint => '全画面のプレイヤー';

  @override
  String get cover => 'ジャケット';

  @override
  String get coverSubtitle => '四角か花の形でジャケットを囲む。「背景」は枠なしで、上側いっぱいに広がってページに溶け込む';

  @override
  String get coverSizeOnPhones => 'スマホでのジャケットの大きさ';

  @override
  String get coverSizeOnPhonesSubtitle => '「大」だと画面の端近くまで広がる';

  @override
  String get topOfPlayer => 'プレイヤーの上部';

  @override
  String get topOfPlayerSubtitle => '閉じる矢印の横（デスクトップでは曲の上）に出すもの';

  @override
  String get buttonsByTitle => 'タイトル横のボタン';

  @override
  String get buttonsByTitleSubtitle => 'いいねとその他をそのまま、共有とハートをひとまとめ、またはシンプルなアイコン。デスクトップでは曲のメニューが残る';

  @override
  String get showSoundQuality => '音質を表示';

  @override
  String get showSoundQualitySubtitle => '曲名の下の小さなラベル（FLAC や Hi-Res など）';

  @override
  String get songVideoSwitch => '曲／動画の切り替え';

  @override
  String get songVideoSwitchSubtitle => '再生中の画面とサイドバーの上部に表示します。「自動」ではMVがある曲にだけ表示します。';

  @override
  String get adaptive => '自動';

  @override
  String get qualityBadge => '音質バッジ';

  @override
  String get qualityBadgeSubtitle => 'スマートフォンの再生画面で、FLAC や Opus などの音質情報を表示する場所を選びます。';

  @override
  String get background => '背景';

  @override
  String get backgroundSubtitle => 'プレイヤーの後ろに敷くもの。ジャケットを「背景」にするとこれの代わりになる';

  @override
  String get videoMode => '動画モード';

  @override
  String get videoModeSubtitle => '曲に合わせてMVを観る';

  @override
  String get videoDecoding => '動画のデコード';

  @override
  String decoderNow(String decoder) {
    return '現在：$decoder';
  }

  @override
  String get decoderNowCpu => 'プロセッサー';

  @override
  String decoderNowGpu(String hwdec) {
    return 'グラフィックカード（$hwdec）';
  }

  @override
  String get playbackControls => '再生コントロール';

  @override
  String get playbackControlsHint => 'シークバー、ボタン、その下の行';

  @override
  String get progressBarShape => 'シークバーの形';

  @override
  String get progressBar => 'シークバー';

  @override
  String get progressBarSubtitle => 'ドラッグして移動するバーの太さ';

  @override
  String get showTimeLeft => '残り時間を表示';

  @override
  String get showTimeLeftSubtitle => '右側の時間を合計じゃなくカウントダウンにする（デスクトップのバーでも）';

  @override
  String get controls => 'コントロール';

  @override
  String get controlsSubtitle => '前へ・再生・次へを丸ボタン、横長の再生ピル、大きいシンプルなアイコンから選べる（デスクトップのバーでも）';

  @override
  String get playButton => '再生ボタン';

  @override
  String get playButtonSubtitle => '大きい再生／一時停止ボタンの形';

  @override
  String get volumeSlider => '音量スライダー';

  @override
  String get volumeSliderSubtitle => 'スマホのプレイヤーのいちばん下。オフにすると、スピーカーボタン（アイコン）かデスクトップのバーのボタンから開く';

  @override
  String get sliderLook => 'スライダーの見た目';

  @override
  String get sliderLookSubtitle => '音量、イコライザー、設定のすべてのスライダー。クラシック、細い線、バーのつまみがついた太いピル';

  @override
  String get bottomButtons => '下のボタン';

  @override
  String get bottomButtonsSubtitle => '歌詞とキュー、アイコンボタンを一列に、または歌詞・スピーカーと人のカプセル・キュー。アイコンだけでも歌詞は常にある';

  @override
  String get lyricsHint => '歌詞のページと、デスクトップでジャケットの横に出る歌詞';

  @override
  String get lyricsPage => '歌詞のページ';

  @override
  String get lyricsPageSubtitle => '歌詞のページでのプレイヤーの位置。デスクトップでは曲のカードが上か下に出る';

  @override
  String get linesShown => '表示する行';

  @override
  String get linesShownSubtitle => '「すべて」は曲全体を表示。「フォーカス」は前・今・次の行だけ';

  @override
  String get sync => '同期';

  @override
  String get syncSubtitle => '「単語ごと」は歌詞に単語のタイミングがあれば、歌われた単語から色がつく。「行ごと」は行全体が光る';

  @override
  String get textSize => '文字の大きさ';

  @override
  String get lyricsTextSizeSubtitle => '歌詞の大きさ';

  @override
  String get alignment => '配置';

  @override
  String get alignmentSubtitle => '行を左端からそろえるか、中央に置くか';

  @override
  String get dimUnsung => 'まだ歌われてない行を暗くする';

  @override
  String get dimUnsungSubtitle => '歌われてる行とそれより前の行だけ明るいまま';

  @override
  String get highlightLyricLine => '歌ってる行をハイライト';

  @override
  String get highlightLyricLineSubtitle => '行全体の後ろに、うっすら暗いすりガラスを敷くよ';

  @override
  String get lockScreenLyrics => 'ロック画面に歌詞';

  @override
  String get lockScreenLyricsSubtitle => '通知やロック画面、車のディスプレイで、アーティスト名の代わりに今歌ってる行を出すよ。歌詞の「読み方」がオンなら、ほかの文字の行には読み方も付くよ';

  @override
  String get lyricsOverLockScreen => 'ロック画面に歌詞を表示';

  @override
  String get lyricsOverLockScreenSubtitle =>
      '曲の再生中に画面が消えると、ロックを解除するまでロック画面の上に歌詞を表示します。「他のアプリの上に重ねて表示」が必要です。Xiaomi ではアプリの権限の「ロック画面に表示」も必要です';

  @override
  String get unlockPhone => 'ロック解除';

  @override
  String get youreOffline => 'オフラインです';

  @override
  String get backOnline => 'オンラインに戻りました。';

  @override
  String get poster => 'ポスター';

  @override
  String get makePoster => 'ポスターを作る';

  @override
  String get choosePhoto => '写真を選ぶ';

  @override
  String get posterPhoto => '写真';

  @override
  String get posterAddSong => '曲を追加';

  @override
  String get posterDepth => '奥行き';

  @override
  String get posterLight => 'ライト';

  @override
  String get posterDark => 'ダーク';

  @override
  String get posterGlass => 'すりガラス';

  @override
  String get posterCoverColour => 'カバーの色';

  @override
  String get posterProgressBar => 'プログレスバー';

  @override
  String get posterSize => 'サイズ';

  @override
  String get posterRotate => '回転';

  @override
  String get posterTilt => '傾き';

  @override
  String get posterTurn => '向き';

  @override
  String get posterThickness => '厚み';

  @override
  String get posterProgress => '進行';

  @override
  String get posterFindingYou => '写真の中のあなたを探しています…';

  @override
  String get posterNoCutout => 'この写真に人物が見つかりませんでした。カードは写真の上に置かれます。';

  @override
  String get posterEmpty => '写真と曲を追加して始めましょう';

  @override
  String get posterHint => 'カードをドラッグで移動、ピンチでサイズと向きを変更、タップでその他';

  @override
  String get posterCaption => '私の曲、Riflay で';

  @override
  String get audioLab => 'オーディオラボ';

  @override
  String get eqPresets => 'プリセット';

  @override
  String get eqBands => 'バンド';

  @override
  String get eqTools => 'ツール';

  @override
  String get eqTapBandHint => 'バンドの周波数をタップすると、位置や幅を変えられます。';

  @override
  String eqBandWidth(String width, String q) {
    return '幅: $width (Q $q)';
  }

  @override
  String get eqWidthWide => '広い';

  @override
  String get eqWidthMedium => '普通';

  @override
  String get eqWidthNarrow => '狭い';

  @override
  String get firewallBlocked =>
      'Windows ファイアウォールが Riflay をブロックしているため、同じ Wi-Fi の友達がこのセッションを見つけたり参加したりできません。間違って拒否しましたか? Riflay はもう一度確認できます。';

  @override
  String get firewallAllow => 'ファイアウォールで許可';

  @override
  String get firewallAllowed => 'Riflay はファイアウォールで許可されました。同じ Wi-Fi の友達が参加できます。';

  @override
  String get firewallStillBlocked => 'まだブロックされています: 変更には管理者の許可が必要です。もう一度試して「はい」を選んでください。';

  @override
  String get expandedMode => 'モード';

  @override
  String get modeCover => 'カバー';

  @override
  String get modeVinyl => 'レコード';

  @override
  String get modeLyricCode => '歌詞コード';

  @override
  String get modeLyricStage => '歌詞だけ';

  @override
  String get modeAmbient => '時計';

  @override
  String get modeHifi => 'Hi-Fi';

  @override
  String get labResponse => '周波数特性';

  @override
  String get labTargetHeadphone => '別のヘッドホンをターゲットにする';

  @override
  String get labNone => 'ターゲットなし (イコライザーのみ)';

  @override
  String get labFitTarget => 'ターゲットに合わせる';

  @override
  String get labEqOn => 'EQ オン';

  @override
  String get labExport => 'ParametricEQ.txt としてコピー';

  @override
  String get labCopied => 'EQ を ParametricEQ.txt としてコピーしました';

  @override
  String get labFrequency => '周波数';

  @override
  String get labGain => 'ゲイン';

  @override
  String get labBass => '低音';

  @override
  String get labTilt => '傾き';

  @override
  String get labDragHint => 'グラフ上のバンドの点をドラッグ: 横で周波数、縦でゲイン。Ctrl とマウスホイールで幅を変えられます。';

  @override
  String get audioLabTile => '特性グラフを見て Harman などのターゲットに調整';

  @override
  String get audioLabSubtitle => 'ヘッドホンの測定された周波数特性をターゲットカーブと比べ、それに合うようにイコライザーを調整します。';

  @override
  String get labHeadphone => 'ヘッドホン';

  @override
  String get labTarget => 'ターゲット';

  @override
  String get labSourceFile => 'ファイル';

  @override
  String get labPick => 'ヘッドホンを選ぶ';

  @override
  String get labChooseFile => 'ファイルを選ぶ (.txt, .csv)';

  @override
  String get labSite => 'squig.link サイト';

  @override
  String get labWithEq => 'EQ 適用後';

  @override
  String labGap(String db) {
    return 'EQ 後のターゲットとの差は 10 kHz まで最大 $db dB です。';
  }

  @override
  String labApplied(String name) {
    return 'イコライザーを設定しました: $name';
  }

  @override
  String get labLoadFailed => '読み込めませんでした。アドレスか接続を確認してください。';

  @override
  String get labKindMismatch => 'このターゲットは別の種類のヘッドホン (インイヤーかオーバーイヤー) 向けです。';

  @override
  String get labCredits => '測定データとターゲットは AutoEQ (MIT) と選んだ squig.link サイトから、選んだときだけ取得します。各測定データは測定した人のものです。';

  @override
  String get posterDecor => 'デコ';

  @override
  String get posterStepDecor => 'タップで追加。ポスター上でドラッグ、ピンチでサイズ変更、2本指で回転できます。';

  @override
  String get posterDecoration => 'デコ';

  @override
  String get posterAddText => 'テキストを追加';

  @override
  String get posterEditText => 'テキストを編集';

  @override
  String get posterTextHint => 'あなたの言葉';

  @override
  String get posterColour => '色';

  @override
  String get posterInFront => 'あなたの前に置く';

  @override
  String get posterBehind => 'あなたの後ろに置く';

  @override
  String get posterCutoutModel => '切り抜き';

  @override
  String get posterModelBuiltIn => '標準';

  @override
  String get posterModelBuiltInHint => '小さく高速（4 MB、初めて切り抜くときにダウンロード）。';

  @override
  String get posterModelModnetHint => '人物向け：髪や輪郭がよりきれいに。';

  @override
  String get posterModelRmbgHint => 'BRIA の RMBG：最もシャープな輪郭。非商用利用のみ。';

  @override
  String posterModelDownloadTitle(String name) {
    return '$name をダウンロードしますか？';
  }

  @override
  String posterModelDownloadBody(int size) {
    return '約 $size MB。一度だけダウンロードして端末に保存します。写真が端末の外に出ることはありません。';
  }

  @override
  String get posterModelRmbgLicence => 'RMBG-1.4 は BRIA のモデルで、非商用利用に限りライセンスされています。ダウンロードするとそのライセンスに同意したことになります。';

  @override
  String get posterReadLicence => 'ライセンスを読む';

  @override
  String get posterDownload => 'ダウンロード';

  @override
  String get posterAcceptDownload => '同意してダウンロード';

  @override
  String posterModelDownloading(String name) {
    return '$name をダウンロード中…';
  }

  @override
  String get posterModelFailed => 'モデルをダウンロードできませんでした。もう一度お試しください。';

  @override
  String get posterHd => 'HD 写真';

  @override
  String get posterHdFast => '高速';

  @override
  String get posterHdBest => '最高画質';

  @override
  String posterHdModel(String name, int size) {
    return '$name · $size MB';
  }

  @override
  String get posterHdHint => '写真をこのデバイス上で 4 倍に拡大し、シャープにします。モデルを選ぶと一度だけダウンロードされます。';

  @override
  String get posterHdFastHint => 'Real-ESRGAN general：高速で自然なディテール。';

  @override
  String get posterHdBestHint => 'Real-ESRGAN x4plus：最もシャープなディテール、低速。';

  @override
  String get posterMakeHd => 'HD にする';

  @override
  String get posterHdWorking => '写真を HD にしています…';

  @override
  String get posterHdDelete => 'ダウンロードしたモデルを削除';

  @override
  String get posterHdFailed => '写真を HD にできませんでした。';

  @override
  String posterPickAtLeast(int count) {
    return '$count 曲以上選んでください';
  }

  @override
  String posterPickSongs(int count, int max) {
    return '曲を選ぶ ($count/$max)';
  }

  @override
  String get posterReplaceSong => '曲を変更';

  @override
  String get posterSectionImage => '画像';

  @override
  String get posterSectionLight => 'ライト';

  @override
  String get posterSectionColor => 'カラー';

  @override
  String get posterSectionEffects => '効果';

  @override
  String get posterSectionTransform => '変形';

  @override
  String get posterSectionCard => 'カード';

  @override
  String get posterSectionMotion => 'アニメーション';

  @override
  String get posterMotionNone => 'なし';

  @override
  String get posterMotionFade => 'フェード';

  @override
  String get posterMotionSlide => 'スライド';

  @override
  String get posterMotionZoom => 'ズーム';

  @override
  String get posterMotionPulse => 'パルス';

  @override
  String get posterMotionTurn => '回転';

  @override
  String get posterMotionLength => '長さ';

  @override
  String get posterMotionDelay => '遅延';

  @override
  String get posterPlay => '再生';

  @override
  String get posterWatermarkHint => 'ポスター下部の Riflay マーク';

  @override
  String get posterGrainHint => 'ポスター全体に細かいフィルムグレインを重ね、保存する画像にも残します';

  @override
  String get posterLock => 'ロック';

  @override
  String get posterUnlock => 'ロック解除';

  @override
  String get posterLockedHint => 'ロック中：レイヤーでロックを解除すると変更できます';

  @override
  String get posterResume => '前回のポスターの続きをしますか？';

  @override
  String get posterContinue => '続ける';

  @override
  String get posterStartNew => '新しく作る';

  @override
  String get posterLeaveTitle => 'ポスターを閉じますか？';

  @override
  String get posterLeaveBody => '編集内容は下書きとして保存されます。ポスターを開くと続きから再開できます。';

  @override
  String get posterKeepEditing => '編集を続ける';

  @override
  String get posterLeave => '閉じる';

  @override
  String get redo => 'やり直す';

  @override
  String get posterBrightness => '明るさ';

  @override
  String get posterContrast => 'コントラスト';

  @override
  String get posterSaturation => '彩度';

  @override
  String get posterWarmth => '暖かさ';

  @override
  String get posterFade => 'フェード';

  @override
  String get posterVignette => 'ビネット';

  @override
  String get posterFilterOriginal => 'オリジナル';

  @override
  String get posterFilterVivid => 'ビビッド';

  @override
  String get posterFilterWarm => 'ウォーム';

  @override
  String get posterFilterCool => 'クール';

  @override
  String get posterFilterMono => 'モノクロ';

  @override
  String get posterFilterFaded => 'フェード';

  @override
  String get posterFilterFilm => 'フィルム';

  @override
  String get posterSongs => '曲';

  @override
  String get posterLayout => 'レイアウト';

  @override
  String get posterStepPhoto => 'まずあなたの写真を。Riflay が写真の中のあなたを見つけ、カードを後ろに置けるようにします。';

  @override
  String get posterFoundYou => '見つかりました。カードをあなたの後ろに置けます（レイヤー）。';

  @override
  String get posterStepSongs => 'ポスターの曲。8 曲まで追加できます。';

  @override
  String get posterStepLayout => 'レイアウトを選ぶと、すべてのカードが一度に並びます。';

  @override
  String get posterStepLayoutEmpty => 'まず曲を追加してから、レイアウトを選んでください。';

  @override
  String get posterStepLayers => 'レイヤーをタップで選択。ハンドルをドラッグして前後を変更。';

  @override
  String get posterStepCanvas => 'ポスターのサイズと、下の Riflay マーク。';

  @override
  String get posterCutOut => '写真から切り抜き';

  @override
  String get posterBackground => '背景';

  @override
  String get posterHide => '非表示';

  @override
  String get posterShow => '表示';

  @override
  String get posterOpacity => '不透明度';

  @override
  String get posterDuplicate => '複製';

  @override
  String get posterPosition => '位置';

  @override
  String get posterLook => 'スタイル';

  @override
  String get posterMore => 'その他';

  @override
  String get posterFlat => '平らにする';

  @override
  String get posterFit => '全体表示';

  @override
  String get posterPresets => 'プリセット';

  @override
  String get posterWatermark => 'ウォーターマーク';

  @override
  String get posterPresetScatter => '散らす';

  @override
  String get posterPresetStack => '重ねる';

  @override
  String get posterPresetGrid => 'グリッド';

  @override
  String get posterPresetFan => '扇';

  @override
  String get posterPresetSpotlight => 'スポットライト';

  @override
  String get posterPresetCascade => 'カスケード';

  @override
  String get posterPresetFloat => '3D で浮かぶ';

  @override
  String get posterCard => '曲カード';

  @override
  String get posterYou => 'あなた';

  @override
  String get posterYouNone => '自分の写真を追加すると切り抜けます';

  @override
  String get posterYouHint => '写真から切り抜いたもの。上のカードは前に、下のカードは後ろに表示されます';

  @override
  String get posterPhotoNone => '写真はまだありません';

  @override
  String get posterPhotoHint => 'ドラッグで移動、ピンチかスライダーでズーム';

  @override
  String get posterLayers => 'レイヤー';

  @override
  String get posterForward => '前面へ';

  @override
  String get posterBackward => '背面へ';

  @override
  String get posterZoom => 'ズーム';

  @override
  String get posterReplacePhoto => '置き換え';

  @override
  String get posterCanvas => 'キャンバス';

  @override
  String get posterShapeStory => 'ストーリー';

  @override
  String get posterShapePortrait => 'Instagram 投稿';

  @override
  String get posterShapeSquare => '正方形';

  @override
  String get posterShapeLandscape => '横長';

  @override
  String get visualizer => 'ビジュアライザー';

  @override
  String get visualizerHint => '音楽に合わせて動く図形';

  @override
  String get pages => 'ページ';

  @override
  String get pagesHint => 'アルバム、プレイリスト、アーティストのページ、曲リスト、ホーム';

  @override
  String get albumPlaylistTop => 'アルバムとプレイリストの上部';

  @override
  String get albumPlaylistTopSubtitle => 'ヒーロー：タイトルの後ろに大きなジャケットがフェードし、再生ピルの周りに丸ボタン。アーティストのページにも';

  @override
  String get songThatIsPlaying => '再生中の曲';

  @override
  String get songThatIsPlayingSubtitle => '曲リストで：文字に色をつけるか、バーのついた角丸カードにする';

  @override
  String get bars => 'バー';

  @override
  String get barsHint => 'ミニプレイヤーと、コントロールの入ったバー';

  @override
  String get miniPlayerSubtitle => 'スマホで曲の再生中にタブの上に出るバー。「浮かぶピル」は花の形のジャケットと丸ボタン';

  @override
  String get tabBarOnPhones => 'スマホのタブバー';

  @override
  String get tabBarOnPhonesSubtitle => 'マテリアルは下端に、フローティング・カプセル・リキッドグラスはその上に浮かぶ。それぞれ専用のミニプレーヤー付き';

  @override
  String get desktopPlayerBar => 'デスクトップのプレイヤーバー';

  @override
  String get desktopPlayerBarSubtitle => 'ウィンドウの下端に：横幅いっぱいのコントロール、曲の横のコンパクトな行、またはミニマルな帯';

  @override
  String get desktopMiniPlayer => 'デスクトップのミニプレイヤー';

  @override
  String get desktopMiniPlayerSubtitle => '常に手前に表示される小さなプレイヤー：ジャケット付きのウィンドウ、または画面上部でポインターを合わせると開くダイナミックアイランド';

  @override
  String get miniStyleWindow => 'ウィンドウ';

  @override
  String get miniStyleIsland => 'ダイナミックアイランド';

  @override
  String get kwDesktopMini => 'ミニプレイヤー, アイランド, ダイナミックアイランド, 常に手前, 小さいウィンドウ';

  @override
  String get miniBackToApp => 'フルウィンドウに戻る';

  @override
  String get miniSwitchToIsland => 'ダイナミックアイランドに切り替え';

  @override
  String get miniSwitchToWindow => 'ミニウィンドウに切り替え';

  @override
  String get islandPlacement => 'アイランドの位置';

  @override
  String get islandPlacementSubtitle => 'フローティングは画面上端の少し下にあり自由に動かせます。ドックはノッチのように上端に付き、横にだけ動きます';

  @override
  String get islandFloating => 'フローティング';

  @override
  String get islandDocked => 'ドック';

  @override
  String get islandBars => 'アイランドのバー';

  @override
  String get islandBarsSubtitle => '「音楽に合わせる」はオーディオビジュアライザーがオフでも動きます';

  @override
  String get islandBarsMusic => '音楽に合わせる';

  @override
  String get islandBarsAnimated => 'アニメーション';

  @override
  String get islandOpens => 'アイランドを開く';

  @override
  String get islandOpenHover => 'ポインターを合わせたとき';

  @override
  String get islandOpenClick => 'クリックしたとき';

  @override
  String get islandWidth => 'アイランドの幅';

  @override
  String get islandWidthCompact => 'コンパクト';

  @override
  String get islandWidthNormal => '標準';

  @override
  String get islandWidthWide => 'ワイド';

  @override
  String get islandColor => 'アイランドの色';

  @override
  String get islandColorBlack => '黒';

  @override
  String get islandColorTinted => 'カバーの色味';

  @override
  String get islandColorCover => 'カバーの色';

  @override
  String get miniOnTop => 'ミニプレーヤーを常に手前に表示';

  @override
  String get miniOnTopSubtitle => 'アイランドとミニウィンドウを他のウィンドウより手前に';

  @override
  String get miniShows => 'ミニウィンドウと開いたアイランドに表示';

  @override
  String get miniShowVolume => '音量';

  @override
  String get miniShowShuffleRepeat => 'シャッフルとリピート';

  @override
  String get miniShowQuality => '音質バッジ';

  @override
  String get shapesAndMotion => '形と動き';

  @override
  String get motionOffLightweight => 'パフォーマンスが「軽量」なので、動きの設定はオフのまま。';

  @override
  String get corners => '角';

  @override
  String get cornersSubtitle => 'ジャケット、カード、メニュー、ダイアログ、ミニプレイヤー';

  @override
  String get iconTheme => 'アイコン';

  @override
  String get iconThemeSubtitle => 'アプリ内のすべてのアイコンの見た目';

  @override
  String get iconsOutlined => 'アウトライン';

  @override
  String get iconsSharp => 'シャープ';

  @override
  String get iconsFilled => '塗りつぶし';

  @override
  String get iconsSymbols => 'Material Symbols';

  @override
  String get spacing => '余白';

  @override
  String get spacingSubtitle => '「コンパクト」だと画面に曲やカードがたくさん入る';

  @override
  String get coverSizeInGrids => 'グリッドのジャケットの大きさ';

  @override
  String get coverSizeInGridsSubtitle => 'ホームと「すべて表示」のアルバムとプレイリスト';

  @override
  String get transitionStyle => 'トランジションのスタイル';

  @override
  String get transitionStyleSubtitle => 'ページ、タブ、プレイヤーの切り替えをそろえる';

  @override
  String get transitionSpeed => 'トランジションの速さ';

  @override
  String get transitionSpeedSubtitle => 'きびきびか、ゆったりかを選ぶ';

  @override
  String get animations => 'アニメーション';

  @override
  String get animationsSubtitle => '「控えめ」は短いフェードだけ。「フル」はシステムが動きを減らす設定ならそれに従う';

  @override
  String get window => 'ウィンドウ';

  @override
  String get desktopOnly => 'デスクトップのみ';

  @override
  String get windowButtons => 'ウィンドウのボタン';

  @override
  String get windowButtonsSubtitle => 'タイトルバーの最小化・最大化・閉じる。タイル型ウィンドウマネージャーならオフにしてね';

  @override
  String get resetLayout => 'レイアウトをデフォルトに戻す';

  @override
  String get dragToReorderSections => 'つまみをドラッグしてセクションの順番を変える';

  @override
  String get audioVisualizer => 'オーディオビジュアライザー';

  @override
  String get audioVisualizerSubtitle => 'ジャケットの周りと下で音楽に合わせて動く図形';

  @override
  String get visualizerStyle => 'ビジュアライザーのスタイル';

  @override
  String get visualizerStyleBackground => '曲の下に帯で表示。パルス、オービット、花びらはジャケットを囲むので、四角か花を選んでね';

  @override
  String get visualizerStyleRings => 'ジャケットを囲む';

  @override
  String get visualizerStyleEdge => 'ジャケットのふちに沿って動き、曲の下にも帯が出る';

  @override
  String get radiusMovement => '半径の動き';

  @override
  String radiusMovementSubtitle(String percent) {
    return '$percent% · 音楽に合わせて図形が広がる大きさ';
  }

  @override
  String get lineThickness => '線の太さ';

  @override
  String signedInAs(String name) {
    return '$name でログイン中';
  }

  @override
  String get ytSignedInBody => 'ログイン中。お気に入り、プレイリスト、フォロー中のアーティストがここに出る。';

  @override
  String get ytSignedOutBody => 'ログインしてない。検索と公開ホームはアカウントなしでも使える。';

  @override
  String get disconnect => '接続を解除';

  @override
  String get addToYtHistory => '再生した曲を YouTube Music の履歴に追加';

  @override
  String get addToYtHistorySubtitle => '公式アプリと同じように、YouTube Music が好みを覚えていく。';

  @override
  String get musixmatchLyrics => 'Musixmatch の歌詞';

  @override
  String get musixmatchLyricsSubtitle => 'ほかで見つからないとき、単語ごとの歌詞を探す';

  @override
  String get discordRichPresence => 'Discord Rich Presence';

  @override
  String get discordRichPresenceSubtitle => '聴いてる曲を Discord のプロフィールに表示';

  @override
  String get discordAccount => 'Discord アカウント';

  @override
  String get discordConnect => 'Discord と連携';

  @override
  String get discordDisconnect => '連携を解除';

  @override
  String get discordLinkConnected => '連携済み。再生中の曲が Discord のプロフィールに表示されます。';

  @override
  String get discordLinkDisconnected => 'Discord アカウントを一度連携すれば、パソコンと同じようにステータスが表示されます。';

  @override
  String get discordLinkConnecting => 'Discord を待っています…';

  @override
  String get discordLinkOffline => 'Discord に接続できません。再試行しています。';

  @override
  String get discordLinkRevoked => 'Discord のアクセスが取り消されました。もう一度連携してください。';

  @override
  String get discordLinkUnavailable => 'このビルドには Discord の SDK が含まれていません。';

  @override
  String get betterLyricsKey => 'Better Lyrics の API キー';

  @override
  String get betterLyricsKeyOptional => '任意。キーがあれば、Better Lyrics がまだ保存してない歌詞も探せる。';

  @override
  String get betterLyricsKeyAdded => '追加済み。Better Lyrics がまだ保存してない歌詞も探せる。';

  @override
  String crumbsThen(String crumbs, String current) {
    return '$crumbs、$current';
  }

  @override
  String get crumbsJoin => '、';

  @override
  String get betterLyricsKeyInvalid => 'Better Lyrics によると、このキーは無効です。';

  @override
  String get betterLyricsUnreachable => 'キーを確認するために Better Lyrics に接続できませんでした。もう一度試してください。';

  @override
  String get betterLyricsKeyBody => 'キーがなくても、Better Lyrics に保存済みの曲なら歌詞は出る。今は新しいキーの配布はしてないみたい。';

  @override
  String get apiKey => 'API キー';

  @override
  String get checking => '確認中…';

  @override
  String get save => '保存';

  @override
  String get statsNothingPlaying => '何も再生してない。';

  @override
  String get statsOtherDevice => 'ほかのデバイスで再生中。統計は再生してるデバイスのもの。';

  @override
  String get waitingForAudio => '音声を待ってる…';

  @override
  String get statsCopied => '統計をコピーした';

  @override
  String get copyStats => '統計をコピー';

  @override
  String get statsHint => '毎秒更新。コピーしてバグ報告に貼り付けられる。';

  @override
  String get themeLegacy => '旧デザイン';

  @override
  String get themeDefault => 'デフォルト';

  @override
  String get themeMonochrome => 'モノクロ';

  @override
  String get modeDark => 'ダーク';

  @override
  String get modeLight => 'ライト';

  @override
  String get modeBlack => 'ブラック';

  @override
  String get modeSystem => 'システムに合わせる';

  @override
  String get accentTheme => 'テーマ';

  @override
  String get accentTeal => 'ティール';

  @override
  String get accentGreen => '緑';

  @override
  String get accentBlue => '青';

  @override
  String get accentViolet => '紫';

  @override
  String get accentPink => 'ピンク';

  @override
  String get accentOrange => 'オレンジ';

  @override
  String get accentWhite => '白';

  @override
  String get customEllipsis => 'カスタム…';

  @override
  String get coverColorPlayer => 'プレイヤーだけ';

  @override
  String get coverColorApp => 'アプリ全体';

  @override
  String get npBgSimple => 'シンプル';

  @override
  String get npBgBlurredCover => 'ぼかしたジャケット';

  @override
  String get npBgMusicVideo => 'MV';

  @override
  String get npBgMusicVideoHint => '曲のMV（あれば）';

  @override
  String get theme => 'テーマ';

  @override
  String get matugenColors => 'Matugen の色';

  @override
  String get matugenChoose => '生成した JSON ファイルを選んでね。色は自動で更新される。';

  @override
  String get matugenFollowing => '生成された色に自動で合わせてる';

  @override
  String get matugenFind => '生成された色を自動で探す';

  @override
  String get coloursFromCover => '再生中の曲のジャケットから色を取る';

  @override
  String get backgroundColour => '背景色';

  @override
  String get backgroundColourSubtitle => 'パネル、カード、メニューの色はここから決まる';

  @override
  String get textColour => '文字の色';

  @override
  String get textColourAuto => '背景に合わせて選ばれる';

  @override
  String get textColourAdjusted => '読みにくいところは明るく、または暗くする';

  @override
  String get automatic => '自動';

  @override
  String get mode => 'モード';

  @override
  String get modeSubtitle => 'すべてのテーマで、ライトかダークか';

  @override
  String get accentColour => 'アクセントカラー';

  @override
  String get coloursFromCoverArt => 'ジャケットの色を使う';

  @override
  String get coverColorOffNote => 'テーマの色のまま';

  @override
  String get coverColorPlayerNote => '再生中の曲の色でプレイヤーとページを染める';

  @override
  String get coverColorAppNote => 'アプリ全体が再生中の曲の色になる';

  @override
  String get colourStrength => '色の強さ';

  @override
  String get colourStrengthSubtitle => '背景やパネルにジャケットの色をどれだけ出すか';

  @override
  String get strengthSubtle => '控えめ';

  @override
  String get strengthStrong => '強め';

  @override
  String get highContrast => 'ハイコントラスト';

  @override
  String get highContrastSubtitle => '文字を明るく、ふちをくっきりさせて読みやすくする';

  @override
  String textSizeSubtitle(int size) {
    return '本文の大きさ（ピクセル）。タイトルやラベルも一緒に大きくなる。デフォルトは $size px';
  }

  @override
  String get font => 'フォント';

  @override
  String get openFontsFolder => 'フォントフォルダを開く（.ttf か .otf ファイルをここに入れてね）';

  @override
  String get nowPlayingBackground => '再生中の画面の背景';

  @override
  String get nowPlayingBackgroundSubtitle => '再生中の画面と大きいプレイヤーだけ';

  @override
  String get frostedGlass => 'すりガラス';

  @override
  String get frostedGlassSubtitle => 'ミニプレイヤーとタブバーを透けたぼかしに。GPU を少し多めに使う';

  @override
  String get blurStrength => 'ぼかしの強さ';

  @override
  String get componentOpacity => 'パーツの不透明度';

  @override
  String get componentOpacitySubtitle => '背景を透かして、後ろのデスクトップをぼかす。文字、ジャケット、コントロールは透けない';

  @override
  String get backgroundOpacity => '背景の不透明度';

  @override
  String get backgroundOpacityAndroid => '100% 未満だと壁紙が透けて見える';

  @override
  String get backgroundOpacityDesktop => '100% 未満だとデスクトップが透けて見える。対応してるシステムではぼかしがかかる（Windows 11、macOS、Hyprland、KDE）';

  @override
  String get resetToDefault => 'デフォルトに戻す';

  @override
  String couldntLoadFont(String font) {
    return '$font を読み込めませんでした。';
  }

  @override
  String get searchFonts => 'この端末のフォントを検索';

  @override
  String get riflaysOwnFont => 'Riflay のフォント';

  @override
  String fontFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$countファイル（太さとスタイル）', one: '1ファイル');
    return '$_temp0';
  }

  @override
  String get defaultThemeFollows => 'デフォルトのテーマ。再生中の曲に合わせる';

  @override
  String themeNamed(String name) {
    return '$name テーマ';
  }

  @override
  String get smaller => '小さく';

  @override
  String get larger => '大きく';

  @override
  String get levelingPerSong => '曲ごと';

  @override
  String get levelingPerAlbum => 'アルバムごと';

  @override
  String get bufferLow => '低遅延';

  @override
  String get bufferStable => '安定重視';

  @override
  String get monoOff => 'オフ（ステレオ）';

  @override
  String get monoBoth => '両耳';

  @override
  String get monoLeft => '左耳だけ';

  @override
  String get monoRight => '右耳だけ';

  @override
  String get eqFlat => 'フラット';

  @override
  String get eqBassBoost => '低音強調';

  @override
  String get eqBassCut => '低音カット';

  @override
  String get eqTrebleBoost => '高音強調';

  @override
  String get eqVocal => 'ボーカル';

  @override
  String get eqRock => 'ロック';

  @override
  String get eqPop => 'ポップ';

  @override
  String get eqJazz => 'ジャズ';

  @override
  String get eqClassical => 'クラシック';

  @override
  String get eqElectronic => 'エレクトロニック';

  @override
  String get eqLoudness => 'ラウドネス';

  @override
  String dopNote(String rate) {
    return 'この DAC は $rate までで、DoP には 176.4 kHz が必要なので、DSD ファイルは PCM で再生される';
  }

  @override
  String get systemDefault => 'システムのデフォルト';

  @override
  String get outputNotConnected => '選んだ出力がつながってないので、今はシステムのデフォルトから再生してます。';

  @override
  String cardBusy(String card) {
    return '$card が使用中なので、今はシステムのミキサー経由で再生してます。';
  }

  @override
  String fxRoomCorrection(String name) {
    return 'ルーム補正（$name）';
  }

  @override
  String get fxEqHeadroom => 'イコライザーのヘッドルーム';

  @override
  String get fxHrtf => 'バーチャルスピーカー（HRTF）';

  @override
  String get fxMonoBoth => 'モノラル（両耳）';

  @override
  String get fxMonoLeft => 'モノラル（左耳だけ）';

  @override
  String get fxMonoRight => 'モノラル（右耳だけ）';

  @override
  String get fxPlugins => 'オーディオプラグイン（Carla）';

  @override
  String get removedFromLiked => 'お気に入りから外した';

  @override
  String get addedToLiked => 'お気に入りに追加した';

  @override
  String get renamePlaylist => 'プレイリストの名前を変更';

  @override
  String get name => '名前';

  @override
  String get playlistOnDeviceNote => 'この端末に保存。手持ちのファイルと YouTube Music の曲を混ぜられる。';

  @override
  String get playlistOnYtNote => 'YouTube Music アカウントに保存。どの端末でも使える。';

  @override
  String get privacyPrivate => '自分だけが見られる。';

  @override
  String get privacyUnlisted => 'リンクを知ってる人なら誰でも見られる。';

  @override
  String get privacyPublic => '誰でも見つけて見られる。';

  @override
  String get create => '作成';

  @override
  String get saveToYoutubeMusic => 'YouTube Music に保存';

  @override
  String lookingUpOnYoutubeMusic(int count) {
    return 'YouTube Music で$count曲を検索中…';
  }

  @override
  String notFoundOnYoutubeMusic(int count) {
    return '$count曲は YouTube Music で見つからなかった';
  }

  @override
  String createdInYt(String title) {
    return 'YouTube Music に「$title」を作成した';
  }

  @override
  String createdPlaylistWith(String title, int count) {
    return '「$title」を$count曲で作成した';
  }

  @override
  String createdPlaylist(String title) {
    return '「$title」を作成した';
  }

  @override
  String get removedFromThisPlaylist => 'このプレイリストから外した';

  @override
  String get makeUnlistedQuestion => '限定公開にしますか？';

  @override
  String get makeUnlistedBody => '友だちが参加できるのは非公開じゃないプレイリストだけです。限定公開になり、検索には出ませんが、リンクを知ってる人は誰でも見られます。';

  @override
  String get makeUnlisted => '限定公開にする';

  @override
  String get inviteFriends => '友だちを招待';

  @override
  String get inviteLinkCopied => 'リンクをコピーした。友だちに送ってね。開いた人は誰でも曲を追加できる。';

  @override
  String get copyAgain => 'もう一度コピー';

  @override
  String get done => '完了';

  @override
  String get stopSharingQuestion => '共有をやめますか？';

  @override
  String get stopSharingBody => '友だちは曲を追加できなくなり、以前の招待リンクも使えなくなります。';

  @override
  String get stopSharing => '共有をやめる';

  @override
  String get onlyYouCanAdd => '曲を追加できるのは自分だけになった';

  @override
  String get joinSharedPlaylistBody => '友だちからもらった招待リンクを貼り付けてね。2人とも曲を追加できるようになる。';

  @override
  String get inviteLink => '招待リンク';

  @override
  String get notAnInviteLink => 'それは招待リンクじゃない';

  @override
  String get join => '参加';

  @override
  String unfollowedName(String name) {
    return '$name のフォローを外した';
  }

  @override
  String followingName(String name) {
    return '$name をフォローした';
  }

  @override
  String get downloadFailedTryAgain => 'ダウンロードに失敗しました。もう一度試してください';

  @override
  String downloadHoldTooltip(String format) {
    return 'ダウンロード\n長押しで今すぐ $format でダウンロード';
  }

  @override
  String downloadingIn(String format) {
    return '$format でダウンロード中…';
  }

  @override
  String downloadingTitle(String title) {
    return '$title をダウンロード中…';
  }

  @override
  String get thisMonth => '今月';

  @override
  String get thisYear => '今年';

  @override
  String get allTime => 'これまで全部';

  @override
  String get monthJanuary => '1月';

  @override
  String get monthFebruary => '2月';

  @override
  String get monthMarch => '3月';

  @override
  String get monthApril => '4月';

  @override
  String get monthMay => '5月';

  @override
  String get monthJune => '6月';

  @override
  String get monthJuly => '7月';

  @override
  String get monthAugust => '8月';

  @override
  String get monthSeptember => '9月';

  @override
  String get monthOctober => '10月';

  @override
  String get monthNovember => '11月';

  @override
  String get monthDecember => '12月';

  @override
  String get monthInitials => '1 2 3 4 5 6 7 8 9 10 11 12';

  @override
  String monthYear(String month, String year) {
    return '$year年$month';
  }

  @override
  String monthDay(String month, String day) {
    return '$month$day日';
  }

  @override
  String get durZero => '0分';

  @override
  String get durOneMin => '1分';

  @override
  String durMin(String m) {
    return '$m分';
  }

  @override
  String durHours(String h) {
    return '$h時間';
  }

  @override
  String durHoursMin(String h, String m) {
    return '$h時間$m分';
  }

  @override
  String wrapSoFar(String month) {
    return '$month（ここまで）';
  }

  @override
  String get playFewSongsWrap => '何曲か聴くと Wrap が見られる。';

  @override
  String notEnoughForWrap(String month) {
    return '$monthは Wrap を作れるほど聴いてない。';
  }

  @override
  String wrapCaption(String month, String listened, String song, String artist) {
    return 'Riflay での$month：音楽を$listened。トップソング：$song。トップアーティスト：$artist。';
  }

  @override
  String wrapCaptionStreak(int count) {
    return '🔥 $count日連続。';
  }

  @override
  String savedFile(String file) {
    return '$file を保存した';
  }

  @override
  String get couldntSaveImage => '画像を保存できませんでした';

  @override
  String savedCaptionCopied(String file) {
    return '$file を保存して、キャプションをコピーした';
  }

  @override
  String get saveImage => '画像を保存';

  @override
  String get weekdayMonday => '月曜日';

  @override
  String get weekdayTuesday => '火曜日';

  @override
  String get weekdayWednesday => '水曜日';

  @override
  String get weekdayThursday => '木曜日';

  @override
  String get weekdayFriday => '金曜日';

  @override
  String get weekdaySaturday => '土曜日';

  @override
  String get weekdaySunday => '日曜日';

  @override
  String weekdayMonthDay(String weekday, String month, String day) {
    return '$month$day日（$weekday）';
  }

  @override
  String get wrapSoFarKicker => 'ここまでの Wrap';

  @override
  String get wrapMonthlyKicker => '今月の Wrap';

  @override
  String wrapMonthInMusic(String month) {
    return '音楽で振り返る$month';
  }

  @override
  String wrapUpTo(String day) {
    return '$dayまで';
  }

  @override
  String get wrapListenedFor => '聴いた時間';

  @override
  String wrapAcross(int count, String month) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$monthに$count回再生。');
    return '$_temp0';
  }

  @override
  String wrapAcrossSoFar(int count, String month) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$monthはここまで$count回再生。');
    return '$_temp0';
  }

  @override
  String wrapSummary(int songs, int artists, String song, String artist) {
    return 'トップソング：$song\nトップアーティスト：$artist\n$songs曲、アーティスト$artists組';
  }

  @override
  String get wrapYouPlayed => '聴いた曲';

  @override
  String songsPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲');
    return '$_temp0';
  }

  @override
  String wrapByArtists(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'アーティストは$count組。');
    return '$_temp0';
  }

  @override
  String get wrapTopSong => 'トップソング';

  @override
  String playsPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count回再生');
    return '$_temp0';
  }

  @override
  String get wrapTopSongs => 'トップソング一覧';

  @override
  String get wrapTopArtist => 'トップアーティスト';

  @override
  String get wrapTopArtists => 'トップアーティスト一覧';

  @override
  String get wrapTopAlbum => 'トップアルバム';

  @override
  String get wrapBiggestDay => 'いちばん聴いた日';

  @override
  String wrapOfMusic(String listened) {
    return '音楽を$listened。';
  }

  @override
  String get wrapStreakGoing => 'ストリーク継続中';

  @override
  String get wrapLongestStreak => '最長ストリーク';

  @override
  String daysInARow(int count) {
    return '$count日連続';
  }

  @override
  String wrapListenedOnDays(int listened, int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count日のうち$listened日聴いた。');
    return '$_temp0';
  }

  @override
  String wrapListenedOnDaysSoFar(int listened, int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'ここまで$count日のうち$listened日聴いた。');
    return '$_temp0';
  }

  @override
  String get wrapMostReplayed => 'いちばんリピートした曲';

  @override
  String wrapPlayedTimesOn(String artist, int count, String day) {
    return '$artist\n$dayに$count回再生。';
  }

  @override
  String get wrapTheme => 'テーマ';

  @override
  String get wrapThemeTitle => 'Wrap のテーマ';

  @override
  String get wrapThemeCover => 'カバーの光';

  @override
  String get wrapThemeCoverColors => 'カバーの色';

  @override
  String get wrapThemeNeon => 'ネオン';

  @override
  String get wrapThemeVaporwave => 'ヴェイパーウェイヴ';

  @override
  String get wrapThemeEditorial => 'マガジン';

  @override
  String get wrapThemeCassette => 'カセット';

  @override
  String get wrapThemeVinyl => 'レコード';

  @override
  String get wrapThemePoster => '80年代ポスター';

  @override
  String get wrapThemeMono => 'モノクロ';

  @override
  String get wrapThemePastel => 'パステル';

  @override
  String get wrapThemeGalaxy => '銀河';

  @override
  String get wrapThemeRiso => 'リソグラフ';

  @override
  String get wrapThemeTerminal => 'ターミナル';

  @override
  String get wrapThemeAurora => 'オーロラ';

  @override
  String get wrapNext => '次へ';

  @override
  String get wrapShareStory => 'このストーリーをシェア';

  @override
  String wrapSetupTime(String month) {
    return '$monthは音楽とたくさん過ごしました';
  }

  @override
  String get wrapSetupTimeSub => 'ちゃんと数えておきました。';

  @override
  String get wrapSetupSong => '何度も戻ってきた曲がひとつ';

  @override
  String get wrapSetupSongSub => 'どの曲かわかりますか？';

  @override
  String get wrapSetupArtist => 'そして際立ったアーティストがひとり';

  @override
  String get wrapSetupArtistSub => 'もうわかりますよね。';

  @override
  String get wrapQuizRight => '正解です。';

  @override
  String get wrapQuizWrong => 'おしい。';

  @override
  String get wrapSetupAge => 'あなたの音楽の好みは何歳？';

  @override
  String get wrapSetupAgeSub => '予想してみて。';

  @override
  String wrapQuizYears(int age) {
    return '$age歳';
  }

  @override
  String get wrapNewThisMonth => '今月の新顔';

  @override
  String get wrapYearlyKicker => '今年の Wrap';

  @override
  String get wrapNewThisYear => '今年はじめて聴いた曲';

  @override
  String wrapLongestStreakOf(String year) {
    return '$year 年の最長ストリーク';
  }

  @override
  String get yourYearlyWraps => '年間 Wrap';

  @override
  String get thisYearUpToNow => '今年、ここまで';

  @override
  String newSongsPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '新しい曲$count曲');
    return '$_temp0';
  }

  @override
  String get wrapStayedWithKnown => '知ってる曲をずっと聴いてた。';

  @override
  String get wrapNeverPlayed => '今まで聴いたことのなかった曲。';

  @override
  String wrapNewCount(int count) {
    return '、新しい曲$count曲';
  }

  @override
  String get madeWithRiflay => 'Riflay で作成';

  @override
  String get yourListening => 'リスニング';

  @override
  String get yourListeningBody => '30秒以上聴いた曲から計算してる。データはこの端末だけに残る。';

  @override
  String get listeningTime => '聴いた時間';

  @override
  String get topSongs => 'トップソング';

  @override
  String get topArtists => 'トップアーティスト';

  @override
  String get topAlbums => 'トップアルバム';

  @override
  String get yourMonthlyWraps => '毎月の Wrap';

  @override
  String get thisMonthUpToNow => '今月の今まで';

  @override
  String get playFewSongsWrapShort => '何曲か聴くと Wrap が見られる';

  @override
  String couldntFindSong(String title) {
    return '$title が見つかりませんでした';
  }

  @override
  String get statsNothingYet => 'まだ何もない。30秒以上聴いた曲がここに出てくる。';

  @override
  String get historyOff => '再生履歴がオフになってる。「設定 › ライブラリとダウンロード › 再生履歴と Wrap」でオンにしてね。';

  @override
  String listeningTimeChart(String bars) {
    return '聴いた時間のグラフ。$bars';
  }

  @override
  String listeningWith(String host) {
    return '$host と一緒に聴いてる';
  }

  @override
  String get aFriend => '友だち';

  @override
  String get hosting => 'ホスト中';

  @override
  String get publicRooms => '公開ルーム';

  @override
  String get publicRoomsHint => 'どこかの誰かがみんなに開いたルーム。タップして一緒に聴けます。';

  @override
  String get lookingForPublicRooms => '公開ルームを探しています…';

  @override
  String get noPublicRooms => 'いま公開ルームはありません。「どこでも」でセッションを始めて、公開ルームをオンにしましょう。';

  @override
  String get publicRoomsUnreachable => 'いま公開ルームに接続できません。';

  @override
  String get publicRoom => '公開ルーム';

  @override
  String get publicRoomSubtitle => 'Riflay を使う誰もがこのルーム、あなたの名前と曲を見て、参加できます';

  @override
  String get askToJoin => '参加前に承認する';

  @override
  String get askToJoinSubtitle => '一人ずつあなたが承認します';

  @override
  String get roomLimit => '人数制限';

  @override
  String get noLimit => '制限なし';

  @override
  String guestsLimit(int count) {
    return '$count人';
  }

  @override
  String nameWantsToJoin(String name) {
    return '$nameさんが参加を希望しています';
  }

  @override
  String get letIn => '許可';

  @override
  String get decline => '拒否';

  @override
  String get waitingToBeLetIn => 'ホストの承認を待っています…';

  @override
  String get joinDeclined => 'ホストに参加を断られました。';

  @override
  String get roomFull => 'このルームは満員です。';

  @override
  String get roomFullShort => '満員';

  @override
  String get askFirstShort => '承認制';

  @override
  String get removedFromRoom => 'ホストによってルームから外されました。';

  @override
  String get removeFromRoom => 'ルームから外す';

  @override
  String get blockFromRoom => 'このセッション中はブロック';

  @override
  String get hideRoom => 'このルームを非表示';

  @override
  String whatsNewIn(String version) {
    return 'Riflay $version の新機能';
  }

  @override
  String listeningCount(int count) {
    return '$count人が聴いてる';
  }

  @override
  String get couldntConnect => '接続できませんでした。もう一度試してください。';

  @override
  String get listenTogetherIntro => '友だちと一緒に YouTube の曲を聴こう。';

  @override
  String get yourName => '名前';

  @override
  String get yourNameHelper => '参加したりセッションを始めたりすると、友だちに表示される';

  @override
  String get enterNameFirst => '先に名前を入れてね';

  @override
  String get sameWifi => '同じ Wi-Fi';

  @override
  String get anywhere => 'どこからでも';

  @override
  String get anywhereNote => '無料の公開サーバー経由でつなぐ。すべて暗号化されてるけど、新しい機能なのでつながらないこともある。';

  @override
  String get sameWifiNote => '全員が同じ Wi-Fi につながってる必要がある。';

  @override
  String get startSession => 'セッションを始める';

  @override
  String get scanQr => 'QR コードを読み取る';

  @override
  String get onThisWifi => 'この Wi-Fi で';

  @override
  String get lookingForSessions => 'このネットワークのセッションを探してる…';

  @override
  String get tapToJoin => 'タップで参加';

  @override
  String get haveACode => 'コードを持ってる？';

  @override
  String get joinCodeAnywhere => 'どこにいる友だちでも、このコードで参加できる。';

  @override
  String get joinCodeWifi => '同じ Wi-Fi の友だちは、このコードで参加できる。';

  @override
  String get showQr => 'QR コードを表示';

  @override
  String get listening => '聴いてる人';

  @override
  String get nobodyJoined => 'まだ誰も参加してない。';

  @override
  String get letFriendsAdd => '友だちに曲の追加を許可';

  @override
  String get letFriendsAddSubtitle => '友だちが再生した曲が、来た順にキューに入る';

  @override
  String get letFriendsSeek => '友だちにシークを許可';

  @override
  String get letFriendsSeekSubtitle => '全員の再生位置が変わる';

  @override
  String get youPickSongs => '曲を選ぶのは自分。YouTube の曲を再生すれば、みんなもついてくる。';

  @override
  String get endSession => 'セッションを終了';

  @override
  String waitingForHost(String host) {
    return '$host が何か再生するのを待ってる。';
  }

  @override
  String hostPlayingOwnFiles(String host) {
    return '$host は自分のファイルの曲を再生中。YouTube の曲を再生したら続きが流れる。';
  }

  @override
  String playGoesToHostQueue(String host) {
    return 'YouTube の曲を再生すると、$host のキューに入る。';
  }

  @override
  String hostNotTakingSongs(String host) {
    return '$host は今は曲を受け付けてない。';
  }

  @override
  String get host => 'ホスト';

  @override
  String get upNext => '次の曲';

  @override
  String get seekForEveryone => 'プレイヤーのシークバーで全員の再生位置を動かせる。';

  @override
  String get onlyHostSeeks => 'シークできるのはホストだけ。';

  @override
  String get leave => '退出';

  @override
  String spMixerResamples(String dacRate, String songRate) {
    return 'Riflay は音に手を加えてないけど、システムのミキサーが DAC を $songRate じゃなく $dacRate で動かしてる。';
  }

  @override
  String get spFixedRateOutputs => 'iPhone、iPad、Bluetooth の出力はレート固定。USB DAC ならたいてい曲ごとに合わせる。';

  @override
  String get spTurnOnBitPerfect => 'そのまま送るなら「設定 › サウンド › 出力と音質」で Bit-perfect モードをオンにしてね。';

  @override
  String get spMixerMayResample => 'Riflay では何も音を変えてないけど、システムのミキサーがリサンプリングするかもしれない。';

  @override
  String get spIosAlwaysMixes => 'iOS は常に音をミックスするので、ここでは Bit-perfect にならない。';

  @override
  String get spForBitPerfectExclusive =>
      'Bit-perfect にするなら「設定 › サウンド › 出力と音質」で Bit-perfect モードと排他モードをオンにしてね（その間ほかのアプリは鳴らない）。';

  @override
  String get spForBitPerfect => 'Bit-perfect にするなら「設定 › サウンド › 出力と音質」で Bit-perfect モードをオンにしてね。';

  @override
  String get spDsdToPcmExclusive =>
      'DSD は高レートの PCM にデコードされる。DSD のまま DAC に送るなら「設定 › サウンド › 出力と音質」で Bit-perfect モード、排他モード、ネイティブ DSD（DoP）をオンにしてね。';

  @override
  String get spDsdToPcmHowTo =>
      'DSD は高レートの PCM にデコードされる。DSD のまま DAC に送るなら「設定 › サウンド › 出力と音質」で Bit-perfect モードとネイティブ DSD（DoP）をオンにしてね。';

  @override
  String spUsbDacRateUnsupported(String dac, String songRate, String outRate) {
    return '$dac は $songRate に対応してないので、Android が $outRate で再生してる。';
  }

  @override
  String get qualityLossy => '非可逆';

  @override
  String get qualityLossless => 'ロスレス';

  @override
  String get nativeDsd2 => 'ネイティブ DSD';

  @override
  String get spNativeDsdBody =>
      'DSD のストリームが DoP に包まれてそのまま DAC に届く。DoP 対応の DAC なら DSD と表示され、非対応だとかすかなノイズが出る（そのときはネイティブ DSD をオフにしてね）。';

  @override
  String get spDopChanged => 'DoP が変えられてる';

  @override
  String get spDopChangedBody =>
      'Riflay と DAC の間で何かがサンプルを変えてるので、DAC が DSD だと認識できない。「設定 › サウンド › 出力と音質」で direct の出力を選んでね。';

  @override
  String spUsbBitPerfect(String dac) {
    return 'USB DAC、Bit-perfect（Android 14）：すべてのサンプルがファイルのまま $dac に届く。';
  }

  @override
  String get spNotBitPerfect => 'Bit-perfect じゃない';

  @override
  String get spBitPerfectBody => 'すべてのサンプルがファイルのまま DAC に届く。';

  @override
  String get spResampledByMixer => 'システムのミキサーがリサンプリング';

  @override
  String get spLosslessToMixer => 'システムのミキサーまではロスレス';

  @override
  String get spDsdConverted => 'DSD を PCM に変換';

  @override
  String get spDsdIos => 'DSD は高レートの PCM にデコードされる。iOS は DSD を DSD のまま DAC に送れない。';

  @override
  String get spProcessed => '加工あり';

  @override
  String get spProcessedBody => '下のどれかがサンプルを変えてる。それが狙いなら問題なし。';

  @override
  String get spSource => 'ソース';

  @override
  String get spLosslessParen => '（ロスレス）';

  @override
  String get spDecoded => 'デコード';

  @override
  String spPadded(int bits) {
    return '（${bits}bit、ロスレスで補完）';
  }

  @override
  String get spUntouched => '100%（そのまま）';

  @override
  String get spMuted => 'ミュート';

  @override
  String spLevelingYoutube(String gain) {
    return 'YouTube のラウドネス、$gain';
  }

  @override
  String get spLevelingNoData => 'この曲にはラウドネス情報がないため、そのままです';

  @override
  String get spClipProtection => 'クリップ保護';

  @override
  String get spClipProtectionBody => 'フルスケールを超えたピークを切らずになめらかに抑える';

  @override
  String get spResampled => 'リサンプリング';

  @override
  String get spDacReceives => 'DAC が受け取るもの';

  @override
  String get spMono => 'モノラル';

  @override
  String get spStereo => 'ステレオ';

  @override
  String spChannels(String count) {
    return '$countチャンネル';
  }

  @override
  String get spPipewire => 'PipeWire（システムのミキサー）';

  @override
  String get spPulse => 'PulseAudio（システムのミキサー）';

  @override
  String get spAlsaDirect => 'ALSA、ハードウェアに直接';

  @override
  String get spWasapiExclusive => 'WASAPI 排他';

  @override
  String get spWasapiShared => 'WASAPI 共有';

  @override
  String get spAndroidMixer => 'Android のミキサー';

  @override
  String get spAndroidMixerParen => '（Android のミキサー）';

  @override
  String get spIosSession => 'iOS のオーディオセッション（システムのミキサー）';

  @override
  String get spMeasureOutput => '出力を測定';

  @override
  String get spMeasureOutputBody =>
      'Riflay が PipeWire に送る音を 10 秒録音し、曲そのものとサンプル単位で比べます。録音はデジタルです。Riflay とシステムのミキサーがサンプルを変えたかは分かりますが、DAC のアナログ出力は分かりません。';

  @override
  String get spMeasure => '測定';

  @override
  String get spMeasureAgain => 'もう一度測定';

  @override
  String spMeasureRecording(String seconds, String total) {
    return '録音中… $seconds / $total 秒';
  }

  @override
  String get spMeasureDecoding => '曲をデコード中…';

  @override
  String get spMeasureComparing => '比較中…';

  @override
  String spNotBitPerfectShare(String share) {
    return 'ビットパーフェクトではない $share';
  }

  @override
  String get spGain => 'ゲイン';

  @override
  String get spPhaseOffset => '位相オフセット';

  @override
  String get spDifferenceRms => '差分 (rms)';

  @override
  String get spCorrelatedNull => '相関ヌル';

  @override
  String get spClockDrift => 'クロックドリフト';

  @override
  String get spFitQuality => 'フィット品質';

  @override
  String get spFitExcellent => '非常に良い';

  @override
  String get spFitGood => '良い';

  @override
  String get spFitPoor => '悪い';

  @override
  String spMeasuredAt(String seconds, String rate) {
    return '$rate、PipeWire の 32-bit float で $seconds 秒を比較';
  }

  @override
  String get spMeasureNoRecorder => 'PipeWire の pw-record がインストールされていません。';

  @override
  String get spMeasureNoStream => 'PipeWire で Riflay の音が再生されていません。曲を再生してもう一度お試しください。';

  @override
  String get spMeasureTwoStreams => '2 曲がクロスフェード中です。少し待ってからお試しください。';

  @override
  String get spMeasureSongMoved => '録音中に曲が一時停止・移動・変更されました。そのまま再生してもう一度お試しください。';

  @override
  String get spMeasureNoSource => '比較のために曲をもう一度デコードできませんでした。';

  @override
  String get spMeasureNoMatch => '出力が曲と一致しませんでした（無音か、別の音）。';

  @override
  String get couldntOpenBrowser => 'ブラウザを開けませんでした。';

  @override
  String versionNamed(String version) {
    return 'バージョン $version';
  }

  @override
  String get version => 'バージョン';

  @override
  String get copy => 'コピー';

  @override
  String get copied => 'コピーした';

  @override
  String get whatsNew => '新機能';

  @override
  String get whatsNewSubtitle => 'リリースノートと各プラットフォームのダウンロード';

  @override
  String get reportProblem => '問題を報告';

  @override
  String get reportProblemSubtitle => '新しい issue を開く。バージョン情報を貼り付けてね';

  @override
  String get supportArtists => 'アーティストを応援';

  @override
  String get supportArtistsSubtitle => '音楽を楽しんでる？ YouTube Music Premium なら作り手に収益が届く';

  @override
  String get supportRiflay => 'Riflay を応援';

  @override
  String get supportRiflaySubtitle => 'Tako でギフトを送って開発を応援';

  @override
  String get supportPromptTitle => 'Riflayを応援';

  @override
  String get supportPromptBody =>
      'こんにちは、Riflayを作っているAraryaです。毎日の音楽にRiflayが役立っているなら、ギフトやGitHubのスターで開発を応援してください。ありがとうございます！';

  @override
  String get supportPromptDonate => 'ギフトを送る';

  @override
  String get supportPromptStar => 'GitHubでスター';

  @override
  String get supportPromptNever => '今後表示しない';

  @override
  String get sourceCode => 'ソースコード';

  @override
  String get sourceCodeSubtitle => 'Riflay はオープンソース。GitHub にある';

  @override
  String get licence => 'ライセンス';

  @override
  String get openSourceLicences => 'オープンソースライセンス';

  @override
  String get openSourceLicencesSubtitle => 'Riflay が使ってるライブラリ';

  @override
  String get scrobbleBody => '半分（または4分）を過ぎるまで聴いた曲が、そっちのプロフィールに記録される。オフラインで聴いた分は、オンラインに戻ったら送られる。';

  @override
  String get connect => '接続';

  @override
  String get notConnected => '未接続';

  @override
  String connectedAs(String user) {
    return '$user として接続中';
  }

  @override
  String get connected => '接続済み';

  @override
  String get noNewListens => '取り込む新しい再生記録はない';

  @override
  String listensAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '再生記録を$count件、履歴に追加した');
    return '$_temp0';
  }

  @override
  String serviceSignedOut(String service) {
    return '$service からログアウトされました。もう一度接続してください。';
  }

  @override
  String couldntReachService(String service) {
    return '$service に接続できませんでした。もう一度試してください。';
  }

  @override
  String readingListens(String count) {
    return '再生記録を読み込み中：今$count件';
  }

  @override
  String get turnOnHistoryFirst => '先に「ライブラリとダウンロード」で再生履歴をオンにしてね。';

  @override
  String get bringInBody => 'ほかで聴いた曲を統計、Wrap、よく聴く曲に追加する。もうあるものはスキップ。';

  @override
  String bringInHistory(String service) {
    return '$service の履歴を取り込む';
  }

  @override
  String get stop => '停止';

  @override
  String get bringIn => '取り込む';

  @override
  String connectService(String service) {
    return '$service に接続';
  }

  @override
  String get listenBrainzTokenBody => 'ListenBrainz の設定からユーザートークンをコピーして、ここに貼り付けてね。';

  @override
  String get openListenBrainzSettings => 'ListenBrainz の設定を開く';

  @override
  String get userToken => 'ユーザートークン';

  @override
  String get signInTooLong => 'ログインに時間がかかりすぎました。もう一度試してください。';

  @override
  String get lastfmDidntFinish => 'Last.fm のログインが完了しませんでした。もう一度試してください。';

  @override
  String get lastfmAllowBody => 'ブラウザで開いた Last.fm のページで Riflay を許可してね。許可したらこれは自動で閉じる。';

  @override
  String get openLastfmAgain => 'Last.fm をもう一度開く';

  @override
  String get spotifyReadFailed => '今は Spotify のライブラリを読み込めませんでした。あとでもう一度試してください。';

  @override
  String get needsWebkit => 'ログインには WebKitGTK（webkit2gtk-4.1）が必要です。インストールして Riflay を再起動してください。';

  @override
  String get spotifySignInUnavailable => 'ここでは Spotify にログインできません。';

  @override
  String get spotifyIntro => 'Spotify のプレイリスト、お気に入りの曲、アルバムを Riflay にコピーしよう。';

  @override
  String get spotifyReadOnly => 'Riflay はライブラリを読むだけ。Spotify のアカウントは一切変えない。';

  @override
  String get signInWithSpotify => 'Spotify でログイン';

  @override
  String get playlistsGoToYt => 'プレイリストは YouTube Music のライブラリに入る。';

  @override
  String get playlistsBecomeRiflay => 'プレイリストは Riflay のプレイリストになる。';

  @override
  String get signedInToSpotify => 'Spotify にログイン中';

  @override
  String get signOut => 'ログアウト';

  @override
  String get nothingHereYet => 'まだ何もない。';

  @override
  String get imported => '取り込み済み';

  @override
  String get importAll => 'すべて取り込む';

  @override
  String importCount(String count) {
    return '$count件を取り込む';
  }

  @override
  String get import => '取り込む';

  @override
  String get importing => '取り込み中';

  @override
  String get stopping => '停止中…';

  @override
  String findingSongsInYt(String matched, String total) {
    return 'YouTube Music で曲を検索中：$total曲中$matched曲';
  }

  @override
  String get findingArtistInYt => 'YouTube Music でアーティストを検索中…';

  @override
  String get readingTheSongs => '曲を読み込み中…';

  @override
  String importedOf(String done, String total) {
    return '$total件中$done件を取り込んだ';
  }

  @override
  String get youStoppedImport => '取り込みを止めた。';

  @override
  String get pronunciation => '読み方';

  @override
  String get translation => '翻訳';

  @override
  String get copyLyrics => '歌詞をコピー';

  @override
  String get adjustTiming => 'タイミングを調整';

  @override
  String get adjustVideoTiming => '動画のタイミングを調整';

  @override
  String get adjustVideoTimingBody => '曲や歌詞に合うように動画を早めたり遅らせたりできます。1回押すと0.5秒ずつ調整されます。リセットすると自動調整に戻ります。';

  @override
  String get removeMyLyrics => '自分の歌詞を削除';

  @override
  String get playerOptions => 'プレイヤーのオプション';

  @override
  String get chooseLyricsFile => '歌詞ファイルを選ぶ';

  @override
  String get lyricsFileTooBig => '歌詞にしては大きすぎるファイルです。';

  @override
  String get yourLyricsInUse => '自分の歌詞を使ってる';

  @override
  String get couldntReadFile => 'そのファイルを読み込めませんでした。';

  @override
  String get couldntRemoveLyrics => '自分の歌詞を削除できませんでした。';

  @override
  String get onTime => 'ぴったり';

  @override
  String secondsEarlier(String seconds) {
    return '$seconds秒早く';
  }

  @override
  String secondsLater(String seconds) {
    return '$seconds秒遅く';
  }

  @override
  String get adjustTimingBody => '歌詞が早すぎたり遅すぎたりするなら、曲に合うまでずらしてね。';

  @override
  String get earlier => '早く';

  @override
  String get later => '遅く';

  @override
  String get lyricsCopied => '歌詞をコピーした';

  @override
  String get couldntTranslateLyrics => 'この歌詞を翻訳できませんでした。ネット接続を確認してください。';

  @override
  String get privacyPublicLabel => '公開';

  @override
  String get privacyUnlistedLabel => '限定公開';

  @override
  String get privacyPrivateLabel => '非公開';

  @override
  String joinedPlaylist(String title) {
    return '「$title」に参加した';
  }

  @override
  String get thePlaylist => 'プレイリスト';

  @override
  String get sharedPlaylist => '共有プレイリスト';

  @override
  String get ytSignInPrompt => 'YouTube Music にログインすると、お気に入りの曲、プレイリスト、履歴を追加できる。';

  @override
  String get signingIn => 'ログイン中…';

  @override
  String get ytLoadFailed => 'YouTube Music を読み込めませんでした。ネット接続を確認してください。';

  @override
  String get playlistLoadFailed => 'このプレイリストを読み込めませんでした。ネット接続を確認してください。';

  @override
  String playlistIsNow(String privacy) {
    return 'プレイリストを$privacyにした';
  }

  @override
  String deleteYtPlaylistBody(String title) {
    return '「$title」が YouTube Music のライブラリから削除されます。元に戻せません。';
  }

  @override
  String get shared => '共有中';

  @override
  String makePrivacy(String privacy) {
    return '$privacyにする';
  }

  @override
  String get chooseDownloadsFolder => 'ダウンロードの保存先を選ぶ';

  @override
  String get bestSoundNote => '曲ごとに YouTube にある一番いい音。';

  @override
  String get smallerFilesNote => 'ファイルは小さめ、音の厚みは少し落ちる。';

  @override
  String closestVersionNote(String base) {
    return '${base}YouTube にある一番近いものを使う。';
  }

  @override
  String get whatToSave => '保存するもの';

  @override
  String get saveAs => '保存形式';

  @override
  String get saveAsVideoNote => 'MVを音声つきで。MVがない曲は音声で保存。';

  @override
  String get saveAsAudioNote => '音声だけ。MVも残すなら「動画」を選んでね。';

  @override
  String get videoFormat => '動画の形式';

  @override
  String get size => 'サイズ';

  @override
  String get videoSizeNote => '選んだ高さまでで、動画にある一番高い解像度。1080p ならファイルが大きすぎず、くっきり見える。';

  @override
  String get bestAvailable => '最高画質';

  @override
  String heightRecommended(String height) {
    return '${height}p（おすすめ）';
  }

  @override
  String get format => '形式';

  @override
  String flacUnavailable(String about) {
    return '$about\nこの端末では FLAC を使えない。';
  }

  @override
  String get bitDepthSampleRate => 'ビット深度とサンプルレート';

  @override
  String get bitrate => 'ビットレート';

  @override
  String get askEveryTime => '毎回聞く';

  @override
  String get askEveryTimeSubtitle => '曲をダウンロードするたびに形式と音質を選ぶ。';

  @override
  String get where => '保存先';

  @override
  String get downloadOverMobile => 'モバイルデータでダウンロード';

  @override
  String get downloadOverMobileOn => 'Wi-Fi だけじゃなく、モバイルデータでもダウンロードする。';

  @override
  String get downloadOverMobileOff => 'Wi-Fi になるまで待つので、データ通信量を使わない。';

  @override
  String get downloadsFolder => 'ダウンロードフォルダ';

  @override
  String phoneDownloadsFixed(String path) {
    return '$path\nスマホでは Riflay 専用の領域に保存するので、変えられない。';
  }

  @override
  String get downloadsFolderUnusable => 'そのフォルダには保存できない。Android では Download か Documents の中のフォルダを選んで。';

  @override
  String get openFolder => 'フォルダを開く';

  @override
  String get ytDlp => 'YouTube ダウンローダー（yt-dlp）';

  @override
  String get ytDlpMissing => '見つからない。YouTube からダウンロードするならインストールしてね（例：pacman -S yt-dlp）。';

  @override
  String get installed => 'インストール済み';

  @override
  String get noExtensionsYet => '拡張機能はまだない';

  @override
  String get available => '利用可能';

  @override
  String get reading => '読み込み中…';

  @override
  String get install => 'インストール';

  @override
  String get scPlayPause => '再生／一時停止';

  @override
  String get scNext => '次の曲';

  @override
  String get scPrevious => '前の曲';

  @override
  String get scVolumeUp => '音量を上げる';

  @override
  String get scVolumeDown => '音量を下げる';

  @override
  String get scBack => '戻る';

  @override
  String get scForward => '進む';

  @override
  String get scPasteLink => 'コピーした YouTube のリンクを取り込む';

  @override
  String get scFullScreen => '全画面プレイヤー';

  @override
  String get scHelp => 'この一覧を表示';

  @override
  String get scSlashOr => '? または Ctrl+/';

  @override
  String get saveABackup => 'バックアップを保存';

  @override
  String get backupSaved => 'バックアップを保存した';

  @override
  String get couldntSaveBackup => 'バックアップを保存できませんでした。';

  @override
  String get chooseBackup => 'Riflay のバックアップを選ぶ';

  @override
  String get backupNeedsNewer => 'このバックアップには新しい Riflay が必要です。';

  @override
  String get notABackup => 'それは Riflay のバックアップファイルじゃありません。';

  @override
  String get restoreBackupQuestion => 'このバックアップを復元しますか？';

  @override
  String restoreBackupBody(int playlists, int plays, int lyrics, String made) {
    return '$madeプレイリスト$playlists個、再生履歴$plays回分、歌詞ファイル$lyrics個が入ってます。この端末の設定、プレイリスト、履歴は置き換わります。ログイン情報はそのまま残ります。';
  }

  @override
  String get restore => '復元';

  @override
  String get couldntRestoreBackup => 'バックアップを復元できませんでした。';

  @override
  String get backupRestored => 'バックアップを復元した';

  @override
  String get backupRestoredIos => '仕上げに、アプリスイッチャーで Riflay を閉じてから開き直してください。';

  @override
  String get backupRestoredDesktop => 'Riflay を閉じます。仕上げにもう一度開いてください。';

  @override
  String get closeRiflay => 'Riflay を閉じる';

  @override
  String madeOn(String date) {
    return '$dateに作成。';
  }

  @override
  String get saveABackupSubtitle => '設定、プレイリスト、再生履歴、自分の歌詞をひとつのファイルに。ログイン情報は含まない。';

  @override
  String get restoreABackup => 'バックアップを復元';

  @override
  String get restoreABackupSubtitle => 'この端末か新しい端末で元に戻せる。';

  @override
  String dupRemovedSomeFailed(int removed, int failed) {
    return '$removed個のコピーを外しました。$failed個のファイルは削除できませんでした。';
  }

  @override
  String dupRemovedAndDeleted(int removed, int deleted, String size) {
    return '$removed個のコピーを外して$deleted個のファイルを削除し、$size空いた。';
  }

  @override
  String dupRemovedFromLibrary(int removed) {
    return 'ライブラリから$removed個のコピーを外した。';
  }

  @override
  String get songsYouHaveTwice => '重複してる曲';

  @override
  String get lookingThroughLibrary => 'ライブラリを調べてる…';

  @override
  String get noDuplicates => 'ライブラリに重複してる曲はない。';

  @override
  String get duplicatesBody => '同じ曲が複数のファイルにある。それぞれ一番いいコピーを選んであるので、変えたければ選び直して、残りを外してね。';

  @override
  String get nothingToRemove => '外すものはない';

  @override
  String removeExtraCopies(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '余分なコピー$count個を外す');
    return '$_temp0';
  }

  @override
  String upToCanBeFreed(String size) {
    return '最大$size空けられる。';
  }

  @override
  String get chooseOne => 'ひとつ選ぶ';

  @override
  String get keepAll => '全部残す';

  @override
  String get bestQuality => '最高音質';

  @override
  String get downloadedByRiflay => 'Riflay でダウンロード';

  @override
  String get yourFile => '自分のファイル';

  @override
  String get keep => '残す';

  @override
  String removeCopiesQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count個のコピーを外しますか？');
    return '$_temp0';
  }

  @override
  String get removeCopiesBody => 'ライブラリから外れて、残すコピーはそのまま。外したコピーが入ってたプレイリストは、残すほうを使う。';

  @override
  String get alsoDeleteFiles => 'この端末からファイルも削除する';

  @override
  String freesSize(String size) {
    return '$size空きます。削除したファイルは元に戻せません。';
  }

  @override
  String ownFilesCount(int count) {
    return '自分のファイル$count個';
  }

  @override
  String downloadsRiflaySaved(int count) {
    return 'Riflay がダウンロードしたもの$count個';
  }

  @override
  String get listAnd => 'と';

  @override
  String filesUsedElsewhere(int count) {
    return '$count個のファイルはほかの曲が使ってるので残る。';
  }

  @override
  String get deleteFiles => 'ファイルを削除';

  @override
  String couldntPlay(String title) {
    return '$title を再生できませんでした。インターネット接続、またはファイルがまだあるかを確認して、もう一度試してください。';
  }

  @override
  String get ytSearchFailed => 'YouTube の検索に失敗しました。接続を確認してください。';

  @override
  String get noYtResults => 'YouTube の結果はない。';

  @override
  String get ytSearchSource => 'YouTube 検索';

  @override
  String get topResult => 'トップの結果';

  @override
  String get nothingFound => '何も見つからない。';

  @override
  String get noYtVideos => 'YouTube の動画は見つからない。';

  @override
  String get ytVideosSource => 'YouTube の動画';

  @override
  String get couldntReadSongInfo => 'この曲の情報を読み込めませんでした';

  @override
  String get saved => '保存した';

  @override
  String get couldntSaveChanges => '変更を保存できませんでした。端末の空き容量を確認して、もう一度試してください。';

  @override
  String get couldntSaveTags => 'タグを保存できませんでした。ファイルが読み取り専用でないか、他のアプリで開かれていないかを確認して、もう一度試してください。';

  @override
  String get chooseCoverArt => 'ジャケット画像を選ぶ';

  @override
  String get noCoverFound => 'このアルバムのジャケットは見つからなかった';

  @override
  String get couldntReachCoverArchive => 'Cover Art Archive に接続できませんでした';

  @override
  String get changeCover => 'ジャケットを変更';

  @override
  String get playlistCover => 'プレイリストのカバー';

  @override
  String get removeCover => 'カバーを削除';

  @override
  String get playlistCoverUpdated => 'カバーを変更しました';

  @override
  String get playlistCoverRemoved => 'カバーを削除しました';

  @override
  String get couldntUsePicture => 'その画像は使えませんでした';

  @override
  String get searching => '検索中…';

  @override
  String get findOnline => 'ネットで探す';

  @override
  String get largeImageHint => 'くっきりしたジャケットにするなら大きい画像（1000 px 以上）を使ってね。';

  @override
  String get trackNumber => 'トラック';

  @override
  String get discNumber => 'ディスク';

  @override
  String get year => '年';

  @override
  String get genre => 'ジャンル';

  @override
  String get ytSignInAgain => 'もう一度 YouTube Music にログインしてください。';

  @override
  String get ytBusy => 'YouTube Music が混み合ってます。少ししてからもう一度試してください。';

  @override
  String get ytNotAnswering => 'YouTube Music から応答がありません。あとでもう一度試してください。';

  @override
  String get couldntFinishSignIn => 'ログインを完了できませんでした。もう一度試してください。';

  @override
  String get signInDidntFinish => 'ログインが完了しませんでした。もう一度試してください。';

  @override
  String get moodsAndGenres => 'ムードとジャンル';

  @override
  String get performance => 'パフォーマンス';

  @override
  String get keepScreenOn => '画面をつけたままにする';

  @override
  String get keepScreenOnPhone => '画面が勝手に消えないようにする。バッテリーを使う';

  @override
  String get keepScreenOnDesktop => '画面が勝手に消えたりロックされたりしないようにする';

  @override
  String get dontSleepWhilePlaying => '再生中はスリープしない';

  @override
  String get dontSleepSubtitle => '音楽の再生中はパソコンをスリープさせない。画面は消えることがある';

  @override
  String get closeToTray => 'トレイに最小化';

  @override
  String get closeSettings => '閉じるときの設定';

  @override
  String get closeWindow => 'ウィンドウを閉じる';

  @override
  String get noTrayIcons => 'このデスクトップはトレイアイコンを表示しないので、ウィンドウを閉じると Riflay が終了する';

  @override
  String get closeToTraySubtitle => 'ウィンドウを閉じても Riflay はトレイで再生を続ける。終了はトレイアイコンから';

  @override
  String get keepPlayingScreenOff => '画面オフでも再生を続ける';

  @override
  String get batteryExemptOn => 'オン。スマホが Riflay をスリープさせない';

  @override
  String get batteryExemptOff => 'オフ。しばらくするとスマホが音楽を止めるかも';

  @override
  String get allow => '許可';

  @override
  String get openBatterySettings => 'バッテリーの設定を開く';

  @override
  String get keepMusicPlaying => '音楽を流し続ける';

  @override
  String get keepMusicPlayingBody => 'スマホによっては、画面が消えてしばらくすると音楽が止まる。Riflay のバックグラウンド実行を許可すれば再生が続く。あとから設定で変えられる。';

  @override
  String get notNow => '今はしない';

  @override
  String get couldntSaveChangesRetry => '変更を保存できませんでした。もう一度試してください。';

  @override
  String get editSong => '曲を編集';

  @override
  String get artistNamesStay => 'アーティスト名はリリースされたままにしておく。';

  @override
  String get yourLyrics => '自分の歌詞';

  @override
  String get yourLyricsBody => 'ネットで見つけた歌詞の代わりに表示する。行の頭に [01:23.45] みたいな時間をつけると曲に合わせて動く。';

  @override
  String get pasteLyricsHere => 'ここに歌詞を貼り付け';

  @override
  String get addFromFile => 'ファイルから追加';

  @override
  String importedNamed(String title) {
    return '「$title」を取り込んだ';
  }

  @override
  String get pastePlaylistLink => 'Spotify、Apple Music、Deezer、TIDAL、NetEase Cloud Music のプレイリストのリンクを貼り付けてね。';

  @override
  String get becomesYtPlaylist => 'YouTube Music のライブラリのプレイリストになる。';

  @override
  String get becomesRiflayPlaylist => 'YouTube Music の曲で Riflay のプレイリストになる。';

  @override
  String get playlistLink => 'プレイリストのリンク';

  @override
  String get notAPlaylistLink => 'それは Spotify、Apple Music、Deezer、TIDAL、NetEase Cloud Music のプレイリストのリンクじゃない';

  @override
  String get readingPlaylist => 'プレイリストを読み込み中…';

  @override
  String get saving => '保存中…';

  @override
  String songsAddedOf(String saved, String total) {
    return '$total曲中$saved曲を追加した。';
  }

  @override
  String songsAddedOfYt(String saved, String total) {
    return '$total曲中$saved曲を YouTube Music のライブラリに追加した。';
  }

  @override
  String firstSongsOnly(int count, String service) {
    return '$service はログインしないと最初の$count曲しか出さないので、残りは入れられなかった。';
  }

  @override
  String songsNotOnYt(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'YouTube Music にない曲が$count曲：');
    return '$_temp0';
  }

  @override
  String get openPlaylist => 'プレイリストを開く';

  @override
  String get fmtOpusAbout => '同じ音でファイルが一番小さい。Riflay とほとんどのプレイヤーで再生できる。';

  @override
  String get fmtM4aAbout => '一番対応してる機器が多い。ほぼすべてのスマホ、テレビ、スピーカーで再生できる。';

  @override
  String get fmtFlacAbout => 'FLAC が必要なプレイヤーやライブラリ向けのロスレスファイル。YouTube の音をそのまま残すだけで、良くはならない。';

  @override
  String get fmtMp3About => '古いプレイヤーやカーステ向け。YouTube の音声から作るので、Opus や M4A より良くなることはない。';

  @override
  String get kindAudio => '音声';

  @override
  String get kindVideo => '動画';

  @override
  String get vidMp4About => '映像は H.264、音声は AAC。ほぼすべてのスマホ、テレビ、パソコンで再生できる。';

  @override
  String get vidWebmAbout => '映像は VP9、音声は Opus。ファイルが小さく、一番高い解像度もある。Riflay とほとんどのパソコンで再生できる。';

  @override
  String get flacStandardAbout => 'YouTube の音声と同じサンプルレート。どこでも再生できる。';

  @override
  String get flacCdAbout => 'CD 品質。それが必要なプレイヤーや書き込みソフト向け。';

  @override
  String get flacHiResAbout => 'ファイルは大きめ。24bit でそろえたライブラリ向け。';

  @override
  String kbpsBest(String kbps) {
    return '$kbps kbps（最高）';
  }

  @override
  String videoChoice(String container, String height) {
    return '動画 · $container · $height';
  }

  @override
  String get bestAvailableLower => '最高画質';

  @override
  String get waitingToStart => '開始待ち';

  @override
  String get noteDownloading => 'ダウンロード中';

  @override
  String downloadedTitle(String title) {
    return '$title をダウンロードした';
  }

  @override
  String get savedToLibrary => 'ライブラリに保存した';

  @override
  String couldntDownloadTitle(String title) {
    return '$title をダウンロードできませんでした';
  }

  @override
  String get tapRetry => '「再試行」をタップするともう一度試せます。';

  @override
  String downloadingSongsNote(int count) {
    return '$count曲をダウンロード中';
  }

  @override
  String get openRiflay => 'Riflay を開く';

  @override
  String get downloadsChannelDescription => 'ダウンロード中の曲の進み具合';

  @override
  String servicePlaylist(String service) {
    return '$service のプレイリスト';
  }

  @override
  String get clearHistoryQuestion => '再生履歴を消しますか？';

  @override
  String clearHistoryBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'この端末から再生記録を$count件削除します。ライブラリとプレイリストはそのままですが、統計、Wrap、よく聴く曲などはリセットされます。',
    );
    return '$_temp0';
  }

  @override
  String get historyCleared => '再生履歴を消した';

  @override
  String get keepHistory => 'この端末に再生履歴を残す';

  @override
  String get keepHistorySubtitle => 'リスニング統計、毎月の Wrap、よく聴く曲などに使う。どこにも送られない。オフにすると記録が止まり、保存済みの分は消すまで残る。';

  @override
  String get wrapNotification => '毎月の Wrap の通知';

  @override
  String get wrapNotificationSubtitle => '毎月1日に、先月の Wrap ができたら知らせる。';

  @override
  String get streakReminder => '連続記録のリマインダー';

  @override
  String get streakReminderSubtitle => 'まだ何も聴いていない日は、1日1回、連続記録が途切れる前に知らせる。';

  @override
  String get streakReminderTime => '通知する時刻';

  @override
  String get streakReminderChannel => '連続記録が途切れる前の、1日1回のお知らせ';

  @override
  String streakReminderTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count日の連続記録が今夜0時に途切れます');
    return '$_temp0';
  }

  @override
  String get streakReminderBody => '30秒以上曲を再生すると記録が続きます。';

  @override
  String get clearHistory => '再生履歴を消す';

  @override
  String get nothingSavedYet => 'まだ何も保存されてない';

  @override
  String playsSaved(int count) {
    return 'この端末に再生記録$count件';
  }

  @override
  String get lyricsFile => '歌詞ファイル';

  @override
  String get embeddedInFile => 'ファイルに埋め込み';

  @override
  String get addLyricsFirst => '先に歌詞を入れてね。';

  @override
  String get lrcTimesWrong => '歌詞の時間の書き方に間違いがある。各行の頭に [01:23.45] みたいな時間をつけてね。';

  @override
  String get lrcTimesPastEnd => '時間が曲の長さを超えてる。この曲の歌詞か確認してね。';

  @override
  String get couldntStartSession => 'セッションを始められませんでした。Wi-Fi につながってるか確認してください。';

  @override
  String get sessionStopped => 'セッションが止まりました。一緒に聴き続けるなら、もう一度始めてください。';

  @override
  String nameLeft(String name) {
    return '$name が抜けた';
  }

  @override
  String get someone => '誰か';

  @override
  String nameAddedToQueue(String name, String title) {
    return '$name が $title をキューに追加した';
  }

  @override
  String get sessionNotFound => 'そのセッションが見つかりませんでした。コードと、同じ Wi-Fi につながってるか確認してください。';

  @override
  String get sessionNotAnswering => 'そのセッションから応答がありません。少ししてからもう一度試してください。';

  @override
  String get theHostCap => 'ホスト';

  @override
  String hostEndedSession(String host) {
    return '$host がセッションを終了した';
  }

  @override
  String get sessionEndedOrDropped => 'セッションが終わったか、接続が切れました。';

  @override
  String get lostHostConnection => 'ホストとの接続が切れました。聴き続けるならもう一度参加してください。';

  @override
  String get listeningTogetherSource => '一緒に聴く';

  @override
  String get youLeftSession => 'セッションから抜けた';

  @override
  String onlyYtToHostQueue(String host) {
    return '$host のキューに追加できるのは YouTube Music の曲だけです。';
  }

  @override
  String get checkGithubUpdate => 'GitHub で Riflay の新しいバージョンを確認する';

  @override
  String get checkingUpdates => 'アップデートを確認中…';

  @override
  String get latestVersion => '最新バージョンです';

  @override
  String versionAvailable(String version) {
    return 'バージョン $version が出てます';
  }

  @override
  String downloadingVersion(String version) {
    return 'バージョン $version をダウンロード中…';
  }

  @override
  String versionReady(String version) {
    return 'バージョン $version をインストールできます';
  }

  @override
  String get openingInstaller => 'Android のインストーラーを開いてる…';

  @override
  String get windowsUpdateNote => 'アップデート後に Riflay が再起動します。ライブラリと設定は保持されます。';

  @override
  String get windowsUpdateRestart => 'アップデートをインストールしています。完了すると Riflay が再起動します…';

  @override
  String get linuxUpdatePassword => 'アップデートをインストールするには、システムのウィンドウでパスワードを入力してください。完了すると Riflay が再起動します。';

  @override
  String get linuxUpdateNoPassword => 'パスワードが必要なため、アップデートはインストールされませんでした。もう一度お試しください';

  @override
  String get completeInInstaller => 'Android のインストーラーでアップデートを完了してね';

  @override
  String get allowInstallUpdates => 'Riflay にアップデートのインストールを許可してから、もう一度試してね';

  @override
  String get differentSigningKey => 'このコピーは別の署名キーを使ってます。リリース版をインストールする前にデータをバックアップしてください';

  @override
  String get couldntVerifyUpdate => 'アップデートを検証できませんでした。もう一度ダウンロードしてください';

  @override
  String get couldntCheckUpdates => 'アップデートを確認できませんでした。もう一度試してください';

  @override
  String get couldntUpdateRiflay => 'Riflay を更新できませんでした。もう一度試してください';

  @override
  String get installUpdate => 'アップデートをインストール';

  @override
  String get checkForUpdates => 'アップデートを確認';

  @override
  String get reinstallLatestVersion => '最新バージョンを再インストール';

  @override
  String get downloadUpdate => 'アップデートをダウンロード';

  @override
  String get getUpdate => 'アップデートを入手';

  @override
  String get spotifySignInExpired => 'Spotify のログインが切れました。もう一度ログインしてください。';

  @override
  String get recommended => 'おすすめ';

  @override
  String bestAvailableWith(String label) {
    return '最高画質（$label）';
  }

  @override
  String get downloadAsTitle => '形式を選んでダウンロード';

  @override
  String get downloadTrackTitle => '曲をダウンロード';

  @override
  String get audioFormat => '音声の形式';

  @override
  String get bitrateQuality => 'ビットレート';

  @override
  String get fmtTagUniversal => 'どこでも再生';

  @override
  String get fmtTagModern => '新しめ';

  @override
  String downloadFormatAction(String format) {
    return '$formatでダウンロード';
  }

  @override
  String savedToFolder(String folder) {
    return '保存先: $folder';
  }

  @override
  String get couldntLookUpSizes => '動画のサイズを調べられませんでした。';

  @override
  String get smallerFilesClosest => 'ファイルは小さめ、音の厚みは少し落ちる。YouTube にある一番近いものを使う。';

  @override
  String get musicFolders => '音楽フォルダ';

  @override
  String get keepLibraryUpToDate => 'ライブラリを最新に保つ';

  @override
  String get keepLibraryOpen => 'Riflay を開くたびに、音楽フォルダの新しい曲を追加し、削除や移動した曲を外す。';

  @override
  String get keepLibraryWatch => 'フォルダを追加し直さなくても、音楽フォルダの新しい曲を追加し、削除や移動した曲を外す。';

  @override
  String get checkNow => '今すぐ確認';

  @override
  String get addFolderFirst => '先にライブラリから音楽フォルダを追加してね。';

  @override
  String get checkingDots => '確認中…';

  @override
  String lookAtFoldersAgain(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '音楽フォルダ（$count個）をもう一度見る。');
    return '$_temp0';
  }

  @override
  String get stopWatching => '監視をやめる';

  @override
  String get tidyUp => '整理';

  @override
  String get findDuplicates => '重複してる曲を探す';

  @override
  String get findDuplicatesSubtitle => '同じ曲が別のファイルにあるものを探して、一番いいのを残せる。';

  @override
  String get sessionQr => 'セッションの QR コード';

  @override
  String get sessionQrSemantics => 'リスニングセッションの QR コード';

  @override
  String get sessionQrHowTo => 'ほかの端末の Riflay で「一緒に聴く」を開いて「QR コードを読み取る」を選んでね。';

  @override
  String get notASessionQr => 'その QR コードは Riflay のセッションコードじゃありません。';

  @override
  String get noSessionInImage => 'その画像に Riflay のセッションコードが見つかりませんでした。';

  @override
  String get couldntReadImage => 'その画像を読み込めませんでした。別の画像を試してください。';

  @override
  String get cameraUnavailable => 'カメラが使えません。端末の設定でカメラへのアクセスを許可するか、QR の画像を開いてください。';

  @override
  String get openQrImageToJoin => '参加するには、セッションの QR コードの画像を開いてね。';

  @override
  String get pointCamera => 'Riflay に表示されたセッションの QR コードにカメラを向けてね。';

  @override
  String get readingImage => '画像を読み込み中…';

  @override
  String get openQrImage => 'QR の画像を開く';

  @override
  String get motionGlide => 'グライド';

  @override
  String get motionFadeThrough => 'フェードスルー';

  @override
  String get motionSoftZoom => 'ソフトズーム';

  @override
  String get motionSlide => 'スライド';

  @override
  String get motionCurtain => 'カーテン';

  @override
  String get motionCircular => 'サークル';

  @override
  String get motionSide => 'サイド';

  @override
  String get motionDiamond => 'ダイヤ';

  @override
  String get speedFast => '速い';

  @override
  String get speedRelaxed => 'ゆったり';

  @override
  String serviceSignedOutSettings(String service) {
    return '$service からログアウトされました。設定からもう一度接続してください。';
  }

  @override
  String lostConnectionTo(String device) {
    return '$device との接続が切れました';
  }

  @override
  String couldntPlayOn(String device) {
    return '$device で再生できませんでした';
  }

  @override
  String get pasteYtLink => 'YouTube の動画かプレイリストのリンクを貼り付けてね。';

  @override
  String get linkLoadFailed => 'そのリンクを読み込めませんでした。非公開か、削除されたか、地域制限があるのかもしれません。';

  @override
  String get importFromYtBody => '音声をダウンロードしてライブラリに追加する。';

  @override
  String get paste => '貼り付け';

  @override
  String get bestQualityNote => 'YouTube にある最高音質（最大約 160 kbps の Opus/AAC）で、再エンコードせずに保存する。';

  @override
  String downloadCount(String count) {
    return '$count件をダウンロード';
  }

  @override
  String aboutSize(String size) {
    return '約$size';
  }

  @override
  String aboutSizeTotal(String size) {
    return '合計 約$size';
  }

  @override
  String ytPlaylistLine(int count, String author) {
    return 'プレイリスト • $author • 動画$count本';
  }

  @override
  String get checkingSize => 'サイズを確認中…';

  @override
  String get eqBitPerfectNote => 'Bit-perfect モードがオンなので、イコライザーは使われない。「設定 › サウンド › 出力と音質」でオフにしてね。';

  @override
  String get eqCompareA => 'A · EQオン';

  @override
  String get eqCompareB => 'B · EQオフ';

  @override
  String eqCompareNote(String db) {
    return '同じ音量で比較：Bを$db dB下げている。';
  }

  @override
  String get eqHint => 'プリセットを選ぶか、スライダーをドラッグしてね。周波数をタップすると細かく調整できる。';

  @override
  String eqHeadroom(String db) {
    return 'ヘッドルーム $db dB。上げた帯域でも音割れしない。';
  }

  @override
  String get eqHeadroomAuto => '自動';

  @override
  String get eqHeadroomNone => '0 dB、ヘッドルームなし。イコライザーがオフでも有効。';

  @override
  String get eqHeadroomAutoLocked => 'ヘッドルームは自動です。手動で設定するには自動をオフにしてください。';

  @override
  String get eqAutoHeadroomOn => 'イコライザーの帯域を上げるとプリアンプを自動で下げる';

  @override
  String get eqAutoHeadroomOff => 'オフ：上で設定しない限り 0 dB のまま';

  @override
  String get eqHeadroomLimiter => 'リミッター（大きめ）';

  @override
  String get eqHeadroomLimiterHint => '下げ幅を半分にし、ピークはリミッターで抑えるので、イコライザーを大きな音のまま歪ませません';

  @override
  String get changeFrequency => '周波数と幅を変える';

  @override
  String bandNumber(String number) {
    return 'バンド $number';
  }

  @override
  String get defaultLabel => 'デフォルト';

  @override
  String get newReleases => '新作';

  @override
  String get couldntLoadPage => 'このページを読み込めませんでした。ネット接続を確認してください。';

  @override
  String get removedFromLibrary => 'ライブラリから外した';

  @override
  String get saveToLibrary => 'ライブラリに保存';

  @override
  String get phaseDownloading => 'ダウンロード中';

  @override
  String get converting => '変換中…';

  @override
  String get finishing => '仕上げ中…';

  @override
  String get needsFfmpegMp3 => 'MP3 のダウンロードには ffmpeg が必要ですが、ここでは使えません。「設定 › ライブラリとダウンロード › ダウンロード」で別の形式を選んでください。';

  @override
  String get noFlacHere => 'この端末では FLAC のダウンロードは使えません。「設定 › ライブラリとダウンロード › ダウンロード」で別の形式を選んでください。';

  @override
  String get mobileDataOff => 'モバイルデータでのダウンロードはオフです。Wi-Fi につなぐか、「設定 › ライブラリとダウンロード › ダウンロード」で許可してください。';

  @override
  String get couldntDownloadSong => 'この曲をダウンロードできませんでした。あとでもう一度試してください。';

  @override
  String spotifyLinePlaylist(String name, String found, String total) {
    return '$name：$total曲中$found曲';
  }

  @override
  String spotifyLineAlbumSaved(String name) {
    return '$name：ライブラリに保存した';
  }

  @override
  String spotifyLineFollowed(String name) {
    return '$name：フォローした';
  }

  @override
  String spotifyLineArtistMissing(String name) {
    return '$name：YouTube Music に見つからない';
  }

  @override
  String spotifyLineNoSongs(String name) {
    return '$name：YouTube Music に曲が見つからない';
  }

  @override
  String spotifyLineFailed(String name, String problem) {
    return '$name：$problem';
  }

  @override
  String get somethingWentWrong => '問題が発生しました';

  @override
  String positionOf(String kind, String position, String count) {
    return '$kind $count件中$position件目';
  }

  @override
  String get signInYtFirst => '先に YouTube Music にログインしてください';

  @override
  String get hideRiflay => 'Riflay を隠す';

  @override
  String get showRiflay => 'Riflay を表示';

  @override
  String get quitRiflay => 'Riflay を終了';

  @override
  String convertingToFlac(String title) {
    return '$title を FLAC に変換中…';
  }

  @override
  String convertingSongsToFlac(int count) {
    return '$count曲を FLAC に変換中…';
  }

  @override
  String convertedToFlac(String title) {
    return '$title を FLAC に変換した';
  }

  @override
  String alreadyLossless(String title) {
    return '$title はもうロスレス';
  }

  @override
  String couldntConvert(String title) {
    return '$title を変換できませんでした';
  }

  @override
  String convertedSongsToFlac(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲を FLAC に変換した');
    return '$_temp0';
  }

  @override
  String convertedSomeFailed(int count, int failed) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲を FLAC に変換、$failed曲は変換できなかった');
    return '$_temp0';
  }

  @override
  String get couldntConvertThese => 'これらの曲を変換できませんでした';

  @override
  String addedSongsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲を追加した');
    return '$_temp0';
  }

  @override
  String get allowReadMusic => 'フォルダを追加するには、Riflay に音楽の読み取りを許可してね';

  @override
  String get couldntAddMusic => 'その音楽を追加できませんでした';

  @override
  String get pressBackToExit => 'もう一度「戻る」で終了';

  @override
  String get downloadingAudio => '音声をダウンロード中…';

  @override
  String get view => '見る';

  @override
  String get resizeSidebar => 'サイドバーのサイズを変える';

  @override
  String get resizeSidePanel => 'サイドパネルのサイズを変える';

  @override
  String get signInToSpotify => 'Spotify にログイン';

  @override
  String get checkingSession => 'セッションを確認中…';

  @override
  String get spotifyHandlesSignIn => 'ログインは Spotify が行う。Riflay はライブラリを読むだけ。';

  @override
  String get couldntLoadSignIn => 'ログインページを読み込めませんでした。ネット接続を確認してください。';

  @override
  String get noSessionYet => 'このページにはまだログイン中のセッションがありません。上でログインを済ませてから「もう一度」をタップしてください。';

  @override
  String get couldntReadSpotifySession => 'Spotify のセッションを読み込めませんでした。もう一度試してください。';

  @override
  String get signInToYt => 'YouTube Music にログイン';

  @override
  String get googleHandlesSignIn => 'ログインは Google が行う。Riflay はセッションを保存するだけ。';

  @override
  String get couldNotUseSignIn => 'そのログインは使えませんでした。';

  @override
  String get nothingIsPlaying => '何も再生してない';

  @override
  String get pressEscToExit => 'Esc で全画面を終了';

  @override
  String get hideEqualizer => 'イコライザーを隠す';

  @override
  String get videoUnavailable => 'この動画は利用できません。';

  @override
  String get videoUnplayable => 'この動画は再生できません（非公開、年齢制限、または地域制限）。';

  @override
  String get muxFailed => '映像と音声を合わせられませんでした。もう一度試すか、「設定 › ライブラリとダウンロード › ダウンロード」で別のサイズを選んでください。';

  @override
  String get noInternetTryAgain => 'ネットにつながってません。もう一度試してください。';

  @override
  String get flacBiggerOne => 'FLAC ファイルは元のファイルより大きくなる。音は同じまま。元のファイルで失われた分は FLAC でも戻らない。';

  @override
  String get flacBiggerEach => 'どの FLAC ファイルも元のファイルより大きくなる。音は同じまま。元のファイルで失われた分は FLAC でも戻らない。';

  @override
  String get ownSongsStay => '自分で追加した曲はそのまま残り、FLAC がその横にできる。';

  @override
  String get quality => '音質';

  @override
  String get convert => '変換';

  @override
  String get betaMusixmatchBody => 'ほかで見つからないとき、Musixmatch で単語ごとの歌詞を探す。';

  @override
  String get betaVideoModeBody => 'プレイヤーで曲に合わせてMVを観る。';

  @override
  String get betaDirectUsbBody => 'Android を通さず USB DAC に直接出力する。試験的な機能。';

  @override
  String get mostPlayed => 'よく聴く曲';

  @override
  String get notPlayedForAWhile => 'しばらく聴いてない曲';

  @override
  String get thisSong => 'この曲';

  @override
  String get addMusicFolder => '音楽フォルダを追加';

  @override
  String couldntReachDevice(String device) {
    return '$device に接続できませんでした';
  }

  @override
  String get multiroom => '複数のデバイスで再生';

  @override
  String multiroomPlayOn(int count) {
    return '$count 台で再生';
  }

  @override
  String get multiroomNote => '2 台以上を選ぶ。それぞれ別に再生が始まるため、部屋ごとに少しずれて聞こえることがある。';

  @override
  String get presetClassicNote => 'いつものプレイヤー。ジャケットが音楽に合わせて脈打つ';

  @override
  String get presetStackedNote => 'ジャケットがページいっぱいに。まとまったボタン、太いバー、横長の再生ボタン';

  @override
  String get presetKawaiiNote => 'ジャケットがページに溶け込み、シンプルなアイコン、波線、ボタンの奥に音量';

  @override
  String get useThisColour => 'この色を使う';

  @override
  String get saturationBrightness => '彩度と明るさ';

  @override
  String get hue => '色相';

  @override
  String wrapReadyTitle(String month) {
    return '$monthの振り返りができた';
  }

  @override
  String get monthlyWrap => '毎月の Wrap';

  @override
  String get monthlyWrapChannel => '月が終わったら、その月の音楽を振り返る';

  @override
  String get tapToSeeListened => 'タップして聴いた曲を見よう。';

  @override
  String get vizOffBitPerfect => 'Bit-perfect 中はオフ：DAC に届くまでの音は何も変えられない';

  @override
  String get vizOffLightweight => 'パフォーマンスが「軽量」のときはオフ';

  @override
  String get vizOffReducedMotion => '動きを控えめにしてる間はオフ';

  @override
  String get vizHiddenDop => 'この曲を DoP で DSD 再生してる間は隠れる';

  @override
  String get vizHiddenCasting => 'ほかのデバイスで再生中は隠れる';

  @override
  String get minimize => '最小化';

  @override
  String get maximize => '最大化';

  @override
  String get windowRestore => '元のサイズに戻す';

  @override
  String get whilePlaying => '再生中';

  @override
  String get whileRiflayOpen => 'Riflay を開いてる間';

  @override
  String moreOptionsFor(String title) {
    return '$title のその他のオプション';
  }

  @override
  String get removedFileNotDeleted => 'ライブラリから外しましたが、ファイルは削除できませんでした。';

  @override
  String couldntPlayOnDevice(String title, String device) {
    return '$device で $title を再生できませんでした';
  }

  @override
  String tallerAsWebm(String size) {
    return '$size は WebM で使える。';
  }

  @override
  String get dsdUseDacVolume => 'DSD はそのまま DAC に届く：DAC の音量を使ってね';

  @override
  String get streamsOnline => 'YouTube Music：ネットが必要';

  @override
  String get playsOfflineHere => 'この端末：オフラインで再生できる';

  @override
  String get showAll => 'すべて表示';

  @override
  String get offWhileDirect => '音が DAC に直接届いてる間はオフ';

  @override
  String get ffmpegOneTime => '準備中：初回だけのダウンロード（約 40 MB）…';

  @override
  String get matugenInvalid => '正しい Matugen の JSON カラーファイルを選んでね。前に使えてた色のままにしておく。';

  @override
  String get couldntSignInSpotify => 'Spotify にログインできませんでした。もう一度試してください。';

  @override
  String get somethingWentWrongRetry => '問題が発生しました。もう一度試してください。';

  @override
  String get videoCouldntLoad => '動画を読み込めなかったので、曲だけ再生してます。';

  @override
  String get keySpace => 'スペース';

  @override
  String get forward => '進む';

  @override
  String deletePlaylistBody(String name) {
    return '「$name」を削除します。曲はライブラリに残ります。';
  }

  @override
  String get lyricsOtherVersion => 'この歌詞は同じ曲の別の録音のもの（ライブ版じゃなくスタジオ版など）。歌詞自体は合ってても、タイミングがずれてるかも。歌詞メニューの「タイミングを調整」でずらせる。';

  @override
  String get backToCurrentLine => '今の行に戻る';

  @override
  String get signInWindowClosed => 'ログインのウィンドウが突然閉じました。もう一度試してください。';

  @override
  String get spotifySignInWindowClosed => 'Spotify のログインのウィンドウが突然閉じました。もう一度試してください。';

  @override
  String deviceDidntRespond(String device) {
    return '$device から応答がありません';
  }

  @override
  String get theDevice => 'デバイス';

  @override
  String get ytReturnedNothing => 'YouTube Music から何も返ってきませんでした。接続を確認してください。';

  @override
  String get signInToChangeYt => 'YouTube Music のライブラリを変えるには Google でログインしてください。';

  @override
  String get notYtInvite => 'それは YouTube Music の招待リンクじゃありません。';

  @override
  String get noInternetCheck => 'ネットにつながってません。確認してもう一度試してください。';

  @override
  String get ytDidntCreatePlaylist => 'YouTube Music でプレイリストが作成されませんでした。';

  @override
  String get ytDidntTakeChange => 'YouTube Music に変更が反映されませんでした。もう一度試してください。';

  @override
  String get ytDidntMakeInvite => 'YouTube Music で招待リンクが作成されませんでした。';

  @override
  String notPlaylistLinkFrom(String services) {
    return 'それは $services のプレイリストのリンクじゃありません。';
  }

  @override
  String get playlistEmptyOrPrivate => 'そのプレイリストは空か、非公開です。';

  @override
  String get playlistMissingOrPrivate => 'そのプレイリストは存在しないか、非公開です。';

  @override
  String get spotifyPageChanged => 'Spotify のページが変わったため、今はこのリンクを読み込めません。';

  @override
  String get unexpectedDeezerReply => 'Deezer から予期しない応答がありました。';

  @override
  String get lbTokenInvalid => 'ListenBrainz によると、このトークンは無効です。';

  @override
  String get noneOfItsSongsOnYt => 'どの曲も YouTube Music にありません。';

  @override
  String accentNamed(String name) {
    return 'アクセント：$name';
  }

  @override
  String frequencyHz(String hz) {
    return '周波数：${hz}Hz';
  }

  @override
  String deletedNamed(String title) {
    return '「$title」を削除した';
  }

  @override
  String spotifySongsNotFound(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$name：見つからない曲$count曲');
    return '$_temp0';
  }

  @override
  String get statsListened => '聴いた時間';

  @override
  String statsSongsUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '曲');
    return '$_temp0';
  }

  @override
  String statsPlaysUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '回再生');
    return '$_temp0';
  }

  @override
  String albumsPlural(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'アルバム$count枚');
    return '$_temp0';
  }

  @override
  String listensWaiting(int count, String who) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$who。送信待ちの再生記録が$count件。');
    return '$_temp0';
  }

  @override
  String get sessionCodeHint => 'ABC123 または ABCDE-FGHJK';

  @override
  String get downloadedTools => 'ダウンロードしたツール';

  @override
  String get deleteExecutables => '実行ファイルを削除';

  @override
  String get downloadedToolsSubtitle => 'Riflay がダウンロードした FFmpeg と yt-dlp を探して削除。';

  @override
  String get downloadedToolsIntro => 'Riflay がダウンロードしたツールだけを表示。システムにインストールしたツールは別で管理。';

  @override
  String get noDownloadedTools => 'ダウンロードした実行ファイルは見つからなかった。';

  @override
  String get deleteAllExecutables => '実行ファイルをすべて削除';

  @override
  String get deleteExecutablesQuestion => 'ダウンロードした実行ファイルを削除する？';

  @override
  String get deleteExecutablesBody => '必要になったら Riflay がもう一度ダウンロードする。音楽と設定はそのまま。';

  @override
  String get executablesDeleted => 'ダウンロードした実行ファイルを削除した。';

  @override
  String get couldntFindExecutables => '実行ファイルを探せなかった。もう一度試してね。';

  @override
  String get couldntDeleteExecutables => '一部の実行ファイルを削除できなかった。もう一度試してね。';

  @override
  String get presetLiquidStackedNote => 'Stacked にリキッドグラスの操作パネルとスマホのガラスタブを追加';

  @override
  String get presetLiquidKawaiiNote => 'Kawaii にリキッドグラスの操作パネルとスマホのガラスタブを追加';

  @override
  String get liquidGlassControls => 'リキッドグラスの操作パネル';

  @override
  String get liquidGlassControlsSubtitle => 'プレーヤーのボタンをリキッドグラスにする。下でほかにガラスにする部分を選べます。';

  @override
  String get glassSeekBar => 'シークバーをガラスに';

  @override
  String get glassTransport => '再生ボタンをガラスに';

  @override
  String get glassTransportSubtitle => '前へ・再生/一時停止・次へ';

  @override
  String get glassVolume => '音量をガラスに';

  @override
  String get setupWelcome => 'Riflay へようこそ';

  @override
  String get setupSpotifyHint => 'プレイリストとお気に入りの曲を表示。Spotify から再生できるのは Premium のみで、それ以外は YouTube Music から再生します。';

  @override
  String get setupSpotifyHintYt => 'プレイリストとお気に入りの曲を表示。曲は YouTube Music から再生します。';

  @override
  String get setupImportHint => 'リンクまたはローカルの M3U ファイルからプレイリストを取り込めます。';

  @override
  String get importM3u => 'M3U ファイルを読み込む';

  @override
  String get m3uReadFailed => 'このプレイリストからローカルの音楽ファイルを読み込めませんでした。';

  @override
  String get coverCollage => '4枚のコラージュ';

  @override
  String get dragCover => 'ドラッグして焦点を調整';

  @override
  String get playlistTools => 'プレイリストツール';

  @override
  String get copyThrough => '選んだ曲まで複製';

  @override
  String get trackNote => '曲のプレイリストメモ';

  @override
  String get compareLists => 'プレイリストを比較';

  @override
  String get inBoth => '両方に含まれる曲';

  @override
  String get exportRelative => 'ローカル曲を相対パスのM3Uで書き出す';

  @override
  String get songBookmarks => '曲のブックマーク';

  @override
  String get addBookmark => 'この位置に名前を付ける';

  @override
  String get inPlaylists => 'この曲を含むプレイリスト';

  @override
  String get copyAtTime => '現在位置のリンクをコピー';

  @override
  String get insertAfter => '指定した曲の後へ移動';

  @override
  String get skipOnce => '一度だけスキップ';

  @override
  String get stopAfter => 'この曲の後で停止';

  @override
  String get regenerateQueue => '次のキューを再生成';

  @override
  String get clearUpcomingQueue => '次に再生する曲をすべて削除';

  @override
  String get clearUpcomingQueueBody => '次に再生する曲をすべて削除します。現在の曲はプレーヤーに残ります。';

  @override
  String get clearUpcomingQueueQuestion => '次に再生する曲をすべて削除しますか？';

  @override
  String get clearQueueFailed => 'キューを消去できませんでした。もう一度お試しください。';

  @override
  String get queueRefreshFailed => 'キューを更新できませんでした。';

  @override
  String get replaceFolder => '見つからないフォルダを置換';

  @override
  String get replaceMatch => '一致した曲を変更';

  @override
  String get retryMissing => '未一致の曲を再検索';

  @override
  String get copyMissing => '未一致の曲をコピー';

  @override
  String get mergePlaylist => '保存先プレイリスト';

  @override
  String get undoImport => 'この取り込みを元に戻す';

  @override
  String get undoImportQuestion => 'この取り込みを元に戻しますか？';

  @override
  String get duplicatesCount => '重複';

  @override
  String get glassTint => '下部バーのLiquid Glassの色';

  @override
  String get followTheme => 'テーマに合わせる';

  @override
  String get lyricsTarget => '歌詞の翻訳先言語';

  @override
  String get systemLanguage => '端末の言語';

  @override
  String get languageCode => 'その他の言語コード';

  @override
  String get privacySearch => 'プライバシー';

  @override
  String get clearSearches => '検索履歴を消去';

  @override
  String get clearSearchesBody => 'この端末の検索履歴をすべて消去しますか？';

  @override
  String get musicCacheLimit => '音楽キャッシュの上限';

  @override
  String get videoCacheLimit => '動画キャッシュの上限';

  @override
  String get imageCacheLimit => '画像キャッシュの上限';

  @override
  String get offlineReady => 'オフライン再生可能';

  @override
  String get downloadMissing => '残りの曲をダウンロード';

  @override
  String get spaceEstimate => '推定サイズ';

  @override
  String get availableSpace => 'ディスク空き容量';

  @override
  String get deleteAllDownloads => 'ダウンロードした曲をすべて削除';

  @override
  String get importPlaylistFile => 'M3U または CSV を読み込む';

  @override
  String get csvReadFailed => 'タイトルとアーティスト列のあるCSVを選んでください。';

  @override
  String get truePeakLimiter => 'トゥルーピーク・リミッター';

  @override
  String get truePeakLimiterSubtitle =>
      '4倍オーバーサンプリングでサンプル間のピークも抑えます(上限 −0.5 dBTP)。CPU をより使い、すべてのサンプルがリサンプルされるためビット単位で同一ではなくなります。';

  @override
  String get kwTruePeakLimiter => 'オーバーサンプリング, クリップ, サンプル間ピーク, リミッター, dBTP';

  @override
  String get loudnessTarget => '曲の音量をそろえる基準';

  @override
  String get defaultLibraryFilter => 'ライブラリの初期フィルタ';

  @override
  String get startupTab => '起動時のタブ';

  @override
  String get swipeDistance => '曲送りのスワイプ距離';

  @override
  String get varispeed => '再生速度に合わせて音程を変更';

  @override
  String get streamQuality => 'YouTube Music のストリーミング音質';

  @override
  String get streamSaver => 'YouTube Music のデータを節約';

  @override
  String get keepHistoryFor => '再生履歴の保存期間';

  @override
  String get noTimeLimit => '期間制限なし';

  @override
  String get trimHistoryNotice => 'この期間より古い再生履歴を削除します。';

  @override
  String daysCount(int days) {
    return '$days 日';
  }

  @override
  String get storageCache => 'ストレージとキャッシュ';

  @override
  String get storageCacheHint => '音楽・動画・アートワークのキャッシュ容量';

  @override
  String get deviceSetupTitle => 'このパソコンに合わせて設定';

  @override
  String get deviceSetupIntro =>
      'Riflay がこのパソコンを調べて、合う見た目を選んだ。古いパソコンやメモリが少ないなら効果を控えめに、性能が高いなら多めに。設定 › 電源とバックグラウンド でいつでも変えられる。';

  @override
  String deviceSetupThreads(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'プロセッサ $countスレッド');
    return '$_temp0';
  }

  @override
  String deviceSetupMemory(String size) {
    return 'メモリ ${size}GB';
  }

  @override
  String get deviceSetupLaptop => 'ノートパソコン(バッテリーあり)';

  @override
  String get deviceSetupDesktop => 'デスクトップ(バッテリーなし)';

  @override
  String deviceSetupCost(String percent) {
    return '再生中はプロセッサの約$percent%';
  }

  @override
  String get deviceSetupRecommended => 'おすすめ';

  @override
  String get deviceSetupContinue => '続ける';

  @override
  String get deviceSetupKeep => '今の設定のままにする';

  @override
  String get deviceSetupAgain => 'このパソコンを調べる';

  @override
  String get deviceSetupAgainNote => 'このパソコンをもう一度調べて、合う見た目を提案する';

  @override
  String get sourceYoutubeMusic => 'YouTube Music';

  @override
  String get sourceSoundcloud => 'SoundCloud';

  @override
  String get sourceMonochrome => 'Monochrome';

  @override
  String get spotiflacExtensions => 'SpotiFLAC拡張機能';

  @override
  String get spotiflacAbout => '.sflxファイルまたは拡張リポジトリからプロバイダーをインストール。有効にすると検索で使えます。';

  @override
  String get spotiflacThirdPartyRisk =>
      'SpotiFLAC とその拡張機能はサードパーティのプラグインで、Riflay が作成・確認したものではありません。作者のコードを実行し、外部サービスから音楽を取得します。ご自身の責任でお使いください。';

  @override
  String get spotiflacDownloadOnly => 'SpotiFLACはダウンロード専用で、ストリーミングには対応していません。先に曲をダウンロードしてから、ライブラリで再生してください。';

  @override
  String get monochromePreviewSubtitle => '検索のソースとして表示します。曲は1分間のプレビューで再生され、ダウンロードすると全体を再生できます。';

  @override
  String get monochromePreviewEnded => 'プレビューが終わりました。曲全体を再生するにはダウンロードしてください。';

  @override
  String get retryingDownload => '接続が切れました。再試行しています…';

  @override
  String get qualityNotKnown => '音質情報なし';

  @override
  String get spotiflacMetadataCapability => '曲情報';

  @override
  String get spotiflacMetadataOnly => '曲情報を提供します。音声の保存には、有効なダウンロードプロバイダーを選択してください。';

  @override
  String get spotiflacAudioProvider => '音声ダウンロードを提供します。音質設定はダウンロードするファイルに適用されます。';

  @override
  String get spotiflacLyricsOnly => '歌詞を提供します。音声ダウンロードには対応していません。';

  @override
  String get spotiflacNeedsDownloader => 'このカタログの曲を保存するには、SpotiFLAC設定でダウンロードプロバイダーを有効にしてください。';

  @override
  String get importSflx => '.sflxを読み込む';

  @override
  String get spotiflacRepository => '拡張リポジトリURL';

  @override
  String get spotiflacLoadRepository => 'リポジトリを見る';

  @override
  String get spotiflacSettings => 'プロバイダー設定';

  @override
  String get spotiflacNoSettings => 'このプロバイダーに設定はありません。';

  @override
  String get spotiflacInvalidSetting => '有効な値を入力してください。';

  @override
  String get spotiflacFailed => '拡張機能のリクエストに失敗しました。設定を確認して再試行してください。';

  @override
  String get spotiflacEmpty => 'プロバイダーがまだインストールされていません。';

  @override
  String get spotiflacQuality => 'プロバイダーのダウンロード音質';

  @override
  String get spotiflacLocalNetwork => 'プラグインのローカルサーバーへの接続を許可';

  @override
  String get spotiflacOriginal => '元の音質';

  @override
  String get spotiflacCantCast => 'キャストする前にこの曲をダウンロードしてください。';

  @override
  String noSourceResults(String source) {
    return '$sourceの検索結果はありません。';
  }

  @override
  String enableSourceForSearch(String source) {
    return '検索するには音楽ソース設定で$sourceを有効にしてください。';
  }

  @override
  String get sourceSearchToggleSubtitle => '検索ページの検索元フィルターに表示し、選択したときにこのサービスを検索';

  @override
  String get noMonochromeResults => 'Monochromeの検索結果はありません。';

  @override
  String get streamsFromSoundcloud => 'SoundCloud：ネットが必要';

  @override
  String get soundcloudSearchSource => 'SoundCloudで検索';

  @override
  String get onSoundcloud => 'SoundCloudから';

  @override
  String get soundcloudSearchFailed => 'SoundCloudの検索に失敗しました。接続を確認してください。';

  @override
  String get noSoundcloudResults => 'SoundCloudに結果がない';

  @override
  String get soundcloudCantCast => 'SoundCloudの曲はこのデバイスでのみ再生できます。';

  @override
  String get spotifyCantCast => 'Spotifyの曲はこのデバイスでのみ再生できます。';

  @override
  String get spotifyTapToPlay => 'プレイリストやアルバムをタップすると、Spotify Premiumでここで再生します。コピーするものにはチェックを。';

  @override
  String get spotifyCantPlay => 'この曲を再生できませんでした。SpotifyはPremiumでのみ再生でき、YouTube Musicでも見つかりませんでした。';

  @override
  String get pasteYtOrScLink => 'YouTubeかSoundCloudのリンクを貼り付けて';

  @override
  String get soundcloudUnplayable => 'SoundCloudではこの曲をここで再生できません。';

  @override
  String get soundcloudImportNote => 'SoundCloudの曲はストリーミング再生。今すぐ再生するか、ライブラリに保存できる';

  @override
  String soundcloudLine(int count, String author) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲');
    return 'SoundCloud • $author • $_temp0';
  }

  @override
  String saveCountToLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count曲をライブラリに保存');
    return '$_temp0';
  }

  @override
  String get soundcloudArtists => 'SoundCloudのアーティスト';

  @override
  String get soundcloudPlaylists => 'SoundCloudのプレイリスト';

  @override
  String get linkNotSupported => '共有されたものに YouTube や SoundCloud のリンクがない。';

  @override
  String searchOnSource(String source) {
    return '$sourceで検索';
  }

  @override
  String get searchSettings => '設定を検索';

  @override
  String searchSettingsNone(String query) {
    return '$query に合う設定はない';
  }

  @override
  String get settingsPreview => 'プレビュー';

  @override
  String get settingsPreviewHint => '見た目を変える設定をタップするとここに表示される';

  @override
  String get closePreview => 'プレビューを閉じる';

  @override
  String get homeSectionsOption => 'ホームのセクション';

  @override
  String get previewLyrics => 'ひとつ前の行\nいま歌っている行\nこのあとに来る行\nさらにそのあとの行';

  @override
  String get kwAutoplay => 'ラジオ, 続けて再生, 自動再生, 似た曲';

  @override
  String get kwGapless => 'ギャップレス, 途切れない, 曲間';

  @override
  String get kwSkipInstrumentals => 'インスト, インストゥルメンタル, 歌なし, オフボーカル, スキップ';

  @override
  String get kwSkipSilence => '無音, 静かな部分, スキップ';

  @override
  String get kwEqualizer => 'EQ, 低音, 高音, 音質, autoeq, iem, headphone profile';

  @override
  String get kwVolumeLeveling => 'ReplayGain, ノーマライズ, 音量の均一化, ラウドネス';

  @override
  String get kwCrossfade => 'フェード, つなぎ, 曲間の重ね';

  @override
  String get kwFadeLength => 'フェード時間, 秒';

  @override
  String get kwVirtualSpeakers => '立体音響, サラウンド, 3D, HRTF, dolby atmos';

  @override
  String get kwCrossfeed => 'ヘッドホン, ステレオ幅, bs2b';

  @override
  String get kwMono => 'モノラル, 片耳, アクセシビリティ';

  @override
  String get kwAudioPlugins => 'VST, LV2, Carla, エフェクト';

  @override
  String get kwRoomCorrection => '畳み込み, インパルス応答, IR, スピーカー';

  @override
  String get kwSignalPath => '音質, ビット深度, 信号経路';

  @override
  String get kwOutputDevice => 'スピーカー, ヘッドホン, DAC, サウンドカード, Bluetooth';

  @override
  String get kwBitPerfect => 'ハイレゾ, ロスレス, ビットパーフェクト';

  @override
  String get kwDirectUsb => 'USB DAC, Android';

  @override
  String get kwNativeDsd => 'DSD, DoP, SACD';

  @override
  String get kwExclusiveMode => '排他モード, WASAPI';

  @override
  String get kwSampleRate => 'サンプリングレート, Hz, リサンプル';

  @override
  String get kwBuffer => 'レイテンシ, 音切れ, バッファ';

  @override
  String get kwLanguage => '言語, 英語, インドネシア語, 日本語';

  @override
  String get kwTheme => 'テーマ, ダークモード, ライトモード, 配色';

  @override
  String get kwColours => '色, カラー, カスタム';

  @override
  String get kwMode => 'ダーク, ライト, システム';

  @override
  String get kwCoverColours => 'ダイナミック, ジャケットの色';

  @override
  String get kwHighContrast => 'コントラスト, 見やすさ, アクセシビリティ';

  @override
  String get kwTextSize => '文字サイズ, 大きな文字, 拡大';

  @override
  String get kwFont => 'フォント, 書体';

  @override
  String get kwPlayerBackground => '再生画面, 背景, ぼかし';

  @override
  String get kwFrostedGlass => 'すりガラス, 透明, ぼかし';

  @override
  String get kwOpacity => '透明度, 不透明度';

  @override
  String get kwPresets => 'プリセット, スタイル, Liquid';

  @override
  String get kwCover => 'ジャケット, アートワーク, 花, 四角';

  @override
  String get kwPlayerHeader => '上部, ヘッダー, 再生元';

  @override
  String get kwTitleButtons => 'いいね, 共有, ハート';

  @override
  String get kwQualityBadge => 'ハイレゾ, FLAC, バッジ';

  @override
  String get kwMusicVideo => 'ミュージックビデオ, 動画, MV';

  @override
  String get kwVideoDecoding => 'ハードウェア, GPU, デコード';

  @override
  String get kwVideoQuality => '解像度, 画質, 1080p, 720p, 480p, HD, 動画';

  @override
  String get kwLiquidGlass => 'ガラス, iOS, リキッド';

  @override
  String get kwSeekBar => 'シークバー, 進行, 波線';

  @override
  String get kwTimeLeft => '残り時間, 長さ';

  @override
  String get kwTransport => '再生, 一時停止, 次へ, 前へ, ボタン';

  @override
  String get kwVolumeSlider => '音量, スライダー';

  @override
  String get kwBottomButtons => 'キュー, 歌詞, 下のボタン';

  @override
  String get kwLyrics => '歌詞, リリック';

  @override
  String get kwKaraoke => 'カラオケ, 一語ずつ, 同期';

  @override
  String get kwLyricsSize => '歌詞の大きさ, 文字サイズ';

  @override
  String get kwLyricsAlign => '左寄せ, 中央, 揃え';

  @override
  String get kwVisualizer => 'ビジュアライザー, スペクトラム, 波形';

  @override
  String get kwAlbumHeader => 'アルバムページ, ヘッダー';

  @override
  String get kwPlayingRow => '再生中の曲, ハイライト';

  @override
  String get kwHomeSections => 'ホーム, 並べ替え, 非表示';

  @override
  String get kwMiniPlayer => 'ミニプレーヤー, 小さいプレーヤー';

  @override
  String get kwTabBar => 'タブバー, ナビゲーション, 下のバー';

  @override
  String get kwDesktopBar => 'プレーヤーバー, パソコン';

  @override
  String get kwCorners => '角丸, 角, 丸み';

  @override
  String get kwDensity => '余白, 間隔, コンパクト';

  @override
  String get kwCoverSize => 'グリッド, カード, サムネイル';

  @override
  String get kwMotion => 'アニメーション, トランジション, 動き';

  @override
  String get kwWindowButtons => 'タイトルバー, 閉じる, 最小化';

  @override
  String get kwConnect => 'リモート, 操作, ペアリング, スマホ, 別のデバイス, パソコン';

  @override
  String get kwConnectShare => '共有, アルバム, プレイリスト, ストリーミング, 自分のファイル';

  @override
  String get kwPerformance => 'パフォーマンス, バッテリー, 軽量, 負荷';

  @override
  String get kwScreen => '画面, スリープ, 点灯';

  @override
  String get kwSleep => 'スリープ, スタンバイ';

  @override
  String get kwTray => 'トレイ, バックグラウンド';

  @override
  String get kwBattery => 'バックグラウンド, 画面オフ, バッテリー';

  @override
  String get kwMusicFolders => 'スキャン, フォルダー, ライブラリ';

  @override
  String get kwDuplicates => '重複, 同じ曲, 整理';

  @override
  String get kwDownloadFormat => 'MP3, FLAC, Opus, 形式';

  @override
  String get kwDownloadQuality => 'ビットレート, 音質';

  @override
  String get kwMobileData => 'モバイルデータ, Wi-Fi';

  @override
  String get kwDownloadsFolder => '保存先, フォルダー';

  @override
  String get kwYtDlp => 'FFmpeg, ツール, ダウンローダー';

  @override
  String get kwHistory => '再生履歴, プライバシー';

  @override
  String get kwWrap => '統計, まとめ, 年間ランキング';

  @override
  String get kwBackup => 'バックアップ, 復元, エクスポート';

  @override
  String get kwYoutubeAccount => 'Google, ログイン, アカウント';

  @override
  String get kwScrobbling => 'スクロブル, プロフィール';

  @override
  String get kwLyricsServices => 'Musixmatch, APIキー';

  @override
  String get kwDiscord => 'ステータス, アクティビティ';

  @override
  String get kwUpdates => 'アップデート, 新しいバージョン';

  @override
  String get kwVersion => 'バージョン, ライセンス, オープンソース';

  @override
  String get discordAppButton => '「Riflay をダウンロード」ボタン';

  @override
  String get topicText => '言語と文字';

  @override
  String get topicTextSummary => '言語、文字の大きさ、フォント';

  @override
  String get topicNowPlaying => '再生画面';

  @override
  String get topicNowPlayingSummary => 'カバー、操作ボタン、シークバー、Liquid Glass';

  @override
  String get topicLyrics => '歌詞';

  @override
  String get topicLyricsSummary => '歌詞の見た目と取得元';

  @override
  String get losslessCheck => 'ロスレスファイルを検査';

  @override
  String get losslessCheckSubtitle => 'MP3から作られたFLAC、偽のハイレゾ、16ビットを水増しした24ビットを見つけます';

  @override
  String get losslessCheckAbout => 'FLAC・WAV・AIFF・WavPack・APEをそれぞれ一度読み、スペクトルと実際に使われているビット数を調べます';

  @override
  String losslessCheckFiles(int checked, int total) {
    return 'ロスレスファイル $total 件中 $checked 件を検査済み';
  }

  @override
  String get losslessCheckHow =>
      '「検査」を押すと、このデバイスのライブラリにあるロスレスファイル（FLAC、WAV、AIFF、WavPack、APE）を順番に読み取ります。本物のロスレスではない可能性があるファイルが理由とともに下に表示されます。タップすると再生します。ストリーミングは検査しません。';

  @override
  String get losslessCheckNoFiles => 'このデバイスのライブラリにはまだロスレスファイルがありません。先にFLACやWAVのフォルダを追加してください。';

  @override
  String get losslessCheckNeedsFfmpeg => 'Windowsではffmpegでファイルを読み取ります。開始時に一度だけダウンロードされます。';

  @override
  String get losslessCheckRun => '検査';

  @override
  String get losslessCheckAllGood => '検査したファイルはすべて本物のようです';

  @override
  String losslessCheckFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count 件のファイルは表示どおりではない可能性があります');
    return '$_temp0';
  }

  @override
  String losslessCheckLossyCut(String khz) {
    return '$khz kHzでカット：MP3またはAACから作成';
  }

  @override
  String get losslessCheckUpsampled => '22 kHz以上が空：44.1 / 48 kHzからアップサンプリング';

  @override
  String losslessCheckPadded(int bits) {
    return '$bitsビットだが中身は16ビット';
  }

  @override
  String get downloadNeedsSignIn => 'この曲はログインが必要です（年齢制限）。設定 › アカウントとサービスでYouTube Musicにログインしてからもう一度お試しください。';

  @override
  String get kwLosslessCheck => '偽FLAC, アップスケール, トランスコード, スペクトル, 本物のロスレス, ビット深度';

  @override
  String get dsSong => '曲';

  @override
  String get dsSource => 'ソース';

  @override
  String get dsSignal => '信号';

  @override
  String get dsAnalysis => '解析';

  @override
  String get dsSound => 'サウンド';

  @override
  String get dsOutput => '出力';

  @override
  String get dsNetwork => 'ネットワーク';

  @override
  String get dsReading => '読み込み';

  @override
  String get dsTitle => 'タイトル';

  @override
  String get dsArtist => 'アーティスト';

  @override
  String get dsAlbum => 'アルバム';

  @override
  String get dsPosition => '再生位置';

  @override
  String get dsPlaysFrom => '再生元';

  @override
  String get dsPlaysStream => 'YouTube Musicのストリーム';

  @override
  String get dsPlaysSpotifyFallback => 'YouTube Musicのストリーム(SpotifyはPremiumでのみ再生できます)';

  @override
  String get dsPlaysDownloaded => 'ダウンロード済みのコピー';

  @override
  String get dsPlaysFile => 'このデバイスのファイル';

  @override
  String dsPlaysMerged(String source) {
    return '$source(スマートマージ)';
  }

  @override
  String get dsVideoIdItag => '動画ID / itag';

  @override
  String get dsVideoId => '動画ID';

  @override
  String get dsFile => 'ファイル';

  @override
  String get dsQuality => '音質';

  @override
  String get dsFormat => 'フォーマット';

  @override
  String get dsSampleRate => 'サンプルレート';

  @override
  String get dsBitDepth => 'ビット深度';

  @override
  String dsBits(int bits) {
    return '$bitsビット';
  }

  @override
  String get dsBitrate => 'ビットレート';

  @override
  String dsKbpsAvg(int avg) {
    return '$avg kbps(平均)';
  }

  @override
  String dsKbpsNowAvg(int now, int avg) {
    return '$now kbps(平均 $avg)';
  }

  @override
  String get dsChannels => 'チャンネル';

  @override
  String get dsMono => 'モノラル';

  @override
  String get dsStereo => 'ステレオ';

  @override
  String dsChannelCount(int count) {
    return '$countチャンネル';
  }

  @override
  String get dsContainer => 'コンテナ';

  @override
  String get dsFileSize => 'ファイルサイズ';

  @override
  String get dsFrequencyRange => '周波数レンジ';

  @override
  String dsUpToNyquist(String khz) {
    return '$khzまで(ナイキスト)';
  }

  @override
  String get dsTheoreticalRange => '理論上のダイナミックレンジ';

  @override
  String get dsMeasuring => '測定中';

  @override
  String get dsReadingFile => 'ファイル全体を読み込み中…';

  @override
  String get dsSpectrum => 'スペクトル';

  @override
  String dsCutLossless(String khz) {
    return '$khzでカット:MP3かAACから作られたらしい';
  }

  @override
  String dsCutLossy(String khz) {
    return '$khzでカット(ロッシーファイルではふつう)';
  }

  @override
  String get dsUpsampled => '約22 kHzより上が空:44.1 / 48 kHzからのアップサンプル';

  @override
  String dsFullBand(String khz) {
    return 'フルバンド、$khzまで';
  }

  @override
  String get dsBitsUsed => '使われているビット';

  @override
  String dsBitsPadded(int used, int stored) {
    return '$storedのうち$used:16ビットのファイルを水増し';
  }

  @override
  String dsBitsAll(int stored) {
    return '$storedすべて';
  }

  @override
  String dsBitsOf(int used, int stored) {
    return '$storedのうち$used';
  }

  @override
  String get dsDynamicRange => 'ダイナミックレンジ';

  @override
  String get dsDrDynamic => 'ダイナミック';

  @override
  String get dsDrModerate => 'やや圧縮';

  @override
  String get dsDrHeavy => '強く圧縮';

  @override
  String get dsLoudness => 'ラウドネス';

  @override
  String dsPeak(String db) {
    return 'ピーク $db dBFS';
  }

  @override
  String dsTruePeak(String db) {
    return 'トゥルーピーク $db dBTP';
  }

  @override
  String get dsMeasuredGain => '測定したゲイン';

  @override
  String dsMeasuredGainValue(String gain) {
    return '$gain dB(ReplayGainタグがないときの音量調整に使う)';
  }

  @override
  String get dsDecoded => 'デコード';

  @override
  String get dsEffects => 'エフェクト';

  @override
  String get dsNone => 'なし';

  @override
  String get dsVolume => '音量';

  @override
  String get dsMuted => 'ミュート';

  @override
  String get dsLeveling => '音量の均一化';

  @override
  String get dsOff => 'オフ';

  @override
  String get dsOn => 'オン';

  @override
  String get dsNoReplayGain => 'ReplayGainタグなし';

  @override
  String dsLoudnessTarget(String lufs, String target) {
    return '$lufs LUFS(目標 $target LUFS)';
  }

  @override
  String get dsTempoPitch => 'テンポ / ピッチ';

  @override
  String dsTempoPitchValue(String tempo, String pitch) {
    return '$tempo× / $pitch半音';
  }

  @override
  String get dsCrossfade => 'クロスフェード';

  @override
  String get dsClipProtection => 'クリップ防止';

  @override
  String get dsResampled => 'リサンプル';

  @override
  String get dsDevice => 'デバイス';

  @override
  String get dsBluetooth => 'Bluetooth';

  @override
  String get dsBtAllow => 'コーデック:付近のデバイスを許可して';

  @override
  String get dsBtUnknown => 'コーデック不明';

  @override
  String get dsDacReceives => 'DACへの入力';

  @override
  String get dsDirectUsb => 'ダイレクトUSB';

  @override
  String get dsBitPerfect => 'Bit-perfect';

  @override
  String get dsYes => 'はい';

  @override
  String get dsNo => 'いいえ';

  @override
  String get dsConnectionSpeed => '接続速度';

  @override
  String get dsReadingNow => '読み込み速度';

  @override
  String get dsReceived => '受信済み';

  @override
  String dsReceivedOf(String received, String total) {
    return '$totalのうち$received';
  }

  @override
  String get dsBufferHealth => 'バッファ';

  @override
  String get dsStreamUrlFrom => 'ストリームURLの取得元';

  @override
  String get dsSpectrogram => 'スペクトログラム';

  @override
  String get surroundUpmix => 'サラウンドにアップミックス';

  @override
  String get surroundUpmixSubtitle =>
      'ステレオの曲が周りの7.1の部屋に広がる：ボーカルは前のまま、空間の響きが横と後ろへ。5.1 / 7.1の曲(Dolby Atmosも)はいつもチャンネルごとの位置で鳴る。';

  @override
  String get bassManagement => 'バスマネージメント';

  @override
  String get bassManagementSubtitle => 'クロスオーバーより下の低音をサブウーファーへ、残りをメインスピーカーへ送る。サブウーファーのチャンネルがある出力(2.1以上)が必要。ステレオの曲のみ。';

  @override
  String get bassCrossover => 'クロスオーバー周波数';

  @override
  String get bassCrossoverBody => 'これより下の音はサブウーファーへ送られる。80 Hzが一般的。';

  @override
  String get passthrough => 'Dolby Atmos';

  @override
  String get passthroughSubtitle => '対応する Dolby や DTS の音声を AV アンプやサウンドバーへ直接送ります。Riflay の音量調整やエフェクトは適用されません。';

  @override
  String get kwSurroundUpmix => 'dolby atmos, 空間オーディオ, サラウンド, 7.1, 3d, アップミックス';

  @override
  String get kwPassthrough => 'dolby atmos, hdmi, spdif, 光デジタル, AVアンプ, サウンドバー, ビットストリーム, dts, truehd';

  @override
  String get fxUpmix => 'サラウンドにアップミックス';

  @override
  String dsAtmosBed(int channels) {
    return '$channelsチャンネルのベッドをデコード。高さ方向のオブジェクトはAVアンプが必要(パススルー)';
  }

  @override
  String get dsPassthrough => 'パススルー';

  @override
  String dsPassthroughValue(String codec) {
    return '$codecをデコードせずにアンプへ';
  }

  @override
  String get dsVirtualRoom => 'バーチャルスピーカー';

  @override
  String get dsRoomStereo => 'スピーカー2台(ステレオ)';

  @override
  String get dsRoomSurround => '7.1の部屋、チャンネルごとの位置';

  @override
  String get dsRoomUpmix => '7.1の部屋、ステレオからアップミックス';

  @override
  String get autoEq => 'ヘッドホン・イヤホンに合わせた EQ';

  @override
  String get autoEqSubtitle => '機種名で検索し、測定データに基づいて音を調整します。';

  @override
  String get autoEqPick => 'ヘッドホンかIEMを選ぶ';

  @override
  String get autoEqSearch => 'モデルを検索(例:KZ ZSN Pro)';

  @override
  String get autoEqLoading => 'モデルの一覧を読み込み中…';

  @override
  String autoEqModels(int count) {
    return '$count 件のプロファイルがあります。メーカー名と機種名で検索できます。';
  }

  @override
  String get autoEqNoResults => '機種が見つかりません。メーカー名と機種名だけで検索してみてください。';

  @override
  String get autoEqLoadFailed => 'EQ プロファイルを読み込めませんでした。接続を確認して再試行してください。';

  @override
  String autoEqFailed(String error) {
    return 'AutoEQを読み込めませんでした:$error';
  }

  @override
  String autoEqApplied(String name) {
    return '$name向けにイコライザーを設定した';
  }

  @override
  String autoEqAppliedFitted(String name, String db) {
    return '$name向けにイコライザーを設定した(プロファイルとの差 ±$db dB以内)';
  }

  @override
  String get clearCache => 'キャッシュを削除';

  @override
  String clearCacheSubtitle(String size) {
    return 'カバー、オンラインの歌詞など、Riflayがまた取得できるもの $size。音楽は消えない。';
  }

  @override
  String get clearCacheCounting => '計算中…';

  @override
  String clearCacheConfirm(String size) {
    return 'キャッシュ $size を削除しますか?';
  }

  @override
  String get clearCacheConfirmBody => 'カバーと歌詞は必要なときにまたダウンロードされます。ライブラリ、ダウンロード、プレイリスト、設定、自分で書いた歌詞、ラウドネスの測定結果は残ります。';

  @override
  String get clearCacheAction => '削除';

  @override
  String clearCacheDone(String size) {
    return '$size を空けた';
  }

  @override
  String get kwClearCache => 'キャッシュ, ストレージ, 容量, 空き, 掃除, 一時ファイル';

  @override
  String get cleanUpData => 'データをクリーンアップ';

  @override
  String get cleanUpDataSubtitle => 'インストールしたばかりの状態に戻します。ダウンロードした曲は残ります。';

  @override
  String get cleanUpDataQuestion => 'すべてのデータをクリーンアップしますか？';

  @override
  String get cleanUpDataBody =>
      '設定、ライブラリ、プレイリスト、履歴、保存したBlend、ストリーク、Wrap、キャッシュ、その他のRiflayのファイルが削除され、予約済みの通知はキャンセルされます。ダウンロードした曲はフォルダに残ります。元に戻せません。';

  @override
  String get cleanUpSignOut => 'サインアウトもする';

  @override
  String get cleanUpSignOutSubtitle => 'オフ: YouTube Music、Spotify、Scrobble、サーバー、Discordのサインインは残ります。';

  @override
  String get cleanUpAction => 'クリーンアップ';

  @override
  String get cleaningUpData => 'クリーンアップ中…';

  @override
  String get cleanUpDone => 'データをクリーンアップしました';

  @override
  String get couldntCleanUp => 'データをクリーンアップできませんでした';

  @override
  String get kwCleanUpData => 'リセット, 初期化, 全データ削除, やり直し, 新規インストール, サインアウト';

  @override
  String get cleanUpConfirmWord => '削除';

  @override
  String cleanUpTypeToConfirm(String word) {
    return '確認のため「$word」と入力';
  }

  @override
  String get dsDeviceRate => 'デバイスのサンプルレート';

  @override
  String get dsDeviceFormat => 'デバイスのフォーマット';

  @override
  String get dsMixerBuffer => 'ミキサーのバッファ';

  @override
  String dsMixerBufferValue(String ms, int frames) {
    return '$ms ms · $framesフレーム';
  }

  @override
  String get dsLowLatency => '低遅延オーディオ';

  @override
  String get dsProAudio => 'プロオーディオ';

  @override
  String get dsSpatialAudio => '空間オーディオ';

  @override
  String get dsSystemVolume => 'システムの音量';

  @override
  String get dsSupported => '対応';

  @override
  String get dsNotSupported => '非対応';

  @override
  String get topicSources => '音楽ソース';

  @override
  String get topicSourcesSummary => 'SoundCloud、Monochrome、SpotiFLAC拡張機能:検索と再生に使える追加のソース';

  @override
  String get sourcesAbout => '追加の音楽サービス。どれもオンにするまでオフ。';

  @override
  String get sourceMonochromeSubtitle => '検索の「すべて」にMonochromeの音楽を表示。利用可能な場合はFLACで再生';

  @override
  String get openMusicLink => '音楽リンクを開く';

  @override
  String get monochromeCantCast => 'キャストする前にこのMonochromeの曲をダウンロードしてください。';

  @override
  String get openMusicLinkBody => 'YouTube、SoundCloud、Monochromeのリンクを貼り付けて音楽を再生・取り込みできます。';

  @override
  String get kwSources => 'flac, ロスレス, soundcloud, monochrome, spotiflac, 拡張機能, スマートマージ, 最高音質, ソース';

  @override
  String get smartMerge => 'スマートマージ';

  @override
  String get smartMergeSubtitle =>
      'ライブラリに同じ録音のロスレスファイルがあれば、YouTube Musicの曲をそのファイルで再生します。カバー、歌詞、動画はそのままです。なければYouTubeを使います。曲メニューから音声ソースを手動で選ぶこともできます。';

  @override
  String get smartMergeToday => '今日';

  @override
  String smartMergeTodayStats(String lossless, String youtube, String limited, String kept) {
    return 'ロスレス $lossless · YouTube Music $youtube · リクエスト制限で保留 $limited · ディスクキャッシュ $kept';
  }

  @override
  String get smartMergeCache => '再生した曲をディスクに保存';

  @override
  String smartMergeCacheSubtitle(String size) {
    return 'もう一度再生する曲はここからすぐ開き、ソースに問い合わせません(リクエスト制限に当たりにくくなります)。現在 $size 使用中';
  }

  @override
  String get smartMergeCacheClear => '消去';

  @override
  String smartMergeBadge(String source) {
    return '音声:$source';
  }

  @override
  String smartMergeLossierBadge(String source) {
    return '$sourceにはこの曲が低音質でしかないため、YouTube Musicから再生しています';
  }

  @override
  String smartMergePendingBadge(String source) {
    return '$sourceからロスレス音源を取得中: 準備ができ次第、同じ位置から切り替わります';
  }

  @override
  String smartMergeLimitedBadge(String source) {
    return '$sourceがリクエストを制限中のため、YouTube Musicから再生しています。制限が解除されると自動で$sourceに切り替わります';
  }

  @override
  String get spotifyCanvas => 'Canvas';

  @override
  String get spotifyCanvasSubtitle => 'Spotifyが曲と一緒に流すループ動画を、MVの代わりにビデオモードで表示する(ベータ機能でビデオモードをオンに)';

  @override
  String get spotifyHistory => 'Spotifyの再生履歴に追加';

  @override
  String get spotifyHistorySubtitle =>
      'Spotifyから再生した曲が「最近再生した項目」とWrappedに反映されます。Spotifyデスクトップアプリと同じ方法で報告しますが、Spotifyは他のアプリにこれを許可していません。リスクはアカウントが負います。';

  @override
  String get spotifyHistoryDesktopOnly => 'パソコン版のRiflayが必要です。この端末ではSpotifyの曲はYouTube Musicから再生され、Spotifyには反映されません。';

  @override
  String spotifyListenSent(String title) {
    return 'Spotifyに送信済み: $title';
  }

  @override
  String spotifyListenNotFromSpotify(String title) {
    return '未送信: $title はSpotifyではなくYouTube Musicから再生されました';
  }

  @override
  String spotifyListenFailed(String title, String reason) {
    return '未送信: $title($reason)';
  }

  @override
  String get soloist => 'Spotify Soloist';

  @override
  String get soloistSubtitle =>
      'Spotify公式のプレーヤーで、内蔵プレーヤーの代わりにSpotifyの曲を再生します。内蔵プレーヤーで再生できないアカウントでも使えます。Spotifyはアプリへの同梱を認めていないため、Spotifyのサイトでダウンロードしてキーを作成してください。RiflayのEQやエフェクトはこの音には適用されません。';

  @override
  String get soloistDownloadPage => 'ダウンロードページ';

  @override
  String get soloistChooseProgram => 'プログラムを選択';

  @override
  String soloistProgramChosen(String name) {
    return 'プログラム: $name';
  }

  @override
  String get soloistKey => 'Soloistのキー';

  @override
  String get soloistGetKey => 'キーを作成';

  @override
  String get soloistUse => 'Spotifyの曲にSoloistを使う';

  @override
  String get soloistStarting => 'Soloistを起動中…';

  @override
  String soloistNeedsPairing(String device) {
    return '同じネットワークのSpotifyアプリで、デバイスとして「$device」を一度選んでください。';
  }

  @override
  String get soloistReady => '準備完了: Spotifyの曲はSoloistで再生されます';

  @override
  String get soloistExpired => 'このSoloistのビルドは期限切れです。Spotifyから新しいものをダウンロードして選んでください。';

  @override
  String soloistFailed(String reason) {
    return 'Soloistが停止しました($reason)';
  }

  @override
  String sourceInSearch(String source) {
    return '検索に$source';
  }

  @override
  String fromSource(String source) {
    return '$sourceから';
  }

  @override
  String sourceUnavailable(String source) {
    return '$sourceに接続できませんでした。もう一度お試しください。';
  }

  @override
  String addFolderNamed(String name) {
    return '「$name」を追加';
  }

  @override
  String get folderOnlyAdd => '追加だけ';

  @override
  String get folderOnlyAddSubtitle => '曲をライブラリに入れる';

  @override
  String get folderAsPlaylist => 'プレイリストとして追加';

  @override
  String get folderAsPlaylistSubtitle => 'このフォルダに合わせて変わるプレイリスト';

  @override
  String get folderPlaylist => 'フォルダのプレイリスト';

  @override
  String get makeFolderPlaylist => 'プレイリストとして表示';

  @override
  String get removeFolderPlaylist => 'プレイリストから外す';

  @override
  String get folderPlaylistRemoved => 'プレイリストから外しました。フォルダと曲はそのままです。';

  @override
  String get spotiflacDownloadToPlay => 'この曲を再生するには、先にダウンロードしてください。';

  @override
  String get spotiflacVerify => 'ソースを認証';

  @override
  String get spotiflacVerificationRequired => 'ブラウザでソースを認証してから、ダウンロードを再試行してください。';

  @override
  String get showPlayerClose => 'プレーヤーを閉じるボタンを表示';

  @override
  String get showPlayerCloseSubtitle => 'Classic以外のスタイルで上部の矢印を表示します。非表示のときは下にスワイプして閉じます。';

  @override
  String get catalogueDownloader => 'メタデータ専用カタログのダウンロード元';

  @override
  String get downloadSource => 'ダウンロード元';

  @override
  String downloadMatchTitle(String source) {
    return '$sourceで一致する曲を探す';
  }

  @override
  String get downloadMatchReview => 'ダウンロードする音源を選び、アーティスト・バージョン・再生時間を確認してください。';

  @override
  String get downloadMatchFailed => 'このソースを検索できませんでした。再試行するか別のソースを選んでください。';

  @override
  String get downloadMatchEmpty => '一致する曲がありません。短い曲名か別のソースをお試しください。';

  @override
  String get introSkip => 'イントロをスキップ';

  @override
  String get trayShuffle => 'シャッフル';

  @override
  String get trayRepeat => 'リピート';

  @override
  String get trayRepeatOne => '1曲';

  @override
  String get roomChat => 'ルームチャット';

  @override
  String get roomChatEmpty => '一緒に聴いている人に挨拶しましょう。';

  @override
  String get roomChatHint => 'メッセージを入力…';

  @override
  String get roomChatSend => '送信';

  @override
  String get copySongTitle => '曲名をコピー';

  @override
  String get copyFailed => 'コピーできませんでした。もう一度お試しください。';

  @override
  String get networkProxy => 'ネットワークプロキシ';

  @override
  String get networkProxyAbout => '接続先のネットワークで必要な場合にプロキシを使います。音楽サービスごとの利用制限は引き続き適用されます。';

  @override
  String get networkProxyAddress => 'HTTPプロキシのアドレス';

  @override
  String get networkProxyBypass => 'プロキシを使用しないドメイン';

  @override
  String get networkProxyBypassHint => 'ドメインはカンマまたは改行で区切ります。サブドメインも含まれます。ローカル機器とLANには常に直接接続します。';

  @override
  String get networkProxyScope => '以降のアプリのHTTPリクエストとyt-dlpに適用されます。変更後は再生を再開してください。ログイン用ブラウザは独自のネットワーク設定を使用します。';

  @override
  String get networkProxyInvalid => 'ユーザー名やパスワードを含まないhttp://host:portと、有効な除外ドメインを入力してください。';

  @override
  String get networkProxySaved => 'プロキシ設定を保存しました。以降のリクエストに新しいルールを使用します。';

  @override
  String get networkProxySaveFailed => 'プロキシ設定を保存できませんでした。もう一度お試しください。';

  @override
  String get seekStep => 'シーク間隔';

  @override
  String get seekStepHint => 'Shift＋左右の矢印キーで曲の中を移動する秒数です。オフにすると、このショートカットが無効になります。';

  @override
  String get scSeekBackward => '巻き戻す';

  @override
  String get scSeekForward => '早送りする';

  @override
  String seekStepSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String seekSkipSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get coverAppLogo => 'Riflayロゴ';

  @override
  String get keepPhoneNavOpen => 'ナビゲーションを常に展開';

  @override
  String get coverZoomIn => '拡大';

  @override
  String get coverZoomOut => '縮小';

  @override
  String get coverPreview => 'カバーのサムネイルプレビュー';

  @override
  String get coverRotate => '右に回転';

  @override
  String get coverFlip => '左右反転';

  @override
  String get coverReset => '切り抜きをリセット';

  @override
  String get coverGestureHint => 'ドラッグして写真を移動します。ピンチ、スクロール、またはスライダーで拡大縮小できます。';

  @override
  String get playlistOptions => 'プレイリストのオプション';

  @override
  String get pinPlaylist => 'プレイリストを固定';

  @override
  String get unpinPlaylist => 'プレイリストの固定を解除';

  @override
  String get movePlaylistUp => 'プレイリストを上に移動';

  @override
  String get movePlaylistDown => 'プレイリストを下に移動';

  @override
  String get sortPlaylists => 'プレイリストを並べ替え';

  @override
  String get playlistLibraryOrder => 'ライブラリ順';

  @override
  String get playlistCustomOrder => 'カスタム順';

  @override
  String get hidePhoneNavLabels => '下部ナビゲーションのラベルを隠す';

  @override
  String get notchLyrics => 'アイランドに歌詞';

  @override
  String get notchLyricsSubtitle => 'プレーヤーを閉じている間、歌っている行を画面上部に表示';

  @override
  String get notchNotificationsOnly => 'アイランドは通知のみ';

  @override
  String get notchNotificationsOnlySubtitle => 'ライブ表示(ダウンロード、スリープタイマー、一緒に聴く、アラーム、歌詞)と長押しのプレーヤーを出さない';

  @override
  String removeSelectedTracksBody(int count) {
    return '選択した$count曲をこのプレイリストから削除しますか？';
  }

  @override
  String get editPlaylists => 'プレイリストを編集';

  @override
  String get pinTrack => '曲を固定';

  @override
  String get unpinTrack => '曲の固定を解除';

  @override
  String get miniGlassTint => 'ミニプレーヤーのLiquid Glassの色';

  @override
  String get playerGlassTint => '再生画面のLiquid Glassの色';

  @override
  String get followCover => 'アートワークに合わせる';

  @override
  String get playingFromLabel => '再生元';

  @override
  String get optionalTools => 'オプション機能';

  @override
  String get playlistSearch => 'プレイリスト内を検索';

  @override
  String get recentPlaylistPicker => '最後に選んだプレイリストを記憶';

  @override
  String get undoRemoval => '曲の削除を取り消す';

  @override
  String get resumeLongTracks => '長時間の音声を再開';

  @override
  String get playlistDownloadStatus => 'プレイリストのダウンロード状況';

  @override
  String get jumpToPlaying => '再生中の曲へ移動';

  @override
  String get copyLyricsLines => '長押しで歌詞の行をコピー';

  @override
  String get hideRecommendations => '曲をおすすめに表示しない';

  @override
  String get noMatchingSongs => '一致する曲がありません';

  @override
  String get searchPlaylists => 'プレイリストを検索';

  @override
  String get dontRecommendAgain => '今後おすすめに表示しない';

  @override
  String resumeAt(String time) {
    return '$timeから再開';
  }

  @override
  String playlistOfflineProgress(int ready, int total) {
    return '$total曲中$ready曲をオフラインで再生可能';
  }

  @override
  String playlistDownloadsFailed(int count) {
    return 'ダウンロード失敗: $count件';
  }

  @override
  String get autoDownloadLiked => '高評価した曲を自動でダウンロード';

  @override
  String get dailySleepTimer => '毎日のスリープタイマー';

  @override
  String get dailyPlaylistAlarm => '毎日のプレイリストアラーム';

  @override
  String get scheduleWhileRunning => 'Riflay の起動中に動作します';

  @override
  String get karaoke => 'カラオケ';

  @override
  String get karaokeHint => '曲のボーカルを小さくしたり消したりして一緒に歌えます。分離は曲ごとに一度だけ、この端末で行います。';

  @override
  String karaokeDownloadNote(int size) {
    return 'オンにすると、ボーカル分離モデル（約 $size MB）を一度だけダウンロードします。';
  }

  @override
  String karaokeDownloading(int percent) {
    return '分離モデルをダウンロード中… $percent%';
  }

  @override
  String get karaokeReading => '曲を読み込み中…';

  @override
  String karaokeSeparating(int percent) {
    return 'ボーカルを分離中… $percent%';
  }

  @override
  String get karaokeReady => 'ボーカルを分離しました。次回からこの曲はすぐに始まります。';

  @override
  String get karaokeUnsupported => 'この曲の配信元は分離できません。曲をダウンロードしてからお試しください。';

  @override
  String get karaokeFailed => 'この曲を分離できませんでした。';

  @override
  String get karaokeUnavailable => 'カラオケは iPhone と iPad ではまだ使えません。';

  @override
  String get karaokeVocals => 'ボーカル';

  @override
  String get karaokeMusic => '伴奏';

  @override
  String get audiobook => 'オーディオブック / ポッドキャスト';

  @override
  String get audiobookOn => '位置と速度を記憶';

  @override
  String get audiobookHint => '止めた場所から、この本に設定した速度で再開します。';

  @override
  String get audiobookSpeed => 'この本の速度';

  @override
  String get audiobookBack => '15秒戻る';

  @override
  String get audiobookForward => '30秒進む';

  @override
  String get bookmarks => 'ブックマーク';

  @override
  String get bookmarkAdd => 'ここにブックマーク';

  @override
  String get bookmarkNote => 'メモ（任意）';

  @override
  String get bookmarksEmpty => 'ブックマークはまだありません。';

  @override
  String get connectTitle => 'Riflay Connect';

  @override
  String get connectSummary => '別の端末からパソコンの Riflay を操作します';

  @override
  String get connectIntro => 'スマホや別のパソコンから、このパソコンの再生・一時停止・キュー追加ができます。音楽はこのパソコンに残り、コマンドと再生情報だけが暗号化されてインターネットを通ります。';

  @override
  String get connectThisComputer => 'このパソコン';

  @override
  String get connectAllow => 'リモート操作を許可';

  @override
  String get connectAllowSubtitle => 'Riflay を開いている間、ペアリング済みの端末が再生を操作できます。';

  @override
  String get connectUnreachable => 'サーバーに接続できません。再試行しています…';

  @override
  String get connectPairDevice => '端末をペアリング';

  @override
  String get connectPairingCode => 'ペアリングコード';

  @override
  String get connectPairingHowTo => 'もう一方の端末で Riflay Connect を開き、このコードを入力するか QR コードを読み取ってください。コードは一度だけ使え、5 分で無効になります。';

  @override
  String get connectPairingQrSemantics => 'ペアリングコードの QR コード';

  @override
  String get connectCancelPairing => 'ペアリングを中止';

  @override
  String connectRequest(String name) {
    return '$name がこのパソコンの Riflay を操作しようとしています。';
  }

  @override
  String get connectDeny => '許可しない';

  @override
  String get connectPairedDevices => 'ペアリング済みの端末';

  @override
  String get connectNoControllers => 'まだペアリングされた端末はありません。';

  @override
  String get connectActiveNow => '接続中';

  @override
  String get connectRevoke => 'アクセスを取り消す';

  @override
  String get connectControlTitle => 'パソコンを操作';

  @override
  String get connectControlIntro => 'パソコンで「設定 › Riflay Connect」を開き、リモート操作をオンにして「端末をペアリング」を選び、表示されたコードをここに入力してください。';

  @override
  String get connectPair => 'ペアリング';

  @override
  String get connectWaitingConfirm => 'パソコンでの確認を待っています…';

  @override
  String get connectYourComputers => 'あなたのパソコン';

  @override
  String get connectForget => '削除';

  @override
  String get connectConnected => '接続済み';

  @override
  String get connectConnecting => '接続中…';

  @override
  String get connectDisconnected => '未接続。再試行しています…';

  @override
  String get connectStopControlling => '操作をやめる';

  @override
  String get connectNothingPlaying => '再生中の曲はありません';

  @override
  String get connectAddHere => 'この端末で再生中の曲を追加';

  @override
  String get connectAddHint => '今のところ、他のパソコンのキューに追加できるのは YouTube の曲だけです。';

  @override
  String get connectRepeatOff => 'リピートなし';

  @override
  String get connectRepeatAll => '全曲リピート';

  @override
  String get connectRepeatOne => '1 曲リピート';

  @override
  String get connectShuffle => 'シャッフル';

  @override
  String get connectBadCode => 'ペアリングコードではありません。確認してもう一度お試しください。';

  @override
  String get connectPairUnreachable => 'サーバーに接続できません。インターネット接続を確認してください。';

  @override
  String get connectPairNotFound => 'パソコンから応答がありません。コードと、パソコンの画面にまだ表示されているかを確認してください。';

  @override
  String get connectPairDenied => 'パソコンで許可されませんでした。';

  @override
  String get connectRevokedNotice => 'この端末はパソコンから削除されました。';

  @override
  String get notAConnectQr => 'この QR コードは Riflay Connect のペアリングコードではありません。';

  @override
  String get connectQrHowTo => 'もう一方の端末の Riflay で Riflay Connect を開き、「QR コードを読み取る」を選んでください。';

  @override
  String get connectShareTitle => '共有する音楽';

  @override
  String get connectShareSummary => 'ペアリングした端末とアルバム、アーティスト、プレイリストを共有';

  @override
  String get connectShareIntro =>
      '共有するものを選びます。送られるのは名前、アーティスト、年、曲名だけで、ファイルや保存場所は送られません。相手は見るだけで変更できず、共有はいつでも止められます。両方の端末が接続されている必要があります。';

  @override
  String get connectShareByYou => 'あなたが共有中';

  @override
  String get connectShareWithYou => 'あなたに共有中';

  @override
  String get connectShareNothingYet => 'まだ共有されているものはありません。';

  @override
  String get connectShareNoneOnDevice => '共有できるアルバム、アーティスト、プレイリストがこの端末にありません。';

  @override
  String get connectShareOffline => '接続されていません。最後に受信した内容を表示しています。';

  @override
  String get connectShareLoading => '曲を読み込み中…';

  @override
  String get connectShareSaveCopy => 'コピーを保存';

  @override
  String get connectShareCopies => 'あなたのコピー';

  @override
  String get connectShareCopiesHint => 'コピーは名前の変更や削除ができます。共有した相手の変更には追従しません。';

  @override
  String connectShareReadOnly(String name) {
    return '$name が共有中。見るだけで変更はできません。';
  }

  @override
  String get connectOwnTitle => '自分のファイルとして配信する';

  @override
  String get connectOwnHint =>
      'ペアリングした端末がこのコンピューターからこれらの曲を再生できます。自分のものとして印を付けたファイルだけが配信され、ストリーミングサービスの曲やサービスからダウンロードした曲は配信されません。';

  @override
  String get connectStreamFailed => 'コンピューターに接続できませんでした。同じWi-Fiまたはネットワークで再試行するか、Riflay Connectでリレーを設定してください。';

  @override
  String get chords => 'コード';

  @override
  String get chordsGuessed => 'このコードは曲の音から自動で推定したもので、間違っていることがあります。正確なコードはChordProファイルで。';

  @override
  String get useMyChordFile => '自分のコードファイルを使う (ChordPro)';

  @override
  String get removeMyChordFile => '自分のコードファイルを削除';

  @override
  String get chooseChordFile => 'ChordProファイルを選ぶ';

  @override
  String get yourChordsInUse => '自分のコードを使ってる';

  @override
  String get chordsNotFound => 'この曲のコードがありません: ChordProファイルを追加するか、この端末のファイルから再生してください';

  @override
  String get chordsUnheard => 'この曲の音声を読み取れず、コードを解析できませんでした';

  @override
  String get chordsAnalyzing => 'コードを解析中…';

  @override
  String get chordsOriginalKey => '原曲キー';

  @override
  String chordsCapo(int capo) {
    return 'カポ $capo';
  }

  @override
  String get chordsEasy => 'かんたん';

  @override
  String get chordsEasyHint => 'すべてのコードをシンプルなメジャー/マイナーで表示します: Cmaj7 は C、Am7 は Am、D/F# は D';

  @override
  String chordsUseCapo(int capo) {
    return 'カポ $capo: オープンコードで';
  }

  @override
  String get chordsEdit => 'コードを編集';

  @override
  String get chordsEditHint => 'コードを角かっこで、始まる単語の直前に書きます。例: [C]hello [G]world。保存したコードは自動のコードの代わりに使われます。';

  @override
  String get chordsGuessedShort => 'コードは自動検出';

  @override
  String get chordsTapForDiagram => 'コードをタップでダイアグラム';

  @override
  String get chordsAutoWarning => 'このコードは自動で生成されたもので、間違っていることがあります';

  @override
  String get chordsChange => 'コードを変更';

  @override
  String get chordsChanged => 'コードを変更しました';

  @override
  String get chordsRoot => 'ルート';

  @override
  String get chordsQuality => '種類';

  @override
  String get chordsBass => 'ベース音';

  @override
  String get chordsBassNone => 'なし';

  @override
  String get chordsInvalid => 'Am7 や G/B のようにコードを入力してください';

  @override
  String chordsBackToOriginal(String chord) {
    return '$chord に戻す';
  }

  @override
  String get chordsEditModeOn => 'コードを修正';

  @override
  String get chordsEditModeOff => 'コードの修正を終了';

  @override
  String get chordsEditModeHint => '編集モード: コードをタップして変更';

  @override
  String get appIcon => 'アプリアイコン';

  @override
  String get appIconSubtitle => 'ホーム画面の Riflay アイコンを選びます。';

  @override
  String get appIconOriginal => 'オリジナル';

  @override
  String get appIconViolet => 'バイオレット';

  @override
  String get appIconMidnight => 'ミッドナイトブルー';

  @override
  String get appIconJade => 'ジェイドグリーン';

  @override
  String get appIconRose => 'ダスティローズ';

  @override
  String get appIconAmber => 'アンバー';

  @override
  String get appIconPlumPop => 'プラムポップ';

  @override
  String get appIconCreamMix => 'クリームミックス';

  @override
  String get appIconFailed => 'アプリアイコンを変更できませんでした。';

  @override
  String get scShowWindow => 'Riflay を表示または非表示';

  @override
  String get scInAppSection => 'アプリ内ショートカット';

  @override
  String get scGlobalSection => 'グローバルホットキー';

  @override
  String get scGlobalSummary => 'トレイに最小化されていても再生を操作できます';

  @override
  String get scGlobalUnsupported => 'このデスクトップセッションではグローバルホットキーを利用できません。';

  @override
  String get scPressKeys => 'キーを押してください…';

  @override
  String get scClickToBind => '未設定';

  @override
  String get scGlobalNeedModifier => 'Ctrl・Alt・Shift・Win のいずれかを含めるか、Fキー・メディアキーを使ってください。';

  @override
  String get scGlobalConflict => '他のアプリで使用中';

  @override
  String get scResetDefaults => '初期設定に戻す';

  @override
  String get scClearShortcut => '解除';

  @override
  String get scEditHint => '変更したいショートカットをクリックしてください。Escでキャンセル。';

  @override
  String get abLoopTitle => 'A-Bループ・練習モード';

  @override
  String abLoopCount(int count) {
    return '$count回ループしました';
  }

  @override
  String get abLoopClear => '解除';

  @override
  String get abLoopPointA => 'A地点';

  @override
  String get abLoopPointB => 'B地点';

  @override
  String get abLoopSetNow => '現在位置';

  @override
  String get abLoopJumpToA => 'Aへ戻る';

  @override
  String get abLoopPracticeSpeed => '練習スピード';

  @override
  String get deviceProfilesTitle => 'デバイス別オーディオプロファイル';

  @override
  String get deviceProfilesSubtitle => '出力デバイスに応じてEQ・クロスフィード・ビットパーフェクトを自動切替';

  @override
  String deviceProfileSaved(String name) {
    return '$name のプロファイルを保存しました';
  }

  @override
  String deviceProfileSaveCurrent(String name) {
    return '$name に現在の設定を保存';
  }

  @override
  String get deviceProfilesEmpty => '保存されたプロファイルはありません。設定を調整して上のボタンから保存してください。';

  @override
  String get replayGainScannerTitle => 'ReplayGain / LUFS スキャナー';

  @override
  String get replayGainScannerSummary => 'ローカル音源を解析し、再エンコードなしでReplayGainタグを書き込みます';

  @override
  String get replayGainWriteTags => 'ファイルにタグを書き込む';

  @override
  String get replayGainWriteTagsSubtitle => 'REPLAYGAIN_TRACK_GAINとピーク情報をロスレスで更新します';

  @override
  String get replayGainAlbumGain => 'アルバムゲインを計算';

  @override
  String get replayGainAlbumGainSubtitle => 'アルバム単位で測定し、曲間の音量差を保ちます';

  @override
  String replayGainScanLibrary(int count) {
    return 'ローカル $count 曲をスキャン';
  }

  @override
  String replayGainDone(int succeeded, int failed) {
    return '完了: $succeeded件成功、$failed件失敗';
  }

  @override
  String get carModeTitle => 'カーモード';

  @override
  String get carModeExit => '終了';

  @override
  String get carModeGestureHint => '左右スワイプで曲送り · ダブルタップで再生/一時停止';

  @override
  String get subsonicTitle => 'OpenSubsonic / Navidrome';

  @override
  String get subsonicSubtitle => 'セルフホストのメディアサーバーからロスレスFLACやプレイリストを再生';

  @override
  String get subsonicServerUrl => 'サーバーURL';

  @override
  String get subsonicUsername => 'ユーザー名';

  @override
  String get subsonicPassword => 'パスワード';

  @override
  String get subsonicLosslessRaw => 'オリジナルロスレスで再生 (raw)';

  @override
  String get subsonicLosslessRawSubtitle => '変換なしでFLAC / ALAC / DSDをそのまま取得します';

  @override
  String get subsonicConnect => '接続';

  @override
  String get subsonicFillAllFields => 'サーバーURL、ユーザー名、パスワードを入力してください。';

  @override
  String subsonicConnectedTo(String server) {
    return '$server に接続しました';
  }

  @override
  String get subsonicSearchHint => 'サーバーのライブラリを検索…';

  @override
  String get autoSyncTitle => 'クロスデバイス自動同期';

  @override
  String get autoSyncSubtitle => '同期フォルダやWebDAVでプレイリスト・統計・EQ・ショートカットを同期';

  @override
  String get autoSyncFolder => '同期フォルダ';

  @override
  String get autoSyncPickFolderHint => 'SyncthingやNextcloudなどの同期フォルダを選択';

  @override
  String get autoSyncWebdavUrl => 'WebDAV フォルダURL';

  @override
  String get autoSyncOnLaunch => '起動時に自動同期';

  @override
  String get autoSyncNow => '今すぐ同期';

  @override
  String get autoSyncNever => '未同期';

  @override
  String autoSyncLast(String when) {
    return '最終同期: $when';
  }

  @override
  String get autoSyncPushed => 'ローカルの変更をリモートへ送信しました';

  @override
  String get autoSyncPulled => 'リモートから最新のスナップショットを復元しました';

  @override
  String get choose => '選択';

  @override
  String get jellyfinTitle => 'Jellyfin';

  @override
  String get jellyfinSubtitle => 'セルフホストのJellyfinサーバーからロスレス音源やプレイリストを再生';

  @override
  String get serverOfflinePin => 'オフライン保存';

  @override
  String serverOfflinePinned(int count) {
    return '$count曲をオフライン保存しました';
  }

  @override
  String get internetRadioTitle => 'インターネットラジオ';

  @override
  String get internetRadioSubtitle => 'Radio BrowserからFLACロスレスや世界のラジオ局を再生';

  @override
  String get internetRadioSearchHint => 'ラジオ局を検索…';

  @override
  String get internetRadioFavorites => 'お気に入り局';

  @override
  String get internetRadioStations => 'ラジオ局';

  @override
  String get libraryToolsTitle => 'ライブラリツール';

  @override
  String get exportPlaylistTitle => 'プレイリストを書き出し (M3U8 / XSPF)';

  @override
  String get exportPlaylistSubtitle => '他のプレイヤーでも使える標準形式で保存します';

  @override
  String get noPlaylistsYet => 'プレイリストがありません。';

  @override
  String get autoOrganizeTitle => 'ローカルファイルを自動整理';

  @override
  String get autoOrganizeSubtitle => 'メタデータタグに従ってフォルダとファイル名を整理します';

  @override
  String get autoOrganizePattern => 'フォルダ・ファイル名パターン';

  @override
  String get autoOrganizeCopyOnly => '元ファイルを移動せずコピーする';

  @override
  String get autoOrganizeRun => '保存先フォルダを選択';

  @override
  String autoOrganizeDone(int count) {
    return '$count件のファイルを整理しました';
  }

  @override
  String get musicBrainzTitle => 'MusicBrainz メタデータ検索';

  @override
  String get musicBrainzSubtitle => 'アルバム・発売年・Cover Art Archiveの情報を検索';

  @override
  String get musicBrainzLookup => '検索';

  @override
  String get customSmartPlaylistsTitle => 'カスタムスマートプレイリスト';

  @override
  String get customSmartPlaylistsSubtitle => 'ルールを組み合わせてライブラリから自動生成';

  @override
  String get playlistName => 'プレイリスト名';

  @override
  String get smartRuleValueHint => '値…';

  @override
  String get smartRuleMatchAll => 'すべてのルールに一致';

  @override
  String get batchLyricsTitle => 'オフライン歌詞を一括取得';

  @override
  String get batchLyricsSubtitle => 'ローカル音源の同期.lrcファイルをまとめて保存します';

  @override
  String get batchLyricsOverwrite => '既存の.lrcファイルを上書き';

  @override
  String batchLyricsStart(int count) {
    return '$count曲の歌詞を取得';
  }

  @override
  String batchLyricsDone(int downloaded, int skipped, int notFound) {
    return '完了: $downloaded件保存、$skipped件スキップ、$notFound件未検出';
  }

  @override
  String get connectHandoffHere => 'パソコンで続きを再生';

  @override
  String get musicAlarmTitle => 'ミュージックアラーム';

  @override
  String get musicAlarmSubtitle => 'フェードインでやさしく目覚める';

  @override
  String get musicAlarmFadeIn => 'フェードイン時間';

  @override
  String get musicAlarmCurrentQueue => '現在のキュー';

  @override
  String get musicAlarmSummary => 'アプリがバックグラウンドでも、好きな音楽で目覚める';

  @override
  String get musicAlarmRepeat => '繰り返し';

  @override
  String get musicAlarmRepeatOnce => '一度鳴ったら自動でオフ';

  @override
  String get musicAlarmRepeatDays => '選んだ曜日に鳴る';

  @override
  String get musicAlarmSound => 'アラームの音楽';

  @override
  String get musicAlarmSong => '1曲';

  @override
  String get musicAlarmPickSong => '曲を選ぶ';

  @override
  String get musicAlarmStop => '停止';

  @override
  String get musicAlarmSlideToStop => 'スライドして停止';

  @override
  String musicAlarmSnooze(int minutes) {
    return '$minutes分スヌーズ';
  }

  @override
  String musicAlarmRinging(String time) {
    return 'アラーム $time・タップで停止';
  }

  @override
  String musicAlarmNext(String when) {
    return '次回: $when';
  }

  @override
  String get musicAlarmTest => '今すぐ試す';

  @override
  String get musicAlarmClosedHint => 'Riflay が閉じている場合は通知からアラームが鳴ります。他のアプリの上に表示を許可すると、すぐに音楽が流れます。';

  @override
  String musicAlarmSoon(int minutes) {
    return '$minutes分後にアラーム';
  }

  @override
  String get musicAlarmSkip => 'スキップ';

  @override
  String get musicAlarmAdd => 'アラームを追加';

  @override
  String get musicAlarmLabel => 'ラベル';

  @override
  String get musicAlarmDelete => 'アラームを削除';

  @override
  String get musicAlarmEmpty => 'アラームはまだありません。追加して音楽で目覚めましょう。';

  @override
  String get musicAlarmEveryDay => '毎日';

  @override
  String get musicAlarmOnce => '1回のみ';

  @override
  String get musicAlarmEdit => 'アラームを編集';

  @override
  String get musicAlarmHeadsUpHint => 'Android では各アラームの10分前に通知が出て、もう起きていればスキップできます。';

  @override
  String get floatingLyricsTitle => 'フローティングミニ歌詞';

  @override
  String get floatingLyricsPin => '常に手前に表示';

  @override
  String get settingsGroupGeneral => '一般';

  @override
  String get settingsGroupDevices => 'デバイスと操作';

  @override
  String get settingsGroupSystem => 'システム';

  @override
  String get updateReminderTitle => 'アップデートの通知';

  @override
  String get updateReminderSubtitle => '起動時と、起動中は数時間ごとに新しいバージョンを自動で確認してお知らせします';

  @override
  String updateNoteTitle(String version) {
    return 'Riflay $version が利用できます';
  }

  @override
  String get updateNoteBody => 'タップして新機能を確認し、アップデートします。';

  @override
  String get updateNoteChannel => 'Riflay の新しいバージョンが出たとき';

  @override
  String get importPlaylistUrlTab => 'リンク (URL)';

  @override
  String get importPlaylistFileTab => 'ファイル (M3U / CSV)';

  @override
  String get importPlaylistFromUrl => 'リンクからプレイリストをインポート';

  @override
  String get importPlaylistFileHint => '端末内の .m3u・.m3u8・.csv プレイリストファイルを選択します。';

  @override
  String get androidAutoTitle => 'Android Auto とカーモード';

  @override
  String get androidAutoSummary => '車載ディスプレイ操作、音声検索、運転向け画面';

  @override
  String get androidAutoIntro => 'Android Auto や高コントラストのカーモードで運転中も安全に Riflay を操作できます。';

  @override
  String get androidAutoStatusTitle => 'MediaBrowser 連携';

  @override
  String get androidAutoStatusReady => '準備完了 — Android Auto 対応車載機に接続してそのまま再生できます。';

  @override
  String get androidAutoStatusAndroidOnly => 'Android Auto 対応車載機に接続した Android 端末で利用できます。';

  @override
  String get androidAutoBrowseTitle => '車載ライブラリフォルダ';

  @override
  String get androidAutoBrowseSubtitle => 'プレイリスト・アルバム・アーティスト・高評価・最近再生した曲・すべての曲を表示します。';

  @override
  String get androidAutoVoiceTitle => '音声コマンド';

  @override
  String get androidAutoVoiceSubtitle => 'Google アシスタントによるライブラリ内の音声検索に対応しています。';

  @override
  String get showInFolder => 'フォルダで表示';

  @override
  String get onThisDevice => 'このデバイス';

  @override
  String get yourDownloads => 'ダウンロード済み';

  @override
  String artistsCount(int count) {
    return '$count人のアーティスト';
  }

  @override
  String albumsCount(int count) {
    return '$count枚のアルバム';
  }

  @override
  String get listView => 'リスト表示';

  @override
  String get gridView => 'グリッド表示';

  @override
  String get importShortLink => 'リンクから';

  @override
  String get connectSpeaker => 'このデバイスの音楽をパソコンで再生';

  @override
  String connectSpeakerHint(String device) {
    return 'ここで再生した曲(検索、ライブラリ、キュー)は $device で再生されます。YouTube の曲はそのまま再生され、自分のファイルは「共有する音楽」で自分のものとしてマークした場合のみ再生されます。';
  }

  @override
  String get musicGacha => 'ミュージックガチャ';

  @override
  String get gachaIntro => '何を聴くか迷ったら、サイコロを振ってボードに選ばせよう。';

  @override
  String get gachaRoll => 'サイコロを振る';

  @override
  String get gachaEmpty => 'ライブラリに曲を追加してから、もう一度振ってください。';

  @override
  String gachaRolled(int total) {
    return '出た目は $total';
  }

  @override
  String get gachaRollAgain => 'ボーナス!もう一度振れます。';

  @override
  String get gachaFallback => 'その種類の曲がライブラリにないため、ランダムな曲です。';

  @override
  String get gachaAddedToQueue => 'キューに追加しました';

  @override
  String get gachaSpaceStart => 'スタート';

  @override
  String get gachaSpaceRandom => 'ランダムな曲';

  @override
  String get gachaSpaceArtist => 'ランダムなアーティスト';

  @override
  String get gachaSpaceAlbum => 'ランダムなアルバム';

  @override
  String get gachaSpaceForgotten => 'しばらく聴いていない曲';

  @override
  String get gachaSpaceFavorite => 'お気に入り';

  @override
  String get gachaSpaceChance => 'チャンスカード';

  @override
  String get gachaSpaceShort => '短い曲';

  @override
  String get gachaSpaceLong => '長い旅';

  @override
  String get gachaSpaceLossless => 'ハイファイ';

  @override
  String get gachaSpaceRecent => '最近追加';

  @override
  String get gachaChanceThreeRandom => 'ランダムに3曲';

  @override
  String get gachaChanceRecent => '最近追加した3曲';

  @override
  String get gachaChanceAlbum => 'アルバムをまるごと';

  @override
  String get gachaChanceArtistTrio => '1組のアーティストから3曲';

  @override
  String get gachaChanceRollAgain => 'ラッキー:もう一度振る';

  @override
  String blendSongsYt(int count) {
    return '$count曲 • YouTube Music';
  }

  @override
  String blendOnlineSongsRiflay(int count) {
    return 'オンライン$count曲 • Riflayプレイリスト';
  }

  @override
  String get blendYtPlaylist => 'YouTube Musicプレイリスト';

  @override
  String get blendAllOnlineSongs => 'すべてのオンライン曲';

  @override
  String blendSongsLibrary(int count) {
    return '$count曲 • Riflayライブラリ';
  }

  @override
  String blendLoadFailed(String error) {
    return 'プレイリストの曲を読み込めませんでした: $error';
  }

  @override
  String get blendEnterCodeFirst => '先に友だちのBlendコードを入力してください。';

  @override
  String get blendQrInvalid => 'このQRはRiflayのBlendプレイリストコードではありません。';

  @override
  String get blendPlaylist => 'Blendプレイリスト';

  @override
  String get blendLibrarySubtitle => 'コードでプレイリストをブレンド';

  @override
  String get blendViaCode => 'コードでBlendプレイリスト';

  @override
  String get blendIntro => '友だちとコードを共有してプレイリストを交換し、ひとつのBlendにまとめます。';

  @override
  String get blendCreateCode => 'コードを作成';

  @override
  String get blendEnterCode => 'コードを入力';

  @override
  String get blendYourName => 'あなたの名前';

  @override
  String get blendNameHint => '名前を入力';

  @override
  String get blendPickPlaylist => '共有するプレイリストを選択(複数可)';

  @override
  String get blendNoOnlineSongs =>
      'ライブラリやプレイリストにオンライン(YouTube Music)の曲がまだありません。オンラインの曲を追加するか、先にYouTube Musicにログインしてください。';

  @override
  String get blendPreparing => 'プレイリストを準備中…';

  @override
  String get blendCreateBlendCode => 'Blendコードを作成';

  @override
  String get blendFriendCode => '友だちのBlendコード';

  @override
  String get blendScanQr => 'BlendのQRをスキャン';

  @override
  String get blendConnect => '接続してBlend';

  @override
  String get blendShareCode => 'Blendコードを共有';

  @override
  String get blendShareHint => '友だちにBlendプレイリストを開いてもらい、このコードを入力するか下のQRをスキャンしてもらいます。';

  @override
  String get blendWaiting => '友だちの接続を待っています…(エンドツーエンド暗号化)';

  @override
  String get blendCodeCopied => 'Blendコードをクリップボードにコピーしました';

  @override
  String get blendCopyCode => 'コードをコピー';

  @override
  String get blendExchanging => '友だちとプレイリストを交換中…';

  @override
  String get blendConnecting => 'Blendコードに接続中…';

  @override
  String get blendEncrypted => 'すべての曲はAES-256で暗号化して送信されます。';

  @override
  String blendTasteMatch(int percent) {
    return '相性 $percent%';
  }

  @override
  String blendSongCount(int count) {
    return 'Blend $count曲';
  }

  @override
  String blendSharedSongCount(int count) {
    return '共通の曲 $count';
  }

  @override
  String blendSharedArtistCount(int count) {
    return '共通のアーティスト $count';
  }

  @override
  String get blendPlay => 'Blendを再生';

  @override
  String get blendSave => 'Blendを保存';

  @override
  String get blendNew => '新しいBlend';

  @override
  String blendTabShared(int count) {
    return '共通 ($count)';
  }

  @override
  String get blendModeSmart => 'スマートBlend';

  @override
  String get blendModeHarmony => '共通の好み';

  @override
  String get blendModeDiscovery => '発見';

  @override
  String get blendReshuffle => '曲順をシャッフルし直す';

  @override
  String blendPartnerPlaylist(String name, int count) {
    return '$nameのプレイリスト • $count曲';
  }

  @override
  String blendSavePartner(String name) {
    return '$nameのプレイリストを保存';
  }

  @override
  String get blendSharedArtists => '共通のアーティスト';

  @override
  String get blendSharedSongs => '共通の曲';

  @override
  String get blendNoSharedSongs => 'まだ完全に一致する曲はありませんが、ふたりの曲はすべてBlendタブにまとめてあります!';

  @override
  String get blendBoth => 'ふたりとも';

  @override
  String blendMutualArtist(String name) {
    return '共通のアーティスト • $name';
  }

  @override
  String get blendFriend => '友だち';

  @override
  String get blendYou => 'あなた';

  @override
  String get blendTasteSource => 'あなたの好み';

  @override
  String blendTasteSourceSubtitle(int count) {
    return '最近よく聴いた$count曲';
  }

  @override
  String get blendStory => 'ストーリー';

  @override
  String get blendStoryReady => 'Blendができあがりました';

  @override
  String get blendStoryMatch => 'ふたりの好みの一致度';

  @override
  String get blendStorySong => 'ふたりをつなぐ曲';

  @override
  String get blendStoryArtists => 'ふたりとも好きなアーティスト';

  @override
  String get blendStoryNoArtists => '共通のアーティストはまだいません。お互いの音楽に新しい発見がたくさんあります。';

  @override
  String get blendUpdate => 'Blendを更新';

  @override
  String get blendUpdated => 'Blendを更新しました';

  @override
  String get blendSavedToast => 'Blendをライブラリに保存しました';

  @override
  String blendDailyNote(String name) {
    return '毎日新しい曲に入れ替わります。同期すると$nameさんの最新の曲が入ります。';
  }

  @override
  String get blendSync => '同期';

  @override
  String get blendCopyToPlaylist => 'プレイリストにコピー';

  @override
  String get blendRemove => 'Blendを削除';

  @override
  String blendRemoveBody(String name) {
    return 'このBlendにある$nameさんの曲はこのデバイスにしか保存されていません。もう一度入れるには、コードを交換し直す必要があります。';
  }

  @override
  String get blendSavedSubtitle => 'Blend • 毎日新しい曲';

  @override
  String get copyInviteLink => '招待リンクをコピー';

  @override
  String get codeInviteCopied => '招待をコピーしました。友だちとのチャットに貼り付けてください。';

  @override
  String listenInviteMessage(String link) {
    return 'Riflayで一緒に聴こう：$link';
  }

  @override
  String get connectLinkCopied => 'リンクをコピーしました。リモコンにするスマートフォンやパソコンで開いてください。';

  @override
  String blendInviteMessage(String link) {
    return 'RiflayでふたりのBlendを作ろう：$link';
  }

  @override
  String blendAutoNote(String name) {
    return '毎日新しい曲に入れ替わります。ふたりがRiflayを開くたびに、$nameさんの最新の曲が自動で入ります。';
  }

  @override
  String blendGotLatest(String name) {
    return '$nameさんの最新の曲がBlendに入りました';
  }

  @override
  String get blendErrNoOnline => 'このプレイリストには共有できるオンライン(YouTube Music)の曲がまだありません。';

  @override
  String get blendErrDisconnected => '友だちを待っている間に接続が切れました。';

  @override
  String get blendErrInvalidCode => '無効なBlendコードです。10文字で入力してください(例: ABCDE-FGHJK)。';

  @override
  String get blendErrUnknownCode => 'Blendコードを認識できません。';

  @override
  String get blendErrPickedNoOnline => '選んだプレイリストにはブレンドできるオンライン(YouTube Music)の曲がまだありません。';

  @override
  String get blendErrNotFound => 'Blendコードが見つからないか、友だちがまだ待機画面を開いていません。';

  @override
  String get autoScale => 'ウィンドウに合わせて拡大';

  @override
  String get autoScaleSubtitle => '大きなウィンドウや全画面では表示全体が大きくなり、小さく見えません';

  @override
  String get kwAutoScale => 'ズーム, 拡大, 全画面, 大画面, サイズ';

  @override
  String get cachedMusic => 'キャッシュ済みの音楽';

  @override
  String get playOffline => 'オフラインで再生';

  @override
  String get onboardingReplayHint => '基本の見た目と長押し／スワイプ操作のチュートリアルをもう一度見る';

  @override
  String get abxRunAnother => 'もう一度テストする';

  @override
  String get grainTexture => 'グレインテクスチャ';

  @override
  String get coverGlassRails => 'カバーガラス（Railsモード）';

  @override
  String get decreaseFontSize => '文字を小さく';

  @override
  String get increaseFontSize => '文字を大きく';

  @override
  String get tapTempo => 'タップテンポ';

  @override
  String get audioOutput => 'オーディオ出力';

  @override
  String get connectPcAndThisDevice => 'PC＋このデバイス';

  @override
  String discoverySaveCount(int count) {
    return '$count曲を保存';
  }

  @override
  String discoverySaveAsPlaylist(int count) {
    return '$count曲をプレイリストとして保存';
  }

  @override
  String get discoveryNewDeck => '新しいデッキ';

  @override
  String get discoveryFamiliar => 'おなじみ';

  @override
  String get discoveryBalanced => 'バランス';

  @override
  String get discoveryExplore => '探索';

  @override
  String get discoverySkipHint => 'スキップ（左にスワイプ）';

  @override
  String get discoveryReplayChorus => 'サビのプレビューをもう一度';

  @override
  String get discoveryLikeHint => 'いいね（右にスワイプ）';

  @override
  String get autoScanChosenOnly => '選んだフォルダだけを自動スキャン';

  @override
  String get hideFolderRemove => 'フォルダを隠してライブラリから削除';

  @override
  String activeDaysCount(int count) {
    return 'アクティブな日 $count日';
  }

  @override
  String get heatmapLess => '少';

  @override
  String get heatmapMore => '多';

  @override
  String get gameEnd => '終了';

  @override
  String get listenTogetherEnded => 'Listen Together のセッションは終了しました。';

  @override
  String get gameGuessTimePerStage => 'ステージごとの回答時間';

  @override
  String get gameBackToRoom => 'ルームに戻る';

  @override
  String get gameGuessHint => '曲名かアーティスト名を入力（↑/↓で選択、Enter）…';

  @override
  String get autoScan => '自動スキャン';

  @override
  String get chordSheetMetronome => 'コード譜とメトロノーム';

  @override
  String get learnVocab => '単語を学ぶ（タップで翻訳）';

  @override
  String get vocabFlashcards => '単語フラッシュカード';

  @override
  String get guitar => 'ギター';

  @override
  String get piano => 'ピアノ';

  @override
  String get flashcards => 'フラッシュカード';

  @override
  String get saveToFlashcards => 'フラッシュカードに保存';

  @override
  String get jioSaavnHint => 'JioSaavn で検索・ストリーミング（最大 320 kbps AAC）';

  @override
  String get smartSortQueue => 'キューをスマートに並べ替え';

  @override
  String get sortEnergyUp => 'だんだん盛り上げる（Chill → Hype）';

  @override
  String get sortWindDown => 'だんだん落ち着く（Hype → Chill）';

  @override
  String get sortShortestFirst => '短い順';

  @override
  String get sortLongestFirst => '長い順';

  @override
  String queueSorted(String label) {
    return 'キューを並べ替えました：$label';
  }

  @override
  String get auddToken => 'api.audd.io トークン';

  @override
  String get wrapReadySubtitle => '1か月の音楽をストーリーで振り返ろう';

  @override
  String get suggestedSettings => 'おすすめの設定';

  @override
  String get peqSubtitle => '10バンドのパラメトリックEQとプリアンプ';

  @override
  String get experimental => '実験的';

  @override
  String get startup => 'スタートアップ';

  @override
  String get startOnStartup => 'パソコンの起動時に開始';

  @override
  String get addCustomTagHint => 'カスタムタグを追加（例：coding、雨）…';

  @override
  String get abxTitle => 'ブラインドABXテスト';

  @override
  String get abxSubtitle => 'ロスレスとロッシー（MP3/AAC/Opus）を p 値で比べる';

  @override
  String get playAgain => 'もう一度再生';

  @override
  String get wrapTopGenres => 'あなたのトップジャンル';

  @override
  String get wrapListeningAge => 'あなたのリスニング年齢';

  @override
  String get wrapAudioAura => 'あなたのオーディオオーラ';

  @override
  String get searchSongsOrArtists => '曲やアーティストを検索…';

  @override
  String get exclusive => '排他';

  @override
  String get aboutThisMusic => 'この音楽について';

  @override
  String get posterMp4Unsupported => 'このプラットフォームでは MP4 動画の書き出しに対応していません。';

  @override
  String posterMp4Failed(String error) {
    return 'MP4 動画を作成できませんでした：$error';
  }

  @override
  String get posterAdjust => '調整';

  @override
  String get posterLive => 'ライブ';

  @override
  String get export => '書き出し';

  @override
  String get zoomMode => 'ズームモード';

  @override
  String get posterRotateHint => '回転（ダブルタップでリセット）';

  @override
  String get posterTiltHint => '3D チルト（X/Y にドラッグ、ダブルタップでリセット）';

  @override
  String get posterRemoveBacksound => 'BGM を削除';

  @override
  String get posterAudioClip => 'オーディオクリップ';

  @override
  String posterClipSeconds(int n) {
    return '$n秒';
  }

  @override
  String get posterClipLength => 'クリップの長さ';

  @override
  String get posterClipDrag => '波形をドラッグしてクリップの開始位置を選択';

  @override
  String couldNotPostComment(String error) {
    return 'コメントを投稿できませんでした：$error';
  }

  @override
  String get dislike => 'よくないね';

  @override
  String get postComment => 'コメントを投稿';

  @override
  String get skip => 'スキップ';

  @override
  String get onboardingWelcomeTitle => 'Riflay へようこそ';

  @override
  String get onboardingWelcomeBody => 'Riflay を使うのは初めてですか？基本の見た目を整えて、大事なジェスチャーを手短に紹介します。';

  @override
  String get onboardingCustomizeTitle => '基本のカスタマイズ';

  @override
  String get onboardingCustomizeBody => '変更はすぐに反映されます。そのほかの設定はいつでも設定画面で変えられます。';

  @override
  String get onboardingThemeMode => '表示モード';

  @override
  String get onboardingCorners => 'カードとカバーの角';

  @override
  String get onboardingGlass => 'すりガラス効果';

  @override
  String get onboardingGlassHint => '曲のカバーの色に合わせた、やわらかな半透明パネル';

  @override
  String get onboardingGesturesTitle => 'ジェスチャーと小技';

  @override
  String get onboardingGesturesBody => 'Riflay は長押しやスワイプでたくさんの操作がすぐにできます。';

  @override
  String get onboardingHoldTry => 'ここを長押ししてみて';

  @override
  String get onboardingHoldDone => 'その調子！これが長押しです';

  @override
  String get onboardingHoldHint => '曲カード、プレイリスト、再生中画面を長押しすると、クイックメニューやプレーヤーのプリセット切り替えが開きます。';

  @override
  String get onboardingSwipeTitle => 'ミニプレーヤーと下部バーをスワイプ';

  @override
  String get onboardingDesktopTitle => 'クイック検索 (Ctrl + K) と右クリック';

  @override
  String get onboardingDesktopHint => 'Ctrl+K でいつでも曲をすばやく検索、曲を右クリックすればキューに追加やダウンロードができます。';

  @override
  String get onboardingMobileTitle => 'イヤホン操作とカーモード';

  @override
  String get onboardingMobileHint => 'イヤホンの再生/次へボタンがそのまま使えます。運転用に全画面のカーモードもあります。';

  @override
  String get onboardingStart => 'Riflay を使い始める';

  @override
  String get onboardingBackTitle => 'おかえりなさい！';

  @override
  String get onboardingBackBody => '以前の設定を復元しますか？それとも先にサインインしますか？';

  @override
  String get onboardingRestore => 'バックアップを復元';

  @override
  String get onboardingSignIn => 'YouTube Music にサインイン';

  @override
  String get onboardingSkip => 'このまま始める';

  @override
  String get onboardingFirstTime => 'はい、初めてです';

  @override
  String get onboardingFirstTimeHint => '基本のテーマを決めて、長押し／スワイプ操作を試す（約20秒）';

  @override
  String get onboardingReturning => '前に使ったことがある';

  @override
  String get onboardingReturningHint => 'バックアップを復元、YouTube Music にログイン、またはそのまま始める';

  @override
  String get onboardingToGestures => 'ジェスチャーへ進む';

  @override
  String get onboardingGestureHint => 'ミニプレーヤーを上にスワイプで全画面、下のバーをスワイプでタブをなめらかに切り替え。';

  @override
  String get onboardingRestoreHint => 'バックアップファイルからプレイリスト、履歴、すべての設定を復元';

  @override
  String get onboardingSyncHint => '高く評価した曲、プレイリスト、あなた向けのおすすめを同期';

  @override
  String get tags => 'タグ';

  @override
  String get mediaPlayerPresets => 'メディアプレーヤーのプリセット';

  @override
  String get estimateWordSync => '行同期の歌詞も単語ごとになめらかに';

  @override
  String get estimateWordSyncSubtitle => '行同期のLRCで単語のタイミングを推定し、次の行までなめらかに流します。';

  @override
  String get kineticLyrics => 'キネティックモーション';

  @override
  String get kineticLyricsSubtitle => '単語同期の歌詞は単語ごとに光り、行はぼやけて上へ消え、次の行がせり上がります。同期なしの歌詞はそのままです。';

  @override
  String get kineticLyricsNeedsTiming => '同期歌詞が必要です';

  @override
  String get onboardingGuide => 'ガイドと初期設定';

  @override
  String get continuePlaying => '再生を続ける';

  @override
  String get heatmapTapHint => '日付をタップすると再生した曲が見られます';

  @override
  String get presetsTabAppTheme => 'アプリとテーマ';

  @override
  String get mediaPlayer => 'メディアプレーヤー';

  @override
  String mediaPlayerPresetActive(String name) {
    return '使用中: $name（再生画面の見た目だけを変更）';
  }

  @override
  String get mediaPlayerPresetHint => 'ホームやタブバーを変えずに、メディアプレーヤー（再生画面）のスタイルを選びます';

  @override
  String stylesCount(int count) {
    return '$count種類のスタイル';
  }

  @override
  String get grainTextureSubtitle => '単色やグラデーションの背景に細かいフィルムグレインを重ねて、より生き生きと見せます';

  @override
  String get coverGlassRailsOn => 'オン（レールモード／カバー透過）。単色の背景にするにはオフにします';

  @override
  String get coverGlassRailsOff => 'パネルの背後にカバーを透かして表示';

  @override
  String get autoScanChosenOnlySubtitle => 'デバイス全体ではなく、下に並べたフォルダだけを自動スキャンします';

  @override
  String startOnStartupSubtitle(String appName) {
    return 'コンピューターにサインインしたときに$appNameを自動で起動します';
  }

  @override
  String get extensionsBadge => '拡張機能';

  @override
  String connectPlayingOnBoth(String host) {
    return '$hostとこのデバイスで同時に再生中です。';
  }

  @override
  String connectHostOnlyPlays(String host) {
    return '$hostだけが音を再生します（このデバイスは無音）。';
  }

  @override
  String connectHostOnly(String host) {
    return '$hostのみ';
  }

  @override
  String get sortArtistAZ => 'アーティスト名順';

  @override
  String get sortTitleAZ => '曲名順';

  @override
  String get folderUp => '上へ';

  @override
  String foldersCount(int count) {
    return '$count個のフォルダ';
  }

  @override
  String get dsIntegrated => '統合ラウドネス (EBU R128)';

  @override
  String get dsLoudnessRange => 'ラウドネスレンジ';

  @override
  String get dsMaxMomentary => '最大モーメンタリー';

  @override
  String get dsMaxShortTerm => '最大ショートターム';

  @override
  String get dsTruePeakLabel => 'トゥルーピーク';

  @override
  String get dsSamplePeak => 'サンプルピーク';

  @override
  String dsValueAt(String value, String time) {
    return '$value（$time）';
  }

  @override
  String get dsPeakToLoudness => 'ピーク対ラウドネス (PLR)';

  @override
  String get dsSuggestedGain => '推奨ゲイン';

  @override
  String dsSuggestedGainValue(String gain) {
    return '$gain dB で -18 LUFS';
  }

  @override
  String get dsHotMaster => '音圧の高いマスター: サンプル間のピークが 0 dBFS を超えるため、DAC や音量・エフェクトの後でクリップすることがあります。';

  @override
  String get dsDynamics => 'ダイナミクス';

  @override
  String get dsCrestFactor => 'クレストファクター';

  @override
  String get dsClipping => 'クリッピング';

  @override
  String dsClippedRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count 箇所のクリップ', zero: 'なし');
    return '$_temp0';
  }

  @override
  String get dsInterSampleOvers => 'インターサンプルオーバー';

  @override
  String dsInterSampleOversValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count 点', zero: 'なし');
    return '$_temp0';
  }

  @override
  String get dsDcOffset => 'DC オフセット';

  @override
  String get dsChannelLeft => '左チャンネル';

  @override
  String get dsChannelRight => '右チャンネル';

  @override
  String dsChannelN(int n) {
    return 'チャンネル $n';
  }

  @override
  String get dsStereoImage => 'ステレオイメージ';

  @override
  String get dsCorrelation => '位相相関';

  @override
  String get dsStereoNarrow => 'ほぼモノラル';

  @override
  String get dsStereoWide => '広く、スピーカー 1 台でも安全';

  @override
  String get dsStereoVeryWide => 'とても広く、スピーカー 1 台では薄くなる';

  @override
  String get dsStereoOutOfPhase => '逆相、スピーカー 1 台では打ち消し合う';

  @override
  String get dsBalance => 'バランス';

  @override
  String get dsBalanceCentered => '中央';

  @override
  String get dsSideVsMid => 'サイド対ミッド';

  @override
  String get dsOutOfPhase => '逆相';

  @override
  String get dsToneBalance => 'トーンバランス';

  @override
  String get dsBandSub => 'サブ (20–60 Hz)';

  @override
  String get dsBandBass => '低域 (60–250 Hz)';

  @override
  String get dsBandLowMids => '中低域 (250 Hz–2 kHz)';

  @override
  String get dsBandHighMids => '中高域 (2–6 kHz)';

  @override
  String get dsBandHighs => '高域 (6 kHz 以上)';

  @override
  String get dsPeakHold => 'ピークホールド';

  @override
  String get dsAverage => '平均';

  @override
  String get dsLoudnessOverTime => '曲全体のショートタームラウドネス';

  @override
  String get karaokeNeedsCache => 'カラオケには曲全体がこのデバイスに必要です。ダウンロードするか、完全にキャッシュされるまで再生してからカラオケをオンにしてください。';

  @override
  String get youtubeVideoMode => 'YouTube 動画モード';

  @override
  String get youtubeVideoModeSubtitle => 'ホームに音楽の代わりに YouTube の動画を表示し、歌詞ボタンで動画を開きます。';

  @override
  String get videoHomeEmpty => '動画を見たり検索したりすると、似た動画がここに表示されます。';

  @override
  String videoMoreLike(String title) {
    return '$title に似た動画';
  }

  @override
  String get aboutThisVideo => 'この動画について';

  @override
  String get subscribe => 'チャンネル登録';

  @override
  String get subscribed => '登録済み';

  @override
  String get membersOnly => 'メンバー限定';

  @override
  String videoViews(String count) {
    return '$count 回視聴';
  }

  @override
  String get videoCommentsTitle => 'コメント';

  @override
  String videoCommentsCount(int count) {
    return '$count 件のコメント';
  }

  @override
  String get like => '高評価';

  @override
  String get videoNoComments => 'コメントはまだありません。';

  @override
  String get videoAddComment => 'コメントを追加…';

  @override
  String get videoChannelEmpty => 'このチャンネルには動画がありません';

  @override
  String get liveNow => 'ライブ';

  @override
  String get liveChat => 'ライブチャット';

  @override
  String get liveChatEmpty => 'メッセージはここに表示されます。';

  @override
  String get liveChatSend => '送信';

  @override
  String get liveChatHint => 'チャット…';

  @override
  String get liveChatSignIn => 'チャットするには YouTube にログインしてください。';

  @override
  String get liveChatClosed => 'このチャットには書き込めません。';

  @override
  String get liveChatSendFailed => 'メッセージを送信できませんでした。もう一度お試しください。';

  @override
  String get videoRecommended => 'おすすめ';

  @override
  String get video => '動画';

  @override
  String get hideVideo => '動画を閉じる';

  @override
  String get notificationsOff => '通知がオフのため、アラームの停止・スヌーズやダウンロードの進行状況を表示できません。';

  @override
  String get notificationsTurnOn => 'オンにする';

  @override
  String get lyricsFromAnotherSong => '別の曲の歌詞';

  @override
  String get lyricsFromAnotherSongHint => 'この曲の歌詞が違う・ないとき（カバーなど）、元の曲の歌詞を使えるよ。この曲にずっと残るよ。';

  @override
  String get searchTitleOrArtist => '曲名かアーティストで検索';

  @override
  String get suggestedForThisSong => 'この曲へのおすすめ';

  @override
  String get noSongsFound => '曲が見つからない。別の言葉で試してね。';

  @override
  String get useTheseLyrics => 'この歌詞を使う';

  @override
  String get lyricsFromAnotherSongInUse => 'この歌詞をこの曲で使うよ';

  @override
  String get backToAutoLyrics => '自動の歌詞に戻す';

  @override
  String get offlinePrep => 'Wi-Fi でオフライン用に準備';

  @override
  String get offlinePrepHint => '次のアラームの曲とよく聴く曲を丸ごと保存し、インターネットなしでも再生できるようにします。';

  @override
  String get dataUsageThisMonth => '今月のデータ使用量';

  @override
  String dataUsageLine(String cellular, String wifi, String saved) {
    return 'モバイルデータ $cellular · Wi-Fi $wifi · 端末内の曲で $saved 節約';
  }

  @override
  String get musicAlarmChallenge => '計算を解いて止める';

  @override
  String get musicAlarmChallengeHint => '停止には足し算を2問解く必要があり、通知に停止ボタンは出ません。スヌーズはワンタップのままです。';

  @override
  String musicAlarmSolve(int n) {
    return '2問中 $n 問目';
  }

  @override
  String get musicAlarmWrong => '違います。別の問題をどうぞ。';

  @override
  String get shareQueue => 'キューを共有';

  @override
  String shareQueueCopied(int count) {
    return '$count 曲のリンクをコピーしました';
  }

  @override
  String get playbackProblems => '再生の問題';

  @override
  String playbackProblemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'このセッションで $count 件', zero: 'このセッションではなし');
    return '$_temp0';
  }

  @override
  String get playbackProblemsNone => 'アプリを開いてから止まった曲はありません。';

  @override
  String get problemLinkRefused => 'YouTube がリンクを拒否したため、新しいリンクを使用';

  @override
  String get problemServerBusy => 'YouTube のサーバーが混雑';

  @override
  String get problemNoData => '接続がしばらくデータを送らなかった';

  @override
  String get problemRetried => '曲が失敗したため再試行';

  @override
  String get problemReopened => '読み込みで停止。再生で開き直し';

  @override
  String get problemGaveUp => 'すべての試行が失敗し、曲をスキップ';

  @override
  String get onThisDay => '去年の今日';

  @override
  String get voiceSearchSay => '話す';

  @override
  String get voiceSearchListening => '曲名かアーティスト名を話してください…';

  @override
  String get voiceSearchNotHeard => '聞き取れませんでした。もう一度どうぞ。';

  @override
  String get privateSession => 'プライベートセッション';

  @override
  String get privateSessionHint => 'Riflay を閉じるまで、再生した曲を履歴に残さず、Last.fm・ListenBrainz・YouTube Music・Spotify にも送りません。';

  @override
  String get songNotes => 'メモ';

  @override
  String get songNotesEmpty => 'この曲の好きな瞬間にメモを残せます。タップするとそこへ移動します。';

  @override
  String get songNoteHint => 'メモ';

  @override
  String songNoteAddAt(String time) {
    return '$time に追加';
  }

  @override
  String get hearingDose => '聴覚の安全';

  @override
  String hearingDoseLine(int percent) {
    return 'ヘッドホンでの安全な1週間の $percent%（音量からの推定）';
  }

  @override
  String get hearingDoseWarning => '今週のヘッドホンの安全な音量の上限に達しました。音量を下げると耳にやさしいです。';

  @override
  String get syncLyricsTitle => 'タップで歌詞を同期';

  @override
  String get syncLyricsHint => '曲を再生し、ハイライトされた行が始まる瞬間にタップしてください。元に戻すで1行戻ります。';

  @override
  String get syncLyricsTap => 'タップ：この行が始まる';

  @override
  String get syncLyricsDone => 'すべての行に時間が付きました';

  @override
  String get cacheCellularSongs => 'モバイルデータ使用時';

  @override
  String get cacheCellularSongsHint => 'モバイルデータで先読みする曲数。再生後は保存せず、それ以外は Wi-Fi のときだけです。';

  @override
  String get cacheThisSongOnly => 'この曲だけ';

  @override
  String get cacheThisAndNext => 'この曲と次の曲';

  @override
  String get cacheMinFree => '端末の空き容量を確保';

  @override
  String get cacheMinFreeHint => 'これを下回ると曲の保存を止め、古い保存曲から削除します。';

  @override
  String cacheFreeNow(String size) {
    return '現在の空き：$size';
  }

  @override
  String get musicCacheWifiOnly => '曲を丸ごと保存するのは Wi-Fi のときだけです。';

  @override
  String get whatsNewLyricCode => '歌詞コード：曲の歌詞をコードの行として表示します。歌詞ページのメニューから。';

  @override
  String get whatsNewWheel => 'パソコンでは、すべてのリストとダイアログがマウスホイールでなめらかに動きます。';

  @override
  String get whatsNewLinux => 'Linux：再生中と終了時のクラッシュを修正し、Hyprland ではスプラッシュが枠なしで表示されます。';

  @override
  String get whatsNewWeakSignal => '電波が弱いモバイル回線でも曲が早く始まります。';

  @override
  String get cacheExpiry => '再生されていない曲を削除';

  @override
  String get cacheExpiryHint => '最後に再生した時から数えるので、よく聴く曲は残ります。';

  @override
  String get cacheNoLimit => '無期限';

  @override
  String cacheDays(int count) {
    return '$count日';
  }

  @override
  String get keptSongs => '保存済みの曲';

  @override
  String keptSongsLine(int count, String size) {
    return '$count曲 · $size';
  }

  @override
  String get keptSongsEmpty => '保存済みの曲はまだありません。';

  @override
  String keptExpiresIn(String time) {
    return 'あと$timeで削除';
  }

  @override
  String get keptNoExpiry => '削除されません';

  @override
  String get keptDeleteAll => 'すべて削除';
}
