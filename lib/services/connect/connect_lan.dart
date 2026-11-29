import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connect_channel.dart';

/// Direct LAN WebSocket transport for Riflay Connect: carries the exact same end-to-end encrypted
/// [ConnectChannel] frames over local Wi-Fi without touching any public MQTT broker (near-zero latency and works
/// completely offline).
class ConnectLanLink implements ConnectLink {
  ConnectLanLink._(this._socket) {
    _socket.listen(
      (raw) {
        if (raw is! String) return;
        try {
          final map = jsonDecode(raw);
          if (map is Map && map['topic'] is String && map['data'] is String) {
            final topic = map['topic'] as String;
            final bytes = base64Decode(map['data'] as String);
            if (_subscriptions.any((f) => _matches(f, topic))) {
              _messages.add((topic, bytes));
            }
          }
        } catch (e) {
          debugPrint('ConnectLanLink: malformed frame: $e');
        }
      },
      onDone: _finish,
      onError: (_) => _finish(),
      cancelOnError: true,
    );
  }

  final WebSocket _socket;
  final _messages = StreamController<(String, Uint8List)>.broadcast();
  final _down = Completer<void>();
  final _subscriptions = <String>{};

  static Future<ConnectLanLink> connect(String host, int port, {Duration timeout = const Duration(seconds: 3)}) async {
    final socket = await WebSocket.connect('ws://$host:$port/riflay-connect').timeout(timeout);
    return ConnectLanLink._(socket);
  }

  @override
  Stream<(String, Uint8List)> get messages => _messages.stream;

  @override
  Future<void> get down => _down.future;

  @override
  bool get isUp => !_down.isCompleted;

  @override
  void subscribe(String topic) => _subscriptions.add(topic);

  void unsubscribe(String topic) => _subscriptions.remove(topic);

  @override
  void publish(String topic, Uint8List payload) {
    if (_down.isCompleted) return;
    try {
      _socket.add(jsonEncode({'topic': topic, 'data': base64Encode(payload)}));
    } catch (e) {
      debugPrint('ConnectLanLink.publish: $e');
      _finish();
    }
  }

  @override
  Future<void> close() async {
    _finish();
    await _socket.close().catchError((_) {});
  }

  void _finish() {
    if (!_down.isCompleted) _down.complete();
    if (!_messages.isClosed) unawaited(_messages.close());
  }

  static bool _matches(String filter, String topic) {
    if (filter == topic) return true;
    final f = filter.split('/'), t = topic.split('/');
    if (f.length != t.length) return false;
    for (var i = 0; i < f.length; i++) {
      if (f[i] != '+' && f[i] != t[i]) return false;
    }
    return true;
  }
}

/// Lightweight local LAN WebSocket relay hosted by the desktop so paired phones on the same Wi-Fi connect
/// directly with sub-millisecond latency.
class ConnectLanServer {
  HttpServer? _server;
  final _clients = <WebSocket>{};

  int? get port => _server?.port;
  bool get running => _server != null;

  Future<int> start({InternetAddress? address, int port = 0}) async {
    if (_server != null) return _server!.port;
    final server = _server = await HttpServer.bind(address ?? InternetAddress.anyIPv4, port);
    server.listen((req) async {
      if (req.uri.path != '/riflay-connect' || !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      final ws = await WebSocketTransformer.upgrade(req);
      _clients.add(ws);
      ws.listen(
        (msg) {
          for (final other in _clients) {
            if (other != ws && other.readyState == WebSocket.open) {
              other.add(msg);
            }
          }
        },
        onDone: () => _clients.remove(ws),
        onError: (_) => _clients.remove(ws),
      );
    });
    return server.port;
  }

  Future<void> stop() async {
    for (final ws in _clients.toList()) {
      await ws.close().catchError((_) {});
    }
    _clients.clear();
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }
}
