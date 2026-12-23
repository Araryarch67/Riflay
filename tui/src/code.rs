//! Lyrics written as code: `I love you` is `i.love(you)`. The same rules as the app's lib/services/lyric_code.dart, as
//! the terminal also runs without the app; test/fixtures/lyric_code.json holds both to the same results.

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Call,
    Argument,
    Str,
    Keyword,
    Operator,
    Punctuation,
    Number,
    Comment,
}

/// A piece of a line's code, and when it is typed (ms). A sign takes the time of the word it belongs to.
#[derive(Clone, Debug)]
pub struct Token {
    pub text: String,
    pub kind: Kind,
    pub start: u64,
    pub end: u64,
    /// The number in `la.repeat(4)`: when each of the repeats is sung, so it can count along.
    pub counts: Vec<u64>,
    /// Goes on from the token before it, as `Know` in `dontKnow`.
    pub joined: bool,
}

impl Token {
    pub fn text_at(&self, at: u64) -> String {
        if self.counts.is_empty() {
            return self.text.clone();
        }
        self.counts
            .iter()
            .filter(|c| **c <= at)
            .count()
            .max(1)
            .to_string()
    }
}

/// A sung word (its own trailing space included) from when to when.
#[derive(Clone, Debug)]
pub struct Sung {
    pub text: String,
    pub start: u64,
    pub end: u64,
}

fn sign_of(word: &str) -> Option<&'static str> {
    Some(match word {
        "and" | "dan" | "&" => "&&",
        "or" | "atau" => "||",
        "is" | "adalah" => "==",
        "not" | "never" | "bukan" | "tidak" => "!",
        _ => return None,
    })
}

fn keyword_of(word: &str) -> Option<&'static str> {
    Some(match word {
        "if" | "jika" => "if",
        "while" => "while",
        "for" => "for",
        _ => return None,
    })
}

/// Words that open a clause (`where => …`).
const CLAUSES: &[&str] = &[
    "when",
    "where",
    "what",
    "why",
    "how",
    "who",
    "that",
    "because",
    "cause",
    "cuz",
    "until",
    "till",
    "than",
    "but",
    "so",
    "yang",
    "karena",
    "saat",
    "ketika",
    "kalau",
    "bila",
    "agar",
    "supaya",
    "hingga",
    "sampai",
    "tapi",
    "tetapi",
    "namun",
    "bahwa",
    "apa",
    "siapa",
    "mengapa",
    "kenapa",
    "bagaimana",
];

/// Words that link (`.in(…)`).
const LINKS: &[&str] = &[
    "to", "in", "on", "at", "of", "with", "from", "by", "into", "through", "without", "under",
    "over", "like", "about", "around", "along", "behind", "between", "before", "after", "di", "ke",
    "dari", "dengan", "untuk", "pada", "dalam", "tanpa", "oleh", "seperti", "tentang", "sejak",
    "bersama",
];

/// Words that begin a sentence of their own.
const SUBJECTS: &[&str] = &[
    "i", "im", "ive", "ill", "we", "were", "weve", "well", "he", "hes", "she", "shes", "they",
    "theyre",
];

/// Words that name a thing (`"the river"`).
const THINGS: &[&str] = &[
    "the", "a", "an", "my", "your", "his", "our", "their", "this", "these", "those", "every",
    "all", "some", "no", "sebuah", "seorang", "sang", "si", "para", "semua", "setiap", "segala",
];

/// Words that lean on the next (`dontKnow`).
const LEANING: &[&str] = &[
    "dont", "doesnt", "didnt", "cant", "couldnt", "wont", "wouldnt", "shouldnt", "shouldve",
    "couldve", "wouldve", "aint", "isnt", "wasnt", "havent", "will", "would", "should", "could",
    "can", "may", "might", "must", "gonna", "wanna", "gotta", "have", "has", "had", "been", "be",
    "was", "are", "am", "do", "does", "did", "just", "still", "always", "too", "very", "let",
    "ingin", "akan", "mau", "bisa", "harus", "sudah", "telah", "sedang", "masih", "pernah",
    "jangan", "takkan", "tak", "selalu", "hanya", "sangat", "terlalu", "paling", "biar", "biarkan",
];

