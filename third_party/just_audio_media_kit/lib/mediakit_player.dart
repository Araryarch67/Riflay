library just_audio_media_kit;

import 'dart:async';

import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'src/set_property.dart';

/// An [AudioPlayerPlatform] which wraps `package:media_kit`'s [Player]
class MediaKitPlayer extends AudioPlayerPlatform {
  static const kErrorCode = 1;

  /// `package:media_kit`'s [Player]
  late final Player _player;

  /// Riflay: the underlying player, for mpv properties just_audio doesn't model.
  Player get mpv => _player;

  /// The subscriptions that have to be disposed
  late final List<StreamSubscription> _streamSubscriptions;

  final _readyCompleter = Completer<void>();

  /// Completes when the player is ready
  Future<void> ready() => _readyCompleter.future;

  static final _logger = Logger('MediaKitPlayer');

  final _eventController = StreamController<PlaybackEventMessage>.broadcast();
  final _dataController = StreamController<PlayerDataMessage>.broadcast();

  ProcessingStateMessage _processingState = ProcessingStateMessage.idle;
  Duration _bufferedPosition = Duration.zero;
  Duration _position = Duration.zero;

  /// Riflay: mpv doesn't report `time-pos` (see [readPosition]); the position is read when needed.
  bool _readsPosition = false;
  static const _timePosEvents = bool.fromEnvironment('RIFLAY_TIME_POS_EVENTS');

  /// While playing: checks once a second that just_audio's running position is still right.
  Timer? _drift;
  // Riflay: mpv also emits recoverable decoder messages on the error stream.
  Timer? _checkingPlaybackError;
  Duration? _duration;
  bool _playing = false;
  bool _mediaOpened = false;
  // Riflay: native playlists can advance before an initial-open error arrives.
  String? _loadingUri;
  int _loadingIndex = 0;
  bool _initialMediaReady = false;
  int? _errorCode;
  String? _errorMessage;
  Completer<Duration?>? _loadCompleter;

  /// The index that's currently playing
  int _currentIndex = 0;
  // Riflay: moving the playing source changes its index, not its position.
  String? _currentSourceId;
  Media? _movingMedia;
  int? _movingIndex;

  /// [LoadRequest.initialPosition] or [seek] request before [Player.play] was called and/or finished loading.
  Duration? _setPosition;

  Media? get _currentMedia {
    if (_movingMedia != null) return _movingMedia;
    var medias = _player.state.playlist.medias;
    if (medias.isEmpty) return null;
    return medias[_player.state.playlist.index];
  }

  /// Riflay: a crossfade's second player; the app sets its volume itself.
  final bool secondary;

