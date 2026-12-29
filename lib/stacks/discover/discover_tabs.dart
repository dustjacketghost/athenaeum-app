import 'package:flutter/material.dart';

import '../../widgets/absorb_page_header.dart';

/// A page's back button and title, with buttons at the end.
class DiscoverHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  const DiscoverHeader({super.key, required this.title, this.actions = const []});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 20, 6),
        child: Row(children: [
          const BackButton(),
          Expanded(
            child: AbsorbPageHeader(
                title: title, padding: const EdgeInsetsDirectional.only(start: 4), actions: actions),
          ),
        ]),
      );
}

/// Tabs with a short line under the open one, sharing the width.
class LineTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Numbers beside a tab, by position.
  final Map<int, int> counts;
  const LineTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.counts = const {},
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))),
      child: Material(
        type: MaterialType.transparency,
        child: Row(children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              // A longer name gets more of the width.
              flex: label.length + 6,
              child: Semantics(
                button: true,
                selected: i == selected,
                label: (counts[i] ?? 0) > 0 ? '$label, ${counts[i]}' : label,
                excludeSemantics: true,
                onTap: () => onSelect(i),
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                          Text(label,
                              style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.3,
                                  fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                                  color: i == selected ? cs.primary : cs.onSurfaceVariant)),
                          if ((counts[i] ?? 0) > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                              child: Text('${counts[i]}',
                                  style: TextStyle(
                                      fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w700, color: cs.primary)),
                            ),
                        ]),
                      ),
                    ),
                    Container(
                      height: 3,
                      width: 44,
                      decoration: BoxDecoration(
                        color: i == selected ? cs.primary : Colors.transparent,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A list that could not be loaded, with a way to try again.
class DiscoverFailed extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;
  const DiscoverFailed({super.key, required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}

/// An empty page: an icon, a line and at most one thing to do.
class DiscoverEmpty extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const DiscoverEmpty({super.key, required this.icon, required this.text, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
      child: Column(children: [
        Icon(icon, size: 30, color: cs.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, height: 1.4, color: cs.onSurfaceVariant)),
        if (action != null) ...[
          const SizedBox(height: 14),
          FilledButton.tonal(onPressed: onAction, child: Text(action!)),
        ],
      ]),
    );
  }
}
