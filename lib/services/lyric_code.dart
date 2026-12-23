import 'lyrics.dart';

/// What a [CodeToken] is, for its colour.
enum CodeKind { call, argument, string, keyword, operator, punctuation, number, comment, plain }

/// A piece of a lyric line written as code. A sign takes the time of the word it belongs to.
class CodeToken {
  const CodeToken(this.text, this.kind, this.start, this.end, {this.counts = const [], this.joined = false});

  final String text;
  final CodeKind kind;
  final Duration start, end;

  /// The number in `la.repeat(4)`: when each of the repeats is sung, so it can count along.
  final List<Duration> counts;

  /// Goes on from the token before it, as `Know` in `dontKnow`: no row breaks between them.
  final bool joined;

  /// [text] at [position]: a repeat's number has only got as far as the singer has.
  String textAt(Duration position) {
    if (counts.isEmpty) return text;
    final sung = counts.where((c) => c <= position).length;
    return '${sung < 1 ? 1 : sung}';
  }

  @override
  String toString() => text;
}

const _signs = {
  'and': '&&', 'dan': '&&', '&': '&&', //
  'or': '||', 'atau': '||',
  'is': '==', 'adalah': '==',
  'not': '!', 'never': '!', 'bukan': '!', 'tidak': '!',
};
const _keywords = {'if': 'if', 'jika': 'if', 'while': 'while', 'for': 'for'};

/// Words that open a clause (`where => …`), those that link (`.in(…)`), those that begin a sentence of their own, those
/// that name a thing (`"the river"`) and those that lean on the next word (`dontKnow`). English and Indonesian.
const _clauses = {
  'when',
  'where',
  'what',
  'why',
  'how',
  'who',
  'that',
  'because',
  'cause',
  'cuz',
  'until',
  'till',
  'than',
  'but',
  'so', //
  'yang', 'karena', 'saat', 'ketika', 'kalau', 'bila', 'agar', 'supaya', 'hingga', 'sampai', 'tapi', 'tetapi', 'namun',
  'bahwa', 'apa', 'siapa', 'mengapa', 'kenapa', 'bagaimana',
};
const _links = {
  'to', 'in', 'on', 'at', 'of', 'with', 'from', 'by', 'into', 'through', 'without', 'under', 'over', 'like', 'about', //
  'around', 'along', 'behind', 'between', 'before', 'after', 'di', 'ke', 'dari', 'dengan', 'untuk', 'pada', 'dalam',
  'tanpa', 'oleh', 'seperti', 'tentang', 'sejak', 'bersama',
};
const _subjects = {'i', 'im', 'ive', 'ill', 'we', 'were', 'weve', 'well', 'he', 'hes', 'she', 'shes', 'they', 'theyre'};
const _things = {
  'the', 'a', 'an', 'my', 'your', 'his', 'our', 'their', 'this', 'these', 'those', 'every', 'all', 'some', 'no', //
  'sebuah', 'seorang', 'sang', 'si', 'para', 'semua', 'setiap', 'segala',
};
const _leaning = {
  'dont', 'doesnt', 'didnt', 'cant', 'couldnt', 'wont', 'wouldnt', 'shouldnt', 'shouldve', 'couldve', 'wouldve', //
  'aint',
  'isnt',
  'wasnt',
  'havent',
  'will',
  'would',
  'should',
  'could',
  'can',
  'may',
  'might',
  'must',
  'gonna',
  'wanna',
  'gotta',
  'have',
  'has',
  'had',
  'been',
  'be',
  'was',
  'are',
  'am',
  'do',
  'does',
  'did',
  'just',
  'still',
  'always',
  'too',
  'very',
  'let',
  'ingin',
  'akan',
  'mau',
  'bisa',
  'harus',
  'sudah',
  'telah',
  'sedang',
  'masih',
  'pernah',
  'jangan',
  'takkan',
  'tak', 'selalu', 'hanya', 'sangat', 'terlalu', 'paling', 'biar', 'biarkan',
};

final _nonLatin = RegExp(r'(?!\p{Script=Latin})\p{L}', unicode: true);
final _bracket = RegExp(r'[\p{Ps}\p{Pe}]', unicode: true);
final _punctuation = RegExp(r'\p{P}', unicode: true);
final _apostrophe = RegExp("['’‘]");
final _comma = RegExp(r'[,，、]');
final _question = RegExp(r'[?？]');
final _pause = RegExp(r'[.;:!…。！；：–—-]');
final _tail = RegExp(r'[,，、?？.;:!…。！；：]+\s*$');

