import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import '../../services/listen_together/guess_game.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/listen_together/protocol.dart';

/// Entry card on [ListenTogetherPage] that opens the dedicated Music Quiz ("Tebak Lagu") page.
class GuessGameEntry extends StatelessWidget {
  const GuessGameEntry({super.key, required this.session});

  final ListenTogether session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final game = session.game;
    final subtitle = switch (game.phase) {
      GuessGamePhase.idle => 'Tebak judul lagu bertahap (1s › 10s › 30s › Full) dari library semua anggota',
      GuessGamePhase.finished => 'Game selesai • Lihat klasemen akhir',
      _ => 'Ronde ${game.round}/${game.totalRounds} sedang berlangsung!',
    };

    return Material(
      color: game.active ? cs.primaryContainer.withValues(alpha: 0.55) : cs.surfaceContainer,
      borderRadius: LayoutPrefs.corner(28),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: game.active ? cs.primary : cs.secondaryContainer,
          foregroundColor: game.active ? cs.onPrimary : cs.onSecondaryContainer,
          child: const Icon(Icons.quiz_rounded, size: 20),
        ),
        title: Row(
          children: [
            Text('Tebak Lagu', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (game.active && game.phase != GuessGamePhase.finished) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'LIVE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          unawaited(
            Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => ListenTogetherGamePage(session: session))),
          );
        },
      ),
    );
  }
}

/// Full-screen interactive Music Quiz ("Tebak Lagu") page for Listen Together rooms.
class ListenTogetherGamePage extends StatefulWidget {
  const ListenTogetherGamePage({super.key, required this.session});

  final ListenTogether session;

  @override
  State<ListenTogetherGamePage> createState() => _ListenTogetherGamePageState();
}

