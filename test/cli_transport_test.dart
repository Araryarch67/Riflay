import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay_cli/mcp.dart';
import 'package:riflay_cli/protocol.dart';
import 'package:riflay_cli/transport.dart';

import 'support/environment.dart';

void main() {
  late Directory directory;
  late File endpoint;
  late CliServer server;
  late List<String> calls;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('riflay-cli-test-');
    endpoint = File('${directory.path}/private/endpoint.json');
    calls = [];
    server = CliServer(endpoint, (command, params) async {
      calls.add(command);
      if (command == 'pause') throw const CliException('test_failure', 'Cannot pause.');
      return {'command': command, 'params': params};
    });
    await server.start();
  });
  tearDown(() async {
    await server.close();
    await directory.delete(recursive: true);
  });

  test('authenticated requests round trip and apply defaults', () async {
    final response = await cliRequest(endpoint, 'search', {'query': 'hello'});
    expect(response['ok'], true);
    expect(response['result']['params'], {'query': 'hello', 'source': 'library', 'limit': 20, 'offset': 0});
    expect(calls, ['search']);
    if (Platform.isLinux || Platform.isMacOS) {
      expect((await endpoint.parent.stat()).mode & 0x1ff, 0x1c0, reason: 'discovery directory is private (0700)');
    }
  });

  Future<Map<String, dynamic>> rawRequest(Map<String, Object?> payload) async {
    final config = jsonDecode(await endpoint.readAsString());
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, config['port'] as int);
    try {
      socket.writeln(jsonEncode(payload));
      await socket.flush();
      return jsonDecode(await readCliLine(socket, 65536)) as Map<String, dynamic>;
    } finally {
      socket.destroy();
    }
  }

  test('wrong credentials never execute a command', () async {
    final response = await rawRequest({'apiVersion': 1, 'token': 'wrong', 'command': 'stop', 'params': {}});
    expect(response['error']['code'], 'unauthorized');
    expect(calls, isEmpty);
  });

  test('unknown commands, invalid versions and bad parameters cannot mutate playback', () async {
    final config = jsonDecode(await endpoint.readAsString());
    for (final payload in [
      {'apiVersion': 2, 'command': 'stop', 'params': {}},
      {'apiVersion': 1, 'command': 'delete-everything', 'params': {}},
      {
        'apiVersion': 1,
        'command': 'volume',
        'params': {'value': 101},
      },
      {
        'apiVersion': 1,
        'command': 'queue.remove',
        'params': {'index': -1},
      },
      {
        'apiVersion': 1,
        'command': 'search',
        'params': {'query': 'hello', 'limit': 101},
      },
      {
        'apiVersion': 1,
        'command': 'pause',
        'params': {'unknown': true},
      },
    ]) {
      final response = await rawRequest({...payload, 'token': config['token']});
      expect(response['ok'], false);
    }
    expect(calls, isEmpty);
  });

  test('app failures remain structured and subsequent requests work', () async {
    final response = await cliRequest(endpoint, 'pause', {});
    expect(response['error']['code'], 'test_failure');
    expect((await cliRequest(endpoint, 'status', {}))['ok'], true);
  });

  test('closed servers remove discovery and unavailable apps give actionable errors', () async {
    await server.close();
    expect(await endpoint.exists(), false);
    await expectLater(
      cliRequest(endpoint, 'status', {}),
      throwsA(isA<CliException>().having((e) => e.code, 'code', 'not_running')),
    );
  });

  test('standalone CLI can discover commands, validate arguments and talk to the server', () async {
    // Use the standalone package's configuration; the app has native Flutter build hooks.
    // `dart` on the PATH, else the one in the Flutter SDK running these tests.
    final root = Platform.environment['FLUTTER_ROOT'];
    final dart = hasCommand('dart') || root == null
        ? 'dart'
        : '$root/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
    Future<ProcessResult> run(List<String> args) =>
        Process.run(dart, ['bin/riflay_cli.dart', ...args], workingDirectory: 'cli');
    final schema = await run(['schema']);
    expect(schema.exitCode, 0, reason: '${schema.stderr}');
    expect(jsonDecode(schema.stdout as String)['result']['commands'], contains('queue add'));
    final invalid = await run(['volume', 'NaN']);
    expect(invalid.exitCode, 2);
    expect(jsonDecode(invalid.stdout as String)['error']['code'], 'invalid_arguments');
    final status = await run(['--endpoint', endpoint.path, 'status']);
    expect(status.exitCode, 0, reason: '${status.stdout}\n${status.stderr}');
    expect(jsonDecode(status.stdout as String)['result']['command'], 'status');
    final search = await run([
      'search',
      'artist - title',
      '--endpoint',
      endpoint.path,
      '--source=youtube',
      '--limit',
      '5',
    ]);
    expect(search.exitCode, 0);
    expect(jsonDecode(search.stdout as String)['result']['params']['query'], 'artist - title');
    final failure = await run(['pause', '--endpoint', endpoint.path]);
    expect(failure.exitCode, 5);
    final missing = await run(['status', '--endpoint', '${directory.path}/absent']);
    expect(missing.exitCode, 3);
  });

  test('every agent tool maps to a command and its schema', () {
    final tools = mcpTools();
    expect(tools.map((t) => t['name']), containsAll(['riflay_search', 'riflay_queue_add', 'riflay_status']));
    expect(tools.map((t) => t['name']), isNot(contains('riflay_subscribe')));
    for (final tool in tools) {
      expect(tool['name'] as String, matches(RegExp(r'^[a-zA-Z0-9_-]{1,64}$')));
    }
    final search = tools.firstWhere((t) => t['name'] == 'riflay_search');
    expect((search['inputSchema'] as Map)['required'], ['query']);
    expect((search['annotations'] as Map)['readOnlyHint'], true);
    expect(search['description'], contains('youtube'), reason: 'clients that hide server instructions still see it');
    final stop = tools.firstWhere((t) => t['name'] == 'riflay_stop');
    expect((stop['annotations'] as Map)['destructiveHint'], true);
  });

  test('agents get tracks without file details, and id lists in the schema', () async {
    final reply = await mcpHandle(
      {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': 'riflay_queue'},
      },
      (command, params) async => cliSuccess({
        'items': [
          {
            'index': 0,
            'track': {'id': 'yt:a', 'uri': 'x', 'title': 'Song', 'artist': 'Artist', 'album': null, 'tagged': true},
          },
        ],
      }),
    );
    expect(jsonDecode((reply!['result'] as Map)['content'][0]['text'] as String)['items'][0], {
      'index': 0,
      'track': {'id': 'yt:a', 'title': 'Song', 'artist': 'Artist'},
    });
    final add = mcpTools().firstWhere((t) => t['name'] == 'riflay_playlist_add');
    expect(((add['inputSchema'] as Map)['properties'] as Map)['track']['type'], 'array');
  });

  test('standalone CLI serves the commands to agents over MCP', () async {
    final root = Platform.environment['FLUTTER_ROOT'];
    final dart = hasCommand('dart') || root == null
        ? 'dart'
        : '$root/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
    final process = await Process.start(dart, [
      'bin/riflay_cli.dart',
      '--endpoint',
      endpoint.path,
      'mcp',
    ], workingDirectory: 'cli');
    final requests = <Object>[
      {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-06-18',
          'capabilities': {},
          'clientInfo': {'name': 'test', 'version': '1'},
        },
      },
      {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
      {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
      {
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'tools/call',
        'params': {
          'name': 'riflay_search',
          'arguments': {'query': 'nujabes', 'source': 'youtube', 'limit': 5.0},
        },
      },
      {
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'tools/call',
        'params': {
          'name': 'riflay_volume',
          'arguments': {'value': 'loud'},
        },
      },
      {
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'tools/call',
        'params': {'name': 'riflay_pause'},
      },
      {
        'jsonrpc': '2.0',
        'id': 6,
        'method': 'tools/call',
        'params': {'name': 'riflay_explode'},
      },
      {'jsonrpc': '2.0', 'id': 7, 'method': 'ping'},
    ];
    process.stdin.writeAll(requests.map(jsonEncode), '\n');
    process.stdin.writeln();
    await process.stdin.close();
    final lines = await process.stdout.transform(utf8.decoder).transform(const LineSplitter()).toList();
    expect(await process.exitCode, 0, reason: await process.stderr.transform(utf8.decoder).join());
    final replies = {for (final line in lines) (jsonDecode(line) as Map)['id']: jsonDecode(line) as Map};
    expect(replies.keys.toSet(), {1, 2, 3, 4, 5, 6, 7}, reason: 'notifications get no reply');
    expect(replies[1]!['result']['protocolVersion'], '2025-06-18');
    expect(replies[1]!['result']['instructions'], contains('riflay_search'));
    expect((replies[2]!['result']['tools'] as List).length, mcpTools().length);
    final found = replies[3]!['result'];
    expect(found['isError'], false);
    expect(jsonDecode(found['content'][0]['text'] as String)['params'], {
      'query': 'nujabes',
      'source': 'youtube',
      'limit': 5,
      'offset': 0,
    });
    expect(replies[4]!['result']['isError'], true, reason: 'bad arguments are a tool error the agent can read');
    expect(jsonDecode(replies[4]!['result']['content'][0]['text'] as String)['code'], 'invalid_arguments');
    expect(jsonDecode(replies[5]!['result']['content'][0]['text'] as String)['code'], 'test_failure');
    expect(replies[6]!['error']['code'], -32602);
    expect(replies[7]!['result'], {});
    expect(calls, unorderedEquals(['search', 'pause']));
  });

  test('subscribe streams a line per event until the client goes away, then stops the events', () async {
    await server.close();
    final events = <String, Object>{};
    var cancelled = false;
    late void Function(Object) emit;
    server = CliServer(
      endpoint,
      (command, params) async => null,
      subscribe: (params) {
        events.addAll(params);
        final controller = StreamController<Object?>(onCancel: () => cancelled = true);
        emit = controller.add;
        return controller.stream;
      },
    );
    await server.start();
    final config = jsonDecode(await endpoint.readAsString());
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, config['port'] as int);
    socket.writeln(
      jsonEncode({
        'apiVersion': 1,
        'token': config['token'],
        'command': 'subscribe',
        'params': {'levels': 'on'},
      }),
    );
    await socket.flush();
    final lines = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
    final received = <Map<String, dynamic>>[];
    final done = Completer<void>();
    final listening = lines.listen((line) {
      received.add(jsonDecode(line) as Map<String, dynamic>);
      if (received.length == 2) done.complete();
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    emit({'type': 'status', 'playing': true});
    emit({
      'type': 'levels',
      'v': [1, 2, 3],
    });
    await done.future.timeout(const Duration(seconds: 5));
    expect(events, {'levels': 'on'});
    expect(received.map((r) => r['result']['type']), ['status', 'levels']);
    expect(received.every((r) => r['ok'] == true), isTrue);
    // The client leaves: the app stops making events for it.
    await listening.cancel();
    socket.destroy();
    for (var i = 0; i < 50 && !cancelled; i++) {
      emit({'type': 'status'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(cancelled, isTrue);
  });
}