/// Writes a sung line as code: `I love you` is `i.love(you)`, and a longer one nests and chains: `I don't know where the
/// river goes` is `i.dontKnow(where => theRiver.goes())`. Only letter case, spaces and punctuation change; the words
/// stay, in order, except the few that are a sign or keyword and a word sung three times or more in a row (`la.repeat(4)`).
///
/// [words]: the line's words with their times. A line in another script is written as it is said ([said]: each word's
/// part of the pronunciation) with the original as a comment. What can't be code is a comment whole: another script
/// whose pronunciation isn't known, and a long run of words with nothing in it to build on.
List<CodeToken> lyricCode(List<LyricWord> words, {List<String> said = const []}) {
  final foreign = words.any((w) => _nonLatin.hasMatch(w.text));
  if (foreign && !said.any((s) => s.trim().isNotEmpty)) {
    return _comment(words);
  }
  final writer = _Writer();
  for (final part in _parts(words, foreign ? said : const [])) {
    writer.add(part);
  }
  final code = writer.finish();
  if (!foreign && writer.shapeless) return _comment(words);
  if (foreign && code.isNotEmpty) {
    final original = words.map((w) => w.text).join().trim();
    code.add(CodeToken('  // $original', CodeKind.comment, code.last.end, code.last.end));
  }
  return code;
}

List<CodeToken> _comment(List<LyricWord> words) => [
  CodeToken('// ', CodeKind.comment, words.first.start, words.first.start),
  for (final (i, w) in words.indexed)
    CodeToken(i == words.length - 1 ? w.text.trimRight() : w.text, CodeKind.comment, w.start, w.end),
];

/// A word, or what stands between two of them.
sealed class _Part {}

class _Word extends _Part {
  _Word(this.text, this.start, this.end, {this.own = true});

  final String text;
  final Duration start, end;

  /// Without its apostrophes, as a name in code has none.
  late final key = text.replaceAll(_apostrophe, '');

  /// In the song's own letters: a pronunciation that happens to read "dan" or "is" is no sign.
  final bool own;
}

/// Ordered by strength: of several in a row the strongest counts.
enum _Break { space, pause, comma, question }

class _Between extends _Part {
  _Between(this.kind);
  final _Break kind;
}

List<_Part> _parts(List<LyricWord> words, List<String> said) {
  final parts = <_Part>[];
  for (final (i, w) in words.indexed) {
    final own = i >= said.length || !_nonLatin.hasMatch(w.text);
    // The pronunciation carries no punctuation at its end: the word's own does.
    final text = own ? w.text : '${said[i]}${_tail.stringMatch(w.text) ?? ''}';
    final chunks = text.split(RegExp(r'\s+')).where((c) => c.isNotEmpty).toList();
    final letters = chunks.fold(0, (n, c) => n + c.length);
    var before = 0;
    for (final chunk in chunks) {
      // Several words in one timed piece share its time by their length.
      final from = w.start + (w.end - w.start) * (before / letters);
      before += chunk.length;
      _chunk(parts, chunk, from, w.start + (w.end - w.start) * (before / letters), own);
    }
  }
  return parts;
}

void _chunk(List<_Part> parts, String chunk, Duration start, Duration end, bool own) {
  var word = '';
  void flush() {
    if (word.isEmpty) return;
    var lead = 0, tail = word.length;
    bool loose(String c) => _punctuation.hasMatch(c) && !_apostrophe.hasMatch(c) && c != '&';
    while (lead < tail && loose(word[lead])) {
      lead++;
    }
    while (tail > lead && loose(word[tail - 1])) {
      tail--;
    }
    var core = word.substring(lead, tail);
    // 'quoted', but not 'cause or lovin'.
    if (core.length > 1 && _apostrophe.hasMatch(core[0]) && _apostrophe.hasMatch(core[core.length - 1])) {
      core = core.substring(1, core.length - 1);
    }
    if (core.replaceAll(_apostrophe, '').isEmpty) core = '';
    if (core.isEmpty) {
      _breaks(parts, word);
    } else {
      _breaks(parts, word.substring(0, lead));
      parts.add(_Word(core.toLowerCase(), start, end, own: own));
      _breaks(parts, word.substring(tail));
    }
    word = '';
  }

  // Brackets never reach the code, where one sung alone would be left open.
  for (final c in chunk.split('')) {
    if (_bracket.hasMatch(c)) {
      flush();
      parts.add(_Between(_Break.space));
    } else {
      word += c;
    }
  }
  flush();
}

void _breaks(List<_Part> parts, String marks) {
  if (_question.hasMatch(marks)) {
    parts.add(_Between(_Break.question));
  } else if (_comma.hasMatch(marks)) {
    parts.add(_Between(_Break.comma));
  } else if (_pause.hasMatch(marks)) {
    parts.add(_Between(_Break.pause));
  }
}

class _Writer {
  final _parts = <_Part>[];

  void add(_Part part) => _parts.add(part);

  final _out = <CodeToken>[];

  /// A phrase was only words in a row, in no known language or order: any code of it is a guess.
  bool shapeless = false;
  Duration _now = Duration.zero;

