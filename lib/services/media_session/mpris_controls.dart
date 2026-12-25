import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'media_session_service.dart';
import 'mpris_player.dart';

/// Linux' MPRIS: the desktop's media widget, media keys, status bars, lock screens and `playerctl`. Riflay's own,
/// as audio_service's leaves out seeking, the moving position, shuffle, repeat, volume and raising the window.
class MprisControls implements MediaSessionAdapter {
  /// [bus] and [enabled] are for tests; the app uses the session bus, on Linux.
  MprisControls(this._player, {DBusClient? bus, bool? enabled})
    : _givenBus = bus,
      _enabled = enabled ?? (Platform.isLinux && (bus != null || !Platform.environment.containsKey('FLUTTER_TEST')));

  static const busName = 'org.mpris.MediaPlayer2.riflay';

  final MprisPlayer _player;
  final DBusClient? _givenBus;
  final bool _enabled;
  DBusClient? _bus;
  MprisObject? _object;

  @override
  String get name => 'mpris';

  @override
  Future<bool> attach(void Function(MediaCommand) onCommand) async {
    if (!_enabled) return false;
    final bus = _bus = _givenBus ?? DBusClient.session();
    final object = _object = MprisObject(_player, onCommand);
    try {
      await bus.registerObject(object);
      // A second Riflay gets a name of its own, as MPRIS asks.
      final got = await bus.requestName(busName, flags: {DBusRequestNameFlag.doNotQueue});
      if (got != DBusRequestNameReply.primaryOwner && got != DBusRequestNameReply.alreadyOwner) {
        await bus.requestName('$busName.instance$pid', flags: {DBusRequestNameFlag.doNotQueue});
      }
    } catch (e) {
      debugPrint('MPRIS unavailable: $e');
      await detach();
      return false;
    }
    _player.changes.addListener(object.tell);
    return true;
  }

  @override
  Future<void> update(MediaSessionState state) async => _object?.show(state);

  @override
  Future<void> detach() async {
    final bus = _bus, object = _object;
    _bus = null;
    _object = null;
    if (object != null) _player.changes.removeListener(object.tell);
    if (bus == null) return;
    if (_givenBus == null) {
      await bus.close();
    } else if (object != null) {
      await bus.releaseName(busName);
      await bus.unregisterObject(object);
    }
  }
}

/// The object media widgets talk to. Every property is read from the player when asked, so none can go stale.
@visibleForTesting
class MprisObject extends DBusObject {
  MprisObject(this._player, this._send) : super(DBusObjectPath('/org/mpris/MediaPlayer2')) {
    _told = _playerProperties();
  }

  static const _root = 'org.mpris.MediaPlayer2', _playerInterface = 'org.mpris.MediaPlayer2.Player';
  static const _writable = {'LoopStatus', 'Shuffle', 'Volume', 'Rate'};

  final MprisPlayer _player;
  final void Function(MediaCommand) _send;
  MediaSessionState _state = MediaSessionState.empty;
  late Map<String, DBusValue> _told;

  /// Where the song was when last told, and since when: a widget counts on from there by itself.
  Duration _toldAt = Duration.zero;
  final _since = Stopwatch()..start();

  /// Where the last seek went, until the player is surely there: quick presses of "10 s on" add up.
  (Duration, Stopwatch)? _seeking;

  void show(MediaSessionState s) {
    // Between two queues there is no song for a moment: the last one stays, so widgets don't close and open again.
    if (s.track == null && _state.track != null && (s.playing || s.processing == MediaProcessing.loading)) {
      s = s.copyWith(track: _state.track);
    }
    final before = _state;
    final expected = _toldAt + (before.playing ? _since.elapsed * _player.rate : Duration.zero);
    _state = s;
    if (before.track?.id != s.track?.id) _seeking = null;
    tell();
    final jumped =
        before.track?.id == s.track?.id &&
        s.track != null &&
        (s.position - expected).abs() > const Duration(milliseconds: 750);
    _toldAt = s.position;
    _since.reset();
    if (jumped) {
      emitSignal(_playerInterface, 'Seeked', [DBusInt64(s.position.inMicroseconds)]).ignore();
    }
  }

  /// Sends what changed since the last time. Never the position: MPRIS has it asked for.
  void tell() {
    final now = _playerProperties();
    final changed = {
      for (final MapEntry(:key, :value) in now.entries)
        if (_told[key] != value) key: value,
    };
    _told = now;
    if (changed.isNotEmpty) emitPropertiesChanged(_playerInterface, changedProperties: changed).ignore();
  }

