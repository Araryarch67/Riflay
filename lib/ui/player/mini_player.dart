import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/player_controller.dart';
import '../widgets/controls.dart';
import '../theme.dart';
import '../widgets/marquee_text.dart';
import '../ytmusic_edit.dart';
import 'more_sheet.dart';
import 'player_common.dart';
import '../../services/language.dart';
import '../widgets/app_icon.dart';
import '../../services/video_mode.dart';
import '../widgets/video_mode.dart' show TrackVisual;

/// Floating bar above the bottom tabs on phones, tinted with the cover colour.
/// Cover, title, like, play / pause and next; swipe sideways to change song,
/// down to close; long-press for the rest (queue, lyrics, sleep timer…).
double _radius(MiniPlayerStyle look) => switch (look) {
  MiniPlayerStyle.classic => 8.0,
  MiniPlayerStyle.capsule => 32.0,
  // Tonal: round ends whatever its height.
  MiniPlayerStyle.tonal => 40.0,
  // Its top corners; the bottom ones are a quarter of them (see below).
  MiniPlayerStyle.card => 24.0,
  MiniPlayerStyle.plain => 16.0,
};

// The newer looks line up with the tab bar under them: as wide as Floating's and Capsule's bars.
EdgeInsets _margin(MiniPlayerStyle look) => switch (look) {
  MiniPlayerStyle.classic || MiniPlayerStyle.capsule => const EdgeInsets.fromLTRB(8, 0, 8, 6),
  MiniPlayerStyle.tonal => const EdgeInsets.fromLTRB(13, 0, 13, 16),
  MiniPlayerStyle.card => const EdgeInsets.fromLTRB(12, 0, 12, 3),
  MiniPlayerStyle.plain => const EdgeInsets.fromLTRB(26, 0, 26, 4),
};

/// The mini player's visible card within [anchor] (the area its drag listens on, margin included) and its corner
/// radius: where and in what shape Now Playing grows from. [glass] for Liquid glass's own mini player.
({Rect rect, double radius}) miniPlayerCard(Rect anchor, {required bool glass}) {
  if (glass) return (rect: anchor, radius: LayoutPrefs.radius(29));
  final look = LayoutPrefs.instance.miniPlayer;
  return (rect: _margin(look).deflateRect(anchor), radius: LayoutPrefs.radius(_radius(look)));
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

/// Swiping the song sideways changes it: left goes to the previous song, right goes to the next.
mixin _SongSwipe<T extends StatefulWidget> on State<T> {
  /// How far the song is being dragged sideways.
  final _drag = ValueNotifier<double>(0);

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  void _endDrag(PlayerController c, DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final dx = _drag.value;
    _drag.value = 0;
    final threshold = LayoutPrefs.instance.swipeDistance;
    final velocity = 600 * threshold / 72;
    if (dx < -threshold || v < -velocity) {
      c.previousTrack();
    } else if (dx > threshold || v > velocity) {
      c.next();
    }
  }

  /// [child] following the finger, fading as it goes.
  Widget _swipeable(PlayerController c, Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragUpdate: (d) => _drag.value += d.delta.dx,
    onHorizontalDragEnd: (d) => _endDrag(c, d),
    onHorizontalDragCancel: () => _drag.value = 0,
    child: ValueListenableBuilder<double>(
      valueListenable: _drag,
      builder: (context, dx, child) => Transform.translate(
        offset: Offset(dx, 0),
        child: Opacity(opacity: (1 - dx.abs() / 240).clamp(0.3, 1), child: child),
      ),
      child: child,
    ),
  );
}

/// Connects either mini-player skin to the phone shell's interactive expansion.
/// The mini player's picture: [cover] for a song; while a YouTube video plays in video mode, the video itself,
/// 16:9 and [height] tall, as the bar on a computer shows its thumbnail.
Widget _miniArt(Track track, double height, Widget cover) => ValueListenableBuilder(
  valueListenable: VideoMode.youtube,
  builder: (context, video, _) => !video || track.videoId == null
      ? cover
      : ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: height * 16 / 9,
            height: height,
            child: TrackVisual(
              track: track,
              fill: true,
              expandable: false,
              cover: Artwork(track: track, radius: 0),
            ),
          ),
        ),
);