fn latin(c: char) -> bool {
    c.is_ascii_alphabetic()
        || matches!(c, 'ª' | 'º' | '\u{c0}'..='\u{2b8}' | '\u{1d00}'..='\u{1dbf}' | '\u{1e00}'..='\u{1eff}'
            | '\u{2c60}'..='\u{2c7f}' | '\u{a720}'..='\u{a7ff}' | '\u{ff21}'..='\u{ff3a}' | '\u{ff41}'..='\u{ff5a}')
}

pub fn non_latin(text: &str) -> bool {
    text.chars().any(|c| c.is_alphabetic() && !latin(c))
}

fn bracket(c: char) -> bool {
    matches!(c, '(' | ')' | '[' | ']' | '{' | '}' | '‚' | '„' | '\u{3008}'..='\u{3011}' | '\u{3014}'..='\u{301b}'
        | '\u{301d}'..='\u{301f}' | '（' | '）' | '［' | '］' | '｛' | '｝' | '｟' | '｠' | '｢' | '｣')
}

fn apostrophe(c: char) -> bool {
    matches!(c, '\'' | '’' | '‘')
}

fn punctuation(c: char) -> bool {
    (c.is_ascii_punctuation() && !"$+<=>^`|~".contains(c))
        || bracket(c)
        || matches!(c, '¡' | '§' | '«' | '¶' | '·' | '»' | '¿' | '\u{2010}'..='\u{2027}' | '\u{2030}'..='\u{2043}'
            | '\u{2045}'..='\u{2051}' | '\u{2053}'..='\u{205e}' | '、' | '。' | '〃' | '・' | '！' | '？' | '，'
            | '．' | '：' | '；' | '＆' | '＇' | '＂' | '｡' | '､' | '･')
}

#[derive(Clone)]
struct Word {
    text: String,
    start: u64,
    end: u64,
    /// In the song's own letters: a pronunciation that happens to read "dan" or "is" is no sign.
    own: bool,
}

impl Word {
    /// Without its apostrophes, as a name in code has none.
    fn key(&self) -> String {
        self.text.chars().filter(|c| !apostrophe(*c)).collect()
    }
    fn among(&self, set: &[&str]) -> bool {
        self.own && set.contains(&self.key().as_str())
    }
}

/// Ordered by strength: of several in a row the strongest counts.
#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum Break {
    Space,
    Pause,
    Comma,
    Question,
}

enum Part {
    Word(Word),
    Between(Break),
}

/// A line as code. One in another script is written as it is said ([said]) with the original as a comment; what can't be
/// code is a comment whole.
pub fn lyric_code(words: &[Sung], said: Option<&str>) -> Vec<Token> {
    let original = words.iter().map(|w| w.text.as_str()).collect::<String>();
    let foreign = non_latin(&original);
    let said = said.filter(|s| foreign && !s.trim().is_empty());
    let (Some(first), Some(last)) = (words.first(), words.last()) else {
        return vec![];
    };
    if foreign && said.is_none() {
        return comment(words);
    }
    let mut parts = vec![];
    match said {
        Some(s) => chunks(&mut parts, s, first.start, last.end, false),
        None => {
            for w in words {
                chunks(&mut parts, &w.text, w.start, w.end, true);
            }
        }
    }
    let mut writer = Writer::new(parts);
    writer.finish();
    if !foreign && writer.shapeless {
        return comment(words);
    }
    let mut code = writer.out;
    if foreign && let Some(end) = code.last().map(|t| t.end) {
        code.push(Token {
            text: format!("  // {}", original.trim()),
            kind: Kind::Comment,
            start: end,
            end,
            counts: vec![],
            joined: false,
        });
    }
    code
}

