import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../services/appearance.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../../services/player_presets.dart';
import '../pages/player_presets_page.dart' show savePresetFromCurrent;
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/live_preview.dart';
import 'now_playing_page.dart';
import '../widgets/app_icon.dart';

/// Opens [PlayerStylesPage] over Now Playing (holding the player).
/// Styles are the phone player's looks: in a wide window (the desktop's player) it opens nothing.
Future<void> openPlayerStyles(BuildContext context) async {
  if (LivePreview.of(context) || !ShellScope.of(context).compact) return;
  // Over the whole window, with the player's and the shell's scopes carried along for the Now Playing it draws.
  final shell = ShellScope.of(context);
  final player = PlayerScope.read(context);
  Widget scoped(Widget page) => PlayerScope(
    controller: player,
    child: ShellScope(
      compact: shell.compact,
      width: shell.width,
      history: shell.history,
      open: shell.open,
      openCollection: shell.openCollection,
      openQueue: shell.openQueue,
      openNowPlaying: shell.openNowPlaying,
      openLyrics: shell.openLyrics,
      openDownloads: shell.openDownloads,
      importFromYoutube: shell.importFromYoutube,
      addFiles: shell.addFiles,
      addFolder: shell.addFolder,
      child: page,
    ),
  );
  await Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
      reverseTransitionDuration: LayoutPrefs.dur(const Duration(milliseconds: 200)),
      pageBuilder: (_, _, _) => scoped(const PlayerStylesPage()),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 1.06, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ),
  );
}

/// The player presets side by side, Now Playing drawn in the one in the middle: swiping tries a preset on, Set
/// keeps it, Edit keeps it and opens its settings, and Back puts the look as it was.
class PlayerStylesPage extends StatefulWidget {
  const PlayerStylesPage({super.key});

  /// Releases cached style-preview snapshots (called on memory pressure or backgrounding).
  static void evictCache() => _PlayerStylesPageState._clearSharedCache();

  @override
  State<PlayerStylesPage> createState() => _PlayerStylesPageState();
}

// Dark buttons on the black page: the Now Playing cards are the bright part.
final _dark = Colors.white.withValues(alpha: 0.12);
final _button = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(52),
  backgroundColor: _dark,
  foregroundColor: Colors.white,
);

class _PlayerStylesPageState extends State<PlayerStylesPage> {
  final _prefs = LayoutPrefs.instance;
  // Taken on opening, before anything is tried on.
  final Map<String, dynamic> _before = LayoutPrefs.instance.toJson();
  final NowPlayingBackground _backgroundBefore = Appearance.instance.nowPlaying;
  late final List<PlayerPreset> _presets = [...PlayerPreset.mobilePlayerPresets, ...CustomPresets.instance.presets];
  late final int _start = () {
    final name = mobilePlayerPresetName(_prefs);
    final at = _presets.indexWhere((p) => p.name == name);
    return at < 0 ? 0 : at;
  }();
  late var _pages = PageController(viewportFraction: 0.78, initialPage: _start);
  late int _index = _start;

  /// The card that shows the real Now Playing: the one the row last came to rest on. It moves only once a swipe has
  /// settled, so putting a look on (which rebuilds the app) never lands in the middle of the motion.
  late int _liveIndex = _start;

  /// While the row moves, the live card stands still as its picture.
  bool _scrolling = false;

  /// Whether the look on screen is the one picked here, to be kept on leaving.
  bool _keep = false;

  /// Whether a preset has been tried on since opening (nothing to restore otherwise).
  bool _tried = false;

  /// Shared snapshot cache across openings for the same track and theme brightness, so Styles opens with real
  /// previews ready immediately instead of re-capturing every time.
  static String? _sharedCacheKey;
  static final _sharedShots = <String, ui.Image>{};

  static void _clearSharedCache() {
    for (final image in _sharedShots.values) {
      image.dispose();
    }
    _sharedShots.clear();
    _sharedCacheKey = null;
  }

  String _cacheKey(BuildContext context) {
    final track = PlayerScope.read(context).currentTrack;
    final brightness = Theme.of(context).brightness;
    return '${track?.id ?? ''}|${brightness.name}|${_backgroundBefore.name}';
  }

  final _live = GlobalKey();