  /// What waits to be written before the next word, and only then.
  _Break? _pending;

  /// An if, while or for whose bracket is open, and whether anything is in it yet.
  bool _open = false, _emptyOpen = false;

  /// The last thing written is a sign that the next word stands against.
  bool _afterSign = false;

  void _write(
    String text,
    CodeKind kind,
    Duration start, [
    Duration? end,
    List<Duration> counts = const [],
    bool joined = false,
  ]) {
    // Badly timed words never make the code run backwards.
    final from = start < _now ? _now : start;
    final to = end == null || end < from ? from : end;
    _out.add(CodeToken(text, kind, from, to, counts: counts, joined: joined));
    _now = to;
  }

  void _close() {
    if (_open) _write(')', CodeKind.punctuation, _now);
    _open = false;
  }

  /// Writes what separates the next piece, sung at [at], from the one before.
  void _separate(Duration at, {bool sign = false}) {
    final pending = _pending;
    _pending = null;
    if (_out.isEmpty || _afterSign) return;
    if (_open && _emptyOpen) return;
    if (sign) return;
    if (pending == _Break.comma) {
      _close();
      _write('->', CodeKind.operator, at);
    } else {
      if (pending == _Break.pause) {
        _close();
        _write(';', CodeKind.punctuation, _now);
      }
      _write(' ', CodeKind.punctuation, at);
    }
  }

  List<CodeToken> finish() {
    final phrase = <_Word>[];

    void endPhrase({bool beforeSign = false}) {
      if (phrase.isEmpty) return;
      final bare = phrase.length == 1 && (beforeSign || _besideSign);
      _separate(phrase.first.start);
      if (phrase.length > 4 || phrase.length > 2 && phrase.skip(1).any((w) => w.own && _things.contains(w.key))) {
        _statement(phrase);
      } else {
        _phrase(phrase, bare: bare);
      }
      phrase.clear();
      _afterSign = _besideSign = _emptyOpen = false;
    }

    for (var i = 0; i < _parts.length; i++) {
      final part = _parts[i];
      if (part is _Between) {
        endPhrase(beforeSign: part.kind != _Break.question && _signNext(i));
        if (part.kind == _Break.question) {
          if (_out.isNotEmpty && !_afterSign && !_out.last.text.endsWith('?') && !(_open && _emptyOpen)) {
            _write('?', CodeKind.operator, _now);
          }
          _pending ??= _Break.space;
        } else if (_pending == null || part.kind.index > _pending!.index) {
          _pending = part.kind;
        }
        continue;
      }
      final word = part as _Word;
      final repeats = _repeats(i);
      if (repeats.length > 2) {
        endPhrase();
        _separate(word.start);
        _repeat(repeats);
        _afterSign = _besideSign = _emptyOpen = false;
        i = _parts.indexOf(repeats.last, i);
        continue;
      }
      final keyword = word.own ? _keywords[word.text] : null;
      final sign = word.own ? _signs[word.text] : null;
      if (keyword != null) {
        endPhrase();
        if (!(_open && _emptyOpen)) _separate(word.start);
        if (_open) {
          final space = _out.isNotEmpty && _out.last.text == ' ' ? _out.removeLast() : null;
          _close();
          if (space != null || !_afterSign) _write(' ', CodeKind.punctuation, word.start);
        }
        _write(keyword, CodeKind.keyword, word.start, word.end);
        _write(' (', CodeKind.punctuation, word.end);
        _open = _emptyOpen = true;
        _afterSign = _besideSign = false;
      } else if (sign == '!') {
        endPhrase();
        _separate(word.start);
        _write('!', CodeKind.operator, word.start, word.end);
        _afterSign = true;
        _emptyOpen = false;
      } else if (sign != null) {
        final joins = sign != '==';
        endPhrase(beforeSign: joins);
        _separate(word.start, sign: true);
        final spaced = _out.isNotEmpty && !_out.last.text.endsWith(' ') && !(_open && _emptyOpen);
        _write('${spaced ? ' ' : ''}$sign ', CodeKind.operator, word.start, word.end);
        _afterSign = true;
        _besideSign = joins;
        _emptyOpen = false;
      } else {
        phrase.add(word);
      }
    }
    endPhrase();
    _close();
    if (_out.isNotEmpty && _out.last.text.endsWith(' ')) {
      final last = _out.removeLast();
      _out.add(CodeToken(last.text.trimRight(), last.kind, last.start, last.end));
    }
    return _out;
  }

  /// && or || came just before.
  bool _besideSign = false;

  /// Whether && or || is the next word after [i].
  bool _signNext(int i) {
    final next = _parts.skip(i).whereType<_Word>().firstOrNull;
    return next != null && next.own && const {'&&', '||'}.contains(_signs[next.text]);
  }

