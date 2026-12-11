import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import 'app_icon.dart';

/// Persistent live mini-status displayed inside the Dynamic Notch when no transient toast is active
/// (e.g. active download progress, sleep timer running low, or Listen Together room status).
class NotchLiveStatus {
  const NotchLiveStatus({required this.id, required this.icon, required this.label, this.progress, this.onTap});

  /// Stable key for AnimatedSwitcher identity (e.g. `'download'`, `'sleep'`, `'listen'`).
  final String id;
  final IconData icon;
  final String label;

  /// Optional 0..1 progress rendered as a thin bar along the bottom edge of the notch.
  final double? progress;
  final VoidCallback? onTap;
}

/// A toast that opens the page associated with its message.
class LinkedToast extends SnackBar {
  LinkedToast(String message, {super.key, required String label, required this.open, this.icon})
    : super(
        content: Text(message),
        action: SnackBarAction(label: label, onPressed: open),
        persist: false,
      );

  final VoidCallback open;
  final IconData? icon;
}

/// The app's ScaffoldMessenger: every `showSnackBar` in the app lands here and is drawn by [ToastIsland].
class GlassToastMessenger extends ScaffoldMessenger {
  const GlassToastMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _GlassToastMessengerState();
}

/// Keeps the framework's queue, timers, accessibility timing and hide/remove/clear as they are; Scaffolds only get
/// an empty stand-in, and the toast itself goes to the island. A new toast replaces the one on screen.
class _GlassToastMessengerState extends ScaffoldMessengerState {
  final _queue = <SnackBar>[];
  Animation<double>? _animation;

  /// The toast on screen and whether it is opening/open (false while it hides).
  final island = ValueNotifier<(SnackBar?, bool)>((null, false));

  void _sync([Object? _]) =>
      island.value = (_queue.firstOrNull, _queue.isNotEmpty && (_animation?.status.isForwardOrCompleted ?? false));

  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final replacing = _queue.isNotEmpty;
    _queue.add(snackBar);
    final controller = super.showSnackBar(
      _StandIn(snackBar, (animation) {
        if (identical(animation, _animation)) return;
        _animation?.removeStatusListener(_sync);
        _animation = animation..addStatusListener(_sync);
      }),
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
    controller.closed.then((_) {
      _queue.remove(snackBar);
      if (mounted) _sync();
    });
    if (replacing) removeCurrentSnackBar();
    _sync();
    return controller;
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_sync);
    island.dispose();
    super.dispose();
  }
}

/// What the Scaffold draws in place of the toast: nothing, but it carries the timing the messenger reads.
class _StandIn extends SnackBar {
  _StandIn(SnackBar toast, this.onAnimation)
    : super(
        content: const SizedBox.shrink(),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: toast.duration,
        persist: toast.persist,
        dismissDirection: DismissDirection.none,
        onVisible: toast.onVisible,
      );

  final void Function(Animation<double>) onAnimation;

  @override
  SnackBar withAnimation(Animation<double> newAnimation, {Key? fallbackKey}) {
    onAnimation(newAnimation);
    return super.withAnimation(newAnimation, fallbackKey: fallbackKey);
  }
}

/// A Dynamic Notch-style panel anchored flush to the top centre of [child] (melting out of the top bezel/title bar
/// with concave top ears) that springs down with each toast or live mini-status and morphs smoothly between them.
/// On a phone it is a black island floating around the front camera instead.
class ToastIsland extends StatefulWidget {
  const ToastIsland({super.key, required this.child, this.liveStatus, this.expanded, this.canExpand});

  final Widget child;

  /// Optional live mini-status shown in the Dynamic Notch whenever no transient toast is active.
  final ValueListenable<NotchLiveStatus?>? liveStatus;

  /// Phones only: what a long press on the island (or around the camera while it is hidden) opens it into, given a
  /// callback that keeps it open a while longer. It closes on a swipe up, a new toast, or [expandedFor] untouched.
  final Widget Function(BuildContext context, VoidCallback keepOpen)? expanded;

  /// Whether [expanded] has anything to show now.
  final bool Function(BuildContext context)? canExpand;

  static const expandedFor = Duration(seconds: 8);

  @override
  State<ToastIsland> createState() => _ToastIslandState();
}

