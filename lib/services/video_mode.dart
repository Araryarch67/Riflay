import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart' hide NativePlayer, Track;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import '../platform/mpv.dart';
import '../platform/native_video.dart';
import '../ui/widgets/native_video_surface.dart';
import '../ui/debug_switches.dart';
import '../models/track.dart';
import 'beta_features.dart';
import 'desktop_visibility.dart';
import 'layout_prefs.dart';
import 'lyrics.dart';
import 'lyrics_video_alignment.dart';
import 'player_controller.dart';
import 'video_alignment.dart';
import 'video_timing.dart';
import 'video_stream_cache.dart';
import 'mv_sidecar.dart';
import 'video_download.dart';
import 'video_engine.dart';
import 'youtube_stream.dart';
import 'spotify_canvas.dart';
import 'ytmusic_web.dart';
import 'language.dart';

/// Video mode: a YouTube song's music video on the Now Playing views,
/// YouTube Music's Song / Video switch.
///
/// The song keeps playing through the app's own player (equalizer, leveling,
/// gapless and the rest stay as they are). The video is a second mpv with no
/// sound that follows it: it starts where the song is, pauses and seeks with
/// it, and catches up when it drifts.
///
/// To spare data and battery, nothing about the video is fetched until
/// Video is picked, it is only decoded while a Now Playing view shows it, and
/// it turns back into Song when the app goes to the background (the screen
/// turns off, another app comes in front).
///
/// The same player also serves the Music video Now Playing background, at a
/// small size and without being asked for by the Song / Video switch.
class VideoMode extends ChangeNotifier with WidgetsBindingObserver {
  VideoMode._() {
    DesktopVisibility.instance.addListener(_windowVisibilityChanged);
  }

  static final instance = VideoMode._();

  /// The tallest the video comes in: on phones 1440p in Heavy, 1080p in Balanced and 720p in Lightweight (see
  /// `DeviceSetup.fitPhone`); on computers 1080p, 720p and 480p. Phones crop to cover their tall screen (a middle strip
  /// stretched ~2.5x), hence a step more. 1440p (3.7 MP a frame, in decoder surfaces, `mediacodec-copy` copies, the
  /// texture and read-ahead) dominated a phone's memory, so it is Heavy only; 4K buffered on ordinary connections.
  /// On a computer every frame redraws the window, and a cover-sized or blurred-background video looks the same at 720p.
  static int get maxHeight => Host.isAndroid || Host.isIOS
      ? switch (LayoutPrefs.instance.performance) {
          PerformanceMode.heavy => 1440,
          PerformanceMode.balanced => 1080,
          PerformanceMode.lightweight => 720,
        }
      : switch (LayoutPrefs.instance.performance) {
          PerformanceMode.heavy => 1080,
          PerformanceMode.balanced => 720,
          PerformanceMode.lightweight => 480,
        };

  /// Behind the page: the same size (a background is fetched only on Wi-Fi, see `prefetchAllowed`).
  static int get backgroundHeight => maxHeight;

  /// The most video frames a second on a computer below Heavy, as mpv's fps filter takes it, null for the video's
  /// own rate (Heavy, phones). Film's 23.976 (24000/1001): fewer could not be watched (15 and 10 were), and a film or
  /// most music videos are that already, so nothing of them is dropped; a 30 or 60 fps video comes down to it. Every
  /// frame is a full redraw of the window on Linux. The filter only passes or drops the decoded GPU frames, so
  /// hardware decoding stays. `RIFLAY_VIDEO_FPS` for another (`30`, `30000/1001`).
  static String? get maxFps => Host.isAndroid || Host.isIOS || LayoutPrefs.instance.performance == PerformanceMode.heavy
      ? null
      : Host.environment['RIFLAY_VIDEO_FPS'] ?? '24000/1001';

  /// Off with `RIFLAY_NO_ADAPTIVE_VIDEO`: the video always comes at [maxHeight], however often it stalls.
  static const adaptive = !bool.fromEnvironment('RIFLAY_NO_ADAPTIVE_VIDEO');

  /// What the quality menu offers when the lister didn't say which heights a video has (yt-dlp).
  static const fallbackQualities = [1080, 720, 480, 360, 240, 144];

  /// The steps the video comes down (and back up) through.
  static const ladder = [2160, 1440, 1080, 720, 480, 360];

  /// The tallest the connection has kept up with: a video that stalls comes down a step, and goes back up a step
  /// at the next song after a minute and a half without stalling. Null: [maxHeight].
  int? _cap;
  int _streamHeight = 0;
  bool _streamed = false;
  DateTime? _stallSince;

  /// Since when the picture has waited for bytes while the song plays on, and how often this video was reloaded for it.
  DateTime? _stuckSince;
  String? _reloadedId;
  int _reloads = 0;
  DateTime _reloadedAt = DateTime(0);

  /// How long the picture may wait for bytes, with the song playing, before it is opened again from a new lookup
  /// (its link may have expired, or the connection under it died): longer each time, and null once [reloads] is
  /// used up, when the cover shows instead of a frozen frame being tried forever.
  @visibleForTesting
  static Duration? reloadAfter(int reloads) => reloads >= 3 ? null : const Duration(seconds: 8) * (reloads + 1);

  /// True when the video was let go to be opened again.
  bool _reloadIfStuck(VideoEngine player, bool play, DateTime now, String videoId) {
    // Another video, or a minute of this one playing since the last reload: the tries start over.
    if (_reloadedId != videoId || now.difference(_reloadedAt) > const Duration(minutes: 1) && !player.buffering) {
      _reloads = 0;
    }
    if (!play || !player.buffering || now.difference(_lastSeek) < const Duration(seconds: 3)) {
      _stuckSince = null;
      return false;
    }
    final since = _stuckSince ??= now;
    final after = reloadAfter(_reloads);
    if (after == null || now.difference(since) < after) return false;
    _reloadedId = videoId;
    _reloadedAt = now;
    _reloads++;
    _stuckSince = null;
    debugPrint('Video mode: stuck for ${after.inSeconds} s, opening it again ($_reloads)');
    _stop().then((_) => _sync());
    return true;
  }

  final _stalls = <DateTime>[];
  DateTime _smoothSince = DateTime.now();

  /// The height the video was just moved to, to tell the person (a snackbar), with a count so the same height
  /// twice still tells.
  final qualityChanged = ValueNotifier<({int height, bool lower, int serial})?>(null);

  int _height(bool foreground) {
    if (fixedQuality case final q?) return q;
    final most = foreground ? maxHeight : backgroundHeight;
    return _cap == null ? most : _cap!.clamp(ladder.last, most);
  }

  /// The height picked in the quality menu (Settings › Now Playing › Video quality), null for Auto: then
  /// [maxHeight] and the connection decide. A picked height is kept to, stalls or not, as YouTube does.
  static int? get fixedQuality => LayoutPrefs.instance.videoQuality > 0 ? LayoutPrefs.instance.videoQuality : null;

  /// The heights the streamed video offers, tallest first: what the quality menu lists besides Auto. Empty for a
  /// Canvas, a downloaded video or before the video shows.
  List<int> get qualities => _ready && _streamed ? _heights : const [];
  List<int> _heights = const [];

  /// For tests: a streamed video at [height] that offers [heights] shows (none with an empty list).
  @visibleForTesting
  void debugSetStream(List<int> heights, int height) {
    _streamed = heights.isNotEmpty;
    _streamHeight = height;
    _heights = heights;
    _ready = heights.isNotEmpty;
    notifyListeners();
  }

  /// The height of the stream playing now, 0 when none is streamed.
  int get streamHeight => _streamed ? _streamHeight : 0;