  MediaKitPlayer(super.id, {this.secondary = false}) {
    _player = Player(
        configuration: PlayerConfiguration(
      pitch: JustAudioMediaKit.pitch,
      protocolWhitelist: JustAudioMediaKit.protocolWhitelist,
      title: JustAudioMediaKit.title,
      bufferSize: JustAudioMediaKit.bufferSize,
      logLevel: JustAudioMediaKit.mpvLogLevel,
      ready: () {
        // Riflay: the position is read when an event goes out, and checked once a second while playing, instead
        // of mpv reporting it for every audio chunk. RIFLAY_TIME_POS_EVENTS keeps mpv's reports.
        if (!_timePosEvents) _readsPosition = stopPositionEvents(_player);
        _readyCompleter.complete();
      },
    ));

    if (JustAudioMediaKit.prefetchPlaylist) {
      setProperty(_player, 'prefetch-playlist', 'yes');
    }

    _streamSubscriptions = [
      _player.stream.duration.listen((duration) {
        if (_currentMedia?.extras?['overrideDuration'] != null) return;

        if (_setPosition != null && duration.inSeconds > 0) {
          unawaited(_player.seek(_setPosition!));
          _setPosition = null;
        }
        _updateDuration(duration);
        _updatePlaybackEvent(fresh: true);
      }),
      _player.stream.position.listen((position) {
        _takePosition(position);
        // Riflay: mpv reports time-pos for every audio chunk (dozens a second). just_audio works the position out
        // from the last event's time while playing, so an event goes out only when that would be off: a seek, a
        // stall, a rate change.
        if (_positionNews()) _updatePlaybackEvent();
      }),
      _player.stream.buffering.listen((isBuffering) {
        // Riflay: at the end of the last song mpv pauses (keep-open), and its
        // core-idle can arrive after eof-reached, as "buffering". The song is
        // done, not buffering; a seek or a new file clears state.completed.
        if (isBuffering &&
            _processingState == ProcessingStateMessage.completed &&
            _player.state.completed) {
          return;
        }
        final start = _currentMedia?.start;
        if (!isBuffering && start != null && _bufferedPosition <= start) {
          // Not ready yet, will be triggered by _player.stream.buffer
          return;
        }
        if (_processingState == ProcessingStateMessage.loading) {
          if (!isBuffering && _mediaOpened) {
            _processingState = ProcessingStateMessage.ready;
            if (_loadCompleter?.isCompleted != true) {
              _loadCompleter?.complete(_duration);
            }
          }
        } else if (_processingState != ProcessingStateMessage.completed ||
            isBuffering) {
          _processingState = isBuffering
              ? ProcessingStateMessage.buffering
              : ProcessingStateMessage.ready;
          if (_duration == null) {
            _updateDuration(_player.state.duration);
          }
        }
        _errorCode = null;
        _errorMessage = null;
        _updatePlaybackEvent(fresh: true);
      }),
      _player.stream.buffer.listen((buffer) {
        _bufferedPosition = buffer;
        // Detect ready for clipping audio source
        final start = _currentMedia?.start;
        if (!_player.state.buffering &&
            _mediaOpened &&
            start != null &&
            _bufferedPosition > start) {
          _processingState = ProcessingStateMessage.ready;
          if (_loadCompleter?.isCompleted != true) {
            _loadCompleter?.complete(_duration);
          }
          _updatePlaybackEvent(fresh: true);
          return;
        }
        // Riflay: a stream's read-ahead grows many times a second; the seek bar shows it to the second.
        if ((buffer - _sentBuffered).abs() >= const Duration(seconds: 1) ||
            buffer < _sentBuffered) {
          _updatePlaybackEvent(fresh: true);
        }
      }),
      _player.stream.playing.listen((playing) {
        _drift?.cancel();
        _drift = null;
        if (playing && _readsPosition) {
          _drift = Timer.periodic(const Duration(seconds: 1), (_) {
            if (_refreshPosition() && _positionNews()) _updatePlaybackEvent();
          });
        }
      }),
      _player.stream.volume.listen((volume) {
        // Riflay: the app applies the volume and reports it (mpv's may stay at 100%).
        if (JustAudioMediaKit.volumeOverride != null) return;
        _dataController.add(PlayerDataMessage(volume: volume / 100.0));
      }),
      _player.stream.completed.listen((completed) {
        _bufferedPosition = _position = Duration.zero;
        if (completed &&
            // is at the end of the [Playlist]
            _currentIndex == _player.state.playlist.medias.length - 1 &&
            // is not looping (technically this shouldn't be fired if the player is looping)
            _player.state.playlistMode == PlaylistMode.none) {
          _processingState = ProcessingStateMessage.completed;
        } else if (!completed &&
            _processingState == ProcessingStateMessage.completed) {
          // Riflay: the song was started again from its end (Play at the end of the queue, a single song
          // sought back to the start): no new file is opened, so nothing else moves the state on, and it stayed
          // "completed" while playing. The app then took its Pause for a Play at the end.
          _processingState = _player.state.buffering
              ? ProcessingStateMessage.buffering
              : ProcessingStateMessage.ready;
        }
        _errorCode = null;
        _errorMessage = null;

        _updatePlaybackEvent();
      }),
      _player.stream.error.listen((error) {
        // Riflay: the sound output failing (a device that is busy or can't take the format, a
        // filter that won't build) says nothing about the song. mpv keeps playing it without
        // sound, so don't report it as a failed song: the app would skip to the next one.
        if (isOutputError(error) || (JustAudioMediaKit.changingOutput?.call() ?? false)) {
          _logger.warning('Audio output problem, the song goes on: $error');
          return;
        }
        final errorUri = RegExp(r'Failed to open (.*)\.').firstMatch(error)?[1];
        final failedInitial = !_initialMediaReady && errorUri != null && errorUri == _loadingUri;
        // Riflay: proxy playlists open a second, remote URI. Attribute its failure
        // to the owning source as well, otherwise recovery never hears about it.
        final initialProxy = !_initialMediaReady && _isStreamProxy(_loadingUri);
        final nestedFailure = errorUri != null &&
            !_isStreamProxy(errorUri) &&
            !_player.state.playlist.medias.any((media) => media.uri == errorUri) &&
            (initialProxy || _isStreamProxy(_currentMedia?.uri));
        if (errorUri == null && _mediaOpened && _playing &&
            _processingState == ProcessingStateMessage.ready) {
          _verifyPlaybackStopped(error);
        } else if (errorUri == null || errorUri == _currentMedia?.uri || failedInitial || nestedFailure) {
          _reportPlaybackError(error, index: failedInitial || (nestedFailure && initialProxy) ? _loadingIndex : null);
        }
        _logger.severe('ERROR OCCURRED: $error');
      }),
      _player.stream.playlist.listen((playlist) {
        // Riflay: media_kit emits the reordered list with the OLD index before
        // mpv reports its new index. That intermediate event isn't a song change.
        if (_movingIndex case final index?) {
          _currentIndex = index;
          _updatePlaybackEvent(fresh: _player.state.playing);
          return;
        }
        final sourceId = _currentMedia?.extras?['riflaySourceId'] as String?;
        if (_currentIndex != playlist.index) {
          if (sourceId == null || sourceId != _currentSourceId) {
            _bufferedPosition = _position = Duration.zero;
          }
          _currentIndex = playlist.index;
        }
        _currentSourceId = sourceId;
        _duration = _currentMedia?.extras?['overrideDuration'];
        _updatePlaybackEvent();
      }),
      _player.stream.playlistMode.listen((playlistMode) {
        _dataController.add(
            PlayerDataMessage(loopMode: _playlistModeToLoopMode(playlistMode)));
      }),
      _player.stream.pitch.listen((pitch) {
        _dataController.add(PlayerDataMessage(pitch: pitch));
      }),
      _player.stream.rate.listen((rate) {
        _dataController.add(PlayerDataMessage(speed: rate));
      }),
      _player.stream.log.listen((event) {
        // Riflay: a skipped song's network read being cancelled is expected,
        // and audio-only libmpv builds (Android) lack media_kit's video/subtitle
        // properties; neither is an error.
        if (event.text.contains('Immediate exit requested') ||
            event.text.contains('property not found _setProperty(subs-fallback') ||
            event.text.contains('property not found _setProperty(osc')) {
          return;
        }
        // ignore: avoid_print
        print("MPV: [${event.level}] ${event.prefix}: ${event.text}");
      }),
    ];
  }