class _ToastIslandState extends State<ToastIsland> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final _grow = CurvedAnimation(parent: _open, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
  _GlassToastMessengerState? _messenger;

  /// Kept after the messenger lets go, so the notch still has words while it retracts.
  SnackBar? _toast;
  bool _toastOpen = false;
  NotchLiveStatus? _live;

  /// Opened into [ToastIsland.expanded]; kept true while it retracts, so the face doesn't change on the way out.
  bool _expanded = false;
  Timer? _collapse;

  static bool get _phone =>
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  bool get _canExpand => _phone && widget.expanded != null && (widget.canExpand?.call(context) ?? true);

  void _expand() {
    if (!_canExpand) return;
    if (!_expanded) setState(() => _expanded = true);
    _keepOpen();
    _updateOpen();
  }

  void _keepOpen() {
    _collapse?.cancel();
    _collapse = Timer(ToastIsland.expandedFor, _shrink);
  }

  void _shrink() {
    _collapse?.cancel();
    if (!mounted || !_expanded) return;
    if (_toastOpen || _live != null) {
      setState(() => _expanded = false);
      return;
    }
    void done() {
      if (mounted) setState(() => _expanded = false);
    }

    if (_still) {
      _open.value = 0;
      done();
    } else {
      _open.reverse().whenComplete(done);
    }
  }

  bool get _still => !LayoutPrefs.moves || MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _live = widget.liveStatus?.value;
    widget.liveStatus?.addListener(_onLiveChanged);
  }

  @override
  void didUpdateWidget(ToastIsland oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.liveStatus, widget.liveStatus)) {
      oldWidget.liveStatus?.removeListener(_onLiveChanged);
      widget.liveStatus?.addListener(_onLiveChanged);
      _onLiveChanged();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger is! _GlassToastMessengerState || identical(messenger, _messenger)) return;
    _messenger?.island.removeListener(_sync);
    _messenger = messenger..island.addListener(_sync);
    _sync();
  }

  void _onLiveChanged() {
    if (!mounted) return;
    final next = widget.liveStatus?.value;
    if (identical(next, _live)) return;
    setState(() => _live = next);
    _updateOpen();
  }

  void _sync() {
    if (!mounted) return;
    final (toast, open) = _messenger!.island.value;
    var changed = false;
    if (toast != null && !identical(toast, _toast)) {
      _toast = toast;
      changed = true;
      // A new toast takes the island's place from the player.
      _collapse?.cancel();
      _expanded = false;
    }
    if (open != _toastOpen) {
      _toastOpen = open;
      changed = true;
    }
    if (changed) setState(() {});
    _updateOpen();
  }

  void _updateOpen() {
    final open = _toastOpen || _live != null || _expanded;
    if (_still) {
      _open.value = open ? 1 : 0;
    } else if (open) {
      _open.forward();
    } else {
      _open.reverse();
    }
  }

  @override
  void dispose() {
    widget.liveStatus?.removeListener(_onLiveChanged);
    _messenger?.island.removeListener(_sync);
    _collapse?.cancel();
    _grow.dispose();
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Around the camera: a long press opens the island's player while the island is hidden. Taps pass through.
        if (_phone && widget.expanded != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topInset > 0 ? topInset : 24,
            child: Center(
              child: GestureDetector(
                key: const ValueKey('island-camera-zone'),
                behavior: HitTestBehavior.translucent,
                onLongPress: _expand,
                child: const SizedBox(width: 140, height: double.infinity),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, face) => _open.isDismissed || (_toast == null && _live == null && !_expanded)
                ? const SizedBox.shrink()
                : Align(alignment: Alignment.topCenter, child: face),
            child: _notch(context, topInset),
          ),
        ),
      ],
    );
  }

  Widget _notch(BuildContext context, double topInset) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Match the active light/dark theme surface with a subtle primary tint and clean rim.
    final fill = Color.alphaBlend(
      scheme.primary.withValues(alpha: isDark ? .12 : .08),
      scheme.surfaceContainerHigh.withValues(alpha: .97),
    );
    final rim = scheme.outlineVariant.withValues(alpha: isDark ? .45 : .65);
    final phone = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    // The phone's island is black in either theme: its words are white, its accent the light tone.
    final tint = phone && !isDark ? scheme.inversePrimary : scheme.primary;
    final fg = phone ? Colors.white : scheme.onSurface;
    const ear = 14.0;
    final bottomRadius = LayoutPrefs.radius(22);
    final move = _still ? Duration.zero : const Duration(milliseconds: 260);
    // Opened on purpose, it covers the toast on screen; a toast that comes after closes it ([_sync]).
    final showExpanded = _expanded && widget.expanded != null;
    final showToast = !showExpanded && (_toastOpen || (_live == null && _toast != null));
    final live = showToast || showExpanded ? null : _live;
    final progress = live?.progress?.clamp(0.0, 1.0);
    final content = AnimatedSize(
      duration: move,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: move,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
        child: showExpanded
            ? KeyedSubtree(key: const ValueKey('expanded'), child: widget.expanded!(context, _keepOpen))
            : live != null
            ? KeyedSubtree(key: ValueKey('live:${live.id}'), child: _liveFace(context, live, tint, fg))
            : KeyedSubtree(key: ObjectKey(_toast), child: _face(context, tint, fg)),
      ),
    );
    if (phone) return _island(topInset, content, progress, tint, isDark);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: AnimatedBuilder(
        animation: _grow,
        builder: (context, face) {
          final t = _grow.value;
          final shape = _DynamicNotchBorder(
            earRadius: ear,
            bottomRadius: bottomRadius,
            borderColor: rim.withValues(alpha: (rim.a * t).clamp(0.0, 1.0)),
            progress: progress,
            progressColor: tint.withValues(alpha: (t).clamp(0.0, 1.0)),
          );
          return Material(
            color: fill,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            elevation: (isDark ? 8 : 5) * t.clamp(0.0, 1.0),
            shadowColor: Colors.black.withValues(alpha: isDark ? .65 : .22),
            child: Align(
              alignment: Alignment.topCenter,
              widthFactor: (0.36 + 0.64 * t).clamp(0.36, 1.15),
              heightFactor: t.clamp(0.0, 1.12),
              child: Opacity(opacity: ((t - 0.30) / 0.70).clamp(0.0, 1.0), child: face),
            ),
          );
        },
        child: Padding(
          // Reserve space for the concave ears on left/right and status bar/camera cutout on top.
          padding: EdgeInsets.fromLTRB(ear, topInset > 0 ? topInset + 2 : 4, ear, progress != null ? 4 : 2),
          child: content,
        ),
      ),
    );
  }

  /// On a phone: an island floating around the front camera, black and rounded all round, a little in from the
  /// screen's edges. Its top band lies over the status bar (the punch-hole sits in it), the words under it. It
  /// springs out of a camera-sized pill, and a live status's progress runs along its foot.
  Widget _island(double topInset, Widget content, double? progress, Color tint, bool isDark) {
    final top = ((topInset - 30) / 2).clamp(6.0, 24.0);
    final band = (topInset - top).clamp(4.0, 60.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(10, top, 10, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AnimatedBuilder(
          animation: _grow,
          builder: (context, face) {
            final t = _grow.value;
            return Opacity(
              opacity: (t / 0.2).clamp(0.0, 1.0),
              child: GestureDetector(
                // A long press opens the island into its player; a swipe up closes it again.
                onLongPress: widget.expanded == null ? null : _expand,
                onVerticalDragEnd: _expanded
                    ? (d) {
                        if ((d.primaryVelocity ?? 0) < -100) _shrink();
                      }
                    : null,
                child: Material(
                  color: Colors.black,
                  // A hairline so it still has an edge on a black page.
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: BorderSide(color: Colors.white.withValues(alpha: isDark ? .10 : 0)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  elevation: 6 * t.clamp(0.0, 1.0),
                  shadowColor: Colors.black.withValues(alpha: .5),
                  child: Align(
                    alignment: Alignment.topCenter,
                    widthFactor: (0.3 + 0.7 * t).clamp(0.3, 1.08),
                    heightFactor: (0.4 + 0.6 * t).clamp(0.4, 1.08),
                    child: Opacity(opacity: ((t - 0.35) / 0.65).clamp(0.0, 1.0), child: face),
                  ),
                ),
              ),
            );
          },
          child: Stack(
            children: [
              Padding(padding: EdgeInsets.fromLTRB(8, band, 8, progress != null ? 10 : 6), child: content),
              if (progress != null)
                Positioned(
                  left: 22,
                  right: 22,
                  bottom: 6,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      color: tint,
                      backgroundColor: tint.withValues(alpha: .22),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _liveFace(BuildContext context, NotchLiveStatus status, Color tint, Color fg) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: InkWell(
        onTap: status.onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 5, 16, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(status.icon, size: 17, color: tint),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  status.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _face(BuildContext context, Color tint, Color fg) {
    final toast = _toast;
    if (toast == null) return const SizedBox.shrink();
    final messenger = ScaffoldMessenger.of(context);
    final linked = toast is LinkedToast ? toast : null;
    final theme = Theme.of(context);
    final buttons = [
      ?toast.action,
      if (toast.showCloseIcon ?? theme.snackBarTheme.showCloseIcon ?? false)
        IconButton(
          icon: const AppIcon(Icons.close_rounded),
          color: fg.withValues(alpha: .72),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => messenger.hideCurrentSnackBar(),
        ),
    ];
    return Theme(
      data: theme.copyWith(snackBarTheme: theme.snackBarTheme.copyWith(actionTextColor: tint)),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: GestureDetector(
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -100) messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.swipe);
          },
          child: InkWell(
            onTap: linked == null
                ? null
                : () {
                    messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.action);
                    linked.open();
                  },
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(linked?.icon == null ? 18 : 14, 6, buttons.isEmpty ? 18 : 6, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (linked?.icon case final icon?) ...[
                    AppIcon(icon, size: 20, color: tint),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: DefaultTextStyle.merge(
                        style: theme.textTheme.bodyMedium?.copyWith(color: fg),
                        child: IconTheme.merge(
                          data: IconThemeData(color: fg),
                          child: toast.content,
                        ),
                      ),
                    ),
                  ),
                  if (buttons.isNotEmpty) ...[const SizedBox(width: 4), ...buttons],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Top-attached Dynamic Notch silhouette: concave flared ears at the top left/right corners so the toast melts
/// seamlessly out of the top bezel, smooth rounded bottom corners, and an optional thin bottom progress bar.
class _DynamicNotchBorder extends ShapeBorder {
  const _DynamicNotchBorder({
    required this.earRadius,
    required this.bottomRadius,
    required this.borderColor,
    this.progress,
    this.progressColor,
  });

  final double earRadius;
  final double bottomRadius;
  final Color borderColor;
  final double? progress;
  final Color? progressColor;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  Path _notchPath(Rect rect) {
    final w = rect.width;
    final h = rect.height;
    if (w <= 0 || h <= 0) return Path();
    final ear = earRadius.clamp(0.0, (w / 4).clamp(0.0, h * 0.5));
    final br = bottomRadius.clamp(0.0, ((w - ear * 2) / 2).clamp(0.0, (h - ear).clamp(0.0, h)));
    final l = rect.left;
    final t = rect.top;
    final r = rect.right;
    final b = rect.bottom;

    return Path()
      ..moveTo(l, t)
      ..lineTo(r, t)
      // Right concave ear melting down into the right vertical wall.
      ..quadraticBezierTo(r - ear, t, r - ear, t + ear)
      ..lineTo(r - ear, b - br)
      ..quadraticBezierTo(r - ear, b, r - ear - br, b)
      ..lineTo(l + ear + br, b)
      ..quadraticBezierTo(l + ear, b, l + ear, b - br)
      ..lineTo(l + ear, t + ear)
      // Left concave ear melting back up to the top bezel.
      ..quadraticBezierTo(l + ear, t, l, t)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _notchPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _notchPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (rect.width <= 0 || rect.height <= 0) return;
    final ear = earRadius.clamp(0.0, (rect.width / 4).clamp(0.0, rect.height * 0.5));
    final br = bottomRadius.clamp(
      0.0,
      ((rect.width - ear * 2) / 2).clamp(0.0, (rect.height - ear).clamp(0.0, rect.height)),
    );
    final l = rect.left;
    final t = rect.top;
    final r = rect.right;
    final b = rect.bottom;
    if (borderColor.a > 0) {
      // Stroke only the visible hanging contour (excluding the flat top edge glued to the bezel).
      final stroke = Path()
        ..moveTo(r, t + 0.5)
        ..quadraticBezierTo(r - ear, t + 0.5, r - ear, t + ear)
        ..lineTo(r - ear, b - br)
        ..quadraticBezierTo(r - ear, b - 0.5, r - ear - br, b - 0.5)
        ..lineTo(l + ear + br, b - 0.5)
        ..quadraticBezierTo(l + ear, b - 0.5, l + ear, b - br)
        ..lineTo(l + ear, t + ear)
        ..quadraticBezierTo(l + ear, t + 0.5, l, t + 0.5);
      canvas.drawPath(
        stroke,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
    // Thin progress bar hugging the bottom straight edge of the notch when live progress is active.
    final p = progress;
    final pc = progressColor;
    if (p != null && pc != null && pc.a > 0) {
      final startX = l + ear + br * 0.55;
      final endX = r - ear - br * 0.55;
      if (endX > startX) {
        final y = b - 1.5;
        canvas.drawLine(
          Offset(startX, y),
          Offset(endX, y),
          Paint()
            ..color = pc.withValues(alpha: pc.a * 0.22)
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round,
        );
        final fillEnd = startX + (endX - startX) * p.clamp(0.0, 1.0);
        if (fillEnd > startX) {
          canvas.drawLine(
            Offset(startX, y),
            Offset(fillEnd, y),
            Paint()
              ..color = pc
              ..strokeWidth = 2.5
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }
  }

  @override
  ShapeBorder scale(double t) => _DynamicNotchBorder(
    earRadius: earRadius * t,
    bottomRadius: bottomRadius * t,
    borderColor: borderColor,
    progress: progress,
    progressColor: progressColor,
  );
}