  /// The stream [want] (0: Auto) gives among [heights]: the tallest no taller than it, or the shortest when all
  /// are taller. Null when nothing is known about the heights.
  @visibleForTesting
  static int? heightFor(int want, List<int> heights) {
    if (heights.isEmpty) return null;
    final fit = heights.where((h) => h <= want);
    return fit.isEmpty ? heights.reduce((a, b) => a < b ? a : b) : fit.reduce((a, b) => a > b ? a : b);
  }

  /// Picks the video's height (0: Auto) and keeps it as the default. The video switches in place: the song plays
  /// on, and the new stream starts where the song is.
  Future<void> setQuality(int height) => LayoutPrefs.instance.setVideoQuality(height);

  int? _quality;
  PerformanceMode? _mode;

  /// The video's read-ahead and seek-back (MB) in the performance mode now.
  static (int, int) _readAheadMb(bool foreground) => switch ((LayoutPrefs.instance.performance, foreground)) {
    (PerformanceMode.heavy, true) => (32, 4),
    (PerformanceMode.balanced, true) => (16, 2),
    (PerformanceMode.lightweight, true) => (8, 1),
    (PerformanceMode.lightweight, false) => (4, 1),
    _ => (8, 2),
  };

  static Future<void> _setReadAhead(VideoEngine player, bool foreground) async {
    final (ahead, back) = _readAheadMb(foreground);
    await player.setProperty('demuxer-max-bytes', '${ahead << 20}');
    await player.setProperty('demuxer-max-back-bytes', '${back << 20}');
  }

  /// A new quality applies to the video that is playing, unless it would come at the height it has already.
  void _qualityChanged() {
    final want = LayoutPrefs.instance.videoQuality;
    final mode = LayoutPrefs.instance.performance;
    if (want == _quality && mode == _mode) return;
    final qualityChanged = want != _quality;
    _quality = want;
    // Another performance mode applies to the video playing now, not from the next one: its read-ahead at once, and
    // on Auto the mode's height (switched in place, as a quality picked in the menu is).
    if (mode != _mode) {
      _mode = mode;
      if (_player case final player? when _ready) _setReadAhead(player, _loadedForeground).ignore();
    }
    final video = _wanted;
    if (video == null || !_streamed || (_player == null && _opening == null)) return;
    if (qualityChanged && want == 0) _cap = null;
    if (heightFor(_height(_foreground), _heights) == _streamHeight && _ready) return;
    debugPrint('Video mode: quality ${want == 0 ? 'auto' : '${want}p'}');
    _start(video, foreground: _foreground);
  }

  /// The step under [height], or null at the bottom.
  @visibleForTesting
  static int? stepDown(int height) => ladder.where((h) => h < height).firstOrNull;

  /// The step over [height] up to [most], or null when already there.
  @visibleForTesting
  static int? stepUp(int height, int most) => ladder.reversed.where((h) => h > height && h <= most).firstOrNull;

  void _announce(int height, {required bool lower}) =>
      qualityChanged.value = (height: height, lower: lower, serial: (qualityChanged.value?.serial ?? 0) + 1);

  /// Watches the streamed video for stalls while the song plays: one of 2.5 s, or three in 40 s, bring it down a
  /// step. A seek's own wait doesn't count. True when the video was let go to come back smaller.
  bool _watchStalls(VideoEngine player, bool play, DateTime now) {
    if (!adaptive ||
        fixedQuality != null ||
        !_streamed ||
        !play ||
        _seekedTo != null ||
        now.difference(_lastSeek) < const Duration(seconds: 3)) {
      _stallSince = null;
      return false;
    }
    if (player.buffering) {
      _stallSince ??= now;
      return now.difference(_stallSince!) > const Duration(milliseconds: 2500) && _lower();
    }
    if (_stallSince case final since?) {
      _stallSince = null;
      if (now.difference(since) > const Duration(milliseconds: 400)) {
        _stalls
          ..add(now)
          ..removeWhere((t) => now.difference(t) > const Duration(seconds: 40));
        _smoothSince = now;
        if (_stalls.length >= 3) return _lower();
      }
    }
    return false;
  }

  bool _lower() {
    final next = stepDown(_streamHeight > 0 ? _streamHeight : _height(_loadedForeground));
    _stalls.clear();
    _stallSince = null;
    _smoothSince = DateTime.now();
    if (next == null) return false;
    _cap = next;
    _announce(next, lower: true);
    debugPrint('Video mode: stalling, down to ${next}p');
    // Again from where the song is, smaller; the cover shows meanwhile.
    _stop().then((_) => _sync());
    return true;
  }

  PlayerController? _c;
  StreamSubscription<void>? _audioPositionChanges;

  /// Starts following [c]'s current song. Called by the views; once is enough.
  void follow(PlayerController c) {
    SpotifyCanvas.instance
      ..load().ignore()
      ..removeListener(_changed)
      ..addListener(_changed);
    if (identical(_c, c)) return;
    _c?.removeListener(_changed);
    _audioPositionChanges?.cancel().ignore();
    if (_c == null) WidgetsBinding.instance.addObserver(this);
    _c = c;
    _lyricsFor = null;
    _lyricsOffset = Duration.zero;
    _lyricsRequest++;
    c.addListener(_changed);
    _audioPositionChanges = c.player.positionDiscontinuityStream.listen((_) {
      if (!identical(_c, c) || c.casting) return;
      _timingChanged();
    });
    _loadOn();
    _quality = LayoutPrefs.instance.videoQuality;
    _mode = LayoutPrefs.instance.performance;
    LayoutPrefs.instance
      ..removeListener(_decoderChanged)
      ..addListener(_decoderChanged)
      ..removeListener(_qualityChanged)
      ..addListener(_qualityChanged);
    _probe();
  }

  /// Whether this device's mpv can decode video at all. Riflay's Android and
  /// Apple builds carry h264 and vp9 (tool/build_libmpv_android.sh and
  /// tool/build_libmpv_apple.sh); a build of sound only, or an older one,
  /// keeps the switch hidden.
  bool _canDecode = false;
  bool _probed = false;

  Future<void> _probe() async {
    if (_probed) return;
    _probed = true;
    if (Host.isLinux || Host.isWindows) {
      _canDecode = true;
      // follow() is called from the views' build: tell them after it, not during it.
      scheduleMicrotask(notifyListeners);
      return;
    }
    Player? p;
    try {
      MediaKit.ensureInitialized();
      p = Player(configuration: const PlayerConfiguration(muted: true, title: 'Riflay video check'));
      final list = await (p.platform as NativePlayer).getProperty('decoder-list');
      _canDecode = decodesVideo(list);
    } catch (e) {
      debugPrint('Video mode: no decoder list: $e');
    } finally {
      await p?.dispose();
    }
    notifyListeners();
  }

  /// Whether mpv's `decoder-list` has a decoder for YouTube's video streams.
  /// h264 is what media_kit_video itself looks for before it makes a video
  /// output (and what YouTube serves at every size); without it the output
  /// can't be made, whatever else is there.
  @visibleForTesting
  static bool decodesVideo(String decoderList) => decoderList.contains('h264');

  /// Looked-up songs: the video, or null for none. Missing while not asked yet.
  final _found = <String, MusicVideo?>{};
  final _asking = <String>{};

  /// The downloaded music video of [track], if it has one: the file it plays from when that is a video (itself, or
  /// the downloaded copy of a streamed song), so the picture is the very recording the sound comes from; or the
  /// video "Download with MV" saved beside the song's file ([MvSidecar]).
  File? localVideoOf(Track? track) {
    final c = _c;
    if (track == null || c == null) return null;
    final path = track.isRemote ? c.downloadedCopy(track)?.path : track.path;
    if (path == null) return null;
    if (isVideoFile(path)) return File(path);
    return MvSidecar.of(path)?.file;
  }