fn comment(words: &[Sung]) -> Vec<Token> {
    let token = |text: String, start, end| Token {
        text,
        kind: Kind::Comment,
        start,
        end,
        counts: vec![],
        joined: false,
    };
    let mut out = vec![token("// ".into(), words[0].start, words[0].start)];
    for (i, w) in words.iter().enumerate() {
        let text = if i + 1 == words.len() {
            w.text.trim_end()
        } else {
            &w.text
        };
        out.push(token(text.to_string(), w.start, w.end));
    }
    out
}

/// Several words in one timed piece share its time by their length.
fn chunks(parts: &mut Vec<Part>, text: &str, start: u64, end: u64, own: bool) {
    let letters = text
        .split_whitespace()
        .map(|c| c.chars().count() as u64)
        .sum::<u64>()
        .max(1);
    let time = |n: u64| start + end.saturating_sub(start) * n / letters;
    let mut before = 0;
    for chunk in text.split_whitespace() {
        let from = time(before);
        before += chunk.chars().count() as u64;
        // Brackets never reach the code, where one sung alone would be left open.
        for (i, piece) in chunk.split(bracket).enumerate() {
            if i > 0 {
                parts.push(Part::Between(Break::Space));
            }
            word(parts, piece, from, time(before), own);
        }
    }
}

fn word(parts: &mut Vec<Part>, text: &str, start: u64, end: u64, own: bool) {
    let loose = |c: char| punctuation(c) && !apostrophe(c) && c != '&';
    let mut core = text.trim_matches(loose);
    // 'quoted', but not 'cause or lovin'.
    if core.chars().count() > 1 && core.starts_with(apostrophe) && core.ends_with(apostrophe) {
        let mut c = core.chars();
        c.next();
        c.next_back();
        core = c.as_str();
    }
    if core.chars().all(apostrophe) {
        breaks(parts, text);
        return;
    }
    let lead = text.len() - text.trim_start_matches(loose).len();
    breaks(parts, &text[..lead]);
    parts.push(Part::Word(Word {
        text: core.to_lowercase(),
        start,
        end,
        own,
    }));
    breaks(parts, &text[text.trim_end_matches(loose).len()..]);
}

fn breaks(parts: &mut Vec<Part>, marks: &str) {
    let has = |set: &str| marks.chars().any(|c| set.contains(c));
    if has("?？") {
        parts.push(Part::Between(Break::Question));
    } else if has(",，、") {
        parts.push(Part::Between(Break::Comma));
    } else if has(".;:!…。！；：–—-") {
        parts.push(Part::Between(Break::Pause));
    }
}

struct Writer {
    parts: Vec<Part>,
    out: Vec<Token>,
    /// A phrase was only words in a row, in no known language or order: any code of it is a guess.
    shapeless: bool,
    now: u64,
    /// What waits to be written before the next word, and only then.
    pending: Option<Break>,
    /// An if, while or for whose bracket is open, and whether nothing is in it yet.
    open: bool,
    empty_open: bool,
    /// The last thing written is a sign that the next word stands against.
    after_sign: bool,
    /// && or || came just before.
    beside_sign: bool,
}

impl Writer {
    fn new(parts: Vec<Part>) -> Writer {
        Writer {
            parts,
            out: vec![],
            shapeless: false,
            now: 0,
            pending: None,
            open: false,
            empty_open: false,
            after_sign: false,
            beside_sign: false,
        }
    }

    fn write(&mut self, text: impl Into<String>, kind: Kind, start: u64, end: u64) {
        self.token(text, kind, start, end, vec![], false);
    }

    fn token(
        &mut self,
        text: impl Into<String>,
        kind: Kind,
        start: u64,
        end: u64,
        counts: Vec<u64>,
        joined: bool,
    ) {
        // Badly timed words never make the code run backwards.
        let start = start.max(self.now);
        let end = end.max(start);
        self.out.push(Token {
            text: text.into(),
            kind,
            start,
            end,
            counts,
            joined,
        });
        self.now = end;
    }

