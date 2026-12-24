import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/track.dart';
import '../../services/audio_analysis.dart';
import '../../services/ffmpeg.dart';
import '../../services/player_controller.dart';
import '../shell_scope.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

enum _LossyTarget {
  mp3128('MP3 128 kbps', ['-c:a', 'libmp3lame', '-b:a', '128k'], 'mp3'),
  mp3320('MP3 320 kbps', ['-c:a', 'libmp3lame', '-b:a', '320k'], 'mp3'),
  aac128('AAC 128 kbps', ['-c:a', 'aac', '-b:a', '128k'], 'm4a'),
  opus96('Opus 96 kbps', ['-c:a', 'libopus', '-b:a', '96k'], 'opus');

  const _LossyTarget(this.label, this.ffmpegArgs, this.ext);
  final String label;
  final List<String> ffmpegArgs;
  final String ext;
}

/// Audiophile Blind ABX Test: compare lossless source (A) against lossy encode (B) with hidden X and exact p-value.
class AbxTestPage extends StatefulWidget {
  const AbxTestPage({super.key});

  @override
  State<AbxTestPage> createState() => _AbxTestPageState();
}

class _AbxTestPageState extends State<AbxTestPage> {
  Track? _selected;
  _LossyTarget _target = _LossyTarget.mp3128;
  int _totalTrials = 10;

  bool _preparing = false;
  String? _error;
  Directory? _tempDir;
  String? _clipA;
  String? _clipB;

  AudioPlayer? _playerA;
  AudioPlayer? _playerB;
  String? _activeChoice; // 'A', 'B', or 'X'
  bool _xIsA = true;
  int _trial = 0;
  int _correct = 0;
  final List<bool> _results = [];

  @override
  void dispose() {
    _teardownPlayers();
    unawaited(_cleanupTemp());
    super.dispose();
  }

  Future<void> _teardownPlayers() async {
    await _playerA?.dispose();
    await _playerB?.dispose();
    _playerA = null;
    _playerB = null;
  }

