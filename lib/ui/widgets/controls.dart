import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

import 'package:just_audio/just_audio.dart';

import '../../services/language.dart';
import '../../models/track.dart';
import '../../services/appearance.dart';
import '../../services/audio_analysis.dart';
import '../../services/layout_prefs.dart';
import '../../services/metadata.dart';
import '../../services/player_controller.dart';
import '../../services/rendering_memory.dart';
import '../../services/smart_merge.dart';
import '../../services/ui_beat.dart';
import '../../services/youtube_stream.dart';
import '../../services/youtube_video_search.dart' show YoutubeVideoSearch;
import '../debug_switches.dart';
import '../shortcuts.dart';
import '../theme.dart';
import 'app_logo.dart';
import 'flower_cover.dart';
import 'grain_overlay.dart';
import 'monochrome_mark.dart';
import 'marquee_text.dart';
import 'parallax.dart';
import 'playing_motion.dart';
import 'wavy_seek_track.dart';
import 'app_icon.dart';

/// Whether [track] is a YouTube live stream playing now: it has no length, only "now".
bool isLiveNow(Track? track) => track?.videoId != null && YoutubeStream.liveOf(track!.videoId!) != null;

/// "● LIVE" where a live stream's length would be, as YouTube shows it.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.color});

  /// The word's colour; the dot is always red.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: color, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    return Row(
      key: const ValueKey('live-badge'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(color: Color(0xFFFF0033), shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(tr.liveNow, style: style, maxLines: 1),
      ],
    );
  }
}

/// YouTube's "Members only" mark on a video only a channel's members can watch ([YoutubeVideoSearch.membersOnly]).
class MembersOnlyBadge extends StatelessWidget {
  const MembersOnlyBadge({super.key});

