import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';
import '../platform/host.dart';
import 'airplay.dart';
import 'dlna.dart';
import 'ffmpeg.dart';
import 'pcm_decoder.dart';
import 'language.dart';

/// One song to play on a renderer.
class CastItem {
  const CastItem({
    required this.key,
    required this.media,
    required this.title,
    this.artist,
    this.album,
    this.duration,
    this.art,
    this.track,
  });

  /// The song itself, for a receiver that plays it on its own ([CastReceiver]) rather than from [media].
  final Track? track;

  /// Identifies the song (the track id).
  final String key;

  /// What to serve when playing from [from]: only media that can't be
  /// byte-seeked ([CastTranscode]) is asked for anything but zero.
  final CastMedia Function(Duration from) media;
  final String title;
  final String? artist;
  final String? album;
  final Duration? duration;

  /// The cover, fetched when the song is sent (renderers can't read our tags).
  final Future<Uint8List?> Function()? art;
}

/// A TV or speaker music can be sent to.
sealed class CastTarget {
  const CastTarget();
  String get id;
  String get name;
  bool get hasVolume;

  @override
  bool operator ==(Object other) => other is CastTarget && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A DLNA / UPnP renderer (TVs, receivers, many speakers).
class DlnaTarget extends CastTarget {
  const DlnaTarget(this.renderer);
  final DlnaRenderer renderer;

  @override
  String get id => 'dlna:${renderer.id}';
  @override
  String get name => renderer.name;
  @override
  bool get hasVolume => renderer.hasVolume;
}

/// A classic AirPlay speaker.
class AirPlayTarget extends CastTarget {
  const AirPlayTarget(this.device);
  final AirPlayDevice device;

  @override
  String get id => 'airplay:${device.id}';
  @override
  String get name => device.name;
  @override
  bool get hasVolume => true;
}

/// A device that plays the song itself and reports back, rather than playing what this app serves: another
/// Riflay over Riflay Connect. [open] is given what to call when its state moves, the song ends, a song fails
/// (`onError`, it stays connected) or the device is gone (`onLost`).
abstract class CastReceiver {
  String get id;
  String get name;
  bool get playing;
  bool get loading;
  Duration get position;
  Duration? get duration;

  /// 0-100, null until known.
  int? get volume;

  Future<void> open({
    required VoidCallback onChanged,
    required VoidCallback onEnded,
    required void Function(String message) onError,
    required void Function(String message) onLost,
  });
  Future<void> load(CastItem item, {Duration from = Duration.zero, bool play = true});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> setVolume(int volume);

  /// [stop]: the music over there stops too.
  Future<void> close({bool stop = true});
}

class ReceiverTarget extends CastTarget {
  const ReceiverTarget(this.receiver);
  final CastReceiver receiver;

  @override
  String get id => 'receiver:${receiver.id}';
  @override
  String get name => receiver.name;
  @override
  bool get hasVolume => true;
}

/// Which devices play together as one destination. Pure, so it is testable
/// without a network.
abstract final class CastGroup {
  /// [group] with [t] added at the end, or removed if it was in. The first
  /// device is the one whose position and end of song the app follows.
  static List<CastTarget> toggle(List<CastTarget> group, CastTarget t) =>
      group.contains(t) ? [...group.where((g) => g != t)] : [...group, t];

  /// Whether both name the same devices, whatever the order.
  static bool same(Iterable<CastTarget> a, Iterable<CastTarget> b) {
    final x = a.toSet(), y = b.toSet();
    return x.length == y.length && x.containsAll(y);
  }
}

/// Plays songs on a TV or speaker and follows what it does.
///
/// DLNA renderers play on their own and send no events we could rely on, so
/// it asks every second (position, pause from the TV's remote, the end of a
/// song). AirPlay speakers are fed by this app ([AirPlaySession]), which
/// knows all that itself.
class Cast extends ChangeNotifier {
  Cast({
    required this.onEnded,
    required this.onError,
    this.pollEvery = const Duration(seconds: 1),
    this.airPlay = _never,
  });

  static bool _never() => false;

  /// Whether AirPlay can be offered (it needs a decoder: see [canConvert]).
  final bool Function() airPlay;

