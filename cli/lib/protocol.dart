/// Shared by the standalone executable and the app; no Flutter dependencies.
library;

const cliApiVersion = 1;

class CliException implements Exception {
  const CliException(this.code, this.message);
  final String code;
  final String message;
  Map<String, Object> toJson() => {'code': code, 'message': message};
  @override
  String toString() => message;
}

class CliParameter {
  const CliParameter(this.type, {this.required = false, this.values, this.min, this.max, this.fallback});
  final String type;
  final bool required;
  final List<String>? values;
  final num? min;
  final num? max;
  final Object? fallback;

  Object parse(String name, Object raw) {
    // One id, or (for agents) up to 100 in one call; a command line passes one.
    if (type == 'ids') {
      final ids = raw is List ? raw : [raw];
      if (ids.isEmpty || ids.length > 100 || ids.any((id) => id is! String || id.trim().isEmpty || id.length > 4096)) {
        throw CliException('invalid_arguments', 'Invalid $name. Expected an id or a list of 1–100 ids.');
      }
      return List<String>.of(ids.cast<String>());
    }
    final Object? value = switch (type) {
      'integer' => raw is int ? raw : (raw is String ? int.tryParse(raw) : null),
      'number' => raw is num ? raw : (raw is String ? num.tryParse(raw) : null),
      _ => raw is String && raw.trim().isNotEmpty ? raw : null,
    };
    if (value == null ||
        (value is num && (!value.isFinite || (min != null && value < min!) || (max != null && value > max!))) ||
        (values != null && !values!.contains(value))) {
      throw CliException(
        'invalid_arguments',
        'Invalid $name. Expected $type${values == null ? '' : ' (${values!.join(', ')})'}'
            '${min == null ? '' : ', minimum $min'}${max == null ? '' : ', maximum $max'}.',
      );
    }
    if (value is String && value.length > 4096) throw CliException('invalid_arguments', '$name is too long.');
    return value;
  }

  Map<String, Object?> toJson() => {
    if (type == 'ids') ...{
      'type': 'array',
      'items': {'type': 'string'},
      'minItems': 1,
      'maxItems': 100,
      'description': 'One id, or several in the order to add them.',
    } else
      'type': type,
    'required': required,
    if (values != null) 'enum': values,
    if (min != null) 'minimum': min,
    if (max != null) 'maximum': max,
    if (fallback != null) 'default': fallback,
  };
}

class CliCommand {
  const CliCommand(this.description, {this.positional, this.mutates = false, this.parameters = const {}});
  final String description;
  final String? positional;
  final bool mutates;
  final Map<String, CliParameter> parameters;

  Map<String, Object> validate(Map<String, dynamic> input) {
    for (final key in input.keys) {
      if (!parameters.containsKey(key)) throw CliException('invalid_arguments', 'Unknown parameter: $key.');
    }
    return {
      for (final entry in parameters.entries)
        if (input[entry.key] case final value?)
          entry.key: entry.value.parse(entry.key, value)
        else if (entry.value.required)
          entry.key: throw CliException('invalid_arguments', 'Missing ${entry.key}.')
        else
          entry.key: ?entry.value.fallback,
    };
  }

  Map<String, Object?> toJson() => {
    'description': description,
    'mutates': mutates,
    if (positional != null) 'positional': positional,
    'parameters': parameters.map((key, value) => MapEntry(key, value.toJson())),
  };
}

const _id = CliParameter('string', required: true);
const _ids = CliParameter('ids', required: true);
const _index = CliParameter('integer', required: true, min: 0);
const _limit = CliParameter('integer', min: 1, max: 100, fallback: 20);
const _offset = CliParameter('integer', min: 0, max: 1000000, fallback: 0);