  /// The badge for [track] when it is such a video, else nothing.
  static Widget? of(Track? track) => track?.videoId != null && YoutubeVideoSearch.membersOnly.contains(track!.videoId)
      ? const MembersOnlyBadge()
      : null;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('members-only-badge'),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(color: const Color(0xFF2BA640), borderRadius: BorderRadius.circular(4)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppIcon(Icons.star_rounded, size: 12, color: Colors.white),
        const SizedBox(width: 3),
        Text(
          tr.membersOnly,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

String formatDuration(Duration? d) {
  if (d == null) return '--:--';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String formatTotal(Iterable<Track> tracks) {
  final total = tracks.fold(Duration.zero, (sum, t) => sum + (t.duration ?? Duration.zero));
  if (total == Duration.zero) return '';
  final h = total.inHours, m = total.inMinutes.remainder(60);
  return h > 0 ? '$h hr $m min' : '$m min ${total.inSeconds.remainder(60)} sec';
}

/// Cover art from the file's tags, with a tinted placeholder while loading / if missing.
///
/// Anything up to about [Metadata.thumbnailSide] px is drawn from a small
/// thumbnail made once per cover, not from the full-size embedded picture.
class Artwork extends StatelessWidget implements ColorFreeSubtree {
  const Artwork({
    super.key,
    required this.track,
    this.size,
    this.radius = 4,
    this.circle = false,
    this.flower = false,
    this.scalloped = false,
    this.icon,
    this.keepsGrain = false,
  });

  final Track? track;

  /// Null means "fill the parent" (use inside AspectRatio / SizedBox).
  final double? size;
  final double radius;
  final bool circle;
  final bool flower;

  /// With [flower]: fewer, deeper petals, for a small cover.
  final bool scalloped;
  final IconData? icon;

  /// Film grain over it too (a backdrop); a cover shown as a cover stays clean.
  final bool keepsGrain;

  @override
  Widget build(BuildContext context) {
    final t = track;
    Widget child;
    if (t == null) {
      child = _placeholder(null);
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final fixed = size;
      if (fixed != null) {
        child = _CoverImage(track: t, width: (fixed * dpr).round(), placeholder: _placeholder);
      } else {
        // Filling the parent: decoded at the size it's drawn, not a guess. A card
        // is smaller than 300 dp (less memory), the full player's cover larger (sharp).
        child = LayoutBuilder(
          builder: (context, c) {
            final side = c.biggest.shortestSide.isFinite ? c.biggest.shortestSide : 300.0;
            // In 64 px steps, so a window being resized doesn't decode every cover again at each width.
            final px = ((side * dpr / 64).ceil() * 64).clamp(64, 4096);
            return _CoverImage(track: t, width: px, placeholder: _placeholder);
          },
        );
      }
    }
    final r = LayoutPrefs.radius(radius);
    final cover = SizedBox(
      width: size,
      height: size,
      child: circle
          ? ClipPath(clipper: const _ArtistFlowerClipper(), child: child)
          : flower
          ? ListenableBuilder(
              listenable: LayoutPrefs.instance,
              child: child,
              builder: (context, art) => FlowerCover(
                fit: true,
                scalloped: scalloped,
                shape: LayoutPrefs.instance.visualizerCoverShape,
                child: art!,
              ),
            )
          : r == 0
          ? child
          : ClipRRect(borderRadius: BorderRadius.circular(r), child: child),
    );
    // The grain's holes are rectangles: a circle or flower keeps the grain, or its corners show as a dark square.
    return keepsGrain || circle || flower ? cover : GrainFree(child: cover);
  }

  // The placeholder and flower glow follow the theme in their own widgets,
  // leaving the picture itself alone during palette changes.
  Widget _placeholder(Track? t) => _ArtPlaceholder(icon: icon ?? (circle ? Icons.person_outline_rounded : null));
}

/// Material 3 Expressive scalloped flower clipper for Artist avatars.
class _ArtistFlowerClipper extends CustomClipper<Path> {
  const _ArtistFlowerClipper();

  @override
  Path getClip(Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    const petals = 8;
    const amp = 0.065;
    final baseR = (size.shortestSide / 2) / (1 + amp);
    const steps = 128;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final r = baseR * (1 + amp * math.cos(petals * theta));
      final x = cx + r * math.cos(theta);
      final y = cy + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant _ArtistFlowerClipper oldClipper) => false;
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder({required this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest.shortestSide.isFinite ? c.biggest.shortestSide * 0.38 : 24.0;
        return ColoredBox(
          color: colors.hover,
          child: Center(
            child: icon == null
                ? AppLogo(size: size, monochromeColor: colors.textMuted)
                : AppIcon(icon, size: size, color: colors.textMuted),
          ),
        );
      },
    );
  }
}

/// One cover, [width] px wide on screen. Asks for its picture and, when it
/// goes away before the file was read, takes the request back.
class _CoverImage extends StatefulWidget {
  const _CoverImage({required this.track, required this.width, required this.placeholder});

  final Track track;
  final int width;
  final Widget Function(Track?) placeholder;

  @override
  State<_CoverImage> createState() => _CoverImageState();
}

class _CoverImageState extends State<_CoverImage> {
  ArtworkRequest? _request;
  Future<Uint8List?>? _future;

  /// The bytes and key last drawn, so switching tracks cross-dissolves smoothly instead of flashing.
  Uint8List? _shown;
  String? _shownKey;
  Animation<double>? _routeAnim;
  bool _routeChecked = false;

  bool get _small => widget.width <= Metadata.thumbnailSide * 5 ~/ 4;

  Uint8List? _ready() => _small ? Metadata.cachedThumbnail(widget.track) : Metadata.cachedArtwork(widget.track);

  bool get _isReady => _small ? Metadata.hasCachedThumbnail(widget.track) : Metadata.hasCachedArtwork(widget.track);

  /// While the page this cover is on is still sliding in, the file read and the
  /// decode would land on the transition's frames: the placeholder is shown
  /// meanwhile, and the cover is asked for once the route has settled.
  bool get _routeSettling {
    final a = _routeAnim;
    return a != null && a.status != AnimationStatus.completed && a.status != AnimationStatus.dismissed;
  }

  void _routeStatus(AnimationStatus status) {
    if (_routeSettling) return;
    _routeAnim?.removeStatusListener(_routeStatus);
    _routeAnim = null;
    if (!mounted) return;
    _ask();
    if (_future != null) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeChecked) return;
    _routeChecked = true;
    final anim = ModalRoute.of(context)?.animation;
    if (anim != null && anim.status == AnimationStatus.forward) {
      _routeAnim = anim..addStatusListener(_routeStatus);
    } else {
      _ask();
    }
  }

  void _ask() {
    _request?.cancel();
    _request = null;
    _future = null;
    if (_isReady || _routeSettling) return;
    final request = _request = ArtworkRequest();
    _future = _small
        ? Metadata.thumbnail(widget.track, request: request)
        : Metadata.artwork(widget.track, request: request);
  }

  @override
  void didUpdateWidget(_CoverImage old) {
    super.didUpdateWidget(old);
    final key = widget.track.albumKey ?? widget.track.id;
    if (key != (old.track.albumKey ?? old.track.id) || (old.width <= Metadata.thumbnailSide * 5 ~/ 4) != _small) {
      _ask();
    }
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_routeStatus);
    _request?.cancel();
    super.dispose();
  }

  Widget _crossfade(Widget child) => AnimatedSwitcher(
    duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (currentChild, previousChildren) =>
        Stack(fit: StackFit.expand, children: [...previousChildren, ?currentChild]),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    final key = t.albumKey ?? t.id;
    if (_isReady) return _crossfade(_image(_ready(), t, key));
    // It was cached when asked, so nothing was read, and the cache (bounded) has since let it go: read it again,
    // or the placeholder would stay for good.
    if (_future == null && !_routeSettling) _ask();
    return FutureBuilder<Uint8List?>(
      future: _future,
      // Keep the previous cover visible until the new read lands so transitions never flash grey.
      initialData: _shown,
      builder: (context, snap) {
        final hasNew = snap.connectionState == ConnectionState.done;
        final bytes = hasNew ? snap.data : _shown;
        final drawKey = hasNew ? key : (_shownKey ?? key);
        return _crossfade(_image(bytes, t, drawKey));
      },
    );
  }

  Widget _image(Uint8List? bytes, Track t, String key) {
    if (bytes == null) return KeyedSubtree(key: const ValueKey('placeholder'), child: widget.placeholder(t));
    _shown = bytes;
    _shownKey = key;
    return Image(
      key: ValueKey(key),
      image: ResizeImage(
        MemoryImage(bytes),
        width: widget.width.clamp(1, RenderingMemory.artworkSide),
        height: widget.width.clamp(1, RenderingMemory.artworkSide),
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.placeholder(t),
    );
  }
}

/// Rebuilds with the cover-art colour of [track] (falls back to a hashed hue).
class AccentBuilder extends StatelessWidget {
  const AccentBuilder({super.key, required this.track, required this.builder, this.morph = false});

  final Track? track;
  final Widget Function(BuildContext context, Color accent) builder;

  /// The players: from one song's colour to the next over [morphTime], not at a cut.
  final bool morph;

  static const morphTime = Duration(milliseconds: 700);

  @override
  Widget build(BuildContext context) {
    final t = track;
    if (t == null) return _build(context, AppColors.elevated);
    final look = Appearance.instance;
    if (!look.coverColors && look.theme != ThemeChoice.dynamic) return _build(context, AppColors.panel);
    final cached = Metadata.cachedAccent(t);
    if (cached != null) return _build(context, cached);
    return FutureBuilder<Color>(
      future: Metadata.accent(t),
      builder: (context, snap) => _build(context, snap.data ?? Metadata.fallbackAccent),
    );
  }

  Widget _build(BuildContext context, Color accent) {
    if (!morph || !LayoutPrefs.moves) return builder(context, accent);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: accent),
      duration: morphTime,
      curve: Curves.easeInOutCubic,
      builder: (context, c, _) => builder(context, c ?? accent),
    );
  }
}

/// Animated "now playing" bars.
class EqualizerIcon extends StatefulWidget {
  const EqualizerIcon({super.key, required this.playing, this.size = 16, this.color});

  final bool playing;
  final double size;

  /// The accent colour when null.
  final Color? color;

  @override
  State<EqualizerIcon> createState() => _EqualizerIconState();
}

class _EqualizerIconState extends State<EqualizerIcon> {
  /// Where the bars are in their 900 ms loop, 0 to 1.
  final _phase = ValueNotifier(0.0);
  UiBeatListener? _beat;

  /// 10 frames a second, on [UiBeat] (a ticker of its own redrew the window at the display's rate, 240 times a
  /// second on some laptops), and only while a song plays with the window in front ([MarqueeText.playing]).
  static const _every = Duration(milliseconds: 100);
  static const _loop = 900;

  /// A row on a page that isn't shown ([TickerMode] off, e.g. under Now Playing) stays still.
  bool _shown = true;

  bool get _moving => widget.playing && _shown && !LayoutPrefs.lightweight && (MarqueeText.playing?.value ?? true);

  void _sync() {
    if (_moving) {
      _beat ??= UiBeat.listen(_every, (elapsed) => _phase.value = (_phase.value + elapsed.inMilliseconds / _loop) % 1);
    } else {
      _beat?.cancel();
      _beat = null;
    }
  }