  /// Whether an mpv error line is about the audio output or the audio filter chain, not the
  /// song: those come from reopening the output after a setting changed.
  static bool isOutputError(String error) => RegExp(
        r'audio (device|output|driver|filter)|initialize audio|no sound|audio reinit|reinit(iali[sz]ing)? audio|audio resampl'
        // Riflay's Direct USB: ao=pcm writes into a pipe, which can't seek back to finish the WAV header.
        r'|WAV size headers',
        caseSensitive: false,
      ).hasMatch(error);

  // Riflay: continue through a decoder warning if this occurrence is still making progress.
  void _verifyPlaybackStopped(String error) {
    if (_checkingPlaybackError?.isActive ?? false) return;
    final source = _currentMedia?.extras?['riflaySourceId'];
    final at = readPosition(_player) ?? _player.state.position;
    _checkingPlaybackError = Timer(const Duration(milliseconds: 450), () {
      if (!_mediaOpened || !_playing || _currentMedia?.extras?['riflaySourceId'] != source) return;
      final now = readPosition(_player) ?? _player.state.position;
      if (now > at || _player.state.buffering) return;
      _reportPlaybackError(error);
    });
  }

  void _reportPlaybackError(String error, {int? index}) {
    _checkingPlaybackError?.cancel();
    _processingState = ProcessingStateMessage.idle;
    _errorCode = kErrorCode;
    _errorMessage = error;
    _updatePlaybackEvent(errorIndex: index);
  }