class MiniPlayerExpansion extends InheritedWidget {
  const MiniPlayerExpansion({
    super.key,
    required this.anchorKey,
    required this.update,
    required this.finish,
    required super.child,
  });

  final GlobalKey anchorKey;

  final void Function(Rect origin, double distance) update;
  final void Function(double velocity, {required bool cancelled}) finish;

  static MiniPlayerExpansion? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType();

  @override
  bool updateShouldNotify(MiniPlayerExpansion oldWidget) => update != oldWidget.update || finish != oldWidget.finish;
}

class _MiniPlayerDrag extends StatefulWidget {
  const _MiniPlayerDrag({required this.onOpen, required this.onDismiss, required this.child});

  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_MiniPlayerDrag> createState() => _MiniPlayerDragState();
}

class _MiniPlayerDragState extends State<_MiniPlayerDrag> {
  final _offset = ValueNotifier<double>(0);
  double _distance = 0;
  Rect? _origin;
  bool _expanding = false;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  void _finish(MiniPlayerExpansion expansion, double velocity, {bool cancelled = false}) {
    final origin = _origin;
    if (_expanding) {
      expansion.finish(velocity, cancelled: cancelled);
    } else if (!cancelled && origin != null && (_distance > origin.height * 0.4 || velocity > 650)) {
      widget.onDismiss();
    }
    _offset.value = 0;
    _origin = null;
    _expanding = false;
  }

  @override
  Widget build(BuildContext context) {
    final expansion = MiniPlayerExpansion.of(context);
    if (expansion == null) {
      return Dismissible(
        key: const ValueKey('mini-player-dismiss'),
        direction: DismissDirection.vertical,
        dismissThresholds: const {DismissDirection.up: 0.42, DismissDirection.down: 0.4},
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.down) return true;
          widget.onOpen();
          return false;
        },
        onDismissed: (_) => widget.onDismiss(),
        child: widget.child,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      key: expansion.anchorKey,
      onVerticalDragStart: (_) {
        final box = context.findRenderObject() as RenderBox;
        _origin = box.localToGlobal(Offset.zero) & box.size;
        _distance = 0;
        _expanding = false;
      },
      onVerticalDragUpdate: (details) {
        final origin = _origin;
        if (origin == null) return;
        _distance += details.delta.dy;
        if (_distance < 0 || _expanding) {
          _expanding = true;
          _offset.value = 0;
          expansion.update(origin, (-_distance).clamp(0, double.infinity));
        } else {
          _offset.value = _distance.clamp(0, origin.height);
        }
      },
      onVerticalDragEnd: (details) => _finish(expansion, details.primaryVelocity ?? 0),
      onVerticalDragCancel: () => _finish(expansion, 0, cancelled: true),
      child: ValueListenableBuilder<double>(
        valueListenable: _offset,
        child: widget.child,
        builder: (context, down, child) => Transform.translate(offset: Offset(0, down), child: child),
      ),
    );
  }
}

final _hiddenMiniTrack = Track(id: 'tebak-lagu-hidden', uri: Uri(), title: '???', artist: 'Tebak Lagu');