  /// Whether this device can decode audio for AirPlay and for TVs that don't
  /// play a format: libmpv where it can write to a pipe, else the `ffmpeg`
  /// command (found or fetched on first use).
  static bool get canConvert => MpvPcm.supported || Ffmpeg.available;

  /// The song played to its end on the renderer.
  final VoidCallback onEnded;

  /// Something went wrong, in words for the user.
  final void Function(String message) onError;

  final Duration pollEvery;

  List<CastTarget> _devices = const [];
  List<CastTarget> get devices => _devices;

  bool _searching = false;
  bool get searching => _searching;

  final _searches = <StreamSubscription<CastTarget>>[];

  /// Looks for TVs and speakers on the network (DLNA and AirPlay) for a few
  /// seconds. Devices found by an earlier search stay listed.
  Future<void> search() async {
    if (_searching) return;
    _searching = true;
    notifyListeners();
    final sources = <Stream<CastTarget>>[
      Dlna.discover().map(DlnaTarget.new),
      if (airPlay()) AirPlay.discover().where((d) => d.usable).map(AirPlayTarget.new),
    ];
    Future<void> follow(Stream<CastTarget> source) {
      final done = Completer<void>();
      _searches.add(
        source.listen(
          (t) {
            _devices = [..._devices.where((d) => d != t), t]..sort((a, b) => a.name.compareTo(b.name));
            notifyListeners();
          },
          onDone: done.complete,
          onError: (Object e) => debugPrint('Device search: $e'),
        ),
      );
      return done.future;
    }

    await _MulticastLock.acquire();
    try {
      await Future.wait(sources.map(follow));
    } finally {
      await _MulticastLock.release();
    }
    _searches.clear();
    _searching = false;
    notifyListeners();
  }

  final CastServer _server = CastServer();
  DlnaControl? _control;
  InternetAddress? _host;
  Timer? _poll;

  AirPlaySession? _airplay;
  CastReceiver? _receiver;

  CastTarget? get target => switch ((_control, _airplay, _receiver)) {
    (final c?, _, _) => DlnaTarget(c.renderer),
    (_, final a?, _) => AirPlayTarget(a.device),
    (_, _, final r?) => ReceiverTarget(r),
    _ => null,
  };
  bool get active => _control != null || _airplay != null || _receiver != null;

  // Multiroom: every device after the first is its own single-device [Cast]
  // that is sent the same song and the same commands. Only the first one's
  // position, pause and end of song are followed.
  //
  // shortcut: no clock sync. Each device buffers and starts on its own, and
  // DLNA TVs and AirPlay speakers differ by tens to hundreds of ms (more over
  // Wi-Fi), so rooms can echo. Upgrade when the cast layer has a shared start
  // time (e.g. a delay per device, measured or set by the user).
  final _followers = <Cast>[];

  /// Everything the song is sent to, the first being the one followed.
  List<CastTarget> get group => [?target, for (final f in _followers) ?f.target];

  /// Sends to all of [devices] at once. Throws like [connect] when the first
  /// can't be reached; one of the others failing is only reported with
  /// [onError] and the rest carry on.
  Future<void> connectGroup(List<CastTarget> devices) async {
    if (devices.isEmpty || CastGroup.same(group, devices)) return;
    await disconnect();
    await connect(devices.first);
    for (final d in devices.skip(1)) {
      late final Cast f;
      f = Cast(
        onEnded: () {},
        pollEvery: pollEvery,
        airPlay: airPlay,
        onError: (m) {
          _followers.remove(f);
          notifyListeners();
          onError(m);
        },
      );
      try {
        await f.connect(d);
        _followers.add(f);
      } catch (e) {
        f.dispose();
        onError(tr.couldntReachDevice(d.name));
      }
    }
    notifyListeners();
  }

  void _others(Future<void> Function(Cast f) action) {
    for (final f in _followers) {
      action(f).ignore();
    }
  }

