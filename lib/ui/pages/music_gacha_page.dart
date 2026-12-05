import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/music_gacha.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/flower_cover.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Music Gacha: roll two dice, hop round the board and play what the space lands on.
class MusicGachaPage extends StatefulWidget {
  const MusicGachaPage({super.key, this.random});

  /// For tests: fixed rolls.
  final math.Random? random;

  static const positionKey = 'gacha.position';

  @override
  State<MusicGachaPage> createState() => _MusicGachaPageState();
}

class _MusicGachaPageState extends State<MusicGachaPage> with TickerProviderStateMixin {
  late final _random = widget.random ?? math.Random.secure();
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _drawnIds = <String>[];
  final _recentArtists = <String>[];
  var _position = 0;
  var _hopFrom = 0;
  var _dice = (1, 1);
  var _busy = false;
  GachaOutcome? _outcome;

  /// Full deduplicated pool across local library, playlists, recent history, and YouTube Music liked/recent songs.
  List<Track> _pool(PlayerController c) {
    final seen = <String>{};
    final out = <Track>[];
    void addAll(Iterable<Track>? tracks) {
      if (tracks == null) return;
      for (final t in tracks) {
        if (seen.add(t.id)) out.add(t);
      }
    }

    addAll(c.library);
    for (final p in c.playlists) {
      addAll(p.tracks);
    }
    addAll(c.recentlyPlayed);
    final yt = c.ytMusic.libraryNow;
    addAll(yt?.liked);
    addAll(yt?.recent);
    return out;
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final saved = prefs.getInt(MusicGachaPage.positionKey) ?? 0;
      final recent = prefs.getStringList('gacha.recentIds');
      if (recent != null && _drawnIds.isEmpty) {
        _drawnIds.addAll(recent.take(40));
      }
      if (mounted && !_busy) setState(() => _position = saved % MusicGacha.board.length);
    });
  }

  @override
  void dispose() {
    _hop.dispose();
    _spin.dispose();
    super.dispose();
  }

  Future<void> _roll(PlayerController c) async {
    final pool = _pool(c);
    if (_busy || pool.isEmpty) return;
    final dice = MusicGacha.roll(_random);
    final path = MusicGacha.path(_position, dice.$1 + dice.$2);
    setState(() {
      _busy = true;
      _outcome = null;
    });
    if (LayoutPrefs.effectiveMotion == Motion.full) {
      unawaited(HapticFeedback.mediumImpact());
      unawaited(_spin.forward(from: 0));
      while (_spin.isAnimating) {
        await Future<void>.delayed(const Duration(milliseconds: 70));
        if (!mounted) return;
        setState(() => _dice = (_random.nextInt(6) + 1, _random.nextInt(6) + 1));
      }
      setState(() => _dice = dice);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      for (final next in path) {
        if (!mounted) return;
        _hopFrom = _position;
        _position = next;
        await _hop.forward(from: 0);
        unawaited(HapticFeedback.selectionClick());
      }
      if (!mounted) return;
      unawaited(SystemSound.play(SystemSoundType.click));
      unawaited(HapticFeedback.heavyImpact());
    } else {
      _dice = dice;
      _position = path.last;
    }
    unawaited(SharedPreferences.getInstance().then((p) => p.setInt(MusicGachaPage.positionKey, _position)));
    final history = PlayHistory.instance;
    // Rolling window instead of full clear so the very next roll never repeats the song just drawn.
    final maxExclude = math.min(40, math.max(1, pool.length - 1));
    while (_drawnIds.length > maxExclude) {
      _drawnIds.removeAt(0);
    }
    final shuffledPool = List.of(pool)..shuffle(_random);
    final outcome = MusicGacha.draw(
      MusicGacha.board[_position].kind,
      shuffledPool,
      _random,
      playsOf: history.playsOf,
      lastPlayedSec: history.lastPlayedSec,
      excludeIds: _drawnIds.toSet(),
      excludeArtists: _recentArtists.toSet(),
    );
    for (final t in outcome.tracks) {
      _drawnIds.remove(t.id);
      _drawnIds.add(t.id);
      final artist = (t.artists.firstOrNull ?? '').trim().toLowerCase();
      if (artist.isNotEmpty) {
        _recentArtists.remove(artist);
        _recentArtists.add(artist);
        if (_recentArtists.length > 8) _recentArtists.removeAt(0);
      }
    }
    unawaited(
      SharedPreferences.getInstance().then((p) => p.setStringList('gacha.recentIds', _drawnIds.take(40).toList())),
    );
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
    if (outcome.tracks.isNotEmpty) {
      unawaited(c.playList(_withAutoplayFollowUp(outcome.tracks, pool), 0, from: tr.musicGacha));
    }
  }

  /// Appends shuffled follow-up songs from [pool] after the drawn gacha [tracks] so playback continues automatically.
  List<Track> _withAutoplayFollowUp(List<Track> tracks, List<Track> pool) {
    final chosenIds = {for (final t in tracks) t.id};
    final rest = [
      for (final t in pool)
        if (!chosenIds.contains(t.id)) t,
    ]..shuffle(_random);
    return [...tracks, ...rest.take(25)];
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.identity(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c.libraryRevision, c.ytMusic]),
      builder: (context, _) {
        final empty = _pool(c).isEmpty;
        return PageScaffold(
          title: tr.musicGacha,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(empty ? tr.gachaEmpty : tr.gachaIntro, style: TextStyle(color: AppColors.textSecondary)),
                        const SizedBox(height: 16),
                        AspectRatio(aspectRatio: 1, child: _board(c, empty)),
                        const SizedBox(height: 16),
                        AnimatedSwitcher(
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                          transitionBuilder: (child, animation) => AnimatedBuilder(
                            animation: animation,
                            child: child,
                            // The card turns over, like one drawn from a pile.
                            builder: (context, child) => Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0015)
                                ..rotateY((1 - animation.value) * math.pi / 2),
                              child: Opacity(opacity: animation.value.clamp(0, 1), child: child),
                            ),
                          ),
                          child: _outcome == null
                              ? const SizedBox.shrink()
                              : _ResultCard(
                                  key: ObjectKey(_outcome),
                                  outcome: _outcome!,
                                  total: _dice.$1 + _dice.$2,
                                  onRollAgain: () => _roll(c),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _board(PlayerController c, bool empty) => LayoutBuilder(
    builder: (context, box) {
      final cell = box.maxWidth / 6;
      Offset centre(int i) {
        final (col, row) = MusicGacha.cellOf(i);
        return Offset((col + 0.5) * cell, (row + 0.5) * cell);
      }

      final pawn = cell * 0.5;
      return Stack(
        children: [
          for (final (i, space) in MusicGacha.board.indexed)
            Positioned(
              left: MusicGacha.cellOf(i).$1 * cell,
              top: MusicGacha.cellOf(i).$2 * cell,
              width: cell,
              height: cell,
              child: _Space(index: i, space: space, landed: _outcome != null && i == _position, showLabel: cell >= 64),
            ),
          Positioned(
            left: cell * 1.1,
            top: cell * 1.1,
            width: cell * 3.8,
            height: cell * 3.8,
            child: _centre(c, empty, cell),
          ),
          AnimatedBuilder(
            animation: _hop,
            builder: (context, _) {
              final t = _hop.isAnimating ? Curves.easeInOut.transform(_hop.value) : 1.0;
              final from = _hop.isAnimating ? centre(_hopFrom) : centre(_position);
              final at = Offset.lerp(from, centre(_position), t)! - Offset(0, math.sin(math.pi * t) * cell * 0.55);
              return Positioned(
                left: at.dx - pawn / 2,
                top: at.dy - pawn / 2 - cell * 0.12,
                width: pawn,
                height: pawn,
                child: _Pawn(squash: _hop.isAnimating ? math.sin(math.pi * t) : 0),
              );
            },
          ),
        ],
      );
    },
  );

  Widget _centre(PlayerController c, bool empty, double cell) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(cell * 0.4),
        gradient: RadialGradient(
          colors: [AppColors.accent.withValues(alpha: 0.18), AppColors.accent.withValues(alpha: 0.04)],
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Riflay',
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: AppColors.accent,
                ),
              ),
              Text(tr.musicGacha, style: text.titleSmall?.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              AnimatedBuilder(
                animation: _spin,
                builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Die(value: _dice.$1, turn: _spin.value),
                    const SizedBox(width: 12),
                    _Die(value: _dice.$2, turn: -_spin.value),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: empty || _busy ? null : () => _roll(c),
                icon: const AppIcon(Icons.casino_rounded),
                label: Text(tr.gachaRoll),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A colour for each set of spaces, turned round the colour wheel from the accent.
Color _groupColor(int group) {
  final hsl = HSLColor.fromColor(AppColors.accent);
  return hsl
      .withHue((hsl.hue + 90 * group) % 360)
      .withSaturation(math.max(hsl.saturation, 0.55))
      .withLightness(AppColors.light ? 0.5 : 0.62)
      .toColor();
}

IconData _iconOf(GachaSpaceKind kind) => switch (kind) {
  GachaSpaceKind.start => Icons.flag_rounded,
  GachaSpaceKind.randomSong => Icons.shuffle_rounded,
  GachaSpaceKind.artist => Icons.person_rounded,
  GachaSpaceKind.album => Icons.album_rounded,
  GachaSpaceKind.forgotten => Icons.history_rounded,
  GachaSpaceKind.favorite => Icons.favorite_rounded,
  GachaSpaceKind.chance => Icons.style_rounded,
  GachaSpaceKind.shortSongs => Icons.bolt_rounded,
  GachaSpaceKind.longSongs => Icons.route_rounded,
  GachaSpaceKind.lossless => Icons.high_quality_rounded,
  GachaSpaceKind.recentlyAdded => Icons.fiber_new_rounded,
};

String _nameOf(GachaSpaceKind kind) => switch (kind) {
  GachaSpaceKind.start => tr.gachaSpaceStart,
  GachaSpaceKind.randomSong => tr.gachaSpaceRandom,
  GachaSpaceKind.artist => tr.gachaSpaceArtist,
  GachaSpaceKind.album => tr.gachaSpaceAlbum,
  GachaSpaceKind.forgotten => tr.gachaSpaceForgotten,
  GachaSpaceKind.favorite => tr.gachaSpaceFavorite,
  GachaSpaceKind.chance => tr.gachaSpaceChance,
  GachaSpaceKind.shortSongs => tr.gachaSpaceShort,
  GachaSpaceKind.longSongs => tr.gachaSpaceLong,
  GachaSpaceKind.lossless => tr.gachaSpaceLossless,
  GachaSpaceKind.recentlyAdded => tr.gachaSpaceRecent,
};

String _chanceName(GachaChance card) => switch (card) {
  GachaChance.threeRandom => tr.gachaChanceThreeRandom,
  GachaChance.recentlyAdded => tr.gachaChanceRecent,
  GachaChance.wholeAlbum => tr.gachaChanceAlbum,
  GachaChance.artistTrio => tr.gachaChanceArtistTrio,
  GachaChance.rollAgain => tr.gachaChanceRollAgain,
};

class _Space extends StatelessWidget {
  const _Space({required this.index, required this.space, required this.landed, required this.showLabel});

  final int index;
  final GachaSpace space;
  final bool landed;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final (col, row) = MusicGacha.cellOf(index);
    final group = space.group;
    final corner = (col == 0 || col == 5) && (row == 0 || row == 5);
    // The colour band faces the middle of the board.
    final band = row == 0
        ? Alignment.bottomCenter
        : row == 5
        ? Alignment.topCenter
        : col == 0
        ? Alignment.centerRight
        : Alignment.centerLeft;
    final horizontal = row == 0 || row == 5;
    final bandFirst = band == Alignment.topCenter || band == Alignment.centerLeft;
    final name = _nameOf(space.kind);
    return Semantics(
      label: name,
      child: Tooltip(
        message: name,
        child: AnimatedContainer(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 250)),
          margin: const EdgeInsets.all(2),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: corner ? AppColors.accent.withValues(alpha: 0.16) : AppColors.tile,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: landed ? AppColors.accent : AppColors.border, width: landed ? 2.5 : 1),
          ),
          // The colour band takes a fifth of the side facing the middle; the icon and name the rest.
          child: Flex(
            direction: horizontal ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (group != null && bandFirst) Expanded(child: ColoredBox(color: _groupColor(group))),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(_iconOf(space.kind), color: corner ? AppColors.accent : AppColors.textPrimary),
                        if (showLabel)
                          SizedBox(
                            width: 64,
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: TextStyle(fontSize: 9, height: 1.1, color: AppColors.textSecondary),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (group != null && !bandFirst) Expanded(child: ColoredBox(color: _groupColor(group))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pawn extends StatelessWidget {
  const _Pawn({required this.squash});

  /// 0 standing, 1 mid-air: stretched a little while it jumps.
  final double squash;

  @override
  Widget build(BuildContext context) {
    // M3 Expressive: the app's scalloped flower in the accent, a contrasting disc inside, lifted higher while it jumps.
    return Transform.rotate(
      angle: squash * math.pi / 6,
      child: Transform.scale(
        scaleX: 1 - squash * 0.12,
        scaleY: 1 + squash * 0.12,
        child: PhysicalShape(
          clipper: FlowerClipper(fit: true, scalloped: true),
          color: AppColors.accent,
          elevation: 3 + squash * 6,
          shadowColor: Colors.black.withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.onAccent),
              child: FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: AppIcon(Icons.headphones_rounded, color: AppColors.accent),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Die extends StatelessWidget {
  const _Die({required this.value, required this.turn});

  final int value;

  /// How far through its spin it is, 0–1 (negative turns the other way).
  final double turn;

  // Which of the 3 × 3 spots each face shows.
  static const _pips = {
    1: [4],
    2: [0, 8],
    3: [0, 4, 8],
    4: [0, 2, 6, 8],
    5: [0, 2, 4, 6, 8],
    6: [0, 2, 3, 5, 6, 8],
  };

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value',
    child: Transform.rotate(
      angle: Curves.easeOutCubic.transform(turn.abs()) * math.pi * 4 * turn.sign,
      child: Container(
        width: 44,
        height: 44,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: AppColors.inverse,
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 3))],
        ),
        child: GridView.count(
          crossAxisCount: 3,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            for (var i = 0; i < 9; i++)
              Center(
                child: _pips[value]!.contains(i)
                    ? Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: AppColors.onInverse, shape: BoxShape.circle),
                      )
                    : null,
              ),
          ],
        ),
      ),
    ),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({super.key, required this.outcome, required this.total, required this.onRollAgain});

  final GachaOutcome outcome;
  final int total;
  final VoidCallback onRollAgain;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.identity(context);
    final text = Theme.of(context).textTheme;
    final title = outcome.chance != null ? _chanceName(outcome.chance!) : _nameOf(outcome.space);
    final tracks = outcome.tracks;
    final group = MusicGacha.board.firstWhere((s) => s.kind == outcome.space).group;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: group == null ? AppColors.accent : _groupColor(group),
                  foregroundColor: AppColors.onAccent,
                  child: AppIcon(_iconOf(outcome.space)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr.gachaRolled(total), style: text.labelMedium?.copyWith(color: AppColors.textMuted)),
                      Text(title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      if (outcome.label case final label?) Text(label, style: text.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            if (outcome.fallback) ...[
              const SizedBox(height: 8),
              Text(tr.gachaFallback, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
            ],
            if (outcome.rollAgain) ...[
              const SizedBox(height: 12),
              Text(tr.gachaRollAgain, style: text.bodyLarge),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRollAgain,
                icon: const AppIcon(Icons.casino_rounded),
                label: Text(tr.gachaRoll),
              ),
            ],
            if (tracks.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final (i, t) in tracks.take(5).indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Artwork(track: t, size: 44),
                  title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => c.playList(tracks, i, from: tr.musicGacha),
                ),
              if (tracks.length > 5)
                Text('+${tracks.length - 5}', style: text.bodySmall?.copyWith(color: AppColors.textMuted)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => c.playList(tracks, 0, from: tr.musicGacha),
                    icon: const AppIcon(Icons.play_arrow_rounded),
                    label: Text(tr.play),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      c.addToQueue(tracks);
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.gachaAddedToQueue)));
                    },
                    icon: const AppIcon(Icons.queue_music_rounded),
                    label: Text(tr.addToQueue),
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