  /// The music video "Download with MV" saved beside [track]'s file, with where the song's parts are in it.
  MusicVideo? _savedVideoOf(Track track) {
    final path = track.isRemote ? _c?.downloadedCopy(track)?.path : track.path;
    return path == null || isVideoFile(path) ? null : MvSidecar.of(path)?.video;
  }

  /// The music video of [track], when it has one and this device can show it. A downloaded one is there
  /// without asking YouTube Music, so it also works offline.
  MusicVideo? videoOf(Track? track) {
    if (!_canDecode || !BetaFeatures.instance.isOn(BetaFeature.videoMode)) return null;
    if (localVideoOf(track) != null) {
      // Beside the song: another recording than the sound, on the timeline saved with it.
      final saved = track == null ? null : _savedVideoOf(track);
      if (saved != null) return saved;
      return MusicVideo(videoId: track?.videoId ?? youtubeVideoIdOf(track?.sourceUrl) ?? track!.id);
    }
    // A video watched from the Video tab is its own picture, on the song's timeline.
    if (track?.videoId case final id? when id == _watching) {
      // A live stream has no place to keep in step with: its picture plays on its own, as a Canvas does.
      if (YoutubeStream.liveOf(id) case final live?) {
        final height = heightFor(_height(_foreground), live.videos.keys.toList()..sort((a, b) => b.compareTo(a)));
        return MusicVideo(videoId: id, url: live.videos[height]);
      }
      return MusicVideo(videoId: id);
    }
    // Spotify's Canvas, when turned on and the song has one: in place of the music video.
    if (SpotifyCanvas.instance.of(track) case final canvas?) {
      return MusicVideo(videoId: 'canvas:${track!.id}', url: canvas);
    }
    return _found[track?.videoId];
  }

  /// Asks YouTube Music once whether [track] has a video (one small request,
  /// made when a Now Playing view shows the song; no video data).
  void lookUp(Track? track) {
    if (_canDecode && BetaFeatures.instance.isOn(BetaFeature.videoMode)) {
      SpotifyCanvas.instance.lookUp(
        track,
        done: () {
          if (_disposed) return;
          _sync();
          notifyListeners();
        },
      );
    }
    final id = track?.videoId;
    final c = _c;
    if (id == null ||
        c == null ||
        !_canDecode ||
        !BetaFeatures.instance.isOn(BetaFeature.videoMode) ||
        _found.containsKey(id) ||
        localVideoOf(track) != null ||
        !_asking.add(id)) {
      return;
    }
    (debugLookUp ?? c.ytMusic.musicVideo)(id)
        .then(
          (v) {
            _found[id] = v;
            if (v != null) _align(id, v);
          },
          onError: (Object e) {
            debugPrint('Video mode: looking up $id: $e');
            _found[id] = null;
          },
        )
        .whenComplete(() {
          _asking.remove(id);
          while (_found.length > 64) {
            _found.remove(_found.keys.first);
          }
          _sync();
          notifyListeners();
        });
  }

  /// A video without YouTube Music's map of the parts plays on the song's timeline until its own is measured
  /// ([VideoAlignment]); then it moves there, with one seek.
  void _align(String songId, MusicVideo v) {
    if (!VideoAlignment.enabled || v.segments.isNotEmpty || v.videoId == songId || debugLookUp != null) return;
    VideoAlignment.of(songId, v.videoId).then((a) {
      if (a == null || a.none || !identical(_found[songId], v)) return;
      final shifted = _found[songId] = v.shifted(a.offset, a.rate);
      if (identical(_playing, v)) {
        _playing = shifted;
        _timingChanged();
      }
    }).ignore();
  }

  /// Stands in for YouTube Music's answer in [lookUp] (tests).
  @visibleForTesting
  static Future<MusicVideo?> Function(String videoId)? debugLookUp;

  (String, String, Uri)? _lyricsFor;
  Duration _lyricsOffset = Duration.zero;
  int _lyricsRequest = 0;
  VideoTiming? _manualTiming;

  /// Manual picture timing for this song's current audio and video pair.
  VideoTiming? timingOf(Track? track) {
    final video = videoOf(track);
    if (track == null || video == null || video.loops) return null;
    final audio = _c?.currentTrack?.id == track.id ? _c?.currentAudioTrack ?? track : track;
    return VideoTiming.of(track, audio, video.videoId);
  }

  void _timingChanged() {
    _lastSeek = DateTime(0);
    _seekedTo = null;
    _follow(seekNow: true);
  }

  /// Match the actual local recording to the catalogue song, then retain the
  /// existing catalogue-to-video map. Never infer local timing from lyrics
  /// fetched by title: those can belong to the very recording we're correcting.
  void _alignLyrics() {
    final c = _c;
    final song = c?.currentTrack;
    final audio = c?.currentAudioTrack;
    final id = song?.videoId;
    // A file supplying both the picture and sound is already on one timeline.
    final ownPicture = audio?.path != null && localVideoOf(song)?.path == audio?.path;
    final key = id != null && audio?.path != null && !audio!.isCueTrack && !ownPicture
        ? (id, audio.id, audio.uri)
        : null;
    if (key == _lyricsFor) return;
    _lyricsFor = key;
    _lyricsOffset = Duration.zero;
    final request = ++_lyricsRequest;
    if (key == null || c == null || audio == null || debugLookUp != null || !VideoAlignment.enabled) return;
    () async {
      final local = await LyricsService.localForTrack(audio);
      if (_disposed || request != _lyricsRequest) return;
      if (local == null || !local.synced) return;
      final web = YtMusicWeb.anonymous();
      WebLyrics? remote;
      try {
        remote = await web.lyrics(key.$1).timeout(const Duration(seconds: 15));
      } finally {
        web.close();
      }
      if (_disposed || request != _lyricsRequest || remote == null) return;
      final offset = LyricsVideoAlignment.offset(
        local,
        Lyrics(source: 'YouTube Music', lines: [for (final line in remote.lines) LyricLine(line.time, line.text)]),
      );
      if (offset == null) return;
      _lyricsOffset = offset;
      _timingChanged();
    }().catchError((Object e) {
      // Retry when this recording is entered again; never interrupt playback.
      debugPrint('Video lyric alignment: $e');
    });
  }

  @visibleForTesting
  void debugSetFound(String videoId, MusicVideo? video) {
    _canDecode = _probed = true;
    _found[videoId] = video;
    notifyListeners();
  }

  bool _on = true;
  static const _onKey = 'videoMode.on';

  /// Video (true) or Song: what the user picked, kept between launches. Song shows no video anywhere, only the
  /// cover; Video shows the music video wherever the layout has room for it: in the cover's place, behind the page
  /// (Cover: Background) or behind the side panel. Video by default.
  bool get on => _on || watchingNow;

  String? _watching;

  /// The video being watched from the Video tab ([watch]): its picture shows whatever the Song / Video switch says,
  /// at the video's own frame rate.
  bool get watchingNow => _watching != null && _watching == _c?.currentTrack?.videoId;

  /// Watches [videoId] (a plain YouTube video played as a song): its picture is the video itself, not a music video
  /// looked up for it. Picking Song lets it go.
  void watch(String videoId) {
    if (_watching == videoId) return;
    _watching = videoId;
    _notice = null;
    _sync();
    notifyListeners();
  }

  /// YouTube video mode (Settings › Now Playing): Home becomes YouTube videos to watch, and the player bar's Lyrics
  /// button opens the playing video instead. Its own notifier, so Home doesn't rebuild with every video change.
  static final youtube = ValueNotifier(false);
  static const _youtubeKey = 'videoMode.youtube';

  static Future<void> setYoutube(bool on) async {
    youtube.value = on;
    await (await SharedPreferences.getInstance()).setBool(_youtubeKey, on);
  }

