import 'package:flutter/material.dart';

import '../../services/language.dart';
import 'app_icon.dart';

/// "How it works", folded: a task's steps, numbered, for a task people would otherwise guess their way through
/// (importing a playlist, adding a folder, a backup). Closed until asked, so it costs one line.
class HowToSteps extends StatelessWidget {
  const HowToSteps({super.key, required this.steps, this.inset = true});

  final List<String> steps;

  /// False inside a dialog, whose content already has its own margin.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: AppIcon(Icons.help_outline_rounded, color: cs.onSurfaceVariant),
          title: Text(tr.howItWorks, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          tilePadding: EdgeInsets.symmetric(horizontal: inset ? 16 : 12, vertical: 2),
          childrenPadding: EdgeInsets.fromLTRB(inset ? 16 : 12, 0, inset ? 16 : 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: shape,
          collapsedShape: shape,
          children: [
            for (final (i, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
                      child: Text(
                        '${i + 1}',
                        style: text.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: cs.onPrimaryContainer),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(step, style: text.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
