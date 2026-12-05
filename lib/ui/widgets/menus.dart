import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import '../theme.dart';
import 'app_icon.dart';

/// Menus and pickers share one look (the menu themes in theme.dart): a tonal Material 3 container with soft
/// corners. Glass keeps a hairline edge and smaller corners, as the frosted panels around it.
RoundedRectangleBorder get menuShape => AppColors.glass
    ? RoundedRectangleBorder(
        borderRadius: LayoutPrefs.corner(8),
        side: BorderSide(color: AppColors.border),
      )
    : RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(16));

/// One row of a popup menu: icon and label, sized for both mouse and touch.
class MenuRow extends StatelessWidget {
  const MenuRow({super.key, required this.leading, required this.title});

  final Widget leading;
  final Widget title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconTheme.merge(
        data: IconThemeData(size: 24, color: Theme.of(context).colorScheme.onSurfaceVariant),
        child: leading,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: DefaultTextStyle.merge(
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          child: title,
        ),
      ),
    ],
  );
}

/// A choice from a short list: a clean inline label + animated chevron, opening a rounded
/// Material 3 menu with a full-pill accent highlight on the selected item. Replaces DropdownButton.
class OptionPicker<T> extends StatefulWidget {
  const OptionPicker({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.maxWidth = 240,
    this.controller,
  });

  final T value;
  final List<(T, String)> options;

  /// Null disables the picker.
  final ValueChanged<T>? onChanged;
  final double maxWidth;

  /// Opens and closes the menu from outside too (a whole settings row tapped).
  final MenuController? controller;

  /// Whether it can be changed (asked here: read from outside as `OptionPicker<dynamic>`, [onChanged] fails
  /// its type check).
  bool get enabled => onChanged != null;

  /// This picker, opened and closed by [c] as well.
  OptionPicker<T> withController(MenuController c) => OptionPicker<T>(
    key: key,
    value: value,
    options: options,
    onChanged: onChanged,
    maxWidth: maxWidth,
    controller: c,
  );

  @override
  State<OptionPicker<T>> createState() => _OptionPickerState<T>();
}

class _OptionPickerState<T> extends State<OptionPicker<T>> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = theme.textTheme;
    final enabled = widget.onChanged != null;
    final current = widget.options.where((o) => o.$1 == widget.value).firstOrNull?.$2 ?? '';
    final menuRadius = BorderRadius.circular(LayoutPrefs.radius(24));

    return MenuAnchor(
      controller: widget.controller,
      alignmentOffset: const Offset(0, 8),
      onOpen: () {
        if (!_open && mounted) setState(() => _open = true);
      },
      onClose: () {
        if (_open && mounted) setState(() => _open = false);
      },
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Color.lerp(cs.surfaceContainerLow, cs.surfaceContainerHigh, 0.45)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(12),
        shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.45)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: menuRadius,
            side: BorderSide(color: cs.onSurface.withValues(alpha: 0.08), width: 0.75),
          ),
        ),
        maximumSize: const WidgetStatePropertyAll(Size(290, 420)),
      ),
      menuChildren: [
        for (final (v, label) in widget.options)
          () {
            final selected = v == widget.value;
            return MenuItemButton(
              onPressed: () => widget.onChanged?.call(v),
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll(Size(220, 46)),
                padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
                shape: const WidgetStatePropertyAll(StadiumBorder()),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (selected) return cs.primary;
                  if (states.contains(WidgetState.hovered)) return cs.onSurface.withValues(alpha: 0.07);
                  if (states.contains(WidgetState.pressed)) return cs.onSurface.withValues(alpha: 0.11);
                  return Colors.transparent;
                }),
                foregroundColor: WidgetStatePropertyAll(selected ? cs.onPrimary : cs.onSurface),
                overlayColor: WidgetStatePropertyAll((selected ? cs.onPrimary : cs.onSurface).withValues(alpha: 0.08)),
              ),
              leadingIcon: SizedBox(
                width: 20,
                child: selected ? AppIcon(Icons.check_rounded, size: 18, color: cs.onPrimary) : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 230),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? cs.onPrimary : cs.onSurface,
                  ),
                ),
              ),
            );
          }(),
      ],
      builder: (context, controller, _) => Material(
        color: _open ? cs.onSurface.withValues(alpha: 0.06) : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => controller.isOpen ? controller.close() : controller.open() : null,
          hoverColor: cs.onSurface.withValues(alpha: 0.06),
          splashColor: cs.onSurface.withValues(alpha: 0.10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widget.maxWidth),
                  child: Text(
                    current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: enabled ? cs.onSurface : cs.onSurface.withValues(alpha: 0.42),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: AppIcon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: enabled ? cs.onSurfaceVariant : cs.onSurface.withValues(alpha: 0.35),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
