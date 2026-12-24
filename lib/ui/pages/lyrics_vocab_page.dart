import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/vocab_store.dart';
import '../shell_scope.dart';
import '../widgets/page_scaffold.dart';
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

/// Material 3 sheet to pick any word from a song's lyrics, translate it on tap, and save it to Vocab Flashcards.
Future<void> showLyricsVocabPicker(BuildContext context, Track track, Lyrics lyrics) async {
  await VocabStore.instance.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _LyricsVocabPickerSheet(track: track, lyrics: lyrics),
  );
}

class _LyricsVocabPickerSheet extends StatefulWidget {
  const _LyricsVocabPickerSheet({required this.track, required this.lyrics});

  final Track track;
  final Lyrics lyrics;

  @override
  State<_LyricsVocabPickerSheet> createState() => _LyricsVocabPickerSheetState();
}

class _LyricsVocabPickerSheetState extends State<_LyricsVocabPickerSheet> {
  final _word = TextEditingController();
  final _reading = TextEditingController();
  final _meaning = TextEditingController();
  bool _translating = false;

  @override
  void dispose() {
    _word.dispose();
    _reading.dispose();
    _meaning.dispose();
    super.dispose();
  }

  Future<void> _pickToken(String token) async {
    final cleaned = token.replaceAll(RegExp(r'''^[\s.,!?'"()\[\]「」『』、。]+|[\s.,!?'"()\[\]「」『』、。]+$'''), '');
    if (cleaned.isEmpty) return;
    _word.text = cleaned;
    setState(() => _translating = true);
    try {
      final result = await LyricsTranslation.of([cleaned]);
      if (!mounted) return;
      if (result.isNotEmpty) {
        _reading.text = result.first.romanized ?? '';
        _meaning.text = result.first.translation ?? '';
      }
    } catch (_) {
      // Allow manual meaning entry when offline.
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  Future<void> _save() async {
    if (_word.text.trim().isEmpty || _meaning.text.trim().isEmpty) return;
    await VocabStore.instance.add(
      word: _word.text,
      reading: _reading.text,
      meaning: _meaning.text,
      songTitle: widget.track.title,
      artist: widget.track.artist,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved "${_word.text.trim()}" to Vocab Flashcards')));
    _word.clear();
    _reading.clear();
    _meaning.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tokens = <String>[];
    final seen = <String>{};
    for (final line in widget.lyrics.lines) {
      for (final raw in line.text.split(RegExp(r'\s+'))) {
        final t = raw.trim();
        if (t.isNotEmpty && seen.add(t.toLowerCase())) {
          tokens.add(t);
          if (tokens.length >= 60) break;
        }
      }
      if (tokens.length >= 60) break;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SmoothWheel(
        builder: (_, wheel) => SingleChildScrollView(
          controller: wheel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tap-to-Translate & Save Vocab',
                          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tap any word from "${widget.track.title}" to translate & save as a flashcard.',
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      ShellScope.of(context).open(const LyricsVocabPage(), location: 'vocab');
                    },
                    icon: const AppIcon(Icons.style_outlined, size: 18),
                    label: Text(tr.flashcards),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SmoothWheel(
                  builder: (_, wheel) => SingleChildScrollView(
                    controller: wheel,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final token in tokens)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(token),
                            onPressed: () => _pickToken(token),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_translating) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator()),
              TextField(
                controller: _word,
                decoration: InputDecoration(
                  labelText: 'Word / Phrase',
                  filled: true,
                  fillColor: cs.surfaceContainerHigh,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reading,
                      decoration: InputDecoration(
                        labelText: 'Reading / Romanized (optional)',
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _meaning,
                      decoration: InputDecoration(
                        labelText: 'Meaning / Translation',
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const AppIcon(Icons.bookmark_add_rounded),
                  label: Text(tr.saveToFlashcards),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full Material 3 Vocab Flashcards & Language Learning page.
class LyricsVocabPage extends StatefulWidget {
  const LyricsVocabPage({super.key});

  @override
  State<LyricsVocabPage> createState() => _LyricsVocabPageState();
}

class _LyricsVocabPageState extends State<LyricsVocabPage> {
  int _index = 0;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    VocabStore.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;

    return ListenableBuilder(
      listenable: VocabStore.instance,
      builder: (context, _) {
        final cards = VocabStore.instance.cards;
        final safeIndex = cards.isEmpty ? 0 : _index.clamp(0, cards.length - 1);
        final active = cards.isEmpty ? null : cards[safeIndex];

        return PageScaffold(
          title: 'Vocab Flashcards',
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lyrics Flashcards', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      'Words and phrases you saved from lyrics. Tap the card to flip.',
                      style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    if (active == null)
                      Card.filled(
                        margin: EdgeInsets.zero,
                        color: cs.surfaceContainerLow,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: cs.secondaryContainer,
                                foregroundColor: cs.onSecondaryContainer,
                                child: const AppIcon(Icons.translate_rounded),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'No saved words yet. Open Lyrics → ⋯ menu → "Learn vocab" to tap & save words from any song.',
                                  style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else ...[
                      // Interactive tap-to-flip Material 3 flashcard
                      GestureDetector(
                        onTap: () => setState(() => _revealed = !_revealed),
                        child: Card.filled(
                          margin: EdgeInsets.zero,
                          color: _revealed ? cs.secondaryContainer : cs.primaryContainer,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                          child: Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 200),
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _revealed ? 'MEANING' : 'WORD (${safeIndex + 1} / ${cards.length})',
                                  style: text.labelSmall?.copyWith(
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w700,
                                    color: (_revealed ? cs.onSecondaryContainer : cs.onPrimaryContainer).withValues(
                                      alpha: 0.72,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _revealed ? active.meaning : active.word,
                                  textAlign: TextAlign.center,
                                  style: text.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: _revealed ? cs.onSecondaryContainer : cs.onPrimaryContainer,
                                  ),
                                ),
                                if (!_revealed && active.reading != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    active.reading!,
                                    textAlign: TextAlign.center,
                                    style: text.titleMedium?.copyWith(
                                      color: cs.onPrimaryContainer.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                Text(
                                  '${active.songTitle} • ${active.artist}',
                                  textAlign: TextAlign.center,
                                  style: text.labelMedium?.copyWith(
                                    color: (_revealed ? cs.onSecondaryContainer : cs.onPrimaryContainer).withValues(
                                      alpha: 0.72,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton.filledTonal(
                            onPressed: cards.length > 1
                                ? () => setState(() {
                                    _index = (safeIndex - 1 + cards.length) % cards.length;
                                    _revealed = false;
                                  })
                                : null,
                            icon: const AppIcon(Icons.chevron_left_rounded),
                          ),
                          const SizedBox(width: 12),
                          FilledButton.tonal(
                            onPressed: () => setState(() => _revealed = !_revealed),
                            child: Text(_revealed ? 'Show word' : 'Reveal meaning'),
                          ),
                          const SizedBox(width: 12),
                          IconButton.filledTonal(
                            onPressed: cards.length > 1
                                ? () => setState(() {
                                    _index = (safeIndex + 1) % cards.length;
                                    _revealed = false;
                                  })
                                : null,
                            icon: const AppIcon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'All saved words (${cards.length})',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      for (final (i, card) in cards.indexed)
                        Card.filled(
                          margin: const EdgeInsets.only(bottom: 8),
                          color: cs.surfaceContainerLow,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: ListTile(
                            title: Text(
                              card.reading != null ? '${card.word} (${card.reading})' : card.word,
                              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text('${card.meaning} • ${card.songTitle}'),
                            trailing: IconButton(
                              tooltip: tr.delete,
                              icon: const AppIcon(Icons.delete_outline_rounded, size: 20),
                              onPressed: () => VocabStore.instance.remove(card.id),
                            ),
                            onTap: () => setState(() {
                              _index = i;
                              _revealed = false;
                            }),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
