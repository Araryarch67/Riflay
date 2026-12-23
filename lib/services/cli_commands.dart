import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:riflay_cli/protocol.dart';

import '../models/track.dart';
import '../platform/features.dart';
import 'listen_together/listen_together.dart';
import 'lyrics.dart';
import 'lyrics_translation.dart';
import 'metadata.dart';
import 'play_history.dart';
import 'player_controller.dart';

/// Commands use the same controller as the UI, including casting and saved preferences.
class CliCommands {
  CliCommands(this.player, {PlayHistory? history}) : history = history ?? PlayHistory.instance {
    _errors = player.errors.listen((message) => _lastError = message);
  }
  final PlayerController player;
  final PlayHistory history;
  late final StreamSubscription<String> _errors;
  final _found = <String, Track>{};
  String? _lastError;
  Future<void> _tail = Future.value();

  Future<void> close() => _errors.cancel();

  Map<String, Object?> status() => {
    'playing': player.showsPlaying,
    'buffering': player.isBuffering,
    'track': player.currentTrack?.toJson(),
    'positionMs': player.position.inMilliseconds,
    'durationMs': player.duration?.inMilliseconds,
    'volume': (player.volume * 100).round(),
    'canSetVolume': player.canSetVolume,
    'shuffle': player.shuffle,
    'repeat': player.loopMode.name,
    'autoplay': player.autoplay,
    'discord': player.discordEnabled,
    'queueLength': player.queue.length,
    'hasNext': player.hasNext,
    'hasPrevious': player.hasPrevious,
    'casting': player.casting,
    'lastError': _lastError,
  };

  /// What the queue is now, as a number that changes when it does: a live client reads the queue again then.
  int _queueRevision() => Object.hash(player.queueIndex, Object.hashAll(player.queue.map((t) => t.id)));

  /// `subscribe`: a status event at once and after each change (a burst of changes is one event), and every five
  /// seconds besides, so a client counting the position on its own clock stays in step and finds a dead connection.
  /// No position ticks: the client counts on from "at". With levels on, the visualizer's levels (0-100 per band) about
  /// 20 times a second while a song plays, and only then: the meter runs only while someone shows it.
  Stream<Object?> subscribe(Map<String, Object> params) {
    late final StreamController<Object?> out;
    Timer? soon, beat, meter;
    VoidCallback? lease;
    void send() => out.add({
      'type': 'status',
      ...status(),
      'at': DateTime.now().millisecondsSinceEpoch,
      'queueRevision': _queueRevision(),
    });
    void changed() => soon ??= Timer(const Duration(milliseconds: 80), () {
      soon = null;
      send();
    });
    out = StreamController<Object?>(
      onListen: () {
        send();
        player.addListener(changed);
        beat = Timer.periodic(const Duration(seconds: 5), (_) => send());
        if (params['levels'] == 'on') {
          lease = player.audio.watchVisualizer(own: true);
          meter = Timer.periodic(const Duration(milliseconds: 50), (_) {
            if (!player.showsPlaying) return;
            out.add({
              'type': 'levels',
              'v': [for (final v in player.audio.visualizerLevels.value) (v * 100).round()],
            });
          });
        }
      },
      onCancel: () {
        player.removeListener(changed);
        soon?.cancel();
        beat?.cancel();
        meter?.cancel();
        lease?.call();
      },
    );
    return out.stream;
  }

  /// The current track's cover, center-cropped square, [size] pixels a side, as RGB.
  Future<Map<String, Object?>> _cover(int size) async {
    final track = player.currentTrack;
    if (track == null) throw const CliException('empty_queue', 'There is no current track.');
    final bytes = Metadata.cachedThumbnail(track) ?? await Metadata.thumbnail(track);
    if (bytes == null) return {'trackId': track.id, 'size': 0, 'rgb': ''};
    final codec = await ui.instantiateImageCodec(bytes);
    final source = (await codec.getNextFrame()).image;
    codec.dispose();
    // Square from the middle (a video's 16:9 picture too), drawn at [size].
    final side = source.width < source.height ? source.width : source.height;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      source,
      ui.Rect.fromLTWH((source.width - side) / 2, (source.height - side) / 2, side.toDouble(), side.toDouble()),
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    picture.dispose();
    source.dispose();
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (rgba == null) return {'trackId': track.id, 'size': 0, 'rgb': ''};
    final rgb = Uint8List(size * size * 3);
    for (var i = 0, j = 0; i < rgb.length; i += 3, j += 4) {
      rgb[i] = rgba.getUint8(j);
      rgb[i + 1] = rgba.getUint8(j + 1);
      rgb[i + 2] = rgba.getUint8(j + 2);
    }
    return {'trackId': track.id, 'size': size, 'rgb': base64Encode(rgb)};
  }

