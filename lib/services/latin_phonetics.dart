/// Offline phonetic reading guide for foreign Latin-script languages that are
/// hard to pronounce from spelling alone (French, German, Spanish, Portuguese,
/// Italian, Vietnamese, Turkish, Polish, and accented European scripts).
abstract final class LatinPhonetics {
  /// Non-ASCII Latin letters (diacritics, ligatures, Vietnamese vowels, etc.).
  static final _accentedLatin = RegExp(
    r'[À-ÖØ-öø-ÿĀ-ɏḀ-ỿ]',
  );

  /// Languages whose Latin spelling is already transparent or shouldn't get a
  /// phonetic guide when not requested as a foreign script.
  static const _skipLangs = {'en', 'id', 'ms', 'tl', 'fil', 'jv', 'su'};

  /// Languages with dedicated phonetic rules here.
  static const supportedLanguages = {
    'fr', 'de', 'es', 'pt', 'it', 'vi', 'tr', 'pl', 'cs', 'sk', 'ro', 'hu', 'nl', 'sv', 'no', 'da', 'fi',
  };

  /// Whether [text] likely contains a foreign Latin-script language that benefits
  /// from a Pronunciation toggle (diacritics or distinct foreign markers).
  static bool likelyForeignLatin(String text) {
    if (_accentedLatin.hasMatch(text)) return true;
    return detectLanguage(text) != null;
  }

  /// Lightweight local language hint when no server `detectedLang` is available.
  static String? detectLanguage(String text) {
    final lower = text.toLowerCase();
    // Vietnamese: unique horn/breve/dot-below/d-bar letters.
    if (RegExp(r'[đơưăạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỷỹ]').hasMatch(lower)) return 'vi';
    // Polish: unique ł, ą, ę, ś, ć, ź, ż, ń.
    if (RegExp(r'[łąęśćźżń]').hasMatch(lower)) return 'pl';
    // Turkish: unique ğ, ş, ı.
    if (RegExp(r'[ğşı]').hasMatch(lower)) return 'tr';
    // German: ß or umlauts + common German function words.
    if (lower.contains('ß') || RegExp(r'\b(ich|nicht|und|dich|mich|liebe|über|schön|für)\b').hasMatch(lower)) {
      return 'de';
    }
    // Portuguese: ã, õ, ç + common Portuguese words.
    if (RegExp(r'[ãõ]').hasMatch(lower) || RegExp(r'\b(você|não|coração|saudade|também|então)\b').hasMatch(lower)) {
      return 'pt';
    }
    // Spanish: ñ, ¿, ¡ or common Spanish words.
    if (RegExp(r'[ñ¿¡]').hasMatch(lower) ||
        RegExp(r'\b(quiero|corazón|siempre|contigo|noche|amor|porque|eres)\b').hasMatch(lower)) {
      return 'es';
    }
    // French: œ, ç, è, ê, ù or common French words.
    if (RegExp(r"[œæ]|c'est|j'ai|t'aime").hasMatch(lower) ||
        RegExp(r'\b(je|vous|nous|avec|dans|pour|toujours|jamais|amour|beaucoup|merci|très|être)\b').hasMatch(lower)) {
      return 'fr';
    }
    // Italian: common Italian words.
    if (RegExp(r'\b(sono|sempre|amore|cuore|perché|voglio|notte|tutto|anche|senza)\b').hasMatch(lower)) {
      return 'it';
    }
    if (_accentedLatin.hasMatch(lower)) return 'accented';
    return null;
  }