  /// Starts sending to [device]. Throws [DlnaException] (or a network
  /// error) when it can't be reached.
  Future<void> connect(CastTarget device, {DlnaControl? control}) async {
    if (target == device) return;
    await disconnect(stopRenderer: true);
    switch (device) {
      case DlnaTarget(:final renderer):
        await _connectDlna(renderer, control);
      case AirPlayTarget(device: final speaker):
        late final AirPlaySession session;
        session = AirPlaySession(
          speaker,
          onEnded: () {
            notifyListeners();
            onEnded();
          },
          onError: (message) {
            if (_airplay != session) return;
            _airplay = null;
            _item = null;
            notifyListeners();
            onError(message);
          },
        );
        try {
          await session.connect();
        } catch (e) {
          await session.close();
          throw DlnaException('Can\'t reach ${speaker.name}');
        }
        _airplay = session;
        _volume = 60;
        session.setVolume(0.6).ignore();
        notifyListeners();
      case ReceiverTarget(:final receiver):
        await receiver.open(
          onChanged: () {
            if (_receiver != receiver) return;
            _volume = receiver.volume;
            notifyListeners();
          },
          onEnded: () {
            if (_receiver != receiver) return;
            notifyListeners();
            onEnded();
          },
          onError: (message) {
            if (_receiver == receiver) onError(message);
          },
          onLost: (message) {
            if (_receiver != receiver) return;
            _receiver = null;
            _item = null;
            notifyListeners();
            onError(message);
          },
        );
        _receiver = receiver;
        _volume = receiver.volume;
        notifyListeners();
    }
  }

  Future<void> _connectDlna(DlnaRenderer renderer, DlnaControl? control) async {
    final c = control ?? DlnaControl(renderer);
    try {
      _host = await CastServer.addressFor(renderer);
    } catch (e) {
      c.close();
      throw DlnaException('Can\'t reach ${renderer.name}');
    }
    _control = c;
    _failures = 0;
    _volume = null;
    if (renderer.hasVolume) {
      c.volume().then((v) {
        _volume = v;
        notifyListeners();
      }, onError: (Object _) {}).ignore();
    }
    _poll?.cancel();
    _poll = Timer.periodic(pollEvery, (_) => _refresh());
    notifyListeners();
  }

  /// Back to this device; [stopRenderer] also stops the music over there.
  Future<void> disconnect({bool stopRenderer = true}) async {
    final others = [..._followers];
    _followers.clear();
    await Future.wait([for (final f in others) f.disconnect(stopRenderer: stopRenderer).whenComplete(f.dispose)]);
    if (_receiver case final r?) {
      _receiver = null;
      _item = null;
      notifyListeners();
      await r.close(stop: stopRenderer);
      return;
    }
    if (_airplay case final a?) {
      _airplay = null;
      _item = null;
      notifyListeners();
      await a.close();
      return;
    }
    final c = _control;
    if (c == null) return;
    _poll?.cancel();
    _poll = null;
    _control = null;
    _item = null;
    _playing = false;
    _loading = false;
    notifyListeners();
    if (stopRenderer) {
      try {
        await c.stop();
      } catch (_) {}
    }
    c.close();
    await _server.close();
  }

  CastItem? _item;

  /// The song on the renderer.
  String? get loadedKey => _item?.key;

  /// Where the served media starts in the song (non-seekable media is
  /// restarted from the seek point, and the renderer counts from there).
  Duration _offset = Duration.zero;
  bool _seekable = true;

  Duration _pos = Duration.zero;
  DateTime _posAt = DateTime.now();
  bool _playing = false;
  bool _loading = false;
  Duration? _duration;
  int? _volume;

  /// Set once the renderer has been seen playing the current song, so a
  /// STOPPED before that (while it's still loading) isn't taken as the end.
  bool _started = false;

  bool get playing => _receiver?.playing ?? _airplay?.playing ?? _playing;
  bool get loading => _receiver?.loading ?? (_airplay == null && _loading);
  Duration? get duration => _receiver?.duration ?? _item?.duration ?? _duration;

  /// 0-100, null until the renderer says (or when it has no volume control).
  int? get volume => _volume;