  DBusObjectPath get _trackPath {
    final id = _state.track?.id;
    return DBusObjectPath(
      id == null ? '/org/mpris/MediaPlayer2/TrackList/NoTrack' : '/dev/riflay/track/${sha1.convert(utf8.encode(id))}',
    );
  }

  bool get _canSeek => (_state.duration ?? Duration.zero) > Duration.zero;

  Map<String, DBusValue> _rootProperties() => {
    'CanQuit': const DBusBoolean(true),
    'CanRaise': const DBusBoolean(true),
    'HasTrackList': const DBusBoolean(false),
    'Identity': const DBusString('Riflay'),
    'DesktopEntry': const DBusString('riflay'),
    'SupportedUriSchemes': DBusArray.string(const []),
    'SupportedMimeTypes': DBusArray.string(const []),
  };

  Map<String, DBusValue> _playerProperties() {
    final s = _state, t = s.track;
    final (slowest, fastest) = _player.rates;
    return {
      'PlaybackStatus': DBusString(
        t == null
            ? 'Stopped'
            : s.playing
            ? 'Playing'
            : 'Paused',
      ),
      'LoopStatus': DBusString(switch (s.repeat) {
        MediaRepeat.off => 'None',
        MediaRepeat.all => 'Playlist',
        MediaRepeat.one => 'Track',
      }),
      'Shuffle': DBusBoolean(s.shuffle),
      'Rate': DBusDouble(_player.rate),
      'MinimumRate': DBusDouble(slowest),
      'MaximumRate': DBusDouble(fastest),
      'Volume': DBusDouble(_player.volume),
      'Metadata': DBusDict.stringVariant({
        'mpris:trackid': _trackPath,
        if (t != null) ...{
          'xesam:title': DBusString(t.title),
          if (t.artist.isNotEmpty) 'xesam:artist': DBusArray.string([t.artist]),
          if (t.album case final album? when album.isNotEmpty) 'xesam:album': DBusString(album),
          if (_canSeek) 'mpris:length': DBusInt64(t.duration!.inMicroseconds),
          if (t.artUri case final art?) 'mpris:artUrl': DBusString('$art'),
        },
      }),
      'CanGoNext': DBusBoolean(s.canNext),
      'CanGoPrevious': DBusBoolean(s.canPrevious),
      'CanPlay': DBusBoolean(t != null),
      'CanPause': DBusBoolean(t != null),
      'CanSeek': DBusBoolean(_canSeek),
      'CanControl': const DBusBoolean(true),
    };
  }

  Map<String, DBusValue>? _propertiesOf(String interface) => switch (interface) {
    _root => _rootProperties(),
    _playerInterface => {..._playerProperties(), 'Position': DBusInt64(_player.position.inMicroseconds)},
    _ => null,
  };

  void _seekTo(Duration to) {
    _seeking = (to, Stopwatch()..start());
    _send(MediaCommand.seek(to));
  }

  void _seekBy(Duration by) {
    if (!_canSeek) return;
    final from = switch (_seeking) {
      (final to, final since) when since.elapsedMilliseconds < 400 => to,
      _ => _player.position,
    };
    final to = from + by;
    // Past the end acts like Next, as MPRIS has it.
    if (to > _state.duration!) return _send(const MediaCommand.next());
    _seekTo(to.isNegative ? Duration.zero : to);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    final takes = switch ((call.interface, call.name)) {
      (_root, 'Raise' || 'Quit') => '',
      (_playerInterface, 'Next' || 'Previous' || 'Pause' || 'PlayPause' || 'Stop' || 'Play') => '',
      (_playerInterface, 'Seek') => 'x',
      (_playerInterface, 'SetPosition') => 'ox',
      (_playerInterface, 'OpenUri') => 's',
      (_root || _playerInterface, _) => null,
      _ => 'interface',
    };
    if (takes == 'interface') return DBusMethodErrorResponse.unknownInterface();
    if (takes == null) return DBusMethodErrorResponse.unknownMethod();
    if (call.signature != DBusSignature(takes)) return DBusMethodErrorResponse.invalidArgs();
    switch (call.name) {
      case 'Raise':
        _run(_player.raise);
      case 'Quit':
        // Answered first: the app is gone afterwards.
        Timer(const Duration(milliseconds: 50), () => _run(_player.quit));
      case 'Next':
        _send(const MediaCommand.next());
      case 'Previous':
        _send(const MediaCommand.previous());
      case 'Pause':
        _send(const MediaCommand.pause());
      case 'PlayPause':
        _send(const MediaCommand.toggle());
      case 'Stop':
        _send(const MediaCommand.stop());
      case 'Play':
        _send(const MediaCommand.play());
      case 'Seek':
        _seekBy(Duration(microseconds: call.values[0].asInt64()));
      case 'SetPosition':
        // One meant for the song before, or outside this one, is ignored.
        final to = Duration(microseconds: call.values[1].asInt64());
        if (_canSeek && call.values[0] == _trackPath && !to.isNegative && to <= _state.duration!) _seekTo(to);
      case 'OpenUri':
        return DBusMethodErrorResponse.notSupported('Riflay opens no addresses');
    }
    return DBusMethodSuccessResponse();
  }

