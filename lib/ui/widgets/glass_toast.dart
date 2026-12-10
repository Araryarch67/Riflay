import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import 'app_icon.dart';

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
/// with concave top ears) that springs down with each toast and morphs smoothly from one message to the next.
class ToastIsland extends StatefulWidget {
  const ToastIsland({super.key, required this.child});

  final Widget child;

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

  bool get _still => !LayoutPrefs.moves || MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger is! _GlassToastMessengerState || identical(messenger, _messenger)) return;
    _messenger?.island.removeListener(_sync);
    _messenger = messenger..island.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final (toast, open) = _messenger!.island.value;
    if (toast != null && !identical(toast, _toast)) setState(() => _toast = toast);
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
    _messenger?.island.removeListener(_sync);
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
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, face) => _open.isDismissed || _toast == null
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
    // Deep notch surface tinted subtly with the app's accent so it blends into the top bezel.
    final fill = Color.alphaBlend(scheme.primary.withValues(alpha: .14), const Color(0xF809090D));
    final rim = Color.alphaBlend(scheme.primary.withValues(alpha: .28), Colors.white.withValues(alpha: .10));
    final tint = Color.lerp(scheme.primary, Colors.white, .45)!;
    const ear = 14.0;
    final bottomRadius = LayoutPrefs.radius(22);
    final move = _still ? Duration.zero : const Duration(milliseconds: 260);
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
          );
          return Material(
            color: fill,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            elevation: 8 * t.clamp(0.0, 1.0),
            shadowColor: Colors.black,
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
          padding: EdgeInsets.fromLTRB(ear, topInset > 0 ? topInset + 2 : 4, ear, 2),
          child: AnimatedSize(
            duration: move,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: move,
              layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
              child: KeyedSubtree(key: ObjectKey(_toast), child: _face(context, tint)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _face(BuildContext context, Color tint) {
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
          color: Colors.white70,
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
                  if (linked?.icon case final icon?) ...[AppIcon(icon, size: 20, color: tint), const SizedBox(width: 10)],
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: DefaultTextStyle.merge(
                        style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
                        child: IconTheme.merge(
                          data: const IconThemeData(color: Colors.white),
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
/// seamlessly out of the top bezel, and smooth rounded bottom corners.
class _DynamicNotchBorder extends ShapeBorder {
  const _DynamicNotchBorder({required this.earRadius, required this.bottomRadius, required this.borderColor});

  final double earRadius;
  final double bottomRadius;
  final Color borderColor;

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
    if (borderColor.a <= 0 || rect.width <= 0 || rect.height <= 0) return;
    final ear = earRadius.clamp(0.0, (rect.width / 4).clamp(0.0, rect.height * 0.5));
    final br = bottomRadius.clamp(0.0, ((rect.width - ear * 2) / 2).clamp(0.0, (rect.height - ear).clamp(0.0, rect.height)));
    final l = rect.left;
    final t = rect.top;
    final r = rect.right;
    final b = rect.bottom;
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

  @override
  ShapeBorder scale(double t) => _DynamicNotchBorder(
    earRadius: earRadius * t,
    bottomRadius: bottomRadius * t,
    borderColor: borderColor,
  );
}
