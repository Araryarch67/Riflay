import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';

/// Lightweight GPU-only scroll parallax using [Flow] + [Scrollable].
///
/// Zero `setState` calls and zero widget rebuilds during scroll: the [FlowDelegate]
/// only updates the child's paint transform matrix as it moves across the viewport.
/// Automatically becomes a no-op when motion is reduced/off or in Lightweight mode.
class ScrollParallax extends StatefulWidget {
  const ScrollParallax({
    super.key,
    required this.child,
    this.maxShift = 12.0,
    this.scale = 1.10,
  });

  final Widget child;

  /// Maximum pixel translation in each direction along the scroll axis.
  final double maxShift;

  /// Slight overscan scale so edges never reveal gaps while shifting.
  final double scale;

  @override
  State<ScrollParallax> createState() => _ScrollParallaxState();
}

class _ScrollParallaxState extends State<ScrollParallax> {
  final _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    if (!LayoutPrefs.moves || widget.maxShift <= 0) return widget.child;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return widget.child;

    return Flow(
      delegate: _ScrollParallaxDelegate(
        scrollable: scrollable,
        itemContext: context,
        childKey: _childKey,
        maxShift: widget.maxShift,
        scale: widget.scale,
      ),
      children: [
        KeyedSubtree(key: _childKey, child: widget.child),
      ],
    );
  }
}

class _ScrollParallaxDelegate extends FlowDelegate {
  _ScrollParallaxDelegate({
    required this.scrollable,
    required this.itemContext,
    required this.childKey,
    required this.maxShift,
    required this.scale,
  }) : super(repaint: scrollable.position);

  final ScrollableState scrollable;
  final BuildContext itemContext;
  final GlobalKey childKey;
  final double maxShift;
  final double scale;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) {
    final w = constraints.maxWidth.isFinite ? constraints.maxWidth * scale : constraints.maxWidth;
    final h = constraints.maxHeight.isFinite ? constraints.maxHeight * scale : constraints.maxHeight;
    return BoxConstraints.tightFor(width: w, height: h);
  }

  @override
  void paintChildren(FlowPaintingContext context) {
    final scrollableBox = scrollable.context.findRenderObject() as RenderBox?;
    final itemBox = itemContext.findRenderObject() as RenderBox?;
    if (scrollableBox == null || itemBox == null || !scrollableBox.attached || !itemBox.attached) {
      context.paintChild(0);
      return;
    }

    final itemSize = context.size;
    final childSize = context.getChildSize(0) ?? itemSize;
    final baseDx = (itemSize.width - childSize.width) / 2;
    final baseDy = (itemSize.height - childSize.height) / 2;

    final isHorizontal = scrollable.axisDirection == AxisDirection.left || scrollable.axisDirection == AxisDirection.right;
    final itemOrigin = itemBox.localToGlobal(itemBox.size.center(Offset.zero), ancestor: scrollableBox);
    final viewportExtent = isHorizontal ? scrollableBox.size.width : scrollableBox.size.height;
    if (viewportExtent <= 0) {
      context.paintChild(0, transform: Matrix4.translationValues(baseDx, baseDy, 0));
      return;
    }

    // Normalized position from -1.0 (leading edge) through 0.0 (center) to +1.0 (trailing edge).
    final centerPos = isHorizontal ? itemOrigin.dx : itemOrigin.dy;
    final fraction = ((centerPos / viewportExtent) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final shift = -fraction * maxShift;

    final dx = isHorizontal ? baseDx + shift : baseDx;
    final dy = isHorizontal ? baseDy : baseDy + shift;

    context.paintChild(0, transform: Matrix4.translationValues(dx, dy, 0));
  }

  @override
  bool shouldRepaint(covariant _ScrollParallaxDelegate oldDelegate) =>
      scrollable != oldDelegate.scrollable ||
      itemContext != oldDelegate.itemContext ||
      childKey != oldDelegate.childKey ||
      maxShift != oldDelegate.maxShift ||
      scale != oldDelegate.scale;
}