  /// While each look is put on to be pictured, the middle card stays the look as it was. A swipe pauses the
  /// picturing and resumes once settled.
  ui.Image? _freeze;
  bool _warming = false;
  bool _warmChanged = false;
  int _warmRun = 0;
  Future<void>? _warmStep;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final key = _cacheKey(context);
      if (_sharedCacheKey != key) {
        _clearSharedCache();
        _sharedCacheKey = key;
      }
      // Not while the page is still opening: each look put on rebuilds the app, which would break up that motion.
      final opening = ModalRoute.of(context)?.animation;
      if (opening != null && !opening.isCompleted) {
        final done = Completer<void>();
        void listener(AnimationStatus status) {
          if (status.isCompleted && !done.isCompleted) done.complete();
        }

        opening.addStatusListener(listener);
        await done.future;
        opening.removeStatusListener(listener);
      }
      if (mounted && !_scrolling) _warm();
    });
  }

  @override
  void dispose() {
    _warmRun++;
    _pages.dispose();
    super.dispose();
  }

  /// The live card as it looks now, once laid out and painted.
  Future<ui.Image?> _picture() async {
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _live.currentContext?.findRenderObject();
    if (!mounted || boundary is! RenderRepaintBoundary) return null;
    return boundary.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 1.5));
  }

  void _keepShot(String name, ui.Image? image) {
    if (image == null) return;
    if (!mounted) return image.dispose();
    final old = _sharedShots[name];
    if (identical(old, image)) return;
    old?.dispose();
    _sharedShots[name] = image;
  }

  /// Order unpictured presets outward from [_liveIndex] so visible neighbors render their real preview first.
  List<PlayerPreset> _missingByDistance() {
    final indices = [
      for (var i = 0; i < _presets.length; i++)
        if (!_sharedShots.containsKey(_presets[i].name)) i,
    ]..sort((a, b) => (a - _liveIndex).abs().compareTo((b - _liveIndex).abs()));
    return [for (final i in indices) _presets[i]];
  }

  Future<void> _warm() async {
    if (_warming || _scrolling) return;
    final missing = _missingByDistance();
    if (missing.isEmpty) return;
    _warming = true;
    final run = ++_warmRun;
    final here = _presets[_liveIndex].name;
    if (!_sharedShots.containsKey(here)) {
      _keepShot(here, await _picture());
      if (!mounted || run != _warmRun) {
        _warming = false;
        return;
      }
    }
    setState(() => _freeze = _sharedShots[here]);
    var changed = false;
    final savedPrefs = _prefs.toJson();
    final savedBg = Appearance.instance.nowPlaying;
    for (final preset in missing) {
      if (preset.name == here || _sharedShots.containsKey(preset.name)) continue;
      changed = true;
      _warmChanged = true;
      await (_warmStep = preset.apply(_prefs));
      final shot = await _picture();
      if (!mounted || run != _warmRun) {
        shot?.dispose();
        _warming = false;
        return;
      }
      _keepShot(preset.name, shot);
      setState(() {});
    }
    if (changed) {
      _prefs.restoreSnapshot(savedPrefs);
      Appearance.instance.setNowPlaying(savedBg);
      _warmChanged = false;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() {
      _freeze = null;
      _warming = false;
    });
  }

  /// Leaving any way but Set or Edit (Back, the system's back) puts the look as it was.
  void _left(bool didPop, Object? _) {
    if (didPop && !_keep && (_tried || _warming || _warmChanged)) {
      _warmRun++;
      _restore();
    }
  }

  void _restore() {
    _prefs.restoreSnapshot(_before);
    Appearance.instance.setNowPlaying(_backgroundBefore);
  }

  /// A swipe began: the live card stands still as a picture, and the picturing of the others pauses so it doesn't
  /// rebuild the app under the finger.
  void _scrollStarted() {
    if (_warming) {
      _warmRun++;
      _warming = false;
    }
    if (!_scrolling) setState(() => _scrolling = true);
  }

  /// The row came to rest on [index]: that card's look is put on, then any remaining unpictured cards resume warming.
  Future<void> _settle(int index) async {
    if (_warming || _warmChanged) {
      _warmRun++;
      await _warmStep;
      if (!mounted) return;
      _warming = false;
      _warmChanged = false;
      _freeze = null;
      // The picturing may have left another look on: Back has to put the one from before back.
      _tried = true;
    }
    final preset = _presets[index];
    final applying = index == _start ? _tried : !preset.matches(_prefs);
    setState(() {
      _scrolling = false;
      _liveIndex = index;
      // Its picture stays over it until the look is on, so the card doesn't flash the look before.
      if (applying) _freeze = _sharedShots[preset.name];
    });
    if (applying) {
      if (index == _start) {
        _restore();
      } else {
        _tried = true;
        await preset.apply(_prefs);
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _liveIndex != index) return;
      setState(() => _freeze = null);
      final shot = await _picture();
      // Still the one on screen: a newer swipe pictures its own.
      if (mounted && _liveIndex == index) {
        setState(() => _keepShot(preset.name, shot));
      } else {
        shot?.dispose();
      }
    }
    // Resume warming any remaining unpictured cards so every card has its real preview ready.
    if (mounted && !_scrolling && _missingByDistance().isNotEmpty) {
      unawaited(_warm());
    }
  }

  /// Set or Save before any swipe: the picturing may have another look on, but the card in the middle is the look
  /// from before, so that one is put back first.
  Future<void> _stopWarming() async {
    if (!_warming && !_warmChanged) return;
    _warmRun++;
    await _warmStep;
    _warmChanged = false;
    _restore();
    if (!mounted) return;
    setState(() {
      _warming = false;
      _freeze = null;
    });
  }

  Future<void> _set() async {
    await _stopWarming();
    _keep = true;
    if (mounted) Navigator.of(context).pop();
  }

  /// Saves the look on screen as one of the person's own presets, which then joins the row (and stays on).
  Future<void> _save() async {
    await _stopWarming();
    if (!mounted) return;
    final preset = await savePresetFromCurrent(context);
    if (preset == null || !mounted) return;
    final at = _presets.indexWhere((p) => p.name.toLowerCase() == preset.name.toLowerCase());
    setState(() {
      at < 0 ? _presets.add(preset) : _presets[at] = preset;
      _index = at < 0 ? _presets.length - 1 : at;
      _liveIndex = _index;
      // What was saved is kept: leaving doesn't put the look from before back.
      _keep = true;
      // The row is built anew (see the PageView's key) on the new card: a row already laid out doesn't lengthen.
      final old = _pages;
      _pages = PageController(viewportFraction: 0.78, initialPage: _index);
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final size = MediaQuery.sizeOf(context);
    // A card never taller than the screen leaves room for, nor wider than a phone.
    final cardHeight = (size.height - 220).clamp(240.0, 760.0);
    return PopScope(
      onPopInvokedWithResult: _left,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 12,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: _dark, foregroundColor: Colors.white),
                        tooltip: tr.back,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const AppIcon(Icons.chevron_left_rounded),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: _dark, foregroundColor: Colors.white),
                        tooltip: tr.saveAsPreset,
                        onPressed: _save,
                        icon: const AppIcon(Icons.bookmark_add_outlined),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tr.styles, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        Text(_presets[_index].name, style: text.labelMedium?.copyWith(color: colors.textSecondary)),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SizedBox(
                    height: cardHeight,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n.depth != 0) return false;
                        if (n is ScrollStartNotification) _scrollStarted();
                        if (n is ScrollEndNotification) _settle((_pages.page ?? _index.toDouble()).round());
                        return false;
                      },
                      child: PageView.builder(
                        key: ValueKey(_presets.length),
                        controller: _pages,
                        itemCount: _presets.length,
                        onPageChanged: (i) => setState(() => _index = i),
                        itemBuilder: (context, i) => AnimatedBuilder(
                          animation: _pages,
                          builder: (context, child) {
                            final page = _pages.hasClients && _pages.position.haveDimensions
                                ? _pages.page ?? _index.toDouble()
                                : _index.toDouble();
                            final distance = (page - i).abs().clamp(0.0, 1.0);
                            return Transform.scale(scale: 1 - distance * 0.08, child: child);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: _StyleCard(
                              preset: _presets[i],
                              live: i == _liveIndex,
                              moving: _scrolling,
                              liveKey: _live,
                              shot: i == _liveIndex
                                  ? (_scrolling ? _sharedShots[_presets[i].name] ?? _freeze : _freeze)
                                  : _sharedShots[_presets[i].name],
                              onTap: () => _pages.animateToPage(
                                i,
                                duration: LayoutPrefs.dur(const Duration(milliseconds: 280)),
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _Dots(count: _presets.length, index: _index),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonal(style: _button, onPressed: _set, child: Text(tr.setStyle)),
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

/// One preset: the real Now Playing (as a still preview) for the one tried on, its picture for the others, and
/// its drawing only while it has not been pictured yet.
class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.preset,
    required this.live,
    this.moving = false,
    required this.liveKey,
    required this.shot,
    required this.onTap,
  });

  final PlayerPreset preset;
  final bool live;

  /// The row is moving: the live Now Playing holds still (its animations paused) under its picture.
  final bool moving;
  final GlobalKey liveKey;

  /// Over the live card: the look it is frozen on while the others are pictured.
  final ui.Image? shot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: !live,
      selected: live,
      label: preset.name,
      child: GestureDetector(
        onTap: live ? null : onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: colors.textPrimary.withValues(alpha: 0.18)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: live
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        key: liveKey,
                        child: TickerMode(
                          enabled: !moving,
                          child: const IgnorePointer(
                            child: LivePreview(canvas: Size(390, 844), child: NowPlayingPage()),
                          ),
                        ),
                      ),
                      if (shot case final image?) RawImage(image: image, fit: BoxFit.cover),
                    ],
                  )
                : shot != null
                ? RawImage(image: shot, fit: BoxFit.cover)
                : ColoredBox(
                    color: colors.elevated,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: colors.textSecondary.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(preset.name, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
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

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: LayoutPrefs.dur(const Duration(milliseconds: 200)),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == index ? colors.textPrimary : colors.textPrimary.withValues(alpha: 0.3),
            ),
          ),
      ],
    );
  }
}