    fn mark(&mut self, text: &str, at: u64) {
        self.write(text, Kind::Punctuation, at, at);
    }

    fn close(&mut self) {
        if self.open {
            self.mark(")", self.now);
        }
        self.open = false;
    }

    /// Writes what separates the next piece, sung at [at], from the one before.
    fn separate(&mut self, at: u64) {
        let pending = self.pending.take();
        if self.out.is_empty() || self.after_sign || (self.open && self.empty_open) {
            return;
        }
        if pending == Some(Break::Comma) {
            self.close();
            self.write("->", Kind::Operator, at, at);
            return;
        }
        if pending == Some(Break::Pause) {
            self.close();
            self.mark(";", self.now);
        }
        self.mark(" ", at);
    }

    fn end_phrase(&mut self, phrase: &mut Vec<Word>, before_sign: bool) {
        let Some(first) = phrase.first() else { return };
        let bare = phrase.len() == 1 && (before_sign || self.beside_sign);
        self.separate(first.start);
        if phrase.len() > 4 || (phrase.len() > 2 && phrase.iter().skip(1).any(|w| w.among(THINGS)))
        {
            self.statement(phrase);
        } else {
            self.phrase(phrase, bare);
        }
        phrase.clear();
        self.settle();
    }

    fn settle(&mut self) {
        self.after_sign = false;
        self.beside_sign = false;
        self.empty_open = false;
    }

    fn ends_with(&self, end: &str) -> bool {
        self.out.last().is_some_and(|t| t.text.ends_with(end))
    }

    fn finish(&mut self) {
        let parts = std::mem::take(&mut self.parts);
        let word_at = |i: usize| match parts.get(i) {
            Some(Part::Word(w)) => Some(w),
            _ => None,
        };
        let mut phrase: Vec<Word> = vec![];
        let mut i = 0;
        while i < parts.len() {
            let word = match &parts[i] {
                Part::Between(kind) => {
                    let joins = (i..parts.len()).find_map(word_at).is_some_and(|w| {
                        w.own && matches!(sign_of(&w.text), Some("&&") | Some("||"))
                    });
                    self.end_phrase(&mut phrase, *kind != Break::Question && joins);
                    if *kind == Break::Question {
                        if !self.out.is_empty()
                            && !self.after_sign
                            && !self.ends_with("?")
                            && !(self.open && self.empty_open)
                        {
                            self.write("?", Kind::Operator, self.now, self.now);
                        }
                        self.pending.get_or_insert(Break::Space);
                    } else if self.pending.is_none_or(|p| *kind > p) {
                        self.pending = Some(*kind);
                    }
                    i += 1;
                    continue;
                }
                Part::Word(w) => w,
            };
            // The same word from here on, whatever commas are between.
            let repeats: Vec<usize> = (i..parts.len())
                .filter(|j| word_at(*j).is_some())
                .take_while(|j| word_at(*j).is_some_and(|w| w.text == word.text))
                .collect();
            if repeats.len() > 2 {
                self.end_phrase(&mut phrase, false);
                self.separate(word.start);
                let sung: Vec<&Word> = repeats.iter().filter_map(|j| word_at(*j)).collect();
                self.repeat(&sung);
                self.settle();
                i = repeats[repeats.len() - 1] + 1;
                continue;
            }
            i += 1;
            let sign = sign_of(&word.text).filter(|_| word.own);
            if let Some(keyword) = keyword_of(&word.text).filter(|_| word.own) {
                self.end_phrase(&mut phrase, false);
                if !(self.open && self.empty_open) {
                    self.separate(word.start);
                }
                if self.open {
                    let space = self.out.last().is_some_and(|t| t.text == " ");
                    if space {
                        self.out.pop();
                    }
                    self.close();
                    if space || !self.after_sign {
                        self.mark(" ", word.start);
                    }
                }
                self.write(keyword, Kind::Keyword, word.start, word.end);
                self.mark(" (", word.end);
                self.settle();
                self.open = true;
                self.empty_open = true;
            } else if sign == Some("!") {
                self.end_phrase(&mut phrase, false);
                self.separate(word.start);
                self.write("!", Kind::Operator, word.start, word.end);
                self.after_sign = true;
                self.empty_open = false;
            } else if let Some(sign) = sign {
                let joins = sign != "==";
                self.end_phrase(&mut phrase, joins);
                self.pending = None;
                let spaced =
                    !self.out.is_empty() && !self.ends_with(" ") && !(self.open && self.empty_open);
                let text = format!("{}{sign} ", if spaced { " " } else { "" });
                self.write(text, Kind::Operator, word.start, word.end);
                self.after_sign = true;
                self.beside_sign = joins;
                self.empty_open = false;
            } else {
                phrase.push(word.clone());
            }
        }
        self.end_phrase(&mut phrase, false);
        self.close();
        if let Some(last) = self.out.last_mut() {
            last.text.truncate(last.text.trim_end().len());
            if last.text.is_empty() {
                self.out.pop();
            }
        }
    }