  @override
  void initState() {
    super.initState();
    MarqueeText.playing?.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didUpdateWidget(EqualizerIcon old) {
    super.didUpdateWidget(old);
    // Lightweight: static bars, nothing repeating.
    _sync();
  }

  @override
  void dispose() {
    MarqueeText.playing?.removeListener(_sync);
    _beat?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const phases = [0.0, 0.35, 0.7, 0.15];
    return SizedBox.square(
      dimension: widget.size,
      child: ValueListenableBuilder(
        valueListenable: _phase,
        builder: (context, phase, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final p in phases)
              Container(
                width: widget.size / 6,
                height:
                    widget.size *
                    (widget.playing && !LayoutPrefs.lightweight
                        ? 0.25 + 0.75 * (((phase + p) % 1) - 0.5).abs() * 2
                        : 0.3),
                decoration: BoxDecoration(
                  color: widget.color ?? AppColors.accent,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Seek slider with elapsed / total labels; drags locally and seeks on release.
/// Playback position at display rate (just_audio interpolates between engine updates).
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    this.inline = false,
    this.compact = false,
    this.phonePlayer = false,
    this.desktopPlayer = false,
    this.overVideo = false,
    this.middle,
    this.shape,
  });

  /// Settings' progress bar shape when null.
  final ProgressBarShape? shape;

  /// Over a music video full screen: always the thin bar, whatever shape the player uses. A preset's pill or wave
  /// was a block across the picture.
  final bool overVideo;

  /// Something centred between the two times (the quality badge).
  final Widget? middle;

  /// The phone's player (Now Playing, lyrics): it may take the Pill shape and show the time left.
  final bool phonePlayer;

  /// The desktop player bar: the same two settings, with a thumb sized for its thin row.
  final bool desktopPlayer;

  /// Labels either side of the bar (desktop) instead of underneath (mobile).
  final bool inline;

  /// Tight timestamps aligned with the song text in a compact desktop bar.
  final bool compact;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragValue;
  bool _hovering = false;
  Stream<Duration>? _position;

  /// The playing song's waveform, for the Waveform shape; starts with a deterministic musical
  /// envelope so Waveform ALWAYS renders immediately on every track, then upgrades to the real
  /// decoded PCM waveform as soon as [AudioAnalysis] finishes.
  Uint8List? _bars;
  String? _barsFor;

  static Uint8List _fallbackWaveform(String seedKey) {
    var h = 2166136261;
    for (var i = 0; i < seedKey.length; i++) {
      h ^= seedKey.codeUnitAt(i);
      h = (h * 16777619) & 0x7fffffff;
    }
    const count = 96;
    final out = Uint8List(count);
    for (var i = 0; i < count; i++) {
      h = ((h * 1103515245) + 12345) & 0x7fffffff;
      final t = i / (count - 1);
      // Natural song dynamics: gentle intro/outro fade with lively verse & chorus energy.
      final macro = 0.42 + 0.52 * math.sin(t * math.pi).clamp(0.0, 1.0);
      final phrase = 0.72 + 0.28 * math.sin(t * math.pi * 6 + (h % 7) * 0.2);
      final jitter = 0.55 + ((h >> 16) % 100) / 220.0;
      out[i] = (255 * macro * phrase * jitter).round().clamp(36, 250);
    }
    return out;
  }

  void _wantBars(Track? track, bool waveform) {
    final key = waveform && track != null ? track.id : null;
    if (key == _barsFor) return;
    _barsFor = key;
    if (key == null) {
      _bars = null;
      return;
    }
    // Always show an immediate musical waveform so the Waveform style never breaks or falls back to a flat line.
    _bars = _fallbackWaveform(key);
    if (LayoutPrefs.lightweight) return;
    AudioAnalysis.of(track!, streams: true, waveform: true).then((r) {
      if (mounted && _barsFor == key && r?.waveform != null && r!.waveform!.isNotEmpty) {
        setState(() => _bars = r.waveform);
      }
    }, onError: (Object e) => debugPrint('Waveform of ${track.title}: $e'));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Every frame instead of every ~200 ms: the bar glides rather than ticks. Only while it can be seen ([TickerMode]
    // off: under Now Playing, or a player bar slid away): a hidden bar's ticks still woke the app to draw nothing.
    final shown = TickerMode.valuesOf(context).enabled;
    if (!shown) {
      _position = null;
    } else {
      _position ??= PlayerScope.read(context).smoothPosition();
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = PlayerScope.read(context);
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: AppColors.of(context).textSecondary, fontFeatures: const [FontFeature.tabularFigures()]);
    // Its own layer: each position tick repaints the bar and its labels, not the whole player bar around it.
    return RepaintBoundary(
      // The shape and the time left follow Settings at once, also while paused.
      child: ListenableBuilder(
        listenable: LayoutPrefs.instance,
        builder: (context, _) => StreamBuilder<Duration>(
          stream: _position,
          builder: (context, snapshot) {
            final duration = player.duration ?? Duration.zero;
            final position = snapshot.data ?? Duration.zero;
            final max = duration.inMilliseconds.toDouble().clamp(1.0, double.infinity);
            final value = (_dragValue ?? position.inMilliseconds.toDouble()).clamp(0.0, max);
            final active = _hovering || _dragValue != null;
            final parts = widget.phonePlayer || widget.desktopPlayer;
            // The compact desktop bar's 20 px row takes a slimmer pill; the full bar the phone's track, 4 px shorter
            // handle to fit under its buttons.
            final slim = widget.desktopPlayer && widget.compact;
            final progressShape = widget.shape ?? LayoutPrefs.instance.progressShape;
            final pill = parts && progressShape == ProgressBarShape.pill;
            final thin = parts && progressShape == ProgressBarShape.thin;
            final colors = AppColors.of(context);
            final wavy = !pill && progressShape == ProgressBarShape.wavy && !LayoutPrefs.lightweight;
            final waveform = progressShape == ProgressBarShape.waveform;
            _wantBars(player.currentTrack, waveform);
            final bars = waveform ? (_bars ?? _fallbackWaveform(player.currentTrack?.id ?? 'riflay')) : null;
            Widget sliderWith(MotionClock? clock) => MouseRegion(
              onEnter: (_) => setState(() => _hovering = true),
              onExit: (_) => setState(() => _hovering = false),
              child: SliderTheme(
                data: thin
                    ? thinSliderTheme(SliderTheme.of(context), colors.textPrimary)
                    : SliderTheme.of(context).copyWith(
                        trackHeight: pill ? (slim ? 9 : 16) : LayoutPrefs.instance.progressBar.height,
                        trackShape: pill
                            ? const PillSeekTrack()
                            : bars != null
                            ? WaveformSeekTrack(bars)
                            : wavy
                            ? WavySeekTrack(motion: clock)
                            // Its own look, not the app's Slider look.
                            : const RoundedRectSliderTrackShape(),
                        activeTrackColor: pill ? colors.inverse : colors.accent,
                        inactiveTrackColor: pill
                            ? colors.inverse.withValues(alpha: 0.18)
                            : colors.textPrimary.withValues(alpha: 0.3),
                        thumbColor: pill ? colors.inverse : colors.accent,
                        overlayShape: pill ? null : const RoundSliderOverlayShape(overlayRadius: 14),
                        overlayColor: pill ? null : colors.accent.withValues(alpha: 0.12),
                        thumbShape: pill
                            ? BarThumbShape(height: slim ? 14 : (widget.desktopPlayer ? 32 : 36))
                            : wavy
                            ? BarThumbShape(height: slim ? 14 : (active || !widget.inline ? 22 : 16))
                            : RoundSliderThumbShape(
                                enabledThumbRadius: active || !widget.inline
                                    ? (LayoutPrefs.instance.progressBar == ProgressBarStyle.thick ? 8 : 6)
                                    : 0,
                                elevation: 0,
                              ),
                        padding: EdgeInsets.zero,
                      ),
                child: SizedBox(
                  height: pill && !slim
                      ? (widget.desktopPlayer ? 32 : 36)
                      : bars != null && !slim
                      ? WaveformSeekTrack.height + 6
                      : 24,
                  child: Slider(
                    value: value,
                    max: max,
                    onChanged: duration == Duration.zero ? null : (v) => setState(() => _dragValue = v),
                    onChangeEnd: (v) {
                      player.seek(Duration(milliseconds: v.round()));
                      setState(() => _dragValue = null);
                    },
                  ),
                ),
              ),
            );
            // The wave moves with its own clock and repaints only the bar, not the labels or the page.
            final slider = wavy
                ? PlayingMotion(
                    restWithVideo: false,
                    builder: (context, clock) => RepaintBoundary(
                      child: RepaintOn(listenable: clock, child: sliderWith(clock)),
                    ),
                  )
                : sliderWith(null);
            // A live stream has no length: "● LIVE" instead of the times.
            final live = isLiveNow(player.currentTrack);
            final elapsed = live
                ? const SizedBox.shrink()
                : Text(formatDuration(Duration(milliseconds: value.round())), style: style, maxLines: 1);
            final left = parts && LayoutPrefs.instance.showTimeLeft && duration > Duration.zero;
            final total = live
                ? LiveBadge(color: style?.color)
                : Text(
                    left
                        ? '-${formatDuration(duration - Duration(milliseconds: value.round()))}'
                        : formatDuration(player.duration),
                    style: style,
                    maxLines: 1,
                  );
            if (widget.inline) {
              final timestampScale =
                  MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 11) / (style?.fontSize ?? 11);
              final timestampWidth =
                  (widget.compact ? ((player.duration?.inHours ?? 0) > 0 ? 52.0 : 34.0) : 44.0) * timestampScale;
              return Row(
                children: [
                  // Live: no time on the left, and LIVE takes the width it needs (a clock's slot cut it off).
                  if (!live) ...[
                    SizedBox(
                      width: timestampWidth,
                      child: Align(
                        alignment: widget.compact ? Alignment.centerLeft : Alignment.centerRight,
                        child: elapsed,
                      ),
                    ),
                    SizedBox(width: widget.compact ? 6 : 8),
                  ],
                  Expanded(child: slider),
                  SizedBox(width: widget.compact ? 6 : 8),
                  if (live)
                    total
                  else
                    SizedBox(
                      width: timestampWidth,
                      child: Align(
                        alignment: widget.compact ? Alignment.centerRight : Alignment.centerLeft,
                        child: total,
                      ),
                    ),
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                slider,
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    elapsed,
                    if (widget.middle != null) Expanded(child: widget.middle!),
                    total,
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The big round play/pause button (white on the player, accent on headers).
class PlayButton extends StatelessWidget implements ColorFreeSelf {
  const PlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.size = 48,
    this.color,
    this.iconColor,
    this.loading = false,
    this.shape,
  });

  final bool playing;

  /// Settings' play button shape when null.
  final PlayButtonShape? shape;
  final bool loading;
  final VoidCallback? onPressed;
  final double size;

  /// The theme's accent when null; its matching foreground colors the icon.
  final Color? color;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colors = this.color == null || this.iconColor == null ? AppColors.of(context) : null;
    final color = this.color ?? colors!.accent;
    final iconColor = this.iconColor ?? colors!.onAccent;
    return ListenableBuilder(
      listenable: LayoutPrefs.instance,
      builder: (context, _) {
        final shape = this.shape ?? LayoutPrefs.instance.playButton;
        final fill = onPressed == null ? color.withValues(alpha: 0.4) : color;
        final spinning = playing && !loading && shape == PlayButtonShape.flower && LayoutPrefs.moves;
        return Tooltip(
          message: tipWith(playing ? tr.pause : tr.play, AppAction.playPause),
          child: _Pressable(
            onPressed: onPressed,
            child: Container(
              width: size,
              height: size,
              decoration: spinning
                  ? null
                  : ShapeDecoration(
                      color: fill,
                      shape: switch (shape) {
                        PlayButtonShape.circle => const CircleBorder(),
                        PlayButtonShape.roundedSquare => RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(size * 0.3),
                        ),
                        PlayButtonShape.flower => const FlowerBorder(),
                      },
                    ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (spinning)
                    PlayingMotion(
                      restWithVideo: false,
                      builder: (context, clock) =>
                          RepaintBoundary(child: CustomPaint(painter: _SpinningPlayFlower(fill, clock))),
                    ),
                  if (loading)
                    Padding(
                      padding: EdgeInsets.all(size * 0.3),
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: iconColor),
                    )
                  else
                    AnimatedSwitcher(
                      duration: LayoutPrefs.dur(const Duration(milliseconds: 180)),
                      transitionBuilder: (child, anim) => LayoutPrefs.moves
                          ? ScaleTransition(
                              scale: Tween(
                                begin: 0.6,
                                end: 1.0,
                              ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
                              child: FadeTransition(opacity: anim, child: child),
                            )
                          : FadeTransition(opacity: anim, child: child),
                      child: AppIcon(
                        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        key: ValueKey(playing),
                        color: iconColor,
                        size: size * 0.6,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SpinningPlayFlower extends CustomPainter {
  _SpinningPlayFlower(this.color, this.clock) : super(repaint: clock);

  final Color color;
  final MotionClock? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas
      ..translate(center.dx, center.dy)
      ..rotate((clock?.time ?? 0) * 2 * math.pi / 24)
      ..translate(-center.dx, -center.dy)
      ..drawPath(const FlowerBorder().getOuterPath(Offset.zero & size), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpinningPlayFlower old) => old.color != color || old.clock != clock;
}

/// Grows slightly on hover and shrinks on press, like streaming-app buttons.
class _Pressable extends StatefulWidget implements ColorFreeSelf {
  const _Pressable({required this.child, required this.onPressed});

  final Widget child;
  final VoidCallback? onPressed;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => enabled && LayoutPrefs.moves ? setState(() => _scale = 1.06) : null,
      onExit: (_) => setState(() => _scale = 1),
      child: GestureDetector(
        onTapDown: (_) => enabled && LayoutPrefs.moves ? setState(() => _scale = 0.94) : null,
        onTapCancel: () => setState(() => _scale = 1),
        onTapUp: (_) => setState(() => _scale = 1),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _scale,
          duration: LayoutPrefs.dur(const Duration(milliseconds: 120)),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Shuffle / previous / play-pause / next / repeat.
class TransportControls extends StatelessWidget {
  const TransportControls({super.key, this.large = false, this.video = false});

  final bool large;

  /// A YouTube video playing: previous / play / next only, as YouTube's player; shuffle and repeat are for songs.
  final bool video;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    // Only what the buttons show: a song change, a library batch or a position
    // tick doesn't rebuild them.
    return PlayerSelect<_TransportState>(
      select: (c) => (
        shuffle: c.shuffle,
        loop: c.loopMode,
        hasQueue: c.hasQueue,
        hasNext: c.hasNext,
        canPlay: c.canPlay,
        playing: c.showsPlaying,
        loading: large && c.isBuffering && c.showsPlaying,
      ),
      builder: (context, t, _) => _transport(context, c, t),
    );
  }

  Widget _transport(BuildContext context, PlayerController c, _TransportState t) {
    final skipSize = large ? 40.0 : 26.0;
    final modeSize = large ? 26.0 : 20.0;
    final row = Row(
      mainAxisSize: large ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: large ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
      children: [
        if (!video) ...[
          ModeButton(
            tooltip: t.shuffle ? tr.disableShuffle : tr.enableShuffle,
            active: t.shuffle,
            size: modeSize,
            icon: Icons.shuffle_rounded,
            onPressed: t.hasQueue ? c.toggleShuffle : null,
          ),
          if (!large) const SizedBox(width: 8),
        ],
        IconButton(
          tooltip: tipWith(tr.previous, AppAction.previous),
          iconSize: skipSize,
          color: AppColors.of(context).textPrimary,
          onPressed: t.hasQueue ? c.previous : null,
          icon: const AppIcon(Icons.skip_previous_rounded),
        ),
        if (!large) const SizedBox(width: 8),
        PlayButton(
          size: large ? 68 : 34,
          playing: t.playing,
          loading: t.loading,
          onPressed: t.canPlay ? c.togglePlay : null,
        ),
        if (!large) const SizedBox(width: 8),
        IconButton(
          tooltip: tipWith(tr.next, AppAction.next),
          iconSize: skipSize,
          color: AppColors.of(context).textPrimary,
          onPressed: t.hasNext ? c.next : null,
          icon: const AppIcon(Icons.skip_next_rounded),
        ),
        if (!video) ...[
          if (!large) const SizedBox(width: 8),
          ModeButton(
            tooltip: switch (t.loop) {
              LoopMode.off => tr.enableRepeat,
              LoopMode.all => tr.enableRepeatOne,
              LoopMode.one => tr.disableRepeat,
            },
            active: t.loop != LoopMode.off,
            size: modeSize,
            icon: t.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            onPressed: t.hasQueue ? c.cycleLoopMode : null,
          ),
        ],
      ],
    );
    if (!large) return row;
    // The big controls need ~270px; on tinier windows they shrink instead of overflowing.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 280
          ? row
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: 280, child: row),
            ),
    );
  }
}

typedef _TransportState = ({
  bool shuffle,
  LoopMode loop,
  bool hasQueue,
  bool hasNext,
  bool canPlay,
  bool playing,
  bool loading,
});

/// A toggle (shuffle, repeat): accent-coloured with a dot underneath while on.
class ModeButton extends StatelessWidget {
  const ModeButton({
    super.key,
    required this.tooltip,
    required this.active,
    required this.icon,
    required this.size,
    required this.onPressed,
  });

  final String tooltip;
  final bool active;
  final IconData icon;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IconButton(
          tooltip: tooltip,
          iconSize: size,
          color: active ? AppColors.of(context).accent : AppColors.of(context).textSecondary,
          onPressed: onPressed,
          icon: AppIcon(icon),
        ),
        if (active)
          Positioned(
            bottom: 4,
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: AppColors.of(context).accent, shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }
}

class VolumeSlider extends StatelessWidget {
  const VolumeSlider({super.key});

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    // While casting, the device's volume (the controller notifies on change);
    // otherwise the level notifier alone drives it.
    return PlayerSelect<({bool casting, double device, bool canSet, bool dop})>(
      select: (c) => (
        casting: c.casting,
        device: c.casting ? c.volume : 0,
        canSet: c.canSetVolume,
        // DoP must reach the DAC untouched: its volume is the one to use.
        dop: !c.casting && c.audio.dopPlaying != null,
      ),
      builder: (context, v, _) => ValueListenableBuilder<double>(
        valueListenable: c.volumeLevel,
        builder: (context, level, _) {
          final dop = v.dop;
          final volume = dop ? 1.0 : (v.casting ? v.device : level);
          final setVolume = v.canSet && !dop ? c.setVolume : null;
          final row = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: volume == 0 ? tr.unmute : tr.mute,
                iconSize: 20,
                onPressed: setVolume == null ? null : c.toggleMute,
                icon: AppIcon(
                  volume == 0
                      ? Icons.volume_off_rounded
                      : volume < 0.5
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded,
                ),
              ),
              SizedBox(
                width: 104,
                child: SliderTheme(
                  // Horizontal padding keeps the thumb (and its hover halo) off the window edge at 100%.
                  data: SliderTheme.of(context).copyWith(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: Listener(
                    onPointerSignal: (e) {
                      if (e is PointerScrollEvent && setVolume != null) {
                        c.nudgeVolume(e.scrollDelta.dy < 0 ? 0.05 : -0.05);
                      }
                    },
                    child: Slider(
                      value: volume.clamp(0, 1),
                      onChangeStart: setVolume == null ? null : (_) => c.volumeDragStarted(),
                      onChanged: setVolume,
                    ),
                  ),
                ),
              ),
            ],
          );
          return dop ? Tooltip(message: tr.dsdUseDacVolume, child: row) : row;
        },
      ),
    );
  }
}

/// Square (or round, for artists) card used in horizontal shelves and grids.
/// Coordinates one-shot Hero tags between a tapped [MediaCard] and the destination [CollectionPage]
/// so the exact tapped card morphs into the collection header without ever colliding on duplicate albums.
abstract final class CollectionMorph {
  static Object? _pendingTag;
  static DateTime? _armedAt;

  static void arm(Object tag) {
    _pendingTag = tag;
    _armedAt = DateTime.now();
  }

  static Object? take() {
    final tag = _pendingTag;
    final at = _armedAt;
    _pendingTag = null;
    _armedAt = null;
    if (tag == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(milliseconds: 600)) return null;
    return tag;
  }
}

class MediaCard extends StatefulWidget implements ColorFreeSelf {
  const MediaCard({
    super.key,
    required this.track,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onPlay,
    this.circle = false,
    this.online = false,
    this.mergedMark = false,
  });

  final Track? track;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final bool circle;

  /// Streams from YouTube Music (needs internet): a small cloud before the subtitle.
  final bool online;

  /// A song card (Recently played): when Smart merge played its sound from another source this session, the
  /// mark shows both, as in rows.
  final bool mergedMark;

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  final Object _heroTag = UniqueKey();
  bool _hover = false;
  bool _pressed = false;

  // A page that is rebuilt (a colour step, a song change) hands its cards new, equal widgets: the card keeps
  // what it built until something it shows changes. Callbacks are read from [widget] when used.
  Widget? _built;
  Object? _layout;
  TextTheme? _textTheme;

  @override
  void didUpdateWidget(MediaCard old) {
    super.didUpdateWidget(old);
    if (old.track?.id != widget.track?.id ||
        old.track?.albumKey != widget.track?.albumKey ||
        old.title != widget.title ||
        old.subtitle != widget.subtitle ||
        old.circle != widget.circle ||
        old.online != widget.online ||
        (old.onPlay == null) != (widget.onPlay == null)) {
      _built = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = LayoutPrefs.instance;
    final layout = (l.corners, l.density, LayoutPrefs.effectiveMotion);
    if (DebugSwitches.noCardCache) return _content(text);
    if (_built == null || _layout != layout || !identical(_textTheme, text)) {
      _layout = layout;
      _textTheme = text;
      _built = _content(text);
    }
    return _built!;
  }

  static bool _touch(BuildContext context) => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
    _ => false,
  };

  Widget _content(TextTheme text) {
    const expoOut = Cubic(0.16, 1, 0.3, 1);
    final moves = LayoutPrefs.moves;
    return MouseRegion(
      onEnter: (_) => setState(() {
        _hover = true;
        SmartMerge.instance.pointerOn(widget.track);
        _built = null;
      }),
      onExit: (_) => setState(() {
        _hover = false;
        _pressed = false;
        SmartMerge.instance.pointerOff();
        _built = null;
      }),
      child: AnimatedScale(
        scale: !moves ? 1.0 : (_pressed ? 0.968 : (_hover ? 1.014 : 1.0)),
        duration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
        curve: expoOut,
        child: _HoverFill(
          hover: _hover,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () {
                if (LayoutPrefs.moves) CollectionMorph.arm(_heroTag);
                widget.onTap();
              },
              onHighlightChanged: (v) {
                if (_pressed != v) {
                  setState(() {
                    _pressed = v;
                    _built = null;
                  });
                }
              },
              borderRadius: LayoutPrefs.corner(10),
              hoverColor: Colors.transparent,
              child: Padding(
                padding: EdgeInsets.all(LayoutPrefs.dense(10, 6)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: widget.circle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Hero(
                              tag: _heroTag,
                              child: AnimatedContainer(
                                // A new container when the shape flips: a box can't tween into a circle (asserts).
                                key: ValueKey(widget.circle),
                                duration: LayoutPrefs.dur(const Duration(milliseconds: 280)),
                                curve: expoOut,
                                decoration: BoxDecoration(
                                  shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
                                  borderRadius: widget.circle ? null : LayoutPrefs.corner(8),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(_hover ? 0x8A000000 : 0x5A000000),
                                      blurRadius: _hover ? 32 : 20,
                                      offset: Offset(0, _hover ? 10 : 4),
                                    ),
                                  ],
                                ),
                                child: widget.circle
                                    ? ClipPath(
                                        clipper: const _ArtistFlowerClipper(),
                                        child: AnimatedScale(
                                          scale: _hover && moves ? 1.05 : 1.0,
                                          duration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
                                          curve: expoOut,
                                          child: ScrollParallax(
                                            maxShift: 10,
                                            scale: 1.12,
                                            child: Artwork(track: widget.track, radius: 8, circle: true),
                                          ),
                                        ),
                                      )
                                    : ClipRRect(
                                        borderRadius: LayoutPrefs.corner(8),
                                        child: AnimatedScale(
                                          scale: _hover && moves ? 1.05 : 1.0,
                                          duration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
                                          curve: expoOut,
                                          child: ScrollParallax(
                                            maxShift: 10,
                                            scale: 1.12,
                                            child: Artwork(track: widget.track, radius: 8, circle: false),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (MembersOnlyBadge.of(widget.track) case final badge?)
                            Positioned(left: 8, top: 8, child: badge),
                          if (widget.onPlay != null)
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: AnimatedSlide(
                                duration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
                                curve: expoOut,
                                offset: _hover || !moves ? Offset.zero : const Offset(0, 0.28),
                                child: AnimatedScale(
                                  duration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
                                  curve: expoOut,
                                  scale: _hover || !moves ? 1.0 : 0.84,
                                  child: AnimatedOpacity(
                                    duration: LayoutPrefs.dur(const Duration(milliseconds: 200)),
                                    opacity: _hover ? 1 : 0,
                                    child: _AccentPlayButton(
                                      onPressed: widget.onPlay == null ? null : () => widget.onPlay!(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: LayoutPrefs.dense(10, 6)),
                    // A long name slides to show itself whole (it draws only while it moves); a short one stays put,
                    // centred under a round picture. With a mouse it slides while hovered: a Home page of long names
                    // sliding by themselves never stopped drawing. On a phone, once when it shows up.
                    widget.circle
                        ? Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          )
                        : MarqueeText(
                            widget.title,
                            moving: _hover || _touch(context),
                            loops: _hover ? null : 1,
                            whilePaused: _hover || _touch(context),
                            pause: _hover ? const Duration(milliseconds: 500) : const Duration(seconds: 3),
                            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: widget.circle ? MainAxisAlignment.center : MainAxisAlignment.start,
                      children: [
                        if (widget.online) ...[
                          if (widget.mergedMark && widget.track != null)
                            SmartMergeMark(
                              track: widget.track!,
                              size: 13,
                              fallback: SourceMark(online: true, source: widget.track!.source, size: 13),
                            )
                          else
                            SourceMark(
                              online: true,
                              source: widget.track?.source ?? TrackSource.youtubeMusic,
                              size: 13,
                            ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: _SecondaryText(
                            widget.subtitle,
                            textAlign: widget.circle ? TextAlign.center : TextAlign.start,
                            style: text.bodySmall,
                          ),
                        ),
                      ],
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

// The three places a card shows a theme colour are small widgets of their own, reading it by context: a palette
// change rebuilds these and leaves the card (and its cover) as it is.

/// The card's background, which fills in on hover.
class _HoverFill extends StatelessWidget {
  const _HoverFill({required this.hover, required this.child});

  final bool hover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.of(context).hover;
    return AnimatedContainer(
      duration: LayoutPrefs.dur(const Duration(milliseconds: 160)),
      decoration: BoxDecoration(color: hover ? fill : fill.withValues(alpha: 0), borderRadius: LayoutPrefs.corner(8)),
      child: child,
    );
  }
}

/// The card's play button, in the accent colour.
class _AccentPlayButton extends StatelessWidget {
  const _AccentPlayButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PlayButton(playing: false, size: 44, color: colors.accent, iconColor: colors.onAccent, onPressed: onPressed);
  }
}

class _SecondaryText extends StatelessWidget {
  const _SecondaryText(this.text, {required this.textAlign, required this.style});

  final String text;
  final TextAlign textAlign;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: textAlign,
    style: style?.copyWith(color: AppColors.of(context).textSecondary),
  );
}

/// 2x2 grid of distinct album covers, for collections that span many albums.
class CoverMosaic extends StatelessWidget {
  const CoverMosaic({super.key, required this.tracks, this.size, this.radius = 4});

  final List<Track> tracks;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final covers = tracks.where((t) => seen.add(t.albumKey ?? t.id)).take(4).toList();
    if (covers.length < 4) {
      return Artwork(track: covers.firstOrNull, size: size, radius: radius);
    }
    final cell = size == null ? null : size! / 2;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: LayoutPrefs.corner(radius),
        child: GridView.count(
          crossAxisCount: 2,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [for (final t in covers) Artwork(track: t, size: cell, radius: 0)],
        ),
      ),
    );
  }
}

String formatBytes(num bytes) {
  if (bytes < 1024) return '${bytes.round()} B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatEta(Duration d) =>
    d.inMinutes >= 1 ? '${d.inMinutes}m ${d.inSeconds.remainder(60)}s left' : '${d.inSeconds}s left';

/// Where a song plays from: the service it streams from (YouTube Music's play ring, SoundCloud's cloud), or a
/// check for a streamed song downloaded to this device (offline).
class SourceMark extends StatelessWidget {
  const SourceMark({
    super.key,
    required this.online,
    this.cached = false,
    this.source = TrackSource.youtubeMusic,
    this.size = 14,
    this.tooltip = true,
    this.color,
  });

  final bool online;

  /// True when a streamed track is playable offline via stream cache rather than an explicit download.
  final bool cached;
  final TrackSource source;
  final double size;

  /// False inside a control that names the service itself (Search's source switches).
  final bool tooltip;

  /// Instead of the usual muted colour (a selected chip's own foreground).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = this.color ?? (online ? AppColors.textSecondary : (cached ? cs.tertiary : AppColors.accent));
    final mark = source == TrackSource.device
        ? AppLogo(size: size, monochromeColor: this.color)
        : !online && cached
        ? AppIcon(Icons.offline_bolt_rounded, size: size, color: color)
        : !online
        ? AppIcon(Icons.offline_pin_rounded, size: size, color: color)
        : source == TrackSource.soundcloud
        ? AppIcon(Icons.cloud_rounded, size: size, color: color)
        : source == TrackSource.jiosaavn
        ? AppIcon(Icons.music_note_rounded, size: size, color: color)
        : source == TrackSource.monochrome
        ? MonochromeMark(size: size, color: color)
        : source == TrackSource.extension
        ? AppIcon(Icons.extension_outlined, size: size, color: color)
        : source == TrackSource.spotify
        ? AppIcon(Icons.graphic_eq_rounded, size: size, color: color)
        : SizedBox.square(
            dimension: size,
            child: CustomPaint(painter: _PlayRingPainter(color)),
          );
    if (!tooltip) return mark;
    return Tooltip(
      message: source == TrackSource.device
          ? tr.local
          : !online && cached
          ? 'Cached offline'
          : !online
          ? tr.playsOfflineHere
          : source == TrackSource.soundcloud
          ? tr.streamsFromSoundcloud
          : source == TrackSource.jiosaavn
          ? tr.fromSource('JioSaavn')
          : source == TrackSource.monochrome
          ? tr.fromSource('Monochrome')
          : source == TrackSource.spotify
          ? tr.fromSource('Spotify')
          : tr.streamsOnline,
      child: mark,
    );
  }
}

/// Where a song's sound comes from, kept up to date: the song's own mark ([fallback]) until Smart merge plays it
/// from a lossless file in the library or a better source, then the two joined ([MergedSourceMark]). A source that
/// has the song only in quality no better than YouTube's joins it with ≠ instead.
class SmartMergeMark extends StatelessWidget {
  const SmartMergeMark({super.key, required this.track, required this.fallback, this.size = 14});

  final Track track;
  final Widget fallback;
  final double size;

  @override
  Widget build(BuildContext context) {
    final id = track.videoId;
    if (id == null) return fallback;
    final merge = SmartMerge.instance;
    return ListenableBuilder(
      listenable: merge.changes,
      builder: (context, _) {
        final sound = merge.soundFrom(id);
        final lossier = sound == null ? merge.lossierAt(id) : null;
        // The source it would come from, for a song still on its way or held back by a limit.
        final wanted = merge.providers.where((p) => p.on).firstOrNull;
        final limited = merge.limitedOn(id) && wanted != null;
        final waiting = sound == null && !limited && merge.waitingOn(id) && wanted != null;
        return AnimatedSwitcher(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
          layoutBuilder: (current, previous) =>
              Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
          child: switch ((sound, lossier)) {
            // Red: the source is turning it away for now (its request limit); it plays from YouTube meanwhile.
            _ when limited => MergedSourceMark(
              key: const ValueKey('limited'),
              song: track.source,
              sound: wanted.source,
              soundName: wanted.name,
              state: MergeMarkState.limited,
              size: size * 0.93,
            ),
            _ when waiting => MergedSourceMark(
              key: const ValueKey('waiting'),
              song: track.source,
              sound: wanted.source,
              soundName: wanted.name,
              state: MergeMarkState.waiting,
              size: size * 0.93,
            ),
            (final sound?, _) => MergedSourceMark(
              key: ValueKey(sound),
              song: track.source,
              sound: sound.source,
              soundName: sound.source == TrackSource.device ? tr.yourLibrary : sound.name,
              size: size * 0.93,
            ),
            (null, final lossier?) => MergedSourceMark(
              key: ValueKey(('lossier', lossier)),
              song: track.source,
              sound: lossier.source,
              soundName: lossier.name,
              lossier: true,
              size: size * 0.93,
            ),
            _ => KeyedSubtree(key: const ValueKey('own'), child: fallback),
          },
        );
      },
    );
  }
}

/// Smart merge's mark: the song's own service and the one its sound comes from, joined in one badge
/// ("YouTube Music × Monochrome"), so it reads as the two working together and not as two separate facts. When it
/// comes on screen the second mark slides out of the first and the × turns into place.
///
/// [lossier]: the second source has the song only in quality no better than the first's (Monochrome with only
/// AAC), so the sound stays the song's own; the two are joined with ≠ instead of ×, as proof it was checked.
class MergedSourceMark extends StatelessWidget {
  const MergedSourceMark({
    super.key,
    this.song = TrackSource.youtubeMusic,
    this.sound = TrackSource.monochrome,
    this.soundName = 'Monochrome',
    this.lossier = false,
    this.state = MergeMarkState.merged,
    this.size = 14,
  });

  /// Merged, on its way (a ring turns where the × goes) or held back by the source's request limit (red).
  final MergeMarkState state;

  /// Where the song is from: its video, lyrics, cover and likes.
  final TrackSource song;

  /// Where its sound comes from ([TrackSource.device]: a file in the library), and its name for the tooltip.
  final TrackSource sound;
  final String soundName;
  final bool lossier;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final limited = state == MergeMarkState.limited;
    final fill = limited ? scheme.errorContainer : scheme.secondaryContainer;
    final ink = limited ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    final join = ink.withValues(alpha: 0.7);
    final soundMark = sound == TrackSource.device
        ? AppLogo(size: size, monochromeColor: ink)
        : SourceMark(online: true, source: sound, size: size, tooltip: false, color: ink);
    final joint = switch (state) {
      MergeMarkState.waiting => SizedBox.square(
        key: const ValueKey('waiting'),
        dimension: size * 0.62,
        child: CircularProgressIndicator(strokeWidth: size * 0.11, color: join),
      ),
      MergeMarkState.limited => AppIcon(
        key: const ValueKey('limited'),
        Icons.hourglass_bottom_rounded,
        size: size * 0.72,
        color: join,
      ),
      MergeMarkState.merged =>
        lossier
            ? CustomPaint(
                key: const ValueKey('notEqual'),
                size: Size.square(size * 0.72),
                painter: _NotEqualPainter(join),
              )
            : AppIcon(Icons.close_rounded, size: size * 0.72, color: join),
    };
    return Tooltip(
      message: switch (state) {
        MergeMarkState.limited => tr.smartMergeLimitedBadge(soundName),
        MergeMarkState.waiting => tr.smartMergePendingBadge(soundName),
        MergeMarkState.merged => lossier ? tr.smartMergeLossierBadge(soundName) : tr.smartMergeBadge(soundName),
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: LayoutPrefs.dur(const Duration(milliseconds: 650)),
        curve: Curves.easeOutCubic,
        builder: (context, t, joined) => DecoratedBox(
          decoration: ShapeDecoration(
            color: Color.lerp(fill.withValues(alpha: 0), fill, t),
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.45 * t, vertical: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SourceMark(
                  online: true,
                  source: song,
                  size: size,
                  tooltip: false,
                  color: Color.lerp(AppColors.textSecondary, ink, t),
                ),
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: t,
                    child: Opacity(
                      opacity: t,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: size * 0.28),
                            child: Transform.rotate(angle: (1 - t) * 1.5708, child: joint),
                          ),
                          joined!,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        child: soundMark,
      ),
    );
  }
}

/// What Smart merge's badge says: the sound comes from the second source, is on its way from it, or is held
/// back by its request limit.
enum MergeMarkState { merged, waiting, limited }

/// ≠, drawn to match the rounded × it stands in for: two bars and a slash through them.
class _NotEqualPainter extends CustomPainter {
  const _NotEqualPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.13
      ..isAntiAlias = true;
    final left = s * 0.2, right = s * 0.8;
    canvas
      ..drawLine(Offset(left, s * 0.38), Offset(right, s * 0.38), paint)
      ..drawLine(Offset(left, s * 0.62), Offset(right, s * 0.62), paint)
      ..drawLine(Offset(s * 0.64, s * 0.18), Offset(s * 0.36, s * 0.82), paint);
  }

  @override
  bool shouldRepaint(_NotEqualPainter old) => old.color != color;
}

/// YouTube Music's mark drawn plainly in one colour: a ring around a play triangle.
class _PlayRingPainter extends CustomPainter {
  const _PlayRingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    // Icons leave a little room around their glyph; so does this.
    final outer = r * 0.88;
    canvas.drawCircle(
      c,
      outer - r * 0.09,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.18,
    );
    final h = outer * 0.9;
    final triangle = Path()
      ..moveTo(c.dx - h * 0.36, c.dy - h * 0.48)
      ..lineTo(c.dx + h * 0.5, c.dy)
      ..lineTo(c.dx - h * 0.36, c.dy + h * 0.48)
      ..close();
    canvas.drawPath(triangle, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_PlayRingPainter old) => old.color != color;
}

/// Capsule's frosted glass, for its bar and mini player: smoked near-black on a dark theme, milky on a light one.
Color capsuleGlass(AppColorsView colors) => colors.light ? const Color(0x99FFFFFF) : const Color(0x99161618);

/// A panel that turns to frosted glass when that's on in Settings › Look & feel ›
/// Appearance: what scrolls behind shows through, blurred.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.color,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.always = false,
  });

  final Color color;
  final BorderRadius borderRadius;
  final Widget child;

  /// Frosted whatever Appearance says (a look made of glass, as Capsule's), in [color] as given.
  final bool always;

  @override
  Widget build(BuildContext context) {
    final look = Appearance.instance;
    // Lightweight: the same panel without the blur layer, slightly more opaque to keep text readable.
    if (!(look.glass || always) || LayoutPrefs.lightweight) {
      return Material(
        color: look.glass ? color.withValues(alpha: color.a * 0.92) : color,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    // Its own layer: what happens inside (a progress line ticking) does not
    // re-blur what is behind, and a colour step repaints only this panel.
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: always ? 24 : look.blur, sigmaY: always ? 24 : look.blur),
          child: Material(
            color: always ? color : color.withValues(alpha: color.a * 0.55),
            child: child,
          ),
        ),
      ),
    );
  }
}