  /// Phonetic reading guide for [line] in [lang] (ISO 639-1 code like `fr`, `de`,
  /// `es`, `vi`, `tr`, `pl`, `pt`, `it`). Returns null when [lang] is the reader's
  /// own language, English/Indonesian, or when the result adds nothing to [line].
  static String? pronounce(String line, {String? lang, String? targetLanguage}) {
    final code = (lang ?? detectLanguage(line))?.split('-').first.toLowerCase();
    if (code == null || _skipLangs.contains(code)) return null;
    if (targetLanguage != null && code == targetLanguage.split('-').first.toLowerCase()) return null;
    if (!supportedLanguages.contains(code) && code != 'accented') return null;

    final out = switch (code) {
      'fr' => _french(line),
      'de' => _german(line),
      'es' => _spanish(line),
      'pt' => _portuguese(line),
      'it' => _italian(line),
      'vi' => _vietnamese(line),
      'tr' => _turkish(line),
      'pl' => _polish(line),
      _ => _genericAccented(line),
    };
    final cleaned = out.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == line.trim().toLowerCase()) return null;
    return cleaned;
  }

  static String _mapWords(String line, String Function(String word) convert) {
    return line.replaceAllMapped(RegExp(r"[\p{L}’']+", unicode: true), (m) => convert(m.group(0)!));
  }

  static String _french(String line) {
    const common = {
      'je': 'zhe', 'tu': 'tu', 'il': 'il', 'elle': 'el', 'on': 'ong',
      'nous': 'nu', 'vous': 'vu', 'ils': 'il', 'elles': 'el',
      'le': 'le', 'la': 'la', 'les': 'le', 'un': 'ang', 'une': 'un', 'des': 'de',
      'du': 'du', 'de': 'de', 'et': 'e', 'est': 'e', 'es': 'e', 'suis': 'swi',
      'sont': 'song', 'mais': 'me', 'ou': 'u', 'où': 'u', 'qui': 'ki', 'que': 'ke',
      'quoi': 'kwa', 'ne': 'ne', 'pas': 'pa', 'plus': 'plu', 'dans': 'dang',
      'sur': 'sur', 'pour': 'pur', 'avec': 'avek', 'sans': 'sang', 'tout': 'tu',
      'tous': 'tu', 'toute': 'tut', 'moi': 'mwa', 'toi': 'twa', 'soi': 'swa',
      'lui': 'lwi', 'oui': 'wi', 'non': 'nong', 'bien': 'byang', 'rien': 'ryang',
      'mon': 'mong', 'ton': 'tong', 'son': 'song', 'mes': 'me', 'tes': 'te', 'ses': 'se',
      'ces': 'se', 'ce': 'se', 'cette': 'set', 'au': 'o', 'aux': 'o',
      "c'est": 'se', "j'ai": 'zhe', "t'aime": 'tem', "j'aime": 'zhem',
      "d'un": 'dang', "d'une": 'dun', "n'est": 'ne', "qu'on": 'kong', "qu'il": 'kil',
      'beaucoup': 'boku', 'toujours': 'tuzhur', 'jamais': 'zhame', 'amour': 'amur',
      'coeur': 'keur', 'cœur': 'keur', 'nuit': 'nwi', 'jour': 'zhur', 'vie': 'vi',
      'veux': 'veu', 'peux': 'peu', 'fais': 'fe', 'sais': 'se', 'vais': 've',
      'merci': 'mersi', 'très': 'tre', 'être': 'etre', 'temps': 'tang', 'monde': 'mongd',
    };
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase().replaceAll('’', "'");
      if (common[w] case final hit?) return hit;
      // Handle French elisions like l'amour -> l' + amur, t'aime -> t' + em
      if (w.contains("'")) {
        final parts = w.split("'");
        if (parts.length == 2 && parts[0].length <= 2 && parts[1].isNotEmpty) {
          final prefix = switch (parts[0]) {
            'j' => 'zh',
            'c' => 's',
            'qu' => 'k',
            _ => parts[0],
          };
          final rest = common[parts[1]] ?? _frenchWord(parts[1]);
          return '$prefix$rest';
        }
      }
      return _frenchWord(w);
    });
  }

  static String _frenchWord(String w) {
    w = w
        .replaceAll('eaux', 'o')
        .replaceAll('eau', 'o')
        .replaceAll('œu', 'eu')
        .replaceAll('oeu', 'eu')
        .replaceAll('œ', 'e')
        .replaceAll('tion', 'syong')
        .replaceAll('sion', 'zyong')
        .replaceAll('ille', 'iy')
        .replaceAll('gn', 'ny')
        .replaceAll('ch', 'sh')
        .replaceAll('ph', 'f')
        .replaceAll('qu', 'k')
        .replaceAll('ou', 'u')
        .replaceAll('oi', 'wa')
        .replaceAll('au', 'o')
        .replaceAll('ai', 'e')
        .replaceAll('ei', 'e')
        .replaceAll('ç', 's')
        .replaceAll('j', 'zh')
        .replaceAll(RegExp(r'g(?=[eiyéèêë])'), 'zh')
        .replaceAll(RegExp(r'c(?=[eiyéèêë])'), 's')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[àâ]'), 'a')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ô]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll(RegExp(r'^h'), '');
    // Nasal endings
    w = w
        .replaceAll(RegExp(r'on(?=[bcdfghjklmnpqrstvwxz]|$)'), 'ong')
        .replaceAll(RegExp(r'an(?=[bcdfghjklmnpqrstvwxz]|$)'), 'ang')
        .replaceAll(RegExp(r'en(?=[bcdfghjklmnpqrstvwxz]|$)'), 'ang')
        .replaceAll(RegExp(r'in(?=[bcdfghjklmnpqrstvwxz]|$)'), 'ang');
    // Drop common silent final consonant/e on longer words
    if (w.length > 3 && RegExp(r'[stxzdp]$').hasMatch(w)) {
      w = w.substring(0, w.length - 1);
    } else if (w.length > 3 && w.endsWith('e') && !w.endsWith('eu')) {
      w = w.substring(0, w.length - 1);
    }
    return w;
  }

  static String _german(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('tsch', 'ch')
          .replaceAll('sch', 'sh')
          .replaceAll('ch', 'kh')
          .replaceAll('ck', 'k')
          .replaceAll('qu', 'kv')
          .replaceAll('ph', 'f')
          .replaceAll('ß', 'ss')
          .replaceAll('äu', 'oi')
          .replaceAll('eu', 'oi')
          .replaceAll('ei', 'ai')
          .replaceAll('ie', 'i')
          .replaceAll('ä', 'e')
          .replaceAll('ö', 'oe')
          .replaceAll('ü', 'u')
          .replaceAll(RegExp(r'^sp'), 'shp')
          .replaceAll(RegExp(r'^st'), 'sht')
          .replaceAll('j', 'y')
          .replaceAll('w', 'v')
          .replaceAll('v', 'f')
          .replaceAll('z', 'ts');
      return w;
    });
  }

  static String _spanish(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('ll', 'y')
          .replaceAll('ñ', 'ny')
          .replaceAll('que', 'ke')
          .replaceAll('qui', 'ki')
          .replaceAll('gue', 'ge')
          .replaceAll('gui', 'gi')
          .replaceAll('ge', 'he')
          .replaceAll('gi', 'hi')
          .replaceAll('j', 'h')
          .replaceAll(RegExp(r'c(?=[eiéí])'), 's')
          .replaceAll('z', 's')
          .replaceAll(RegExp(r'^h'), '')
          .replaceAll('á', 'a')
          .replaceAll('é', 'e')
          .replaceAll('í', 'i')
          .replaceAll('ó', 'o')
          .replaceAll(RegExp(r'[úü]'), 'u');
      return w;
    });
  }

  static String _portuguese(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('lh', 'ly')
          .replaceAll('nh', 'ny')
          .replaceAll('ch', 'sh')
          .replaceAll('qu', 'k')
          .replaceAll('ão', 'aung')
          .replaceAll('ões', 'oings')
          .replaceAll('ç', 's')
          .replaceAll('j', 'zh')
          .replaceAll(RegExp(r'g(?=[eiéêí])'), 'zh')
          .replaceAll(RegExp(r'c(?=[eiéêí])'), 's')
          .replaceAll('rr', 'h')
          .replaceAll(RegExp(r'^r'), 'h')
          .replaceAll(RegExp(r'[áàâã]'), 'a')
          .replaceAll(RegExp(r'[éê]'), 'e')
          .replaceAll('í', 'i')
          .replaceAll(RegExp(r'[óôõ]'), 'o')
          .replaceAll('ú', 'u');
      return w;
    });
  }

  static String _italian(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('gli', 'lyi')
          .replaceAll('gn', 'ny')
          .replaceAll('sce', 'she')
          .replaceAll('sci', 'shi')
          .replaceAll('che', 'ke')
          .replaceAll('chi', 'ki')
          .replaceAll('ghe', 'ge')
          .replaceAll('ghi', 'gi')
          .replaceAll('ce', 'che')
          .replaceAll('ci', 'chi')
          .replaceAll('ge', 'je')
          .replaceAll('gi', 'ji')
          .replaceAll('zz', 'ts')
          .replaceAll('z', 'ts')
          .replaceAll(RegExp(r'[àá]'), 'a')
          .replaceAll(RegExp(r'[èé]'), 'e')
          .replaceAll(RegExp(r'[ìí]'), 'i')
          .replaceAll(RegExp(r'[òó]'), 'o')
          .replaceAll(RegExp(r'[ùú]'), 'u');
      return w;
    });
  }

  static String _vietnamese(String line) {
    return _mapWords(line, (raw) {
      var w = _stripVietnameseDiacritics(raw.toLowerCase());
      w = w
          .replaceAll('ngh', 'ng')
          .replaceAll('nh', 'ny')
          .replaceAll('ph', 'f')
          .replaceAll('qu', 'kw')
          .replaceAll(RegExp(r'^gi'), 'z')
          .replaceAll(RegExp(r'^tr'), 'ch')
          .replaceAll(RegExp(r'^x'), 's')
          .replaceAll(RegExp(r'^c(?![h])'), 'k');
      return w;
    });
  }

  static String _turkish(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('ç', 'ch')
          .replaceAll('ş', 'sh')
          .replaceAll('c', 'j')
          .replaceAll('ğ', '')
          .replaceAll('ı', 'i')
          .replaceAll('İ', 'i')
          .replaceAll('ö', 'oe')
          .replaceAll('ü', 'u')
          .replaceAll('j', 'zh');
      return w;
    });
  }

  static String _polish(String line) {
    return _mapWords(line, (raw) {
      var w = raw.toLowerCase();
      w = w
          .replaceAll('szcz', 'shch')
          .replaceAll('cz', 'ch')
          .replaceAll('sz', 'sh')
          .replaceAll('rz', 'zh')
          .replaceAll('dż', 'j')
          .replaceAll('dź', 'j')
          .replaceAll('dz', 'j')
          .replaceAll('ch', 'kh')
          .replaceAll('ż', 'zh')
          .replaceAll('ź', 'zh')
          .replaceAll('ś', 'sh')
          .replaceAll('ć', 'ch')
          .replaceAll('ń', 'ny')
          .replaceAll('ł', 'w')
          .replaceAll('ó', 'u')
          .replaceAll('ą', 'ong')
          .replaceAll('ę', 'eng')
          .replaceAll('w', 'v')
          .replaceAll('j', 'y')
          .replaceAll(RegExp(r'c(?!h)'), 'ts');
      return w;
    });
  }

  static String _genericAccented(String line) {
    return _stripDiacritics(
      line
          .replaceAll('š', 'sh')
          .replaceAll('Š', 'Sh')
          .replaceAll('č', 'ch')
          .replaceAll('Č', 'Ch')
          .replaceAll('ž', 'zh')
          .replaceAll('Ž', 'Zh')
          .replaceAll('ř', 'rzh')
          .replaceAll('ş', 'sh')
          .replaceAll('ș', 'sh')
          .replaceAll('ţ', 'ts')
          .replaceAll('ț', 'ts')
          .replaceAll('ø', 'oe')
          .replaceAll('æ', 'ae')
          .replaceAll('ß', 'ss'),
    );
  }

  static String _stripVietnameseDiacritics(String s) {
    const map = {
      'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a',
      'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
      'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a',
      'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e',
      'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e',
      'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i',
      'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o',
      'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
      'ù': 'u', 'ú': 'u', 'ủ': 'u', 'ũ': 'u', 'ụ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u',
      'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ỵ': 'y',
      'đ': 'd',
    };
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      b.write(map[s[i]] ?? s[i]);
    }
    return b.toString();
  }

  static String _stripDiacritics(String s) {
    const map = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ă': 'a', 'ą': 'a',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ę': 'e', 'ě': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i',
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ő': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ű': 'u', 'ů': 'u',
      'ý': 'y', 'ÿ': 'y', 'ñ': 'ny', 'ç': 's', 'ć': 'ch', 'ś': 'sh', 'ź': 'zh', 'ż': 'zh', 'ł': 'w', 'đ': 'd',
    };
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      b.write(map[ch] ?? map[ch.toLowerCase()] ?? ch);
    }
    return b.toString();
  }
}
