import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/track.dart';
import '../../services/chords.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart';
import '../widgets/glass_toast.dart' show LinkedToast;
import 'lyrics_page.dart' show editChords;
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';

/// Full-screen music-stand Chord Sheet with live Transpose/Capo, Auto-Scroll, and a BPM Metronome with Tap Tempo.
class ChordSheetPage extends StatefulWidget {
  const ChordSheetPage({super.key, required this.track, required this.lyrics, this.sheet});

  final Track track;
  final Lyrics lyrics;
  final ChordSheet? sheet;

  @override
  State<ChordSheetPage> createState() => _ChordSheetPageState();
}

class _ChordSheetPageState extends State<ChordSheetPage> {
  final _scroll = ScrollController();
  ChordSheet? _sheet;
  bool _loading = false;

  /// The song's sound could not be read (not: the person stopped it).
  bool _unheard = false, _cancelled = false;

  // Auto-scroll state
  bool _autoScroll = false;
  double _scrollSpeed = 28; // pixels per second
  Timer? _scrollTimer;

  // Metronome state
  bool _metronomeOn = false;
  int _bpm = 100;
  int _beatsPerBar = 4;
  int _currentBeat = 0;
  Timer? _metronomeTimer;
  final List<DateTime> _taps = [];

  double _fontScale = 1.0;

  /// Edit mode: chords become tappable pills. Off again whenever the page is opened.
  bool _editing = false;

  /// The person's fixes to single chords, see [ChordEdits].
  Map<String, (String, String)> _edits = const {};

  ChordSheet? get _shown => _sheet == null ? null : ChordEdits.apply(_sheet!, _edits);