  void _updateDuration(Duration duration) {
    if (duration > Duration.zero && _currentMedia?.uri == _loadingUri) _initialMediaReady = true;
    final start = _currentMedia?.start;
    final end = _currentMedia?.end;
    if (end != null) duration = end;
    if (start != null) duration -= start;
    _duration = duration;
  }

  PlaylistMode _loopModeToPlaylistMode(LoopModeMessage loopMode) {
    return switch (loopMode) {
      LoopModeMessage.off => PlaylistMode.none,
      LoopModeMessage.one => PlaylistMode.single,
      LoopModeMessage.all => PlaylistMode.loop,
    };
  }

  LoopModeMessage _playlistModeToLoopMode(PlaylistMode playlistMode) {
    return switch (playlistMode) {
      PlaylistMode.none => LoopModeMessage.off,
      PlaylistMode.single => LoopModeMessage.one,
      PlaylistMode.loop => LoopModeMessage.all,
    };
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream =>
      _eventController.stream;

  @override
  Stream<PlayerDataMessage> get playerDataMessageStream =>
      _dataController.stream;

  // What the last event said, to tell whether a new position or buffer is news (Riflay).
  Duration _sentPosition = Duration.zero;
  Duration _sentBuffered = Duration.zero;
  DateTime _sentAt = DateTime.now();

  /// Whether [_position] is further than a quarter second from where the last event's position has run on to
  /// (as just_audio works it out), or it is due anyway (every two seconds).
  bool _positionNews() {
    final now = DateTime.now();
    final since = now.difference(_sentAt);
    if (since >= const Duration(seconds: 2)) return true;
    final running = _player.state.playing && !_player.state.buffering;
    final expected = running ? _sentPosition + since * _player.state.rate : _sentPosition;
    return (_position - expected).abs() > const Duration(milliseconds: 250);
  }

  /// mpv's `time-pos` as just_audio counts it: from the start of a clip, never below zero.
  void _takePosition(Duration position) {
    if (position > Duration.zero && _currentMedia?.uri == _loadingUri) _initialMediaReady = true;
    _position = position;
    final start = _currentMedia?.start;
    if (start != null) _position -= start;
    if (_position < Duration.zero) _position = Duration.zero;
  }

  /// Reads the position from mpv when it no longer reports it ([_readsPosition]); false when it couldn't.
  bool _refreshPosition() {
    if (!_readsPosition) return false;
    final position = readPosition(_player);
    if (position == null) return false;
    _takePosition(position);
    return true;
  }

  /// Updates the playback event. [fresh]: with the position read from mpv first, for an event that used to go out
  /// with mpv's latest report; an event right after the position was set here (a seek, a new song) keeps that.
  void _updatePlaybackEvent({bool fresh = false, int? errorIndex}) {
    if (fresh) _refreshPosition();
    _sentPosition = _position;
    _sentBuffered = _bufferedPosition;
    _sentAt = DateTime.now();
    _eventController.add(PlaybackEventMessage(
      processingState: _processingState,
      updateTime: DateTime.now(),
      updatePosition: _position,
      bufferedPosition: _bufferedPosition,
      duration: _duration,
      icyMetadata: null,
      currentIndex: errorIndex ?? _currentIndex,
      androidAudioSessionId: null,
      errorCode: _errorCode,
      errorMessage: _errorMessage,
    ));
  }

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    _checkingPlaybackError?.cancel();
    _logger.finest('load(${request.toMap()})');
    _mediaOpened = false;
    // Riflay: arm this load's seek before opening: duration may arrive while
    // open is still pending. An old source's deferred seek must not survive.
    _setPosition = request.initialPosition;
    _loadCompleter = Completer();
    _currentIndex = request.initialIndex ?? 0;
    _loadingIndex = _currentIndex;
    _initialMediaReady = false;
    _bufferedPosition = Duration.zero;
    _position = Duration.zero;
    _duration = null;
    _processingState = ProcessingStateMessage.loading;
    _errorCode = null;
    _errorMessage = null;
    _updatePlaybackEvent();

    if (request.audioSourceMessage is ConcatenatingAudioSourceMessage) {
      final audioSource =
          request.audioSourceMessage as ConcatenatingAudioSourceMessage;
      final playable = Playlist(
          audioSource.children.map(_convertAudioSourceIntoMediaKit).toList(),
          index: _currentIndex);

      _loadingUri = playable.medias[_loadingIndex].uri;

      await _player.open(playable, play: _playing);
    } else {
      final playable =
          _convertAudioSourceIntoMediaKit(request.audioSourceMessage);
      _loadingUri = playable.uri;
      _logger.finest('playable is ${playable.toString()}');
      await _player.open(playable, play: _playing);
    }
    _mediaOpened = true;

    _updatePlaybackEvent();
    final duration = await _loadCompleter?.future;
    return LoadResponse(duration: duration);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    _playing = true;
    if (_mediaOpened) {
      await _player.play();
    }
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    _playing = false;
    if (_mediaOpened) {
      await _player.pause();
    }
    return PauseResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async {
    // Riflay: the app owns the volume (see JustAudioMediaKit.volumeOverride).
    if (secondary) return SetVolumeResponse();
    final override = JustAudioMediaKit.volumeOverride;
    if (override != null) {
      await override(_player);
      _dataController.add(PlayerDataMessage(volume: request.volume));
      return SetVolumeResponse();
    }
    return _player
        .setVolume(request.volume * 100.0)
        .then((value) => SetVolumeResponse());
  }

  // Riflay: just_audio sends this on Android; mpv's audio output picks its
  // own stream type, and audio focus is handled by just_audio in Dart.
  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
      SetAndroidAudioAttributesRequest request) async {
    return SetAndroidAudioAttributesResponse();
  }

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) {
    return _player.setRate(request.speed).then((_) => SetSpeedResponse());
  }

  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) =>
      _player.setPitch(request.pitch).then((_) => SetPitchResponse());

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async {
    await _player.setPlaylistMode(_loopModeToPlaylistMode(request.loopMode));
    return SetLoopModeResponse();
  }

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
      SetShuffleModeRequest request) async {
    bool shuffling = request.shuffleMode != ShuffleModeMessage.none;
    await _player.setShuffle(shuffling);

    _dataController.add(PlayerDataMessage(
        shuffleMode:
            shuffling ? ShuffleModeMessage.all : ShuffleModeMessage.none));
    return SetShuffleModeResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    _checkingPlaybackError?.cancel();
    // Riflay: a user-selected occurrence supersedes an unfinished initial open.
    _loadingUri = null;
    _logger.finest('seek(${request.toMap()})');
    final jumped = request.index != null;
    if (request.index != null) {
      await _player.jump(request.index!);
      if (!_playing) await _player.pause();
    }

    final position = request.position;
    if (position != null) {
      _position = position;

      final start = _currentMedia?.start;
      var nativePosition = position;
      if (start != null) nativePosition += start;
      // Riflay: after a jump the new file isn't open yet (state.duration is
      // still the old song's), so mpv rejects a seek. A new song starts at its
      // beginning anyway; any other position waits for the new duration.
      if (jumped && nativePosition == Duration.zero) {
        _setPosition = null;
      } else if (!jumped && _player.state.duration.inSeconds > 0) {
        // Riflay: do not let an old deferred seek overwrite this explicit one.
        _setPosition = null;
        await _player.seek(nativePosition);
      } else {
        _setPosition = nativePosition;
      }
    } else {
      _position = Duration.zero;
    }

    // reset position on seek
    _updatePlaybackEvent();
    return SeekResponse();
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
      ConcatenatingInsertAllRequest request) async {
    // _logger.fine('concatenatingInsertAll(${request.toMap()})');
    for (final (i, source) in request.children.indexed) {
      await _player.add(_convertAudioSourceIntoMediaKit(source));

      final length = _player.state.playlist.medias.length;

      if (length == 0 || length == 1) continue;

      // Riflay: the new item is the last one (length - 1; moving "length"
      // made mpv refuse every insert), and each following child goes after
      // the previous one so the inserted songs keep their order.
      final target = request.index + i;
      if (target < (length - 1) && target >= 0) {
        await _player.move(length - 1, target);
      }
    }

    return ConcatenatingInsertAllResponse();
  }

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
      ConcatenatingRemoveRangeRequest request) async {
    for (var i = request.startIndex; i < request.endIndex; i++) {
      await _player.remove(request.startIndex);
    }

    return ConcatenatingRemoveRangeResponse();
  }

  @override
  Future<ConcatenatingMoveResponse> concatenatingMove(
      ConcatenatingMoveRequest request) async {
    // Riflay: wait for the native index as well as the playlist-move command,
    // preserving the playing occurrence and clock through intermediate events.
    final media = _currentMedia;
    final from = request.currentIndex, to = request.newIndex;
    int movedIndex(int value) => value == from ? to
        : from < value && to >= value ? value - 1
        : from > value && to <= value ? value + 1
        : value;
    final index = movedIndex(_currentIndex);
    final settled = Completer<void>();
    final sub = _player.stream.playlist.listen((playlist) {
      if (!settled.isCompleted && index < playlist.medias.length && playlist.index == index &&
          playlist.medias[index].extras?['riflaySourceId'] == media?.extras?['riflaySourceId']) {
        settled.complete();
      }
    });
    _movingMedia = media;
    _movingIndex = index;
    _loadingIndex = movedIndex(_loadingIndex);
    try {
      await _player.move(
            request.currentIndex,
            // not sure why, but apparently there's an underlying difference between just_audio's move implementation
            // and media_kit, so let's fix it
            request.currentIndex > request.newIndex
                ? request.newIndex
                : request.newIndex + 1);
      await settled.future.timeout(const Duration(seconds: 2));
      _currentIndex = index;
    } finally {
      await sub.cancel();
      _movingMedia = null;
      _movingIndex = null;
    }
    // Riflay: with the position as it is now: the last one read is up to a second old, and the song would jump back.
    _updatePlaybackEvent(fresh: _player.state.playing);
    return ConcatenatingMoveResponse();
  }

  /// Release the resources used by this player.
  Future<void> release() async {
    _logger.info('releasing player resources');
    _mediaOpened = false;
    // Before mpv goes: reading its position afterwards would touch a freed handle.
    _readsPosition = false;
    _drift?.cancel();
    _drift = null;
    _checkingPlaybackError?.cancel();
    await _player.dispose();
    // cancel all stream subscriptions
    for (final StreamSubscription subscription in _streamSubscriptions) {
      unawaited(subscription.cancel());
    }
    _streamSubscriptions.clear();
  }

  /// Converts an [AudioSourceMessage] into a [Media] for playback
  // Riflay: just_audio serves StreamAudioSource playlists from this local path.
  static bool _isStreamProxy(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    return uri != null &&
        const {'127.0.0.1', 'localhost', '::1', '[::1]'}.contains(uri.host) &&
        uri.path.startsWith('/id/');
  }

  Media _convertAudioSourceIntoMediaKit(AudioSourceMessage audioSource) {
    switch (audioSource) {
      case final UriAudioSourceMessage uriSource:
        // Riflay: stable identity survives a playlist move, even with duplicate URLs.
        // Riflay: the song (the source's tag) rides along, so the audio engine can tell which one mpv opens.
        return Media(uriSource.uri, httpHeaders: audioSource.headers,
            extras: {'riflaySourceId': audioSource.id, 'riflayTag': uriSource.tag});

      // removed because it doesn't seem to be actually working.
      // Related media-kit issue: https://github.com/media-kit/media-kit/issues/28
      // case final SilenceAudioSourceMessage silenceSource:
      //   // from https://github.com/bleonard252/just_audio_mpv/blob/main/lib/src/mpv_player.dart#L137
      //   return Media(
      //     'av://lavfi:anullsrc=d=${silenceSource.duration.inMilliseconds}ms',
      //     extras: {'overrideDuration': silenceSource.duration},
      //   );

      case final ClippingAudioSourceMessage clippingSource:
        return Media(clippingSource.child.uri,
            start: clippingSource.start, end: clippingSource.end,
            extras: {'riflaySourceId': audioSource.id});

      default:
        throw UnsupportedError(
            '${audioSource.runtimeType} is currently not supported');
    }
  }
}