  static void _run(Future<void> Function() action) =>
      unawaited(Future.sync(action).catchError((Object e) => debugPrint('MPRIS: $e')));

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      switch (_propertiesOf(interface)?[name]) {
        final value? => DBusGetPropertyResponse(value),
        null => DBusMethodErrorResponse.unknownProperty(),
      };

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_propertiesOf(interface) ?? const {});

  @override
  Future<DBusMethodResponse> setProperty(String interface, String name, DBusValue value) async {
    final now = _propertiesOf(interface)?[name];
    if (now == null) return DBusMethodErrorResponse.unknownProperty();
    if (interface != _playerInterface || !_writable.contains(name)) return DBusMethodErrorResponse.propertyReadOnly();
    if (value.signature != now.signature) return DBusMethodErrorResponse.invalidArgs();
    switch (name) {
      case 'LoopStatus':
        final repeat = switch (value.asString()) {
          'None' => MediaRepeat.off,
          'Playlist' => MediaRepeat.all,
          'Track' => MediaRepeat.one,
          _ => null,
        };
        if (repeat == null) return DBusMethodErrorResponse.invalidArgs();
        _run(() => _player.setRepeat(repeat));
      case 'Shuffle':
        _run(() => _player.setShuffle(value.asBoolean()));
      case 'Volume':
        final volume = value.asDouble();
        if (volume.isNaN) return DBusMethodErrorResponse.invalidArgs();
        _run(() => _player.setVolume(volume.clamp(0.0, 1.0)));
      case 'Rate':
        final rate = value.asDouble();
        final (slowest, fastest) = _player.rates;
        if (rate.isNaN) return DBusMethodErrorResponse.invalidArgs();
        // MPRIS: 0 is Pause.
        if (rate == 0) {
          _send(const MediaCommand.pause());
        } else if (slowest < fastest) {
          _run(() => _player.setRate(rate.clamp(slowest, fastest)));
        }
    }
    return DBusMethodSuccessResponse();
  }

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectMethod method(String name, [Map<String, String> takes = const {}]) => DBusIntrospectMethod(
      name,
      args: [
        for (final MapEntry(:key, :value) in takes.entries)
          DBusIntrospectArgument(DBusSignature(value), DBusArgumentDirection.in_, name: key),
      ],
    );
    List<DBusIntrospectProperty> properties(String interface) => [
      for (final MapEntry(:key, :value) in _propertiesOf(interface)!.entries)
        DBusIntrospectProperty(
          key,
          value.signature,
          access: _writable.contains(key) ? DBusPropertyAccess.readwrite : DBusPropertyAccess.read,
          annotations: [
            if (key == 'Position')
              DBusIntrospectAnnotation('org.freedesktop.DBus.Property.EmitsChangedSignal', 'false'),
          ],
        ),
    ];
    return [
      DBusIntrospectInterface(_root, methods: [method('Raise'), method('Quit')], properties: properties(_root)),
      DBusIntrospectInterface(
        _playerInterface,
        methods: [
          for (final name in ['Next', 'Previous', 'Pause', 'PlayPause', 'Stop', 'Play']) method(name),
          method('Seek', {'Offset': 'x'}),
          method('SetPosition', {'TrackId': 'o', 'Position': 'x'}),
          method('OpenUri', {'Uri': 's'}),
        ],
        signals: [
          DBusIntrospectSignal(
            'Seeked',
            args: [DBusIntrospectArgument(DBusSignature('x'), DBusArgumentDirection.out, name: 'Position')],
          ),
        ],
        properties: properties(_playerInterface),
      ),
    ];
  }
}