  @override
  void initState() {
    super.initState();
    _sheet = widget.sheet;
    ChordEdits.read(widget.track).then((edits) {
      if (mounted) setState(() => _edits = edits);
    });
    if (_sheet == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadChords());
    }
  }

  Future<void> _loadChords() async {
    if (!mounted) return;
    setState(() => _loading = true);
    _cancelled = _unheard = false;
    try {
      final streamInput = PlayerScope.read(context).pcmInputFor(widget.track);
      final result = await Chords.forTrack(widget.track, widget.lyrics, streamInput: streamInput);
      if (mounted) {
        setState(() {
          _sheet = result;
          _unheard = result == null && !_cancelled;
        });
      }
      if (mounted && result != null && result.guessed && !result.isEmpty) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(LinkedToast(tr.chordsAutoWarning, label: tr.chordsEdit, open: _edit));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    await editChords(context, widget.track, widget.lyrics);
    if (mounted) await _loadChords();
  }

  /// Opens the editor for chord [index] of line [line], whose chord on the sheet is [original].
  Future<void> _change(int line, int index, String original) async {
    final slot = ChordEdits.slot(line, index);
    final edited = switch (_edits[slot]) {
      (final was, final now) when was == original => now,
      _ => null,
    };
    final semis = Chords.transpose.value;
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _ChordEditor(
        chord: Chords.display(edited ?? original),
        original: edited == null ? null : Chords.display(original),
      ),
    );
    if (picked == null || !mounted) return;
    // The person picks in the key they see; the edit is kept in the song's own key so transpose still applies.
    final now = transposeChord(picked, -semis);
    final before = _edits;
    _setEdits({..._edits}..remove(slot));
    if (picked.isNotEmpty && now != original) _setEdits({..._edits, slot: (original, now)});
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr.chordsChanged),
          action: SnackBarAction(label: tr.undo, onPressed: () => _setEdits(before)),
        ),
      );
  }

  void _setEdits(Map<String, (String, String)> edits) {
    if (mounted) setState(() => _edits = edits);
    unawaited(ChordEdits.write(widget.track, edits));
  }

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _metronomeTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _toggleAutoScroll() {
    setState(() => _autoScroll = !_autoScroll);
    _scrollTimer?.cancel();
    if (!_autoScroll) return;
    _scrollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final next = _scroll.offset + (_scrollSpeed / 20.0);
      if (next >= max) {
        _scroll.jumpTo(max);
        _toggleAutoScroll();
      } else {
        _scroll.jumpTo(next);
      }
    });
  }

  void _restartMetronome() {
    _metronomeTimer?.cancel();
    if (!_metronomeOn) return;
    final ms = (60000 / _bpm).round().clamp(250, 2000);
    _tickBeat();
    _metronomeTimer = Timer.periodic(Duration(milliseconds: ms), (_) => _tickBeat());
  }

  void _tickBeat() {
    if (!mounted) return;
    setState(() => _currentBeat = (_currentBeat % _beatsPerBar) + 1);
    if (_currentBeat == 1) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    SystemSound.play(SystemSoundType.click);
  }

  void _toggleMetronome() {
    setState(() {
      _metronomeOn = !_metronomeOn;
      _currentBeat = 0;
    });
    _restartMetronome();
  }

  void _tapTempo() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inSeconds > 2) {
      _taps.clear();
    }
    _taps.add(now);
    if (_taps.length > 6) _taps.removeAt(0);
    if (_taps.length >= 2) {
      var totalMs = 0;
      for (var i = 1; i < _taps.length; i++) {
        totalMs += _taps[i].difference(_taps[i - 1]).inMilliseconds;
      }
      final avgMs = totalMs / (_taps.length - 1);
      if (avgMs > 0) {
        final nextBpm = (60000 / avgMs).round().clamp(40, 220);
        setState(() => _bpm = nextBpm);
        if (_metronomeOn) _restartMetronome();
      }
    }
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final lines = widget.lyrics.lines;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Artwork(track: widget.track, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    widget.track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('chord-edit-mode'),
            tooltip: _editing ? tr.chordsEditModeOff : tr.chordsEditModeOn,
            isSelected: _editing,
            onPressed: () => setState(() => _editing = !_editing),
            icon: const AppIcon(Icons.edit_outlined),
            selectedIcon: const AppIcon(Icons.edit_rounded),
          ),
          IconButton(tooltip: tr.chordsEdit, onPressed: _edit, icon: const AppIcon(Icons.edit_note_rounded)),
          IconButton(
            tooltip: tr.decreaseFontSize,
            onPressed: _fontScale > 0.8 ? () => setState(() => _fontScale = (_fontScale - 0.1).clamp(0.8, 1.5)) : null,
            icon: const AppIcon(Icons.text_decrease_rounded),
          ),
          IconButton(
            tooltip: tr.increaseFontSize,
            onPressed: _fontScale < 1.5 ? () => setState(() => _fontScale = (_fontScale + 0.1).clamp(0.8, 1.5)) : null,
            icon: const AppIcon(Icons.text_increase_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Top control strip: Transpose + Auto-Scroll + Metronome
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    ListenableBuilder(
                      listenable: Listenable.merge([Chords.transpose, Chords.easy]),
                      builder: (context, _) {
                        final semis = Chords.transpose.value;
                        final capo = (-semis) % 12;
                        final suggested = Chords.easy.value && _shown != null
                            ? suggestCapo([
                                for (final l in _shown!.lines)
                                  for (final (_, n) in l) n,
                              ])
                            : 0;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            // Transpose controls
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: semis > -6 ? () => Chords.transpose.value = semis - 1 : null,
                                    icon: const AppIcon(Icons.remove_rounded, size: 18),
                                  ),
                                  Text(
                                    semis == 0
                                        ? tr.chordsOriginalKey
                                        : '${semis > 0 ? '+$semis' : semis}${capo > 0 ? ' · ${tr.chordsCapo(capo)}' : ''}',
                                    style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: semis < 6 ? () => Chords.transpose.value = semis + 1 : null,
                                    icon: const AppIcon(Icons.add_rounded, size: 18),
                                  ),
                                ],
                              ),
                            ),
                            Tooltip(
                              message: tr.chordsEasyHint,
                              child: FilterChip(
                                label: Text(tr.chordsEasy),
                                selected: Chords.easy.value,
                                onSelected: (on) => Chords.easy.value = on,
                              ),
                            ),
                            if (suggested > 0 && capo != suggested)
                              ActionChip(
                                label: Text(tr.chordsUseCapo(suggested)),
                                onPressed: () => Chords.transpose.value = -suggested,
                              ),
                            FilledButton.tonalIcon(
                              onPressed: _toggleAutoScroll,
                              icon: AppIcon(_autoScroll ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18),
                              label: Text(_autoScroll ? 'Scrolling' : 'Auto-scroll'),
                            ),
                            if (_autoScroll)
                              SizedBox(
                                width: 130,
                                child: Slider(
                                  value: _scrollSpeed,
                                  min: 10,
                                  max: 80,
                                  onChanged: (v) => setState(() => _scrollSpeed = v),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.45)),
                    const SizedBox(height: 10),
                    // BPM Metronome strip
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: _toggleMetronome,
                          icon: AppIcon(_metronomeOn ? Icons.stop_rounded : Icons.av_timer_rounded, size: 18),
                          label: Text('$_bpm BPM'),
                        ),
                        OutlinedButton(onPressed: _tapTempo, child: Text(tr.tapTempo)),
                        SizedBox(
                          width: 140,
                          child: Slider(
                            value: _bpm.toDouble(),
                            min: 40,
                            max: 220,
                            onChanged: (v) {
                              setState(() => _bpm = v.round());
                              if (_metronomeOn) _restartMetronome();
                            },
                          ),
                        ),
                        SegmentedButton<int>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          segments: const [
                            ButtonSegment(value: 3, label: Text('3/4')),
                            ButtonSegment(value: 4, label: Text('4/4')),
                            ButtonSegment(value: 6, label: Text('6/8')),
                          ],
                          selected: {_beatsPerBar},
                          onSelectionChanged: (s) {
                            setState(() {
                              _beatsPerBar = s.first;
                              _currentBeat = 0;
                            });
                          },
                        ),
                        // Visual beat indicator dots
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var b = 1; b <= _beatsPerBar; b++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: b == 1 ? 12 : 9,
                                height: b == 1 ? 12 : 9,
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _metronomeOn && _currentBeat == b
                                      ? (b == 1 ? cs.primary : cs.secondary)
                                      : cs.surfaceContainerHighest,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_editing)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(tr.chordsEditModeHint, style: text.labelLarge?.copyWith(color: cs.onSecondaryContainer)),
            ),
          if (_unheard && !_loading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(tr.chordsUnheard, style: text.bodySmall),
                  TextButton(onPressed: _loadChords, child: Text(tr.tryAgain)),
                ],
              ),
            ),
          // Chord sheet body
          Expanded(
            child: _loading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder(
                          valueListenable: Chords.progress,
                          builder: (context, progress, _) => CircularProgressIndicator(value: progress),
                        ),
                        const SizedBox(height: 12),
                        Text(tr.chordsAnalyzing),
                        TextButton(
                          onPressed: () {
                            _cancelled = true;
                            Chords.cancel();
                          },
                          child: Text(tr.cancel),
                        ),
                      ],
                    ),
                  )
                : ListenableBuilder(
                    listenable: Listenable.merge([Chords.transpose, Chords.easy]),
                    builder: (context, _) {
                      final sheet = _shown;
                      return ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 64),
                        itemCount: lines.length,
                        itemBuilder: (context, i) {
                          final line = lines[i];
                          if (line.text.trim().isEmpty) return const SizedBox(height: 16);
                          final placed = sheet != null && i < sheet.lines.length
                              ? _sheet!.lines[i]
                              : const <PlacedChord>[];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (placed.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        for (final (j, c) in placed.indexed)
                                          Builder(
                                            builder: (context) {
                                              final shown = sheet!.lines[i][j].$2;
                                              final edited = shown != c.$2;
                                              final style = text.labelLarge?.copyWith(
                                                color: cs.onPrimaryContainer,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13 * _fontScale,
                                              );
                                              final label = Text(Chords.display(shown));
                                              final edge = edited ? BorderSide(color: cs.primary, width: 2) : null;
                                              if (_editing) {
                                                return ActionChip(
                                                  key: ValueKey('chord-$i-$j'),
                                                  tooltip: tr.chordsChange,
                                                  // Compact only sideways: vertical compaction shrinks the tap target below 48.
                                                  visualDensity: const VisualDensity(horizontal: -2),
                                                  materialTapTargetSize: MaterialTapTargetSize.padded,
                                                  shape: const StadiumBorder(),
                                                  side: edge ?? BorderSide(color: cs.outline),
                                                  backgroundColor: cs.primaryContainer,
                                                  labelStyle: style,
                                                  label: label,
                                                  onPressed: () => _change(i, j, c.$2),
                                                );
                                              }
                                              // Outside edit mode taps and holds act as on the lyric line; right-click (desktop) is the shortcut.
                                              return GestureDetector(
                                                key: ValueKey('chord-$i-$j'),
                                                onSecondaryTap: () => _change(i, j, c.$2),
                                                child: Chip(
                                                  visualDensity: VisualDensity.compact,
                                                  side: edge ?? BorderSide.none,
                                                  backgroundColor: cs.primaryContainer,
                                                  labelStyle: style,
                                                  label: label,
                                                ),
                                              );
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                Text(
                                  line.text,
                                  style: text.bodyLarge?.copyWith(
                                    fontSize: 18 * _fontScale,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Picks a chord: a root, a quality and an optional bass note, or typed. Pops the chord, or '' to go back to
/// [original].
class _ChordEditor extends StatefulWidget {
  const _ChordEditor({required this.chord, this.original});

  final String chord;

  /// The sheet's own chord as shown, when this one was changed.
  final String? original;

  @override
  State<_ChordEditor> createState() => _ChordEditorState();
}

class _ChordEditorState extends State<_ChordEditor> {
  static const _roots = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
  static const _qualities = ['', 'm', '7', 'm7', 'maj7', 'sus2', 'sus4', 'dim', 'aug', 'add9', '6', '9'];

  late final _text = TextEditingController(text: widget.chord);

  RegExpMatch? get _parts => ChordEdits.pattern.firstMatch(_text.text.trim());

  void _set({String? root, String? quality, String? bass}) {
    final m = _parts;
    final b = bass ?? m?[3] ?? '';
    final chord = '${root ?? m?[1] ?? 'C'}${quality ?? m?[2] ?? ''}${b.isEmpty ? '' : '/$b'}';
    setState(() => _text.text = chord);
  }

  void _save() {
    if (_parts != null) Navigator.pop(context, _text.text.trim());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final m = _parts;
    final root = m?[1] ?? 'C';
    Widget row(String label, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelLarge),
          const SizedBox(height: 4),
          Wrap(spacing: 6, children: chips),
        ],
      ),
    );
    return AlertDialog(
      title: Text(tr.chordsChange),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                errorText: m == null ? tr.chordsInvalid : null,
                helperText: m == null ? null : chordNoteNames(_text.text.trim()).join(' · '),
              ),
            ),
            row(tr.chordsRoot, [
              for (final r in _roots)
                ChoiceChip(
                  label: Text(r),
                  selected: m?[1] == r,
                  onSelected: (_) => _set(root: r),
                ),
            ]),
            row(tr.chordsQuality, [
              for (final q in _qualities)
                ChoiceChip(
                  label: Text('$root$q'),
                  selected: m != null && m[2] == q,
                  onSelected: (_) => _set(quality: q),
                ),
            ]),
            row(tr.chordsBass, [
              ChoiceChip(
                label: Text(tr.chordsBassNone),
                selected: m != null && m[3] == null,
                onSelected: (_) => _set(bass: ''),
              ),
              for (final b in _roots)
                ChoiceChip(
                  label: Text('/$b'),
                  selected: m?[3] == b,
                  onSelected: (_) => _set(bass: b),
                ),
            ]),
          ],
        ),
      ),
      actions: [
        if (widget.original case final original?)
          TextButton(onPressed: () => Navigator.pop(context, ''), child: Text(tr.chordsBackToOriginal(original))),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
        FilledButton(onPressed: m == null ? null : _save, child: Text(tr.save)),
      ],
    );
  }
}
