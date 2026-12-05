import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/layout_prefs.dart';
import '../../services/listen_together/guess_game.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/listen_together/protocol.dart';
import '../../services/language.dart' show tr;
import '../widgets/app_icon.dart';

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
          child: const AppIcon(Icons.quiz_rounded, size: 20),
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
        trailing: const AppIcon(Icons.chevron_right_rounded),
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
  final _suggestScroll = ScrollController();
  int _selectedRounds = 5;
  int _selectedGuessSec = 15;
  bool _selectedSkipSilence = true;
  GuessSongSource _selectedSource = GuessSongSource.trulyRandom;
  String? _selectedHostPlaylistId;
  int? _myBattleCount;
  bool _loadingBattlePlaylist = false;
  int _selectedPoolLimit = 0; // 0 = Semua / Tanpa Batas
  GuessAnswerMode _selectedAnswerMode = GuessAnswerMode.typing;
  bool _starting = false;
  bool _hidden = false;

  // Autocomplete song recommendations above the guess input bar.
  String _guessQuery = '';
  List<({String title, String artist, String source})> _remoteSuggestions = const [];
  int _selectedSuggestion = -1;
  Timer? _suggestDebounce;
  int _suggestGen = 0;
  bool _searchingRemote = false;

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
    _suggestScroll.dispose();
    super.dispose();
  }

  void _onGuessChanged(String value) {
    final q = value.trim();
    setState(() {
      _guessQuery = q;
      _selectedSuggestion = -1;
      if (q.length < 2) {
        _remoteSuggestions = const [];
        _searchingRemote = false;
      } else {
        _searchingRemote = true;
      }
    });
    _suggestDebounce?.cancel();
    if (q.length < 2) return;
    final gen = ++_suggestGen;
    _suggestDebounce = Timer(const Duration(milliseconds: 180), () async {
      try {
        var results = await widget.session.player.ytMusic.searchSongs(q);
        if (results.isEmpty) {
          results = await widget.session.player.ytMusic.searchVideos(q);
        }
        if (!mounted || gen != _suggestGen) return;
        setState(() {
          _searchingRemote = false;
          _remoteSuggestions = [
            for (final r in results.take(8)) (title: r.title, artist: r.artist, source: 'YT Music'),
          ];
        });
      } catch (_) {
        if (mounted && gen == _suggestGen) {
          setState(() => _searchingRemote = false);
        }
      }
    });
  }

  List<({String title, String artist, String source})> _recommendationsFor(GuessGameState game) {
    final q = _guessQuery.toLowerCase();
    if (q.isEmpty) return const [];
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return const [];

    final seen = <String>{};
    final scored = <({int score, String title, String artist, String source})>[];

    void tryAdd(String title, String artist, String source, int sourceBias, {bool requireTokenMatch = true}) {
      if (title == '???' || artist == 'Tebak Lagu') return;
      final tl = title.toLowerCase();
      final al = artist.toLowerCase();
      final combined = '$tl $al';
      if (requireTokenMatch) {
        for (final tok in tokens) {
          if (!combined.contains(tok)) return;
        }
      }
      final key = '$tl|${al.split(',').first.trim()}';
      if (!seen.add(key)) return;
      var score = sourceBias;
      if (tl == q) {
        score += 100;
      } else if (tl.startsWith(q)) {
        score += 75;
      } else if (tl.contains(q)) {
        score += 50;
      } else if (al.startsWith(q)) {
        score += 45;
      } else if (al.contains(q)) {
        score += 35;
      } else {
        score += 20;
      }
      scored.add((score: score, title: title, artist: artist, source: source));
    }

    // 1. Active game & room catalog (highest relevance).
    for (final c in game.catalog) {
      tryAdd(c.title, c.artist, 'Room', 15);
    }
    // 2. Live YouTube Music search results (already semantically matched — allow Romaji/typos/aliases).
    for (final r in _remoteSuggestions) {
      tryAdd(r.title, r.artist, r.source, 12, requireTokenMatch: false);
    }
    // 3. Own playlists, liked songs, library, and recently played.
    for (final p in widget.session.player.playlists) {
      for (final t in p.tracks) {
        tryAdd(t.title, t.artist, 'Playlist', 8);
      }
    }
    if (widget.session.player.ytMusic.libraryNow case final online?) {
      for (final t in online.liked) {
        tryAdd(t.title, t.artist, 'Liked', 7);
      }
    }
    for (final t in widget.session.player.library) {
      tryAdd(t.title, t.artist, 'Library', 5);
    }
    for (final t in widget.session.player.recentlyPlayed) {
      tryAdd(t.title, t.artist, 'Library', 4);
    }

    scored.sort((a, b) {
      final c = b.score.compareTo(a.score);
      return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return [for (final s in scored.take(8)) (title: s.title, artist: s.artist, source: s.source)];
  }

  void _scrollSuggestionIntoView(int idx) {
    if (idx < 0 || !_suggestScroll.hasClients) return;
    const rowHeight = 52.0;
    final target = (idx * rowHeight - 40.0).clamp(0.0, _suggestScroll.position.maxScrollExtent);
    _suggestScroll.animateTo(target, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
  }

  void _sendGuess([String? overrideTitle]) {
    final text = (overrideTitle ?? _guessController.text).trim();
    if (text.isEmpty) return;
    widget.session.submitGameGuess(text);
    _guessController.clear();
    _suggestDebounce?.cancel();
    setState(() {
      _guessQuery = '';
      _selectedSuggestion = -1;
      _searchingRemote = false;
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
                const AppIcon(Icons.quiz_rounded, size: 22),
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
                  icon: const AppIcon(Icons.stop_circle_outlined, size: 18),
                  label: Text(tr.gameEnd),
                ),
            ],
          ),
          body: !inSession
              ? Center(child: Text(tr.listenTogetherEnded, style: text.bodyLarge))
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
                      child: AppIcon(Icons.music_note_rounded, size: 28, color: cs.onPrimaryContainer),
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
                  switch (_selectedSource) {
                    GuessSongSource.trulyRandom =>
                      'Lagu dipilih acak global langsung dari YouTube Music (bukan dari playlist). Tebak judul secepat mungkin dari klip bertahap.',
                    GuessSongSource.hostOnly =>
                      'Lagu diacak dari library atau playlist pilihan Host. Tidak ada lagu yang diulang dalam 1 loop.',
                    GuessSongSource.friendsOnly =>
                      'Lagu diacak khusus dari playlist & library teman-teman yang ada di room.',
                    GuessSongSource.roomCombined =>
                      'Lagu diacak secara adil dari playlist & library semua orang di room tanpa pengulangan dalam 1 loop.',
                  },
                  style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const _InfoPill(icon: Icons.timer_outlined, label: '1s › 10s › 30s › Full'),
                    if (isHost)
                      _InfoPill(
                        icon: Icons.library_music_outlined,
                        label: switch (_selectedSource) {
                          GuessSongSource.trulyRandom => 'Acak Global YT Music',
                          GuessSongSource.hostOnly => '${session.hostPoolCount} lagu Host',
                          GuessSongSource.friendsOnly => '${session.friendsPoolCount} lagu Teman',
                          GuessSongSource.roomCombined => '$poolCount lagu Room',
                        },
                      ),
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
                  Text('Sumber Lagu', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final opt in const [
                        (GuessSongSource.trulyRandom, 'Acak Global', Icons.public_rounded),
                        (GuessSongSource.hostOnly, 'Playlist Host', Icons.person_rounded),
                        (GuessSongSource.friendsOnly, 'Playlist Teman', Icons.group_rounded),
                        (GuessSongSource.roomCombined, 'Campur Room', Icons.shuffle_rounded),
                      ])
                        ChoiceChip(
                          avatar: AppIcon(opt.$3, size: 16),
                          label: Text(opt.$2),
                          selected: _selectedSource == opt.$1,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _selectedSource = opt.$1),
                        ),
                    ],
                  ),
                  if (_selectedSource == GuessSongSource.hostOnly ||
                      _selectedSource == GuessSongSource.roomCombined) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      initialValue: _selectedHostPlaylistId,
                      isExpanded: true,
                      dropdownColor: cs.surfaceContainerHighest.withAlpha(255),
                      borderRadius: LayoutPrefs.corner(16),
                      menuMaxHeight: 320,
                      decoration: InputDecoration(
                        labelText: _selectedSource == GuessSongSource.roomCombined
                            ? 'Playlist Host untuk Campur Room'
                            : 'Pilih Playlist Host',
                        isDense: true,
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: LayoutPrefs.corner(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Semua Playlist & Library Host')),
                        for (final p in session.player.playlists)
                          DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text('${p.name} (${p.tracks.length})', overflow: TextOverflow.ellipsis),
                          ),
                        if (session.player.ytMusic.libraryNow case final online?)
                          for (final pl in online.playlists)
                            DropdownMenuItem<String?>(
                              value: pl.id,
                              child: Text(
                                'YT · ${pl.title}${pl.count > 0 ? ' (${pl.count})' : ''}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: (v) async {
                        setState(() {
                          _selectedHostPlaylistId = v;
                          _loadingBattlePlaylist = true;
                        });
                        final count = await session.setMyBattlePlaylist(v);
                        if (mounted) {
                          setState(() {
                            _myBattleCount = count;
                            _loadingBattlePlaylist = false;
                          });
                        }
                      },
                    ),
                    if (_loadingBattlePlaylist || _myBattleCount != null || session.friendsPoolCount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        _loadingBattlePlaylist
                            ? 'Memuat lagu playlist…'
                            : [
                                if (_myBattleCount != null) 'Host: $_myBattleCount lagu siap',
                                if (session.friendsPoolCount > 0) 'Teman: ${session.friendsPoolCount} lagu terkumpul',
                              ].join(' · '),
                        style: text.labelSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Text('Mode Jawaban', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  SegmentedButton<GuessAnswerMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: GuessAnswerMode.typing,
                        icon: AppIcon(Icons.keyboard_rounded, size: 17),
                        label: Text('Ketik Bebas'),
                      ),
                      ButtonSegment(
                        value: GuessAnswerMode.multipleChoice,
                        icon: AppIcon(Icons.grid_view_rounded, size: 17),
                        label: Text('Pilihan Ganda'),
                      ),
                    ],
                    selected: {_selectedAnswerMode},
                    onSelectionChanged: (s) => setState(() => _selectedAnswerMode = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text('Ukuran Pool Shuffle', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 50, label: Text('50')),
                      ButtonSegment(value: 150, label: Text('150')),
                      ButtonSegment(value: 300, label: Text('300')),
                      ButtonSegment(value: 0, label: Text(tr.all)),
                    ],
                    selected: {_selectedPoolLimit},
                    onSelectionChanged: (s) => setState(() => _selectedPoolLimit = s.first),
                  ),
                  const SizedBox(height: 16),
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
                  Text(tr.gameGuessTimePerStage, style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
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
                        : const AppIcon(Icons.play_arrow_rounded),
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
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: AppIcon(Icons.queue_music_rounded, size: 22, color: cs.onPrimaryContainer),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Playlist Kamu untuk Battle',
                              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Pilih playlist yang mau kamu bawa saat Host memulai game',
                              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedHostPlaylistId,
                    isExpanded: true,
                    dropdownColor: cs.surfaceContainerHighest.withAlpha(255),
                    borderRadius: LayoutPrefs.corner(16),
                    menuMaxHeight: 320,
                    decoration: InputDecoration(
                      labelText: 'Playlist Battle Kamu',
                      isDense: true,
                      filled: true,
                      fillColor: cs.surfaceContainerHigh,
                      border: OutlineInputBorder(
                        borderRadius: LayoutPrefs.corner(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Semua Playlist & Library Kamu')),
                      for (final p in session.player.playlists)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.name} (${p.tracks.length})', overflow: TextOverflow.ellipsis),
                        ),
                      if (session.player.ytMusic.libraryNow case final online?)
                        for (final pl in online.playlists)
                          DropdownMenuItem<String?>(
                            value: pl.id,
                            child: Text(
                              'YT · ${pl.title}${pl.count > 0 ? ' (${pl.count})' : ''}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    ],
                    onChanged: (v) async {
                      setState(() {
                        _selectedHostPlaylistId = v;
                        _loadingBattlePlaylist = true;
                      });
                      final count = await session.setMyBattlePlaylist(v);
                      if (mounted) {
                        setState(() {
                          _myBattleCount = count;
                          _loadingBattlePlaylist = false;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (_loadingBattlePlaylist)
                        const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        AppIcon(Icons.hourglass_top_rounded, size: 16, color: cs.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _loadingBattlePlaylist
                              ? 'Mengirim playlist battle ke Host…'
                              : _myBattleCount != null
                              ? '$_myBattleCount lagu terkirim · Menunggu Host memulai…'
                              : 'Menunggu Host memulai game…',
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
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
        // Unified M3 Expressive stage capsule: 1s → 10s → 30s → Full
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              for (var i = 0; i < GuessGameState.stageDurationsSec.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: AnimatedContainer(
                    duration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: i == game.stage
                          ? cs.primary
                          : i < game.stage
                          ? cs.primaryContainer.withValues(alpha: 0.5)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (i < game.stage) ...[
                          AppIcon(Icons.check_rounded, size: 14, color: cs.onPrimaryContainer),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          GuessGameState.stageDurationsSec[i] == 0 ? 'Full' : '${GuessGameState.stageDurationsSec[i]}s',
                          style: text.labelLarge?.copyWith(
                            fontWeight: i == game.stage ? FontWeight.w800 : FontWeight.w600,
                            color: i == game.stage
                                ? cs.onPrimary
                                : i < game.stage
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Centerpiece: Mystery Vinyl OR Animated Reveal Card
        AnimatedSwitcher(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 380)),
          transitionBuilder: (child, anim) => ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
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
                  actions: isHost
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => widget.session.replayGameClip(),
                              icon: const AppIcon(Icons.replay_rounded, size: 18),
                              label: const Text('Ulang Klip'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                shape: const StadiumBorder(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              onPressed: () => widget.session.nextGameClue(),
                              icon: const AppIcon(Icons.skip_next_rounded, size: 18),
                              label: Text(
                                game.stage + 1 < GuessGameState.stageDurationsSec.length
                                    ? 'Clue ${GuessGameState.stageDurationsSec[game.stage + 1] == 0 ? 'Full' : '${GuessGameState.stageDurationsSec[game.stage + 1]}s'}'
                                    : 'Buka Jawaban',
                              ),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                shape: const StadiumBorder(),
                              ),
                            ),
                          ],
                        )
                      : null,
                ),
        ),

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
                      AppIcon(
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
                  child: AppIcon(Icons.emoji_events_rounded, size: 30, color: cs.onPrimary),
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
                  child: Text(tr.gameBackToRoom),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _starting ? null : _startGame,
                  icon: const AppIcon(Icons.replay_rounded),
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
      source: _selectedSource,
      hostPlaylistId: _selectedSource == GuessSongSource.hostOnly ? _selectedHostPlaylistId : null,
      poolLimit: _selectedPoolLimit,
      answerMode: _selectedAnswerMode,
    );
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) {
      final msg = switch (_selectedSource) {
        GuessSongSource.trulyRandom => 'Gagal mengambil lagu acak dari YouTube Music. Cek koneksi internet kamu.',
        GuessSongSource.hostOnly => 'Belum ada lagu YouTube Music di playlist/library Host.',
        GuessSongSource.friendsOnly => 'Belum ada teman di room yang punya lagu YouTube Music di playlist/library.',
        GuessSongSource.roomCombined => 'Belum ada lagu YouTube Music di library anggota room untuk ditebak.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Widget _buildGuessBar(BuildContext context, GuessGameState game) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // Mode Pilihan Ganda (A / B / C / D) — clean 2x2 Material 3 Expressive cards.
    if (game.answerMode == GuessAnswerMode.multipleChoice && game.choices.isNotEmpty) {
      const letters = ['A', 'B', 'C', 'D'];
      final wrongTexts = {
        for (final g in game.recentGuesses)
          if (!g.correct) normalizeGuessTitle(g.text),
      };
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var row = 0; row < game.choices.length; row += 2) ...[
                  if (row > 0) const SizedBox(height: 8),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var col = 0; col < 2; col++) ...[
                          if (col > 0) const SizedBox(width: 8),
                          if (row + col < game.choices.length)
                            Expanded(
                              child: Builder(
                                builder: (context) {
                                  final idx = row + col;
                                  final opt = game.choices[idx];
                                  final eliminated = wrongTexts.contains(normalizeGuessTitle(opt.title));
                                  return Material(
                                    color: eliminated
                                        ? cs.surfaceContainerLow.withValues(alpha: 0.55)
                                        : cs.surfaceContainerHigh,
                                    borderRadius: LayoutPrefs.corner(20),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: eliminated ? null : () => _sendGuess(opt.title),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 30,
                                              height: 30,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: eliminated ? cs.surfaceContainerHighest : cs.primaryContainer,
                                                borderRadius: LayoutPrefs.corner(10),
                                              ),
                                              child: Text(
                                                letters[idx],
                                                style: text.labelLarge?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color: eliminated ? cs.onSurfaceVariant : cs.onPrimaryContainer,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    opt.title,
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: text.bodyMedium?.copyWith(
                                                      fontWeight: FontWeight.w600,
                                                      decoration: eliminated ? TextDecoration.lineThrough : null,
                                                      color: eliminated ? cs.onSurfaceVariant : cs.onSurface,
                                                      height: 1.2,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    opt.artist,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            )
                          else
                            const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // Mode Ketik Bebas — floating M3 Expressive dock with separated segmented suggestions + ↑/↓/Enter navigation.
    final recs = _recommendationsFor(game);
    final activeIdx = (_selectedSuggestion >= 0 && _selectedSuggestion < recs.length) ? _selectedSuggestion : -1;
    const outerR = Radius.circular(18);
    const innerR = Radius.circular(6);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: LayoutPrefs.dur(const Duration(milliseconds: 160)),
                curve: Curves.easeOutCubic,
                child: recs.isEmpty
                    ? const SizedBox.shrink()
                    : Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        constraints: const BoxConstraints(maxHeight: 268),
                        child: ListView.separated(
                          controller: _suggestScroll,
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: recs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 3),
                          itemBuilder: (context, i) {
                            final item = recs[i];
                            final selected = i == activeIdx;
                            return Material(
                              color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.vertical(
                                top: i == 0 ? outerR : innerR,
                                bottom: i == recs.length - 1 ? outerR : innerR,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _sendGuess(item.title),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: selected ? cs.primary : cs.surfaceContainerHighest,
                                          borderRadius: LayoutPrefs.corner(10),
                                        ),
                                        child: AppIcon(
                                          Icons.music_note_rounded,
                                          size: 16,
                                          color: selected ? cs.onPrimary : cs.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.bodyMedium?.copyWith(
                                                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                                                color: selected ? cs.onPrimaryContainer : cs.onSurface,
                                              ),
                                            ),
                                            Text(
                                              item.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.labelSmall?.copyWith(
                                                color: selected
                                                    ? cs.onPrimaryContainer.withValues(alpha: 0.82)
                                                    : cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? cs.primary.withValues(alpha: 0.18)
                                              : cs.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          item.source,
                                          style: text.labelSmall?.copyWith(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      AppIcon(
                                        selected ? Icons.keyboard_return_rounded : Icons.north_west_rounded,
                                        size: 16,
                                        color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
              Material(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 5, 4),
                  child: Row(
                    children: [
                      const SizedBox(width: 10),
                      if (_searchingRemote)
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                        )
                      else
                        AppIcon(Icons.search_rounded, size: 20, color: cs.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Focus(
                          onKeyEvent: (_, event) {
                            if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                              return KeyEventResult.ignored;
                            }
                            if (recs.isNotEmpty) {
                              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                                final next = (_selectedSuggestion + 1) % recs.length;
                                setState(() => _selectedSuggestion = next);
                                _scrollSuggestionIntoView(next);
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                                final prev = _selectedSuggestion <= 0 ? recs.length - 1 : _selectedSuggestion - 1;
                                setState(() => _selectedSuggestion = prev);
                                _scrollSuggestionIntoView(prev);
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.escape) {
                                if (_selectedSuggestion != -1) {
                                  setState(() => _selectedSuggestion = -1);
                                  return KeyEventResult.handled;
                                }
                              }
                              if ((event.logicalKey == LogicalKeyboardKey.enter ||
                                      event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                                  activeIdx >= 0) {
                                _sendGuess(recs[activeIdx].title);
                                return KeyEventResult.handled;
                              }
                            }
                            return KeyEventResult.ignored;
                          },
                          child: TextField(
                            controller: _guessController,
                            focusNode: _guessFocus,
                            textInputAction: TextInputAction.send,
                            onChanged: _onGuessChanged,
                            onSubmitted: (_) => _sendGuess(activeIdx >= 0 ? recs[activeIdx].title : null),
                            decoration: InputDecoration(
                              hintText: tr.gameGuessHint,
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(12),
                          minimumSize: const Size(42, 42),
                        ),
                        onPressed: () => _sendGuess(activeIdx >= 0 ? recs[activeIdx].title : null),
                        child: const AppIcon(Icons.send_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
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
          AppIcon(icon, size: 15, color: cs.onSecondaryContainer),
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
    this.actions,
  });

  final AnimationController vinyl;
  final AnimationController pulse;
  final bool playing;
  final double progress;
  final int remainingSec;
  final int clipDurationSec;
  final int stageIndex;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final urgent = !playing && remainingSec <= 3 && remainingSec > 0;
    final ringColor = urgent ? cs.error : cs.primary;
    final maxPoints =
        GuessGameState.stageBasePoints[stageIndex.clamp(0, 3)] + GuessGameState.stageSpeedBonus[stageIndex.clamp(0, 3)];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: LayoutPrefs.corner(32),
        color: cs.surfaceContainerLow.withValues(alpha: 0.92),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.28)),
        gradient: RadialGradient(
          center: const Alignment(0, -0.15),
          radius: 0.85,
          colors: [
            ringColor.withValues(alpha: playing ? 0.18 : 0.11),
            cs.surfaceContainerLow.withValues(alpha: 0.92),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          children: [
            // Top HUD row: Live status pill + Max points badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: urgent
                        ? cs.errorContainer
                        : playing
                        ? cs.primaryContainer
                        : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: urgent
                              ? cs.error
                              : playing
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        playing
                            ? (clipDurationSec == 0 ? 'Full Lagu' : 'Klip ${clipDurationSec}s')
                            : 'Waktunya Menebak',
                        style: text.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: urgent
                              ? cs.onErrorContainer
                              : playing
                              ? cs.onPrimaryContainer
                              : cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(Icons.bolt_rounded, size: 15, color: cs.onSecondaryContainer),
                      const SizedBox(width: 3),
                      Text(
                        '+$maxPoints pts',
                        style: text.labelMedium?.copyWith(
                          color: cs.onSecondaryContainer,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Vinyl centerpiece with ambient pulse halo & smooth countdown arc
            SizedBox(
              width: 188,
              height: 188,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (playing)
                    AnimatedBuilder(
                      animation: pulse,
                      builder: (_, _) {
                        final s = 0.94 + 0.1 * math.sin(pulse.value * math.pi * 2);
                        return Transform.scale(
                          scale: s,
                          child: Container(
                            width: 174,
                            height: 174,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ringColor.withValues(alpha: 0.12),
                            ),
                          ),
                        );
                      },
                    ),
                  CustomPaint(
                    size: const Size.square(182),
                    painter: _CountdownRingPainter(
                      progress: progress,
                      color: ringColor,
                      track: cs.surfaceContainerHighest.withValues(alpha: 0.7),
                    ),
                  ),
                  RotationTransition(
                    turns: vinyl,
                    child: Container(
                      width: 146,
                      height: 146,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: [
                            cs.surfaceContainerHighest,
                            cs.surfaceContainerHigh,
                            cs.surfaceContainerHighest,
                            cs.surfaceContainerHigh,
                            cs.surfaceContainerHighest,
                          ],
                        ),
                        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5), width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.32), width: 1),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 82,
                          height: 82,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.24), width: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ringColor,
                      boxShadow: [
                        BoxShadow(
                          color: ringColor.withValues(alpha: 0.35),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: playing
                        ? AnimatedBuilder(
                            animation: pulse,
                            builder: (_, _) => _MiniEqBars(phase: pulse.value, color: cs.onPrimary),
                          )
                        : AppIcon(Icons.question_mark_rounded, size: 30, color: cs.onPrimary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '${remainingSec}d',
              style: text.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: urgent ? cs.error : cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              playing
                  ? 'Dengarkan baik-baik…'
                  : 'Ketik judul atau nama artis di bawah',
              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (actions != null) ...[
              const SizedBox(height: 18),
              actions!,
            ],
          ],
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
                              child: AppIcon(Icons.music_note_rounded, size: 42, color: cs.onSurfaceVariant),
                            ),
                          )
                        : ColoredBox(
                            color: cs.surfaceContainerHighest,
                            child: AppIcon(Icons.music_note_rounded, size: 42, color: cs.onSurfaceVariant),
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

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.9),
        borderRadius: LayoutPrefs.corner(26),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AppIcon(Icons.emoji_events_rounded, size: 16, color: cs.onPrimaryContainer),
              ),
              const SizedBox(width: 10),
              Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${entries.length} pemain',
                  style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final (i, entry) in entries.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            ClipRRect(
              borderRadius: LayoutPrefs.corner(16),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(color: cs.surfaceContainerHigh.withValues(alpha: 0.75)),
                  ),
                  Positioned.fill(
                    child: AnimatedFractionallySizedBox(
                      duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      widthFactor: (entry.value / topScore).clamp(entry.value > 0 ? 0.08 : 0.0, 1.0),
                      child: ColoredBox(
                        color: (i == 0 ? cs.primary : cs.secondary).withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == 0
                                ? cs.primary
                                : i == 1
                                ? cs.secondaryContainer
                                : cs.surfaceContainerHighest,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${i + 1}',
                            style: text.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: i == 0
                                  ? cs.onPrimary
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
                            style: text.bodyMedium?.copyWith(fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w600),
                          ),
                        ),
                        TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: entry.value),
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                          builder: (_, val, _) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: i == 0 ? cs.primaryContainer : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$val pts',
                              style: text.labelMedium?.copyWith(
                                color: i == 0 ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
