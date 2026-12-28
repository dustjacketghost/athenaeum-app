// Athenaeum: Home shelves drawn as the website's dashboard shelves, a bordered
// panel with the icon in a small box, a bold title and a count.

import 'package:flutter/material.dart';
import '../brand/title_font.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The website's shelf icons; other shelves keep the icon they came with.
IconData stacksShelfIcon(String? sectionId, IconData fallback) {
  if (sectionId == null) return fallback;
  if (sectionId.startsWith('genre:')) return LucideIcons.tag;
  if (sectionId.startsWith('playlist:')) return LucideIcons.listMusic;
  return switch (sectionId) {
    'continue-listening' => LucideIcons.headphones,
    'continue-reading' => LucideIcons.bookOpen,
    'recently-added' => LucideIcons.sparkles,
    'discover' => LucideIcons.shuffle,
    'continue-series' => LucideIcons.libraryBig,
    'listen-again' => LucideIcons.rotateCcw,
    'downloaded-books' => LucideIcons.download,
    _ => fallback,
  };
}

/// Wraps one shelf's slivers in a panel. Empty shelves stay empty.
List<Widget> stacksShelfPanel(BuildContext context, List<Widget> slivers) {
  if (slivers.isEmpty) return slivers;
  final cs = Theme.of(context).colorScheme;
  final radius = BorderRadius.circular(16);
  return [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.035), borderRadius: radius),
        sliver: DecoratedSliver(
          // Drawn over the covers, so a cover sliding under the edge does not break the line.
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: cs.primary.withValues(alpha: 0.4))),
          sliver: SliverPadding(
            padding: const EdgeInsets.only(bottom: 12),
            sliver: SliverMainAxisGroup(slivers: slivers),
          ),
        ),
      ),
    ),
  ];
}

class StacksShelfHeading extends StatelessWidget {
  final IconData icon;
  final String title;
  final int count;
  final String? sectionId;
  final bool tappable;
  const StacksShelfHeading({super.key, required this.icon, required this.title, required this.count, this.sectionId, this.tappable = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final line = cs.onSurface.withValues(alpha: 0.1);
    return Row(children: [
      Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(6), border: Border.all(color: line)),
        child: Icon(stacksShelfIcon(sectionId, icon), size: 14, color: cs.onSurface),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(title,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: stacksTitleFont, fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurface)),
      ),
      if (count > 0) ...[
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: line)),
          child: Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurface)),
        ),
      ],
      if (tappable) ...[
        const SizedBox(width: 4),
        Icon(LucideIcons.chevronRight, size: 16, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
      ],
    ]);
  }
}
