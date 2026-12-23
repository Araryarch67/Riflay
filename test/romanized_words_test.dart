import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/romanized_words.dart';

void main() {
  for (final (words, line, parts) in const [
    (['その先に', '今', '立ち上がる手', 'を'], 'sono saki ni ima tachiagaru te wo', ['sono saki ni', 'ima', 'tachiagaru te', 'wo']),
    (
      ['ただ', '追いかけ', 'て', 'ただ', '追いかけ', 'て'],
      'tada oikakete tada oikakete',
      ['tada', 'oikake', 'te', 'tada', 'oikake', 'te'],
    ),
    (
      ['誰より', 'も', '強く在りたいと', '願う', '君の'],
      'dare yori mo tsuyoku aritai to negau kimi no',
      ['dare yori', 'mo', 'tsuyoku aritai to', 'negau', 'kimi no'],
    ),
    (['深く', '深く', '落ちこん', 'で'], 'fukaku fukaku ochikonde', ['fukaku', 'fukaku', 'ochikon', 'de']),
    (
      ['今はた', 'だ', '仄暗い', '夜の', '底に'],
      'ima wa tada honogurai yoru no soko ni',
      ['ima wa ta', 'da', 'honogurai', 'yoru no', 'soko ni'],
    ),
    (['東京', 'タワー'], 'Tōkyō tawā', ['Tōkyō', 'tawā']),
    (['사랑해요 ', '너를'], 'saranghaeyo neoreul', ['saranghaeyo', 'neoreul']),
    (['我', '爱', '你'], 'wǒ ài nǐ', ['wǒ', 'ài', 'nǐ']),
    (['君と', 'dance ', 'all ', 'night'], 'kimi to dance all night', ['kimi to', 'dance', 'all', 'night']),
  ]) {
    test('$line follows its words', () => expect(romanizedWords(words, line), parts));
  }

  test('nothing to line up gives empty parts, never a throw', () {
    expect(romanizedWords(const [], 'la'), isEmpty);
    expect(romanizedWords(const ['君', '…'], ''), ['', '']);
    expect(romanizedWords(const ['♪', '!'], 'x'), hasLength(2));
  });
}