  /// The same word from [i] on, whatever commas are between.
  List<_Word> _repeats(int i) {
    final word = _parts[i] as _Word;
    return [word, ..._parts.skip(i + 1).whereType<_Word>().takeWhile((w) => w.text == word.text)];
  }

  void _repeat(List<_Word> words) {
    _write(words.first.key, CodeKind.call, words.first.start, words.first.end);
    _write('.', CodeKind.punctuation, words.first.end);
    _write('repeat', CodeKind.keyword, words.first.end);
    _write('(', CodeKind.punctuation, words.first.end);
    _write('${words.length}', CodeKind.number, words.first.end, words.last.end, [for (final w in words) w.start]);
    _write(')', CodeKind.punctuation, words.last.end);
  }

  /// a(), a.b(), a.b(c) or a.b(c, d, …); one word against a sign stands alone.
  void _phrase(List<_Word> words, {required bool bare}) {
    CodeKind kind(_Word w, CodeKind other) => RegExp(r'^[\d.,]+$').hasMatch(w.text) ? CodeKind.number : other;
    for (final (i, w) in words.indexed) {
      if (i > 0) _write(i == 1 ? '.' : (i == 2 ? '(' : ', '), CodeKind.punctuation, w.start);
      final called = i == (words.length == 1 ? 0 : 1);
      _write(w.key, kind(w, called && !bare ? CodeKind.call : CodeKind.argument), w.start, w.end);
    }
    if (bare) return;
    _write(words.length < 3 ? '()' : ')', CodeKind.punctuation, words.last.end);
  }

  /// A longer phrase, taken apart by its little words: who does what (`i.dontKnow`), with whatever leans on a word in one
  /// name, things as strings, what links chained and clauses nested as functions. No call takes more than two things.
  void _statement(List<_Word> words) {
    bool among(Set<String> set, int i) => i < words.length && words[i].own && set.contains(words[i].key);
    if (![for (var i = 0; i < words.length; i++) i]
        .any((i) => [_clauses, _links, _subjects, _things, _leaning].any((set) => among(set, i)))) {
      shapeless = true;
    }
    // 0: a name comes next, 1: there is one, 2: there is a call.
    var place = 0, things = 0, open = false, depth = 0;

    void name(int from, int to, CodeKind kind) {
      for (var i = from; i < to; i++) {
        final w = words[i];
        final text = i == from ? w.key : '${w.key[0].toUpperCase()}${w.key.substring(1)}';
        _write(text, kind, w.start, w.end, const [], i > from);
      }
    }

    void string(int from, int to) {
      _write('"', CodeKind.string, words[from].start);
      for (var i = from; i < to; i++) {
        _write('${i > from ? ' ' : ''}${words[i].text}', CodeKind.string, words[i].start, words[i].end, const [], true);
      }
      _write('"', CodeKind.string, _now, null, const [], true);
    }

    void endCall() {
      if (place == 2) _write(open ? ')' : '()', CodeKind.punctuation, _now);
      open = false;
      things = 0;
    }

    void call(int from, int to) {
      endCall();
      _write('.', CodeKind.punctuation, words[from].start);
      name(from, to, CodeKind.call);
      place = 2;
    }

    void give(Duration at) {
      _write(open ? ', ' : '(', CodeKind.punctuation, at);
      open = true;
    }

    var i = 0;
    while (i < words.length) {
      final last = i == words.length - 1;
      final clause = place > 0 && !last && among(_clauses, i);
      if (depth < 3 && (clause || place > 0 && i > 1 && !last && among(_subjects, i))) {
        give(words[i].start);
        if (clause) {
          name(i, i + 1, CodeKind.argument);
          i++;
        } else {
          _write('()', CodeKind.punctuation, words[i].start);
        }
        _write(' => ', CodeKind.operator, _now);
        depth++;
        place = things = 0;
        open = false;
        continue;
      }
      if (place > 0 && !last && (clause || among(_links, i))) {
        call(i, i + 1);
        i++;
        continue;
      }
      // A word with those that lean on it, three at most.
      final thing = among(_things, i);
      var to = i + 1;
      while (to < words.length && to - i < 3 && (among(_things, to - 1) || among(_leaning, to - 1))) {
        if (among(_clauses, to) || among(_links, to) || among(_subjects, to)) break;
        to++;
      }
      if (place == 0) {
        name(i, to, CodeKind.argument);
        place = 1;
      } else if (place == 1 || things == 2) {
        call(i, to);
      } else {
        give(words[i].start);
        thing && to - i > 1 ? string(i, to) : name(i, to, CodeKind.argument);
        things++;
      }
      i = to;
    }
    if (place == 1 && depth == 0) _write('()', CodeKind.punctuation, _now);
    endCall();
    for (; depth > 0; depth--) {
      _write(')', CodeKind.punctuation, _now);
    }
  }
}