const cliCommands = <String, CliCommand>{
  'status': CliCommand('Read playback, current track, position, volume and latest playback error.'),
  'subscribe': CliCommand(
    'Keep the connection open and receive a JSON line for each change: a status event (with "at", the app clock '
    'in ms, to count the position on from), and with levels on the visualizer levels about 20 times a second while '
    'playing. For live clients such as riflay-tui.',
    parameters: {
      'levels': CliParameter('string', values: ['on', 'off'], fallback: 'off'),
    },
  ),
  'lyrics': CliCommand('Lyrics of the current track: timed lines when they are synced, else plain text.'),
  'lyrics.extras': CliCommand(
    "Each lyric line's pronunciation in Latin letters (for lines in another script) and translation, in the order "
    "lyrics lists them (its timed lines, else its plain text's lines). Asks Google Translate, Better Lyrics' service "
    "when that fails.",
    parameters: {'to': CliParameter('string')},
  ),
  'cover': CliCommand(
    "The current track's cover, cropped square, as base64 RGB pixels (3 bytes each, row by row).",
    parameters: {'size': CliParameter('integer', min: 1, max: 128, fallback: 32)},
  ),
  'search': CliCommand(
    'Find tracks; use returned ids with play or queue add. Remote results are cached for this app session.',
    positional: 'query',
    parameters: {
      'query': CliParameter('string', required: true),
      'source': CliParameter('string', values: ['library', 'youtube', 'soundcloud'], fallback: 'library'),
      'limit': _limit,
      'offset': _offset,
    },
  ),
  'library': CliCommand('List library tracks.', parameters: {'limit': _limit, 'offset': _offset}),
  'play': CliCommand(
    'Play a track id (replaces queue), or resume the current queue when omitted. Playback starts asynchronously; read status for errors.',
    positional: 'id',
    mutates: true,
    parameters: {'id': CliParameter('string')},
  ),
  'pause': CliCommand('Pause playback.', mutates: true),
  'toggle': CliCommand('Toggle playback.', mutates: true),
  'stop': CliCommand('Stop playback and clear the queue.', mutates: true),
  'next': CliCommand('Skip to the next track.', mutates: true),
  'previous': CliCommand('Previous track, or restart after three seconds.', mutates: true),
  'seek': CliCommand(
    'Seek to an absolute position in seconds.',
    positional: 'seconds',
    mutates: true,
    parameters: {'seconds': CliParameter('number', required: true, min: 0, max: 604800)},
  ),
  'volume': CliCommand(
    'Read volume, or set it to 0–100.',
    positional: 'value',
    mutates: true,
    parameters: {'value': CliParameter('number', min: 0, max: 100)},
  ),
  'shuffle': CliCommand(
    'Set shuffle explicitly.',
    positional: 'mode',
    mutates: true,
    parameters: {
      'mode': CliParameter('string', required: true, values: ['on', 'off']),
    },
  ),
  'repeat': CliCommand(
    'Set repeat explicitly.',
    positional: 'mode',
    mutates: true,
    parameters: {
      'mode': CliParameter('string', required: true, values: ['off', 'all', 'one']),
    },
  ),
  'autoplay': CliCommand(
    'Set autoplay: when the queue runs out, keep going with similar songs.',
    positional: 'mode',
    mutates: true,
    parameters: {
      'mode': CliParameter('string', required: true, values: ['on', 'off']),
    },
  ),
  'discord': CliCommand(
    'Show what plays on your Discord profile (Rich Presence), or stop showing it.',
    positional: 'mode',
    mutates: true,
    parameters: {
      'mode': CliParameter('string', required: true, values: ['on', 'off']),
    },
  ),
  'radio': CliCommand(
    "Start a radio: the track id's (default: the current track's) similar songs replace what follows in the queue.",
    positional: 'id',
    mutates: true,
    parameters: {'id': CliParameter('string')},
  ),
  'queue': CliCommand(
    'List the queue in play order; indexes are zero-based.',
    parameters: {'limit': _limit, 'offset': _offset},
  ),
  'queue.add': CliCommand(
    'Append track ids. Starts playback when the queue is empty.',
    positional: 'id',
    mutates: true,
    parameters: {'id': _ids},
  ),
  'queue.next': CliCommand(
    'Insert track ids after the current song, in their order.',
    positional: 'id',
    mutates: true,
    parameters: {'id': _ids},
  ),
  'queue.remove': CliCommand(
    'Remove a zero-based queue index.',
    positional: 'index',
    mutates: true,
    parameters: {'index': _index},
  ),
  'queue.play': CliCommand(
    'Play a zero-based queue index.',
    positional: 'index',
    mutates: true,
    parameters: {'index': _index},
  ),
  'queue.clear': CliCommand('Stop playback and clear the queue.', mutates: true),
  'playlists': CliCommand('List local playlists.', parameters: {'limit': _limit, 'offset': _offset}),
  'playlist.show': CliCommand(
    'List tracks in a local playlist.',
    positional: 'id',
    parameters: {'id': _id, 'limit': _limit, 'offset': _offset},
  ),
  'playlist.play': CliCommand(
    'Replace the queue with a local playlist and start playback.',
    positional: 'id',
    mutates: true,
    parameters: {'id': _id},
  ),
  'playlist.create': CliCommand(
    'Create an empty local playlist and return its id; fill it with playlist add.',
    positional: 'name',
    mutates: true,
    parameters: {'name': CliParameter('string', required: true)},
  ),
  'playlist.add': CliCommand(
    'Add track ids to the end of a local playlist. Songs already in it are skipped (added counts the rest).',
    positional: 'id',
    mutates: true,
    parameters: {'id': _id, 'track': _ids},
  ),
  'playlist.remove': CliCommand(
    'Remove track ids from a local playlist.',
    positional: 'id',
    mutates: true,
    parameters: {'id': _id, 'track': _ids},
  ),
  'playlist.delete': CliCommand(
    'Delete a local playlist. Its songs stay in the library.',
    positional: 'id',
    mutates: true,
    parameters: {'id': _id},
  ),
  'history': CliCommand(
    "The user's listening history on this device: songs with their play count and last play. sort top puts the "
    'most played first, recent the latest. Ids of songs with playable true work with play and queue add.',
    parameters: {
      'sort': CliParameter('string', values: ['top', 'recent'], fallback: 'top'),
      'limit': _limit,
      'offset': _offset,
    },
  ),
  'sleep': CliCommand(
    'Read the sleep timer, or set it: pause the music (fading out) after minutes, or after songs have ended '
    '(1 is the end of this song). minutes 0 turns it off.',
    positional: 'minutes',
    mutates: true,
    parameters: {
      'minutes': CliParameter('number', min: 0, max: 1440),
      'songs': CliParameter('integer', min: 1, max: 100),
    },
  ),
};

Map<String, Object?> cliSchema() => {
  'apiVersion': cliApiVersion,
  'name': 'riflay-cli',
  'output': {
    'success': {'ok': true, 'result': 'command result'},
    'failure': {
      'ok': false,
      'error': {'code': 'string', 'message': 'string'},
    },
  },
  'commands': cliCommands.map((key, value) => MapEntry(key.replaceAll('.', ' '), value.toJson())),
};

Map<String, Object?> cliSuccess(Object? result) => {'apiVersion': cliApiVersion, 'ok': true, 'result': result};
Map<String, Object?> cliFailure(CliException error) => {
  'apiVersion': cliApiVersion,
  'ok': false,
  'error': error.toJson(),
};
