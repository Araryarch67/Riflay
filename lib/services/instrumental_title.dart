/// Whether [title] says the song is its instrumental version: "Song (Instrumental)", "Song - Instrument Version",
/// "Song [Inst.]", "Song (Off Vocal)", "曲名（インストゥルメンタル）".
///
/// Titles are all there is to go by, so only whole words count: "Instruments of War" is a song like any other.
bool isInstrumentalTitle(String title) => _instrumental.hasMatch(title);

final _instrumental = RegExp(
  r'\binstrument(al|als|alia)?\b|\binstrumen\b|\binst\.|[(\[（【]\s*inst\s*[)\]）】]|\binst\.?\s+ver(sion|\b)|'
  r'\boff[\s-]?vocals?\b|インスト(?!ール|ラクター|ラクション)|オフボーカル|伴奏',
  caseSensitive: false,
);