  /// Where the renderer is, moving smoothly between its once-a-second answers.
  Duration get position {
    if (_airplay case final a?) return a.position;
    if (_receiver case final r?) return r.position;
    var p = _offset + _pos;
    if (_playing) p += DateTime.now().difference(_posAt);
    final d = duration;
    return d != null && p > d ? d : p;
  }

  /// [position] [every] so often, only when it moved.
  Stream<Duration> positionTicks({Duration every = const Duration(milliseconds: 33)}) {
    Duration? last;
    return Stream<void>.periodic(every).map((_) => position).where((p) {
      final changed = p != last;
      last = p;
      return changed;
    });
  }

  int _generation = 0;

  /// Sends [item] to the renderer and starts it at [from] if [play].
  Future<void> load(CastItem item, {Duration from = Duration.zero, bool play = true}) async {
    _others((f) => f.load(item, from: from, play: play));
    if (_receiver case final r?) {
      _item = item;
      notifyListeners();
      return r.load(item, from: from, play: play);
    }
    if (_airplay case final a?) {
      _item = item;
      notifyListeners();
      try {
        await a.setMetadata(title: item.title, artist: item.artist, album: item.album);
        await a.load(_airPlaySource(item.media(Duration.zero)), duration: item.duration, from: from, play: play);
      } catch (e) {
        debugPrint('AirPlay load: $e');
        onError(tr.couldntPlayOnDevice(item.title, a.device.name));
      }
      notifyListeners();
      return;
    }
    final c = _control;
    final host = _host;
    if (c == null || host == null) return;
    final generation = ++_generation;
    _item = item;
    _started = false;
    _duration = null;
    _loading = true;
    _playing = play;
    _setPos(Duration.zero);
    var media = item.media(Duration.zero);
    _seekable = media.seekable;
    if (!_seekable && from > Duration.zero) media = item.media(from);
    _offset = _seekable ? Duration.zero : from;
    notifyListeners();
    try {
      final url = await _server.publish(media, host);
      Uri? art;
      try {
        final bytes = await item.art?.call().timeout(const Duration(seconds: 2));
        if (bytes != null && bytes.length > 4) {
          final png = bytes[0] == 0x89 && bytes[1] == 0x50;
          art = await _server.publishArt(bytes, png ? 'image/png' : 'image/jpeg', host);
        }
      } catch (_) {}
      if (generation != _generation) return;
      final didl = DlnaControl.didl(
        url: url,
        mime: media.mime,
        title: item.title,
        artist: item.artist,
        album: item.album,
        art: art,
        duration: _seekable ? item.duration : null,
        seekable: _seekable,
      );
      // Some renderers refuse a new URI while playing.
      try {
        await c.stop();
      } catch (_) {}
      await c.setUri(url, didl);
      if (generation != _generation) return;
      if (play) await c.play();
      if (_seekable && from > Duration.zero) {
        await _seekWhenReady(c, from, generation);
      }
    } catch (e) {
      if (generation != _generation) return;
      _loading = false;
      _playing = false;
      notifyListeners();
      debugPrint('DLNA load: $e');
      onError(tr.couldntPlayOnDevice(item.title, c.renderer.name));
    }
  }