  Future<void> _loadOn() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      youtube.value = prefs.getBool(_youtubeKey) ?? false;
      final saved = prefs.getBool(_onKey);
      if (saved != null && saved != _on) {
        _on = saved;
        _sync();
        notifyListeners();
      }
    } catch (_) {}
  }

  /// A calm line under the switch when the video couldn't be shown.
  String? get notice => _notice;
  String? _notice;

  void setOn(bool on) {
    if (!on && _watching != null) {
      _watching = null;
      _sync();
      notifyListeners();
    }
    if (on == _on) return;
    _on = on;
    _notice = null;
    _sync();
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setBool(_onKey, on)).ignore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Phones: the screen went off or another app is in front. The song plays on alone.
    _lifecycleAway = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    _windowVisibilityChanged();
    // The video stops with it and restarts where the song is when the app is back. Phones pass through `inactive`
    // for a pulled-down shade: they keep playing. On computers it plays on behind other windows, as a browser's
    // does (held still it read as frozen, and coming back it sought and re-fetched for seconds); minimized or hidden
    // it stops ([_away]). `RIFLAY_VIDEO_HOLDS_BEHIND` holds it while unfocused (playing video costs ~1.7% of a
    // 24-thread CPU in Balanced) and releases it after [unfocusedRelease] (about 100 MB).
    final unfocused =
        DebugSwitches.videoHoldsBehind &&
        _computer &&
        (Host.isLinux || _native == null) &&
        state == AppLifecycleState.inactive;
    if (unfocused != _unfocused) {
      _unfocused = unfocused;
      _unfocusedRelease?.cancel();
      if (unfocused) {
        _follow();
        _unfocusedRelease = Timer(unfocusedRelease, () {
          _released = true;
          _sync();
        });
      } else if (_released) {
        _released = false;
        _sync();
      } else {
        _follow(seekNow: true);
      }
    }
  }

  bool _away = false;
  bool _lifecycleAway = false;

  void _windowVisibilityChanged() {
    final away = _lifecycleAway || !DesktopVisibility.instance.value;
    if (away == _away) return;
    _away = away;
    _sync();
    notifyListeners();
  }

  static bool get _computer => Host.isLinux || Host.isWindows || Host.isMacOS;

  /// How long another window may have the focus before the video's player is let go.
  static const unfocusedRelease = Duration(seconds: 20);
  bool _unfocused = false;
  bool _released = false;
  Timer? _unfocusedRelease;

  int _views = 0;
  Timer? _release;

  /// How long the player is kept with no view on screen. A page changing, a dialog (Signal path) or the cover moving
  /// between layouts briefly has none: drawn in the page, the video goes after 2 s; in Windows' own window, where
  /// keeping it costs little, after a minute (fetching it again shows the cover for a few seconds).
  static Duration get _holdWithoutView =>
      Host.isWindows && instance._native != null ? const Duration(minutes: 1) : const Duration(seconds: 2);

  /// Full-screen views ([VideoPicture] in the landscape player): they show whatever is playing, a background
  /// video too, without asking for it again at the cover's size (a reload would show the cover for seconds).
  int _fullViews = 0;

  @visibleForTesting
  ({int covers, int full, int backgrounds}) get debugVisibleViews =>
      (covers: _views, full: _fullViews, backgrounds: _backgrounds);

  /// A view that shows the video came on screen (or went away). The video is
  /// only fetched and decoded while one is. [full]: the full-screen player.
  void addView({bool full = false}) {
    full ? _fullViews++ : _views++;
    _viewsChanged();
    _release?.cancel();
    // Views come on screen while the tree builds: start the video right after.
    scheduleMicrotask(_sync);
  }

  void removeView({bool full = false}) {
    full ? _fullViews-- : _views--;
    _viewsChanged();
    // A page changing, or the cover moving between layouts, briefly has no view: keep the video through that.
    _release?.cancel();
    _release = Timer(_holdWithoutView, _sync);
  }

  int _backgrounds = 0;
  int _pageBackgrounds = 0;
  final _backgroundFailed = <String>{};

  /// Whether a full-page music video background is actively rendered on screen.
  bool get showingPageBackground => _pageBackgrounds > 0 && showing;

  /// A Now Playing background that wants the video came on screen (or went away). Like [addView], the video is
  /// only fetched and decoded while one is.
  void addBackground({bool fullPage = true}) {
    _backgrounds++;
    if (fullPage) _pageBackgrounds++;
    _viewsChanged();
    _release?.cancel();
    scheduleMicrotask(_sync);
  }

  void removeBackground({bool fullPage = true}) {
    _backgrounds--;
    if (fullPage) _pageBackgrounds--;
    _viewsChanged();
    _release?.cancel();
    _release = Timer(_holdWithoutView, _sync);
  }

  /// Whether the video of [track] may play behind the page: Video is picked, the song has one, not in Lightweight,
  /// and it hasn't failed to load. Song picked: no video anywhere. (Where the cover area shows the video itself, the
  /// background keeps the cover: [backgroundController] is null while the video plays there.)
  bool showsAsBackground(Track? track) {
    final v = videoOf(track);
    // Windows' own-window video can't lie under the page's words: the blurred cover does there.
    return v != null &&
        on &&
        !LayoutPrefs.lightweight &&
        (!native || Host.isLinux) &&
        !_backgroundFailed.contains(v.videoId);
  }

  /// The background's video, once its first picture is ready; null shows the blurred cover.
  VideoController? backgroundController(Track? track, {bool shareForeground = false}) {
    if (!on || LayoutPrefs.lightweight) return null;
    // A failed automatic background fetch must not hide a foreground player
    // that subsequently loaded successfully (for example through Expand).
    if (!shareForeground && (!showsAsBackground(track) || _foreground)) return null;
    final video = videoOf(track);
    return video != null && _loaded == video.videoId ? controller : null;
  }

  /// The background video of [track] is playing and covers the page: what lies under it is not drawn.
  bool coversBackground(Track? track) => backgroundController(track) != null;

  VideoEngine? _player;
  VideoController? _video;
  NativeVideoPlayer? _native;
  Future<void> _surfaceChange = Future.value();
  int _videoRequest = 0;
  ({String id, bool foreground})? _opening;
  bool _disposed = false;

  // Native surfaces have one renderer. Serialize only creation/disposal, not
  // network loading, so a newer song can cancel a slow load immediately.
  Future<T> _withSurface<T>(Future<T> Function() work) async {
    final previous = _surfaceChange;
    final finished = Completer<void>();
    _surfaceChange = finished.future;
    try {
      await previous;
      return await work();
    } finally {
      finished.complete();
    }
  }

  /// Video is drawn in the page ([controller]) so menus, sheets and dialogs can lie over it. A native surface
  /// ([NativeVideoPlayer], [NativeVideoSurface]) can't be overlapped by anything the app draws and shows black under
  /// the app; `RIFLAY_NATIVE_VIDEO` turns it on anyway.
  static bool get native =>
      const bool.fromEnvironment('RIFLAY_NATIVE_VIDEO') &&
      !DebugSwitches.noNativeVideo &&
      !_nativeUnavailable &&
      NativeVideoPlayer.available;
  static bool _nativeUnavailable = false;

  static String _nativeHwdec(String hwdec) => Host.isWindows && hwdec == 'auto' ? 'd3d11va' : hwdec;

  /// The own-window video is ready to be placed (its first picture is out).
  bool get nativeReady => _ready && _native != null;

  /// Cover (cropped to fill) or fit, as the box showing it asks ([NativeVideoSurface.cover]).
  void _fit() {
    if (!_fitting) {
      _fitting = true;
      NativeVideoWindow.cover.addListener(_fit);
      NativeVideoWindow.fade.addListener(_fit);
    }
    final own = _native;
    if (own == null) return;
    own.setProperty('panscan', NativeVideoWindow.cover.value ? '1.0' : '0.0');
    final fade = NativeVideoWindow.fade.value;
    final shader = fade == null ? '' : _fadeShader(fade);
    if (shader != _shader) {
      _shader = shader;
      own.setProperty('glsl-shaders', shader);
    }
  }

  String? _shader;

  /// An mpv user shader (written once per colour, run on the graphics card): a shade across the top, and the foot
  /// faded into [into].
  static String _fadeShader(Color into) {
    String c(double v) => v.toStringAsFixed(4);
    final hex = into.toARGB32().toRadixString(16).padLeft(8, '0');
    // The version in the name: a changed shader must not reuse an older file of the same colour.
    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}riflay-video-fade-v2-$hex.glsl');
    if (!file.existsSync()) {
      // The gradient the panel drew over its picture: black at 45% to clear by 22% down, clear to half way, then
      // the panel's colour at 85% by 88% and solid at the foot.
      file.writeAsStringSync('''
//!HOOK OUTPUT
//!BIND HOOKED
//!DESC Riflay: the side panel's shade and fade
vec4 hook() {
    float y = HOOKED_pos.y;
    vec4 color = HOOKED_tex(HOOKED_pos);
    color.rgb *= 1.0 - 0.45 * (1.0 - clamp(y / 0.22, 0.0, 1.0));
    float t = y < 0.88 ? 0.85 * clamp((y - 0.5) / 0.38, 0.0, 1.0) : mix(0.85, 1.0, (y - 0.88) / 0.12);
    color.rgb = mix(color.rgb, vec3(${c(into.r)}, ${c(into.g)}, ${c(into.b)}), t);
    return color;
}
''');
    }
    return file.path;
  }

  bool _fitting = false;

  /// Its width over its height (16:9 until it is known).
  double get nativeAspect => _native?.aspect ?? 16 / 9;
  bool _loadedForeground = true;
  String? _loaded;
  MusicVideo? _playing;
  bool _ready = false;
  Timer? _tick;
  DateTime _lastSeek = DateTime(0);
  double _rate = 1;

  /// How far ahead of the song a seek aims while playing: what fetching and
  /// decoding from the new point took last time (it depends on the connection).
  Duration _lead = const Duration(milliseconds: 600);

  /// Where the last seek aimed while playing, until the gap it left is measured.
  Duration? _seekedTo;

  /// The video to draw, once its first picture is ready; null shows the cover.
  VideoController? get controller => _ready ? _video : null;

  /// The video is being fetched (the view shows a small spinner over the cover).
  bool get loading => _player != null && !_ready;

  /// Where the video is, and whether it is playing (for tests).
  @visibleForTesting
  ({Duration position, bool playing})? get debugVideoState =>
      _player == null ? null : (position: _player!.position, playing: _player!.playing);

  /// What should play now, from the facts: Video picked, a view on screen,
  /// and the current song has a video.
  MusicVideo? get _wanted {
    if (_released || _disposed) return null;
    final track = _c?.currentTrack;
    final v = videoOf(track);
    if (v == null) return null;
    // A looping Canvas only animates while music plays and has no paused timeline frame;
    // defer spawning its 1080p mpv/D3D11 decoder while idle/paused so the album cover shows
    // with zero video-decoder RAM or GPU overhead until playback starts.
    if (v.loops && !(_c?.showsPlaying ?? false)) return null;
    if (_foreground) return v;
    if (_backgrounds > 0 && !_away && showsAsBackground(track)) return v;
    return null;
  }

  /// A view on screen asks for the video, unless the app is away ([_away]: a phone's screen off or another app in
  /// front, a computer's window minimized or hidden). Views stay mounted then (TickerMode doesn't change), so this is
  /// what stops decoding and releases the player and buffers.
  bool get _foreground => on && !_away && (_views > 0 || _fullViews > 0);

  @visibleForTesting
  bool get debugForeground => _foreground;

  /// The music video's picture is on screen now. Cover animations can rest while the video is showing.
  bool get showing => _ready && _wanted != null;

  /// For measuring (tool/mv_app.dart): the video's own position and state, null with no player.
  @visibleForTesting
  ({Duration position, bool playing, bool buffering})? get videoState {
    final p = _player;
    return p == null ? null : (position: p.position, playing: p.playing, buffering: p.buffering);
  }

  /// [showing] may change with the views: listeners hear it after the frame that changed them (never mid-build).
  void _viewsChanged() => scheduleMicrotask(() {
    if (!_disposed) {
      _fitOutput();
      _follow();
      notifyListeners();
    }
  });

  void _changed() {
    final track = _c?.currentTrack;
    // YouTube video mode: what plays after a watched video (Up next, the queue) is watched too, as on YouTube.
    if (youtube.value && _watching != null) {
      if (track?.videoId case final id?) _watching = id;
    }
    if (on || _backgrounds > 0) lookUp(track);
    _sync();
    _follow();
  }

  void _sync() {
    final want = _wanted;
    if (want == null) {
      final id = _c?.currentTrack?.videoId;
      if (Host.isWindows && _player is _KitEngine && _ready && _foreground && _asking.contains(id)) {
        // Keep the texture while the next song's video is being looked up.
        // It will either receive the new video or be disposed by this path
        // when the lookup completes. The old picture does not stay visible.
        _player?.pause().ignore();
        return;
      }
      if (_player != null || _opening != null) _stop();
      return;
    }
    if (_opening == (id: want.videoId, foreground: _foreground)) return;
    // A background video is small: the Song / Video switch asks for the full size again.
    if (_opening != null ||
        _loaded != want.videoId ||
        on && _views > 0 && !_loadedForeground ||
        Host.isLinux && !_foreground && _native != null) {
      _start(want, foreground: _foreground);
    }
  }

  Future<void> _start(MusicVideo v, {required bool foreground}) async {
    final request = ++_videoRequest;
    _opening = (id: v.videoId, foreground: foreground);
    VideoEngine? selected;
    VideoController? video;
    NativeVideoPlayer? own;
    var reuseTexture = false;
    try {
      await _withSurface(() async {
        if (request != _videoRequest) return;
        // Windows retained driver allocations when the texture and its D3D
        // renderer were destroyed and recreated for every music video.
        reuseTexture =
            Host.isWindows && _ready && _player is _KitEngine && _video != null && _loadedForeground == foreground;
        if (!reuseTexture) await _disposePlayer();
        if (request != _videoRequest) return;
        // Windows: the player let go before (parked, see [_disposePlayer]) plays this one, texture and all.
        final parked = _parked;
        if (!reuseTexture && Host.isWindows && !native && parked != null) {
          _parked = null;
          _player = parked.engine;
          _video = parked.video;
          reuseTexture = true;
        }
        if (reuseTexture) {
          selected = _player;
          video = _video;
          _resetLoadedVideo();
        }
        // A minute and a half without a stall: this song may try a step higher.
        if (adaptive &&
            fixedQuality == null &&
            _cap != null &&
            DateTime.now().difference(_smoothSince) > const Duration(seconds: 90)) {
          final most = foreground ? maxHeight : backgroundHeight;
          final up = stepUp(_cap!, most);
          _cap = up == null || up >= most ? null : up;
          _smoothSince = DateTime.now();
          if (up != null) _announce(up, lower: false);
        }
        _streamed = false;
        _streamHeight = 0;
        _loaded = v.videoId;
        _loadedForeground = foreground;
        _playing = v;
        _decoder = LayoutPrefs.instance.videoDecoder;
        final hwdec = LayoutPrefs.instance.videoDecoder.hwdec;
        // A full-page background needs Flutter text and effects above the video.
        // Linux retains its texture backend there; cover/side-panel video is native.
        if (!reuseTexture && native && (foreground || !Host.isLinux)) {
          try {
            // Linux caps the frame rate with an fps filter. Windows' bundled video mpv has no such filter
            // (`vf=fps` is refused; `lavfi=[fps]` makes the video fail to load), so it plays at the video's own.
            own = NativeVideoPlayer(
              window: await NativeVideoWindow.ensure(),
              hwdec: _nativeHwdec(hwdec),
              maxFps: Host.isLinux && !watchingNow ? maxFps : null,
              foreground: foreground,
            );
            await own!.attach();
          } catch (e) {
            debugPrint('Video mode: no own window ($e), drawing it in the page');
            await own?.dispose();
            own = null;
            if (request != _videoRequest) return;
            _nativeUnavailable = true;
          }
          if (request != _videoRequest) {
            await own?.dispose();
            return;
          }
        }
        if (own != null) {
          selected = _player = _native = own;
          _fit();
        } else if (!reuseTexture) {
          final kit = Player(
            configuration: PlayerConfiguration(
              muted: true,
              title: 'Riflay video',
              bufferSize: foreground ? 4 << 20 : 2 << 20,
            ),
          );
          selected = _player = _KitEngine(kit);
          video = _video = VideoController(
            kit,
            // Drawn on the graphics card either way; Settings › Now Playing › Video decoding picks what decodes it.
            configuration: VideoControllerConfiguration(hwdec: hwdec),
          );
        }
        notifyListeners();
      });
    } finally {
      if (request == _videoRequest) _opening = null;
    }
    final player = selected;
    if (player == null) return;
    bool active() => request == _videoRequest && identical(player, _player);
    if (!active()) return;
    try {
      if (player case _KitEngine(:final kit)) {
        final mpv = kit.platform as NativePlayer;
        // Video only: no sound track, and only half a minute read ahead (not the whole video).
        await mpv.setProperty('aid', 'no');
        // mpv hands a frame over 50 ms early and then holds the thread that draws it until its time: on Linux that is
        // the whole app's, and scrolling next to a playing video fell to 12 frames a second. On time, nothing waits.
        if (Host.isLinux) await mpv.setProperty('video-timing-offset', '0');
        for (final o in (Host.environment['RIFLAY_VIDEO_MPV_OPTIONS'] ?? '').split(';')) {
          if (o.contains('=')) await mpv.setProperty(o.substring(0, o.indexOf('=')), o.substring(o.indexOf('=') + 1));
        }
        // Each video frame redraws the whole window on a computer: fewer of them below Heavy (see [maxFps]).
        // A watched video keeps its own rate; a reused texture may still carry a music video's filter.
        if (maxFps case final fps?) await mpv.setProperty('vf', watchingNow ? '' : 'fps=$fps');
      }
      // Both rendering engines use the same read-ahead and seek-back policy.
      // Original bytes also live in the bounded disk cache. Keep enough for a
      // short stall without holding the whole video in the demuxer.
      await player.setProperty('cache', 'yes');
      await player.setProperty('cache-secs', foreground ? '60' : '20');
      await _setReadAhead(player, foreground);
      await player.setProperty('demuxer-seekable-cache', 'yes');
      if (reuseTexture) await player.setRate(1);
      await player.setProperty('loop-file', v.loops ? 'inf' : 'no');
      Future<void> open(String url, Duration at) async {
        if (!active()) return;
        if (player case _KitEngine(:final kit)) {
          if (!reuseTexture) {
            await kit.open(Media(url, start: at), play: false);
          } else {
            // VideoController's first-frame future belongs to the texture,
            // so a reused texture must wait for the new media's dimensions.
            final frame = Completer<void>();
            final dimensions = kit.stream.videoParams.listen(
              (params) {
                if ((params.dw ?? 0) > 1 && (params.dh ?? 0) > 1 && !frame.isCompleted) frame.complete();
              },
              onDone: () {
                if (!frame.isCompleted) frame.complete();
              },
            );
            try {
              await kit.open(Media(url, start: at), play: false);
              await frame.future.timeout(const Duration(seconds: 25));
            } finally {
              await dimensions.cancel();
            }
          }
        } else {
          await own!.open(url, start: at);
        }
      }

      if (!v.loops) _alignLyrics();
      final local = v.loops ? null : localVideoOf(_c?.currentTrack);
      if (v.url case final url?) {
        // A Canvas: a few seconds that loop, whatever the song's position.
        if (!foreground && !await YoutubeStream.prefetchAllowed()) throw StateError('metered connection');
        if (!active()) return;
        // A live stream's heights make the quality menu, as a video's do.
        if (YoutubeStream.liveOf(v.videoId) case final live?) {
          _streamed = true;
          _heights = live.videos.keys.toList()..sort((a, b) => b.compareTo(a));
          _streamHeight = live.videos.entries.firstWhere((e) => e.value == url).key;
          debugPrint('Video mode: live ${v.videoId} at ${_streamHeight}p');
        } else {
          debugPrint('Video mode: Canvas ${v.videoId}');
        }
        await open(url.toString(), Duration.zero);
      } else if (local != null) {
        // The downloaded file: no network, and the size it was saved at.
        debugPrint('Video mode: ${v.videoId} from ${local.path}');
        await open(own != null ? local.path : Uri.file(local.path).toString(), _targetFor(v) ?? Duration.zero);
      } else {
        // Nobody asked for this video: a phone on mobile data (or on a saver) doesn't spend it.
        if (!foreground && !await YoutubeStream.prefetchAllowed()) throw StateError('metered connection');
        if (!active()) return;
        final stream = await YoutubeStream.video(v.videoId, maxHeight: _height(foreground));
        if (!active()) return;
        _streamed = true;
        _streamHeight = stream.height;
        _heights = stream.heights.isNotEmpty
            ? stream.heights
            : ({...fallbackQualities, if (stream.height > 0) stream.height}.toList()..sort((a, b) => b.compareTo(a)));
        debugPrint('Video mode: ${v.videoId} at ${stream.height}p ${stream.codec}');
        final url = await VideoStreamCache.instance.open(
          v.videoId,
          stream,
          refresh: () => YoutubeStream.video(v.videoId, maxHeight: _height(foreground)),
        );
        if (!active()) return;
        // Resolving the stream can take seconds. Start from the song's position after that work.
        await open(url.toString(), _targetFor(v) ?? Duration.zero);
      }
      if (!active()) return;
      if (own != null) {
        if (!await own!.firstFrame(const Duration(seconds: 25))) throw TimeoutException('no first picture');
      } else {
        final kitVideo = video!;
        await kitVideo.waitUntilFirstFrameRendered.timeout(const Duration(seconds: 25));
        // And its size: until then a view has only an empty (black) texture to draw, so the cover stays.
        if (!_sized(kitVideo)) {
          final sized = Completer<void>();
          void check() {
            if (_sized(kitVideo) && !sized.isCompleted) sized.complete();
          }

          kitVideo.rect.addListener(check);
          try {
            await sized.future.timeout(const Duration(seconds: 3), onTimeout: () {});
          } finally {
            kitVideo.rect.removeListener(check);
          }
        }
      }
      if (!active()) return;
      _readDecoder();
      _ready = true;
      _fitOutput();
      // A timer from an earlier open that was never reset would otherwise keep running beside this one.
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _follow());
      _timingChanged();
      notifyListeners();
    } catch (e) {
      if (!active()) return;
      debugPrint('Video mode: ${v.videoId} failed: $e');
      if (!foreground) {
        // The page falls back to the blurred cover, with no message; don't try this video again.
        _backgroundFailed.add(v.videoId);
        await _stop();
        notifyListeners();
        return;
      }
      _found[_c?.currentTrack?.videoId ?? ''] = null;
      _on = false;
      _watching = null;
      _notice = tr.videoCouldntLoad;
      await _stop();
      notifyListeners();
    }
  }

  VideoDecoder? _decoder;

  /// What decodes the video now, as mpv names it (`d3d11va`, `vaapi`, `videotoolbox`...; `no` is the
  /// processor), once a video has played; null before.
  String? get decoderInUse => _decoderInUse;

  /// An mpv property of the video's player (the jank probe reads its dropped frames).
  @visibleForTesting
  Future<String?> debugProperty(String name) async => _player?.getProperty(name);
  String? _decoderInUse;

  Future<void> _readDecoder() async {
    final player = _player;
    if (player == null) return;
    try {
      final now = await player.getProperty('hwdec-current');
      if (!identical(player, _player)) return;
      _decoderInUse = now.isEmpty ? 'no' : now;
      debugPrint('Video mode: decoding with $_decoderInUse');
      notifyListeners();
    } catch (_) {}
  }

  /// A new Video decoding setting applies to the video that is playing: mpv switches decoders in place.
  void _decoderChanged() {
    final want = LayoutPrefs.instance.videoDecoder;
    final player = _player;
    if (want == _decoder) return;
    _decoder = want;
    if (player == null) return;
    player.setProperty('hwdec', _native != null ? _nativeHwdec(want.hwdec) : want.hwdec).then((_) async {
      // The switch lands on the next decoded frame.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _readDecoder();
    }).ignore();
  }

  Future<void> _stop() async {
    final request = ++_videoRequest;
    _opening = null;
    await _withSurface(_disposePlayer);
    if (request == _videoRequest) _sync();
  }

  Future<void> _disposePlayer() async {
    final player = _player;
    final video = _video;
    _resetLoadedVideo();
    _player = null;
    _video = null;
    _native = null;
    _shader = null;
    _fitOutput(); // lets go of the texture's size listener
    if (!_disposed) notifyListeners();
    // Windows: a media_kit player and its texture made anew each time a video stops and starts (a page changing, the
    // window hidden and shown) left their driver threads and memory behind: about 80 threads and 200 MB more per
    // start, for good, and the processor busier with each. The player is parked instead: its file closed (the
    // decoder, buffers and network go), the player and texture kept for the next video.
    if (!_disposed && Host.isWindows && player is _KitEngine && video != null) {
      final before = _parked;
      _parked = (engine: player, video: video);
      if (before != null && !identical(before.engine, player)) await before.engine.dispose();
      try {
        await player.kit.stop();
      } catch (e) {
        debugPrint('Video mode: parking the player: $e');
      }
      return;
    }
    await player?.dispose();
    if (_disposed) {
      final parked = _parked;
      _parked = null;
      await parked?.engine.dispose();
    }
  }

  /// The boxes (physical pixels) the views show the video in, by view; [VideoBox.cover] for one that fills its box.
  final _viewBoxes = <Object, VideoBox>{};

  /// A view shows the video in [box] (physical pixels), or no longer ([box] null).
  void reportViewBox(Object view, VideoBox? box) {
    if (box == null ? _viewBoxes.remove(view) == null : _viewBoxes[view] == box) return;
    if (box != null) _viewBoxes[view] = box;
    // A box that animates (the expanded player opening, the window going full screen) reports a new size every
    // frame, and every size is a new texture, black until a picture is drawn into it: draw at the size it settles at.
    _fitLater?.cancel();
    _fitLater = Timer(const Duration(milliseconds: 250), () {
      if (!_disposed) _fitOutput();
    });
  }

  Timer? _fitLater;

  VideoController? _sizedVideo;
  (int, int)? _outputSize;
  VideoController? _outputFor;

  /// The size the video is drawn at for [views] (physical boxes): the video's own, or smaller to fit the biggest of
  /// them, the video's shape kept. Null: its own size. A picture drawn larger than its box is only scaled down by the
  /// page again: drawn at the box's size it looks the same, and the texture, its copies and each frame's drawing cost
  /// a fraction (a 1440p video shown in a 600-pixel cover: a tenth). The full-screen view and the page's background
  /// take the video's own size.
  @visibleForTesting
  static (int, int)? outputSizeFor({required int width, required int height, required Iterable<VideoBox> views}) {
    if (width <= 0 || height <= 0 || views.isEmpty) return null;
    // Each view's scale of the video: fitted inside its box, or filling it (cropped).
    var scale = 0.0;
    for (final v in views) {
      final across = v.size.width / width, down = v.size.height / height;
      scale = math.max(scale, v.cover ? math.max(across, down) : math.min(across, down));
    }
    if (scale >= 0.9 || scale <= 0) return null;
    // Even sides (what video surfaces like), never below a sliver.
    int even(double x) => math.max(16, (x / 2).ceil() * 2);
    return (even(width * scale), even(height * scale));
  }

  static const _videoChannel = MethodChannel('com.alexmercerind/media_kit_video');

  /// Draws the video at [outputSizeFor] its views. media_kit sets the video's own size again with each new video;
  /// the texture's rect changing tells, and the size is set once more.
  void _fitOutput() {
    final video = _video;
    if (!identical(video, _sizedVideo)) {
      _sizedVideo?.rect.removeListener(_fitOutput);
      _sizedVideo = video;
      // A parked player coming back keeps the size it was drawn at; another texture starts from its video's own.
      if (video != null && !identical(video, _outputFor)) _outputSize = null;
      video?.rect.addListener(_fitOutput);
    }
    final engine = _player;
    if (video == null || engine is! _KitEngine) return;
    final state = engine.kit.state;
    final width = state.width ?? 0, height = state.height ?? 0;
    if (width <= 0 || height <= 0) return;
    // No view has told its box yet (a page changing, a background just come): the size drawn stays as it is, rather
    // than the video's own for a frame nobody sees (a texture several times larger, made and dropped). The
    // full-screen view takes the video's own size.
    final (int, int) want;
    if (_fullViews > 0) {
      want = (width, height);
    } else if (_viewBoxes.isEmpty) {
      final kept = _outputSize;
      want = kept != null && (kept.$1 / kept.$2 - width / height).abs() < 0.02 ? kept : (width, height);
    } else {
      want = outputSizeFor(width: width, height: height, views: _viewBoxes.values) ?? (width, height);
    }
    final rect = video.rect.value;
    final drawn = rect == null ? null : (rect.width.round(), rect.height.round());
    if (want == _outputSize && drawn == want) return;
    _outputSize = want;
    _outputFor = video;
    debugPrint(
      'Video mode: drawn at ${want.$1}x${want.$2} (video ${width}x$height, views ${_viewBoxes.values.toList()}, '
      'full $_fullViews, backgrounds $_backgrounds)',
    );
    (engine.kit.platform as NativePlayer).handle
        .then(
          (handle) => _videoChannel.invokeMethod<void>('VideoOutputManager.SetSize', {
            'handle': '$handle',
            'width': '${want.$1}',
            'height': '${want.$2}',
          }),
        )
        .catchError((Object e) => debugPrint('Video mode: drawn size: $e'));
  }

  /// Windows: the media_kit player let go of last, with its texture, to play the next video ([_disposePlayer]).
  ({_KitEngine engine, VideoController video})? _parked;

  void _resetLoadedVideo() {
    _manualTiming?.removeListener(_timingChanged);
    _manualTiming = null;
    _tick?.cancel();
    _tick = null;
    _loaded = null;
    _loadedForeground = true;
    _playing = null;
    _ready = false;
    _heights = const [];
    _rate = 1;
    _seekedTo = null;
    _liveGap = null;
    _stuckSince = null;
  }

  /// A live stream: the picture's place minus the sound's, taken once both play. They come from two playlists, each
  /// joined at its own live edge, so their clocks differ by that; what matters is that the gap stays, as a stall on
  /// either side (the picture, mostly) used to leave the sound ahead for good.
  Duration? _liveGap;

  /// The live picture's place for the sound at [position]: the gap kept, plus what the timing button moved it.
  @visibleForTesting
  static Duration? liveTarget(Duration position, Duration? gap, Duration shift) =>
      gap == null ? null : position + gap - shift;

  static bool _sized(VideoController video) => (video.rect.value?.width ?? 0) > 1;

  Duration? _targetFor(MusicVideo video, {VideoTiming? timing}) {
    final c = _c;
    if (c == null) return null;
    timing ??= timingOf(c.currentTrack);
    if (timing != null) return timing.videoTimeAt(video, c.position, lyricsOffset: _lyricsOffset);
    final song = c.position + _lyricsOffset;
    return song.isNegative ? null : video.videoTimeAt(song);
  }

  /// Keeps the video with the song: same play / pause; a small gap closes by
  /// running the video a little faster or slower (invisible, and no new
  /// buffering), a big one (a seek, a stall) with a seek of its own, aimed
  /// ahead by what the last one took. A seek waits for the last one to land.
  void _follow({bool seekNow = false}) {
    final c = _c, player = _player, v = _playing;
    if (c == null || player == null || v == null || !_ready) return;
    // Stop invisible video work as a route is covered, while retaining the decoder for the short handoff period.
    // No seeks while hidden: they compete with the opening lyrics page.
    if (_wanted?.videoId != v.videoId) {
      if (player.playing) player.pause().ignore();
      return;
    }
    final live = YoutubeStream.liveOf(v.videoId) != null;
    // Both moving and the sound not waiting: the gap between them now is the one to keep.
    if (live &&
        _liveGap == null &&
        c.showsPlaying &&
        !c.isBuffering &&
        player.playing &&
        !player.buffering &&
        player.position > const Duration(seconds: 1)) {
      _liveGap = player.position - c.position;
    }
    if (v.loops && !live) {
      // A Canvas plays while the song does; it has no place in the song to keep.
      final play = c.showsPlaying && !c.isBuffering && !_unfocused;
      if (play != player.playing) (play ? player.play() : player.pause()).ignore();
      return;
    }
    _alignLyrics();
    final timing = timingOf(c.currentTrack);
    if (!identical(timing, _manualTiming)) {
      _manualTiming?.removeListener(_timingChanged);
      _manualTiming = timing;
      timing?.addListener(_timingChanged);
    }
    final target = live
        ? liveTarget(c.position, _liveGap, timing?.value ?? Duration.zero)
        : _targetFor(v, timing: timing);
    // Live: the picture plays on until the gap is known, then keeps it.
    final play = (target != null || live && _liveGap == null) && c.showsPlaying && !c.isBuffering && !_unfocused;
    if (_reloadIfStuck(player, play, DateTime.now(), v.videoId)) return;
    final baseRate = (c.casting ? 1.0 : c.player.speed) * (v.segments.isEmpty ? v.rate : 1);
    var rate = baseRate;
    if (target != null) {
      final drift = player.position - target;
      final now = DateTime.now();
      if (_watchStalls(player, play, now)) return;
      // Once the video moves on after a seek, the gap left says how far ahead to aim next time.
      if (_seekedTo case final to? when player.position > to + const Duration(milliseconds: 100)) {
        _seekedTo = null;
        if (play) _lead = nextLead(_lead, drift);
      }
      // A seek that never lands (a stalled connection) stops holding the next one back.
      if (now.difference(_lastSeek) > const Duration(seconds: 8)) _seekedTo = null;
      // A paused song is matched exactly. A song that is only buffering (a streamed song does, briefly, between
      // chunks) just pauses the video: a seek would send it back to the network for nothing.
      // Up to [seekBeyond] closes by speed: a seek on a stream fetches again first, and measured on a song's first
      // seconds the video froze two or three seconds after each one, then overshot into the next (a 1 s limit
      // swung the gap between -1.4 and +1.3 s for twelve seconds).
      // Held while another window has the focus: it catches up once back in front.
      if (_unfocused || c.isBuffering && !seekNow) {
        // Wait for the audio clock to resume unless the user moved it explicitly.
      } else if (seekNow && drift.abs() > const Duration(milliseconds: 100) ||
          drift.abs() > seekBeyond ||
          !c.showsPlaying && drift.abs() > const Duration(milliseconds: 100)) {
        // Not until the last seek has landed: the stream comes only a little faster than it plays, so each seek
        // fetches for a second or two first, and a new one would throw that away and start again.
        if (_seekedTo == null && now.difference(_lastSeek) > const Duration(milliseconds: 700)) {
          _lastSeek = now;
          _seekedTo = play ? target + _lead : null;
          player.seek(_seekedTo ?? target).ignore();
        }
      } else if (play) {
        rate = catchUpRate(drift, baseRate: baseRate);
      }
    }
    // In steps: every change of speed makes mpv retime its frames, which shows as a stutter.
    if ((rate - _rate).abs() >= 0.02 || rate == baseRate && _rate != baseRate) {
      _rate = rate;
      player.setRate(rate).ignore();
    }
    if (play != player.playing) (play ? player.play() : player.pause()).ignore();
  }

  /// The next seek's [lead], from the gap [drift] (video minus song) the last
  /// one left: behind means aim further ahead.
  @visibleForTesting
  static Duration nextLead(Duration lead, Duration drift) {
    final ms = (lead - drift).inMilliseconds.clamp(150, 4000);
    return Duration(milliseconds: ms);
  }

  /// A gap (video minus song) past this while playing is closed by a seek; anything smaller by speed.
  static const seekBeyond = Duration(milliseconds: 2500);

  /// The video's speed that closes a gap of [drift] (video minus song) in
  /// about three seconds; within 40 ms it is in step. Between 0.7 and 1.4
  /// times, so a gap up to [seekBeyond] closes in a few seconds without a seek.
  @visibleForTesting
  static double catchUpRate(Duration drift, {double baseRate = 1}) {
    final ms = drift.inMilliseconds;
    if (ms.abs() <= 40) return baseRate;
    return (baseRate - ms / 3000).clamp(baseRate * 0.7, baseRate * 1.4);
  }

  @override
  void dispose() {
    _disposed = true;
    _lyricsRequest++;
    _audioPositionChanges?.cancel().ignore();
    DesktopVisibility.instance.removeListener(_windowVisibilityChanged);
    _c?.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _release?.cancel();
    _fitLater?.cancel();
    _unfocusedRelease?.cancel();
    _stop();
    super.dispose();
  }
}