    fn repeat(&mut self, words: &[&Word]) {
        let (first, last) = (words[0], words[words.len() - 1]);
        self.write(first.key(), Kind::Call, first.start, first.end);
        self.mark(".", first.end);
        self.write("repeat", Kind::Keyword, first.end, first.end);
        self.mark("(", first.end);
        self.token(
            words.len().to_string(),
            Kind::Number,
            first.end,
            last.end,
            words.iter().map(|w| w.start).collect(),
            false,
        );
        self.mark(")", last.end);
    }

    /// a(), a.b(), a.b(c) or a.b(c, d, …); one word against a sign stands alone.
    fn phrase(&mut self, words: &[Word], bare: bool) {
        for (i, w) in words.iter().enumerate() {
            if i > 0 {
                self.mark([".", "("].get(i - 1).unwrap_or(&", "), w.start);
            }
            let called = i == usize::from(words.len() > 1);
            let kind = if w
                .text
                .chars()
                .all(|c| c.is_ascii_digit() || c == '.' || c == ',')
            {
                Kind::Number
            } else if called && !bare {
                Kind::Call
            } else {
                Kind::Argument
            };
            self.write(w.key(), kind, w.start, w.end);
        }
        if !bare {
            self.mark(if words.len() < 3 { "()" } else { ")" }, self.now);
        }
    }

    /// Words as one name: dontKnow.
    fn name(&mut self, words: &[Word], kind: Kind) {
        for (i, w) in words.iter().enumerate() {
            let key = w.key();
            let mut c = key.chars();
            let text = match c.next() {
                Some(first) if i > 0 => first.to_uppercase().chain(c).collect(),
                _ => key,
            };
            self.token(text, kind, w.start, w.end, vec![], i > 0);
        }
    }

    fn end_call(&mut self, place: u8, open: bool) {
        if place == 2 {
            self.mark(if open { ")" } else { "()" }, self.now);
        }
    }

