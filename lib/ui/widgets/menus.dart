import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import '../theme.dart';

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

/// A choice from a short list: a rounded pill showing the current option,
/// opening a menu with a check by the selected one. Replaces DropdownButton.
class OptionPicker<T> extends StatelessWidget {
  const OptionPicker({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.maxWidth = 240,
  });

  final T value;
  final List<(T, String)> options;

  /// Null disables the picker.
  final ValueChanged<T>? onChanged;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = onChanged != null;
    final current = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(maximumSize: WidgetStatePropertyAll(Size(280, 420))),
      menuChildren: [
        for (final (v, label) in options)
          MenuItemButton(
            onPressed: () => onChanged?.call(v),
            style: MenuItemButton.styleFrom(minimumSize: const Size(200, 48)),
            leadingIcon: SizedBox(
              width: 20,
              child: v == value ? Icon(Icons.check_rounded, size: 18, color: AppColors.accent) : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(
                  fontWeight: v == value ? FontWeight.w700 : FontWeight.w500,
                  color: v == value ? AppColors.accent : AppColors.textPrimary,
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, _) => Material(
        // On glass: the glass's haze (no colour of its own) and small corners.
        color: (AppColors.glass ? AppColors.tile : AppColors.hover).withValues(
          alpha: (AppColors.glass ? AppColors.tile.a : 1) * (enabled ? 1 : 0.5),
        ),
        shape: AppColors.glass ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)) : const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => controller.isOpen ? controller.close() : controller.open() : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Text(
                    current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: enabled ? AppColors.textPrimary : AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: controller.isOpen ? 0.5 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: enabled ? AppColors.textSecondary : AppColors.textMuted,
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