  /// Many renderers only take a seek once they have opened the stream.
  Future<void> _seekWhenReady(DlnaControl c, Duration to, int generation) async {
    for (var i = 0; i < 20 && generation == _generation; i++) {
      try {
        await c.seek(to);
        _setPos(to);
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  /// What AirPlay decodes for [media]: it sends decoded audio.
  static AirPlaySource _airPlaySource(CastMedia media) => switch (media) {
    CastFile(:final path) => AirPlaySource(path: path),
    CastStream(:final source) => AirPlaySource(source: source),
    CastTranscode() => AirPlaySource(
      path: media.source == null ? media.path : null,
      source: media.source,
      start: media.start,
      end: media.end,
    ),
  };

  Future<void> play() async {
    _others((f) => f.play());
    if (_receiver case final r?) return r.play();
    if (_airplay case final a?) {
      await a.play();
      return notifyListeners();
    }
    final c = _control;
    if (c == null || _item == null) return;
    _playing = true;
    _setPos(_pos);
    notifyListeners();
    await _guard(c.play);
  }

  Future<void> pause() async {
    _others((f) => f.pause());
    if (_receiver case final r?) return r.pause();
    if (_airplay case final a?) {
      await a.pause();
      return notifyListeners();
    }
    final c = _control;
    if (c == null) return;
    _setPos(position - _offset);
    _playing = false;
    notifyListeners();
    await _guard(c.pause);
  }

  Future<void> seek(Duration to) async {
    _others((f) => f.seek(to));
    if (_receiver case final r?) return r.seek(to);
    if (_airplay case final a?) {
      await a.seek(to);
      return notifyListeners();
    }
    final c = _control;
    final item = _item;
    if (c == null || item == null) return;
    if (!_seekable) return load(item, from: to, play: _playing);
    _setPos(to);
    notifyListeners();
    await _guard(() => c.seek(to));
  }

  Future<void> setVolume(int volume) async {
    _others((f) => f.setVolume(volume));
    if (_receiver case final r?) {
      _volume = volume.clamp(0, 100);
      notifyListeners();
      return r.setVolume(_volume!);
    }
    if (_airplay case final a?) {
      _volume = volume.clamp(0, 100);
      notifyListeners();
      return a.setVolume(_volume! / 100);
    }
    final c = _control;
    if (c == null || !c.renderer.hasVolume) return;
    _volume = volume.clamp(0, 100);
    notifyListeners();
    await _guard(() => c.setVolume(_volume!));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Cast control: $e');
      onError(tr.deviceDidntRespond(target?.name ?? tr.theDevice));
    }
  }

  void _setPos(Duration p) {
    _pos = p;
    _posAt = DateTime.now();
  }

  int _failures = 0;
  bool _refreshing = false;

  Future<void> _refresh() async {
    final c = _control;
    if (c == null || _refreshing) return;
    _refreshing = true;
    final generation = _generation;
    try {
      final state = await c.transportState();
      final info = await c.positionInfo();
      if (c != _control || generation != _generation) return;
      _failures = 0;
      final wasPlaying = _playing;
      final wasLoading = _loading;
      final oldDuration = _duration;
      // Before this answer: renderers often reset to 0:00 once stopped.
      final last = _offset + _pos;
      final playing = state == 'PLAYING';
      if (playing) _started = true;
      _loading = state == 'TRANSITIONING' || (!_started && _playing && state != 'PAUSED_PLAYBACK');
      if (!_loading) _playing = playing;
      if (info.position case final p?) _setPos(p);
      if (info.duration case final d? when d > Duration.zero) _duration = _offset + d;
      final ended = _started && (state == 'STOPPED' || state == 'NO_MEDIA_PRESENT');
      if (ended) {
        _started = false;
        _playing = false;
        // A stop near the end is the song finishing; earlier, someone pressed
        // Stop on the TV, so just show it stopped.
        final d = duration;
        if (d == null || last >= d - const Duration(seconds: 10)) {
          notifyListeners();
          onEnded();
          return;
        }
      }
      if (_playing != wasPlaying || _loading != wasLoading || _duration != oldDuration) notifyListeners();
    } catch (e) {
      if (c != _control) return;
      // A few seconds of silence: the device is gone (switched off, left the network).
      if (++_failures >= 5) {
        final name = c.renderer.name;
        await disconnect(stopRenderer: false);
        onError(tr.lostConnectionTo(name));
      }
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    for (final f in _followers) {
      f.dispose();
    }
    for (final s in _searches) {
      s.cancel();
    }
    _airplay?.close();
    _receiver?.close(stop: false);
    _poll?.cancel();
    _control?.close();
    _server.close();
    super.dispose();
  }
}

/// Android's Wi-Fi drops multicast packets (mDNS answers) unless an app holds
/// a multicast lock; MainActivity takes and gives it back. Elsewhere this
/// does nothing.
abstract final class _MulticastLock {
  static const _channel = MethodChannel('riflay/multicast');

  static Future<void> acquire() => _call('acquire');

  static Future<void> release() => _call('release');

  static Future<void> _call(String method) async {
    if (!Host.isAndroid) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (e) {
      debugPrint('Multicast lock: $e');
    }
  }
}