    /// A longer phrase, taken apart by its little words: who does what (`i.dontKnow`), with whatever leans on a word in
    /// one name, things as strings, what links chained and clauses nested as functions. No call takes more than two
    /// things.
    fn statement(&mut self, words: &[Word]) {
        let among = |set: &[&str], i: usize| words.get(i).is_some_and(|w| w.among(set));
        if !words.iter().any(|w| {
            [CLAUSES, LINKS, SUBJECTS, THINGS, LEANING]
                .iter()
                .any(|set| w.among(set))
        }) {
            self.shapeless = true;
        }
        // 0: a name comes next, 1: there is one, 2: there is a call.
        let mut place = 0u8;
        let (mut things, mut open, mut depth, mut i) = (0, false, 0, 0);
        while i < words.len() {
            let last = i == words.len() - 1;
            let clause = place > 0 && !last && among(CLAUSES, i);
            if depth < 3 && (clause || (place > 0 && i > 1 && !last && among(SUBJECTS, i))) {
                self.mark(if open { ", " } else { "(" }, words[i].start);
                if clause {
                    self.name(&words[i..i + 1], Kind::Argument);
                    i += 1;
                } else {
                    self.mark("()", words[i].start);
                }
                self.write(" => ", Kind::Operator, self.now, self.now);
                depth += 1;
                (place, things, open) = (0, 0, false);
                continue;
            }
            let link = place > 0 && !last && (clause || among(LINKS, i));
            // A word with those that lean on it, three at most.
            let mut to = i + 1;
            while !link
                && to < words.len()
                && to - i < 3
                && (among(THINGS, to - 1) || among(LEANING, to - 1))
                && !(among(CLAUSES, to) || among(LINKS, to) || among(SUBJECTS, to))
            {
                to += 1;
            }
            let group = &words[i..to];
            if link || place == 1 || (place == 2 && things == 2) {
                self.end_call(place, open);
                (place, things, open) = (2, 0, false);
                self.mark(".", group[0].start);
                self.name(group, Kind::Call);
            } else if place == 0 {
                self.name(group, Kind::Argument);
                place = 1;
            } else {
                self.mark(if open { ", " } else { "(" }, group[0].start);
                open = true;
                things += 1;
                if group.len() > 1 && among(THINGS, i) {
                    self.string(group);
                } else {
                    self.name(group, Kind::Argument);
                }
            }
            i = to;
        }
        if place == 1 && depth == 0 {
            self.mark("()", self.now);
        }
        self.end_call(place, open);
        for _ in 0..depth {
            self.mark(")", self.now);
        }
    }

    fn string(&mut self, words: &[Word]) {
        self.write("\"", Kind::Str, words[0].start, words[0].start);
        for (i, w) in words.iter().enumerate() {
            let text = format!("{}{}", if i > 0 { " " } else { "" }, w.text);
            self.token(text, Kind::Str, w.start, w.end, vec![], true);
        }
        self.token("\"", Kind::Str, self.now, self.now, vec![], true);
    }
}

/// [title] as a file is named: "In another life" is `inAnotherLife.ts`.
pub fn file_name(title: &str) -> String {
    let mut out = String::new();
    let title: String = title.chars().filter(|c| !apostrophe(*c)).collect();
    for word in title
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
    {
        let word = word.to_lowercase();
        let mut c = word.chars();
        match c.next() {
            Some(first) if !out.is_empty() => {
                out.extend(first.to_uppercase());
                out.push_str(c.as_str());
            }
            _ => out.push_str(&word),
        }
    }
    if out.is_empty() {
        out.push_str("song");
    }
    out + ".ts"
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sung(line: &str) -> Vec<Sung> {
        line.split_whitespace()
            .enumerate()
            .map(|(i, w)| Sung {
                text: format!("{w} "),
                start: i as u64 * 500,
                end: i as u64 * 500 + 400,
            })
            .collect()
    }

    fn joined(code: &[Token]) -> String {
        code.iter().map(|t| t.text.as_str()).collect()
    }

    #[test]
    fn writes_what_the_app_writes() {
        let cases: serde_json::Map<String, serde_json::Value> =
            serde_json::from_str(include_str!("../../test/fixtures/lyric_code.json")).unwrap();
        assert!(cases.len() > 40);
        for (line, code) in &cases {
            assert_eq!(joined(&lyric_code(&sung(line), None)), *code, "{line}");
        }
    }

    #[test]
    fn another_script_is_written_as_it_is_said() {
        let words = sung("君の 名は、");
        assert_eq!(
            joined(&lyric_code(&words, Some("kimi no na wa"))),
            "kimi.no(na, wa)  // 君の 名は、"
        );
        assert_eq!(joined(&lyric_code(&words, None)), "// 君の 名は、");
        assert_eq!(file_name("Don't (Remix) 2"), "dontRemix2.ts");
        assert_eq!(file_name("???"), "song.ts");
    }
}
