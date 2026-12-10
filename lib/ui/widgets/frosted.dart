import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import '../theme.dart';

/// What floats over the page on glass (sheets, dialogs): the theme's own surface, see-through, over the page blurred,
/// so its words read over any cover and it takes the theme's colour instead of a neutral white or grey.
abstract final class Frosted {
  /// How much the page behind is blurred.
  static const sigma = 28.0;

  /// [child] frosted when panels are glass ([AppColors.glass]); as it is otherwise. Clipped by whatever holds it
  /// (a sheet's or a dialog's rounded material): the blur stays inside it.
  static Widget wrap(Widget child) => AppColors.glass
      ? BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: child,
        )
      : child;
}

/// [showModalBottomSheet], frosted on glass: the theme's surface over the page blurred, the drag handle on it too.
/// Off glass it is a plain sheet ([backgroundColor] as given). Uses a unified spring shared-axis morph curve across
/// Queue, EQ, Audio Stats, and other sheets.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  BoxConstraints? constraints,
  bool isScrollControlled = false,
  ShapeBorder? shape,
  bool? showDragHandle,
  bool useRootNavigator = false,
  bool useSafeArea = false,
}) {
  final animStyle = LayoutPrefs.moves
      ? AnimationStyle(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 340)),
          reverseDuration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          reverseCurve: Curves.easeInCubic,
        )
      : AnimationStyle.noAnimation;
  if (!AppColors.glass) {
    return showModalBottomSheet<T>(
      context: context,
      builder: (context) => _MorphSheetEntrance(child: builder(context)),
      backgroundColor: backgroundColor,
      constraints: constraints,
      isScrollControlled: isScrollControlled,
      shape: shape,
      showDragHandle: showDragHandle,
      useRootNavigator: useRootNavigator,
      useSafeArea: useSafeArea,
      sheetAnimationStyle: animStyle,
    );
  }
  // The handle is drawn inside the frosted part, so the whole sheet is glass (the sheet's own handle sits above
  // what the builder makes, outside the blur).
  final handle = showDragHandle ?? Theme.of(context).bottomSheetTheme.showDragHandle ?? false;
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: AppColors.glassPopup,
    clipBehavior: Clip.antiAlias,
    constraints: constraints,
    isScrollControlled: isScrollControlled,
    shape: shape,
    showDragHandle: false,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    sheetAnimationStyle: animStyle,
    builder: (context) => _MorphSheetEntrance(
      child: Frosted.wrap(
        handle
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _Handle(),
                  Flexible(child: builder(context)),
                ],
              )
            : builder(context),
      ),
    ),
  );
}

/// Subtle shared-axis spring morph entrance for modal sheets (Queue, EQ, Audio Stats, etc.).
class _MorphSheetEntrance extends StatelessWidget {
  const _MorphSheetEntrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!LayoutPrefs.moves || MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: LayoutPrefs.dur(const Duration(milliseconds: 320)),
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      child: child,
      builder: (context, t, body) {
        final p = t.clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, (1.0 - p) * 12.0),
          child: Transform.scale(
            scale: 0.96 + 0.04 * p,
            alignment: Alignment.bottomCenter,
            child: Opacity(opacity: (0.85 + 0.15 * p).clamp(0.0, 1.0), child: body),
          ),
        );
      },
    );
  }
}

/// Material's drag handle: 32 × 4 in a 48 high strip.
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Center(
      child: Container(
        width: 32,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.textSecondary.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
  );
}