/// media_kit's player (the video drawn by Flutter through a texture) as a [VideoEngine].
class _KitEngine implements VideoEngine {
  _KitEngine(this.kit);

  final Player kit;

  @override
  Duration get position => kit.state.position;
  @override
  bool get playing => kit.state.playing;
  @override
  bool get buffering => kit.state.buffering;
  @override
  Future<void> play() => kit.play();
  @override
  Future<void> pause() => kit.pause();
  @override
  Future<void> seek(Duration to) => kit.seek(to);
  @override
  Future<void> setRate(double rate) => kit.setRate(rate);
  @override
  Future<String> getProperty(String name) => (kit.platform as NativePlayer).getProperty(name);
  @override
  Future<void> setProperty(String name, String value) => (kit.platform as NativePlayer).setProperty(name, value);
  @override
  Future<void> dispose() => kit.dispose();
}

/// A box a view shows the video in, in physical pixels: fitted inside it, or filling it ([cover], cropped).
@immutable
class VideoBox {
  const VideoBox(this.size, {this.cover = false});

  final Size size;
  final bool cover;

  @override
  bool operator ==(Object other) => other is VideoBox && other.size == size && other.cover == cover;

  @override
  int get hashCode => Object.hash(size, cover);

  @override
  String toString() => '${size.width.round()}x${size.height.round()}${cover ? ' cover' : ''}';
}