class _ListenTogetherGamePageState extends State<ListenTogetherGamePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _guessController = TextEditingController();
  final _guessFocus = FocusNode();
  int _selectedRounds = 5;
  int _selectedGuessSec = 15;
  bool _selectedSkipSilence = true;
  bool _starting = false;
  bool _hidden = false;

  // Autocomplete song recommendations above the guess input bar.
  String _guessQuery = '';
  List<({String title, String artist})> _remoteSuggestions = const [];
  Timer? _suggestDebounce;
  int _suggestGen = 0;

  late final AnimationController _vinylController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  Timer? _clockTick;
  int _nowMs = DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_syncAnim);
    _syncAnim();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nowHidden = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (nowHidden == _hidden) return;
    _hidden = nowHidden;
    _syncAnim();
  }

  void _syncAnim() {
    if (!mounted) return;
    final game = widget.session.game;
    final phase = game.phase;
    final spinning =
        !_hidden &&
        (phase == GuessGamePhase.playingClip || (phase == GuessGamePhase.guessing && game.clipDurationSec == 0));
    if (spinning) {
      if (!_vinylController.isAnimating) _vinylController.repeat();
      if (!_pulseController.isAnimating) _pulseController.repeat(reverse: true);
    } else {
      if (_vinylController.isAnimating) _vinylController.stop();
      if (_pulseController.isAnimating) _pulseController.stop();
    }
    final needsClock =
        !_hidden &&
        (phase == GuessGamePhase.playingClip || phase == GuessGamePhase.guessing || phase == GuessGamePhase.reveal);
    if (needsClock) {
      _clockTick ??= Timer.periodic(const Duration(milliseconds: 60), (_) {
        if (mounted) setState(() => _nowMs = DateTime.now().millisecondsSinceEpoch);
      });
    } else {
      _clockTick?.cancel();
      _clockTick = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_syncAnim);
    _clockTick?.cancel();
    _suggestDebounce?.cancel();
    _vinylController.dispose();
    _pulseController.dispose();
    _guessController.dispose();
    _guessFocus.dispose();
    super.dispose();
  }

  void _onGuessChanged(String value) {
    final q = value.trim();
    setState(() {
      _guessQuery = q;
      if (q.length < 2) _remoteSuggestions = const [];
    });
    _suggestDebounce?.cancel();
    if (q.length < 2) return;
    final gen = ++_suggestGen;
    _suggestDebounce = Timer(const Duration(milliseconds: 260), () async {
      try {
        final results = await widget.session.player.ytMusic.searchSongs(q);
        if (!mounted || gen != _suggestGen) return;
        setState(() {
          _remoteSuggestions = [for (final r in results.take(5)) (title: r.title, artist: r.artist)];
        });
      } catch (_) {
        // Ignore offline/network suggestion errors; local + room catalog still work.
      }
    });
  }

  List<({String title, String artist})> _recommendationsFor(GuessGameState game) {
    final q = _guessQuery.toLowerCase();
    if (q.isEmpty) return const [];
    final seen = <String>{};
    final out = <({String title, String artist})>[];
    void tryAdd(String title, String artist) {
      if (out.length >= 6) return;
      final key = title.toLowerCase();
      if (!key.contains(q) && !artist.toLowerCase().contains(q)) return;
      if (seen.add(key)) out.add((title: title, artist: artist));
    }

    // 1. Room combined catalog (includes songs from every player's library in the room).
    for (final c in game.catalog) {
      tryAdd(c.title, c.artist);
    }
    // 2. Own local library & recently played.
    for (final t in widget.session.player.library) {
      tryAdd(t.title, t.artist);
    }
    for (final t in widget.session.player.recentlyPlayed) {
      tryAdd(t.title, t.artist);
    }
    // 3. Live YouTube Music search suggestions.
    for (final r in _remoteSuggestions) {
      tryAdd(r.title, r.artist);
    }
    return out;
  }

  void _sendGuess([String? overrideTitle]) {
    final text = (overrideTitle ?? _guessController.text).trim();
    if (text.isEmpty) return;
    widget.session.submitGameGuess(text);
    _guessController.clear();
    _suggestDebounce?.cancel();
    setState(() {
      _guessQuery = '';
      _remoteSuggestions = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final game = session.game;
        final isHost = session.role == ListenRole.host;
        final inSession = session.role != ListenRole.none;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.quiz_rounded, size: 22),
                const SizedBox(width: 10),
                const Text('Tebak Lagu'),
                if (game.active && game.phase != GuessGamePhase.finished) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
                    child: Text(
                      'Ronde ${game.round}/${game.totalRounds}',
                      style: text.labelMedium?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (isHost && game.active)
                TextButton.icon(
                  onPressed: () => session.stopGuessGame(),
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                  label: const Text('Akhiri'),
                ),
            ],
          ),
          body: !inSession
              ? Center(child: Text('Sesi Listen Together sudah berakhir.', style: text.bodyLarge))
              : SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          children: [
                            Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 640),
                                child: AnimatedSwitcher(
                                  duration: LayoutPrefs.dur(const Duration(milliseconds: 320)),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: switch (game.phase) {
                                    GuessGamePhase.idle => _buildLobby(context, isHost, session),
                                    GuessGamePhase.finished => _buildFinished(context, isHost, game),
                                    _ => _buildActiveRound(context, isHost, game),
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (game.phase == GuessGamePhase.playingClip || game.phase == GuessGamePhase.guessing)
                        _buildGuessBar(context, game),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildLobby(BuildContext context, bool isHost, ListenTogether session) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final poolCount = session.gamePoolCount;
    final players = [session.hostName ?? 'Host', ...session.listeners];

    return Column(
      key: const ValueKey('lobby'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Authentic flat M3 tonal hero card (no gradients, no fake glow)
        Card.filled(
          margin: EdgeInsets.zero,
          color: cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: LayoutPrefs.corner(18)),
                      child: Icon(Icons.music_note_rounded, size: 28, color: cs.onPrimaryContainer),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tebak Judul Lagu', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            '${players.length} pemain di room • Musik dijeda sementara',
                            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Lagu diacak secara adil dari library semua orang di room. Tebak judul lagu secepat mungkin dari klip bertahap.',
                  style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const _InfoPill(icon: Icons.timer_outlined, label: '1s › 10s › 30s › Full'),
                    if (isHost) _InfoPill(icon: Icons.library_music_outlined, label: '$poolCount lagu siap diacak'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (isHost)
          Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Jumlah Ronde', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 3, label: Text('3')),
                      ButtonSegment(value: 5, label: Text('5')),
                      ButtonSegment(value: 8, label: Text('8')),
                      ButtonSegment(value: 10, label: Text('10')),
                    ],
                    selected: {_selectedRounds},
                    onSelectionChanged: (s) => setState(() => _selectedRounds = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text('Waktu Nebak per Tahap', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 10, label: Text('10d')),
                      ButtonSegment(value: 15, label: Text('15d')),
                      ButtonSegment(value: 20, label: Text('20d')),
                      ButtonSegment(value: 30, label: Text('30d')),
                    ],
                    selected: {_selectedGuessSec},
                    onSelectionChanged: (s) => setState(() => _selectedGuessSec = s.first),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Skip Intro Sunyi', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'Lewati bagian hening di awal lagu agar klip 1 detik langsung terdengar',
                      style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    value: _selectedSkipSilence,
                    onChanged: (v) => setState(() => _selectedSkipSilence = v),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: _starting ? null : _startGame,
                    icon: _starting
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(_starting ? 'Menyiapkan lagu...' : 'Mulai Tebak Lagu'),
                  ),
                ],
              ),
            ),
          )
        else
          Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(24)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.hourglass_top_rounded, size: 36, color: cs.primary),
                  const SizedBox(height: 10),
                  Text(
                    'Menunggu Host memulai game...',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Library lagumu sudah dibagikan ke pool acak room ini!',
                    style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveRound(BuildContext context, bool isHost, GuessGameState game) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isReveal = game.phase == GuessGamePhase.reveal;
    final totalMs = switch (game.phase) {
      GuessGamePhase.playingClip => math.max(1, game.clipDurationSec) * 1000,
      GuessGamePhase.reveal => 5000,
      _ => math.max(1, game.guessSeconds) * 1000,
    };
    final remainingMs = game.stageEndsAtMs == null ? 0 : (game.stageEndsAtMs! - _nowMs).clamp(0, totalMs);
    final progress = remainingMs / totalMs;
    final remainingSec = (remainingMs / 1000).ceil();

    return Column(
      key: ValueKey('round-${game.round}-${isReveal ? 'reveal' : 'play'}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stage progression pills: 1s -> 10s -> 30s -> Full
        Row(
          children: [
            for (var i = 0; i < GuessGameState.stageDurationsSec.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: i == game.stage
                        ? cs.primary
                        : i < game.stage
                        ? cs.secondaryContainer
                        : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    GuessGameState.stageDurationsSec[i] == 0 ? 'Full' : '${GuessGameState.stageDurationsSec[i]}s',
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: i == game.stage
                          ? cs.onPrimary
                          : i < game.stage
                          ? cs.onSecondaryContainer
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),

        // Centerpiece: Mystery Vinyl OR Animated Reveal Card
        AnimatedSwitcher(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 380)),
          transitionBuilder: (child, anim) => ScaleTransition(
            scale: Tween(begin: 0.90, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: isReveal
              ? _RevealCard(
                  key: ValueKey('reveal-${game.round}'),
                  track: game.revealTrack,
                  winner: game.roundWinner,
                  points: game.roundPoints,
                  remainingSec: remainingSec,
                )
              : _MysteryVinylCard(
                  key: ValueKey('mystery-${game.round}-${game.stage}'),
                  vinyl: _vinylController,
                  pulse: _pulseController,
                  playing: game.phase == GuessGamePhase.playingClip || game.clipDurationSec == 0,
                  progress: progress,
                  remainingSec: remainingSec,
                  clipDurationSec: game.clipDurationSec,
                  stageIndex: game.stage,
                ),
        ),

        // Host controls during round
        if (isHost && !isReveal) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => widget.session.replayGameClip(),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Ulang Klip'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => widget.session.nextGameClue(),
                  icon: const Icon(Icons.skip_next_rounded, size: 18),
                  label: Text(
                    game.stage + 1 < GuessGameState.stageDurationsSec.length
                        ? 'Clue ${GuessGameState.stageDurationsSec[game.stage + 1] == 0 ? 'Full' : '${GuessGameState.stageDurationsSec[game.stage + 1]}s'}'
                        : 'Buka Jawaban',
                  ),
                ),
              ),
            ],
          ),
        ],

        // Live guesses feed
        if (game.recentGuesses.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in game.recentGuesses)
                AnimatedContainer(
                  duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: g.correct ? cs.primaryContainer : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: g.correct ? Border.all(color: cs.primary.withValues(alpha: 0.6)) : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        g.correct ? Icons.emoji_events_rounded : Icons.close_rounded,
                        size: 14,
                        color: g.correct ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${g.name}: ${g.text}',
                        style: text.labelMedium?.copyWith(
                          color: g.correct ? cs.onPrimaryContainer : cs.onSurface,
                          fontWeight: g.correct ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],

        const SizedBox(height: 18),
        _LeaderboardCard(entries: game.leaderboard),
      ],
    );
  }

  Widget _buildFinished(BuildContext context, bool isHost, GuessGameState game) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final board = game.leaderboard;
    final champion = board.isEmpty ? null : board.first;

    return Column(
      key: const ValueKey('finished'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card.filled(
          margin: EdgeInsets.zero,
          color: cs.primaryContainer,
          shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: cs.primary, borderRadius: LayoutPrefs.corner(18)),
                  child: Icon(Icons.emoji_events_rounded, size: 30, color: cs.onPrimary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Game Selesai',
                        style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                      ),
                      if (champion != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Juara: ${champion.key} (${champion.value} poin)',
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: cs.onPrimaryContainer.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _LeaderboardCard(entries: board, title: 'Klasemen Akhir'),
        if (isHost) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => widget.session.stopGuessGame(),
                  child: const Text('Kembali ke Room'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _starting ? null : _startGame,
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Main Lagi'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _startGame() async {
    setState(() => _starting = true);
    final ok = await widget.session.startGuessGame(
      totalRounds: _selectedRounds,
      guessSeconds: _selectedGuessSec,
      skipIntroSilence: _selectedSkipSilence,
    );
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada lagu YouTube Music di library anggota room untuk ditebak.')),
      );
    }
  }

  Widget _buildGuessBar(BuildContext context, GuessGameState game) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final recs = _recommendationsFor(game);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        border: Border(top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: LayoutPrefs.dur(const Duration(milliseconds: 180)),
                curve: Curves.easeOutCubic,
                child: recs.isEmpty
                    ? const SizedBox.shrink()
                    : Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        constraints: const BoxConstraints(maxHeight: 200),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHigh,
                          borderRadius: LayoutPrefs.corner(18),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: recs.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, indent: 44, color: cs.outlineVariant.withValues(alpha: 0.25)),
                          itemBuilder: (context, i) {
                            final item = recs[i];
                            return ListTile(
                              dense: true,
                              visualDensity: VisualDensity.compact,
                              leading: CircleAvatar(
                                radius: 14,
                                backgroundColor: cs.primaryContainer,
                                child: Icon(Icons.music_note_rounded, size: 15, color: cs.onPrimaryContainer),
                              ),
                              title: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                item.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                              trailing: Icon(Icons.north_west_rounded, size: 15, color: cs.onSurfaceVariant),
                              onTap: () => _sendGuess(item.title),
                            );
                          },
                        ),
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _guessController,
                      focusNode: _guessFocus,
                      textInputAction: TextInputAction.send,
                      onChanged: _onGuessChanged,
                      onSubmitted: (_) => _sendGuess(),
                      decoration: InputDecoration(
                        hintText: 'Tebak judul lagu...',
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(14)),
                    onPressed: _sendGuess,
                    child: const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: cs.onSecondaryContainer),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: cs.onSecondaryContainer, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _MysteryVinylCard extends StatelessWidget {
  const _MysteryVinylCard({
    super.key,
    required this.vinyl,
    required this.pulse,
    required this.playing,
    required this.progress,
    required this.remainingSec,
    required this.clipDurationSec,
    required this.stageIndex,
  });

  final AnimationController vinyl;
  final AnimationController pulse;
  final bool playing;
  final double progress;
  final int remainingSec;
  final int clipDurationSec;
  final int stageIndex;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final urgent = !playing && remainingSec <= 3 && remainingSec > 0;
    final ringColor = urgent ? cs.error : cs.primary;
    final maxPoints =
        GuessGameState.stageBasePoints[stageIndex.clamp(0, 3)] + GuessGameState.stageSpeedBonus[stageIndex.clamp(0, 3)];

    return SizedBox(
      width: double.infinity,
      child: Card.filled(
        margin: EdgeInsets.zero,
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            children: [
              SizedBox(
                width: 168,
                height: 168,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size.square(168),
                      painter: _CountdownRingPainter(
                        progress: progress,
                        color: ringColor,
                        track: cs.surfaceContainerHighest,
                      ),
                    ),
                    // Only the outer vinyl grooves rotate; the center badge stays upright!
                    RotationTransition(
                      turns: vinyl,
                      child: Container(
                        width: 136,
                        height: 136,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.surfaceContainerHigh,
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45), width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 94,
                          height: 94,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3), width: 1),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: ringColor),
                      alignment: Alignment.center,
                      child: playing
                          ? AnimatedBuilder(
                              animation: pulse,
                              builder: (_, _) => _MiniEqBars(phase: pulse.value, color: cs.onPrimary),
                            )
                          : Icon(Icons.question_mark_rounded, size: 28, color: cs.onPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                playing
                    ? (clipDurationSec == 0
                          ? 'Memutar full lagu (${remainingSec}d)'
                          : 'Mendengarkan klip ${clipDurationSec}s…')
                    : 'Waktunya menebak! (${remainingSec}d)',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: urgent ? cs.error : cs.onSurface),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  'Hingga +$maxPoints poin',
                  style: text.labelMedium?.copyWith(color: cs.onSecondaryContainer, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 5,
                  color: ringColor,
                  backgroundColor: cs.surfaceContainerHighest,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniEqBars extends StatelessWidget {
  const _MiniEqBars({required this.phase, required this.color});

  final double phase;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const heights = [0.45, 0.9, 0.65, 1.0, 0.55];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < heights.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: Container(
              width: 3.5,
              height: 8 + 16 * (0.5 + 0.5 * math.sin(phase * math.pi * 2 + i * 1.1)) * heights[i],
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
          ),
      ],
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({required this.progress, required this.color, required this.track});

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CountdownRingPainter old) => old.progress != progress || old.color != color;
}

class _RevealCard extends StatelessWidget {
  const _RevealCard({
    super.key,
    required this.track,
    required this.winner,
    required this.points,
    required this.remainingSec,
  });

  final SharedTrack? track;
  final String? winner;
  final int points;
  final int remainingSec;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: double.infinity,
      child: Card.filled(
        margin: EdgeInsets.zero,
        color: winner != null ? cs.primaryContainer.withValues(alpha: 0.7) : cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: winner != null ? cs.primary : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  winner != null ? '🏆 $winner benar! +$points poin' : 'Waktu habis — belum ada yang benar',
                  style: text.labelLarge?.copyWith(
                    color: winner != null ? cs.onPrimary : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (track != null) ...[
                ClipRRect(
                  borderRadius: LayoutPrefs.corner(18),
                  child: SizedBox.square(
                    dimension: 112,
                    child: track!.artworkUrl != null
                        ? Image.network(
                            track!.artworkUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: cs.surfaceContainerHighest,
                              child: Icon(Icons.music_note_rounded, size: 42, color: cs.onSurfaceVariant),
                            ),
                          )
                        : ColoredBox(
                            color: cs.surfaceContainerHighest,
                            child: Icon(Icons.music_note_rounded, size: 42, color: cs.onSurfaceVariant),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  track!.title,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  track!.artist,
                  style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
              Text(
                'Ronde berikutnya dalam ${remainingSec}d...',
                style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeaderboardCard extends StatelessWidget {
  const _LeaderboardCard({required this.entries, this.title = 'Leaderboard Sementara'});

  final List<MapEntry<String, int>> entries;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final topScore = math.max(1, entries.first.value);

    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(22)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.leaderboard_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            for (final (i, entry) in entries.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == 0
                              ? cs.primaryContainer
                              : i == 1
                              ? cs.secondaryContainer
                              : cs.surfaceContainerHighest,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          style: text.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: i == 0
                                ? cs.onPrimaryContainer
                                : i == 1
                                ? cs.onSecondaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500),
                        ),
                      ),
                      TweenAnimationBuilder<int>(
                        tween: IntTween(begin: 0, end: entry.value),
                        duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                        builder: (_, val, _) => Text(
                          '$val pts',
                          style: text.labelLarge?.copyWith(
                            color: i == 0 ? cs.primary : cs.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 6,
                      width: double.infinity,
                      child: Stack(
                        children: [
                          ColoredBox(color: cs.surfaceContainerHighest, child: const SizedBox.expand()),
                          AnimatedFractionallySizedBox(
                            duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.centerLeft,
                            widthFactor: (entry.value / topScore).clamp(entry.value > 0 ? 0.06 : 0.0, 1.0),
                            child: ColoredBox(
                              color: i == 0 ? cs.primary : cs.secondary,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
