import 'package:flutter/material.dart';

/// Athenaeum: one of the small rounded buttons at the end of a page's title
/// row, such as the search, menu and bell on Home.
class HeaderPill extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  const HeaderPill({super.key, required this.tooltip, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shape = StadiumBorder(side: BorderSide(color: cs.onSurface.withValues(alpha: 0.08)));
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        child: Material(
          color: cs.onSurface.withValues(alpha: 0.06),
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: IconTheme.merge(data: IconThemeData(size: 18, color: cs.onSurfaceVariant), child: child),
            ),
          ),
        ),
      ),
    );
  }
}