class _MiniPlayerState extends State<MiniPlayer> with _SongSwipe {
  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final session = ListenTogether.of(c);
    // Only the song decides what the bar is; play / pause have their own listener below.
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => PlayerSelect<Track?>(
        select: (c) => c.currentTrack,
        builder: (context, track, _) {
          if (track == null) return const SizedBox.shrink();
          return _bar(context, c, session.game.hidingTrack ? _hiddenMiniTrack : track);
        },
      ),
    );
  }

  Widget _bar(BuildContext context, PlayerController c, Track track) {
    final text = Theme.of(context).textTheme;
    final look = LayoutPrefs.instance.miniPlayer;
    final capsule = look == MiniPlayerStyle.capsule;
    final colors = AppColors.of(context);
    final tint = HSLColor.fromColor(colors.accent);
    // Tonal: a pale wash of the accent with ink of the same hue, whatever the theme's brightness.
    final wash = tint.withLightness(0.86).toColor();
    final ink = tint.withLightness(0.2).toColor();
    final radius = _radius(look);
    final margin = _margin(look);
    final inner = switch (look) {
      MiniPlayerStyle.classic || MiniPlayerStyle.capsule => const EdgeInsets.fromLTRB(8, 8, 2, 6),
      MiniPlayerStyle.tonal => const EdgeInsets.fromLTRB(10, 10, 9, 10),
      MiniPlayerStyle.card => const EdgeInsets.fromLTRB(10, 8, 8, 8),
      MiniPlayerStyle.plain => const EdgeInsets.fromLTRB(9, 9, 9, 9),
    };
    final coverSize = switch (look) {
      MiniPlayerStyle.classic || MiniPlayerStyle.capsule => 40.0,
      MiniPlayerStyle.tonal => 50.0,
      // With its ring, 56.
      MiniPlayerStyle.card => 52.0,
      MiniPlayerStyle.plain => 52.0,
    };
    final newer = look != MiniPlayerStyle.classic && !capsule;
    final title = look == MiniPlayerStyle.tonal ? ink : null;
    final subtitle = switch (look) {
      MiniPlayerStyle.tonal => ink.withValues(alpha: 0.75),
      MiniPlayerStyle.plain => AppColors.textPrimary,
      _ => AppColors.textSecondary,
    };
    final album = track.album ?? '';
    Widget withProgress(Widget child) => look == MiniPlayerStyle.card
        ? child // Its progress is the ring around the cover.
        : _MiniPlaybackBorder(
            track: track,
            color: title ?? colors.textPrimary,
            radius: LayoutPrefs.radius(radius),
            child: child,
          );
    return AccentBuilder(
      track: track,
      builder: (context, accent) => _MiniPlayerDrag(
        onOpen: widget.onOpen,
        onDismiss: c.closePlayer,
        child: Padding(
          padding: margin,
          child: _MiniSurface(
            solid: newer && look != MiniPlayerStyle.plain,
            always: look == MiniPlayerStyle.plain,
            color: switch (look) {
              MiniPlayerStyle.classic || MiniPlayerStyle.capsule => AppColors.sink(accent, 0.75),
              MiniPlayerStyle.tonal => wash,
              MiniPlayerStyle.card => colors.raised,
              // Frosted glass, as the Capsule bar under it.
              MiniPlayerStyle.plain => capsuleGlass(colors),
            },
            // The newer looks keep their own corners whatever Settings › Corners says: they copy a set shape.
            // Card and the Floating bar under it read as one card cut in two: round outer corners, tight inner ones.
            borderRadius: look == MiniPlayerStyle.card
                ? BorderRadius.vertical(top: Radius.circular(radius), bottom: Radius.circular(radius / 4))
                : newer
                ? BorderRadius.circular(radius)
                : radius == 32
                ? BorderRadius.circular(LayoutPrefs.radius(32))
                : LayoutPrefs.corner(radius),
            child: InkWell(
              onTap: widget.onOpen,
              onLongPress: () => showPlayerMore(context, openPlayer: widget.onOpen),
              child: withProgress(
                Padding(
                  padding: inner,
                  child: Row(
                    children: [
                      Expanded(
                        child: _swipeable(
                          c,
                          TrackSwitcher(
                            trackId: track.id,
                            slide: false,
                            child: Row(
                              key: ValueKey(track.id),
                              children: [
                                Hero(
                                  tag: 'now-playing-art',
                                  child: _miniArt(
                                    track,
                                    coverSize,
                                    Artwork(
                                      track: track,
                                      size: coverSize,
                                      radius: switch (look) {
                                        MiniPlayerStyle.classic => 4,
                                        MiniPlayerStyle.plain => 8,
                                        _ => coverSize / 2,
                                      },
                                      flower: look != MiniPlayerStyle.plain,
                                      scalloped:
                                          capsule || look == MiniPlayerStyle.tonal || look == MiniPlayerStyle.card,
                                    ),
                                  ),
                                ).withRing(look == MiniPlayerStyle.card ? track : null, colors.accent),
                                SizedBox(width: newer ? 12 : 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      MarqueeText(
                                        track.title,
                                        style: (newer ? text.bodyLarge : text.bodyMedium)?.copyWith(
                                          fontWeight: switch (look) {
                                            MiniPlayerStyle.card => FontWeight.w500,
                                            _ when newer => FontWeight.w600,
                                            _ => FontWeight.w700,
                                          },
                                          color: title,
                                        ),
                                      ),
                                      // Plain text, not links: a thumb on its way to the bar landed on the
                                      // artist and left for their page. A tap opens the player, as the rest
                                      // of the bar does; Go to artist is in its menu.
                                      Text(
                                        look == MiniPlayerStyle.plain && album.isNotEmpty
                                            ? '${track.artist} — $album'
                                            : track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: (newer ? text.bodyMedium : text.bodySmall)?.copyWith(color: subtitle),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      ...switch (look) {
                        MiniPlayerStyle.classic => [
                          LikeButton(track: track, size: 24, color: AppColors.textPrimary),
                          _MiniPlay(c: c),
                          _MiniNext(c: c),
                        ],
                        MiniPlayerStyle.capsule => [
                          _MiniPrev(c: c),
                          _MiniPlay(c: c, capsule: true),
                          _MiniNext(c: c, capsule: true),
                        ],
                        MiniPlayerStyle.tonal => [
                          _MiniPrev(c: c, foreground: wash, fill: ink, diameter: 46),
                          const SizedBox(width: 4),
                          _MiniPlay(
                            c: c,
                            foreground: ink,
                            fill: Color.alphaBlend(Colors.white.withValues(alpha: 0.72), wash),
                            diameter: 46,
                          ),
                          const SizedBox(width: 4),
                          _MiniNext(c: c, capsule: true, foreground: wash, fill: ink, diameter: 46),
                        ],
                        MiniPlayerStyle.card => [
                          // Three discs nearly the same size, close together.
                          _MiniPrev(c: c, icon: Icons.fast_rewind_rounded, diameter: 50),
                          _MiniPlay(c: c, capsule: true, diameter: 52),
                          _MiniNext(c: c, capsule: true, icon: Icons.fast_forward_rounded, diameter: 50),
                        ],
                        MiniPlayerStyle.plain => [
                          _MiniPlay(c: c, iconSize: 34),
                          _MiniNext(c: c, icon: Icons.fast_forward_rounded, iconSize: 30),
                        ],
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mini player inside the Liquid glass tab bar, which draws the glass around it: cover, title and artist,
/// play / pause and next. As [compact] goes from 0 to 1 (the bar shrinking to one row) next folds away.
/// Tap to open the player, swipe sideways to change song, down to close; long-press for the rest.
class GlassMiniPlayer extends StatefulWidget {
  const GlassMiniPlayer({super.key, required this.track, required this.onOpen, this.compact = 0});

  final Track track;
  final VoidCallback onOpen;
  final double compact;

  @override
  State<GlassMiniPlayer> createState() => _GlassMiniPlayerState();
}

class _GlassMiniPlayerState extends State<GlassMiniPlayer> with _SongSwipe {
  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final session = ListenTogether.of(c);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => _buildGlass(context, c, session.game.hidingTrack ? _hiddenMiniTrack : widget.track),
    );
  }

  Widget _buildGlass(BuildContext context, PlayerController c, Track track) {
    final text = Theme.of(context).textTheme;
    final compact = widget.compact;
    final foreground = switch (LayoutPrefs.instance.miniGlassTint) {
      GlassTint.theme => AppColors.of(context).textPrimary,
      GlassTint.light => Colors.black87,
      GlassTint.black => Colors.white,
    };
    return _MiniPlayerDrag(
      onOpen: widget.onOpen,
      onDismiss: c.closePlayer,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onOpen,
          onLongPress: () => showPlayerMore(context, openPlayer: widget.onOpen),
          // Two lines of text in a bar of fixed height: large text grows them only so far.
          child: _MiniPlaybackBorder(
            track: track,
            color: foreground,
            radius: LayoutPrefs.radius(29),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: _swipeable(
                        c,
                        TrackSwitcher(
                          trackId: track.id,
                          slide: false,
                          child: Row(
                            key: ValueKey(track.id),
                            children: [
                              Hero(
                                tag: 'now-playing-art',
                                child: _miniArt(
                                  track,
                                  42,
                                  Artwork(
                                    track: track,
                                    size: 42,
                                    radius: LayoutPrefs.radius(21),
                                    flower: true,
                                    scalloped: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    MarqueeText(
                                      track.title,
                                      style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: foreground),
                                    ),
                                    // Plain text, as in the other mini player: a tap opens the player.
                                    Text(
                                      track.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodySmall?.copyWith(color: foreground.withValues(alpha: 0.72)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _MiniPlay(c: c, foreground: foreground),
                    if (compact < 1)
                      ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: 1 - compact,
                          child: Opacity(
                            opacity: (1 - compact * 2).clamp(0.0, 1.0),
                            child: _MiniNext(c: c, foreground: foreground),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPlaybackBorder extends StatelessWidget {
  const _MiniPlaybackBorder({required this.track, required this.color, required this.radius, required this.child});

  final Track track;
  final Color color;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final player = PlayerScope.read(context);
    final progress = RepaintBoundary(
      child: MiniProgress(
        key: ValueKey(track.id),
        builder: (context, snap) {
          final duration = player.duration?.inMilliseconds ?? 0;
          if (duration <= 0) return const SizedBox.shrink();
          final position = (snap.data ?? player.position).inMilliseconds;
          final fraction = (position / duration).clamp(0.0, 1.0);
          final percent = MaterialLocalizations.of(context).formatDecimal((fraction * 100).round());
          return Semantics(
            key: const ValueKey('mini-playback-progress'),
            value: '$percent%',
            child: CustomPaint(painter: _TopProgressStroke(fraction, radius, color.withValues(alpha: .72))),
          );
        },
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(child: IgnorePointer(child: progress)),
      ],
    );
  }
}

class _TopProgressStroke extends CustomPainter {
  const _TopProgressStroke(this.fraction, this.radius, this.color);

  final double fraction;
  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 1.25;
    if (fraction == 0 || size.shortestSide <= 2 * inset) return;
    final right = size.width - inset;
    final corner = math.min(radius, size.shortestSide / 2) - inset;
    final rounding = Radius.circular(math.max(0, corner));
    final edge = math.max(0.0, corner);
    final top = Path()
      ..moveTo(inset, inset + edge)
      ..arcToPoint(Offset(inset + edge, inset), radius: rounding)
      ..lineTo(right - edge, inset)
      ..arcToPoint(Offset(right, inset + edge), radius: rounding);
    final length = top.computeMetrics().first;
    canvas.drawPath(
      length.extractPath(0, length.length * fraction),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TopProgressStroke old) => fraction != old.fraction || radius != old.radius || color != old.color;
}

/// The mini player's panel: frosted glass ([GlassPanel]) for Classic and Floating pill (and always for Plain, as its
/// Capsule bar), solid for the other newer looks.
class _MiniSurface extends StatelessWidget {
  const _MiniSurface({
    required this.solid,
    required this.color,
    required this.borderRadius,
    required this.child,
    this.always = false,
  });

  final bool solid, always;
  final Color color;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) => solid
      ? Material(color: color, borderRadius: borderRadius, clipBehavior: Clip.antiAlias, child: child)
      : GlassPanel(color: color, borderRadius: borderRadius, always: always, child: child);
}

extension on Widget {
  /// The Boxed mini player's cover: the song's progress as a ring around it (with no [track], just the cover).
  Widget withRing(Track? track, Color color) =>
      track == null ? this : _CoverRing(track: track, color: color, child: this);
}

class _CoverRing extends StatelessWidget {
  const _CoverRing({required this.track, required this.color, required this.child});

  final Track track;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final player = PlayerScope.read(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        Padding(padding: const EdgeInsets.all(2), child: child),
        // The ring's track, drawn whatever the progress (the indicator leaves it out at 0).
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.14), width: 3),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: MiniProgress(
                key: ValueKey(track.id),
                builder: (context, snap) {
                  final duration = player.duration?.inMilliseconds ?? 0;
                  final position = (snap.data ?? player.position).inMilliseconds;
                  final fraction = duration <= 0 ? 0.0 : (position / duration).clamp(0.0, 1.0);
                  final percent = MaterialLocalizations.of(context).formatDecimal((fraction * 100).round());
                  return Semantics(
                    key: const ValueKey('mini-playback-progress'),
                    value: '$percent%',
                    child: CircularProgressIndicator(
                      value: fraction,
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      color: color,
                      backgroundColor: Colors.transparent,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Play / pause (or the spinner while buffering): the only part of the bar that follows each play state change.
class _MiniPlay extends StatelessWidget {
  const _MiniPlay({
    required this.c,
    this.capsule = false,
    this.foreground,
    this.fill,
    this.diameter = 40,
    this.iconSize = 30,
  });

  final PlayerController c;
  final Color? foreground;

  /// The capsule's round, accent-filled button.
  final bool capsule;

  /// A round button of this colour instead (the Tonal mini player's).
  final Color? fill;
  final double diameter;

  /// Without a round button.
  final double iconSize;

  @override
  Widget build(BuildContext context) => PlayerSelect<({bool buffering, bool playing})>(
    select: (c) => (buffering: c.isBuffering, playing: c.showsPlaying),
    builder: (context, s, _) => SizedBox(
      width: math.max(44, diameter + 4),
      height: math.max(44, diameter + 4),
      child: s.buffering
          ? Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: foreground ?? AppColors.textPrimary),
              ),
            )
          : IconButton(
              tooltip: s.playing ? tr.pause : tr.play,
              color: capsule && fill == null ? AppColors.onAccent : foreground ?? AppColors.textPrimary,
              style: capsule || fill != null
                  ? IconButton.styleFrom(backgroundColor: fill ?? AppColors.accent, fixedSize: Size.square(diameter))
                  : null,
              iconSize: capsule || fill != null ? diameter * 0.55 : iconSize,
              padding: EdgeInsets.zero,
              onPressed: c.togglePlay,
              icon: AppIcon(s.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
    ),
  );
}

class _MiniPrev extends StatelessWidget {
  const _MiniPrev({
    required this.c,
    this.foreground,
    this.fill,
    this.diameter = 36,
    this.icon = Icons.skip_previous_rounded,
  });

  final PlayerController c;
  final Color? foreground;
  final Color? fill;
  final double diameter;
  final IconData icon;

  @override
  Widget build(BuildContext context) => PlayerSelect<bool>(
    select: (c) => c.hasQueue,
    builder: (context, hasQueue, _) => IconButton(
      tooltip: tr.previous,
      color: foreground ?? AppColors.textPrimary,
      style: IconButton.styleFrom(
        backgroundColor: fill ?? AppColors.textPrimary.withValues(alpha: 0.1),
        fixedSize: Size.square(diameter),
      ),
      iconSize: diameter * 0.6,
      padding: EdgeInsets.zero,
      onPressed: hasQueue ? c.previous : null,
      icon: AppIcon(icon),
    ),
  );
}

class _MiniNext extends StatelessWidget {
  const _MiniNext({
    required this.c,
    this.capsule = false,
    this.foreground,
    this.fill,
    this.diameter = 36,
    this.icon = Icons.skip_next_rounded,
    this.iconSize = 26,
  });

  final PlayerController c;
  final Color? foreground;
  final bool capsule;

  /// The round button's colour and size when [capsule].
  final Color? fill;
  final double diameter;
  final IconData icon;

  /// Without a round button.
  final double iconSize;

  @override
  Widget build(BuildContext context) => PlayerSelect<bool>(
    select: (c) => c.hasNext,
    builder: (context, hasNext, _) => IconButton(
      tooltip: tr.next,
      color: foreground ?? AppColors.textPrimary,
      style: capsule
          ? IconButton.styleFrom(
              backgroundColor: fill ?? AppColors.textPrimary.withValues(alpha: 0.1),
              fixedSize: Size.square(diameter),
            )
          : null,
      iconSize: capsule ? diameter * 0.6 : iconSize,
      padding: capsule ? EdgeInsets.zero : null,
      onPressed: hasNext ? c.next : null,
      icon: AppIcon(icon),
    ),
  );
}