  Future<void> _cleanupTemp() async {
    final dir = _tempDir;
    _tempDir = null;
    if (dir != null && dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _startTest() async {
    final track = _selected;
    if (track == null) return;
    final sourcePath = AudioAnalysis.fileOf(track);
    if (sourcePath == null || !File(sourcePath).existsSync()) {
      setState(() => _error = 'Please pick a local audio file on this device.');
      return;
    }

    setState(() {
      _preparing = true;
      _error = null;
      _results.clear();
      _trial = 0;
      _correct = 0;
      _activeChoice = null;
    });

    try {
      // Pause main music playback during ABX test.
      await PlayerScope.read(context).pause();
      await _teardownPlayers();
      await _cleanupTemp();

      final ffmpeg = await Ffmpeg.executable();
      final root = await getTemporaryDirectory();
      final dir = await Directory(p.join(root.path, 'riflay_abx_${DateTime.now().millisecondsSinceEpoch}')).create();
      _tempDir = dir;

      final durSec = track.duration?.inSeconds ?? 60;
      final startSec = durSec > 45 ? (durSec * 0.3).round() : 0;
      const clipLen = 15;

      final wavA = p.join(dir.path, 'a_lossless.wav');
      final encodedB = p.join(dir.path, 'b_encoded.${_target.ext}');
      final wavB = p.join(dir.path, 'b_lossy.wav');

      // 1. Extract lossless reference 15s PCM clip (A).
      final resA = await Process.run(ffmpeg, [
        '-y',
        '-ss',
        '$startSec',
        '-t',
        '$clipLen',
        '-i',
        sourcePath,
        '-vn',
        '-c:a',
        'pcm_s16le',
        wavA,
      ]);
      if (resA.exitCode != 0) throw Exception('Failed to extract reference clip.');

      // 2. Encode A into chosen lossy format, then decode back to WAV (B) so file load/seek timing is identical.
      final resEnc = await Process.run(ffmpeg, ['-y', '-i', wavA, ..._target.ffmpegArgs, encodedB]);
      if (resEnc.exitCode != 0) throw Exception('Failed to encode ${_target.label}.');

      final resB = await Process.run(ffmpeg, ['-y', '-i', encodedB, '-c:a', 'pcm_s16le', wavB]);
      if (resB.exitCode != 0) throw Exception('Failed to decode lossy clip.');

      final pA = AudioPlayer();
      final pB = AudioPlayer();
      await pA.setFilePath(wavA);
      await pB.setFilePath(wavB);
      await pA.setLoopMode(LoopMode.one);
      await pB.setLoopMode(LoopMode.one);

      if (!mounted) {
        await pA.dispose();
        await pB.dispose();
        return;
      }
      _playerA = pA;
      _playerB = pB;
      _clipA = wavA;
      _clipB = wavB;
      _nextTrial();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  void _nextTrial() {
    _xIsA = math.Random.secure().nextBool();
    _activeChoice = null;
    unawaited(_playerA?.pause());
    unawaited(_playerB?.pause());
    unawaited(_playerA?.seek(Duration.zero));
    unawaited(_playerB?.seek(Duration.zero));
    setState(() {});
  }

  Future<void> _playChoice(String choice) async {
    final pA = _playerA;
    final pB = _playerB;
    if (pA == null || pB == null) return;
    final playA = choice == 'A' || (choice == 'X' && _xIsA);
    final pos = _activeChoice == null
        ? Duration.zero
        : ((_activeChoice == 'A' || (_activeChoice == 'X' && _xIsA)) ? pA.position : pB.position);

    setState(() => _activeChoice = choice);
    if (playA) {
      await pB.pause();
      await pA.seek(pos);
      unawaited(pA.play());
    } else {
      await pA.pause();
      await pB.seek(pos);
      unawaited(pB.play());
    }
  }

  void _stopPlayback() {
    unawaited(_playerA?.pause());
    unawaited(_playerB?.pause());
    setState(() => _activeChoice = null);
  }

  void _answer({required bool guessedA}) {
    final ok = guessedA == _xIsA;
    _results.add(ok);
    if (ok) _correct++;
    _trial++;
    if (_trial >= _totalTrials) {
      _stopPlayback();
    } else {
      _nextTrial();
    }
  }

  /// Exact upper-tail binomial p-value P(K >= k) for n trials with p = 0.5.
  static double _binomialPValue(int k, int n) {
    if (n <= 0) return 1.0;
    double sum = 0;
    for (var i = k; i <= n; i++) {
      sum += _comb(n, i) * math.pow(0.5, n);
    }
    return sum.clamp(0.0, 1.0);
  }

  static double _comb(int n, int k) {
    if (k < 0 || k > n) return 0;
    if (k == 0 || k == n) return 1;
    var res = 1.0;
    final m = math.min(k, n - k);
    for (var i = 1; i <= m; i++) {
      res = res * (n - m + i) / i;
    }
    return res;
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pad = ShellScope.of(context).compact ? 16.0 : 24.0;
    final localTracks = [
      for (final t in c.library)
        if (AudioAnalysis.fileOf(t) != null) t,
    ];
    final running = _clipA != null && _clipB != null && _trial < _totalTrials;
    final finished = _clipA != null && _clipB != null && _trial >= _totalTrials;

    return PageScaffold(
      title: tr.abxTitle,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.abxTitle, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'Test whether you can hear the difference between a local lossless file (A) and a lossy encode (B) on your headphones/DAC.',
                  style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Card.filled(
                      margin: EdgeInsets.zero,
                      color: cs.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(_error!, style: text.bodyMedium?.copyWith(color: cs.onErrorContainer)),
                      ),
                    ),
                  ),
                if (!running && !finished) ...[
                  Card.filled(
                    margin: EdgeInsets.zero,
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '1. Lossy target to compare against',
                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in _LossyTarget.values)
                                ChoiceChip(
                                  label: Text(t.label),
                                  selected: _target == t,
                                  onSelected: (_) => setState(() => _target = t),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '2. Number of blind trials',
                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: 8, label: Text('8')),
                              ButtonSegment(value: 10, label: Text('10')),
                              ButtonSegment(value: 16, label: Text('16')),
                            ],
                            selected: {_totalTrials},
                            onSelectionChanged: (s) => setState(() => _totalTrials = s.first),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '3. Pick a local track from your library',
                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          if (localTracks.isEmpty)
                            Text(
                              'No local audio files found in your library yet. Add a local FLAC/WAV song first.',
                              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 220),
                              child: SmoothWheel(
                                builder: (_, wheel) => ListView.builder(
                                  controller: wheel,
                                  shrinkWrap: true,
                                  itemCount: localTracks.length,
                                  itemBuilder: (context, i) {
                                    final t = localTracks[i];
                                    final picked = _selected?.id == t.id;
                                    return ListTile(
                                      dense: true,
                                      selected: picked,
                                      selectedTileColor: cs.secondaryContainer,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      leading: Artwork(track: t, size: 38),
                                      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      trailing: picked ? const AppIcon(Icons.check_rounded) : null,
                                      onTap: () => setState(() => _selected = t),
                                    );
                                  },
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _preparing || _selected == null ? null : _startTest,
                              icon: _preparing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const AppIcon(Icons.hearing_rounded),
                              label: Text(_preparing ? 'Preparing matched clips...' : 'Start Blind ABX Test'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else if (running) ...[
                  Card.filled(
                    margin: EdgeInsets.zero,
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Trial ${_trial + 1} of $_totalTrials',
                                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const Spacer(),
                              Text(
                                'A = Source • B = ${_target.label}',
                                style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: _trial / _totalTrials,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Switch freely between A, B, and mystery clip X, then decide whether X is A or B:',
                            style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              for (final ch in ['A', 'B', 'X']) ...[
                                Expanded(
                                  child: FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 56),
                                      backgroundColor: _activeChoice == ch ? cs.primary : cs.surfaceContainerHigh,
                                      foregroundColor: _activeChoice == ch ? cs.onPrimary : cs.onSurface,
                                    ),
                                    onPressed: () => _playChoice(ch),
                                    child: Text(
                                      _activeChoice == ch ? 'Playing $ch' : 'Play $ch',
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                                if (ch != 'X') const SizedBox(width: 10),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: TextButton.icon(
                              onPressed: _activeChoice != null ? _stopPlayback : null,
                              icon: const AppIcon(Icons.stop_rounded, size: 18),
                              label: Text(tr.pause),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                                  onPressed: () => _answer(guessedA: true),
                                  child: const Text('X is A (Source)'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                                  onPressed: () => _answer(guessedA: false),
                                  child: Text('X is B (${_target.label})'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else if (finished) ...[
                  Builder(
                    builder: (context) {
                      final pct = (_correct / _totalTrials * 100).round();
                      final pVal = _binomialPValue(_correct, _totalTrials);
                      final verdict = pVal < 0.01
                          ? 'Statistically significant (p < 0.01) — you can reliably hear the difference!'
                          : pVal < 0.05
                          ? 'Likely audible difference (p < 0.05).'
                          : 'Indistinguishable from random guessing (p ≥ 0.05).';
                      return Card.filled(
                        margin: EdgeInsets.zero,
                        color: cs.primaryContainer,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ABX Result: $_correct / $_totalTrials ($pct%)',
                                style: text.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'p-value: ${pVal.toStringAsFixed(4)} • ${_selected?.title ?? ''} vs ${_target.label}',
                                style: text.titleSmall?.copyWith(color: cs.onPrimaryContainer.withValues(alpha: 0.85)),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                verdict,
                                style: text.bodyLarge?.copyWith(
                                  color: cs.onPrimaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 18),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: cs.onPrimaryContainer,
                                  foregroundColor: cs.primaryContainer,
                                ),
                                onPressed: () => setState(() {
                                  _clipA = null;
                                  _clipB = null;
                                  _trial = 0;
                                }),
                                icon: const AppIcon(Icons.refresh_rounded),
                                label: Text(tr.abxRunAnother),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