  Future<Object?> execute(String command, Map<String, Object> params) {
    // Reads stay responsive during a remote search; mutations keep their order.
    if (!cliCommands[command]!.mutates) return _execute(command, params);
    final result = _tail.then((_) => _execute(command, params));
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Map<String, Object?> _page(List<Object?> items, Map<String, Object> params) {
    final offset = params['offset'] as int;
    final limit = params['limit'] as int;
    return {'items': items.skip(offset).take(limit).toList(), 'total': items.length, 'offset': offset, 'limit': limit};
  }

  /// Keeps a returned remote track playable by id for later calls, bounded per app session.
  void _remember(Track track) {
    _found.remove(track.id);
    _found[track.id] = track;
    if (_found.length > 1000) _found.remove(_found.keys.first);
  }

  Map<String, Object?> _sleep() {
    final timer = player.sleep;
    return {
      'mode': timer.mode.name,
      'remainingMs': timer.remaining?.inMilliseconds,
      'endsAt': timer.deadline?.toIso8601String(),
      'songsLeft': timer.songsLeft,
    };
  }

  List<Map<String, dynamic>> _tracks(List<Track> tracks) => tracks.map((t) => t.toJson()).toList();

  Track _track(String id) {
    for (final track in [
      ...player.library,
      ...player.queue,
      for (final playlist in player.playlists) ...playlist.tracks,
    ]) {
      if (track.id == id) return track;
    }
    final cached = _found.remove(id);
    if (cached != null) {
      _found[id] = cached;
      return cached;
    }
    throw const CliException(
      'track_not_found',
      'Unknown track id. Search again or use an id from library, queue or playlist.',
    );
  }

  UserPlaylist _playlist(String id) {
    for (final playlist in player.playlists) {
      if (playlist.id == id) return playlist;
    }
    throw const CliException('playlist_not_found', 'Unknown local playlist id. Run playlists first.');
  }

  Track _queueTrack(int index) {
    final queue = player.queue;
    if (index >= queue.length) {
      throw const CliException('index_out_of_range', 'Queue index is out of range. Read queue again.');
    }
    return queue[index];
  }

  void _start(Future<void> Function() action) {
    // just_audio's play Future completes only after playback stops.
    _lastError = null;
    unawaited(
      Future.sync(action).catchError((Object _) {
        _lastError = 'Playback could not start. Check the track in Riflay.';
      }),
    );
  }

  Future<Object?> _execute(String command, Map<String, Object> params) async {
    if (cliCommands[command]!.mutates && ListenTogether.of(player).role == ListenRole.guest) {
      throw const CliException(
        'room_controlled',
        'Leave the Listen together guest session before controlling playback through CLI.',
      );
    }
    switch (command) {
      case 'status':
        return status();
      case 'lyrics':
        final track = player.currentTrack;
        if (track == null) throw const CliException('empty_queue', 'There is no current track.');
        final found = await LyricsService.forTrack(track);
        return {
          'trackId': track.id,
          'synced': found.synced,
          'instrumental': found.instrumental,
          'source': found.source,
          'lines': [
            for (final line in found.lines)
              {
                'ms': line.time.inMilliseconds,
                'text': line.text,
                // Where the source times each word.
                if (line.words.isNotEmpty)
                  'words': [
                    for (final w in line.words) [w.start.inMilliseconds, w.end.inMilliseconds, w.text],
                  ],
              },
          ],
          'plain': found.synced ? null : found.plain,
        };
      case 'lyrics.extras':
        final track = player.currentTrack;
        if (track == null) throw const CliException('empty_queue', 'There is no current track.');
        final found = await LyricsService.forTrack(track);
        final texts = found.synced ? [for (final line in found.lines) line.text] : (found.plain ?? '').split('\n');
        try {
          final extras = await LyricsTranslation.of(texts, to: params['to'] as String?);
          return {
            'trackId': track.id,
            'to': params['to'] ?? LyricsTranslation.targetLanguage,
            'lines': [
              for (final e in extras) {'romanized': e.romanized, 'translation': e.translation},
            ],
          };
        } catch (_) {
          throw const CliException('unavailable', 'Translation could not be reached.');
        }
      case 'cover':
        return _cover(params['size'] as int);
      case 'library':
        return _page(_tracks(player.library), params);
      case 'search':
        final query = params['query'] as String;
        final source = params['source'] as String;
        if (source == 'soundcloud' && !Features.soundcloud) {
          throw const CliException('unavailable', 'SoundCloud is disabled in this build.');
        }
        final tracks = switch (source) {
          'youtube' => await player.searchYoutube(query),
          'soundcloud' => await player.searchSoundcloud(query),
          _ => player.search(query),
        };
        tracks.forEach(_remember);
        return {..._page(_tracks(tracks), params), 'source': source, 'query': query};
      case 'queue':
        final queue = player.queue;
        return _page([
          for (var i = 0; i < queue.length; i++)
            {'index': i, 'current': i == player.queueIndex, 'track': queue[i].toJson()},
        ], params);
      case 'playlists':
        return _page([
          for (final playlist in player.playlists)
            {'id': playlist.id, 'name': playlist.name, 'trackCount': playlist.tracks.length},
        ], params);
      case 'playlist.show':
        final playlist = _playlist(params['id'] as String);
        return {..._page(_tracks(playlist.tracks), params), 'id': playlist.id, 'name': playlist.name};
      case 'play':
        if (params['id'] case final String id) {
          final track = _track(id);
          _lastError = null;
          await player.playList([track], 0, from: 'riflay-cli');
        } else {
          if (!player.hasQueue) throw const CliException('empty_queue', 'The queue is empty. Use play ID first.');
          _start(player.play);
        }
        return {'accepted': true, 'status': status()};
      case 'toggle':
        if (!player.canPlay) throw const CliException('empty_queue', 'There is nothing to play. Use play ID first.');
        if (player.showsPlaying) {
          await player.pause();
        } else if (player.hasQueue) {
          _start(player.play);
        } else {
          _lastError = null;
          await player.playList(player.library, 0, from: 'riflay-cli');
        }
        return {'accepted': true, 'status': status()};
      case 'pause':
        await player.pause();
      case 'stop' || 'queue.clear':
        if (player.casting) {
          throw const CliException('casting_active', 'Stop casting in Riflay before clearing the queue.');
        }
        await player.closePlayer();
      case 'next':
        if (!player.hasNext) throw const CliException('end_of_queue', 'There is no next track.');
        await player.next();
      case 'previous':
        if (!player.hasQueue) throw const CliException('empty_queue', 'The queue is empty.');
        await player.previous();
      case 'seek':
        if (player.currentTrack == null) throw const CliException('empty_queue', 'There is no current track.');
        final position = Duration(milliseconds: ((params['seconds'] as num) * 1000).round());
        if (player.duration case final duration? when position > duration) {
          throw const CliException('invalid_arguments', 'Position exceeds the track duration.');
        }
        await player.seek(position);
      case 'volume':
        if (params['value'] case final num value) {
          if (!player.canSetVolume) {
            throw const CliException('unavailable', 'This output does not support volume control.');
          }
          await player.setVolume(value / 100);
        }
      case 'shuffle':
        if (!player.hasQueue) throw const CliException('empty_queue', 'The queue is empty.');
        if (player.shuffle != (params['mode'] == 'on')) await player.toggleShuffle();
      case 'repeat':
        while (player.loopMode.name != params['mode']) {
          await player.cycleLoopMode();
        }
      case 'autoplay':
        await player.setAutoplay(params['mode'] == 'on');
      case 'discord':
        await player.setDiscordEnabled(params['mode'] == 'on');
      case 'radio':
        final seed = params['id'] is String ? _track(params['id'] as String) : player.currentTrack;
        if (seed == null) throw const CliException('empty_queue', 'There is no current track.');
        _lastError = null;
        if (await player.startRadio(seed) == null) {
          throw const CliException('unavailable', 'No similar songs were found.');
        }
        return {'accepted': true, 'status': status()};
      case 'queue.add' || 'queue.next':
        // Every id is checked before the queue changes, so one bad id adds nothing.
        final tracks = (params['id'] as List<String>).map(_track).toList();
        if (command == 'queue.next') {
          await player.playNext(tracks);
        } else {
          await player.addToQueue(tracks);
        }
      case 'queue.remove':
        final index = params['index'] as int;
        _queueTrack(index);
        await player.removeQueueIndex(index);
      case 'queue.play':
        final index = params['index'] as int;
        _queueTrack(index);
        _lastError = null;
        await player.playQueueIndex(index);
        return {'accepted': true, 'status': status()};
      case 'playlist.play':
        final playlist = _playlist(params['id'] as String);
        if (playlist.tracks.isEmpty) throw const CliException('empty_playlist', 'The playlist is empty.');
        _lastError = null;
        await player.playList(playlist.tracks, 0, from: playlist.name);
        return {'accepted': true, 'status': status()};
      case 'playlist.create':
        final playlist = player.createPlaylist((params['name'] as String).trim());
        return {'id': playlist.id, 'name': playlist.name, 'trackCount': 0};
      case 'playlist.add':
        final playlist = _playlist(params['id'] as String);
        final added = player.addToPlaylist(playlist.id, (params['track'] as List<String>).map(_track).toList());
        return {
          'id': playlist.id,
          'name': playlist.name,
          'added': added,
          'trackCount': _playlist(playlist.id).tracks.length,
        };
      case 'playlist.remove':
        final playlist = _playlist(params['id'] as String);
        final ids = (params['track'] as List<String>).toSet();
        final removed = player.removePlaylistTracks(playlist.id, [
          for (final track in playlist.tracks)
            if (ids.contains(track.id)) track,
        ]);
        return {
          'id': playlist.id,
          'name': playlist.name,
          'removed': removed.length,
          'trackCount': _playlist(playlist.id).tracks.length,
        };
      case 'playlist.delete':
        final playlist = _playlist(params['id'] as String);
        player.deletePlaylist(playlist.id);
        return {'id': playlist.id, 'name': playlist.name, 'deleted': true};
      case 'history':
        final songs = history.songs.toList();
        final recent = params['sort'] == 'recent';
        songs.sort((a, b) => recent || a.$2 == b.$2 ? b.$3.compareTo(a.$3) : b.$2.compareTo(a.$2));
        final offset = params['offset'] as int, limit = params['limit'] as int;
        return {
          'enabled': history.enabled,
          'sort': params['sort'],
          'items': [
            for (final (song, plays, last) in songs.skip(offset).take(limit))
              () {
                final track = song.toTrack();
                // A song brought in from Last.fm or ListenBrainz has nothing here to play; it still shows taste.
                if (!song.imported) _remember(track);
                return {
                  'track': track.toJson(),
                  'plays': plays,
                  'lastPlayedAt': DateTime.fromMillisecondsSinceEpoch(last * 1000).toIso8601String(),
                  'playable': !song.imported,
                };
              }(),
          ],
          'total': songs.length,
          'offset': offset,
          'limit': limit,
        };
      case 'sleep':
        final minutes = params['minutes'] as num?;
        final songs = params['songs'] as int?;
        if (minutes != null && songs != null) {
          throw const CliException('invalid_arguments', 'Give minutes or songs, not both.');
        }
        if (songs != null) {
          if (player.currentTrack == null) throw const CliException('empty_queue', 'There is no current track.');
          player.sleep.startEndOfSong(songs);
        } else if (minutes == 0) {
          player.sleep.cancel();
        } else if (minutes != null) {
          player.sleep.start(Duration(milliseconds: (minutes * 60000).round()));
        }
        return _sleep();
      default:
        throw const CliException('unknown_command', 'Unknown CLI command.');
    }
    return status();
  }
}
